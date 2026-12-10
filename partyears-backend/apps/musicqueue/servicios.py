import hashlib
import json
import logging
import math
import uuid
from datetime import timedelta, timezone as zona_utc

from asgiref.sync import async_to_sync
from django.db import connection, transaction
from django.db.models import Max
from django.utils import timezone
from redis.exceptions import RedisError

from apps.parties.errores import ErrorApi
from apps.mensajeria.publicador import TIPO_OPERACION, datos_operacion
from apps.parties.eventos import publicar
from .models import Cola, ElementoCola, EventoSalida, OperacionConfirmada

logger = logging.getLogger(__name__)

OPERACION_AGREGAR = 'cola.agregar'
OPERACION_REORDENAR = 'cola.reordenar'
OPERACION_RETIRAR = 'cola.retirar'
OPERACION_REPRODUCCION = 'cola.reproduccion'
OPERACION_TERMINADA = 'cola.terminada'
# Same lead as the T-31 test (1.5 s): clients receive the state, pre-seek and all start at
# referencia_en instead of whenever the message reaches each one.
ADELANTO_ARRANQUE = timedelta(milliseconds=1500)
ACCIONES_DEL_ANFITRION = ('iniciar', 'pausar', 'reanudar', 'buscar')
ESTADOS_VISIBLES = ('pendiente', 'reproduciendo', 'pausada')
# A member's player may end a little before the server's clock says so (contract 5.3).
MARGEN_FIN_MS = 2000
PERMISO_APORTAR = 'puede_aportar'
PERMISO_MODIFICAR = 'puede_modificar_cola'
CAMPO_PARTY = 'party_id'
CAMPO_USUARIO = 'usuario_id'


def fecha_iso(valor):
    if valor is None:
        return None
    return valor.astimezone(zona_utc.utc).isoformat(timespec='milliseconds').replace('+00:00', 'Z')


def huella(datos):
    texto = json.dumps(datos, sort_keys=True, separators=(',', ':'), ensure_ascii=False)
    return hashlib.sha256(texto.encode('utf-8')).digest()


def leer_clave_idempotencia(valor):
    try:
        return uuid.UUID(valor or '')
    except ValueError:
        raise ErrorApi(400, 'DATOS_INVALIDOS',
                       'Falta la cabecera Idempotency-Key o no es un UUID válido.')


def es_anfitrion(party, usuario_id):
    return party['anfitrion_id'] == str(usuario_id)


def exigir_anfitrion(party, usuario_id):
    if not es_anfitrion(party, usuario_id):
        raise ErrorApi(403, 'NO_ES_ANFITRION', 'Solo el anfitrión controla la reproducción.')


def _miembro(party, usuario_id):
    return next((m for m in party['miembros'] if m['usuario_id'] == str(usuario_id)), None)


def exigir_permiso(party, usuario_id, permiso):
    """El anfitrión siempre puede; los demás, según su permiso (RF-11 a RF-13)."""
    if es_anfitrion(party, usuario_id):
        return
    miembro = _miembro(party, usuario_id)
    if miembro is None or not miembro[permiso]:
        raise ErrorApi(403, 'SIN_PERMISO', 'No tienes permiso para cambiar la cola.')


def _de_party(party_id):
    return (CAMPO_PARTY, str(party_id))


def _de_usuario(usuario_id):
    return (CAMPO_USUARIO, str(usuario_id))


def _crear_cola_si_falta(propietario):
    # ON CONFLICT instead of get_or_create: two first requests at once would both try to insert.
    campo, valor = propietario
    if campo == CAMPO_PARTY:
        sql = ('INSERT INTO queue.cola (party_id, version_party) VALUES (%s, 0) '
               'ON CONFLICT (party_id) DO NOTHING')
    else:
        sql = 'INSERT INTO queue.cola (usuario_id) VALUES (%s) ON CONFLICT (usuario_id) DO NOTHING'
    with connection.cursor() as cursor:
        cursor.execute(sql, [valor])


def _bloquear_cola(propietario):
    _crear_cola_si_falta(propietario)
    campo, valor = propietario
    return Cola.objects.select_for_update().get(**{campo: valor})


def _bloquear_clave(actor_id, clave):
    with connection.cursor() as cursor:
        cursor.execute('SELECT pg_advisory_xact_lock(hashtextextended(%s, 0))',
                       [f'{actor_id}:{clave}'])


def _es_compartida(cola):
    return cola.party_id is not None


def _adelanto(cola):
    # No lead for the individual queue: there is a single client, nobody to wait for.
    return ADELANTO_ARRANQUE if _es_compartida(cola) else timedelta(0)


def formatear_elemento(elemento):
    return {
        'id': str(elemento.id),
        'recurso_audio_id': str(elemento.recurso_audio_id),
        'agregado_por': str(elemento.agregado_por),
        'orden': elemento.orden,
        'estado': elemento.estado,
        'agregado_en': fecha_iso(elemento.agregado_en),
    }


def _elemento_actual(cola):
    return cola.elementos.filter(estado__in=('reproduciendo', 'pausada')).first()


def estado_reproduccion(cola, actual):
    """Contrato 5.3. Sin actual, la reproducción está detenida."""
    return {
        'cola_id': str(cola.id),
        'version': cola.version,
        'elemento_id': str(actual.id) if actual else None,
        'recurso_audio_id': str(actual.recurso_audio_id) if actual else None,
        'estado': actual.estado if actual else 'detenida',
        'posicion_base_ms': actual.posicion_base_ms if actual else 0,
        'referencia_en': fecha_iso(actual.referencia_en) if actual else None,
        # TODO(T-14): music does not exist yet; the client ends the song by its own player.
        'duracion_ms': None,
    }


def estado_cola(cola):
    """Estado con el formato del contrato (sección 5)."""
    elementos = list(cola.elementos.filter(estado__in=ESTADOS_VISIBLES).order_by('orden'))
    actual = next((e for e in elementos if e.estado != 'pendiente'), None)
    return {
        'id': str(cola.id),
        'modalidad': 'compartida' if _es_compartida(cola) else 'individual',
        'version': cola.version,
        'actual': None if actual is None else {'elemento': formatear_elemento(actual),
                                               'reproduccion': estado_reproduccion(cola, actual)},
        'pendientes': [formatear_elemento(e) for e in elementos if e.estado == 'pendiente'],
    }


def _consultar(propietario):
    _crear_cola_si_falta(propietario)
    campo, valor = propietario
    return estado_cola(Cola.objects.get(**{campo: valor}))


def consultar_cola(party_id):
    return _consultar(_de_party(party_id))


def consultar_mi_cola(usuario_id):
    """Contrato 5.1: la cola individual se crea la primera vez que se consulta."""
    return _consultar(_de_usuario(usuario_id))


def operacion_confirmada(actor_id, clave):
    """Si ya hay un resultado guardado con esa clave: el reintento lo recibe sin otra consulta."""
    return OperacionConfirmada.objects.filter(actor_id=actor_id, clave=clave).exists()


def _operacion_previa(actor_id, clave, solicitud):
    previa = OperacionConfirmada.objects.filter(actor_id=actor_id, clave=clave).first()
    if previa is not None and bytes(previa.solicitud_sha256) != solicitud:
        raise ErrorApi(409, 'IDEMPOTENCIA_CONFLICTO',
                       'Esa clave ya se usó con una solicitud distinta.')
    return previa


def _exigir_version(cola, version_esperada):
    if cola.version != version_esperada:
        raise ErrorApi(409, 'VERSION_OBSOLETA', 'La cola cambió. Recarga para ver la actual.',
                       {'version_actual': cola.version})


def _registrar_operacion(cola, usuario_id, clave, operacion, solicitud, codigo_http, ahora):
    cola.version += 1
    cola.save(update_fields=['version'])
    OperacionConfirmada.objects.create(
        actor_id=usuario_id, clave=clave, operacion=operacion, solicitud_sha256=solicitud,
        codigo_respuesta=codigo_http, resultado={'cola_id': str(cola.id), 'version': cola.version},
        confirmada_en=ahora,
    )
    if not _es_compartida(cola):
        # Not for the individual queue: RF-34 traces party operations, and this one has none.
        return
    # Outbox only instead of _emitir: this copy is for logs (RF-34), not for the clients.
    EventoSalida.objects.create(
        agregado_id=cola.id, version=cola.version, tipo=TIPO_OPERACION, creado_en=ahora,
        datos=datos_operacion(usuario_id, cola.party_id, operacion, codigo_http, clave=clave))


def registrar_rechazo(actor_id, party_id, operacion, error, clave):
    """RF-34: deja en el outbox una operación rechazada, después de deshacer sus cambios."""
    cola = Cola.objects.filter(party_id=party_id).first()
    if cola is None:
        return
    EventoSalida.objects.create(
        agregado_id=cola.id, version=cola.version, tipo=TIPO_OPERACION,
        datos=datos_operacion(actor_id, party_id, operacion, error.estado, error.codigo, clave))


def _avisar_en_vivo(evento, party_id):
    # Logging instead of failing the request: the change is already committed, and members
    # who miss the live event catch up through the snapshot (contract 7.5).
    try:
        async_to_sync(publicar)(str(party_id), evento.tipo, evento.datos, evento.version,
                                evento_id=evento.id)
    except (RedisError, OSError):
        logger.exception('No se pudo avisar %s de la cola %s', evento.tipo, evento.agregado_id)


def _emitir(cola, tipo, datos, ahora):
    if not _es_compartida(cola):
        # Contract 5.1: no WebSocket for the individual queue, each response carries its state.
        return
    evento = EventoSalida.objects.create(agregado_id=cola.id, version=cola.version, tipo=tipo,
                                         datos=datos, creado_en=ahora)
    # After commit instead of right away: a rolled back change must never reach the clients.
    transaction.on_commit(lambda: _avisar_en_vivo(evento, cola.party_id))


def _confirmar(cola, usuario_id, clave, operacion, solicitud, codigo_http, ahora):
    _registrar_operacion(cola, usuario_id, clave, operacion, solicitud, codigo_http, ahora)
    estado = estado_cola(cola)
    _emitir(cola, 'cola.actualizada', estado, ahora)
    return estado, codigo_http


def _elemento_pendiente(cola, elemento_id):
    elemento = cola.elementos.filter(id=elemento_id).first()
    if elemento is None:
        raise ErrorApi(404, 'NO_ENCONTRADO', 'Esa canción ya no está en la cola.')
    if elemento.estado != 'pendiente':
        raise ErrorApi(409, 'ELEMENTO_NO_PENDIENTE',
                       'Solo se pueden mover o quitar canciones que no han sonado.')
    return elemento


def _agregar(propietario, usuario_id, recurso_audio_id, clave):
    _bloquear_clave(usuario_id, clave)
    campo, valor = propietario
    solicitud = huella({'operacion': OPERACION_AGREGAR, campo: valor,
                        'recurso_audio_id': recurso_audio_id})
    cola = _bloquear_cola(propietario)
    previa = _operacion_previa(usuario_id, clave, solicitud)
    if previa is not None:
        return estado_cola(cola), previa.codigo_respuesta

    ahora = timezone.now()
    ultimo = cola.elementos.aggregate(Max('orden'))['orden__max'] or 0
    ElementoCola.objects.create(cola=cola, recurso_audio_id=recurso_audio_id,
                                agregado_por=usuario_id, orden=ultimo + 1, agregado_en=ahora)
    return _confirmar(cola, usuario_id, clave, OPERACION_AGREGAR, solicitud, 201, ahora)


@transaction.atomic
def agregar_elemento(party, usuario_id, recurso_audio_id, clave):
    """RF-11. Se agrega al final y no inicia la reproducción. Devuelve (estado, código HTTP)."""
    exigir_permiso(party, usuario_id, PERMISO_APORTAR)
    return _agregar(_de_party(party['id']), usuario_id, recurso_audio_id, clave)


@transaction.atomic
def agregar_a_mi_cola(usuario_id, recurso_audio_id, clave):
    """RF-05. Igual que en la party, sin permisos: la cola es del propio usuario."""
    return _agregar(_de_usuario(usuario_id), usuario_id, recurso_audio_id, clave)


def _reordenar(propietario, usuario_id, elemento_id, nueva_posicion, version_esperada, clave):
    _bloquear_clave(usuario_id, clave)
    campo, valor = propietario
    solicitud = huella({'operacion': OPERACION_REORDENAR, campo: valor,
                        'elemento_id': str(elemento_id), 'nueva_posicion': nueva_posicion,
                        'version_esperada': version_esperada})
    cola = _bloquear_cola(propietario)
    previa = _operacion_previa(usuario_id, clave, solicitud)
    if previa is not None:
        return estado_cola(cola), previa.codigo_respuesta

    _exigir_version(cola, version_esperada)
    elemento = _elemento_pendiente(cola, elemento_id)
    pendientes = list(cola.elementos.filter(estado='pendiente').order_by('orden'))
    if nueva_posicion > len(pendientes):
        raise ErrorApi(400, 'DATOS_INVALIDOS', 'Esa posición no existe en la cola.',
                       {'nueva_posicion': [f'Debe estar entre 1 y {len(pendientes)}.']})

    # Reusing the pending items' own order values instead of renumbering the queue: played
    # items keep theirs. One bulk UPDATE is enough because the unique order constraint is
    # DEFERRABLE, so PostgreSQL checks it at the end of the statement, not per row.
    ordenes = [e.orden for e in pendientes]
    pendientes.remove(next(e for e in pendientes if e.id == elemento.id))
    pendientes.insert(nueva_posicion - 1, elemento)
    for nuevo_orden, pendiente in zip(ordenes, pendientes):
        pendiente.orden = nuevo_orden
    ElementoCola.objects.bulk_update(pendientes, ['orden'])
    return _confirmar(cola, usuario_id, clave, OPERACION_REORDENAR, solicitud, 200,
                      timezone.now())


@transaction.atomic
def reordenar_elemento(party, usuario_id, elemento_id, nueva_posicion, version_esperada, clave):
    """RF-12. nueva_posicion cuenta desde 1 dentro de los pendientes."""
    exigir_permiso(party, usuario_id, PERMISO_MODIFICAR)
    return _reordenar(_de_party(party['id']), usuario_id, elemento_id, nueva_posicion,
                      version_esperada, clave)


@transaction.atomic
def reordenar_en_mi_cola(usuario_id, elemento_id, nueva_posicion, version_esperada, clave):
    return _reordenar(_de_usuario(usuario_id), usuario_id, elemento_id, nueva_posicion,
                      version_esperada, clave)


def _retirar(propietario, usuario_id, elemento_id, version_esperada, clave):
    _bloquear_clave(usuario_id, clave)
    campo, valor = propietario
    solicitud = huella({'operacion': OPERACION_RETIRAR, campo: valor,
                        'elemento_id': str(elemento_id), 'version_esperada': version_esperada})
    cola = _bloquear_cola(propietario)
    previa = _operacion_previa(usuario_id, clave, solicitud)
    if previa is not None:
        return estado_cola(cola), previa.codigo_respuesta

    _exigir_version(cola, version_esperada)
    elemento = _elemento_pendiente(cola, elemento_id)
    ahora = timezone.now()
    elemento.estado = 'retirada'
    elemento.fin_en = ahora
    elemento.save(update_fields=['estado', 'fin_en'])
    return _confirmar(cola, usuario_id, clave, OPERACION_RETIRAR, solicitud, 200, ahora)


@transaction.atomic
def retirar_elemento(party, usuario_id, elemento_id, version_esperada, clave):
    """RF-13. Pasa el elemento a 'retirada'; el historial no se borra."""
    exigir_permiso(party, usuario_id, PERMISO_MODIFICAR)
    return _retirar(_de_party(party['id']), usuario_id, elemento_id, version_esperada, clave)


@transaction.atomic
def retirar_de_mi_cola(usuario_id, elemento_id, version_esperada, clave):
    return _retirar(_de_usuario(usuario_id), usuario_id, elemento_id, version_esperada, clave)


def _posicion_actual(elemento, ahora):
    if elemento.estado != 'reproduciendo':
        return elemento.posicion_base_ms
    # max() instead of the raw difference: during the start lead referencia_en is in the
    # future, and the song has not moved yet.
    transcurrido = max(ahora - elemento.referencia_en, timedelta(0))
    return elemento.posicion_base_ms + int(transcurrido.total_seconds() * 1000)


def _cerrar_actual(actual, estado_final, ahora):
    # Kept as where the song got to: listening statistics count a skip only past 50 % (5.4).
    actual.posicion_base_ms = _posicion_actual(actual, ahora)
    actual.estado = estado_final
    # max() because fin_en cannot precede referencia_en, which is in the future while the
    # song is still in its start lead.
    actual.fin_en = max(ahora, actual.referencia_en)
    actual.save(update_fields=['estado', 'fin_en', 'posicion_base_ms'])


def _iniciar_siguiente(cola, ahora):
    """Empieza la primera pendiente desde 0; si no hay, la reproducción queda detenida."""
    siguiente = cola.elementos.filter(estado='pendiente').order_by('orden').first()
    if siguiente is None:
        return None
    siguiente.estado = 'reproduciendo'
    siguiente.inicio_en = ahora
    siguiente.referencia_en = ahora + _adelanto(cola)
    siguiente.posicion_base_ms = 0
    siguiente.save(update_fields=['estado', 'inicio_en', 'referencia_en', 'posicion_base_ms'])
    return siguiente


def _exigir_actual(actual, elemento_id):
    # The song the user sees instead of "whatever is playing now": two skips sent at once
    # must skip one song, not two (RF-23).
    if actual is None or str(actual.id) != str(elemento_id):
        raise ErrorApi(409, 'ELEMENTO_NO_ACTUAL', 'Esa canción ya no es la que está sonando.')


def _aplicar_accion(cola, actual, accion, posicion_ms, ahora):
    """Cambia la reproducción. Devuelve el nuevo actual (None si queda detenida)."""
    if accion == 'iniciar':
        if actual is not None:
            raise ErrorApi(409, 'REPRODUCCION_EN_CURSO', 'Ya hay una canción sonando.')
        siguiente = _iniciar_siguiente(cola, ahora)
        if siguiente is None:
            raise ErrorApi(409, 'COLA_VACIA', 'Agrega una canción a la cola para empezar.')
        return siguiente

    if accion == 'saltar':
        _cerrar_actual(actual, 'omitida', ahora)
        return _iniciar_siguiente(cola, ahora)

    if accion == 'pausar' and actual.estado == 'reproduciendo':
        actual.posicion_base_ms = _posicion_actual(actual, ahora)
        actual.estado = 'pausada'
        actual.referencia_en = max(ahora, actual.referencia_en)
    elif accion == 'reanudar' and actual.estado == 'pausada':
        actual.estado = 'reproduciendo'
        actual.referencia_en = ahora + _adelanto(cola)
    elif accion == 'buscar':
        actual.posicion_base_ms = posicion_ms
        es_pausa = actual.estado == 'pausada'
        actual.referencia_en = max(ahora, actual.referencia_en) if es_pausa else (
            ahora + _adelanto(cola))
    actual.save(update_fields=['estado', 'posicion_base_ms', 'referencia_en'])
    return actual


def _cambiar_reproduccion(propietario, usuario_id, accion, elemento_id, posicion_ms, clave):
    _bloquear_clave(usuario_id, clave)
    campo, valor = propietario
    solicitud = huella({'operacion': OPERACION_REPRODUCCION, campo: valor,
                        'accion': accion, 'elemento_id': elemento_id, 'posicion_ms': posicion_ms})
    cola = _bloquear_cola(propietario)
    previa = _operacion_previa(usuario_id, clave, solicitud)
    actual = _elemento_actual(cola)
    if previa is not None:
        return estado_reproduccion(cola, actual), previa.codigo_respuesta

    if accion != 'iniciar':
        _exigir_actual(actual, elemento_id)
    ahora = timezone.now()
    actual = _aplicar_accion(cola, actual, accion, posicion_ms, ahora)
    _registrar_operacion(cola, usuario_id, clave, OPERACION_REPRODUCCION, solicitud, 200, ahora)
    estado = estado_reproduccion(cola, actual)
    _emitir(cola, 'reproduccion.estado', estado, ahora)
    if accion in ('iniciar', 'saltar'):
        _emitir(cola, 'cola.actualizada', estado_cola(cola), ahora)
    return estado, 200


@transaction.atomic
def cambiar_reproduccion(party, usuario_id, accion, elemento_id, posicion_ms, clave):
    """Contrato 5.3. Devuelve (estado de reproducción, código HTTP)."""
    if accion in ACCIONES_DEL_ANFITRION:
        exigir_anfitrion(party, usuario_id)
    else:
        exigir_permiso(party, usuario_id, PERMISO_MODIFICAR)
    return _cambiar_reproduccion(_de_party(party['id']), usuario_id, accion, elemento_id,
                                 posicion_ms, clave)


@transaction.atomic
def cambiar_mi_reproduccion(usuario_id, accion, elemento_id, posicion_ms, clave):
    """Contrato 5.1: el dueño controla todas las acciones de su cola."""
    return _cambiar_reproduccion(_de_usuario(usuario_id), usuario_id, accion, elemento_id,
                                 posicion_ms, clave)


def exigir_conectado(party, usuario_id):
    miembro = _miembro(party, usuario_id)
    if miembro is None or miembro['estado'] != 'habilitado' or not miembro['conectado']:
        raise ErrorApi(409, 'PARTICIPANTE_NO_CONECTADO',
                       'El participante ya no está conectado a la party.')


def recurso_del_elemento(party_id, elemento_id):
    """recurso_audio_id del elemento en la cola de la party, o None si no está en ella."""
    return (ElementoCola.objects.filter(id=elemento_id, cola__party_id=party_id)
            .values_list('recurso_audio_id', flat=True).first())


def _terminar(propietario, usuario_id, elemento_id, clave, posicion_minima_ms=None):
    _bloquear_clave(usuario_id, clave)
    campo, valor = propietario
    solicitud = huella({'operacion': OPERACION_TERMINADA, campo: valor,
                        'elemento_id': str(elemento_id)})
    cola = _bloquear_cola(propietario)
    previa = _operacion_previa(usuario_id, clave, solicitud)
    actual = _elemento_actual(cola)
    if previa is not None or actual is None or actual.id != elemento_id:
        return estado_reproduccion(cola, actual), 200

    ahora = timezone.now()
    if posicion_minima_ms is not None and _posicion_actual(actual, ahora) < posicion_minima_ms:
        raise ErrorApi(409, 'CANCION_EN_CURSO', 'La canción todavía no termina.')
    _cerrar_actual(actual, 'reproducida', ahora)
    actual = _iniciar_siguiente(cola, ahora)
    _registrar_operacion(cola, usuario_id, clave, OPERACION_TERMINADA, solicitud, 200, ahora)
    estado = estado_reproduccion(cola, actual)
    _emitir(cola, 'reproduccion.estado', estado, ahora)
    _emitir(cola, 'cola.actualizada', estado_cola(cola), ahora)
    return estado, 200


@transaction.atomic
def terminar_elemento(party, usuario_id, elemento_id, clave, duracion_ms=None):
    """RF-16. Avanza una sola vez: si ya no es el actual, responde el estado sin cambiarlo.

    El anfitrión puede avisar en cualquier momento; otro miembro conectado, solo cuando la
    posición según el servidor llegó a duracion_ms - 2 s (contrato 5.3).
    """
    posicion_minima_ms = None
    if not es_anfitrion(party, usuario_id):
        exigir_conectado(party, usuario_id)
        # inf without a duration: the element is not in this queue, so _terminar answers the
        # current state before checking; if it ever is, a member must not end it unchecked.
        posicion_minima_ms = math.inf if duracion_ms is None else duracion_ms - MARGEN_FIN_MS
    return _terminar(_de_party(party['id']), usuario_id, elemento_id, clave, posicion_minima_ms)


@transaction.atomic
def terminar_en_mi_cola(usuario_id, elemento_id, clave):
    """CU-26: al terminar una canción de la cola individual empieza la siguiente."""
    return _terminar(_de_usuario(usuario_id), usuario_id, elemento_id, clave)
