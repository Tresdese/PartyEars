import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:partyears_frontend/core/network/red.dart';
import 'package:partyears_frontend/core/network/sesion_usuario.dart';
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
    testWidgets('carga el perfil y cambia el nombre con la contraseña actual', (tester) async {
        await abrir(tester);
        expect(find.text('demo@partyears.mx'), findsOneWidget);

        await escribir(tester, 'Nombre de usuario', 'demo2');
        await escribir(tester, 'Contraseña actual (obligatoria)', 'demopassword1');
        await guardar(tester);

        final usuario = await tester.runAsync(UsuarioSesion.actual);
        expect(usuario?.nombreUsuario, 'demo2');
    });

    testWidgets('una contraseña actual incorrecta marca el campo y no cambia nada', (tester) async {
        await abrir(tester);
        await escribir(tester, 'Nombre de usuario', 'demo2');
        await escribir(tester, 'Contraseña actual (obligatoria)', 'otraclave1234');
        await guardar(tester);

        expect(find.text('No es correcta.'), findsOneWidget);
        final usuario = await tester.runAsync(UsuarioSesion.actual);
        expect(usuario?.nombreUsuario, 'demo');
    });

    testWidgets('sin cambios no envía nada', (tester) async {
        await abrir(tester);
        await escribir(tester, 'Contraseña actual (obligatoria)', 'demopassword1');
        await guardar(tester);
        expect(find.text('No cambiaste ningún dato.'), findsOneWidget);
    });
}
