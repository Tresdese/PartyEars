import uuid
from datetime import datetime, timedelta, timezone

from django.test import TransactionTestCase, override_settings
from rest_framework.test import APIClient

from apps.interno.servidor import crear_servidor
from apps.musicqueue.cliente_party import consultar_participaciones, consultar_party
from apps.parties.errores import ErrorApi
from .utilidades import CLAVE_PUBLICA, OTRA_CLAVE_PRIVADA, hacer_token


# TransactionTestCase instead of TestCase: the gRPC server answers from its own threads, which
# only see committed rows.
@override_settings(JWT_CLAVE_PUBLICA=CLAVE_PUBLICA)
class ConsultarPartyPorGrpcTests(TransactionTestCase):

    def setUp(self):
        servidor, puerto = crear_servidor('party', '127.0.0.1:0')
        servidor.start()
        self.addCleanup(servidor.stop, None)
        direccion = override_settings(PARTY_GRPC=f'127.0.0.1:{puerto}')
        direccion.enable()
        self.addCleanup(direccion.disable)

        self.token = hacer_token(uuid.uuid4())
        self.rest = APIClient()
        self.rest.credentials(HTTP_AUTHORIZATION=f'Bearer {self.token}')
        self.party_id = self.rest.post('/api/v1/party/parties', {'nombre': 'Viernes'},
                                       format='json',
                                       HTTP_IDEMPOTENCY_KEY=str(uuid.uuid4())).json()['id']

    def error(self, token, party_id=None):
        with self.assertRaises(ErrorApi) as capturado:
            consultar_party(token, party_id or self.party_id)
        return capturado.exception.estado, capturado.exception.codigo

    def test_devuelve_lo_mismo_que_rest(self):
        por_rest = self.rest.get(f'/api/v1/party/parties/{self.party_id}').json()
        self.assertEqual(consultar_party(self.token, self.party_id), por_rest)
        self.assertIsNotNone(por_rest['codigo'])

    def test_quien_no_es_miembro_recibe_el_error_del_contrato(self):
        self.assertEqual(self.error(hacer_token(uuid.uuid4())), (403, 'NO_ES_MIEMBRO'))

    def test_party_que_no_existe(self):
        self.assertEqual(self.error(self.token, uuid.uuid4())[0], 404)

    def test_token_de_otra_firma_es_rechazado(self):
        token = hacer_token(uuid.uuid4(), clave=OTRA_CLAVE_PRIVADA)
        self.assertEqual(self.error(token), (401, 'TOKEN_INVALIDO'))

    def test_participaciones_del_dueno_del_token(self):
        desde = datetime.now(timezone.utc) - timedelta(days=1)
        (participacion,) = consultar_participaciones(self.token, desde)
        self.assertEqual(participacion['party_id'], self.party_id)
        self.assertIsNone(participacion['salida_en'])
        self.assertEqual(consultar_participaciones(hacer_token(uuid.uuid4()), desde), [])
