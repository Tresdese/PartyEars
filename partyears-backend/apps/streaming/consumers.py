import asyncio
import json
import logging
import time
import uuid

import jwt
from channels.db import database_sync_to_async
from channels.generic.websocket import AsyncWebsocketConsumer
from django.conf import settings

from apps.musicqueue.cliente_party import consultar_party
from apps.parties.errores import ErrorApi
from apps.users.revocacion import grupo_sesion
from .eventos import grupo_canal, grupo_usuario, sobre
from .servicios import BLOQUEO, cerrar_por_party, esta_bloqueado, esta_en_canal, salir

logger = logging.getLogger(__name__)

# Contract 7.2 closing codes for each answer party gives about the membership.
CIERRES_DE_PARTY = {401: 4001, 403: 4003, 404: 4004, 410: 4010}
# Closing code for "party did not answer": not in the contract, the client just reconnects.
CIERRE_PARTY_CAIDA = 1011
# party events that take someone out of the party, and so out of the voice channel.
SALIDAS_DE_PARTY = ('miembro.salida', 'miembro.expulsado', 'miembro.desconectado')

# shortcut: per-process registry, wrong with more than one Daphne worker; move it to Redis if
# the streaming WebSocket ever runs on several processes (same as party's).
_conexiones = {}


def _es_uuid(texto):
    try:
        uuid.UUID(str(texto))
    except ValueError:
        return False
    return True


def _comprobar_acceso(token, party_id, usuario_id):
    """Código de cierre del contrato 7.2, o None si puede estar en el WebSocket de voz."""
    try:
        consultar_party(token, party_id)
    except ErrorApi as error:
        return CIERRES_DE_PARTY.get(error.estado, CIERRE_PARTY_CAIDA)
    if esta_bloqueado(party_id, usuario_id):
        return 4003
    return None


class StreamingConsumer(AsyncWebsocketConsumer):
    """WebSocket de streaming (contrato 7.1): eventos de voz y señalización WebRTC."""

    async def connect(self):
        self.usuario_id = None
        self.party_id = str(self.scope['url_route']['kwargs']['party_id'])
        self.vencimiento = None
        self.grupo_sesion = None
        await self.accept()
        self.cronometro = asyncio.create_task(self.esperar_autenticacion())

    async def receive(self, text_data=None, bytes_data=None):
        try:
            mensaje = json.loads(text_data)
        except (TypeError, ValueError):
            await self.close(code=4001)
            return
        if not isinstance(mensaje, dict):
            await self.close(code=4001)
            return

        if mensaje.get('tipo') == 'autenticar':
            self.cronometro.cancel()
            await self.autenticar(mensaje)
        elif not self.esta_autenticado():
            await self.close(code=4001)
        elif mensaje.get('tipo') == 'voz.senal':
            await self.reenviar_senal(mensaje.get('datos'))

    async def disconnect(self, code):
        self.cronometro.cancel()
        if self.vencimiento is not None:
            self.vencimiento.cancel()
        if not self.esta_autenticado():
            return
        for grupo in self.grupos():
            await self.channel_layer.group_discard(grupo, self.channel_name)
        if self.grupo_sesion is not None:
            await self.channel_layer.group_discard(self.grupo_sesion, self.channel_name)
        sockets = _conexiones.get((self.party_id, self.usuario_id), set())
        sockets.discard(self)
        if sockets:
            return
        _conexiones.pop((self.party_id, self.usuario_id), None)
        # Closing the voice session with the last socket instead of waiting: without the
        # socket nobody can reach this user's peer connections, so others would keep a ghost.
        try:
            await database_sync_to_async(salir)(self.party_id, self.usuario_id)
        except Exception:
            logger.exception('No se pudo cerrar la voz de %s en la party %s',
                             self.usuario_id, self.party_id)

    def esta_autenticado(self):
        return self.usuario_id is not None

    def grupos(self):
        # party's group too: its exits and its end must close the voice (see evento).
        return (grupo_canal(self.party_id), grupo_usuario(self.party_id, self.usuario_id),
                f'party_{self.party_id}')

    async def esperar_autenticacion(self):
        await asyncio.sleep(settings.WS_TIEMPO_AUTENTICAR)
        if not self.esta_autenticado():
            await self.close(code=4008)

    async def cerrar_al_vencer(self, exp):
        await asyncio.sleep(max(exp - time.time(), 0))
        await self.close(code=4001)

    async def autenticar(self, mensaje):
        datos = mensaje.get('datos')
        token = datos.get('token', '') if isinstance(datos, dict) else ''
        try:
            contenido = jwt.decode(token, settings.JWT_CLAVE_PUBLICA,
                                   # Pinning the algorithm rejects 'alg: none' tokens and
                                   # HS256 tokens signed with the public key.
                                   algorithms=['RS256'], options={'require': ['exp', 'sub']})
        except jwt.InvalidTokenError:
            await self.close(code=4001)
            return

        if not _es_uuid(contenido['sub']):
            await self.close(code=4001)
            return
        # Normalized because party's events carry lowercase ids and are compared with this one.
        usuario_id = str(uuid.UUID(str(contenido['sub'])))
        # Same user instead of any valid token: renewing must not let a connection change owner.
        if self.esta_autenticado() and usuario_id != self.usuario_id:
            await self.close(code=4001)
            return

        cierre = await database_sync_to_async(_comprobar_acceso)(token, self.party_id,
                                                                 usuario_id)
        if cierre is not None:
            await self.close(code=cierre)
            return

        if not self.esta_autenticado():
            self.usuario_id = usuario_id
            _conexiones.setdefault((self.party_id, usuario_id), set()).add(self)
            for grupo in self.grupos():
                await self.channel_layer.group_add(grupo, self.channel_name)
        # Party already rejected a revoked sid in _comprobar_acceso; this closes the socket
        # when the session is revoked later. Renewing brings a new sid, so the group changes.
        nuevo = grupo_sesion(contenido['sid']) if contenido.get('sid') else None
        if nuevo != self.grupo_sesion:
            if self.grupo_sesion is not None:
                await self.channel_layer.group_discard(self.grupo_sesion, self.channel_name)
            if nuevo is not None:
                await self.channel_layer.group_add(nuevo, self.channel_name)
            self.grupo_sesion = nuevo
        if self.vencimiento is not None:
            self.vencimiento.cancel()
        self.vencimiento = asyncio.create_task(self.cerrar_al_vencer(contenido['exp']))
        await self.send(text_data=json.dumps({'tipo': 'autenticado',
                                              'datos': {'version': None}}))

    async def sesion_revocada(self, mensaje):
        # RF-04: logging out takes the person out of voice now, not at the token's exp.
        await self.close(code=4001)

    async def reenviar_senal(self, datos):
        """Contrato 7.6: reenvía SDP o candidatos ICE a `para`, si ambos están en el canal."""
        if not isinstance(datos, dict) or not _es_uuid(datos.get('para')):
            return
        para = str(uuid.UUID(str(datos['para'])))
        # Blocked users have no open session (a block closes it), so this covers RF-29 too.
        dentro = await database_sync_to_async(
            lambda: esta_en_canal(self.party_id, self.usuario_id)
            and esta_en_canal(self.party_id, para))()
        if not dentro:
            return
        senal = {clave: datos[clave] for clave in ('sdp', 'candidato') if clave in datos}
        senal.update({'para': para, 'de': self.usuario_id})
        await self.channel_layer.group_send(grupo_usuario(self.party_id, para),
                                            {'type': 'voz.evento',
                                             'mensaje': sobre('voz.senal', senal)})

    async def voz_evento(self, mensaje):
        evento = mensaje['mensaje']
        await self.send(text_data=json.dumps(evento))
        datos = evento['datos']
        es_mi_bloqueo = (evento['tipo'] == 'voz.restriccion' and datos['tipo'] == BLOQUEO
                         and datos['activa'] and datos['usuario_id'] == self.usuario_id)
        if es_mi_bloqueo:
            await self.close(code=4003)

    async def evento(self, mensaje):
        """Eventos de party: no se reenvían, solo cierran la voz de quien ya no está."""
        # TODO(T-41): reacting through party's Redis group instead of consuming party.eventos
        # with the evento_entrada inbox; a party event sent while no voice socket is open is
        # not seen, and that session stays open until its owner leaves the voice.
        evento = mensaje['mensaje']
        if evento['tipo'] == 'party.finalizada':
            await database_sync_to_async(cerrar_por_party)(self.party_id)
            await self.close(code=4010)
        elif evento['tipo'] in SALIDAS_DE_PARTY:
            saliente = str(evento['datos'].get('usuario_id', '')).lower()
            await database_sync_to_async(cerrar_por_party)(self.party_id, saliente)
            if saliente == self.usuario_id:
                await self.close(code=4003)
