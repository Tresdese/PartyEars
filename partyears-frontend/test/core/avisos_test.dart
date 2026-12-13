import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:partyears_frontend/core/theme/app_theme.dart';

void main() {
    testWidgets('un aviso no tapa el botón de play de la barra inferior', (tester) async {
        var reproducido = false;
        await tester.pumpWidget(MaterialApp(
            theme: AppTheme.dark,
            home: Scaffold(
                body: Column(children: [
                    const Expanded(child: SizedBox()),
                    // Same height as the mini player of the shell.
                    SizedBox(height: 68, child: Center(child: IconButton(
                        icon: const Icon(Icons.play_arrow),
                        onPressed: () => reproducido = true,
                    ))),
                ]),
            ),
        ));
        final contexto = tester.element(find.byType(Column));
        ScaffoldMessenger.of(contexto).showSnackBar(
            const SnackBar(content: Text('Agregada a tu cola')));
        await tester.pumpAndSettle();

        expect(find.text('Agregada a tu cola'), findsOneWidget);
        await tester.tap(find.byIcon(Icons.play_arrow));
        expect(reproducido, isTrue);
        expect(find.byIcon(Icons.close), findsOneWidget);
    });
}
