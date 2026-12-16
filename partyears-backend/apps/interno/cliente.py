"""Llamadas gRPC a party y music, con un canal abierto por destino para todo el proceso."""
import threading
import time

import grpc

from apps.parties.errores import ErrorApi
from .servidor import CODIGOS_GRPC

TIEMPO_ESPERA_S = 3
ESTADOS_HTTP = {codigo: estado for estado, codigo in CODIGOS_GRPC.items()}

_canales = {}


def canal(direccion):
    # One channel kept open instead of one per call: it reuses the HTTP/2 connection, which is
    # where gRPC saves time over a new urlopen per request.
    if direccion not in _canales:
        _canales[direccion] = grpc.insecure_channel(direccion)
    return _canales[direccion]


# Circuit breaker: after FALLAS_PARA_ABRIR calls in a row that got no answer, the next ones fail
# at once for SEGUNDOS_ABIERTO instead of each waiting TIEMPO_ESPERA_S for a service that is down.
FALLAS_PARA_ABRIR = 5
SEGUNDOS_ABIERTO = 10
_SIN_RESPUESTA = (grpc.StatusCode.UNAVAILABLE, grpc.StatusCode.DEADLINE_EXCEEDED)

_circuitos = {}
_candado = threading.Lock()


class CircuitoAbierto(grpc.RpcError):
    """El destino falló seguido hace poco; se trata como uno que no respondió (503)."""

    def code(self):
        return grpc.StatusCode.UNAVAILABLE

    def details(self):
        return 'Circuito abierto: el servicio no respondió en los últimos intentos.'

    def trailing_metadata(self):
        return ()


def llamar(metodo, peticion, token, destino):
    """Llama al método de `destino`; devuelve la respuesta o lanza grpc.RpcError."""
    with _candado:
        circuito = _circuitos.setdefault(destino, {'fallas': 0, 'abierto_hasta': 0.0})
        if time.monotonic() < circuito['abierto_hasta']:
            raise CircuitoAbierto()
    try:
        respuesta = metodo(peticion, timeout=TIEMPO_ESPERA_S,
                           metadata=(('authorization', f'Bearer {token}'),))
    except grpc.RpcError as error:
        if error.code() in _SIN_RESPUESTA:
            with _candado:
                circuito['fallas'] += 1
                # Past the threshold even one more failure (the trial call after the pause)
                # opens it again.
                if circuito['fallas'] >= FALLAS_PARA_ABRIR:
                    circuito['abierto_hasta'] = time.monotonic() + SEGUNDOS_ABIERTO
        else:
            _cerrar(circuito)
        raise
    _cerrar(circuito)
    return respuesta


def _cerrar(circuito):
    # A contract error (403, 404...) is an answer too: the service is up.
    with _candado:
        circuito['fallas'] = 0
        circuito['abierto_hasta'] = 0.0


def error_del_contrato(error):
    """(estado HTTP, código, mensaje) que mandó el servidor, o None si no respondió."""
    estado = ESTADOS_HTTP.get(error.code())
    codigo = dict(error.trailing_metadata() or ()).get('codigo')
    if estado is None or codigo is None:
        return None
    return estado, codigo, error.details()


def no_disponible(que):
    return ErrorApi(503, 'SERVICIO_NO_DISPONIBLE',
                    f'No se pudo comprobar {que}. Intenta de nuevo en unos segundos.')
