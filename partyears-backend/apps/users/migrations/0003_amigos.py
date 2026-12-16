import uuid

import django.utils.timezone
from django.db import migrations, models

CREAR = """
CREATE TABLE auth.amistad (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    solicitante_id uuid NOT NULL REFERENCES auth.usuario(id) ON DELETE CASCADE,
    destinatario_id uuid NOT NULL REFERENCES auth.usuario(id) ON DELETE CASCADE,
    estado varchar(16) NOT NULL CHECK (estado IN ('pendiente', 'aceptada')),
    creada_en timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CHECK (solicitante_id <> destinatario_id)
);

-- One row per pair whatever the direction: a request from B to A while A already asked B is
-- the same friendship.
CREATE UNIQUE INDEX amistad_par_uq ON auth.amistad
    (LEAST(solicitante_id, destinatario_id), GREATEST(solicitante_id, destinatario_id));
CREATE INDEX amistad_destinatario_ix ON auth.amistad (destinatario_id);

CREATE TABLE auth.invitacion (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    de_id uuid NOT NULL REFERENCES auth.usuario(id) ON DELETE CASCADE,
    para_id uuid NOT NULL REFERENCES auth.usuario(id) ON DELETE CASCADE,
    party_id uuid NOT NULL,
    codigo varchar(6) NOT NULL CHECK (btrim(codigo) <> ''),
    nombre_party varchar(100) NOT NULL,
    creada_en timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX invitacion_para_ix ON auth.invitacion (para_id, creada_en);
"""

BORRAR = "DROP TABLE auth.invitacion; DROP TABLE auth.amistad;"


class Migration(migrations.Migration):

    dependencies = [
        ('users', '0002_modelos_users'),
    ]

    operations = [
        migrations.RunSQL(CREAR, BORRAR),
        migrations.CreateModel(
            name='Amistad',
            fields=[
                ('id', models.UUIDField(default=uuid.uuid4, primary_key=True, serialize=False)),
                ('estado', models.CharField(max_length=16)),
                ('creada_en', models.DateTimeField(default=django.utils.timezone.now)),
                ('solicitante', models.ForeignKey(db_column='solicitante_id', on_delete=models.deletion.DO_NOTHING,
                                                  related_name='+', to='users.usuario')),
                ('destinatario', models.ForeignKey(db_column='destinatario_id', on_delete=models.deletion.DO_NOTHING,
                                                   related_name='+', to='users.usuario')),
            ],
            options={'db_table': '"auth"."amistad"', 'managed': False},
        ),
        migrations.CreateModel(
            name='Invitacion',
            fields=[
                ('id', models.UUIDField(default=uuid.uuid4, primary_key=True, serialize=False)),
                ('party_id', models.UUIDField()),
                ('codigo', models.CharField(max_length=6)),
                ('nombre_party', models.CharField(max_length=100)),
                ('creada_en', models.DateTimeField(default=django.utils.timezone.now)),
                ('de', models.ForeignKey(db_column='de_id', on_delete=models.deletion.DO_NOTHING,
                                         related_name='+', to='users.usuario')),
                ('para', models.ForeignKey(db_column='para_id', on_delete=models.deletion.DO_NOTHING,
                                           related_name='+', to='users.usuario')),
            ],
            options={'db_table': '"auth"."invitacion"', 'managed': False},
        ),
    ]
