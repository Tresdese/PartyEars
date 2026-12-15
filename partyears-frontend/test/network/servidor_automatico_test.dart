import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:partyears_frontend/core/network/api_client.dart';
import 'package:partyears_frontend/core/network/api_config.dart';
import 'package:partyears_frontend/core/network/red.dart';
import 'package:partyears_frontend/core/network/token_store.dart';
import 'package:partyears_frontend/core/network/ws_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Api implements ApiClient {
    @override
    Future<TokensGuardados> tokensVigentes() async =>
        TokensGuardados(tokenAcceso: 't', tokenRenovacion: 'r', expiraEn: DateTime.now().toUtc().add(const Duration(hours: 1)));

    @override
    dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ApiConfig _en(int puerto) => ApiConfig({for (final s in Servicio.values) s: 'http://127.0.0.1:$puerto'});

void main() {
    group('modo automático', () {
        // At home or on the VPN only home's address answers; away from home only the public one.
        var responden = <String>{};
        var sondeos = 0;

        setUp(() async {
            TestWidgetsFlutterBinding.ensureInitialized();
            SharedPreferences.setMockInitialValues({});
            responden = {Red.servidorCasa};
            sondeos = 0;
            Red.responde = (servidor) async {
                sondeos++;
                return responden.contains(servidor);
            };
            await Red.iniciar(simulado: true);
        });

        test('usa la pública si responde y la de casa si no', () async {
            await Red.instancia.cambiarServidor(Red.modoAutomatico);
            expect(Red.instancia.servidor, Red.servidorCasa);
            expect(Red.instancia.eleccion, Red.modoAutomatico);

            responden = {Red.servidorPublico};
            await Red.instancia.redetectar();
            expect(Red.instancia.servidor, Red.servidorPublico);
            expect(Red.instancia.config.ws(Servicio.party, '/parties/p1/').toString(),
                   'wss://tresdesevpn.ddns.net:8443/ws/v1/party/parties/p1/');
        });

        test('prueba primero la pública: si responde no espera a la de casa', () async {
            responden = {Red.servidorPublico, Red.servidorCasa};
            await Red.instancia.cambiarServidor(Red.modoAutomatico);

            expect(Red.instancia.servidor, Red.servidorPublico);
            expect(sondeos, 1);
        });

        test('sin red lo indica, y vuelve a conectado cuando un servidor responde', () async {
            await Red.instancia.cambiarServidor(Red.modoAutomatico);
            expect(Red.instancia.conectado.value, isTrue);

            responden = {};
            await Red.instancia.redetectar();
            expect(Red.instancia.conectado.value, isFalse);

            responden = {Red.servidorCasa};
            await Red.instancia.redetectar();
            expect(Red.instancia.conectado.value, isTrue);
        });

        test('sin red no cambia de dirección', () async {
            await Red.instancia.cambiarServidor(Red.modoAutomatico);
            responden = {};

            await Red.instancia.redetectar();

            expect(Red.instancia.servidor, Red.servidorCasa);
        });

        test('se recuerda al abrir la app y detecta antes de la primera petición', () async {
            await Red.instancia.cambiarServidor(Red.modoAutomatico);
            responden = {Red.servidorPublico};

            await Red.iniciar(simulado: true);

            expect(Red.instancia.eleccion, Red.modoAutomatico);
            expect(Red.instancia.servidor, Red.servidorPublico);
        });

        test('varios avisos de red a la vez hacen una sola detección', () async {
            await Red.instancia.cambiarServidor(Red.modoAutomatico);
            sondeos = 0;

            await Future.wait([Red.instancia.redetectar(), Red.instancia.redetectar(), Red.instancia.redetectar()]);

            // One detection from home: public (fails), then home. Three would be 6.
            expect(sondeos, 2);
        });

        test('un servidor elegido a mano no se cambia solo', () async {
            await Red.instancia.cambiarServidor(Red.servidorPublico);
            sondeos = 0;

            await Red.instancia.redetectar();

            expect(sondeos, 0);
            expect(Red.instancia.servidor, Red.servidorPublico);
            await Red.iniciar(simulado: true);
            expect(Red.instancia.eleccion, Red.servidorPublico);
        });

        test('sin elección previa, el servidor desplegado pasa a automático', () async {
            // An install from before this option: the release default (public) or home's address.
            for (final guardado in [Red.servidorPublico, Red.servidorCasa]) {
                SharedPreferences.setMockInitialValues({});
                await ApiConfig.desdeTexto(guardado).guardar();
                responden = {Red.servidorPublico};

                await Red.iniciar(simulado: true);

                expect(Red.instancia.eleccion, Red.modoAutomatico, reason: guardado);
                expect(Red.instancia.servidor, Red.servidorPublico, reason: guardado);
            }
        });

        test('sin elección previa, una PC de desarrollo o una dirección escrita se respetan', () async {
            for (final guardado in ['10.8.0.6', 'https://partyears.local']) {
                SharedPreferences.setMockInitialValues({});
                await ApiConfig.desdeTexto(guardado).guardar();
                sondeos = 0;

                await Red.iniciar(simulado: true);

                expect(Red.instancia.eleccion, guardado);
                expect(sondeos, 0, reason: guardado);
            }
        });
    });

    test('el WebSocket reconecta a la dirección nueva si la red cambió', () async {
        // The server it was using is gone: a port nobody listens on anymore.
        final muerto = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        final puertoMuerto = muerto.port;
        await muerto.close(force: true);

        final nuevo = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        nuevo.transform(WebSocketTransformer()).listen((socket) {
            socket.listen((mensaje) {
                if ((jsonDecode(mensaje as String) as Map)['tipo'] == 'autenticar') {
                    socket.add(jsonEncode({'tipo': 'autenticado', 'datos': {'version': 1}}));
                }
            });
        });
        addTearDown(() => nuevo.close(force: true));

        var actual = _en(puertoMuerto);
        var detecciones = 0;
        final ws = WsClientReal(api: _Api(), config: () => actual, servicio: Servicio.party, recursoId: 'p1',
                                antesDeReintentar: () async {
                                    detecciones++;
                                    actual = _en(nuevo.port);
                                });
        addTearDown(ws.cerrar);

        final conectado = ws.estado.firstWhere((e) => e == WsEstado.conectado);
        await ws.conectar();
        await conectado.timeout(const Duration(seconds: 10));

        expect(detecciones, 1);
    });
}
