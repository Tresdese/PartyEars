import hashlib
import uuid
from unittest.mock import patch

from django.db import connection

from apps.parties.archivo_chat import (ArchivoInvalido, archivar_chat,
                                       archivar_chats_pendientes, leer_bloque)
from apps.parties.models import MensajeChat, Party
from .utilidades import PruebasBase, hacer_token


class ArchivoChatTests(PruebasBase):

    def setUp(self):
        super().setUp()
        self.anfitrion_id = uuid.uuid4()
        self.party_id = self.crear(self.anfitrion_id).json()['id']
        self.url = f'{self.URL}/{self.party_id}'
        self.token = hacer_token(self.anfitrion_id)

    def enviar(self, contenido):
        return self.cliente.post(f'{self.url}/mensajes', {'contenido': contenido}, format='json',
                                 HTTP_AUTHORIZATION=f'Bearer {self.token}').json()

    def finalizar(self):
        with self.captureOnCommitCallbacks(execute=True):
            respuesta = self.cliente.post(f'{self.url}/finalizar', format='json',
                                          HTTP_AUTHORIZATION=f'Bearer {self.token}',
                                          HTTP_IDEMPOTENCY_KEY=str(uuid.uuid4()))
        self.assertEqual(respuesta.status_code, 204)

    def bloques(self):
        with connection.cursor() as cursor:
            cursor.execute('SELECT numero_bloque, mensaje_inicial, mensaje_final, mensajes, '
                           'bytes_originales, contenido_zstd, sha256 FROM party.archivo_chat '
                           'WHERE party_id = %s ORDER BY numero_bloque', [self.party_id])
            return [(fila[0], fila[1], fila[2], fila[3], fila[4], bytes(fila[5]), bytes(fila[6]))
                    for fila in cursor.fetchall()]

    def archivados(self):
        return [mensaje for bloque in self.bloques() for mensaje in leer_bloque(bloque[5])]

    def test_el_archivo_tiene_exactamente_los_mensajes_originales(self):
        originales = [self.enviar(f'mensaje {numero} ñ') for numero in range(5)]
        self.finalizar()
        self.assertEqual(self.archivados(), originales)
        self.assertFalse(MensajeChat.objects.exists())

    def test_el_bloque_guarda_rango_conteo_tamano_y_huella(self):
        originales = [self.enviar('hola'), self.enviar('adios')]
        self.finalizar()
        [(numero, inicial, final, mensajes, tamano, contenido, huella)] = self.bloques()
        self.assertEqual((numero, inicial, final, mensajes),
                         (1, originales[0]['id'], originales[1]['id'], 2))
        self.assertGreater(tamano, 0)
        self.assertEqual(huella, hashlib.sha256(contenido).digest())

    def test_parte_en_varios_bloques_sin_perder_ni_repetir(self):
        originales = [self.enviar('x' * 100) for _ in range(7)]
        with patch('apps.parties.archivo_chat.BYTES_MAXIMOS_BLOQUE', 500):
            self.finalizar()
        bloques = self.bloques()
        self.assertGreater(len(bloques), 1)
        self.assertEqual([b[0] for b in bloques], list(range(1, len(bloques) + 1)))
        self.assertTrue(all(b[4] <= 500 for b in bloques))
        self.assertEqual(self.archivados(), originales)

    def test_repetir_el_archivo_no_duplica(self):
        self.enviar('hola')
        self.finalizar()
        archivar_chat(self.party_id)
        self.assertEqual(len(self.bloques()), 1)

    def test_si_la_verificacion_falla_se_conservan_los_originales(self):
        self.enviar('hola')
        with patch('apps.parties.archivo_chat.verificar', side_effect=ArchivoInvalido('x')):
            self.finalizar()
        self.assertIsNotNone(Party.objects.get(id=self.party_id).finalizada_en)
        self.assertEqual(self.bloques(), [])
        self.assertEqual(MensajeChat.objects.count(), 1)

    def test_el_reintento_al_arrancar_archiva_lo_que_quedo(self):
        originales = [self.enviar('hola')]
        with patch('apps.parties.archivo_chat.verificar', side_effect=ArchivoInvalido('x')):
            self.finalizar()
        self.assertEqual(archivar_chats_pendientes(), 1)
        self.assertEqual(self.archivados(), originales)

    def test_no_archiva_una_party_activa(self):
        self.enviar('hola')
        archivar_chat(self.party_id)
        self.assertEqual(self.bloques(), [])
        self.assertEqual(MensajeChat.objects.count(), 1)

    def test_separadores_de_linea_unicode_dentro_del_mensaje(self):
        originales = [self.enviar('hola\u2028mundo\u0085fin'), self.enviar('otro')]
        self.finalizar()
        self.assertEqual(self.archivados(), originales)

    def test_una_party_que_falla_no_detiene_el_reintento_de_las_demas(self):
        self.enviar('hola')
        with patch('apps.parties.archivo_chat.verificar', side_effect=ArchivoInvalido('x')):
            self.finalizar()
            self.assertEqual(archivar_chats_pendientes(), 1)
        self.assertEqual(MensajeChat.objects.count(), 1)

    def test_party_sin_mensajes_no_deja_bloques(self):
        self.finalizar()
        self.assertEqual(self.bloques(), [])
