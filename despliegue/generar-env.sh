#!/usr/bin/env bash
# Writes partyears-backend/.env for the server from the secrets already kept beside each
# container, so no password goes through git or chat.
set -euo pipefail
raiz=$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)
secretos=${PARTYEARS_SECRETOS:-/srv/compartido/partyears}
musica=${PARTYEARS_MUSICA:-/mnt/datos/partyears/musica}

set -a
. "$secretos/postgres/.env"
. "$secretos/redis/.env"
. "$secretos/rabbitmq/.env"
set +a

umask 077
cat > "$raiz/partyears-backend/.env" <<EOF
SECRET_KEY=$(python3 -c 'import secrets; print(secrets.token_urlsafe(50))')
DB_HOST=127.0.0.1
ALLOWED_HOSTS=192.168.1.75,tresdesevpn.ddns.net

AUTH_DB_PORT=5441
MUSIC_DB_PORT=5442
PARTY_DB_PORT=5443
QUEUE_DB_PORT=5444
STREAMING_DB_PORT=5445
LOGS_DB_PORT=5446

DB_USER=
DB_PASSWORD=
AUTH_DB_PASSWORD=$PG_PASS_AUTH
MUSIC_DB_PASSWORD=$PG_PASS_MUSIC
PARTY_DB_PASSWORD=$PG_PASS_PARTY
QUEUE_DB_PASSWORD=$PG_PASS_QUEUE
STREAMING_DB_PASSWORD=$PG_PASS_STREAMING
LOGS_DB_PASSWORD=$PG_PASS_LOGS

JWT_CLAVE_PRIVADA_ARCHIVO=claves/privada.pem
JWT_CLAVE_PUBLICA_ARCHIVO=claves/publica.pem

REDIS_URL=redis://:$REDIS_PASSWORD@127.0.0.1:6379/0
PARTY_GRPC=127.0.0.1:9003
MUSIC_GRPC=127.0.0.1:9002
MUSIC_MEDIA_ROOT=$musica

PARTY_RABBITMQ_URL=amqp://party_svc:$RABBIT_PASS_PARTY@127.0.0.1:5672/partyears
QUEUE_RABBITMQ_URL=amqp://queue_svc:$RABBIT_PASS_QUEUE@127.0.0.1:5672/partyears
LOGS_RABBITMQ_URL=amqp://logs_svc:$RABBIT_PASS_LOGS@127.0.0.1:5672/partyears
EOF
echo "Escrito $raiz/partyears-backend/.env"
