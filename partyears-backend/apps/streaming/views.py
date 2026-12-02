import uuid

from rest_framework.response import Response
from rest_framework.views import APIView

from apps.musicqueue.cliente_party import consultar_party
from apps.parties.errores import datos_invalidos
from .servicios import (BLOQUEO, SILENCIO, cambiar_publicacion, entrar, estado_canal,
                        quitar_restriccion, restringir, salir)

LONGITUD_MAXIMA_MOTIVO = 250


def validar_restriccion(cuerpo):
    if not isinstance(cuerpo, dict):
        raise datos_invalidos('El cuerpo de la petición debe ser un objeto JSON.')
    try:
        usuario_id = str(uuid.UUID(str(cuerpo.get('usuario_id'))))
    except ValueError:
        raise datos_invalidos('Elige a quién restringir.', 'usuario_id', ['Debe ser un UUID.'])
    tipo = cuerpo.get('tipo')
    if tipo not in (SILENCIO, BLOQUEO):
        raise datos_invalidos('Elige silencio o bloqueo.', 'tipo',
                              ['Debe ser silencio o bloqueo.'])
    motivo = cuerpo.get('motivo')
    if motivo is not None and (not isinstance(motivo, str)
                               or len(motivo) > LONGITUD_MAXIMA_MOTIVO):
        raise datos_invalidos('El motivo no es válido.', 'motivo',
                              [f'Texto de hasta {LONGITUD_MAXIMA_MOTIVO} caracteres o null.'])
    return usuario_id, tipo, motivo or None


class VozView(APIView):
    """GET /api/v1/streaming/parties/{party_id}/voz (RF-27)."""

    def get(self, request, party_id):
        consultar_party(request.auth, party_id)
        return Response(estado_canal(party_id))


class EntrarView(APIView):
    """POST /api/v1/streaming/parties/{party_id}/voz/entrar (RF-27)."""

    def post(self, request, party_id):
        consultar_party(request.auth, party_id)
        return Response(entrar(party_id, request.user.id))


class SalirView(APIView):
    """POST /api/v1/streaming/parties/{party_id}/voz/salir (RF-27)."""

    def post(self, request, party_id):
        # Without asking party: whoever left the party or was expelled must still get out.
        salir(party_id, request.user.id)
        return Response(status=204)


class PublicacionView(APIView):
    """PUT /api/v1/streaming/parties/{party_id}/voz/publicacion (RF-28)."""

    def put(self, request, party_id):
        publicando = request.data.get('publicando') if isinstance(request.data, dict) else None
        if not isinstance(publicando, bool):
            raise datos_invalidos('Indica si publicas audio.', 'publicando',
                                  ['Debe ser true o false.'])
        consultar_party(request.auth, party_id)
        cambiar_publicacion(party_id, request.user.id, publicando)
        return Response(status=204)


class RestriccionesView(APIView):
    """POST /api/v1/streaming/parties/{party_id}/voz/restricciones (RF-29)."""

    def post(self, request, party_id):
        usuario_id, tipo, motivo = validar_restriccion(request.data)
        party = consultar_party(request.auth, party_id)
        restriccion, codigo_http = restringir(party, request.user.id, usuario_id, tipo, motivo)
        return Response(restriccion, status=codigo_http)


class RestriccionView(APIView):
    """DELETE /api/v1/streaming/parties/{party_id}/voz/restricciones/{restriccion_id} (RF-29)."""

    def delete(self, request, party_id, restriccion_id):
        party = consultar_party(request.auth, party_id)
        quitar_restriccion(party, request.user.id, restriccion_id)
        return Response(status=204)
