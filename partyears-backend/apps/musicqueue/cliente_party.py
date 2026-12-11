import grpc
from django.conf import settings
from django.utils.dateparse import parse_datetime

from apps.interno import partyears_pb2 as pb
from apps.interno import partyears_pb2_grpc as pb_grpc
from apps.interno.cliente import canal, error_del_contrato, llamar, no_disponible
from apps.parties.errores import ErrorApi

# Errors from party that mean something to the user; anything else is party being down.
ERRORES_DE_PARTY = (401, 403, 404, 410)


def consultar_party(token, party_id):
    """Estado de la party (contrato 4.3) visto por el dueño del token."""
    # TODO(T-34): synchronous call instead of the replica fed by party.eventos that contract 5.2
    # describes; party already publishes its outbox, but queue has no consumer yet, so for the
    # MVP queue asks party on every operation and fails with 503 while party is down.
    try:
        party = llamar(pb_grpc.PartyStub(canal(settings.PARTY_GRPC)).ConsultarParty,
                       pb.ConsultaParty(party_id=str(party_id)), token,
                       settings.PARTY_GRPC)
    except grpc.RpcError as error:
        contrato = error_del_contrato(error)
        if contrato is None or contrato[0] not in ERRORES_DE_PARTY:
            raise no_disponible('la party')
        raise ErrorApi(*contrato)
    return {
        'id': party.id,
        'nombre': party.nombre,
        'codigo': party.codigo if party.HasField('codigo') else None,
        'version': party.version,
        'creada_en': party.creada_en,
        'finalizada_en': party.finalizada_en if party.HasField('finalizada_en') else None,
        'anfitrion_id': party.anfitrion_id,
        'cola_id': None,
        'miembros': [{
            'usuario_id': m.usuario_id,
            'nombre_usuario': m.nombre_usuario,
            'puede_aportar': m.puede_aportar,
            'puede_modificar_cola': m.puede_modificar_cola,
            'estado': m.estado,
            'conectado': m.conectado,
            'orden_ingreso': m.orden_ingreso if m.HasField('orden_ingreso') else None,
        } for m in party.miembros],
    }


def consultar_participaciones(token, desde):
    """Entradas y salidas del dueño del token en cada party desde esa fecha (contrato 5.4)."""
    try:
        respuesta = llamar(
            pb_grpc.PartyStub(canal(settings.PARTY_GRPC)).ConsultarParticipaciones,
            pb.ConsultaParticipaciones(desde=desde.isoformat()), token,
            settings.PARTY_GRPC)
    except grpc.RpcError as error:
        contrato = error_del_contrato(error)
        if contrato is None or contrato[0] not in ERRORES_DE_PARTY:
            raise no_disponible('tus parties')
        raise ErrorApi(*contrato)
    return [{
        'party_id': p.party_id,
        'entrada_en': parse_datetime(p.entrada_en),
        'salida_en': parse_datetime(p.salida_en) if p.HasField('salida_en') else None,
    } for p in respuesta.participaciones]
