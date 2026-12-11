#!/usr/bin/env bash
# Starts one piece of the backend for systemd (T-22): a web service or an event worker.
# Usage: servicio.sh <auth|music|party|queue>[-<réplica 2..4>] | streaming | <party|queue|logs>-eventos
#        | <party|music>-grpc
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")/../partyears-backend"

# The venv on the host (systemd); the image's own python in a container (PYTHON=python).
py=${PYTHON:-venv/bin/python}
declare -A PUERTOS=([auth]=8001 [music]=8002 [party]=8003 [queue]=8004 [streaming]=8005)

case "$1" in
    party-eventos) export DJANGO_SETTINGS_MODULE=config.settings.party; exec $py manage.py publicar_eventos ;;
    queue-eventos) export DJANGO_SETTINGS_MODULE=config.settings.queue; exec $py manage.py publicar_eventos ;;
    logs-eventos) export DJANGO_SETTINGS_MODULE=config.settings.logs; exec $py manage.py consumir_eventos ;;
    # One process each instead of replicas: a gRPC server already answers on several threads.
    party-grpc) export DJANGO_SETTINGS_MODULE=config.settings.party; exec $py manage.py servir_grpc ;;
    music-grpc) export DJANGO_SETTINGS_MODULE=config.settings.music; exec $py manage.py servir_grpc ;;
esac

# Replicas instead of one process: Django runs sync views on a single thread under ASGI, so
# one Daphne serves one request at a time (RNF-01). Replica N listens on the base port + 10*(N-1).
servicio=${1%-[2-9]}
replica=1
[ "$servicio" = "$1" ] || replica=${1##*-}
base=${PUERTOS[$servicio]:?"servicio desconocido: $servicio"}
puerto=$((base + 10 * (replica - 1)))
export DJANGO_SETTINGS_MODULE="config.settings.$servicio"

# Only the first party replica: it is the one holding the WebSockets.
if [ "$1" = party ]; then
    # Whoever was inside when the previous process stopped would stay "connected" forever,
    # because the 15 s silence timer died with that process.
    $py manage.py cerrar_desconectados
fi
# One streaming process instead of replicas: it keeps the voice sockets in memory, and nobody is
# in a voice channel after a restart because those sockets died with the previous process.
if [ "$1" = streaming ]; then
    $py manage.py cerrar_voz_abierta
fi

# Daphne instead of runserver: runserver is single-purpose for development. 127.0.0.1 instead
# of 0.0.0.0: the only way in from the network is Caddy's HTTPS (RNF-05).
exec $py -m daphne -b 127.0.0.1 -p "$puerto" config.asgi:application
