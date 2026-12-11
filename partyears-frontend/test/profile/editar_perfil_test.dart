import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:partyears_frontend/core/network/red.dart';
import 'package:partyears_frontend/features/auth/presentation/login_screen.dart';
import 'package:partyears_frontend/features/profile/presentation/editar_perfil_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> abrir(WidgetTester tester) async {
    await tester.runAsync(() async {
        SharedPreferences.setMockInitialValues({});
        await Red.iniciar(simulado: true);
        await iniciarSesion('demo@partyears.mx', 'demopassword1');
    });
    await tester.pumpWidget(const MaterialApp(home: EditarPerfilScreen()));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
    await tester.pumpAndSettle();
}

Future<void> escribir(WidgetTester tester, String etiqueta, String texto) =>
    tester.enterText(find.widgetWithText(TextField, etiqueta), texto);

Future<void> guardar(WidgetTester tester) async {
    await tester.tap(find.text('Guardar cambios'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1000)));
    await tester.pumpAndSettle();
}

void main() {
    testWidgets('carga el perfil y cambia la contraseña con la actual', (tester) async {
        await abrir(tester);
        expect(find.text('demo@partyears.mx'), findsOneWidget);
        final nombre = tester.widget<TextField>(find.widgetWithText(TextField, 'Nombre de usuario (no se puede cambiar)'));
        expect(nombre.enabled, isFalse);

        await escribir(tester, 'Contraseña nueva (mínimo 10 caracteres)', 'nuevaclave123');
        await escribir(tester, 'Confirmar contraseña nueva', 'nuevaclave123');
        await escribir(tester, 'Contraseña actual (obligatoria)', 'demopassword1');
        await guardar(tester);

        expect(find.byType(EditarPerfilScreen), findsNothing);
        await tester.runAsync(() => Red.instancia.api.cerrarSesion());
        await tester.runAsync(() => iniciarSesion('demo@partyears.mx', 'nuevaclave123'));
    });

    testWidgets('una contraseña actual incorrecta marca el campo y no cambia nada', (tester) async {
        await abrir(tester);
        await escribir(tester, 'Correo electrónico', 'otro@partyears.mx');
        await escribir(tester, 'Contraseña actual (obligatoria)', 'otraclave1234');
        await guardar(tester);

        expect(find.text('No es correcta.'), findsOneWidget);
        expect(find.byType(EditarPerfilScreen), findsOneWidget);
    });

    testWidgets('sin cambios no envía nada', (tester) async {
        await abrir(tester);
        await escribir(tester, 'Contraseña actual (obligatoria)', 'demopassword1');
        await guardar(tester);
        expect(find.text('No cambiaste ningún dato.'), findsOneWidget);
    });
}
