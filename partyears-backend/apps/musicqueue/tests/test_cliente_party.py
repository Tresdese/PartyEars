import uuid
from unittest.mock import patch

import grpc
from django.test import SimpleTestCase

from apps.musicqueue.cliente_music import exigir_audio_disponible
from apps.musicqueue.cliente_party import consultar_party
from apps.parties.errores import ErrorApi


class ErrorGrpc(grpc.RpcError):
    def __init__(self, codigo, codigo_contrato=None, mensaje='x'):
        self._codigo, self._mensaje = codigo, mensaje
        self._metadatos = (('codigo', codigo_contrato),) if codigo_contrato else ()

    def code(self):
        return self._codigo

    def details(self):
        return self._mensaje

    def trailing_metadata(self):
        return self._metadatos


class ClientesGrpcTests(SimpleTestCase):

    def fallar_con(self, modulo, funcion, error):
        with patch(f'apps.musicqueue.{modulo}.llamar', side_effect=error):
            with self.assertRaises(ErrorApi) as capturado:
                funcion('token', uuid.uuid4())
        return capturado.exception.estado, capturado.exception.codigo

    def party(self, error):
        return self.fallar_con('cliente_party', consultar_party, error)

    def music(self, error):
        return self.fallar_con('cliente_music', exigir_audio_disponible, error)

    def test_error_del_contrato_pasa_igual(self):
        error = ErrorGrpc(grpc.StatusCode.PERMISSION_DENIED, 'NO_ES_MIEMBRO', 'No estás dentro.')
        self.assertEqual(self.party(error), (403, 'NO_ES_MIEMBRO'))

    def test_error_sin_codigo_del_contrato_es_servicio_no_disponible(self):
        self.assertEqual(self.party(ErrorGrpc(grpc.StatusCode.NOT_FOUND)),
                         (503, 'SERVICIO_NO_DISPONIBLE'))

    def test_error_interno_de_party_es_servicio_no_disponible(self):
        self.assertEqual(self.party(ErrorGrpc(grpc.StatusCode.UNKNOWN)),
                         (503, 'SERVICIO_NO_DISPONIBLE'))

    def test_party_apagado_o_lento_es_servicio_no_disponible(self):
        for codigo in (grpc.StatusCode.UNAVAILABLE, grpc.StatusCode.DEADLINE_EXCEEDED):
            self.assertEqual(self.party(ErrorGrpc(codigo)), (503, 'SERVICIO_NO_DISPONIBLE'))

    def test_recurso_que_music_no_tiene_es_audio_no_disponible(self):
        error = ErrorGrpc(grpc.StatusCode.NOT_FOUND, 'NO_ENCONTRADO')
        self.assertEqual(self.music(error), (410, 'AUDIO_NO_DISPONIBLE'))

    def test_music_apagado_es_servicio_no_disponible(self):
        self.assertEqual(self.music(ErrorGrpc(grpc.StatusCode.UNAVAILABLE)),
                         (503, 'SERVICIO_NO_DISPONIBLE'))
