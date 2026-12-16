import os
from pathlib import Path

from django.core.exceptions import ImproperlyConfigured

BASE_DIR = Path(__file__).resolve().parent.parent.parent


# Own loader instead of python-dotenv to avoid a dependency for a few lines; it does not
# support quotes or escapes in .env values.
def _load_env(path):
    if not path.exists():
        return
    for line in path.read_text(encoding='utf-8').splitlines():
        line = line.strip()
        if line and not line.startswith('#') and '=' in line:
            key, value = line.split('=', 1)
            os.environ.setdefault(key.strip(), value.strip())


_load_env(BASE_DIR / '.env')


def env(name):
    try:
        return os.environ[name]
    except KeyError:
        raise ImproperlyConfigured(f'Falta la variable {name} en .env (ver .env.example).')


def database(service):
    # Dev uses a personal account instead of the <service>_svc password: the server switches
    # to the service role on connect, so table ownership matches production.
    if os.environ.get('DB_USER'):
        user, password = os.environ['DB_USER'], env('DB_PASSWORD')
    else:
        user, password = f'{service}_svc', env(f'{service.upper()}_DB_PASSWORD')
    return {
        'default': {
            'ENGINE': 'django.db.backends.postgresql',
            'NAME': f'partyears_{service}',
            'USER': user,
            'PASSWORD': password,
            'HOST': env('DB_HOST'),
            'PORT': env(f'{service.upper()}_DB_PORT'),
        }
    }


SECRET_KEY = env('SECRET_KEY')

# Off unless .env asks for it: with DEBUG on, any error shows the traceback and settings to the client.
DEBUG = os.environ.get('DEBUG', '').lower() == 'true'

# From .env instead of a fixed list: each PC and the server are reached by a different IP.
# localhost always instead of only when the list is empty: Django drops it once any host is set.
ALLOWED_HOSTS = ['localhost', '127.0.0.1', '[::1]'] + [
    h.strip() for h in os.environ.get('ALLOWED_HOSTS', '').split(',') if h.strip()
]


# No admin or sessions here: only the auth service uses them (see auth.py).
# django.contrib.auth stays in every service because DRF needs it for AnonymousUser.
INSTALLED_APPS = [
    'django.contrib.auth',
    'django.contrib.contenttypes',
    'django.contrib.staticfiles',
    'rest_framework',
]

MIDDLEWARE = [
    'django.middleware.security.SecurityMiddleware',
    'django.middleware.common.CommonMiddleware',
    'django.middleware.csrf.CsrfViewMiddleware',
    'django.middleware.clickjacking.XFrameOptionsMiddleware',
]

ROOT_URLCONF = 'config.urls'

TEMPLATES = [
    {
        'BACKEND': 'django.template.backends.django.DjangoTemplates',
        'DIRS': [],
        'APP_DIRS': True,
        'OPTIONS': {
            'context_processors': [
                'django.template.context_processors.request',
                'django.contrib.auth.context_processors.auth',
                'django.contrib.messages.context_processors.messages',
            ],
        },
    },
]

WSGI_APPLICATION = 'config.wsgi.application'


AUTH_PASSWORD_VALIDATORS = [
    {
        'NAME': 'django.contrib.auth.password_validation.UserAttributeSimilarityValidator',
    },
    {
        'NAME': 'django.contrib.auth.password_validation.MinimumLengthValidator',
    },
    {
        'NAME': 'django.contrib.auth.password_validation.CommonPasswordValidator',
    },
    {
        'NAME': 'django.contrib.auth.password_validation.NumericPasswordValidator',
    },
]


LANGUAGE_CODE = 'en-us'

TIME_ZONE = 'UTC'

USE_I18N = True

USE_TZ = True


STATIC_URL = 'static/'

DEFAULT_AUTO_FIELD = 'django.db.models.BigAutoField'

# In base instead of party: auth also uses Redis, to tell the others which sessions it closed
# (apps/users/revocacion.py). The cache is shared by every service through the same Redis.
if os.environ.get('REDIS_URL'):
    # redis-py 8 defaults socket_timeout to 5 s, the same as channels_redis' blocking read
    # (BZPOPMIN, 5 s): every idle party dropped its WebSockets. The timeout must exceed it.
    CHANNEL_LAYERS = {'default': {'BACKEND': 'channels_redis.core.RedisChannelLayer',
                                  'CONFIG': {'hosts': [{'address': os.environ['REDIS_URL'],
                                                        'socket_timeout': 15}]}}}
    # One client per process instead of one per request: see config/cache.py.
    CACHES = {'default': {'BACKEND': 'config.cache.RedisCacheCompartida',
                          'LOCATION': os.environ['REDIS_URL']}}
else:
    CHANNEL_LAYERS = {'default': {'BACKEND': 'channels.layers.InMemoryChannelLayer'}}
