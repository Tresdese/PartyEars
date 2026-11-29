#!/usr/bin/env bash
# Starts one piece of the backend for systemd (T-22): a web service or an event worker.
# Usage: servicio.sh <auth|music|party|queue|party-eventos|queue-eventos|logs-eventos>
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")/../partyears-backend"

py=venv/bin/python
declare -A PUERTOS=([auth]=8001 [music]=8002 [party]=8003 [queue]=8004)

case "$1" in
    party-eventos) export DJANGO_SETTINGS_MODULE=config.settings.party; exec $py manage.py publicar_eventos ;;
    queue-eventos) export DJANGO_SETTINGS_MODULE=config.settings.queue; exec $py manage.py publicar_eventos ;;
    logs-eventos) export DJANGO_SETTINGS_MODULE=config.settings.logs; exec $py manage.py consumir_eventos ;;
esac

servicio=$1
puerto=${PUERTOS[$servicio]:?"servicio desconocido: $servicio"}
export DJANGO_SETTINGS_MODULE="config.settings.$servicio"

if [ "$servicio" = party ]; then
    # Whoever was inside when the previous process stopped would stay "connected" forever,
    # because the 15 s silence timer died with that process.
    $py manage.py cerrar_desconectados
fi

# Daphne instead of runserver: runserver is single-purpose for development. 127.0.0.1 instead
# of 0.0.0.0: the only way in from the network is Caddy's HTTPS (RNF-05).
exec venv/bin/daphne -b 127.0.0.1 -p "$puerto" config.asgi:application
