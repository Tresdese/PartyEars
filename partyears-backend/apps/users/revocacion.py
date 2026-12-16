"""Sesiones cerradas que los demás servicios deben rechazar (RF-04, contrato 1.3).

Los servicios validan el JWT sin llamar a auth, así que un token sigue valiendo hasta su exp
aunque la sesión se cierre. auth anota aquí el sid al cerrar sesión, y los demás lo consultan.
Sin modelos: lo importan servicios que no tienen la app users instalada.
"""
import logging

from asgiref.sync import async_to_sync
from channels.layers import get_channel_layer
from django.core.cache import cache

logger = logging.getLogger(__name__)


def grupo_sesion(sesion_id):
    """Grupo del channel layer con los WebSocket abiertos con tokens de esa sesión."""
    return f'sesion_{sesion_id}'


def revocar(sesion_ids, segundos):
    """auth, al cerrar sesión: rechazar esos sid y cerrar sus WebSocket (4001)."""
    try:
        for sesion_id in sesion_ids:
            cache.set(f'sesion_revocada:{sesion_id}', True, segundos)
            async_to_sync(get_channel_layer().group_send)(grupo_sesion(sesion_id),
                                                          {'type': 'sesion.revocada'})
    except Exception:
        # Logged instead of raised: the session is already closed in auth's database, and
        # without Redis the token still dies at its exp, at most DURACION_TOKEN_ACCESO later.
        logger.exception('No se pudo avisar la revocación de las sesiones %s', sesion_ids)


def esta_revocada(sesion_id):
    if not sesion_id:
        return False
    try:
        return cache.get(f'sesion_revocada:{sesion_id}') is not None
    except Exception:
        # Accepting instead of rejecting when Redis is down: rejecting would log everyone out
        # of every service, while the risk is a closed session living until its exp (5 min).
        logger.exception('No se pudo consultar si la sesión %s fue revocada', sesion_id)
        return False
