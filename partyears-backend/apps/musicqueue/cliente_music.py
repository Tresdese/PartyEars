import json
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen

from django.conf import settings

from apps.parties.errores import ErrorApi
from .cliente_party import TIEMPO_ESPERA_S


def _servicio_no_disponible():
    return ErrorApi(503, 'SERVICIO_NO_DISPONIBLE',
                    'No se pudo comprobar la canción. Intenta de nuevo en unos segundos.')


def _audio_no_disponible():
    return ErrorApi(410, 'AUDIO_NO_DISPONIBLE', 'Esta canción ya no está disponible.')


def _consultar_recurso(token, recurso_audio_id):
    """Metadatos del recurso de audio según music (contrato 3.2)."""
    peticion = Request(f'{settings.MUSIC_URL}/api/v1/music/recursos/{recurso_audio_id}',
                       headers={'Authorization': f'Bearer {token}'})
    try:
        with urlopen(peticion, timeout=TIEMPO_ESPERA_S) as respuesta:
            datos = json.load(respuesta)
    except HTTPError as error:
        raise _audio_no_disponible() if error.code == 404 else _servicio_no_disponible()
    except (URLError, TimeoutError, ValueError):
        raise _servicio_no_disponible()
    if not isinstance(datos, dict):
        raise _servicio_no_disponible()
    return datos


def exigir_audio_disponible(token, recurso_audio_id):
    """410 AUDIO_NO_DISPONIBLE si music no tiene el recurso o lo marcó no disponible."""
    if _consultar_recurso(token, recurso_audio_id).get('disponible') is not True:
        raise _audio_no_disponible()


def duracion_recurso(token, recurso_audio_id):
    """Duración en ms del recurso de audio según music."""
    try:
        return int(_consultar_recurso(token, recurso_audio_id)['duracion_ms'])
    except (KeyError, TypeError, ValueError):
        raise _servicio_no_disponible()
