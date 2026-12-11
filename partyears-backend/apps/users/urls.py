from django.urls import path

from .views import (AceptarAmistadView, AmigosView, AmistadView, InvitacionesView, InvitacionView, LoginView,
                    LogoutView, PerfilView, RegistroView, RenovarView, UsuariosView)

urlpatterns = [
    path('api/v1/auth/registro', RegistroView.as_view()),
    path('api/v1/auth/login', LoginView.as_view()),
    path('api/v1/auth/renovar', RenovarView.as_view()),
    path('api/v1/auth/logout', LogoutView.as_view()),
    path('api/v1/auth/usuarios', UsuariosView.as_view()),
    path('api/v1/auth/perfil', PerfilView.as_view()),
    path('api/v1/auth/amigos', AmigosView.as_view()),
    path('api/v1/auth/amigos/<str:amistad_id>', AmistadView.as_view()),
    path('api/v1/auth/amigos/<str:amistad_id>/aceptar', AceptarAmistadView.as_view()),
    path('api/v1/auth/invitaciones', InvitacionesView.as_view()),
    path('api/v1/auth/invitaciones/<str:invitacion_id>', InvitacionView.as_view()),
]
