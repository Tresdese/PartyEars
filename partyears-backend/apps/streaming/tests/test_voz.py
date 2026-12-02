import io
import uuid
from unittest.mock import patch

from django.core.management import call_command
from django.test import TestCase, override_settings
from rest_framework.test import APIClient

from apps.parties.errores import ErrorApi
from apps.streaming.models import PublicacionAudio, SesionVoz
from .utilidades import CLAVE_PUBLICA, hacer_token, party_simulada


@override_settings(JWT_CLAVE_PUBLICA=CLAVE_PUBLICA)
class VozTests(TestCase):

    def setUp(self):
        self.cliente = APIClient()
        self.anfitrion_id = uuid.uuid4()
        self.oyente_id = uuid.uuid4()
        self.party = party_simulada(self.anfitrion_id, self.oyente_id)
        self.url = f'/api/v1/streaming/parties/{self.party["id"]}/voz'
        simulada = patch('apps.streaming.views.consultar_party', side_effect=self.simular_party)
        self.consultar_party = simulada.start()
        self.addCleanup(simulada.stop)
        publicar = patch('apps.streaming.eventos._publicar')
        self.publicar = publicar.start()
        self.addCleanup(publicar.stop)

    def simular_party(self, token, party_id):
        return self.party

    def pedir(self, metodo, ruta, usuario_id, cuerpo=None):
        with self.captureOnCommitCallbacks(execute=True):
            return getattr(self.cliente, metodo)(
                self.url + ruta, cuerpo, format='json',
                HTTP_AUTHORIZATION=f'Bearer {hacer_token(usuario_id)}')

    def entrar(self, usuario_id):
        return self.pedir('post', '/entrar', usuario_id)

    def publicar_audio(self, usuario_id, publicando=True):
        return self.pedir('put', '/publicacion', usuario_id, {'publicando': publicando})

    def restringir(self, usuario_id, tipo, actor_id=None):
        return self.pedir('post', '/restricciones', actor_id or self.anfitrion_id,
                          {'usuario_id': str(usuario_id), 'tipo': tipo, 'motivo': None})

    def eventos(self):
        return [(llamada.args[1]['tipo'], llamada.args[1]['datos'])
                for llamada in self.publicar.call_args_list]

    def verificar_error(self, respuesta, estado, codigo):
        self.assertEqual((respuesta.status_code, respuesta.json()['codigo']), (estado, codigo))

    def test_entrar_muestra_el_canal_y_avisa_el_ingreso(self):
        respuesta = self.entrar(self.oyente_id)
        self.assertEqual(respuesta.status_code, 200)
        self.assertEqual(respuesta.json()['participantes'],
                         [{'usuario_id': str(self.oyente_id), 'publicando': False}])
        self.assertEqual(self.eventos(), [('voz.ingreso', {'usuario_id': str(self.oyente_id)})])

    def test_entrar_dos_veces_deja_una_sola_sesion(self):
        self.entrar(self.oyente_id)
        self.entrar(self.oyente_id)
        self.assertEqual(SesionVoz.objects.count(), 1)
        self.assertEqual(len(self.eventos()), 1)

    def test_quien_no_esta_en_la_party_no_entra(self):
        self.consultar_party.side_effect = ErrorApi(403, 'NO_ES_MIEMBRO', 'No estás dentro.')
        self.verificar_error(self.entrar(uuid.uuid4()), 403, 'NO_ES_MIEMBRO')
        self.assertFalse(SesionVoz.objects.exists())

    def test_salir_cierra_la_sesion_y_la_publicacion(self):
        self.entrar(self.oyente_id)
        self.publicar_audio(self.oyente_id)
        self.assertEqual(self.pedir('post', '/salir', self.oyente_id).status_code, 204)
        self.assertFalse(SesionVoz.objects.filter(desconectado_en__isnull=True).exists())
        self.assertFalse(PublicacionAudio.objects.filter(terminada_en__isnull=True).exists())
        self.assertEqual(self.eventos()[-1], ('voz.salida', {'usuario_id': str(self.oyente_id)}))

    def test_salir_sin_haber_entrado_no_falla(self):
        self.assertEqual(self.pedir('post', '/salir', self.oyente_id).status_code, 204)

    def test_publicar_y_dejar_de_publicar(self):
        self.entrar(self.oyente_id)
        self.assertEqual(self.publicar_audio(self.oyente_id).status_code, 204)
        canal = self.pedir('get', '', self.oyente_id).json()
        self.assertEqual(canal['participantes'][0]['publicando'], True)
        self.publicar_audio(self.oyente_id, False)
        self.assertEqual(self.eventos()[-2:], [
            ('voz.publicando', {'usuario_id': str(self.oyente_id), 'publicando': True}),
            ('voz.publicando', {'usuario_id': str(self.oyente_id), 'publicando': False}),
        ])

    def test_publicar_fuera_del_canal(self):
        self.verificar_error(self.publicar_audio(self.oyente_id), 409, 'FUERA_DEL_CANAL')

    def test_publicar_sin_booleano(self):
        respuesta = self.pedir('put', '/publicacion', self.oyente_id, {'publicando': 'si'})
        self.verificar_error(respuesta, 400, 'DATOS_INVALIDOS')

    def test_silenciado_no_publica_y_deja_de_publicar_al_silenciarlo(self):
        self.entrar(self.oyente_id)
        self.publicar_audio(self.oyente_id)
        self.assertEqual(self.restringir(self.oyente_id, 'silencio').status_code, 201)
        self.assertFalse(PublicacionAudio.objects.filter(terminada_en__isnull=True).exists())
        self.verificar_error(self.publicar_audio(self.oyente_id), 403, 'VOZ_SILENCIADA')

    def test_bloqueado_sale_del_canal_y_no_vuelve_a_entrar(self):
        self.entrar(self.oyente_id)
        restriccion = self.restringir(self.oyente_id, 'bloqueo').json()
        self.assertEqual(self.eventos()[-2:], [
            ('voz.salida', {'usuario_id': str(self.oyente_id)}),
            ('voz.restriccion', {'restriccion_id': restriccion['id'],
                                 'usuario_id': str(self.oyente_id), 'tipo': 'bloqueo',
                                 'activa': True}),
        ])
        self.verificar_error(self.entrar(self.oyente_id), 403, 'VOZ_BLOQUEADA')

    def test_quitar_el_bloqueo_deja_volver(self):
        restriccion = self.restringir(self.oyente_id, 'bloqueo').json()
        respuesta = self.pedir('delete', f'/restricciones/{restriccion["id"]}', self.anfitrion_id)
        self.assertEqual(respuesta.status_code, 204)
        self.assertEqual(self.entrar(self.oyente_id).status_code, 200)
        self.assertEqual(self.pedir('get', '', self.oyente_id).json()['restricciones'], [])

    def test_repetir_una_restriccion_devuelve_la_misma(self):
        primera = self.restringir(self.oyente_id, 'silencio')
        segunda = self.restringir(self.oyente_id, 'silencio')
        self.assertEqual((primera.status_code, segunda.status_code), (201, 200))
        self.assertEqual(primera.json()['id'], segunda.json()['id'])

    def test_solo_el_anfitrion_restringe(self):
        otro = uuid.uuid4()
        self.party['miembros'].append({'usuario_id': str(otro)})
        respuesta = self.restringir(otro, 'bloqueo', actor_id=self.oyente_id)
        self.verificar_error(respuesta, 403, 'NO_ES_ANFITRION')

    def test_solo_el_anfitrion_quita_restricciones(self):
        restriccion = self.restringir(self.oyente_id, 'silencio').json()
        respuesta = self.pedir('delete', f'/restricciones/{restriccion["id"]}', self.oyente_id)
        self.verificar_error(respuesta, 403, 'NO_ES_ANFITRION')

    def test_el_anfitrion_no_se_restringe_a_si_mismo(self):
        respuesta = self.restringir(self.anfitrion_id, 'silencio')
        self.verificar_error(respuesta, 400, 'DATOS_INVALIDOS')

    def test_no_restringe_a_quien_no_esta_en_la_party(self):
        self.verificar_error(self.restringir(uuid.uuid4(), 'bloqueo'), 404, 'NO_ENCONTRADO')

    def test_quitar_restriccion_que_no_existe(self):
        respuesta = self.pedir('delete', f'/restricciones/{uuid.uuid4()}', self.anfitrion_id)
        self.verificar_error(respuesta, 404, 'NO_ENCONTRADO')

    def test_restriccion_invalida(self):
        cuerpos = [{'usuario_id': 'x', 'tipo': 'silencio'},
                   {'usuario_id': str(self.oyente_id), 'tipo': 'expulsion'},
                   {'usuario_id': str(self.oyente_id), 'tipo': 'silencio', 'motivo': 'a' * 251}]
        for cuerpo in cuerpos:
            with self.subTest(cuerpo=cuerpo):
                respuesta = self.pedir('post', '/restricciones', self.anfitrion_id, cuerpo)
                self.verificar_error(respuesta, 400, 'DATOS_INVALIDOS')

    def test_canal_sin_usar(self):
        canal = self.pedir('get', '', self.oyente_id).json()
        self.assertEqual(canal, {'party_id': self.party['id'], 'participantes': [],
                                 'restricciones': []})

    def test_al_arrancar_cierra_la_voz_que_quedo_abierta(self):
        self.entrar(self.oyente_id)
        self.publicar_audio(self.oyente_id)
        call_command('cerrar_voz_abierta', stdout=io.StringIO())
        self.assertEqual(self.pedir('get', '', self.oyente_id).json()['participantes'], [])
        self.assertFalse(PublicacionAudio.objects.filter(terminada_en__isnull=True).exists())

    def test_sin_token(self):
        self.assertEqual(self.cliente.get(self.url).status_code, 401)
