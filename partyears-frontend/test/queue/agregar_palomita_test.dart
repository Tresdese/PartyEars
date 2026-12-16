import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:partyears_frontend/core/network/api_client.dart';
import 'package:partyears_frontend/core/network/api_config.dart';
import 'package:partyears_frontend/core/network/simulado.dart';
import 'package:partyears_frontend/features/music/data/catalogo_service.dart';
import 'package:partyears_frontend/features/music/presentation/music_screen.dart';
import 'package:partyears_frontend/features/queue/data/mi_cola_service.dart';
import 'package:partyears_frontend/features/queue/mi_cola.dart';

import '../party/falsos.dart';

void main() {
    testWidgets('agregar cambia el + por una palomita un segundo, sin aviso', (tester) async {
        final api = MockApiClient(latencia: Duration.zero);
        late ControladorMiCola controlador;
        await tester.runAsync(() async {
            await api.post(Servicio.auth, '/login', autenticado: false,
                           cuerpo: {'correo': 'demo@partyears.mx', 'contrasena': 'demopassword1'});
        });
        final catalogo = CatalogoService(api);
        controlador = ControladorMiCola(
            servicio: MiColaService(api),
            detalle: catalogo.detalle,
            reproductor: ReproductorFalso(),
            abrirAudio: (_, _) async {},
        );
        addTearDown(controlador.dispose);
        tester.view.physicalSize = const Size(1400, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(MaterialApp(home: Scaffold(body: MusicScreen(
            inParty: false, controlador: controlador, // The real search goes over gRPC (#64); the fake backend answers the REST one.
            buscarPagina: (t, p) async => PaginaCatalogo.desdeJson(
                await api.get(Servicio.music, '/canciones', query: {'q': t, 'pagina': '$p'}) as Map<String, dynamic>),
        ))));
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pump(const Duration(milliseconds: 50));

        await tester.tap(find.byTooltip('Agregar a mi cola').first);
        for (var i = 0; i < 5; i++) {
            await tester.pump(const Duration(milliseconds: 20));
        }
        expect(find.byIcon(Icons.check), findsOneWidget);
        expect(find.byTooltip('Cerrar'), findsNothing);

        await tester.pump(const Duration(seconds: 1));
        await tester.pump();
        expect(find.byIcon(Icons.check), findsNothing);
    });
}
