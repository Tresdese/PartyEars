from unittest import mock

import grpc
from django.test import SimpleTestCase

from apps.interno import cliente
from apps.interno.cliente import CircuitoAbierto, error_del_contrato, llamar


class _Falla(grpc.RpcError):
    def __init__(self, codigo):
        self._codigo = codigo

    def code(self):
        return self._codigo

    def trailing_metadata(self):
        return ()


class CircuitBreakerTests(SimpleTestCase):

    def setUp(self):
        cliente._circuitos.clear()
        self.llamadas = 0

    def _metodo(self, *errores):
        """Un método gRPC falso que lanza cada error en orden y luego responde 'ok'."""
        errores = list(errores)

        def metodo(_peticion, **_):
            self.llamadas += 1
            if errores:
                raise errores.pop(0)
            return 'ok'
        return metodo

    def _fallar(self, metodo, veces, destino='party'):
        for _ in range(veces):
            with self.assertRaises(grpc.RpcError):
                llamar(metodo, None, 't', destino)

    def test_se_abre_tras_varias_fallas_y_no_vuelve_a_llamar(self):
        caido = _Falla(grpc.StatusCode.UNAVAILABLE)
        metodo = self._metodo(*[caido] * cliente.FALLAS_PARA_ABRIR)
        self._fallar(metodo, cliente.FALLAS_PARA_ABRIR)
        with self.assertRaises(CircuitoAbierto) as abierto:
            llamar(metodo, None, 't', 'party')
        self.assertEqual(self.llamadas, cliente.FALLAS_PARA_ABRIR)
        # Callers treat it as a service that did not answer: 503.
        self.assertIsNone(error_del_contrato(abierto.exception))
        # Other destinations are not affected.
        self.assertEqual(llamar(self._metodo(), None, 't', 'music'), 'ok')

    def test_tras_la_pausa_deja_pasar_una_y_se_cierra_si_responde(self):
        metodo = self._metodo(*[_Falla(grpc.StatusCode.DEADLINE_EXCEEDED)] * cliente.FALLAS_PARA_ABRIR)
        self._fallar(metodo, cliente.FALLAS_PARA_ABRIR)
        ahora = cliente.time.monotonic()
        with mock.patch.object(cliente.time, 'monotonic', return_value=ahora + cliente.SEGUNDOS_ABIERTO + 1):
            self.assertEqual(llamar(metodo, None, 't', 'party'), 'ok')
            self.assertEqual(llamar(metodo, None, 't', 'party'), 'ok')

    def test_una_falla_tras_la_pausa_lo_vuelve_a_abrir(self):
        caido = _Falla(grpc.StatusCode.UNAVAILABLE)
        metodo = self._metodo(*[caido] * (cliente.FALLAS_PARA_ABRIR + 1))
        self._fallar(metodo, cliente.FALLAS_PARA_ABRIR)
        despues = cliente.time.monotonic() + cliente.SEGUNDOS_ABIERTO + 1
        with mock.patch.object(cliente.time, 'monotonic', return_value=despues):
            self._fallar(metodo, 1)
            with self.assertRaises(CircuitoAbierto):
                llamar(metodo, None, 't', 'party')

    def test_un_error_del_contrato_no_cuenta_como_falla(self):
        metodo = self._metodo(*[_Falla(grpc.StatusCode.UNAVAILABLE)] * (cliente.FALLAS_PARA_ABRIR - 1),
                              _Falla(grpc.StatusCode.NOT_FOUND),
                              _Falla(grpc.StatusCode.UNAVAILABLE))
        self._fallar(metodo, cliente.FALLAS_PARA_ABRIR + 1)
        self.assertEqual(llamar(metodo, None, 't', 'party'), 'ok')
