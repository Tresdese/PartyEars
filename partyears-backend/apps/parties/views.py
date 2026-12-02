import re
import uuid
from rest_framework.response import Response
from rest_framework.views import APIView
from .errores import ErrorApi, datos_invalidos
from .servicios import (OPERACION_EXPULSAR, OPERACION_FINALIZAR, OPERACION_PERMISOS,
                        OPERACION_REHABILITAR, OPERACION_SALIR, OPERACION_TRANSFERIR,
                        cambiar_permisos, consultar_party, crear_party, enviar_mensaje,
                        expulsar_miembro, finalizar_party, leer_clave_idempotencia,
                        listar_mensajes, party_actual, rehabilitar_miembro, salir_party,
                        transferir_anfitrion, unirse_party)

FORMATO_CODIGO = re.compile(r'^[A-Z0-9]{6}$')

LONGITUD_MAXIMA_NOMBRE = 100
BYTES_MAXIMOS_MENSAJE = 4096
LIMITE_MENSAJES = 50
LIMITE_MAXIMO_MENSAJES = 100

def validar_creacion(cuerpo):
    if not isinstance(cuerpo, dict):
        raise datos_invalidos('El cuerpo de la petición debe ser un objeto JSON.')

    nombre = cuerpo.get('nombre')
    nombre = nombre.strip() if isinstance(nombre, str) else ''
    if not nombre:
        raise datos_invalidos('Ponle un nombre a la party.', 'nombre', ['Este campo es obligatorio.'])
    if len(nombre) > LONGITUD_MAXIMA_NOMBRE:
        raise datos_invalidos('El nombre de la party es demasiado largo.', 'nombre', [f'Máximo {LONGITUD_MAXIMA_NOMBRE} caracteres.'])

    recurso = cuerpo.get('recurso_audio_id_inicial')
    if recurso is not None:
        try:
            recurso = str(uuid.UUID(str(recurso)))
        except ValueError:
            raise datos_invalidos('La canción inicial no es válida.', 'recurso_audio_id_inicial', ['Debe ser un UUID o null.'])

    return nombre, recurso

class PartiesView(APIView):
    """POST /api/v1/party/parties (RF-06, RF-07)."""

    def post(self, request):
        clave = leer_clave_idempotencia(request.headers.get('Idempotency-Key'))
        nombre, recurso = validar_creacion(request.data)
        estado, codigo_http = crear_party(request.user, nombre, recurso, clave)
        return Response(estado, status=codigo_http)


class PartyActualView(APIView):
    """GET /api/v1/party/parties/actual."""

    def get(self, request):
        estado = party_actual(request.user)
        if estado is None:
            return Response(status=204)
        return Response(estado)


def validar_codigo(cuerpo):
    codigo = cuerpo.get('codigo') if isinstance(cuerpo, dict) else None
    if not isinstance(codigo, str):
        raise datos_invalidos('Escribe el código de la party.', 'codigo',
                              ['Este campo es obligatorio.'])
    # Normalizing instead of rejecting: people type the code by hand, with lowercase or spaces.
    codigo = codigo.strip().upper()
    if not FORMATO_CODIGO.match(codigo):
        raise ErrorApi(404, 'CODIGO_INVALIDO', 'Ese código no corresponde a ninguna party.')
    return codigo


class UnirseView(APIView):
    """POST /api/v1/party/parties/unirse (RF-08, RF-36)."""

    def post(self, request):
        clave = leer_clave_idempotencia(request.headers.get('Idempotency-Key'))
        codigo = validar_codigo(request.data)
        estado, codigo_http = unirse_party(request.user, codigo, clave)
        return Response(estado, status=codigo_http)


class PartyView(APIView):
    """GET /api/v1/party/parties/{party_id} (RF-09)."""

    def get(self, request, party_id):
        return Response(consultar_party(request.user, party_id))


def validar_permisos(cuerpo):
    if not isinstance(cuerpo, dict):
        raise datos_invalidos('El cuerpo de la petición debe ser un objeto JSON.')
    for campo in ('puede_aportar', 'puede_modificar_cola'):
        if not isinstance(cuerpo.get(campo), bool):
            raise datos_invalidos('Indica cada permiso como true o false.', campo,
                                  ['Debe ser true o false.'])
    return cuerpo['puede_aportar'], cuerpo['puede_modificar_cola'], validar_version(cuerpo)


def validar_version(cuerpo):
    version = cuerpo.get('version_esperada') if isinstance(cuerpo, dict) else None
    # bool excluded on purpose: in Python True is an int, and JSON true is not a version.
    if not isinstance(version, int) or isinstance(version, bool) or version < 0:
        raise datos_invalidos('Falta la versión de la party que estás viendo.',
                              'version_esperada', ['Debe ser un entero.'])
    return version


class PermisosView(APIView):
    """PUT /api/v1/party/parties/{party_id}/miembros/{usuario_id}/permisos (RF-17, RF-18)."""
    operaciones = {'PUT': OPERACION_PERMISOS}

    def put(self, request, party_id, usuario_id):
        clave = leer_clave_idempotencia(request.headers.get('Idempotency-Key'))
        puede_aportar, puede_modificar_cola, version = validar_permisos(request.data)
        resultado, codigo_http = cambiar_permisos(request.user, party_id, usuario_id,
                                                  puede_aportar, puede_modificar_cola, version,
                                                  clave)
        return Response(resultado, status=codigo_http)


class SalirView(APIView):
    """POST /api/v1/party/parties/{party_id}/salir (RF-19, RF-22)."""
    operaciones = {'POST': OPERACION_SALIR}

    def post(self, request, party_id):
        clave = leer_clave_idempotencia(request.headers.get('Idempotency-Key'))
        _, codigo_http = salir_party(request.user, party_id, clave)
        return Response(status=codigo_http)


class FinalizarView(APIView):
    """POST /api/v1/party/parties/{party_id}/finalizar (RF-20)."""
    operaciones = {'POST': OPERACION_FINALIZAR}

    def post(self, request, party_id):
        clave = leer_clave_idempotencia(request.headers.get('Idempotency-Key'))
        _, codigo_http = finalizar_party(request.user, party_id, clave)
        return Response(status=codigo_http)


class ExpulsarView(APIView):
    """POST /api/v1/party/parties/{party_id}/miembros/{usuario_id}/expulsar (RF-30)."""
    servicio = staticmethod(expulsar_miembro)
    operaciones = {'POST': OPERACION_EXPULSAR}

    def post(self, request, party_id, usuario_id):
        clave = leer_clave_idempotencia(request.headers.get('Idempotency-Key'))
        version = validar_version(request.data)
        _, codigo_http = self.servicio(request.user, party_id, usuario_id, version, clave)
        return Response(status=codigo_http)


class RehabilitarView(ExpulsarView):
    """POST /api/v1/party/parties/{party_id}/miembros/{usuario_id}/rehabilitar (RF-30)."""
    servicio = staticmethod(rehabilitar_miembro)
    operaciones = {'POST': OPERACION_REHABILITAR}


class AnfitrionView(APIView):
    """POST /api/v1/party/parties/{party_id}/anfitrion (RF-31)."""
    operaciones = {'POST': OPERACION_TRANSFERIR}

    def post(self, request, party_id):
        clave = leer_clave_idempotencia(request.headers.get('Idempotency-Key'))
        version = validar_version(request.data)
        try:
            destinatario = uuid.UUID(str(request.data.get('usuario_id')))
        except ValueError:
            raise datos_invalidos('Elige a quién pasarle el cargo.', 'usuario_id',
                                  ['Debe ser un UUID.'])
        _, codigo_http = transferir_anfitrion(request.user, party_id, destinatario, version, clave)
        return Response(status=codigo_http)


def validar_mensaje(cuerpo):
    contenido = cuerpo.get('contenido') if isinstance(cuerpo, dict) else None
    if not isinstance(contenido, str) or not contenido.strip():
        raise datos_invalidos('Escribe un mensaje.', 'contenido', ['Este campo es obligatorio.'])
    # Rejected here instead of in PostgreSQL: a text column refuses NUL with a 500.
    if '\x00' in contenido:
        raise datos_invalidos('El mensaje tiene caracteres no válidos.', 'contenido',
                              ['No puede contener el carácter nulo.'])
    try:
        tamano = len(contenido.encode('utf-8'))
    except UnicodeEncodeError:
        # JSON accepts a lone surrogate such as "\ud800"; it is not valid UTF-8 text.
        raise datos_invalidos('El mensaje tiene caracteres no válidos.', 'contenido',
                              ['Debe ser texto Unicode válido.'])
    if tamano > BYTES_MAXIMOS_MENSAJE:
        raise datos_invalidos('El mensaje es demasiado largo.', 'contenido',
                              [f'Máximo {BYTES_MAXIMOS_MENSAJE} bytes.'])
    return contenido


def validar_paginacion(parametros):
    try:
        limite = int(parametros.get('limite', LIMITE_MENSAJES))
        antes_de = parametros.get('antes_de')
        antes_de = None if antes_de is None else int(antes_de)
    except ValueError:
        raise datos_invalidos('La página de mensajes no es válida.')
    if not 1 <= limite <= LIMITE_MAXIMO_MENSAJES:
        raise datos_invalidos('La página de mensajes no es válida.', 'limite',
                              [f'Entre 1 y {LIMITE_MAXIMO_MENSAJES}.'])
    if antes_de is not None and antes_de < 1:
        raise datos_invalidos('La página de mensajes no es válida.', 'antes_de',
                              ['Debe ser un id de mensaje.'])
    return antes_de, limite


class MensajesView(APIView):
    """GET y POST /api/v1/party/parties/{party_id}/mensajes (RF-26)."""

    def get(self, request, party_id):
        antes_de, limite = validar_paginacion(request.query_params)
        return Response(listar_mensajes(request.user, party_id, antes_de, limite))

    def post(self, request, party_id):
        contenido = validar_mensaje(request.data)
        return Response(enviar_mensaje(request.user, party_id, contenido), status=201)
