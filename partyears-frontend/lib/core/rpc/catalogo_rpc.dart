import 'package:grpc/grpc.dart';

import '../network/api_client.dart';
import '../network/api_config.dart';
import '../network/api_exception.dart';
import '../network/certificado.dart';
import 'apps/interno/catalogo.pbgrpc.dart';

export 'apps/interno/catalogo.pb.dart';

/// Catálogo por gRPC (catalogo.proto): un canal HTTP/2 abierto por servidor.
class CatalogoRpc {
  CatalogoRpc(this._api);

  final HttpApiClient _api;

  static ClientChannel? _canal;
  static String? _baseDelCanal;

  // Short: on a network that blocks gRPC, CatalogoService falls back to REST after this wait.
  static const _tiempoLimite = Duration(seconds: 5);

  // gRPC status → the contract's HTTP status, as the server maps them (servidor.py).
  static const _estados = {
    StatusCode.invalidArgument: 400,
    StatusCode.unauthenticated: 401,
    StatusCode.permissionDenied: 403,
    StatusCode.notFound: 404,
    StatusCode.failedPrecondition: 410,
  };

  CatalogoClient _cliente() {
    final base = Uri.parse(_api.config.urlBase(Servicio.music));
    if (_baseDelCanal != base.toString()) {
      _canal?.shutdown();
      // https: the proxy's port with TLS (Caddy forwards to music-grpc). Otherwise a dev PC,
      // where music-grpc listens on its own port.
      _canal = base.scheme == 'https'
          ? ClientChannel(
              base.host,
              port: base.port,
              options: ChannelOptions(
                credentials: ChannelCredentials.secure(
                  certificates: CertificadoServidor.bytes,
                ),
              ),
            )
          : ClientChannel(
              base.host,
              port: 9002,
              options: const ChannelOptions(
                credentials: ChannelCredentials.insecure(),
              ),
            );
      _baseDelCanal = base.toString();
    }
    return CatalogoClient(_canal!);
  }

  Future<PaginaCanciones> buscar(String q, int pagina) => _conSesion(
    (opciones) => _cliente().buscarCanciones(
      Busqueda(q: q, pagina: pagina),
      options: opciones,
    ),
  );

  Future<DetalleRecurso> recurso(String id) => _conSesion(
    (opciones) => _cliente().consultarRecurso(
      ConsultaRecurso(recursoAudioId: id),
      options: opciones,
    ),
  );

  /// Same session handling as REST: one renewal on an invalid token, then the error.
  Future<T> _conSesion<T>(Future<T> Function(CallOptions) llamada) async {
    CallOptions opciones(String token) => CallOptions(
      metadata: {'authorization': 'Bearer $token'},
      timeout: _tiempoLimite,
    );
    try {
      return await _traducir(
        () async =>
            llamada(opciones((await _api.tokensVigentes()).tokenAcceso)),
      );
    } on ApiException catch (e) {
      if (e.estadoHttp != 401) rethrow;
    }
    return _traducir(
      () async => llamada(opciones((await _api.renovarSesion()).tokenAcceso)),
    );
  }

  static Future<T> _traducir<T>(Future<T> Function() llamada) async {
    try {
      return await llamada();
    } on GrpcError catch (e) {
      final codigo = e.trailers?['codigo'];
      final estado = _estados[e.code];
      if (codigo != null && estado != null) {
        throw ApiException(codigo: codigo, mensaje: e.message ?? '', estadoHttp: estado);
      }
      if (e.code == StatusCode.deadlineExceeded) {
        throw const ApiException(
          codigo: ApiException.tiempoAgotado,
          mensaje: 'El servidor tardó demasiado en responder.',
        );
      }
      throw const ApiException(
        codigo: ApiException.sinConexion,
        mensaje: 'No se pudo conectar con el servidor. Revisa tu conexión.',
      );
    }
  }
}
