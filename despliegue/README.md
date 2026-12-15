# Despliegue en el servidor (T-22)

El backend corre en el servidor Xubuntu (`<servidor>` en esta guía). La única entrada desde la
red es **HTTPS/WSS en `https://<servidor>:8443`** (RNF-05). El puerto 443 lo usa OpenVPN.
Desde internet se entra por `https://tresdesevpn.ddns.net:8443`: el nombre lo mantiene el DNS
dinámico de No-IP (el mismo de la VPN) y el módem reenvía el TCP 8443 a `192.168.1.75:8443`.
Desde la red de la casa o la VPN se usa `https://192.168.1.75:8443`, porque el módem puede no
regresar hacia dentro el tráfico que va a su propia IP pública.

```
cliente ──HTTPS/WSS :8443──> Caddy ──HTTP 127.0.0.1──> auth :8001 :8011 :8021 :8031
                                                       music :8002 :8012 :8022 :8032
                                                       party :8003 :8013 :8023 :8033 (WebSocket solo en :8003)
                                                       queue :8004 :8014 :8024 :8034
                                                       streaming :8005 (REST y WebSocket de voz)
                             workers: party-eventos, queue-eventos, logs-eventos (RabbitMQ)
                             gRPC entre servicios: party :9003 y music :9002 (queue y streaming les preguntan)
cliente ──gRPC sobre HTTPS :8443──> Caddy ──h2c──> music :9002 (solo el servicio Catalogo)
```

Cada servicio HTTP corre en 4 réplicas y Caddy manda cada petición a la menos ocupada. Un
solo proceso de Daphne atiende una petición a la vez, porque Django corre las vistas síncronas en
un único hilo bajo ASGI, y eso hacía que no se cumpliera RNF-01 con 20 clientes. Las réplicas no
comparten memoria: la concurrencia se resuelve con bloqueos en PostgreSQL y los eventos van por
Redis. El WebSocket de party queda en una sola réplica (`:8003`), que guarda en memoria los sockets
abiertos de cada usuario. `queue` y `streaming` consultan a party y a music por gRPC
(`party-grpc` en `127.0.0.1:9003`, `music-grpc` en `127.0.0.1:9002`): un proceso cada uno, que
atiende varias consultas a la vez con hilos.
Los clientes buscan en el catálogo por gRPC (`apps/interno/catalogo.proto`): Caddy publica solo
las rutas `/partyears.catalogo.Catalogo/*` hacia `music-grpc`; los servicios internos de
`partyears.proto` no salen del servidor. El audio sigue por HTTP porque el reproductor pide rangos.
`streaming` corre en un solo proceso por la misma razón: guarda en memoria los sockets de voz.

Los servicios escuchan solo en `127.0.0.1`: desde otra máquina no se llega a ellos sin pasar
por HTTPS. Las bases PostgreSQL no pasan por el proxy; quién llega a ellas lo decide el firewall del
servidor.

## Instalar o actualizar

En el servidor, con el usuario que corre los servicios:

```bash
git clone -b staging https://github.com/Tresdese/PartyEars.git ~/partyears-servidor  # solo la primera vez
cd ~/partyears-servidor && git pull && ./despliegue/instalar.sh
```

`instalar.sh` crea el `venv`, instala dependencias, genera las llaves JWT del servidor
(`partyears-backend/claves/`), escribe el `.env` con una `SECRET_KEY` nueva y los secretos de la
carpeta `PARTYEARS_SECRETOS` (`generar-env.sh`), descarga Caddy con su suma de verificación e
aplica las migraciones de los seis servicios, construye la imagen y levanta los contenedores
(sección siguiente). Con `./despliegue/instalar.sh --systemd` instala en su lugar los servicios de
usuario de systemd y apaga los contenedores. Se puede correr las veces que haga falta.

Requisitos que piden `sudo`, una sola vez:

```bash
sudo loginctl enable-linger "$USER"              # que los servicios sigan sin sesión abierta
sudo apt install -y postgresql-client            # pg_dump y pg_restore
sudo ufw allow from <red-local> to any port 8443 proto tcp
```

El `.env` ya existente no se sobrescribe. Para regenerarlo: `./despliegue/generar-env.sh`.
Un `.env` anterior a la `SECRET_KEY` hace que los servicios no arranquen
(`Falta la variable SECRET_KEY`), y uno con `PARTY_URL` en vez de `PARTY_GRPC` y `MUSIC_GRPC`
hace que queue no llegue a party ni a music por gRPC: regenéralo con ese mismo comando, o
cambia esas líneas a mano.

## En contenedores

`docker-compose.yml` corre los mismos procesos que las unidades de systemd, un contenedor cada
uno, a partir de una sola imagen (`partyears-backend/Dockerfile`), y Caddy en el contenedor
`proxy`. Usan la red del host, así que escuchan en los mismos puertos de `127.0.0.1` y no cambian
ni `.env` ni el `Caddyfile`. Los secretos no entran a la imagen: `.env`, `claves/` y la carpeta
de música se montan de solo lectura. Las bases, Redis y RabbitMQ siguen en sus contenedores.

Se usa uno u otro, no los dos: ocupan los mismos puertos. **Producción usa contenedores.**
`instalar.sh` apaga y deshabilita `partyears.target` antes de levantarlos, para que systemd no
vuelva a tomar los puertos al reiniciar; los contenedores vuelven solos (`restart: always`).
Caddy corre con el usuario del servidor (uid 1000) y usa la misma autoridad de
`~/.local/share/caddy`. Cada contenedor guarda como máximo 30 MB de registro (3 × 10 MB).

Las migraciones y `cargar_catalogo` se corren con el `venv` del servidor, no en los contenedores:
la carpeta de música está montada de solo lectura.

La imagen instala las versiones exactas de `partyears-backend/requirements.lock`. Después de
cambiar `requirements.txt`, se regenera con las versiones del venv ya probado:
`venv/bin/pip freeze`, solo con los paquetes que pide `requirements.txt` y sus dependencias, y el
`sha256` de la rueda de cada uno para Linux x86_64 y Python 3.14 (`pip download --only-binary
:all: --no-deps` y `sha256sum`).

## Operar

En contenedores (producción), desde `~/partyears-servidor`:

```bash
docker compose -f despliegue/docker-compose.yml ps              # estado
docker compose -f despliegue/docker-compose.yml logs -f party   # registro de un servicio
docker compose -f despliegue/docker-compose.yml restart         # reiniciar todo
docker compose -f despliegue/docker-compose.yml stop            # detener todo
```

Con `--systemd`:

```bash
systemctl --user list-units 'partyears*'          # estado
journalctl --user -u partyears@party -f           # registro de un servicio
systemctl --user restart partyears.target         # reiniciar todo
systemctl --user stop partyears.target            # detener todo
```

## Certificado

No hay dominio público, así que Caddy firma con su propia autoridad. El certificado raíz está
en `~/.local/share/caddy/pki/authorities/local/root.crt` (vence en 2036) y una copia va dentro
de la app (`partyears-frontend/assets/partyears-ca.crt`): la app confía en él para HTTP,
WebSocket y el reproductor sin instalar nada en el dispositivo.

Si se borra `~/.local/share/caddy`, Caddy crea otra autoridad y **todas las apps dejan de
conectar** hasta copiar el nuevo `root.crt` a `assets/` y volver a compilar.

Para probar desde una terminal: `curl --cacert root.crt https://<servidor>:8443/api/v1/music/canciones`
(responde `401 TOKEN_INVALIDO`: llegó a Django).

## Respaldo y restauración (RNF-08)

El respaldo diario ya existía antes de T-22: timer de systemd a las 03:00 sobre las 6 bases,
en `/var/backups/partyears/` (ver `DECISIONES.md` en la carpeta de secretos del servidor).

`./despliegue/probar-restauracion.sh` mide un respaldo y una restauración completos sin tocar
las bases reales: restaura cada una en una base temporal, compara las filas tabla por tabla y
la borra. Medición del 28 nov 2026: **9 s** para las 6 bases (meta: menos de 30 min), todas
iguales. Las bases todavía son pequeñas (unas 1,500 filas).

No cubre los archivos de audio del catálogo ni copia los respaldos a otro equipo.

## Pendiente

- Archivos de audio del catálogo en `MUSIC_MEDIA_ROOT`. Sin
  ellos la búsqueda no muestra canciones: `music` oculta las que no puede reproducir.
- Probar el reproductor de la app con HTTPS en Windows, Linux y Android: usa mpv, que valida el
  certificado con su propia biblioteca TLS. La red de Dart (HTTP y WebSocket) sí está probada.
