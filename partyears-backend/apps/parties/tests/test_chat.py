import uuid
from unittest.mock import patch

from django.utils import timezone

from apps.parties.models import MensajeChat, MiembroParty, ParticipacionParty, Party
from .utilidades import PruebasBase, agregar_miembro, hacer_token


class ChatTests(PruebasBase):

    def setUp(self):
        super().setUp()
        self.anfitrion_id = uuid.uuid4()
        self.party_id = self.crear(self.anfitrion_id).json()['id']
        self.url = f'{self.URL}/{self.party_id}/mensajes'

    def enviar(self, usuario_id, contenido='hola', nombre_usuario='mariana'):
        token = hacer_token(usuario_id, nombre_usuario=nombre_usuario)
        return self.cliente.post(self.url, {'contenido': contenido}, format='json',
                                 HTTP_AUTHORIZATION=f'Bearer {token}')

    def listar(self, usuario_id, consulta='', nombre_usuario='mariana'):
        token = hacer_token(usuario_id, nombre_usuario=nombre_usuario)
        return self.cliente.get(self.url + consulta, HTTP_AUTHORIZATION=f'Bearer {token}')

    def verificar_error(self, respuesta, estado, codigo):
        self.assertEqual((respuesta.status_code, respuesta.json()['codigo']), (estado, codigo))

    def test_miembro_envia_y_todos_reciben_chat_mensaje(self):
        with patch('apps.parties.servicios.publicar') as publicar, \
                self.captureOnCommitCallbacks(execute=True):
            respuesta = self.enviar(self.anfitrion_id, 'hola a todos')

        self.assertEqual(respuesta.status_code, 201)
        mensaje = respuesta.json()
        self.assertEqual((mensaje['autor_id'], mensaje['nombre_usuario'], mensaje['contenido']),
                         (str(self.anfitrion_id), 'mariana', 'hola a todos'))
        self.assertTrue(mensaje['creado_en'].endswith('Z'))
        self.assertEqual(publicar.call_args.args[1:], ('chat.mensaje', mensaje, None))

    def test_lista_del_mas_nuevo_al_mas_viejo_con_cursor(self):
        for numero in range(5):
            self.enviar(self.anfitrion_id, f'mensaje {numero}')

        primera = self.listar(self.anfitrion_id, '?limite=3').json()
        self.assertEqual([m['contenido'] for m in primera['resultados']],
                         ['mensaje 4', 'mensaje 3', 'mensaje 2'])
        self.assertTrue(primera['hay_mas'])

        ultimo_id = primera['resultados'][-1]['id']
        segunda = self.listar(self.anfitrion_id, f'?limite=3&antes_de={ultimo_id}').json()
        self.assertEqual([m['contenido'] for m in segunda['resultados']],
                         ['mensaje 1', 'mensaje 0'])
        self.assertFalse(segunda['hay_mas'])

    def test_solo_lista_los_mensajes_de_esta_party(self):
        otra_party = self.crear(uuid.uuid4()).json()['id']
        self.cliente.post(f'{self.URL}/{otra_party}/mensajes', {'contenido': 'ajeno'},
                          format='json', HTTP_AUTHORIZATION=f'Bearer {hacer_token(uuid.uuid4())}')
        self.enviar(self.anfitrion_id, 'propio')
        resultados = self.listar(self.anfitrion_id).json()['resultados']
        self.assertEqual([m['contenido'] for m in resultados], ['propio'])

    def test_el_historial_muestra_el_nombre_de_cada_autor(self):
        oyente_id = uuid.uuid4()
        agregar_miembro(self.party_id, oyente_id, nombre_usuario='axel')
        self.enviar(self.anfitrion_id, 'del anfitrion')
        self.enviar(oyente_id, 'del oyente', nombre_usuario='axel')
        nombres = [m['nombre_usuario'] for m in
                   self.listar(oyente_id, nombre_usuario='axel').json()['resultados']]
        self.assertEqual(nombres, ['axel', 'mariana'])

    def test_quien_no_es_miembro_no_envia_ni_lee(self):
        extrano_id = uuid.uuid4()
        self.verificar_error(self.enviar(extrano_id), 403, 'NO_ES_MIEMBRO')
        self.verificar_error(self.listar(extrano_id), 403, 'NO_ES_MIEMBRO')

    def test_expulsado_no_envia_ni_lee(self):
        usuario_id = uuid.uuid4()
        agregar_miembro(self.party_id, usuario_id)
        MiembroParty.objects.filter(usuario_id=usuario_id).update(estado='expulsado')
        self.verificar_error(self.enviar(usuario_id), 403, 'NO_ES_MIEMBRO')
        self.verificar_error(self.listar(usuario_id), 403, 'NO_ES_MIEMBRO')

    def test_desconectado_no_envia(self):
        usuario_id = uuid.uuid4()
        agregar_miembro(self.party_id, usuario_id)
        ParticipacionParty.objects.filter(usuario_id=usuario_id).update(
            salida_en=timezone.now(), motivo_salida='desconexion')
        self.verificar_error(self.enviar(usuario_id), 403, 'NO_ES_MIEMBRO')

    def test_party_finalizada_rechaza_mensajes(self):
        Party.objects.filter(id=self.party_id).update(finalizada_en=timezone.now())
        self.verificar_error(self.enviar(self.anfitrion_id), 410, 'PARTY_FINALIZADA')
        self.verificar_error(self.listar(self.anfitrion_id), 410, 'PARTY_FINALIZADA')

    def test_party_que_no_existe(self):
        self.url = f'{self.URL}/{uuid.uuid4()}/mensajes'
        self.verificar_error(self.enviar(self.anfitrion_id), 404, 'NO_ENCONTRADO')

    def test_contenido_invalido(self):
        for contenido in ('', '   ', None, 5, 'a\x00b', 'ñ' * 2049):
            with self.subTest(contenido=contenido):
                self.verificar_error(self.enviar(self.anfitrion_id, contenido), 400,
                                     'DATOS_INVALIDOS')
        self.assertFalse(MensajeChat.objects.exists())

    def test_caracter_unicode_mal_formado_es_dato_invalido(self):
        respuesta = self.cliente.post(
            self.url, '{"contenido": "\\ud800"}', content_type='application/json',
            HTTP_AUTHORIZATION=f'Bearer {hacer_token(self.anfitrion_id)}')
        self.verificar_error(respuesta, 400, 'DATOS_INVALIDOS')

    def test_acepta_justo_4096_bytes(self):
        self.assertEqual(self.enviar(self.anfitrion_id, 'ñ' * 2048).status_code, 201)

    def test_paginacion_invalida(self):
        for consulta in ('?limite=0', '?limite=101', '?limite=x', '?antes_de=0', '?antes_de=x'):
            with self.subTest(consulta=consulta):
                self.verificar_error(self.listar(self.anfitrion_id, consulta), 400,
                                     'DATOS_INVALIDOS')

    def test_sin_token(self):
        self.assertEqual(self.cliente.get(self.url).status_code, 401)
