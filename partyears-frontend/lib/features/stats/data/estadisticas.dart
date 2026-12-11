import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';
import '../../../core/network/api_exception.dart';

typedef Periodo = ({int canciones, int minutos});

/// Estadísticas de escucha del usuario (contrato 5.4, RF-37).
class Estadisticas {
  const Estadisticas({
    required this.hoy,
    required this.mes,
    required this.porDia,
    required this.topCanciones,
    required this.topArtistas,
  });

  final Periodo hoy;
  final Periodo mes;
  final List<({DateTime fecha, int canciones})> porDia;
  final List<({String? titulo, List<String> artistas, int veces})> topCanciones;
  final List<({String nombre, int veces})> topArtistas;

  bool get sinEscuchas =>
      mes.canciones == 0 && porDia.every((d) => d.canciones == 0);

  factory Estadisticas.desdeJson(Map<String, dynamic> json) {
    Periodo periodo(Object? p) {
      final m = p as Map<String, dynamic>;
      return (canciones: m['canciones'] as int, minutos: m['minutos'] as int);
    }

    return Estadisticas(
      hoy: periodo(json['hoy']),
      mes: periodo(json['mes']),
      porDia: [
        for (final d in json['por_dia'] as List)
          (
            fecha: DateTime.parse((d as Map)['fecha'] as String),
            canciones: d['canciones'] as int,
          ),
      ],
      topCanciones: [
        for (final c in json['top_canciones'] as List)
          (
            titulo: (c as Map)['titulo'] as String?,
            artistas: [for (final a in c['artistas'] as List) a as String],
            veces: c['veces'] as int,
          ),
      ],
      topArtistas: [
        for (final a in json['top_artistas'] as List)
          (nombre: (a as Map)['nombre'] as String, veces: a['veces'] as int),
      ],
    );
  }
}

class EstadisticasService {
  EstadisticasService(this._api);

  final ApiClient _api;

  Future<Estadisticas> consultar() async {
    final respuesta = await _api.get(Servicio.queue, '/estadisticas');
    if (respuesta is! Map<String, dynamic>) {
      throw const ApiException(
        codigo: ApiException.respuestaInvalida,
        mensaje: 'El servidor mandó una respuesta que no se pudo leer.',
      );
    }
    return Estadisticas.desdeJson(respuesta);
  }
}
