import time
import uuid

import jwt
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import rsa
from django.db import connection

# A key pair of its own instead of party's test helpers: those import party's models, which
# do not exist in the streaming service.
_PRIVADA = rsa.generate_private_key(public_exponent=65537, key_size=2048)
CLAVE_PUBLICA = _PRIVADA.public_key().public_bytes(
    serialization.Encoding.PEM, serialization.PublicFormat.SubjectPublicKeyInfo).decode()


def hacer_token(usuario_id, vence_en=300, sid=None):
    ahora = int(time.time())
    return jwt.encode({'sub': str(usuario_id), 'sid': sid or str(uuid.uuid4()), 'iat': ahora,
                       'exp': ahora + vence_en},
                      _PRIVADA, algorithm='RS256')


def party_simulada(anfitrion_id, *oyentes):
    miembros = [anfitrion_id, *oyentes]
    return {'id': str(uuid.uuid4()), 'anfitrion_id': str(anfitrion_id),
            'miembros': [{'usuario_id': str(m), 'estado': 'habilitado', 'conectado': True}
                         for m in miembros]}


def vaciar_tablas_streaming():
    # TRUNCATE instead of relying on Django: it does not flush unmanaged tables between tests.
    with connection.cursor() as cursor:
        cursor.execute('TRUNCATE streaming.canal_voz, streaming.sesion_voz, '
                       'streaming.publicacion_audio, streaming.restriccion_voz CASCADE')
