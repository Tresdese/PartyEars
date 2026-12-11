// Contra un servidor real; sin PARTYEARS_PRUEBA_TOKEN se salta. Ejemplo:
//   flutter test test/rpc --dart-define=PARTYEARS_PRUEBA_SERVIDOR=https://localhost:8443 \
//     --dart-define=PARTYEARS_PRUEBA_TOKEN=<token de acceso>
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:partyears_frontend/core/network/api_client.dart';
import 'package:partyears_frontend/core/network/api_config.dart';
import 'package:partyears_frontend/core/network/api_exception.dart';
import 'package:partyears_frontend/core/network/certificado.dart';
import 'package:partyears_frontend/core/network/token_store.dart';
import 'package:partyears_frontend/features/music/data/catalogo_service.dart';

const _servidor = String.fromEnvironment(
  'PARTYEARS_PRUEBA_SERVIDOR',
  defaultValue: 'https://localhost:8443',
);
const _token = String.fromEnvironment('PARTYEARS_PRUEBA_TOKEN');

Future<CatalogoService> catalogo(String token) async {
  final tokens = TokenStoreMemoria();
  await tokens.guardar(
    TokensGuardados(
      tokenAcceso: token,
      tokenRenovacion: 'x',
      expiraEn: DateTime.now().toUtc().add(const Duration(hours: 1)),
    ),
  );
  return CatalogoService(
    HttpApiClient(config: ApiConfig.desdeTexto(_servidor), tokens: tokens),
  );
}

void main() {
  setUpAll(
    () =>
        CertificadoServidor.bytes = File('assets/partyears-ca.crt')
            .readAsBytesSync(),
  );

  test('busca y consulta un recurso por gRPC a través del proxy', () async {
    final servicio = await catalogo(_token);
    final pagina = await servicio.buscarPagina('');
    expect(pagina.total, greaterThan(0));
    final variante = pagina.resultados.first.original!;
    final detalle = await servicio.detalle(variante.recursoAudioId);
    expect(detalle.titulo, pagina.resultados.first.titulo);
  }, skip: _token.isEmpty);

  test('un recurso que no existe llega como el error del contrato', () async {
    final servicio = await catalogo(_token);
    await expectLater(
      servicio.detalle('00000000-0000-0000-0000-000000000000'),
      throwsA(isA<ApiException>().having((e) => e.estadoHttp, 'estado', 404)),
    );
  }, skip: _token.isEmpty);
}
