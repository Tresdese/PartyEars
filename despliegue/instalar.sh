#!/usr/bin/env bash
# Installs or updates PartyEars on the server (T-22): in containers (docker-compose.yml), or with
# --systemd as systemd user services. Run it again after every git pull. Only one of the two
# runs at a time: they use the same ports. systemd needs linger (sudo loginctl enable-linger) once.
set -euo pipefail
raiz=$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)
modo=${1:-contenedores}
[ "$modo" = contenedores ] || [ "$modo" = --systemd ] || { echo "Uso: $0 [--systemd]" >&2; exit 2; }
CADDY_VERSION=2.10.2

cd "$raiz/partyears-backend"
[ -d venv ] || python3 -m venv venv
venv/bin/pip install -q -r requirements.txt

# A key pair of this server instead of the dev one: tokens signed here are only valid here.
if [ ! -f claves/privada.pem ]; then
    mkdir -p claves
    chmod 700 claves
    openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out claves/privada.pem
    openssl rsa -in claves/privada.pem -pubout -out claves/publica.pem
fi
[ -f .env ] || "$raiz/despliegue/generar-env.sh"

bin="$raiz/despliegue/bin"
if [ ! -x "$bin/caddy" ] || ! "$bin/caddy" version | grep -q "^v$CADDY_VERSION "; then
    tmp=$(mktemp -d)
    base="https://github.com/caddyserver/caddy/releases/download/v$CADDY_VERSION"
    archivo="caddy_${CADDY_VERSION}_linux_amd64.tar.gz"
    curl -fsSL -o "$tmp/$archivo" "$base/$archivo"
    curl -fsSL -o "$tmp/sumas.txt" "$base/caddy_${CADDY_VERSION}_checksums.txt"
    (cd "$tmp" && grep " $archivo\$" sumas.txt | sha512sum -c --quiet -)
    tar -xzf "$tmp/$archivo" -C "$tmp" caddy
    mkdir -p "$bin"
    mv "$tmp/caddy" "$bin/caddy"
    rm -rf "$tmp"
fi

# Here instead of when each service starts: four replicas would race to migrate the same base.
for servicio in auth music party queue streaming logs; do
    DJANGO_SETTINGS_MODULE="config.settings.$servicio" venv/bin/python manage.py migrate --noinput
done

compose=(docker compose -f "$raiz/despliegue/docker-compose.yml")
if [ "$modo" = contenedores ]; then
    "${compose[@]}" build
    # Stopped and disabled so it does not take the ports back at the next boot.
    systemctl --user disable --now partyears.target 2>/dev/null || true
    "${compose[@]}" up -d --remove-orphans
    echo "Listo. Estado: docker compose -f despliegue/docker-compose.yml ps"
else
    "${compose[@]}" down 2>/dev/null || true
    unidades="$HOME/.config/systemd/user"
    mkdir -p "$unidades"
    for unidad in "$raiz"/despliegue/systemd/*; do
        sed "s#@RAIZ@#$raiz#g" "$unidad" > "$unidades/$(basename "$unidad")"
    done
    systemctl --user daemon-reload
    systemctl --user enable partyears.target
    systemctl --user restart partyears.target
    echo "Listo. Estado: systemctl --user list-units 'partyears*'"
fi
echo "Certificado raíz para los clientes: ~/.local/share/caddy/pki/authorities/local/root.crt"
