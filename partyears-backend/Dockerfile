# One image for every backend process; despliegue/docker-compose.yml picks which one runs.
FROM python:3.14-slim

WORKDIR /app/partyears-backend
# Exact versions checked by hash, wheels only: no package can run a setup script while the
# image builds, and a changed file on PyPI fails the build instead of entering the image.
COPY partyears-backend/requirements.lock .
RUN pip install --no-cache-dir --require-hashes --only-binary :all: --no-deps -r requirements.lock

COPY partyears-backend/ .
COPY despliegue/servicio.sh /app/despliegue/servicio.sh

# Secrets are not in the image: .env and claves/ are mounted read-only by compose.
ENV PYTHON=python PYTHONUNBUFFERED=1
# The server's own user (uid 1000) instead of root: it owns the mounted .env and claves/,
# which only their owner can read.
USER 1000:1000
ENTRYPOINT ["/app/despliegue/servicio.sh"]
