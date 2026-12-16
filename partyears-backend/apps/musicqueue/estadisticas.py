"""Estadísticas de escucha del usuario (contrato 5.4, RF-37, CU-29)."""
from collections import Counter
from datetime import datetime, time, timedelta, timezone as zona

from django.db.models import Q
from django.utils import timezone

from .cliente_music import recurso_para_estadisticas
from .cliente_party import consultar_participaciones
from .models import ElementoCola

# Fixed UTC-6 instead of zoneinfo: Mexico dropped daylight saving in 2022, and Windows has
# no tz database without the extra tzdata package.
ZONA_MEXICO = zona(timedelta(hours=-6))
DIAS_ACTIVIDAD = 30


def _traslape(inicio, fin, participaciones, ahora):
    return sum((min(fin, p['salida_en'] or ahora) - max(inicio, p['entrada_en'])
                for p in participaciones
                if p['entrada_en'] < fin and (p['salida_en'] or ahora) > inicio), timedelta(0))


def escuchas(elementos, participaciones, recursos, ahora):
    """(elemento, ms escuchados) de cada canción que cuenta como escuchada."""
    por_party = {}
    for p in participaciones:
        por_party.setdefault(p['party_id'], []).append(p)
    contadas = []
    for e in elementos:
        recurso = recursos.get(e.recurso_audio_id)
        duracion = recurso['duracion_ms'] if recurso else None
        if e.estado == 'reproducida':
            # A song no longer in the catalog has no length left: what sounded is the best guess.
            ms = duracion if duracion else int((e.fin_en - e.inicio_en).total_seconds() * 1000)
        elif duracion and e.posicion_base_ms * 2 >= duracion:
            ms = min(e.posicion_base_ms, duracion)
        else:
            continue
        party_id = str(e.cola.party_id) if e.cola.party_id else None
        if party_id is not None:
            sono = e.fin_en - e.inicio_en
            if _traslape(e.inicio_en, e.fin_en, por_party.get(party_id, []), ahora) * 2 < sono:
                continue
        contadas.append((e, ms))
    return contadas


def resumir(contadas, recursos, ahora):
    hoy = ahora.astimezone(ZONA_MEXICO).date()
    inicio_mes = hoy.replace(day=1)
    primer_dia = hoy - timedelta(days=DIAS_ACTIVIDAD - 1)
    por_dia = Counter()
    totales = {'hoy': [0, 0], 'mes': [0, 0]}
    canciones, artistas, ultima = Counter(), Counter(), {}
    for e, ms in contadas:
        dia = e.fin_en.astimezone(ZONA_MEXICO).date()
        por_dia[dia] += 1
        for periodo, desde in (('hoy', hoy), ('mes', inicio_mes)):
            if dia >= desde:
                totales[periodo][0] += 1
                totales[periodo][1] += ms
        if dia >= inicio_mes:
            canciones[e.recurso_audio_id] += 1
            ultima[e.recurso_audio_id] = max(ultima.get(e.recurso_audio_id, e.fin_en), e.fin_en)
            for nombre in (recursos.get(e.recurso_audio_id) or {}).get('artistas', []):
                artistas[nombre] += 1
                ultima[nombre] = max(ultima.get(nombre, e.fin_en), e.fin_en)
    # Ties go to whatever was heard most recently.
    def mas_escuchadas(contador, cuantas):
        return sorted(contador, key=lambda k: (-contador[k], -ultima[k].timestamp()))[:cuantas]
    return {
        'zona_horaria': 'America/Mexico_City',
        **{periodo: {'canciones': n, 'minutos': ms // 60000} for periodo, (n, ms) in totales.items()},
        'por_dia': [{'fecha': (primer_dia + timedelta(days=i)).isoformat(),
                     'canciones': por_dia[primer_dia + timedelta(days=i)]}
                    for i in range(DIAS_ACTIVIDAD)],
        'top_canciones': [{
            'recurso_audio_id': str(r),
            'titulo': (recursos.get(r) or {}).get('titulo'),
            'artistas': (recursos.get(r) or {}).get('artistas', []),
            'veces': canciones[r],
        } for r in mas_escuchadas(canciones, 5)],
        'top_artistas': [{'nombre': a, 'veces': artistas[a]} for a in mas_escuchadas(artistas, 3)],
    }


def estadisticas(token, usuario_id, ahora=None):
    ahora = ahora or timezone.now()
    hoy = ahora.astimezone(ZONA_MEXICO).date()
    desde = datetime.combine(min(hoy.replace(day=1), hoy - timedelta(days=DIAS_ACTIVIDAD - 1)),
                             time.min, ZONA_MEXICO)
    participaciones = consultar_participaciones(token, desde)
    party_ids = {p['party_id'] for p in participaciones}
    elementos = list(ElementoCola.objects.select_related('cola').filter(
        Q(cola__usuario_id=usuario_id) | Q(cola__party_id__in=party_ids),
        estado__in=('reproducida', 'omitida'), fin_en__gte=desde, inicio_en__isnull=False))
    # shortcut: one gRPC call per distinct song; fine for a catalog of dozens, batch it if the
    # catalog grows to thousands.
    recursos = {r: recurso_para_estadisticas(token, r) for r in {e.recurso_audio_id for e in elementos}}
    return resumir(escuchas(elementos, participaciones, recursos, ahora), recursos, ahora)
