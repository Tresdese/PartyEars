from django.urls import path

from .views import (EntrarView, PublicacionView, RestriccionesView, RestriccionView, SalirView,
                    VozView)

RAIZ = 'api/v1/streaming/parties/<uuid:party_id>/voz'

urlpatterns = [
    path(RAIZ, VozView.as_view()),
    path(f'{RAIZ}/entrar', EntrarView.as_view()),
    path(f'{RAIZ}/salir', SalirView.as_view()),
    path(f'{RAIZ}/publicacion', PublicacionView.as_view()),
    path(f'{RAIZ}/restricciones', RestriccionesView.as_view()),
    path(f'{RAIZ}/restricciones/<uuid:restriccion_id>', RestriccionView.as_view()),
]
