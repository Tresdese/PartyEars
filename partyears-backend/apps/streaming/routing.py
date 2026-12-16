from django.urls import path

from .consumers import StreamingConsumer

websocket_urlpatterns = [
    path('ws/v1/streaming/parties/<uuid:party_id>/', StreamingConsumer.as_asgi()),
]
