import contextvars

from django.test import SimpleTestCase

from config.cache import RedisCacheCompartida


class CacheCompartidaTests(SimpleTestCase):

    def test_cada_peticion_usa_el_mismo_cliente_de_redis(self):
        # Daphne and the gRPC server give each request its own context, and Django builds a new
        # cache per context: before, each one opened its own connection pool and never closed it.
        def cliente():
            return RedisCacheCompartida('redis://127.0.0.1:6399/0', {})._cache

        clientes = {id(contextvars.Context().run(cliente)) for _ in range(50)}

        self.assertEqual(len(clientes), 1)

    def test_otro_servidor_tiene_su_propio_cliente(self):
        uno = RedisCacheCompartida('redis://127.0.0.1:6399/0', {})._cache
        otro = RedisCacheCompartida('redis://127.0.0.1:6399/1', {})._cache

        self.assertIsNot(uno, otro)
