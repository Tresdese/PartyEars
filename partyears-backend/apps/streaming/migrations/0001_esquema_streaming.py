from django.db import migrations

# Schema copied from the BD specification, annex A.5, without evento_entrada: nothing consumes
# party.eventos yet (see consumers.py).
CREAR_ESQUEMA_STREAMING = """
CREATE SCHEMA streaming;
CREATE TABLE streaming.canal_voz (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  party_id uuid NOT NULL UNIQUE, -- RE: party.party.id
  version_party bigint NOT NULL DEFAULT 0 CHECK (version_party >= 0),
  nombre varchar(80) NOT NULL DEFAULT 'Canto'
    CHECK (btrim(nombre) <> ''),
  creado_en timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
  cerrado_en timestamptz,
  CHECK (cerrado_en IS NULL OR cerrado_en >= creado_en)
);
CREATE TABLE streaming.sesion_voz (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  canal_id uuid NOT NULL REFERENCES streaming.canal_voz(id)
    ON DELETE RESTRICT,
  usuario_id uuid NOT NULL, -- RE: auth.usuario.id
  conectado_en timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
  desconectado_en timestamptz,
  CHECK (desconectado_en IS NULL OR
    desconectado_en >= conectado_en)
);
CREATE UNIQUE INDEX sesion_voz_abierta_uq
  ON streaming.sesion_voz (canal_id, usuario_id)
  WHERE desconectado_en IS NULL;
CREATE INDEX sesion_voz_historial_ix
  ON streaming.sesion_voz (canal_id, conectado_en DESC);
CREATE TABLE streaming.publicacion_audio (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  sesion_voz_id uuid NOT NULL REFERENCES streaming.sesion_voz(id)
    ON DELETE RESTRICT,
  iniciada_en timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
  terminada_en timestamptz,
  CHECK (terminada_en IS NULL OR terminada_en >= iniciada_en)
);
CREATE UNIQUE INDEX publicacion_abierta_uq
  ON streaming.publicacion_audio (sesion_voz_id)
  WHERE terminada_en IS NULL;
CREATE INDEX publicacion_sesion_historial_ix
  ON streaming.publicacion_audio (sesion_voz_id, iniciada_en DESC);
CREATE TABLE streaming.restriccion_voz (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  canal_id uuid NOT NULL REFERENCES streaming.canal_voz(id)
    ON DELETE RESTRICT,
  usuario_id uuid NOT NULL, -- RE: auth.usuario.id
  aplicada_por uuid NOT NULL, -- RE: auth.usuario.id
  tipo varchar(12) NOT NULL
    CHECK (tipo IN ('silencio', 'bloqueo')),
  motivo varchar(250),
  iniciada_en timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
  expira_en timestamptz,
  revocada_en timestamptz,
  CHECK (expira_en IS NULL OR expira_en > iniciada_en),
  CHECK (revocada_en IS NULL OR revocada_en >= iniciada_en)
);
CREATE INDEX restriccion_usuario_ix
  ON streaming.restriccion_voz (canal_id, usuario_id, iniciada_en);
"""

BORRAR_ESQUEMA_STREAMING = 'DROP SCHEMA streaming CASCADE;'


class Migration(migrations.Migration):
    initial = True

    dependencies = []

    operations = [
        migrations.RunSQL(CREAR_ESQUEMA_STREAMING, BORRAR_ESQUEMA_STREAMING),
    ]
