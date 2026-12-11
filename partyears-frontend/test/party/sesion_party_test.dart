import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:partyears_frontend/core/network/api_exception.dart';
import 'package:partyears_frontend/core/network/simulado.dart';
import 'package:partyears_frontend/core/network/ws_client.dart';
import 'package:partyears_frontend/features/music/data/catalogo_service.dart';
import 'package:partyears_frontend/features/party/data/cola_models.dart';
import 'package:partyears_frontend/features/party/data/party_models.dart';
import 'package:partyears_frontend/features/party/sesion_party.dart';

import 'falsos.dart';

Map<String, dynamic> reproduccionJson(int version, {String estado = 'pausada', String elemento = 'e1'}) => {
    'cola_id': 'c1', 'version': version, 'elemento_id': elemento, 'recurso_audio_id': 'r-$elemento', 'estado': estado,
    'posicion_base_ms': 0, 'referencia_en': DateTime.now().toUtc().toIso8601String(), 'duracion_ms': null,
};

Map<String, dynamic> colaJson(int version, int pendientes) => {
    'id': 'c1', 'modalidad': 'compartida', 'version': version, 'actual': null,
    'pendientes': [for (var i = 0; i < pendientes; i++) {'id': 'e$i', 'recurso_audio_id': 'r$i', 'estado': 'pendiente'}],
};

void main() {
    late WsSimulado ws;
    late PartyServiceFalso partyService;
    late ColaServiceFalsa colaService;
    late ReproductorFalso reproductor;
    late List<String> abiertos;
    late SesionParty sesion;

    SesionParty crear(PartyActual party, {String? usuarioId, Future<DetalleRecurso> Function(String)? detalle}) => SesionParty(
        party: party, partyService: partyService, colaService: colaService, ws: ws, reproductor: reproductor,
        abrirAudio: (recurso, _) async => abiertos.add(recurso), usuarioId: usuarioId, detalleRecurso: detalle,
    );

    Future<void> procesar() => Future<void>.delayed(const Duration(milliseconds: 50));

    setUp(() async {
        ws = WsSimulado();
        partyService = PartyServiceFalso(partyDePrueba);
        colaService = ColaServiceFalsa();
        reproductor = ReproductorFalso();
        abiertos = [];
        colaService.cola = EstadoCola.desdeJson({
            ...colaJson(4, 1),
            'actual': {'elemento': {'id': 'e9', 'recurso_audio_id': 'r-e9', 'estado': 'pausada'},
                       'reproduccion': reproduccionJson(4, elemento: 'e9')},
        });
        sesion = crear(partyDePrueba);
        await sesion.iniciar();
        // The clock waits up to 2 s for a pong that WsSimulado never sends.
        await Future<void>.delayed(const Duration(milliseconds: 2300));
    });

    tearDown(() => sesion.cerrar());

    test('al conectar pide las instantáneas y abre la canción actual (quien llega tarde)', () {
        expect(partyService.consultas, 1);
        expect(sesion.cola.version, 4);
        expect(abiertos, ['r-e9']);
        expect(sesion.conectada, isTrue);
    });

    test('aplica cola.actualizada y reproduccion.estado aunque traigan la misma versión', () async {
        ws.emitir('reproduccion.estado', datos: reproduccionJson(5, estado: 'reproduciendo', elemento: 'e1'));
        ws.emitir('cola.actualizada', datos: colaJson(5, 3));
        await procesar();
        expect(sesion.reproduccion.version, 5);
        expect(sesion.cola.pendientes.length, 3);
        expect(abiertos.last, 'r-e1');
    });

    test('al reconectar vuelve a abrir la canción aunque la cola no haya cambiado', () async {
        // A network drop can kill the audio download; the snapshot keeps the same version.
        ws.emitir('autenticado');
        await Future<void>.delayed(const Duration(milliseconds: 2300));
        expect(abiertos, ['r-e9', 'r-e9']);
    });

    test('descarta un estado más viejo que el que ya tiene', () async {
        ws.emitir('cola.actualizada', datos: colaJson(3, 7));
        await procesar();
        expect(sesion.cola.pendientes.length, 1);
    });

    test('un cambio de miembros vuelve a pedir la party', () async {
        ws.emitir('miembro.permisos', datos: {'usuario_id': 'u2', 'puede_aportar': true, 'puede_modificar_cola': false});
        await procesar();
        expect(partyService.consultas, 2);
    });

    test('el anfitrión avisa el fin de la canción', () async {
        reproductor.terminadoCtrl.add(null);
        await procesar();
        expect(colaService.terminadas, ['e9']);
    });

    group('un oyente', () {
        setUp(() async {
            await sesion.cerrar();
            ws = WsSimulado();
            reproductor = ReproductorFalso();
            const oyente = PartyActual(id: 'p1', nombre: 'Viernes', codigo: null, version: 1, anfitrionId: 'u1');
            partyService = PartyServiceFalso(oyente);
            sesion = crear(oyente, usuarioId: 'u2');
            await sesion.iniciar();
            // Same wait as the main setUp: the clock waits up to 2 s for a pong.
            await Future<void>.delayed(const Duration(milliseconds: 2300));
        });

        test('también avisa el fin de la canción', () async {
            reproductor.terminadoCtrl.add(null);
            await procesar();
            expect(colaService.terminadas, ['e9']);
            expect(sesion.esAnfitrion, isFalse);
        });

        test('no muestra aviso si el servidor rechaza su fin', () async {
            colaService.errorTerminada = const ApiException(codigo: 'CANCION_EN_CURSO', mensaje: 'x');
            reproductor.terminadoCtrl.add(null);
            await procesar();
            expect(colaService.terminadas, ['e9']);
            expect(sesion.aviso, isNull);
        });
    });

    test('la cola muestra título y artistas de music, no el id', () async {
        await sesion.cerrar();
        ws = WsSimulado();
        reproductor = ReproductorFalso();
        final pedidos = <String>[];
        sesion = crear(partyDePrueba, detalle: (recurso) async {
            pedidos.add(recurso);
            return DetalleRecurso(recursoAudioId: recurso, tipo: 'original', titulo: 'Título $recurso',
                                  artistas: const ['Artista'], duracionMs: 1000);
        });
        await sesion.iniciar();
        await Future<void>.delayed(const Duration(milliseconds: 2300));

        expect(sesion.detalleDe('r-e9')?.titulo, 'Título r-e9');
        expect(sesion.detalleDe(sesion.cola.pendientes.first.recursoAudioId)?.nombreArtistas, 'Artista');
        // Each song is asked for once, however many queue events arrive.
        ws.emitir('cola.actualizada', datos: colaJson(5, 1));
        await procesar();
        expect(pedidos.where((r) => r == 'r-e9').length, 1);
    });

    test('el anfitrión adelanta la canción para todos con buscar', () async {
        await sesion.buscar(const Duration(seconds: 42));
        expect(colaService.acciones, ['buscar 42000']);
    });

    test('con permiso de modificar puede saltar aunque no sea anfitrión', () {
        const party = PartyActual(id: 'p1', nombre: 'x', codigo: null, version: 1, anfitrionId: 'u1', miembros: [
            MiembroParty(usuarioId: 'u2', puedeAportar: false, puedeModificarCola: true, conectado: true),
        ]);
        final otra = crear(party, usuarioId: 'u2');
        expect((otra.esAnfitrion, otra.puedeSaltar), (false, true));
    });

    group('chat (RF-26)', () {
        Map<String, dynamic> mensajeJson(int id, String autor) =>
            {'id': id, 'autor_id': autor, 'nombre_usuario': autor, 'contenido': 'hola $id', 'creado_en': '2026-12-07T10:00:00Z'};

        test('un mensaje de otro con el chat cerrado cuenta como no leído', () async {
            ws.emitir('chat.mensaje', datos: mensajeJson(1, 'u2'));
            await procesar();
            expect(sesion.mensajes.map((m) => m.contenido), ['hola 1']);
            expect(sesion.noLeidos, 1);
            sesion.chatAbierto = true;
            expect(sesion.noLeidos, 0);
        });

        test('el propio mensaje no se duplica al llegar por el POST y por el WebSocket', () async {
            expect(await sesion.enviarMensaje('  hola  '), isNull);
            ws.emitir('chat.mensaje', datos: {...mensajeJson(101, 'yo'), 'contenido': 'hola'});
            await procesar();
            expect(partyService.enviados, ['hola']);
            expect(sesion.mensajes.length, 1);
        });

        test('un mensaje en vivo antes del historial no oculta los anteriores', () async {
            final otra = PartyServiceFalso(partyDePrueba)..hayMasMensajes = true;
            final ws2 = WsSimulado();
            final s2 = SesionParty(party: partyDePrueba, partyService: otra, colaService: colaService, ws: ws2,
                                   reproductor: ReproductorFalso(), abrirAudio: (_, _) async {});
            addTearDown(s2.cerrar);
            otra.retrasoMensajes = Completer<void>();
            await s2.iniciar();
            await procesar();
            ws2.emitir('chat.mensaje', datos: mensajeJson(60, 'u2'));
            await procesar();
            otra.retrasoMensajes!.complete();
            await procesar();
            expect(s2.hayMasMensajes, isTrue);
        });

        test('rechaza mensajes de más de 4096 bytes sin mandarlos', () async {
            expect(await sesion.enviarMensaje('ñ' * 2049), 'El mensaje es demasiado largo');
            expect(partyService.enviados, isEmpty);
        });

        test('si la party terminó lo dice en vez de un error genérico', () async {
            partyService.errorChat = const ApiException(codigo: 'PARTY_FINALIZADA', mensaje: 'x');
            expect(await sesion.enviarMensaje('hola'), 'Ya no puedes enviar mensajes en esta party');
        });
    });

    test('party finalizada cierra la sesión y el audio', () async {
        ws.emitir('party.finalizada', datos: {'motivo': 'anfitrion'});
        await procesar();
        expect(sesion.cierre, WsMotivoCierre.partyFinalizada);
        expect(reproductor.cerrado, isTrue);
    });

    group('4003 tras una desconexión (contrato 7.5 paso 6)', () {
        test('vuelve a unirse con el código y reconecta', () async {
            ws.simularCierre(WsMotivoCierre.sinAcceso);
            await Future<void>.delayed(const Duration(milliseconds: 400));

            expect(partyService.reingresos, ['K7Q2ZP']);
            expect(sesion.cierre, isNull);
            expect(sesion.conectada, isTrue);
        });

        test('si el servidor avisó que lo expulsaron, sale sin intentar volver', () async {
            sesion.usuarioId = 'u2';
            ws.emitir('miembro.expulsado', datos: {'usuario_id': 'u2'});
            await procesar();
            ws.simularCierre(WsMotivoCierre.sinAcceso);
            await procesar();

            expect(partyService.reingresos, isEmpty);
            expect(sesion.cierre, WsMotivoCierre.sinAcceso);
        });

        test('si al volver el servidor dice que la party terminó, la cierra', () async {
            partyService.errorUnirse = const ApiException(codigo: 'PARTY_FINALIZADA', mensaje: 'x', estadoHttp: 410);
            ws.simularCierre(WsMotivoCierre.sinAcceso);
            await procesar();

            expect(sesion.cierre, WsMotivoCierre.partyFinalizada);
        });

        test('sin red sigue intentando en vez de sacarlo', () async {
            partyService.errorUnirse = const ApiException(codigo: ApiException.sinConexion, mensaje: 'x');
            ws.simularCierre(WsMotivoCierre.sinAcceso);
            await procesar();
            partyService.errorUnirse = null;
            await Future<void>.delayed(const Duration(milliseconds: 3400));

            expect(partyService.reingresos.length, 2);
            expect(sesion.cierre, isNull);
            expect(sesion.conectada, isTrue);
        });
    });

    test('lee el usuario del token', () {
        const token = 'x.eyJzdWIiOiJ1LTQyIn0.y';
        expect(usuarioDelToken(token), 'u-42');
        expect(usuarioDelToken('simulado.123'), isNull);
    });
}
