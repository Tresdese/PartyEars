import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';
import '../../../core/network/api_exception.dart';

/// Restricción de voz (contrato 6): `silencio` o `bloqueo`.
class RestriccionVoz {
    const RestriccionVoz({required this.id, required this.usuarioId, required this.tipo});

    factory RestriccionVoz.desdeJson(Map<String, dynamic> json) => RestriccionVoz(
        id: json['id'] as String,
        usuarioId: json['usuario_id'] as String,
        tipo: json['tipo'] as String,
    );

    final String id;
    final String usuarioId;
    final String tipo;
}

/// Canal de voz (contrato 6): quién está dentro, quién publica y las restricciones vigentes.
class CanalVoz {
    const CanalVoz({required this.participantes, required this.restricciones});

    factory CanalVoz.desdeJson(Map<String, dynamic> json) => CanalVoz(
        participantes: {
            for (final p in json['participantes'] as List<dynamic>? ?? const [])
                (p as Map)['usuario_id'] as String: p['publicando'] as bool? ?? false,
        },
        restricciones: [
            for (final r in json['restricciones'] as List<dynamic>? ?? const [])
                RestriccionVoz.desdeJson(Map<String, dynamic>.from(r as Map)),
        ],
    );

    /// usuario_id -> publicando.
    final Map<String, bool> participantes;
    final List<RestriccionVoz> restricciones;
}

/// REST del canal de voz (contrato 6). Ninguna usa Idempotency-Key.
class VozService {
    VozService(this._api);

    final ApiClient _api;

    String _ruta(String partyId) => '/parties/$partyId/voz';

    Future<CanalVoz> entrar(String partyId) async =>
        CanalVoz.desdeJson(_comoMapa(await _api.post(Servicio.streaming, '${_ruta(partyId)}/entrar')));

    Future<void> salir(String partyId) async {
        await _api.post(Servicio.streaming, '${_ruta(partyId)}/salir');
    }

    Future<void> publicar(String partyId, bool publicando) async {
        await _api.put(Servicio.streaming, '${_ruta(partyId)}/publicacion', cuerpo: {'publicando': publicando});
    }

    Future<RestriccionVoz> restringir(String partyId, String usuarioId, String tipo) async =>
        RestriccionVoz.desdeJson(_comoMapa(await _api.post(Servicio.streaming, '${_ruta(partyId)}/restricciones',
                                                           cuerpo: {'usuario_id': usuarioId, 'tipo': tipo, 'motivo': null})));

    Future<void> quitarRestriccion(String partyId, String restriccionId) async {
        await _api.delete(Servicio.streaming, '${_ruta(partyId)}/restricciones/$restriccionId');
    }

    static Map<String, dynamic> _comoMapa(Object? respuesta) {
        if (respuesta is! Map<String, dynamic>) {
            throw const ApiException(codigo: ApiException.respuestaInvalida,
                                     mensaje: 'El servidor mandó una respuesta que no se pudo leer.');
        }
        return respuesta;
    }
}
