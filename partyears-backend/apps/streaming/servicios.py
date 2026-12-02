from django.db import IntegrityError, transaction
from django.utils import timezone

from apps.parties.errores import ErrorApi
from .eventos import avisar
from .models import CanalVoz, PublicacionAudio, RestriccionVoz, SesionVoz

SILENCIO = 'silencio'
BLOQUEO = 'bloqueo'


def fecha_iso(valor):
    return valor.isoformat(timespec='milliseconds').replace('+00:00', 'Z')


def formatear_restriccion(restriccion):
    return {
        'id': str(restriccion.id),
        'usuario_id': str(restriccion.usuario_id),
        'tipo': restriccion.tipo,
        'motivo': restriccion.motivo,
        'iniciada_en': fecha_iso(restriccion.iniciada_en),
    }


def _canal_bloqueado(party_id):
    """El canal de la party, creado la primera vez que se usa, con su fila bloqueada."""
    if not CanalVoz.objects.filter(party_id=party_id).exists():
        try:
            with transaction.atomic():
                CanalVoz.objects.create(party_id=party_id)
        except IntegrityError:
            # Another request created it first; the lock below waits for it.
            pass
    # Locking the channel instead of trusting the checks: a block applied at the same time as
    # an entry must not leave the blocked user inside.
    return CanalVoz.objects.select_for_update().get(party_id=party_id)


def _restriccion_activa(canal, usuario_id, tipo):
    return canal.restricciones.filter(usuario_id=usuario_id, tipo=tipo,
                                      revocada_en__isnull=True).first()


def _sesion_abierta(canal, usuario_id):
    return canal.sesiones.filter(usuario_id=usuario_id, desconectado_en__isnull=True).first()


def _terminar_publicacion(sesion, ahora):
    return PublicacionAudio.objects.filter(sesion_voz=sesion,
                                           terminada_en__isnull=True).update(terminada_en=ahora)


def _cerrar_sesion(canal, usuario_id, ahora):
    """Saca al usuario del canal. Devuelve True si estaba dentro."""
    sesion = _sesion_abierta(canal, usuario_id)
    if sesion is None:
        return False
    _terminar_publicacion(sesion, ahora)
    SesionVoz.objects.filter(id=sesion.id).update(desconectado_en=ahora)
    avisar(canal.party_id, 'voz.salida', {'usuario_id': str(usuario_id)})
    return True


def estado_canal(party_id):
    """Contrato 6: quién está en el canal, quién publica y las restricciones vigentes."""
    canal = CanalVoz.objects.filter(party_id=party_id).first()
    if canal is None:
        return {'party_id': str(party_id), 'participantes': [], 'restricciones': []}
    publicando = set(PublicacionAudio.objects
                     .filter(sesion_voz__canal=canal, terminada_en__isnull=True)
                     .values_list('sesion_voz__usuario_id', flat=True))
    participantes = [
        {'usuario_id': str(sesion.usuario_id), 'publicando': sesion.usuario_id in publicando}
        for sesion in canal.sesiones.filter(desconectado_en__isnull=True).order_by('conectado_en')
    ]
    restricciones = canal.restricciones.filter(revocada_en__isnull=True).order_by('iniciada_en')
    return {
        'party_id': str(party_id),
        'participantes': participantes,
        'restricciones': [formatear_restriccion(r) for r in restricciones],
    }


@transaction.atomic
def entrar(party_id, usuario_id):
    canal = _canal_bloqueado(party_id)
    if _restriccion_activa(canal, usuario_id, BLOQUEO) is not None:
        raise ErrorApi(403, 'VOZ_BLOQUEADA', 'El anfitrión te bloqueó en el canal de voz.')
    if _sesion_abierta(canal, usuario_id) is None:
        SesionVoz.objects.create(canal=canal, usuario_id=usuario_id)
        avisar(party_id, 'voz.ingreso', {'usuario_id': str(usuario_id)})
    return estado_canal(party_id)


@transaction.atomic
def salir(party_id, usuario_id):
    canal = CanalVoz.objects.select_for_update().filter(party_id=party_id).first()
    if canal is not None:
        _cerrar_sesion(canal, usuario_id, timezone.now())


@transaction.atomic
def cambiar_publicacion(party_id, usuario_id, publicando):
    canal = _canal_bloqueado(party_id)
    sesion = _sesion_abierta(canal, usuario_id)
    if sesion is None:
        raise ErrorApi(409, 'FUERA_DEL_CANAL', 'Primero entra al canal de voz.')

    if not publicando:
        if _terminar_publicacion(sesion, timezone.now()):
            avisar(party_id, 'voz.publicando', {'usuario_id': str(usuario_id),
                                                'publicando': False})
        return

    if _restriccion_activa(canal, usuario_id, SILENCIO) is not None:
        raise ErrorApi(403, 'VOZ_SILENCIADA', 'El anfitrión te silenció en el canal de voz.')
    if not sesion.publicaciones.filter(terminada_en__isnull=True).exists():
        PublicacionAudio.objects.create(sesion_voz=sesion)
        avisar(party_id, 'voz.publicando', {'usuario_id': str(usuario_id), 'publicando': True})


def _exigir_anfitrion(party, usuario_id):
    if party['anfitrion_id'] != str(usuario_id):
        raise ErrorApi(403, 'NO_ES_ANFITRION', 'Solo el anfitrión puede hacer esto.')


@transaction.atomic
def restringir(party, actor_id, usuario_id, tipo, motivo):
    """RF-29. Devuelve (restricción, código HTTP)."""
    _exigir_anfitrion(party, actor_id)
    if usuario_id == str(actor_id):
        raise ErrorApi(400, 'DATOS_INVALIDOS', 'No puedes restringirte a ti mismo.')
    if not any(m['usuario_id'] == usuario_id for m in party['miembros']):
        raise ErrorApi(404, 'NO_ENCONTRADO', 'Esa persona no está en la party.')

    canal = _canal_bloqueado(party['id'])
    existente = _restriccion_activa(canal, usuario_id, tipo)
    if existente is not None:
        # The same restriction again leaves the same state: no receipts table in streaming.
        return formatear_restriccion(existente), 200

    restriccion = RestriccionVoz.objects.create(canal=canal, usuario_id=usuario_id,
                                                aplicada_por=actor_id, tipo=tipo, motivo=motivo)
    ahora = timezone.now()
    if tipo == BLOQUEO:
        _cerrar_sesion(canal, usuario_id, ahora)
    else:
        sesion = _sesion_abierta(canal, usuario_id)
        if sesion is not None and _terminar_publicacion(sesion, ahora):
            avisar(canal.party_id, 'voz.publicando', {'usuario_id': usuario_id,
                                                      'publicando': False})
    avisar(canal.party_id, 'voz.restriccion', {'restriccion_id': str(restriccion.id),
                                               'usuario_id': usuario_id, 'tipo': tipo,
                                               'activa': True})
    return formatear_restriccion(restriccion), 201


@transaction.atomic
def quitar_restriccion(party, actor_id, restriccion_id):
    _exigir_anfitrion(party, actor_id)
    canal = _canal_bloqueado(party['id'])
    restriccion = canal.restricciones.filter(id=restriccion_id).first()
    if restriccion is None:
        raise ErrorApi(404, 'NO_ENCONTRADO', 'Esa restricción no existe.')
    if restriccion.revocada_en is not None:
        return
    RestriccionVoz.objects.filter(id=restriccion.id).update(revocada_en=timezone.now())
    avisar(canal.party_id, 'voz.restriccion', {'restriccion_id': str(restriccion.id),
                                               'usuario_id': str(restriccion.usuario_id),
                                               'tipo': restriccion.tipo, 'activa': False})


def esta_en_canal(party_id, usuario_id):
    return SesionVoz.objects.filter(canal__party_id=party_id, usuario_id=usuario_id,
                                    desconectado_en__isnull=True).exists()


def esta_bloqueado(party_id, usuario_id):
    return RestriccionVoz.objects.filter(canal__party_id=party_id, usuario_id=usuario_id,
                                         tipo=BLOQUEO, revocada_en__isnull=True).exists()


@transaction.atomic
def cerrar_por_party(party_id, usuario_id=None):
    """Saca de la voz a quien salió de la party, o a todos si terminó (RF-19, RF-20, RF-30)."""
    canal = CanalVoz.objects.select_for_update().filter(party_id=party_id).first()
    if canal is None:
        return
    ahora = timezone.now()
    if usuario_id is not None:
        _cerrar_sesion(canal, usuario_id, ahora)
        return
    for sesion in canal.sesiones.filter(desconectado_en__isnull=True):
        _cerrar_sesion(canal, sesion.usuario_id, ahora)
    CanalVoz.objects.filter(id=canal.id, cerrado_en__isnull=True).update(cerrado_en=ahora)


@transaction.atomic
def cerrar_sesiones_abiertas():
    """Al arrancar: nadie tiene WebSocket de voz, así que nadie sigue en un canal."""
    ahora = timezone.now()
    PublicacionAudio.objects.filter(terminada_en__isnull=True).update(terminada_en=ahora)
    return SesionVoz.objects.filter(desconectado_en__isnull=True).update(desconectado_en=ahora)
