// gRPC sin servidor (nadie escucha en 127.0.0.2:9002) y REST respondiendo en 127.0.0.2:8002:
// así se ve la red de la escuela, que bloquea gRPC pero deja pasar REST.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:partyears_frontend/core/network/api_client.dart';
import 'package:partyears_frontend/core/network/api_config.dart';
import 'package:partyears_frontend/core/network/token_store.dart';
import 'package:partyears_frontend/features/music/data/catalogo_service.dart';

void main() {
  late HttpServer rest;
  final rutas = <String>[];

  setUp(() async {
    rutas.clear();
    rest = await HttpServer.bind('127.0.0.2', Servicio.music.puertoDesarrollo);
    rest.listen((peticion) {
      rutas.add(peticion.uri.path);
      final cuerpo = peticion.uri.path.endsWith('/canciones')
          ? {
              'resultados': [
                {
                  'titulo': 'Africa',
                  'duracion_ms': 295000,
                  'artistas': [{'nombre': 'TOTO'}],
                  'variantes': [{'recurso_audio_id': 'r1', 'tipo': 'original', 'disponible': true}],
                },
              ],
              'pagina': 1,
              'total_paginas': 1,
              'total': 1,
            }
          : {
              'recurso_audio_id': 'r1',
              'tipo': 'original',
              'cancion': {'titulo': 'Africa', 'duracion_ms': 295000, 'artistas': [{'nombre': 'TOTO'}]},
            };
      peticion.response
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(cuerpo))
        ..close();
    });
  });

  tearDown(() => rest.close(force: true));

  test('si gRPC no conecta, busca y consulta por REST', () async {
    final tokens = TokenStoreMemoria();
    await tokens.guardar(TokensGuardados(
      tokenAcceso: 't',
      tokenRenovacion: 'x',
      expiraEn: DateTime.now().toUtc().add(const Duration(hours: 1)),
    ));
    final servicio = CatalogoService(
      HttpApiClient(config: ApiConfig.desdeTexto('127.0.0.2'), tokens: tokens),
    );

    final pagina = await servicio.buscarPagina('africa');
    expect(pagina.resultados.single.titulo, 'Africa');
    expect(pagina.resultados.single.original!.recursoAudioId, 'r1');

    final detalle = await servicio.detalle('r1');
    expect(detalle.nombreArtistas, 'TOTO');
    expect(rutas, ['/api/v1/music/canciones', '/api/v1/music/recursos/r1']);
  });
}
