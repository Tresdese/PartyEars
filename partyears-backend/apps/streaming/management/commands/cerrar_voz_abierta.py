from django.core.management.base import BaseCommand

from apps.streaming.servicios import cerrar_sesiones_abiertas


class Command(BaseCommand):
    help = ('Al arrancar streaming: cierra las sesiones de voz y publicaciones que quedaron '
            'abiertas cuando se apagó el proceso anterior. Sus WebSocket ya no existen, así que '
            'los demás verían participantes fantasma. No usar si otro proceso streaming usa la '
            'misma base al mismo tiempo.')

    def handle(self, *args, **opciones):
        cerradas = cerrar_sesiones_abiertas()
        self.stdout.write(f'Sesiones de voz que quedaron abiertas y se cerraron: {cerradas}')
