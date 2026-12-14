import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:partyears_frontend/core/theme/app_theme.dart';
import 'package:partyears_frontend/core/widgets/aviso.dart';

void main() {
    Future<BuildContext> abrir(WidgetTester tester, VoidCallback alReproducir) async {
        await tester.pumpWidget(MaterialApp(
            theme: AppTheme.dark,
            home: Scaffold(
                body: Column(children: [
                    const Expanded(child: SizedBox()),
                    // Same height as the mini player of the shell.
                    SizedBox(height: 68, child: Center(child: IconButton(
                        icon: const Icon(Icons.play_arrow),
                        onPressed: alReproducir,
                    ))),
                ]),
            ),
        ));
        return tester.element(find.byType(Column));
    }

    testWidgets('el aviso sale arriba, no tapa el play y se cierra solo', (tester) async {
        var reproducido = false;
        final contexto = await abrir(tester, () => reproducido = true);

        avisar(contexto, 'Código copiado');
        await tester.pump();

        expect(find.text('Código copiado'), findsOneWidget);
        expect(tester.getTopLeft(find.text('Código copiado')).dy, lessThan(100));
        await tester.tap(find.byIcon(Icons.play_arrow));
        expect(reproducido, isTrue);

        await tester.pump(const Duration(seconds: 4));
        expect(find.text('Código copiado'), findsNothing);
    });

    testWidgets('uno a la vez, con botón de cerrar y de acción', (tester) async {
        var unido = false;
        final contexto = await abrir(tester, () {});

        avisar(contexto, 'Primero');
        avisar(contexto, 'Ana te invitó', accion: 'Unirse', alPulsar: () => unido = true);
        await tester.pump();
        expect(find.text('Primero'), findsNothing);
        expect(find.byTooltip('Cerrar'), findsOneWidget);

        await tester.tap(find.text('Unirse'));
        await tester.pump();
        expect(unido, isTrue);
        expect(find.text('Ana te invitó'), findsNothing);
    });
}
