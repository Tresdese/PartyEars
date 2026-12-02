import logging
import uuid
from datetime import datetime, timezone

from asgiref.sync import async_to_sync
from channels.layers import get_channel_layer
from django.db import transaction
from redis.exceptions import RedisError

logger = logging.getLogger(__name__)


def grupo_canal(party_id):
    return f'voz_{party_id}'


def grupo_usuario(party_id, usuario_id):
    return f'voz_{party_id}_{usuario_id}'


def sobre(tipo, datos):
    """Contrato 7.3. Voice changes carry no version: the client asks for the snapshot instead."""
    ahora = datetime.now(timezone.utc).isoformat(timespec='milliseconds').replace('+00:00', 'Z')
    return {'tipo': tipo, 'evento_id': str(uuid.uuid4()), 'datos': datos, 'version': None,
            'enviado_en': ahora}


def _publicar(party_id, mensaje):
    # Logging instead of failing: the change is already committed, and a client that misses
    # the event catches up with GET .../voz (contract 7.5).
    try:
        async_to_sync(get_channel_layer().group_send)(
            grupo_canal(party_id), {'type': 'voz.evento', 'mensaje': mensaje})
    except (RedisError, OSError):
        logger.exception('No se pudo avisar %s en la party %s', mensaje['tipo'], party_id)


def avisar(party_id, tipo, datos):
    mensaje = sobre(tipo, datos)
    transaction.on_commit(lambda: _publicar(party_id, mensaje))
