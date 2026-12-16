import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:partyears_frontend/core/network/api_exception.dart';
import 'package:partyears_frontend/features/party/data/party_models.dart';
import 'package:partyears_frontend/features/party/presentation/party_en_curso.dart';
import 'package:partyears_frontend/features/party/sesion_party.dart';

import 'falsos.dart';

const _ana = MiembroParty(usuarioId: 'u1', nombreUsuario: 'Ana', puedeAportar: true, puedeModificarCola: true, conectado: true);
const _beto = MiembroParty(usuarioId: 'u2', nombreUsuario: 'Beto', puedeAportar: false, puedeModificarCola: false, conectado: true);
const _carla = MiembroParty(usuarioId: 'u3', nombreUsuario: 'Carla', puedeAportar: false, puedeModificarCola: false,
                            conectado: false, expulsado: true);

PartyActual _party({String anfitrion = 'u1', String? codigo = 'K7Q2ZP', int version = 4}) => PartyActual(
    id: 'p1', nombre: 'Viernes', codigo: codigo, version: version, anfitrionId: anfitrion, miembros: const [_ana, _beto, _carla]);

void main() {
    late PartyServiceFalso partyService;
    late WsConectado ws;

    SesionParty sesion(PartyActual party, {String usuario = 'u1'}) {
        partyService = PartyServiceFalso(party);
        ws = WsConectado();
        return SesionParty(party: party, partyService: partyService, colaService: ColaServiceFalsa(), ws: ws,
                           reproductor: ReproductorFalso(), abrirAudio: (_, _) async {}, usuarioId: usuario);
    }

    Future<SesionParty> mostrar(WidgetTester tester, PartyActual party, {String usuario = 'u1'}) async {
        final s = sesion(party, usuario: usuario);
        SesionParty.fabrica = (_) => s;
        tester.view.physicalSize = const Size(1440, 1600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: PartyEnCurso(party: party, onLeave: (_) {}))));
        await tester.pump();
        return s;
    }

    Future<void> elegir(WidgetTester tester, String nombre, String accion, String confirmar) async {
        await tester.tap(find.byTooltip('Acciones sobre $nombre'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(accion));
        await tester.pumpAndSettle();
        await tester.tap(find.text(confirmar));
        await tester.pumpAndSettle();
    }

    test('el estado "expulsado" del contrato se lee del JSON', () {
        final m = MiembroParty.desdeJson({'usuario_id': 'u3', 'estado': 'expulsado'});
        expect(m.expulsado, isTrue);
        expect(MiembroParty.desdeJson({'usuario_id': 'u2', 'estado': 'habilitado'}).expulsado, isFalse);
    });

    group('sesión (CU-23, CU-24)', () {
        test('cada operación manda la versión que ve el anfitrión', () async {
            final s = sesion(_party());
            expect(await s.transferir(_beto), 'Ahora Beto es el anfitrión');
            expect(await s.expulsar(_beto), 'Beto fue expulsado de la party');
            expect(await s.rehabilitar(_carla), 'Carla puede volver a unirse a la party');
            expect(partyService.administraciones, ['anfitrion u2 v4', 'expulsar u2 v4', 'rehabilitar u3 v4']);
        });

        test('un rechazo muestra su mensaje y vuelve a pedir la party (EX-01)', () async {
            final s = sesion(_party());
            partyService.errorAdministrar = const ApiException(codigo: 'DESTINATARIO_NO_ELEGIBLE', mensaje: 'x');
            expect(await s.transferir(_beto), 'El participante ya no está conectado o fue expulsado');
            expect(partyService.consultas, 1);
        });
    });

    group('pantalla (P-07)', () {
        testWidgets('el anfitrión ve las acciones que aplican a cada participante', (tester) async {
            await mostrar(tester, _party());
            expect(find.byTooltip('Acciones sobre Ana'), findsNothing, reason: 'nunca sobre sí mismo');
            await tester.tap(find.byTooltip('Acciones sobre Beto'));
            await tester.pumpAndSettle();
            expect(find.text('Hacer anfitrión'), findsOneWidget);
            expect(find.text('Expulsar'), findsOneWidget);
            expect(find.text('Rehabilitar'), findsNothing);
            await tester.tapAt(Offset.zero);
            await tester.pumpAndSettle();
            await tester.tap(find.byTooltip('Acciones sobre Carla'));
            await tester.pumpAndSettle();
            expect(find.text('Rehabilitar'), findsOneWidget);
            expect(find.text('Hacer anfitrión'), findsNothing, reason: 'un expulsado no puede recibir el cargo');
        });

        testWidgets('un oyente no ve acciones de administración', (tester) async {
            await mostrar(tester, _party(codigo: null), usuario: 'u2');
            expect(find.byType(PopupMenuButton<VoidCallback>), findsNothing);
        });

        testWidgets('al transferir, el anterior pierde los controles sin reiniciar', (tester) async {
            await mostrar(tester, _party());
            partyService.party = _party(anfitrion: 'u2', codigo: null, version: 5);
            await elegir(tester, 'Beto', 'Hacer anfitrión', 'Transferir');
            expect(partyService.administraciones, ['anfitrion u2 v4']);
            expect(find.text('Beto (anfitrión)'), findsOneWidget);
            expect(find.byType(PopupMenuButton<VoidCallback>), findsNothing);
            expect(find.text('Finalizar party'), findsNothing);
        });

        testWidgets('quien recibe el cargo ve los controles al llegar anfitrion.cambio', (tester) async {
            await mostrar(tester, _party(codigo: null), usuario: 'u2');
            expect(find.text('Finalizar party'), findsNothing);
            partyService.party = _party(anfitrion: 'u2', version: 5);
            ws.emitir('anfitrion.cambio', {'anterior_id': 'u1', 'nuevo_id': 'u2', 'motivo': 'manual'});
            await tester.pump();
            await tester.pump();
            expect(find.text('Beto (anfitrión)'), findsOneWidget);
            expect(find.text('Finalizar party'), findsOneWidget);
            expect(find.byTooltip('Acciones sobre Ana'), findsOneWidget);
        });

        testWidgets('cancelar la confirmación no expulsa', (tester) async {
            await mostrar(tester, _party());
            await elegir(tester, 'Beto', 'Expulsar', 'Cancelar');
            expect(partyService.administraciones, isEmpty);
        });

        testWidgets('el expulsado sale con un mensaje que lo explica', (tester) async {
            final s = await mostrar(tester, _party(codigo: null), usuario: 'u2');
            ws.emitir('miembro.expulsado', {'usuario_id': 'u2'});
            await tester.pump();
            expect(s.meExpulsaron, isTrue);
            expect(partyService.consultas, 0, reason: 'la instantánea ya respondería 403');
        });
    });
}
