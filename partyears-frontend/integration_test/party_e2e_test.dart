// End-to-end run of T-55 against the real party, queue and music services (see README):
// flutter test integration_test/party_e2e_test.dart -d linux \
//   --dart-define=TOKEN_ANFITRION=... --dart-define=TOKEN_MIEMBRO=...
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:partyears_frontend/core/network/api_client.dart';
import 'package:partyears_frontend/core/network/api_config.dart';
import 'package:partyears_frontend/core/network/token_store.dart';
import 'package:partyears_frontend/core/network/ws_client.dart';
import 'package:partyears_frontend/features/party/data/cola_service.dart';
import 'package:partyears_frontend/features/party/data/party_models.dart';
import 'package:partyears_frontend/features/party/data/party_service.dart';
import 'package:partyears_frontend/features/party/sesion_party.dart';
import 'package:partyears_frontend/features/player/reproductor.dart';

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

/// Four available resources from the real catalog: queue checks them with music by gRPC, so
/// made-up ids would be rejected with 410.
Future<List<String>> _recursos(ApiClient api) async {
    final pagina = await api.get(Servicio.music, '/canciones') as Map<String, dynamic>;
    final ids = [
        for (final c in pagina['resultados'] as List)
            for (final v in (c as Map)['variantes'] as List)
                if ((v as Map)['disponible'] == true) v['recurso_audio_id'] as String,
    ];
    if (ids.length < 4) throw StateError('music necesita al menos 4 recursos disponibles');
    return ids;
}

SesionParty _sesion(ApiClient api, String token, PartyActual party) {
    final reproductor = ReproductorMediaKit();
    reproductor.volumen(0);
    return SesionParty(
        party: party,
        partyService: PartyService(api),
        colaService: ColaService(api),
        ws: WsClientReal(api: api, config: () => _config, servicio: Servicio.party, recursoId: party.id, usaLatido: true),
        reproductor: reproductor,
        abrirAudio: (recurso, desde) => reproductor.abrir(_config.rest(Servicio.music, '/recursos/$recurso/audio'),
                                                          cabeceras: {'Authorization': 'Bearer $token'}, desde: desde),
        usuarioId: usuarioDelToken(token),
    );
}

Future<void> _esperarHasta(bool Function() condicion, {Duration limite = const Duration(seconds: 10)}) async {
    final fin = DateTime.now().add(limite);
    while (!condicion()) {
        if (DateTime.now().isAfter(fin)) throw StateError('no se cumplió a tiempo');
        await Future<void>.delayed(const Duration(milliseconds: 100));
    }
}

void main() {
    IntegrationTestWidgetsFlutterBinding.ensureInitialized();
    MediaKit.ensureInitialized();

    testWidgets('dos clientes suenan sincronizados, incluido el que llega tarde', (_) async {
        final apiAnfitrion = HttpApiClient(config: _config, tokens: _Tokens(_tokenAnfitrion));
        final apiMiembro = HttpApiClient(config: _config, tokens: _Tokens(_tokenMiembro));

        final recursos = await _recursos(apiAnfitrion);
        final party = await PartyService(apiAnfitrion).crear('E2E T-55');
        for (var i = 0; i < 2; i++) {
            await apiAnfitrion.post(Servicio.queue, '/parties/${party.id}/cola/elementos',
                                    cuerpo: {'recurso_audio_id': recursos[i]}, idempotente: true);
        }

        final anfitrion = _sesion(apiAnfitrion, _tokenAnfitrion, party);
        await anfitrion.iniciar();
        await _esperarHasta(() => anfitrion.cola.pendientes.length == 2);
        await anfitrion.controlar('iniciar');
        await _esperarHasta(() => anfitrion.reproductor.posicion > const Duration(seconds: 3));

        // The member joins while the song is already playing (SRS 1.3, late joiner).
        final unida = await PartyService(apiMiembro).unirse(party.codigo!);
        final miembro = _sesion(apiMiembro, _tokenMiembro, unida);
        await miembro.iniciar();
        await _esperarHasta(() => miembro.reproductor.posicion > const Duration(seconds: 3));
        await Future<void>.delayed(const Duration(seconds: 4));

        final diferencias = <int>[];
        for (var i = 0; i < 10; i++) {
            diferencias.add((anfitrion.reproductor.posicion - miembro.reproductor.posicion).inMilliseconds.abs());
            await Future<void>.delayed(const Duration(milliseconds: 300));
        }
        diferencias.sort();
        // ignore: avoid_print
        print('diferencia entre clientes (ms): $diferencias, saltos del miembro: ${miembro.sincronizador.correcciones}');
        expect(diferencias.last, lessThan(200), reason: 'contrato 5.3: límite de 200 ms');
        expect(miembro.party.miembros.length, 2);
        expect(miembro.esAnfitrion, isFalse);

        await anfitrion.controlar('pausar');
        await _esperarHasta(() => miembro.reproduccion.estado == 'pausada');
        await Future<void>.delayed(const Duration(milliseconds: 500));
        final pausaA = anfitrion.reproductor.posicion, pausaM = miembro.reproductor.posicion;
        expect((pausaA - pausaM).inMilliseconds.abs(), lessThan(200));

        final primera = anfitrion.reproduccion.elementoId;
        await anfitrion.controlar('reanudar');
        await _esperarHasta(() => miembro.reproduccion.sonando);
        await anfitrion.controlar('saltar');
        await _esperarHasta(() => miembro.reproduccion.elementoId != primera && miembro.cola.pendientes.isEmpty);
        expect(miembro.reproduccion.elementoId, anfitrion.reproduccion.elementoId);
        expect(miembro.conexion, WsEstado.conectado);

        // T-56: the host grants "add songs", the member adds one and the host sees it live.
        final yo = miembro.party.miembro(miembro.usuarioId)!;
        expect(await miembro.agregar(recursos[2]),
               'Ya no tienes permiso para agregar canciones a esta party');
        expect(await anfitrion.cambiarPermisos(yo, puedeAportar: true, puedeModificarCola: false),
               'Permisos otorgados correctamente');
        await _esperarHasta(() => miembro.puedeAportar);
        expect(await miembro.agregar(recursos[2]), 'Canción agregada a la cola');
        await _esperarHasta(() => anfitrion.cola.pendientes.any((e) => e.recursoAudioId == recursos[2]));

        final conPermiso = miembro.party.miembro(miembro.usuarioId)!;
        expect(await anfitrion.cambiarPermisos(conPermiso, puedeAportar: false, puedeModificarCola: false),
               'Permisos retirados correctamente');
        await _esperarHasta(() => !miembro.puedeAportar);
        expect(await miembro.agregar(recursos[3]),
               'Ya no tienes permiso para agregar canciones a esta party');

        // T-57: a message from the member reaches the host live, once.
        expect(await miembro.enviarMensaje('¿la siguiente?'), isNull);
        await _esperarHasta(() => anfitrion.mensajes.any((m) => m.contenido == '¿la siguiente?'));
        expect(miembro.mensajes.where((m) => m.contenido == '¿la siguiente?').length, 1);

        // T-37: the member leaves, the host sees it live, then the host ends the party.
        final miembroId = miembro.usuarioId;
        expect(await miembro.salir(), isNull);
        await _esperarHasta(() => anfitrion.party.miembro(miembroId)?.conectado == false);
        expect(await anfitrion.finalizar(), 'La party ha finalizado');

        // Having really left, the member can create another party (no YA_EN_OTRA_PARTY).
        final otra = await PartyService(apiMiembro).crear('E2E T-55');
        await PartyService(apiMiembro).finalizar(otra.id);
        // ignore: avoid_print
        print('PARTY_ID ${party.id}');
    }, skip: _tokenAnfitrion.isEmpty);
}
