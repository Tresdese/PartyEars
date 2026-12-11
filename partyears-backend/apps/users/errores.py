from rest_framework import exceptions
from rest_framework.response import Response
from rest_framework.views import exception_handler


class ErrorApi(Exception):
    """Error con el formato del contrato (1.4): código, mensaje y detalles opcionales."""

    def __init__(self, estado, codigo, mensaje, detalles=None):
        super().__init__(mensaje)
        self.estado = estado
        self.codigo = codigo
        self.mensaje = mensaje
        self.detalles = detalles

    def cuerpo(self):
        cuerpo = {'codigo': self.codigo, 'mensaje': self.mensaje}
        if self.detalles is not None:
            cuerpo['detalles'] = self.detalles
        return cuerpo


def datos_invalidos(mensaje='Revisa los datos enviados.', detalles=None):
    return ErrorApi(400, 'DATOS_INVALIDOS', mensaje, detalles)


def manejar_excepcion(exc, contexto):
    if isinstance(exc, ErrorApi):
        return Response(exc.cuerpo(), status=exc.estado)

    if isinstance(exc, (exceptions.AuthenticationFailed, exceptions.NotAuthenticated)):
        return Response(
            {
                'codigo': 'TOKEN_INVALIDO',
                'mensaje': 'Tu sesión ya no es válida. Inicia sesión de nuevo.',
                'detalles': None,
            },
            status=401,
        )

    if isinstance(exc, exceptions.Throttled):
        segundos = int(exc.wait or 60)
        return Response(
            {
                'codigo': 'DEMASIADOS_INTENTOS',
                'mensaje': f'Demasiados intentos. Espera {segundos} segundos e inténtalo de nuevo.',
                'detalles': None,
            },
            status=429,
            headers={'Retry-After': str(segundos)},
        )

    if isinstance(exc, (exceptions.ParseError, exceptions.UnsupportedMediaType)):
        return Response(
            {
                'codigo': 'DATOS_INVALIDOS',
                'mensaje': 'El cuerpo de la petición no es un JSON válido.',
                'detalles': None,
            },
            status=400,
        )

    respuesta = exception_handler(exc, contexto)
    if respuesta is None:
        return None

    codigos = {404: 'NO_ENCONTRADO', 405: 'METODO_NO_PERMITIDO'}
    respuesta.data = {
        'codigo': codigos.get(respuesta.status_code, 'ERROR'),
        'mensaje': 'No se pudo completar la operación.',
        'detalles': None,
    }
    return respuesta
