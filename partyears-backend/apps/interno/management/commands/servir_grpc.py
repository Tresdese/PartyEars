from django.conf import settings
from django.core.management.base import BaseCommand

from apps.interno.servidor import crear_servidor


class Command(BaseCommand):
    help = 'Atiende por gRPC las consultas de los otros servicios (party o music).'

    def handle(self, *args, **opciones):
        servicio = 'party' if 'apps.parties' in settings.INSTALLED_APPS else 'music'
        servidor, _ = crear_servidor(servicio, settings.GRPC_DIRECCION)
        servidor.start()
        self.stdout.write(f'gRPC de {servicio} en {settings.GRPC_DIRECCION}')
        servidor.wait_for_termination()
