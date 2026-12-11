"""Amigos e invitaciones a parties: invitar sin pasar el código a mano (pedido del profesor, sin RF aún)."""
import re
import uuid
from datetime import timedelta

from django.db import IntegrityError, transaction
from django.db.models import Q
from django.utils import timezone

from .errores import ErrorApi, datos_invalidos
from .models import Amistad, Invitacion, Usuario
from .servicios import formatear_fecha

# An invitation older than this is not shown: the party has most likely ended by then.
VIGENCIA_INVITACION = timedelta(hours=12)
_CODIGO = re.compile(r'^[A-Z0-9]{6}$')


def _usuario(u):
    return {'id': str(u.id), 'nombre_usuario': u.nombre_usuario}


def _uuid(valor, campo):
    try:
        return uuid.UUID(str(valor))
    except ValueError:
        raise datos_invalidos(detalles={campo: ['Formato de UUID inválido.']})


def _no_encontrada():
    return ErrorApi(404, 'NO_ENCONTRADO', 'La solicitud de amistad no existe.')


def listar_amigos(yo) -> dict:
    amistades = (Amistad.objects.filter(Q(solicitante_id=yo.id) | Q(destinatario_id=yo.id))
                 .select_related('solicitante', 'destinatario')
                 .order_by('creada_en'))
    amigos, recibidas, enviadas = [], [], []
    for a in amistades:
        enviada_por_mi = str(a.solicitante_id) == str(yo.id)
        otro = a.destinatario if enviada_por_mi else a.solicitante
        entrada = {'amistad_id': str(a.id), 'usuario': _usuario(otro)}
        if a.estado == Amistad.ACEPTADA:
            amigos.append(entrada)
        elif enviada_por_mi:
            enviadas.append(entrada)
        else:
            recibidas.append(entrada)
    amigos.sort(key=lambda e: e['usuario']['nombre_usuario'].lower())
    return {'amigos': amigos, 'recibidas': recibidas, 'enviadas': enviadas}


def solicitar_amistad(yo, datos) -> tuple[dict, int]:
    nombre = datos.get('nombre_usuario') if isinstance(datos, dict) else None
    if not isinstance(nombre, str) or not nombre.strip():
        raise datos_invalidos(detalles={'nombre_usuario': ['Este campo es obligatorio.']})
    otro = Usuario.objects.filter(nombre_usuario__iexact=nombre.strip(), activo=True).first()
    if otro is None:
        raise ErrorApi(404, 'NO_ENCONTRADO', 'No existe un usuario con ese nombre.')
    if str(otro.id) == str(yo.id):
        raise datos_invalidos('No puedes agregarte a ti mismo.')

    with transaction.atomic():
        existente = (Amistad.objects.select_for_update()
                     .filter(Q(solicitante_id=yo.id, destinatario_id=otro.id)
                             | Q(solicitante_id=otro.id, destinatario_id=yo.id)).first())
        if existente is not None:
            if existente.estado == Amistad.ACEPTADA:
                raise ErrorApi(409, 'YA_SON_AMIGOS', 'Ya son amigos.')
            if str(existente.solicitante_id) == str(yo.id):
                raise ErrorApi(409, 'SOLICITUD_EXISTENTE', 'Ya le enviaste una solicitud.')
            # They had already asked me: asking back is accepting.
            existente.estado = Amistad.ACEPTADA
            existente.save(update_fields=['estado'])
            return {'amistad_id': str(existente.id), 'estado': existente.estado, 'usuario': _usuario(otro)}, 200
        try:
            with transaction.atomic():
                nueva = Amistad.objects.create(solicitante_id=yo.id, destinatario_id=otro.id,
                                               estado=Amistad.PENDIENTE)
        except IntegrityError:
            # Both asked at the same instant; the unique pair index let only one through.
            raise ErrorApi(409, 'SOLICITUD_EXISTENTE', 'Ya hay una solicitud entre ustedes.')
    return {'amistad_id': str(nueva.id), 'estado': nueva.estado, 'usuario': _usuario(otro)}, 201


def aceptar_amistad(yo, amistad_id) -> dict:
    amistad_id = _uuid(amistad_id, 'amistad_id')
    with transaction.atomic():
        amistad = (Amistad.objects.select_for_update()
                   .filter(id=amistad_id, destinatario_id=yo.id, estado=Amistad.PENDIENTE).first())
        if amistad is None:
            raise _no_encontrada()
        amistad.estado = Amistad.ACEPTADA
        amistad.save(update_fields=['estado'])
    return {'amistad_id': str(amistad.id), 'estado': amistad.estado}


def eliminar_amistad(yo, amistad_id) -> None:
    """Rechaza, cancela o termina una amistad: cualquiera de los dos puede hacerlo."""
    amistad_id = _uuid(amistad_id, 'amistad_id')
    borradas, _ = Amistad.objects.filter(Q(solicitante_id=yo.id) | Q(destinatario_id=yo.id),
                                         id=amistad_id).delete()
    if not borradas:
        raise _no_encontrada()


def _son_amigos(a, b) -> bool:
    return Amistad.objects.filter(Q(solicitante_id=a, destinatario_id=b) | Q(solicitante_id=b, destinatario_id=a),
                                  estado=Amistad.ACEPTADA).exists()


def invitar(yo, datos) -> dict:
    if not isinstance(datos, dict):
        raise datos_invalidos('El cuerpo de la petición debe ser un objeto JSON.')
    para = _uuid(datos.get('para'), 'para')
    party_id = _uuid(datos.get('party_id'), 'party_id')
    codigo = datos.get('codigo')
    nombre = datos.get('nombre_party')
    errores = {}
    if not isinstance(codigo, str) or not _CODIGO.match(codigo):
        errores['codigo'] = ['Debe tener 6 letras mayúsculas o dígitos.']
    if not isinstance(nombre, str) or not nombre.strip() or len(nombre) > 100:
        errores['nombre_party'] = ['Debe tener entre 1 y 100 caracteres.']
    if errores:
        raise datos_invalidos(detalles=errores)
    # The code is not checked against party: whoever receives it still goes through unirse,
    # which validates it, and the sender already knows it.
    if not _son_amigos(yo.id, para):
        raise ErrorApi(403, 'NO_SON_AMIGOS', 'Solo puedes invitar a tus amigos.')
    with transaction.atomic():
        # Inviting again to the same party refreshes the invitation instead of repeating it.
        Invitacion.objects.filter(de_id=yo.id, para_id=para, party_id=party_id).delete()
        invitacion = Invitacion.objects.create(de_id=yo.id, para_id=para, party_id=party_id,
                                               codigo=codigo, nombre_party=nombre.strip())
    return {'id': str(invitacion.id)}


def listar_invitaciones(yo) -> list:
    desde = timezone.now() - VIGENCIA_INVITACION
    invitaciones = (Invitacion.objects.filter(para_id=yo.id, creada_en__gte=desde)
                    .select_related('de').order_by('-creada_en'))
    return [{'id': str(i.id), 'de': _usuario(i.de), 'party_id': str(i.party_id), 'codigo': i.codigo,
             'nombre_party': i.nombre_party, 'creada_en': formatear_fecha(i.creada_en)} for i in invitaciones]


def descartar_invitacion(yo, invitacion_id) -> None:
    invitacion_id = _uuid(invitacion_id, 'invitacion_id')
    borradas, _ = Invitacion.objects.filter(id=invitacion_id, para_id=yo.id).delete()
    if not borradas:
        raise ErrorApi(404, 'NO_ENCONTRADO', 'La invitación no existe.')
