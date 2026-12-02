"""Archivo técnico del chat al finalizar la party (RF-33, especificación de BD 3.3)."""
import hashlib
import json
import logging

import zstandard
from django.db import connection, transaction

from .models import MensajeChat, Party

logger = logging.getLogger(__name__)

# BD specification 3.3 and the CHECK on archivo_chat.bytes_originales.
BYTES_MAXIMOS_BLOQUE = 4 * 1024 * 1024


class ArchivoInvalido(Exception):
    """El bloque comprimido no reproduce los mensajes: se conservan los originales."""


def fecha_iso(valor):
    return valor.isoformat(timespec='milliseconds').replace('+00:00', 'Z')


def serializar(mensaje):
    # JSON Lines instead of one JSON array: a block is built and checked message by message.
    return (json.dumps({
        'id': mensaje.id,
        'autor_id': str(mensaje.miembro.usuario_id),
        'nombre_usuario': mensaje.miembro.nombre_usuario,
        'contenido': mensaje.contenido,
        'creado_en': fecha_iso(mensaje.creado_en),
    }, ensure_ascii=False, separators=(',', ':')) + '\n').encode('utf-8')


def leer_bloque(contenido_zstd):
    """Mensajes de un bloque archivado, en orden."""
    original = zstandard.ZstdDecompressor().decompress(contenido_zstd)
    # Splitting on b'\n' instead of splitlines(): a message may contain U+2028 or U+0085,
    # which splitlines() also treats as line ends. Every record ends with '\n'.
    return [json.loads(linea) for linea in original.split(b'\n')[:-1]]


def verificar(original, comprimido, huella, ids):
    if zstandard.ZstdDecompressor().decompress(comprimido) != original:
        raise ArchivoInvalido('El bloque descomprimido no coincide con los mensajes.')
    if [mensaje['id'] for mensaje in leer_bloque(comprimido)] != ids:
        raise ArchivoInvalido('El bloque no tiene los mismos mensajes, en el mismo orden.')
    if hashlib.sha256(comprimido).digest() != huella:
        raise ArchivoInvalido('La huella SHA-256 no corresponde al bloque.')


def _siguiente_numero(party_id):
    with connection.cursor() as cursor:
        cursor.execute('SELECT COALESCE(MAX(numero_bloque), 0) + 1 FROM party.archivo_chat '
                       'WHERE party_id = %s', [party_id])
        return cursor.fetchone()[0]


@transaction.atomic
def _archivar_bloque(party_id):
    """Archiva el siguiente bloque y borra sus originales. Devuelve cuántos mensajes archivó."""
    # Locking the party instead of trusting the caller: two archivers at once (the finalization
    # and a restart) must not both take the same messages.
    party = Party.objects.select_for_update().get(id=party_id)
    if party.finalizada_en is None:
        return 0

    lineas, ids, tamano = [], [], 0
    pendientes = (MensajeChat.objects.filter(miembro__party_id=party_id)
                  .select_related('miembro').order_by('id'))
    for mensaje in pendientes.iterator():
        linea = serializar(mensaje)
        if ids and tamano + len(linea) > BYTES_MAXIMOS_BLOQUE:
            break
        lineas.append(linea)
        ids.append(mensaje.id)
        tamano += len(linea)
    if not ids:
        return 0

    original = b''.join(lineas)
    comprimido = zstandard.ZstdCompressor().compress(original)
    huella = hashlib.sha256(comprimido).digest()
    verificar(original, comprimido, huella, ids)

    with connection.cursor() as cursor:
        cursor.execute(
            'INSERT INTO party.archivo_chat (party_id, numero_bloque, mensaje_inicial, '
            'mensaje_final, mensajes, bytes_originales, contenido_zstd, sha256) '
            'VALUES (%s, %s, %s, %s, %s, %s, %s, %s)',
            [party_id, _siguiente_numero(party_id), ids[0], ids[-1], len(ids), len(original),
             comprimido, huella])
    MensajeChat.objects.filter(id__in=ids).delete()
    return len(ids)


def archivar_chat(party_id):
    """Archiva todos los mensajes que le queden a una party finalizada. Se puede repetir."""
    while _archivar_bloque(party_id):
        pass


def archivar_chats_pendientes():
    """Reintento al arrancar: parties finalizadas con mensajes sin archivar. Devuelve cuántas."""
    party_ids = set(MensajeChat.objects.filter(miembro__party__finalizada_en__isnull=False)
                    .values_list('miembro__party_id', flat=True))
    for party_id in party_ids:
        try:
            archivar_chat(party_id)
        except Exception:
            # Logged instead of raised: this runs before party starts, and one party whose
            # chat cannot be archived must not keep the whole service down.
            logger.exception('No se pudo archivar el chat de la party %s', party_id)
    return len(party_ids)
