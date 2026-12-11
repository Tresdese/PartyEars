import uuid
from datetime import timedelta

from django.test import TestCase, override_settings
from django.utils import timezone
from rest_framework.test import APIClient

from apps.users.autenticacion import emitir_token_acceso
from apps.users.models import Amistad, Invitacion, Sesion, Usuario
from apps.users.tests import CLAVE_PRIVADA_TEST, CLAVE_PUBLICA_TEST


@override_settings(JWT_CLAVE_PRIVADA=CLAVE_PRIVADA_TEST, JWT_CLAVE_PUBLICA=CLAVE_PUBLICA_TEST)
class AmigosTests(TestCase):
    def setUp(self):
        self.ana, self.ana_cli = self._usuario('ana')
        self.beto, self.beto_cli = self._usuario('Beto')
        self.caro, self.caro_cli = self._usuario('caro')

    def _usuario(self, nombre):
        u = Usuario.objects.create(nombre_usuario=nombre, correo=f'{nombre}@partyears.test', contrasena_hash='x')
        ahora = timezone.now()
        sesion = Sesion.objects.create(usuario=u, token_renovacion_hash=uuid.uuid4().hex, creada_en=ahora,
                                       expira_en=ahora + timedelta(days=1))
        cliente = APIClient()
        cliente.credentials(HTTP_AUTHORIZATION=f'Bearer {emitir_token_acceso(u, sesion.id)[0]}')
        return u, cliente

    def _solicitar(self, cliente, nombre):
        return cliente.post('/api/v1/auth/amigos', {'nombre_usuario': nombre}, format='json')

    def _hacer_amigos(self):
        amistad_id = self._solicitar(self.ana_cli, 'beto').json()['amistad_id']
        self.beto_cli.post(f'/api/v1/auth/amigos/{amistad_id}/aceptar')
        return amistad_id

    def test_solicitud_por_nombre_sin_importar_mayusculas_y_aceptarla(self):
        r = self._solicitar(self.ana_cli, 'beto')
        self.assertEqual(r.status_code, 201)
        self.assertEqual(r.json()['estado'], 'pendiente')
        self.assertEqual(self.ana_cli.get('/api/v1/auth/amigos').json()['enviadas'][0]['usuario']['nombre_usuario'], 'Beto')
        recibidas = self.beto_cli.get('/api/v1/auth/amigos').json()['recibidas']
        self.assertEqual(recibidas[0]['usuario']['id'], str(self.ana.id))

        r = self.beto_cli.post(f"/api/v1/auth/amigos/{recibidas[0]['amistad_id']}/aceptar")
        self.assertEqual(r.status_code, 200)
        for cliente, otro in ((self.ana_cli, 'Beto'), (self.beto_cli, 'ana')):
            lista = cliente.get('/api/v1/auth/amigos').json()
            self.assertEqual([a['usuario']['nombre_usuario'] for a in lista['amigos']], [otro])
            self.assertEqual(lista['recibidas'] + lista['enviadas'], [])

    def test_solo_el_destinatario_acepta(self):
        amistad_id = self._solicitar(self.ana_cli, 'beto').json()['amistad_id']
        self.assertEqual(self.ana_cli.post(f'/api/v1/auth/amigos/{amistad_id}/aceptar').status_code, 404)
        self.assertEqual(self.caro_cli.post(f'/api/v1/auth/amigos/{amistad_id}/aceptar').status_code, 404)

    def test_pedir_de_vuelta_acepta_la_solicitud_pendiente(self):
        self._solicitar(self.ana_cli, 'beto')
        r = self._solicitar(self.beto_cli, 'ana')
        self.assertEqual(r.status_code, 200)
        self.assertEqual(r.json()['estado'], 'aceptada')
        self.assertEqual(Amistad.objects.count(), 1)

    def test_errores_de_solicitud(self):
        self.assertEqual(self._solicitar(self.ana_cli, 'nadie').status_code, 404)
        self.assertEqual(self._solicitar(self.ana_cli, 'ANA').status_code, 400)
        self.assertEqual(self._solicitar(self.ana_cli, '').status_code, 400)
        self._solicitar(self.ana_cli, 'beto')
        self.assertEqual(self._solicitar(self.ana_cli, 'beto').json()['codigo'], 'SOLICITUD_EXISTENTE')
        self.beto_cli.post(f'/api/v1/auth/amigos/{Amistad.objects.get().id}/aceptar')
        self.assertEqual(self._solicitar(self.beto_cli, 'ana').json()['codigo'], 'YA_SON_AMIGOS')

    def test_cualquiera_de_los_dos_elimina_y_un_tercero_no(self):
        amistad_id = self._hacer_amigos()
        self.assertEqual(self.caro_cli.delete(f'/api/v1/auth/amigos/{amistad_id}').status_code, 404)
        self.assertEqual(self.beto_cli.delete(f'/api/v1/auth/amigos/{amistad_id}').status_code, 204)
        self.assertEqual(Amistad.objects.count(), 0)

    def test_sin_token_responde_401(self):
        self.assertEqual(APIClient().get('/api/v1/auth/amigos').status_code, 401)

    def _invitar(self, cliente, destino, **cambios):
        datos = {'para': str(destino.id), 'party_id': str(self.party_id), 'codigo': 'K7Q2ZP', 'nombre_party': 'Viernes'}
        return cliente.post('/api/v1/auth/invitaciones', {**datos, **cambios}, format='json')

    def test_invitar_a_un_amigo_y_que_la_vea_y_la_descarte(self):
        self.party_id = uuid.uuid4()
        self._hacer_amigos()
        self.assertEqual(self._invitar(self.ana_cli, self.beto).status_code, 201)
        # Inviting again to the same party does not repeat it.
        self.assertEqual(self._invitar(self.ana_cli, self.beto).status_code, 201)
        invitaciones = self.beto_cli.get('/api/v1/auth/invitaciones').json()['resultados']
        self.assertEqual(len(invitaciones), 1)
        self.assertEqual(invitaciones[0]['codigo'], 'K7Q2ZP')
        self.assertEqual(invitaciones[0]['de']['nombre_usuario'], 'ana')
        self.assertEqual(self.ana_cli.get('/api/v1/auth/invitaciones').json()['resultados'], [])

        self.assertEqual(self.ana_cli.delete(f"/api/v1/auth/invitaciones/{invitaciones[0]['id']}").status_code, 404)
        self.assertEqual(self.beto_cli.delete(f"/api/v1/auth/invitaciones/{invitaciones[0]['id']}").status_code, 204)
        self.assertEqual(Invitacion.objects.count(), 0)

    def test_solo_se_invita_a_amigos_aceptados(self):
        self.party_id = uuid.uuid4()
        self._solicitar(self.ana_cli, 'beto')
        self.assertEqual(self._invitar(self.ana_cli, self.beto).json()['codigo'], 'NO_SON_AMIGOS')
        self.assertEqual(self._invitar(self.ana_cli, self.caro).status_code, 403)

    def test_valida_codigo_y_nombre(self):
        self.party_id = uuid.uuid4()
        self._hacer_amigos()
        r = self._invitar(self.ana_cli, self.beto, codigo='abc', nombre_party='')
        self.assertEqual(r.status_code, 400)
        self.assertEqual(set(r.json()['detalles']), {'codigo', 'nombre_party'})
        self.assertEqual(self._invitar(self.ana_cli, self.beto, para='no-uuid').status_code, 400)

    def test_no_muestra_invitaciones_viejas(self):
        self.party_id = uuid.uuid4()
        self._hacer_amigos()
        self._invitar(self.ana_cli, self.beto)
        Invitacion.objects.update(creada_en=timezone.now() - timedelta(hours=13))
        self.assertEqual(self.beto_cli.get('/api/v1/auth/invitaciones').json()['resultados'], [])
