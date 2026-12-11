# One image for every backend process; despliegue/docker-compose.yml picks which one runs.
FROM python:3.14-slim

WORKDIR /app/partyears-backend
COPY partyears-backend/requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY partyears-backend/ .
COPY despliegue/servicio.sh /app/despliegue/servicio.sh

# Secrets are not in the image: .env and claves/ are mounted read-only by compose.
ENV PYTHON=python PYTHONUNBUFFERED=1
ENTRYPOINT ["/app/despliegue/servicio.sh"]
