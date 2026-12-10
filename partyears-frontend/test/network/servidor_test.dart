import 'package:flutter_test/flutter_test.dart';
import 'package:partyears_frontend/core/network/api_config.dart';
import 'package:partyears_frontend/core/network/red.dart';
import 'package:partyears_frontend/features/auth/presentation/login_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
    test('una PC de desarrollo se reduce a su IP', () {
        expect(servidorDeTexto(' 10.8.0.6 '), '10.8.0.6');
        expect(servidorDeTexto('http://10.8.0.6:8001/api/v1/auth/login'), '10.8.0.6');
        expect(servidorDeTexto('mi pc'), '');
    });

    test('el servidor desplegado conserva https y su puerto', () {
        expect(servidorDeTexto('https://192.168.1.75:8443/api/v1/auth/login'), 'https://192.168.1.75:8443');
        expect(servidorDeTexto('https://'), '');
    });

    test('rechaza direcciones mal escritas en vez de guardarlas', () {
        for (final malo in ['https://192.168.1.75:abc', 'https://192.168.1.75:8443x', 'https://192.168.1.75:99999',
                            'https://a b', 'ftp://192.168.1.75', '', '..']) {
            expect(servidorDeTexto(malo), '', reason: malo);
        }
        expect(servidorDeTexto('localhost'), 'localhost');
        expect(servidorDeTexto('https://partyears.local'), 'https://partyears.local');
    });

    test('los paquetes de release solo aceptan https', () {
        expect(servidorDeTexto('192.168.1.75', soloHttps: true), '');
        expect(servidorDeTexto('http://192.168.1.75:8001', soloHttps: true), '');
        expect(servidorDeTexto('https://192.168.1.75:8443', soloHttps: true), 'https://192.168.1.75:8443');
    });

    test('PARTYEARS_HOST acepta también el servidor desplegado', () {
        expect(ApiConfig.desdeTexto('https://192.168.1.75:8443').urlBase(Servicio.auth), 'https://192.168.1.75:8443');
        expect(ApiConfig.desdeTexto('10.8.0.6').urlBase(Servicio.auth), 'http://10.8.0.6:8001');
    });

    group('cambiar de servidor', () {
        setUp(() async {
            TestWidgetsFlutterBinding.ensureInitialized();
            SharedPreferences.setMockInitialValues({});
            await Red.iniciar(simulado: true);
        });

        test('a una PC apunta cada servicio a su puerto y se recuerda', () async {
            await Red.instancia.cambiarServidor('10.8.0.6');

            expect(Red.instancia.servidor, '10.8.0.6');
            expect(Red.instancia.config.urlBase(Servicio.party), 'http://10.8.0.6:8003');
            expect((await ApiConfig.cargar()).urlBase(Servicio.music), 'http://10.8.0.6:8002');
        });

        test('al servidor desplegado usa una sola dirección https y wss', () async {
            await Red.instancia.cambiarServidor('https://192.168.1.75:8443');

            expect(Red.instancia.servidor, 'https://192.168.1.75:8443');
            expect(Red.instancia.config.rest(Servicio.queue, '/mi-cola').toString(),
                   'https://192.168.1.75:8443/api/v1/queue/mi-cola');
            expect(Red.instancia.config.ws(Servicio.party, '/parties/p1/').toString(),
                   'wss://192.168.1.75:8443/ws/v1/party/parties/p1/');
            expect((await ApiConfig.cargar()).urlBase(Servicio.auth), 'https://192.168.1.75:8443');
        });
    });
}
