"""Prueba de carga de T-42 (RNF-01 y RNF-02): N clientes en una misma party durante M minutos.

Cada cliente inicia sesión, se une a la party, mantiene su WebSocket con latidos y consulta
la party, la cola compartida, el catálogo y su cola individual como lo hace la app. El
anfitrión agrega canciones a la cola compartida; cada `cola.actualizada` que reciben los
demás mide la propagación.

    python carga.py --servidor https://192.168.1.75:8443 --ca partyears-ca.crt --minutos 30
"""
import argparse
import asyncio
import json
import random
import ssl
import statistics
import time
import uuid
from datetime import datetime
from pathlib import Path

import aiohttp

CONTRASENA = 'prueba-de-carga-t42'
LATIDO_S = 5
RENOVAR_S = 240  # The access token lives 5 minutes (contract 1.3).
PAUSA_CONSULTAS_S = (3, 7)
AGREGAR_CADA_S = 10
# RNF-02 asks for at least 100 measurements per operation type: one login every 5 s while the 20
# clients stay connected gives about 350 in 30 min. It waits out the minute after the start, when
# the 20 simultaneous logins already used the throttle of 20 per minute per IP.
LOGIN_CADA_S = 5
LOGIN_ESPERA_INICIAL_S = 65
META_RESPUESTA_MS = 2000
META_PROPAGACION_MS = 1000
# SystemRandom instead of random: SonarCloud flags random (S2245), though here it only spaces out
# requests.
AZAR = random.SystemRandom()
# Waiting instead of counting right away: events still in flight would count as lost.
DRENAJE_S = 5
SALIDA = Path(__file__).parent / 'resultados'


def ahora_ms():
    return time.perf_counter() * 1000


class Medidas:
    def __init__(self):
        self.respuestas = {}  # operation -> [ms]
        self.errores = {}  # operation -> [(status or exception, message)]
        self.envios = {}  # queue version -> ms when the host sent the change
        # Keyed by (version, client) instead of a list: a repeated event must not count twice.
        self.propagaciones = {}

    def respuesta(self, operacion, ms):
        self.respuestas.setdefault(operacion, []).append(ms)

    def error(self, operacion, detalle):
        self.errores.setdefault(operacion, []).append(detalle)


class Cliente:
    def __init__(self, numero, sesion, servidor, medidas, ssl_contexto):
        self.nombre = f'prueba-carga-{numero:02d}'
        self.sesion = sesion
        self.servidor = servidor
        self.medidas = medidas
        self.ssl = ssl_contexto
        self.token = None
        self.renovacion = None
        self.ws = None
        self.cerrando = False

    async def pedir(self, metodo, ruta, operacion, cuerpo=None, autenticado=True, esperado=(200,),
                    token=None):
        cabeceras = {'Idempotency-Key': str(uuid.uuid4())}
        if autenticado:
            cabeceras['Authorization'] = f'Bearer {token or self.token}'
        inicio = ahora_ms()
        try:
            async with self.sesion.request(metodo, f'{self.servidor}{ruta}', json=cuerpo,
                                           headers=cabeceras, ssl=self.ssl) as respuesta:
                texto = await respuesta.text()
                ms = ahora_ms() - inicio
                try:
                    datos = json.loads(texto) if texto else None
                except json.JSONDecodeError:
                    # Logged instead of raised: an error page from the proxy or Django under
                    # load must not abort the run.
                    self.medidas.error(operacion, (respuesta.status, 'respuesta no JSON'))
                    return None, None
                if respuesta.status not in esperado:
                    codigo = datos.get('codigo') if isinstance(datos, dict) else None
                    self.medidas.error(operacion, (respuesta.status, codigo))
                    return respuesta.status, datos
                self.medidas.respuesta(operacion, ms)
                return respuesta.status, datos
        except (aiohttp.ClientError, asyncio.TimeoutError) as e:
            self.medidas.error(operacion, (type(e).__name__, str(e)[:80]))
            return None, None

    async def entrar(self):
        # Its own name instead of auth.login: 20 logins in the same instant is a separate case
        # (see README), not the response time of a login during the session.
        estado, datos = await self.iniciar_sesion('auth.login_simultaneo')
        if estado == 401:
            # Only the first run registers: registro allows 20 per hour per IP, and every request
            # counts, even a 409 for an account that already exists.
            await self.pedir('POST', '/api/v1/auth/registro', 'auth.registro', autenticado=False,
                             esperado=(201,), cuerpo={
                                 'nombre_usuario': self.nombre,
                                 'correo': f'{self.nombre}@prueba.local',
                                 'contrasena': CONTRASENA, 'confirmacion': CONTRASENA})
            estado, datos = await self.iniciar_sesion('auth.login_simultaneo')
        if estado != 200:
            raise RuntimeError(f'{self.nombre} no pudo iniciar sesión: {estado} {datos}')
        self.token, self.renovacion = datos['token_acceso'], datos['token_renovacion']
        # A previous interrupted run can leave the account inside a party.
        estado, actual = await self.pedir('GET', '/api/v1/party/parties/actual', 'party.actual',
                                          esperado=(200, 204))
        if estado == 200 and actual:
            await self.pedir('POST', f'/api/v1/party/parties/{actual["id"]}/salir', 'party.salir',
                             esperado=(200, 204))

    async def iniciar_sesion(self, operacion):
        return await self.pedir(
            'POST', '/api/v1/auth/login', operacion, autenticado=False,
            cuerpo={'correo': f'{self.nombre}@prueba.local', 'contrasena': CONTRASENA},
        )

    async def medir_login(self):
        """Un login aparte, como desde otro dispositivo; su sesión se cierra enseguida."""
        estado, datos = await self.iniciar_sesion('auth.login')
        if estado == 200:
            # Closed right away instead of left open: 350 sessions per run would pile up in auth.
            await self.pedir('POST', '/api/v1/auth/logout', 'auth.logout', esperado=(204,),
                             cuerpo={'token_renovacion': datos['token_renovacion']},
                             token=datos['token_acceso'])

    async def renovar(self):
        estado, datos = await self.pedir(
            'POST', '/api/v1/auth/renovar', 'auth.renovar', autenticado=False,
            cuerpo={'token_renovacion': self.renovacion},
        )
        if estado == 200:
            self.token, self.renovacion = datos['token_acceso'], datos['token_renovacion']
            await self.enviar({'tipo': 'autenticar', 'datos': {'token': self.token}})

    async def conectar(self, party_id):
        url = self.servidor.replace('https://', 'wss://') + f'/ws/v1/party/parties/{party_id}/'
        self.ws = await self.sesion.ws_connect(url, ssl=self.ssl, heartbeat=None)
        await self.ws.send_json({'tipo': 'autenticar', 'datos': {'token': self.token}})
        respuesta = await self.ws.receive_json(timeout=10)
        if respuesta.get('tipo') != 'autenticado':
            raise RuntimeError(f'{self.nombre}: el WebSocket respondió {respuesta}')

    async def escuchar(self, anfitrion):
        async for mensaje in self.ws:
            if mensaje.type != aiohttp.WSMsgType.TEXT:
                if not self.cerrando:
                    self.medidas.error('ws', ('cierre', self.ws.close_code))
                break
            evento = json.loads(mensaje.data)
            if evento.get('tipo') != 'cola.actualizada' or anfitrion:
                continue
            version = evento.get('version')
            enviado = self.medidas.envios.get(version)
            if enviado is not None:
                self.medidas.propagaciones.setdefault((version, self.nombre), ahora_ms() - enviado)

    async def enviar(self, mensaje):
        # A socket the server closed is a result of the test, not a reason to stop the others.
        try:
            await self.ws.send_json(mensaje)
            return True
        except aiohttp.ClientConnectionResetError:
            self.medidas.error('ws.envio', ('socket cerrado', self.ws.close_code))
            return False

    async def latir(self):
        # Until the socket closes instead of until the timed work ends: waiting out the last
        # queries and draining events takes ~15 s, and without heartbeats the server marked
        # everyone disconnected and finalized the party before the host could (4009).
        while not self.cerrando:
            if not await self.enviar({'tipo': 'latido'}):
                return
            await asyncio.sleep(LATIDO_S)

    async def renovar_seguido(self, fin):
        while time.monotonic() + RENOVAR_S < fin:
            await asyncio.sleep(RENOVAR_S)
            await self.renovar()

    async def consultar(self, party_id, fin):
        consultas = [
            ('GET', f'/api/v1/party/parties/{party_id}', 'party.consultar'),
            ('GET', f'/api/v1/queue/parties/{party_id}/cola', 'queue.cola_compartida'),
            ('GET', '/api/v1/music/canciones?q=&pagina=1', 'music.buscar'),
            ('GET', '/api/v1/queue/mi-cola', 'queue.mi_cola'),
        ]
        while time.monotonic() < fin:
            await asyncio.sleep(AZAR.uniform(*PAUSA_CONSULTAS_S))
            metodo, ruta, operacion = AZAR.choice(consultas)
            await self.pedir(metodo, ruta, operacion)

    async def recursos_disponibles(self):
        """Audios reales del catálogo: queue rechaza con 410 los que music no tiene."""
        estado, datos = await self.pedir('GET', '/api/v1/music/canciones?q=&pagina=1',
                                         'music.buscar')
        recursos = [] if estado != 200 else [
            v['recurso_audio_id'] for c in datos['resultados'] for v in c['variantes']
            if v['disponible']]
        if not recursos:
            raise RuntimeError(f'El catálogo no tiene audios disponibles: {estado} {datos}')
        return recursos

    async def agregar_seguido(self, party_id, fin):
        while time.monotonic() < fin:
            await asyncio.sleep(AGREGAR_CADA_S)
            # The version the change will get, registered before sending: the event can reach
            # the others before this response reaches the host.
            estado, cola = await self.pedir('GET', f'/api/v1/queue/parties/{party_id}/cola',
                                            'queue.cola_compartida')
            if estado != 200:
                continue
            version = cola['version'] + 1
            self.medidas.envios[version] = ahora_ms()
            estado, _ = await self.pedir('POST', f'/api/v1/queue/parties/{party_id}/cola/elementos',
                                         'queue.agregar_compartida', esperado=(201,),
                                         cuerpo={'recurso_audio_id': AZAR.choice(self.recursos)})
            if estado != 201:
                # Dropped instead of kept: a change whose POST failed never produces an event.
                del self.medidas.envios[version]


async def logins_seguidos(clientes, fin):
    await asyncio.sleep(LOGIN_ESPERA_INICIAL_S)
    while time.monotonic() < fin:
        await AZAR.choice(clientes).medir_login()
        await asyncio.sleep(LOGIN_CADA_S)


def percentil(valores, p):
    if not valores:
        return None
    ordenados = sorted(valores)
    return ordenados[min(len(ordenados) - 1, int(round(p / 100 * (len(ordenados) - 1))))]


def cifra(valor):
    if valor is None:
        return 'sin datos'
    return '∞' if valor == float('inf') else f'{valor:.0f}'


def veredicto(valor, meta):
    if valor is None:
        return 'sin datos'
    return 'cumple' if valor <= meta else 'NO cumple'


def informe(medidas, args, inicio, duracion_s):
    filas = []
    todas = []
    for operacion, valores in sorted(medidas.respuestas.items()):
        todas += valores
        filas.append(f'| {operacion} | {len(valores)} | {statistics.median(valores):.0f} | '
                     f'{percentil(valores, 95):.0f} | {max(valores):.0f} | '
                     f'{len(medidas.errores.get(operacion, []))} |')
    p95_respuesta = percentil(todas, 95)
    recibidas = list(medidas.propagaciones.values())
    esperadas = len(medidas.envios) * (args.clientes - 1)
    faltantes = max(0, esperadas - len(recibidas))
    # Infinitely late instead of left out: otherwise lost events could still pass the goal.
    p95_propagacion = percentil(recibidas + [float('inf')] * faltantes, 95)
    errores = sum(len(v) for v in medidas.errores.values())

    lineas = [
        f'# T-42: prueba de carga ({inicio:%Y-%m-%d %H:%M})',
        '',
        f'- Servidor: `{args.servidor}`. Clientes: {args.clientes} en una party. '
        f'Duración: {duracion_s / 60:.1f} min.',
        f'- Respuesta REST, p95 de {len(todas)} peticiones: **{cifra(p95_respuesta)} ms** '
        f'(meta {META_RESPUESTA_MS} ms, RNF-02): {veredicto(p95_respuesta, META_RESPUESTA_MS)}.',
        f'- Propagación de `cola.actualizada`: llegaron {len(recibidas)} de {esperadas} entregas '
        f'esperadas ({faltantes} perdidas, cuentan como fallo). '
        f'p95: **{cifra(p95_propagacion)} ms** '
        f'(meta {META_PROPAGACION_MS} ms, RNF-02): '
        f'{veredicto(p95_propagacion, META_PROPAGACION_MS)}.',
        f'- Errores: {errores}.',
        '',
        'La propagación se mide desde que el anfitrión manda el cambio hasta que cada cliente '
        'recibe el evento, así que incluye el tiempo de la propia petición: es una cota superior. '
        'Todos los clientes corren en el mismo proceso y comparten reloj.',
        '',
        '| Operación | Peticiones | p50 ms | p95 ms | máx ms | errores |',
        '|---|---|---|---|---|---|',
        *filas,
    ]
    pocas = [op for op, valores in sorted(medidas.respuestas.items()) if len(valores) < 100]
    if pocas:
        lineas += ['', f'Con menos de 100 mediciones (RNF-02 pide al menos 100 por tipo): '
                       f'{", ".join(pocas)}.']
    if medidas.errores:
        lineas += ['', '## Errores', '']
        for operacion, detalles in sorted(medidas.errores.items()):
            muestras = ', '.join(str(d) for d in detalles[:5])
            lineas.append(f'- {operacion}: {len(detalles)} (ej. {muestras})')
    return '\n'.join(lineas) + '\n'


async def principal(args):
    contexto = ssl.create_default_context(cafile=args.ca)
    medidas = Medidas()
    tiempo = aiohttp.ClientTimeout(total=30)
    conector = aiohttp.TCPConnector(limit=0)
    async with aiohttp.ClientSession(timeout=tiempo, connector=conector) as sesion:
        clientes = [Cliente(n, sesion, args.servidor, medidas, contexto)
                    for n in range(1, args.clientes + 1)]
        await asyncio.gather(*(c.entrar() for c in clientes))
        anfitrion, *oyentes = clientes

        estado, party = await anfitrion.pedir(
            'POST', '/api/v1/party/parties', 'party.crear',
            esperado=(201,), cuerpo={'nombre': 'Prueba de carga T-42'},
        )
        if estado != 201:
            raise RuntimeError(f'No se pudo crear la party: {estado} {party}')
        for oyente in oyentes:
            estado, datos = await oyente.pedir(
                'POST', '/api/v1/party/parties/unirse', 'party.unirse',
                esperado=(200, 201), cuerpo={'codigo': party['codigo']},
            )
            if estado not in (200, 201):
                raise RuntimeError(f'{oyente.nombre} no pudo unirse: {estado} {datos}')
        await asyncio.gather(*(c.conectar(party['id']) for c in clientes))
        print(f'{len(clientes)} clientes conectados a la party {party["codigo"]}. '
              f'Corriendo {args.minutos} min...', flush=True)

        inicio = datetime.now()
        fin = time.monotonic() + args.minutos * 60
        comienzo = time.monotonic()
        # Listening has no end of its own: it is cancelled once the timed work is over.
        escuchas = [asyncio.ensure_future(c.escuchar(c is anfitrion)) for c in clientes]
        escuchas += [asyncio.ensure_future(c.latir()) for c in clientes]
        anfitrion.recursos = await anfitrion.recursos_disponibles()
        trabajos = [anfitrion.agregar_seguido(party['id'], fin), logins_seguidos(clientes, fin)]
        for c in clientes:
            trabajos += [c.renovar_seguido(fin), c.consultar(party['id'], fin)]
        await asyncio.gather(*trabajos)
        duracion = time.monotonic() - comienzo
        await asyncio.sleep(DRENAJE_S)

        await anfitrion.pedir('POST', f'/api/v1/party/parties/{party["id"]}/finalizar',
                              'party.finalizar', esperado=(200, 204))
        for c in clientes:
            c.cerrando = True
            await c.ws.close()
        for e in escuchas:
            e.cancel()

    texto = informe(medidas, args, inicio, duracion)
    salida = SALIDA / f'{inicio:%Y-%m-%d_%H%M}.md'
    SALIDA.mkdir(parents=True, exist_ok=True)
    salida.write_text(texto, encoding='utf-8')
    print(texto)
    print(f'Informe guardado en {salida}')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    parser.add_argument('--servidor', default='https://192.168.1.75:8443')
    parser.add_argument('--ca', required=True,
                        help='Certificado raíz del servidor (partyears-ca.crt).')
    parser.add_argument('--clientes', type=int, default=20)
    parser.add_argument('--minutos', type=float, default=30)
    asyncio.run(principal(parser.parse_args()))
