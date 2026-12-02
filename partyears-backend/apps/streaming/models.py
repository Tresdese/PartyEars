import uuid

from django.db import models
from django.utils import timezone


class CanalVoz(models.Model):
    id = models.UUIDField(primary_key=True, default=uuid.uuid4)
    party_id = models.UUIDField(unique=True)
    creado_en = models.DateTimeField(default=timezone.now)
    cerrado_en = models.DateTimeField(null=True)

    class Meta:
        managed = False
        db_table = '"streaming"."canal_voz"'


class SesionVoz(models.Model):
    id = models.UUIDField(primary_key=True, default=uuid.uuid4)
    canal = models.ForeignKey(CanalVoz, on_delete=models.DO_NOTHING, db_column='canal_id',
                              related_name='sesiones')
    usuario_id = models.UUIDField()
    conectado_en = models.DateTimeField(default=timezone.now)
    desconectado_en = models.DateTimeField(null=True)

    class Meta:
        managed = False
        db_table = '"streaming"."sesion_voz"'


class PublicacionAudio(models.Model):
    id = models.UUIDField(primary_key=True, default=uuid.uuid4)
    sesion_voz = models.ForeignKey(SesionVoz, on_delete=models.DO_NOTHING,
                                   db_column='sesion_voz_id', related_name='publicaciones')
    iniciada_en = models.DateTimeField(default=timezone.now)
    terminada_en = models.DateTimeField(null=True)

    class Meta:
        managed = False
        db_table = '"streaming"."publicacion_audio"'


class RestriccionVoz(models.Model):
    id = models.UUIDField(primary_key=True, default=uuid.uuid4)
    canal = models.ForeignKey(CanalVoz, on_delete=models.DO_NOTHING, db_column='canal_id',
                              related_name='restricciones')
    usuario_id = models.UUIDField()
    aplicada_por = models.UUIDField()
    tipo = models.CharField(max_length=12)
    motivo = models.CharField(max_length=250, null=True)
    iniciada_en = models.DateTimeField(default=timezone.now)
    revocada_en = models.DateTimeField(null=True)

    class Meta:
        managed = False
        db_table = '"streaming"."restriccion_voz"'
