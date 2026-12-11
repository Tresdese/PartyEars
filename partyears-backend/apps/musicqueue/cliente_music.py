import grpc
from django.conf import settings

from apps.interno import partyears_pb2 as pb
from apps.interno import partyears_pb2_grpc as pb_grpc
from apps.interno.cliente import canal, error_del_contrato, llamar, no_disponible
from apps.parties.errores import ErrorApi


def _audio_no_disponible():
    return ErrorApi(410, 'AUDIO_NO_DISPONIBLE', 'Esta canción ya no está disponible.')


def _consultar_recurso(token, recurso_audio_id):
    """Metadatos del recurso de audio según music (contrato 3.2)."""
    try:
        return llamar(pb_grpc.MusicStub(canal(settings.MUSIC_GRPC)).ConsultarRecurso,
                      pb.ConsultaRecurso(recurso_audio_id=str(recurso_audio_id)), token,
                      settings.MUSIC_GRPC)
    except grpc.RpcError as error:
        contrato = error_del_contrato(error)
        if contrato is not None and contrato[0] == 404:
            raise _audio_no_disponible()
        raise no_disponible('la canción')


def exigir_audio_disponible(token, recurso_audio_id):
    """410 AUDIO_NO_DISPONIBLE si music no tiene el recurso o lo marcó no disponible."""
    if not _consultar_recurso(token, recurso_audio_id).disponible:
        raise _audio_no_disponible()


def duracion_recurso(token, recurso_audio_id):
    """Duración en ms del recurso de audio según music."""
    return _consultar_recurso(token, recurso_audio_id).duracion_ms


def recurso_para_estadisticas(token, recurso_audio_id):
    """Título, artistas y duración del recurso (contrato 5.4); None si music ya no lo tiene."""
    try:
        recurso = _consultar_recurso(token, recurso_audio_id)
    except ErrorApi as error:
        if error.codigo == 'AUDIO_NO_DISPONIBLE':
            return None
        raise
    return {'titulo': recurso.titulo, 'artistas': list(recurso.artistas),
            'duracion_ms': recurso.duracion_ms}
