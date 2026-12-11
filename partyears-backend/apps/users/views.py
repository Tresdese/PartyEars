from rest_framework.permissions import AllowAny, IsAuthenticated
from rest_framework.throttling import ScopedRateThrottle
from rest_framework.response import Response
from rest_framework.views import APIView

from .servicios import (
    actualizar_perfil,
    cerrar_sesion,
    consultar_perfil,
    consultar_usuarios_por_ids,
    iniciar_sesion,
    registrar_usuario,
    renovar_sesion,
)


class RegistroView(APIView):
    permission_classes = [AllowAny]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = 'registro'

    def post(self, request):
        resultado = registrar_usuario(request.data)
        return Response(resultado, status=201)


class LoginView(APIView):
    permission_classes = [AllowAny]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = 'login'

    def post(self, request):
        resultado = iniciar_sesion(request.data)
        return Response(resultado, status=200)


class RenovarView(APIView):
    permission_classes = [AllowAny]

    def post(self, request):
        resultado = renovar_sesion(request.data)
        return Response(resultado, status=200)


class LogoutView(APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request):
        cerrar_sesion(request.user, request.data)
        return Response(status=204)


class UsuariosView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request):
        resultados = consultar_usuarios_por_ids(request.query_params.get('ids', ''))
        return Response({'resultados': resultados}, status=200)


class PerfilView(APIView):
    permission_classes = [IsAuthenticated]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = 'perfil'

    def get_throttles(self):
        # Only PATCH checks the current password, so only it can be used to guess it.
        return super().get_throttles() if self.request.method == 'PATCH' else []

    def get(self, request):
        return Response(consultar_perfil(request.user), status=200)

    def patch(self, request):
        return Response(actualizar_perfil(request.user, request.data), status=200)
