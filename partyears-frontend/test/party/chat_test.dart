import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:partyears_frontend/features/party/data/party_models.dart';
import 'package:partyears_frontend/features/party/presentation/party_en_curso.dart';
import 'package:partyears_frontend/features/party/sesion_party.dart';

import 'falsos.dart';

const _ana = MiembroParty(usuarioId: 'u1', nombreUsuario: 'Ana', puedeAportar: true, puedeModificarCola: true, conectado: true);
const _yo = MiembroParty(usuarioId: 'yo', nombreUsuario: 'Beto', puedeAportar: false, puedeModificarCola: false, conectado: true);
const _party = PartyActual(id: 'p1', nombre: 'Viernes', codigo: null, version: 1, anfitrionId: 'u1', miembros: [_ana, _yo]);

void main() {
    testWidgets('P-05A: abre el chat, muestra lo anterior y envía (RF-26)', (tester) async {
        final partyService = PartyServiceFalso(_party)
            ..mensajesServidor.add(MensajeChat(id: 1, autorId: 'u1', nombreUsuario: 'Ana', contenido: 'ya llegué',
                                               creadoEn: DateTime(2026, 12, 7, 21, 5)));
        final ws = WsConectado();
        final sesion = SesionParty(party: _party, partyService: partyService, colaService: ColaServiceFalsa(), ws: ws,
                                   reproductor: ReproductorFalso(), abrirAudio: (_, _) async {}, usuarioId: 'yo');
        SesionParty.fabrica = (_) => sesion;
        tester.view.physicalSize = const Size(1080, 2000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: PartyEnCurso(party: _party, onLeave: (_) {}))));
        await tester.pump();
        ws.emitir('autenticado');
        await tester.pump(const Duration(seconds: 3));

        // A message while the chat is closed shows as unread.
        ws.emitir('chat.mensaje', {'id': 2, 'autor_id': 'u1', 'nombre_usuario': 'Ana', 'contenido': '¿quién pone la siguiente?',
                                   'creado_en': '2026-12-07T21:06:00Z'});
        await tester.pump();
        await tester.pump();
        expect(find.text('1 mensaje nuevo'), findsOneWidget);

        await tester.tap(find.text('Chat'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('ya llegué'), findsOneWidget);
        expect(find.text('¿quién pone la siguiente?'), findsOneWidget);
        expect(find.text('Ana · 21:05'), findsOneWidget);

        await tester.enterText(find.byType(TextField), 'yo');
        await tester.tap(find.byTooltip('Enviar'));
        await tester.pump(const Duration(milliseconds: 500));
        expect(partyService.enviados, ['yo']);
        expect(find.textContaining('Tú ·'), findsOneWidget);

        await tester.pageBack();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('1 mensaje nuevo'), findsNothing);
    });
}
