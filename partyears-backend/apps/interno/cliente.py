"""Llamadas gRPC a party y music, con un canal abierto por destino para todo el proceso."""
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


def llamar(metodo, peticion, token):
    """Llama al método; devuelve la respuesta o lanza grpc.RpcError."""
    return metodo(peticion, timeout=TIEMPO_ESPERA_S,
                  metadata=(('authorization', f'Bearer {token}'),))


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
