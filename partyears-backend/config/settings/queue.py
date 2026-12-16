from .base import *
from .base import INSTALLED_APPS, database
import os

# party's token check and error format instead of a copy: both services trust auth's key and
# answer with contract 1.4.
from .party import JWT_CLAVE_PUBLICA, REST_FRAMEWORK
# party's channel layer instead of one of its own: for the MVP the queue events reach the
# clients through party's WebSocket (contract 7.1). It needs REDIS_URL; in memory, each
# process has its own layer and the events never leave queue.
from .party import CHANNEL_LAYERS

INSTALLED_APPS = INSTALLED_APPS + ['apps.musicqueue', 'apps.mensajeria']

DATABASES = database('queue')

# gRPC addresses of party and music (apps/interno), only reachable from this machine.
PARTY_GRPC = os.environ.get('PARTY_GRPC', '127.0.0.1:9003')
MUSIC_GRPC = os.environ.get('MUSIC_GRPC', '127.0.0.1:9002')

SERVICIO = 'queue'
OUTBOX_MODELO = 'musicqueue.EventoSalida'
RABBITMQ_EXCHANGE = 'queue.eventos'
RABBITMQ_URL = os.environ.get('QUEUE_RABBITMQ_URL', '')
REGISTRAR_RECHAZO = 'apps.musicqueue.servicios.registrar_rechazo'
