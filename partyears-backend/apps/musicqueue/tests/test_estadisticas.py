import uuid
from datetime import datetime, timedelta, timezone as zona
from types import SimpleNamespace
from unittest.mock import patch

from django.test import SimpleTestCase, TestCase, override_settings
from rest_framework.test import APIClient

from apps.musicqueue.estadisticas import escuchas, resumir
from apps.musicqueue.models import Cola, ElementoCola
from apps.musicqueue.servicios import _cerrar_actual
from .utilidades import CLAVE_PUBLICA, hacer_token

UTC = zona.utc
AHORA = datetime(2026, 12, 10, 18, 0, tzinfo=UTC)  # 12:00 in Mexico
LOCOS, OTRA = uuid.uuid4(), uuid.uuid4()
RECURSOS = {
    LOCOS: {'titulo': 'Locos', 'artistas': ['León Larregui'], 'duracion_ms': 200_000},
    OTRA: {'titulo': 'Otra', 'artistas': ['León Larregui', 'Zoé'], 'duracion_ms': 100_000},
}


def elemento(recurso=LOCOS, estado='reproducida', fin=AHORA, posicion_ms=0, party_id=None,
             duracion=timedelta(minutes=3)):
    return SimpleNamespace(recurso_audio_id=recurso, estado=estado, inicio_en=fin - duracion,
                           fin_en=fin, posicion_base_ms=posicion_ms,
                           cola=SimpleNamespace(party_id=party_id))


class ReglasTests(SimpleTestCase):

    def contar(self, elementos, participaciones=()):
        return len(escuchas(elementos, list(participaciones), RECURSOS, AHORA))

    def test_saltada_cuenta_desde_la_mitad(self):
        self.assertEqual(self.contar([elemento(estado='omitida', posicion_ms=99_999)]), 0)
        self.assertEqual(self.contar([elemento(estado='omitida', posicion_ms=100_000)]), 1)

    def test_terminada_cuenta_completa(self):
        ((_, ms),) = escuchas([elemento()], [], RECURSOS, AHORA)
        self.assertEqual(ms, 200_000)

    def test_en_party_solo_si_estuvo_la_mitad_del_tiempo(self):
        party = uuid.uuid4()
        cancion = elemento(party_id=party)  # sonó de 17:57 a 18:00
        entro_tarde = {'party_id': str(party), 'entrada_en': AHORA - timedelta(seconds=60),
                       'salida_en': None}
        entro_a_tiempo = {**entro_tarde, 'entrada_en': AHORA - timedelta(seconds=90)}
        self.assertEqual(self.contar([cancion], [entro_tarde]), 0)
        self.assertEqual(self.contar([cancion], [entro_a_tiempo]), 1)
        self.assertEqual(self.contar([cancion]), 0)

    def test_cancion_fuera_del_catalogo(self):
        perdida = elemento(recurso=uuid.uuid4())
        resumen = resumir(escuchas([perdida], [], RECURSOS, AHORA), RECURSOS, AHORA)
        self.assertEqual(resumen['hoy'], {'canciones': 1, 'minutos': 3})
        self.assertEqual(resumen['top_canciones'][0]['titulo'], None)
        self.assertEqual(self.contar([elemento(recurso=uuid.uuid4(), estado='omitida',
                                               posicion_ms=10**9)]), 0)

    def test_dias_con_la_hora_de_mexico(self):
        # 03:00 UTC del 10 es el 9 a las 21:00 en México.
        noche = elemento(fin=datetime(2026, 12, 10, 3, 0, tzinfo=UTC))
        resumen = resumir(escuchas([noche, elemento()], [], RECURSOS, AHORA), RECURSOS, AHORA)
        self.assertEqual(resumen['hoy']['canciones'], 1)
        self.assertEqual(resumen['por_dia'][-2:], [{'fecha': '2026-12-09', 'canciones': 1},
                                                   {'fecha': '2026-12-10', 'canciones': 1}])
        self.assertEqual(len(resumen['por_dia']), 30)

    def test_lo_mas_escuchado_del_mes(self):
        mes_pasado = elemento(recurso=OTRA, fin=datetime(2026, 11, 30, 12, tzinfo=UTC))
        elementos = [elemento(), elemento(fin=AHORA - timedelta(hours=1)),
                     elemento(recurso=OTRA, fin=AHORA - timedelta(hours=2)), mes_pasado]
        resumen = resumir(escuchas(elementos, [], RECURSOS, AHORA), RECURSOS, AHORA)
        self.assertEqual(resumen['mes'], {'canciones': 3, 'minutos': 8})
        self.assertEqual([(c['titulo'], c['veces']) for c in resumen['top_canciones']],
                         [('Locos', 2), ('Otra', 1)])
        self.assertEqual(resumen['top_artistas'], [{'nombre': 'León Larregui', 'veces': 3},
                                                   {'nombre': 'Zoé', 'veces': 1}])


@override_settings(JWT_CLAVE_PUBLICA=CLAVE_PUBLICA)
class EstadisticasViewTests(TestCase):

    def setUp(self):
        self.usuario = uuid.uuid4()
        self.cliente = APIClient()
        self.cliente.credentials(HTTP_AUTHORIZATION=f'Bearer {hacer_token(self.usuario)}')
        for modulo, valor in (('consultar_participaciones', []),):
            simulada = patch(f'apps.musicqueue.estadisticas.{modulo}', return_value=valor)
            simulada.start()
            self.addCleanup(simulada.stop)
        simulada = patch('apps.musicqueue.estadisticas.recurso_para_estadisticas',
                         side_effect=lambda _token, r: RECURSOS.get(r))
        simulada.start()
        self.addCleanup(simulada.stop)

    def agregar(self, usuario_id, recurso, fin):
        cola, _ = Cola.objects.get_or_create(usuario_id=usuario_id)
        ElementoCola.objects.create(cola=cola, recurso_audio_id=recurso, agregado_por=usuario_id,
                                    orden=cola.elementos.count() + 1, estado='reproducida',
                                    agregado_en=fin - timedelta(hours=1),
                                    inicio_en=fin - timedelta(minutes=3),
                                    referencia_en=fin - timedelta(minutes=3), fin_en=fin)

    def test_solo_cuenta_la_cola_del_usuario(self):
        ahora = datetime.now(UTC)
        self.agregar(self.usuario, LOCOS, ahora)
        self.agregar(uuid.uuid4(), OTRA, ahora)
        respuesta = self.cliente.get('/api/v1/queue/estadisticas')
        self.assertEqual(respuesta.status_code, 200)
        datos = respuesta.json()
        self.assertEqual(datos['mes']['canciones'], 1)
        self.assertEqual(datos['top_canciones'][0]['recurso_audio_id'], str(LOCOS))

    def test_sin_token_no_responde(self):
        self.assertEqual(APIClient().get('/api/v1/queue/estadisticas').status_code, 401)


class PosicionAlCerrarTests(TestCase):

    def test_saltar_guarda_hasta_donde_llego(self):
        ahora = datetime.now(UTC)
        cola = Cola.objects.create(usuario_id=uuid.uuid4())
        actual = ElementoCola.objects.create(
            cola=cola, recurso_audio_id=LOCOS, agregado_por=cola.usuario_id, orden=1,
            estado='reproduciendo', agregado_en=ahora - timedelta(seconds=200),
            inicio_en=ahora - timedelta(seconds=100),
            referencia_en=ahora - timedelta(seconds=100), posicion_base_ms=5_000)
        _cerrar_actual(actual, 'omitida', ahora)
        actual.refresh_from_db()
        self.assertEqual(actual.posicion_base_ms, 105_000)
