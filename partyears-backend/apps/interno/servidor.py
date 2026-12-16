"""Servidores gRPC de party y music: llamadas entre servicios y el catálogo para los clientes."""
import logging
import uuid
from concurrent import futures

import grpc
from django.db import close_old_connections
from google.protobuf import json_format
from rest_framework.exceptions import AuthenticationFailed

from apps.music.errores import ErrorApi as ErrorMusic
from apps.parties.autenticacion import usuario_del_token
from apps.parties.errores import ErrorApi as ErrorParty
from . import catalogo_pb2 as cat
from . import catalogo_pb2_grpc as cat_grpc
from . import partyears_pb2 as pb
from . import partyears_pb2_grpc as pb_grpc

logger = logging.getLogger(__name__)

# The HTTP status of contract 1.4 travels as a gRPC code plus the contract's own error code.
CODIGOS_GRPC = {
    400: grpc.StatusCode.INVALID_ARGUMENT,
    401: grpc.StatusCode.UNAUTHENTICATED,
    403: grpc.StatusCode.PERMISSION_DENIED,
    404: grpc.StatusCode.NOT_FOUND,
    410: grpc.StatusCode.FAILED_PRECONDITION,
}


def _atender(context, accion):
    """Usuario del token, errores del contrato y conexiones a la base, igual que una vista."""
    close_old_connections()
    try:
        cabecera = dict(context.invocation_metadata()).get('authorization', '')
        tipo, _, token = cabecera.partition(' ')
        if tipo.lower() != 'bearer' or not token:
            raise AuthenticationFailed()
        return accion(usuario_del_token(token))
    except AuthenticationFailed:
        _abortar(context, 401, 'TOKEN_INVALIDO',
                 'Tu sesión ya no es válida. Inicia sesión de nuevo.')
    except ValueError:
        _abortar(context, 400, 'DATOS_INVALIDOS', 'El identificador no es válido.')
    except (ErrorParty, ErrorMusic) as error:
        _abortar(context, error.estado, error.codigo, error.mensaje)
    finally:
        close_old_connections()


def _abortar(context, estado, codigo, mensaje):
    context.set_trailing_metadata((('codigo', codigo),))
    context.abort(CODIGOS_GRPC.get(estado, grpc.StatusCode.INTERNAL), mensaje)


class PartyServicer(pb_grpc.PartyServicer):

    def ConsultarParty(self, request, context):
        from apps.parties.servicios import consultar_party

        def consultar(usuario):
            party = consultar_party(usuario, uuid.UUID(request.party_id))
            return pb.EstadoParty(
                id=party['id'], nombre=party['nombre'], codigo=party['codigo'],
                version=party['version'], creada_en=party['creada_en'],
                finalizada_en=party['finalizada_en'], anfitrion_id=party['anfitrion_id'],
                miembros=[pb.Miembro(**miembro) for miembro in party['miembros']])
        return _atender(context, consultar)

    def ConsultarParticipaciones(self, request, context):
        from django.db.models import Q
        from django.utils.dateparse import parse_datetime

        from apps.parties.models import ParticipacionParty
        from apps.parties.servicios import fecha_iso

        def consultar(usuario):
            desde = parse_datetime(request.desde)
            if desde is None:
                raise ValueError(request.desde)
            participaciones = ParticipacionParty.objects.filter(
                Q(salida_en__isnull=True) | Q(salida_en__gte=desde), usuario_id=usuario.id)
            return pb.Participaciones(participaciones=[
                pb.Participacion(party_id=str(p.party_id), entrada_en=fecha_iso(p.entrada_en),
                                 salida_en=fecha_iso(p.salida_en))
                for p in participaciones])
        return _atender(context, consultar)


class MusicServicer(pb_grpc.MusicServicer):

    def ConsultarRecurso(self, request, context):
        from apps.music.servicios import obtener_detalle_recurso

        def consultar(_usuario):
            recurso = obtener_detalle_recurso(uuid.UUID(request.recurso_audio_id))
            return pb.Recurso(recurso_audio_id=recurso['recurso_audio_id'],
                              disponible=recurso['disponible'],
                              duracion_ms=recurso['duracion_ms'],
                              titulo=recurso['cancion']['titulo'],
                              artistas=[a['nombre'] for a in recurso['cancion']['artistas']])
        return _atender(context, consultar)


class CatalogoServicer(cat_grpc.CatalogoServicer):
    """Contratos 3.1 y 3.2 para los clientes: las mismas respuestas que REST, en Protocol Buffers."""

    def BuscarCanciones(self, request, context):
        from apps.music.servicios import buscar_canciones

        return _atender(context, lambda _usuario: json_format.ParseDict(
            buscar_canciones(consulta=request.q, pagina_raw=str(request.pagina or 1)),
            cat.PaginaCanciones()))

    def ConsultarRecurso(self, request, context):
        from apps.music.servicios import obtener_detalle_recurso

        return _atender(context, lambda _usuario: json_format.ParseDict(
            obtener_detalle_recurso(uuid.UUID(request.recurso_audio_id)), cat.DetalleRecurso()))


def crear_servidor(servicio, direccion, hilos=8):
    """Servidor sin arrancar; devuelve (servidor, puerto). Puerto 0 elige uno libre (pruebas)."""
    servidor = grpc.server(futures.ThreadPoolExecutor(max_workers=hilos))
    if servicio == 'party':
        pb_grpc.add_PartyServicer_to_server(PartyServicer(), servidor)
    else:
        pb_grpc.add_MusicServicer_to_server(MusicServicer(), servidor)
        cat_grpc.add_CatalogoServicer_to_server(CatalogoServicer(), servidor)
    # Insecure instead of TLS: it only listens on 127.0.0.1, like the Daphne replicas (RNF-05).
    puerto = servidor.add_insecure_port(direccion)
    return servidor, puerto
