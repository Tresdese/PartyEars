import uuid

import jwt
from django.conf import settings
from rest_framework.authentication import BaseAuthentication
from rest_framework.exceptions import AuthenticationFailed

from apps.users.revocacion import esta_revocada

class UsuarioToken:
    """Usuario que viene dentro del token. party no consulta a auth: confía en la firma."""

    is_authenticated = True
    is_anonymous = False

    def __init__(self, id, nombre_usuario, sesion_id):
        self.id = id
        self.nombre_usuario = nombre_usuario
        self.sesion_id = sesion_id


class JWTAuthentication(BaseAuthentication):
    def authenticate_header(self, request):
        return 'Bearer'

    def authenticate(self, request):
        cabecera = request.headers.get('Authorization', '')
        if not cabecera:
            return None

        partes = cabecera.split()
        if len(partes) != 2 or partes[0].lower() != 'bearer':
            raise AuthenticationFailed()

        return usuario_del_token(partes[1]), partes[1]


def usuario_del_token(token):
    """Usuario dentro de un token de acceso de auth; AuthenticationFailed si no vale."""
    try:
        contenido = jwt.decode(
            token,
            settings.JWT_CLAVE_PUBLICA,
            algorithms=['RS256'],
            options={'require': ['exp', 'sub']},
        )
        usuario_id = uuid.UUID(str(contenido['sub']))
    except (jwt.PyJWTError, ValueError):
        raise AuthenticationFailed()

    if esta_revocada(contenido.get('sid')):
        raise AuthenticationFailed()

    return UsuarioToken(usuario_id, contenido.get('nombre_usuario'), contenido.get('sid'))
