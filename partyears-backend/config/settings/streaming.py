from .base import *
from .base import INSTALLED_APPS, database
import os

# party's token check, error format and channel layer instead of copies: streaming trusts the
# same auth key, answers with contract 1.4 and hears party's events through the same Redis.
from .party import CHANNEL_LAYERS, JWT_CLAVE_PUBLICA, REST_FRAMEWORK, WS_TIEMPO_AUTENTICAR

INSTALLED_APPS = ['daphne'] + INSTALLED_APPS + ['channels', 'apps.streaming']

ASGI_APPLICATION = 'config.asgi.application'

DATABASES = database('streaming')

PARTY_URL = os.environ.get('PARTY_URL', 'http://127.0.0.1:8003')
