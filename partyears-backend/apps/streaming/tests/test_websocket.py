import uuid
from unittest import IsolatedAsyncioTestCase
from unittest.mock import patch

from asgiref.sync import sync_to_async
from channels.db import database_sync_to_async
from channels.layers import get_channel_layer
from channels.routing import URLRouter
from channels.testing import WebsocketCommunicator
from django.test import override_settings

from apps.parties.errores import ErrorApi
from apps.parties.eventos import publicar as publicar_en_party
from apps.streaming.models import SesionVoz
from apps.streaming.routing import websocket_urlpatterns
from apps.streaming.servicios import entrar, restringir
from apps.users.revocacion import revocar
from .utilidades import CLAVE_PUBLICA, hacer_token, party_simulada, vaciar_tablas_streaming


# Not SimpleTestCase: Django never calls asyncTearDown, so connections would leak between tests.
class WebSocketVozTests(IsolatedAsyncioTestCase):

    async def asyncSetUp(self):
        ajustes = override_settings(
            JWT_CLAVE_PUBLICA=CLAVE_PUBLICA,
            WS_TIEMPO_AUTENTICAR=0.3,
            CHANNEL_LAYERS={'default': {'BACKEND': 'channels.layers.InMemoryChannelLayer'}},
        )
        ajustes.enable()
        self.addCleanup(ajustes.disable)
        self.anfitrion_id = uuid.uuid4()
        self.oyente_id = uuid.uuid4()
        self.party = party_simulada(self.anfitrion_id, self.oyente_id)
        self.party_id = self.party['id']
        simulada = patch('apps.streaming.consumers.consultar_party', return_value=self.party)
        self.consultar_party = simulada.start()
        self.addCleanup(simulada.stop)
        self.abiertos = []

    async def asyncTearDown(self):
        for cliente in self.abiertos:
            await cliente.disconnect()
        await database_sync_to_async(vaciar_tablas_streaming)()

    async def test_cerrar_sesion_saca_de_la_voz(self):
        sid = str(uuid.uuid4())
        cliente = WebsocketCommunicator(URLRouter(websocket_urlpatterns),
                                        f'/ws/v1/streaming/parties/{self.party_id}/')
        await cliente.connect()
        self.abiertos.append(cliente)
        await cliente.send_json_to({'tipo': 'autenticar',
                                    'datos': {'token': hacer_token(self.oyente_id, sid=sid)}})
        self.assertEqual((await cliente.receive_json_from(timeout=1))['tipo'], 'autenticado')
        await sync_to_async(revocar)([sid], 60)
        salida = await cliente.receive_output(timeout=1)
        self.assertEqual((salida['type'], salida.get('code')), ('websocket.close', 4001))

    async def conectar(self, usuario_id):
        cliente = WebsocketCommunicator(URLRouter(websocket_urlpatterns),
                                        f'/ws/v1/streaming/parties/{self.party_id}/')
        conectado, _ = await cliente.connect()
        self.assertTrue(conectado)
        self.abiertos.append(cliente)
        await cliente.send_json_to({'tipo': 'autenticar',
                                    'datos': {'token': hacer_token(usuario_id)}})
        return cliente

    async def conectar_autenticado(self, usuario_id):
        cliente = await self.conectar(usuario_id)
        self.assertEqual(await cliente.receive_json_from(timeout=1),
                         {'tipo': 'autenticado', 'datos': {'version': None}})
        return cliente

    async def entrar_al_canal(self, usuario_id):
        await database_sync_to_async(entrar)(self.party_id, usuario_id)

    async def recibir_tipo(self, cliente, tipo):
        """Salta los eventos de otros tipos hasta llegar a `tipo`."""
        while True:
            evento = await cliente.receive_json_from(timeout=1)
            if evento['tipo'] == tipo:
                return evento

    async def tipos_recibidos(self, cliente):
        tipos = []
        while not await cliente.receive_nothing(timeout=0.3):
            tipos.append((await cliente.receive_json_from())['tipo'])
        return tipos

    async def codigo_de_cierre(self, cliente):
        while True:
            salida = await cliente.receive_output(timeout=1)
            if salida['type'] == 'websocket.close':
                return salida.get('code')

    async def sesiones_abiertas(self):
        return await database_sync_to_async(
            lambda: set(SesionVoz.objects.filter(desconectado_en__isnull=True)
                        .values_list('usuario_id', flat=True)))()

    async def test_miembro_se_autentica(self):
        await self.conectar_autenticado(self.oyente_id)

    async def test_cierres_segun_lo_que_responde_party(self):
        casos = [(403, 4003), (404, 4004), (410, 4010), (503, 1011)]
        for estado, cierre in casos:
            with self.subTest(estado=estado):
                self.consultar_party.side_effect = ErrorApi(estado, 'X', 'x')
                cliente = await self.conectar(self.oyente_id)
                self.assertEqual(await self.codigo_de_cierre(cliente), cierre)

    async def test_bloqueado_cierra_4003(self):
        await database_sync_to_async(restringir)(self.party, self.anfitrion_id,
                                                 str(self.oyente_id), 'bloqueo', None)
        cliente = await self.conectar(self.oyente_id)
        self.assertEqual(await self.codigo_de_cierre(cliente), 4003)

    async def test_sin_autenticar_a_tiempo_cierra_4008(self):
        cliente = WebsocketCommunicator(URLRouter(websocket_urlpatterns),
                                        f'/ws/v1/streaming/parties/{self.party_id}/')
        await cliente.connect()
        self.abiertos.append(cliente)
        self.assertEqual(await self.codigo_de_cierre(cliente), 4008)

    async def test_senal_llega_solo_al_destinatario_con_el_remitente(self):
        anfitrion = await self.conectar_autenticado(self.anfitrion_id)
        oyente = await self.conectar_autenticado(self.oyente_id)
        await self.entrar_al_canal(self.anfitrion_id)
        await self.entrar_al_canal(self.oyente_id)

        await anfitrion.send_json_to({'tipo': 'voz.senal', 'datos': {
            'para': str(self.oyente_id), 'sdp': 'v=0 oferta', 'de': 'falsificado'}})
        senal = await self.recibir_tipo(oyente, 'voz.senal')
        self.assertEqual(senal['datos'], {'para': str(self.oyente_id), 'sdp': 'v=0 oferta',
                                          'de': str(self.anfitrion_id)})

    async def test_no_reenvia_senal_a_quien_no_esta_en_el_canal(self):
        anfitrion = await self.conectar_autenticado(self.anfitrion_id)
        oyente = await self.conectar_autenticado(self.oyente_id)
        await self.entrar_al_canal(self.anfitrion_id)

        await anfitrion.send_json_to({'tipo': 'voz.senal', 'datos': {
            'para': str(self.oyente_id), 'candidato': {'candidate': 'x'}}})
        self.assertNotIn('voz.senal', await self.tipos_recibidos(oyente))

    async def test_bloquear_cierra_el_socket_del_bloqueado(self):
        oyente = await self.conectar_autenticado(self.oyente_id)
        await self.entrar_al_canal(self.oyente_id)
        await database_sync_to_async(restringir)(self.party, self.anfitrion_id,
                                                 str(self.oyente_id), 'bloqueo', None)
        self.assertEqual(await self.codigo_de_cierre(oyente), 4003)
        self.assertEqual(await self.sesiones_abiertas(), set())

    async def test_fin_de_la_party_cierra_la_voz(self):
        oyente = await self.conectar_autenticado(self.oyente_id)
        await self.entrar_al_canal(self.oyente_id)
        await publicar_en_party(self.party_id, 'party.finalizada', {'motivo': 'anfitrion'})
        self.assertEqual(await self.codigo_de_cierre(oyente), 4010)
        self.assertEqual(await self.sesiones_abiertas(), set())

    async def test_expulsion_saca_de_la_voz_y_avisa_a_los_demas(self):
        anfitrion = await self.conectar_autenticado(self.anfitrion_id)
        oyente = await self.conectar_autenticado(self.oyente_id)
        await self.entrar_al_canal(self.anfitrion_id)
        await self.entrar_al_canal(self.oyente_id)

        await publicar_en_party(self.party_id, 'miembro.expulsado',
                                {'usuario_id': str(self.oyente_id)})
        self.assertEqual(await self.codigo_de_cierre(oyente), 4003)
        salida = await self.recibir_tipo(anfitrion, 'voz.salida')
        self.assertEqual(salida['datos'], {'usuario_id': str(self.oyente_id)})
        self.assertEqual(await self.sesiones_abiertas(), {self.anfitrion_id})

    async def test_cerrar_el_ultimo_socket_saca_de_la_voz(self):
        oyente = await self.conectar_autenticado(self.oyente_id)
        await self.entrar_al_canal(self.oyente_id)
        await oyente.disconnect()
        self.abiertos.remove(oyente)
        self.assertEqual(await self.sesiones_abiertas(), set())

    async def test_eventos_de_party_no_se_reenvian(self):
        oyente = await self.conectar_autenticado(self.oyente_id)
        await get_channel_layer().group_send(
            f'party_{self.party_id}',
            {'type': 'evento', 'mensaje': {'tipo': 'chat.mensaje', 'datos': {}}})
        self.assertTrue(await oyente.receive_nothing(timeout=0.3))
