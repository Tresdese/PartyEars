// End-to-end run of T-58 against the real party and streaming services (see README):
// flutter test integration_test/voz_e2e_test.dart -d linux \
//   --dart-define=TOKEN_ANFITRION=... --dart-define=TOKEN_MIEMBRO=...
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:integration_test/integration_test.dart';
import 'package:partyears_frontend/core/network/api_client.dart';
import 'package:partyears_frontend/core/network/api_config.dart';
import 'package:partyears_frontend/core/network/token_store.dart';
import 'package:partyears_frontend/core/network/ws_client.dart';
import 'package:partyears_frontend/features/party/data/party_service.dart';
import 'package:partyears_frontend/features/party/sesion_party.dart';
import 'package:partyears_frontend/features/voice/data/voz_service.dart';
import 'package:partyears_frontend/features/voice/par_voz.dart';
import 'package:partyears_frontend/features/voice/sesion_voz.dart';

const _tokenAnfitrion = String.fromEnvironment('TOKEN_ANFITRION');
const _tokenMiembro = String.fromEnvironment('TOKEN_MIEMBRO');
final _config = ApiConfig.desdeHost('127.0.0.1');

class _Tokens implements TokenStore {
    _Tokens(this.token);

    final String token;

    @override
    Future<TokensGuardados?> leer() async =>
        TokensGuardados(tokenAcceso: token, tokenRenovacion: 'x', expiraEn: DateTime.now().toUtc().add(const Duration(hours: 1)));
    @override
    Future<void> guardar(TokensGuardados tokens) async {}
    @override
    Future<void> borrar() async {}
}

Future<void> _esperarHasta(bool Function() condicion, {Duration limite = const Duration(seconds: 15)}) async {
    final fin = DateTime.now().add(limite);
    while (!condicion()) {
        if (DateTime.now().isAfter(fin)) throw StateError('no se cumplió a tiempo');
        await Future<void>.delayed(const Duration(milliseconds: 100));
    }
}

void main() {
    IntegrationTestWidgetsFlutterBinding.ensureInitialized();

    testWidgets('dos clientes se conectan por WebRTC y el anfitrión silencia y bloquea', (_) async {
        final apiA = HttpApiClient(config: _config, tokens: _Tokens(_tokenAnfitrion));
        final apiM = HttpApiClient(config: _config, tokens: _Tokens(_tokenMiembro));
        final party = await PartyService(apiA).crear('E2E T-58');
        await PartyService(apiM).unirse(party.codigo!);

        SesionVoz voz(ApiClient api, String token, List<ParWebRtc> pares) {
            final microfono = MicrofonoWebRtc();
            return SesionVoz(
                partyId: party.id,
                usuarioId: usuarioDelToken(token),
                servicio: VozService(api),
                crearWs: () => WsClientReal(api: api, config: () => _config, servicio: Servicio.streaming, recursoId: party.id),
                microfono: microfono,
                crearPar: () async => (pares..add(await ParWebRtc.crear(microfono))).last,
            );
        }

        final paresA = <ParWebRtc>[], paresM = <ParWebRtc>[];
        final anfitrion = voz(apiA, _tokenAnfitrion, paresA);
        final miembro = voz(apiM, _tokenMiembro, paresM);
        final miembroId = usuarioDelToken(_tokenMiembro)!;

        await anfitrion.entrar();
        await _esperarHasta(() => anfitrion.dentro);
        await miembro.entrar();
        await _esperarHasta(() => miembro.dentro && anfitrion.participantes.containsKey(miembroId));

        // The member offered to the host; both ends must reach "connected" through the server's signaling.
        await _esperarHasta(() =>
            paresA.isNotEmpty && paresM.isNotEmpty &&
            paresA.single.estado == RTCPeerConnectionState.RTCPeerConnectionStateConnected &&
            paresM.single.estado == RTCPeerConnectionState.RTCPeerConnectionStateConnected);
        // ignore: avoid_print
        print('micrófono: anfitrión ${anfitrion.microfonoDisponible}, miembro ${miembro.microfonoDisponible}');

        if (miembro.microfonoDisponible) {
            await miembro.cambiarMicrofono(true);
            await _esperarHasta(() => anfitrion.participantes[miembroId] == true);
        }

        expect(await anfitrion.restringir(miembroId, 'silencio', activar: true), 'Participante silenciado');
        await _esperarHasta(() => miembro.estoySilenciado && !miembro.publicando);

        expect(await anfitrion.restringir(miembroId, 'bloqueo', activar: true), 'Participante bloqueado en la sala de voz');
        await _esperarHasta(() => miembro.estado == EstadoVoz.fuera && !anfitrion.participantes.containsKey(miembroId));

        await miembro.cerrar();
        await anfitrion.cerrar();
        await PartyService(apiA).finalizar(party.id);
        // ignore: avoid_print
        print('PARTY_ID ${party.id}');
    }, skip: _tokenAnfitrion.isEmpty);
}
