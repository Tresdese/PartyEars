"""Caché de Redis con un solo cliente por proceso.

Django guarda las cachés por contexto (asgiref Local con thread_critical=False), así que con
Daphne y con el servidor gRPC cada petición creaba su propio RedisCache, con su propio pool de
conexiones. RedisCache.close() no cierra nada, y esas conexiones se quedaban abiertas: en la
prueba de carga de 30 min, party-grpc llegó a su límite de 1024 archivos abiertos y queue
respondió 503 al no poder comprobar la membresía.
"""
import threading

from django.core.cache.backends.redis import RedisCache
from django.utils.functional import cached_property

_clientes = {}
_candado = threading.Lock()


class RedisCacheCompartida(RedisCache):
    # Shared instead of one per RedisCache: the client keeps a connection pool, and redis-py's
    # pool is thread-safe, so every context of the process can use the same one.
    @cached_property
    def _cache(self):
        clave = (tuple(self._servers), repr(sorted(self._options.items())))
        with _candado:
            if clave not in _clientes:
                _clientes[clave] = self._class(self._servers, **self._options)
            return _clientes[clave]
