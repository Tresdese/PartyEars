import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:partyears_frontend/app/party_ears_app.dart';
import 'package:partyears_frontend/core/network/api_exception.dart';
import 'package:partyears_frontend/core/network/red.dart';
import 'package:partyears_frontend/features/music/data/catalogo_service.dart';
import 'package:partyears_frontend/features/party/data/party_models.dart';
import 'package:partyears_frontend/features/party/data/party_service.dart';
import 'package:partyears_frontend/features/party/presentation/party_screen.dart';
import 'package:partyears_frontend/features/party/sesion_party.dart';
import 'package:partyears_frontend/features/queue/data/mi_cola_service.dart';
import 'package:partyears_frontend/features/queue/mi_cola.dart';

import 'party/falsos.dart';

void _useDesktopSize(WidgetTester tester) {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
}

// The demo user of MockApiClient (simulado.dart).
Future<void> _login(WidgetTester tester) async {
    await tester.pumpWidget(const PartyEarsApp());
            await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'demo@partyears.mx');
    await tester.enterText(find.byType(TextField).at(1), 'demopassword1');
    await tester.tap(find.text('Entrar a PartyEars'));
    // pump with a duration first: MockApiClient answers after a timer, which pumpAndSettle
    // alone does not wait for.
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
}

class _PartyFalso implements PartyService {
    @override
    Future<PartyActual?> actual() async => null;

    @override
    Future<PartyActual> crear(String nombre, {String? clave}) async =>
        PartyActual(
            id: 'p1',
            nombre: nombre,
            codigo: 'K7Q2ZP',
            version: 1,
            anfitrionId: 'u1',
        );

    @override
    Future<PartyActual> unirse(String codigo, {String? clave}) => crear('Unida');

    @override
    Future<PartyActual> consultar(String partyId) => crear('Consultada');

    @override
    Future<void> salir(String partyId) async {}

    @override
    Future<void> finalizar(String partyId) async {}

    @override
    Future<int> cambiarPermisos(String partyId, String usuarioId, {required bool puedeAportar, required bool puedeModificarCola,
                                required int versionEsperada}) async => versionEsperada + 1;

    @override
    Future<void> transferir(String partyId, String usuarioId, {required int versionEsperada}) async {}

    @override
    Future<void> cambiarEstadoMiembro(String partyId, String usuarioId, String accion, {required int versionEsperada}) async {}

    @override
    Future<({List<MensajeChat> mensajes, bool hayMas})> mensajes(String partyId, {int? antesDe}) async =>
        (mensajes: <MensajeChat>[], hayMas: false);

    @override
    Future<MensajeChat> enviarMensaje(String partyId, String contenido) async =>
        MensajeChat(id: 1, autorId: 'u1', contenido: contenido, creadoEn: DateTime(2026));
}

void main() {
    setUpAll(() async {
        SharedPreferences.setMockInitialValues({});
        await Red.iniciar(simulado: true);
        PartyService.fabrica = () => _PartyFalso();
        SesionParty.fabrica = sesionFalsa;
        // A fake player instead of media_kit: tests have no native audio library.
        ControladorMiCola.fabrica = () => ControladorMiCola(
            servicio: MiColaService(Red.instancia.api),
            detalle: CatalogoService(Red.instancia.api).detalle,
            reproductor: ReproductorFalso(),
            abrirAudio: (_, _) async {},
        );
    });

    group('Pruebas de PartyEars', () {
        setUp(() async {
            await Red.instancia.api.cerrarSesion();
            await PartyService.olvidar();
        });

        testWidgets('Con contraseña incorrecta no entra y muestra el error', (tester) async {
            await tester.pumpWidget(const PartyEarsApp());
            await tester.pumpAndSettle();
            await tester.enterText(find.byType(TextField).at(0), 'demo@partyears.mx');
            await tester.enterText(find.byType(TextField).at(1), 'otra-contrasena');
            await tester.tap(find.text('Entrar a PartyEars'));
            await tester.pump(const Duration(seconds: 1));
            await tester.pump();

            expect(find.text('Correo o contraseña incorrectos.'), findsOneWidget);
            expect(find.text('Inicia sesión'), findsOneWidget);
        });

        testWidgets('El botón del ojo muestra y oculta la contraseña', (tester) async {
            await tester.pumpWidget(const PartyEarsApp());
            await tester.pumpAndSettle();
            expect(find.text('¿La olvidaste?'), findsNothing);
            bool oculta() => tester.widget<TextField>(find.byType(TextField).at(1)).obscureText;

            expect(oculta(), isTrue);
            await tester.tap(find.byTooltip('Ver contraseña'));
            await tester.pump();
            expect(oculta(), isFalse);
            await tester.tap(find.byTooltip('Ocultar contraseña'));
            await tester.pump();
            expect(oculta(), isTrue);
        });

        testWidgets('El registro marca en su campo lo que el servidor rechaza', (tester) async {
            _useDesktopSize(tester);
            await tester.pumpWidget(const PartyEarsApp());
            await tester.pumpAndSettle();
            await tester.tap(find.text('Crear una cuenta'));
            await tester.pumpAndSettle();
            final campos = find.byType(TextField);
            await tester.enterText(campos.at(0), 'nuevo');
            await tester.enterText(campos.at(1), 'nuevo@partyears.mx');
            await tester.enterText(campos.at(2), 'corta');
            await tester.enterText(campos.at(3), 'corta');
            await tester.tap(find.text('Registrarse'));
            await tester.pump(const Duration(seconds: 1));
            await tester.pump();

            expect(find.text('Debe tener al menos 10 caracteres.'), findsOneWidget);
        });

        testWidgets('El menú oculto cambia el servidor y rechaza una dirección mal escrita', (tester) async {
            _useDesktopSize(tester);
            final anterior = Red.instancia.servidor;
            addTearDown(() => Red.instancia.cambiarServidor(anterior));
            await tester.pumpWidget(const PartyEarsApp());
            await tester.pumpAndSettle();

            await tester.tap(find.byTooltip('Cambiar servidor'));
            await tester.pumpAndSettle();
            await tester.tap(find.text('192.168.1.75:8443'));
            await tester.pumpAndSettle();
            expect(Red.instancia.servidor, 'https://192.168.1.75:8443');

            await tester.tap(find.byTooltip('Cambiar servidor'));
            await tester.pumpAndSettle();
            await tester.tap(find.text('Personalizada'));
            await tester.pumpAndSettle();
            await tester.enterText(find.byType(TextField).last, 'https://10.9.0.1:abc');
            await tester.tap(find.text('Guardar'));
            await tester.pumpAndSettle();
            expect(find.textContaining('Formato:'), findsOneWidget);

            await tester.enterText(find.byType(TextField).last, 'https://10.9.0.1:8443');
            await tester.tap(find.text('Guardar'));
            // Frame by frame: the old crash showed while the dialog was still fading out.
            for (var i = 0; i < 10; i++) {
                await tester.pump(const Duration(milliseconds: 30));
            }
            await tester.pumpAndSettle();
            expect(Red.instancia.servidor, 'https://10.9.0.1:8443');
            expect(find.text('Dirección personalizada'), findsNothing);
        });

        testWidgets('Muestra la pantalla de inicio de sesión', 
            (WidgetTester tester,) async {
                _useDesktopSize(tester);
                await tester.pumpWidget(const PartyEarsApp());
            await tester.pumpAndSettle();
                expect(find.text('Inicia sesión'), findsOneWidget);
                expect(find.text('Correo electrónico'), findsOneWidget);
                expect(find.text('Contraseña'), findsOneWidget);
                expect(find.text('Entrar a PartyEars'), findsOneWidget);
                expect(find.text('Crear una cuenta'), findsOneWidget);
            }
        );

        testWidgets('El inicio de sesión no se desborda en ventanas pequeñas', 
            (WidgetTester tester,) async {
                addTearDown(tester.view.reset);
                tester.view.devicePixelRatio = 1.0;
                for (final size in const [Size(800, 600), Size(720, 400)]) {
                    tester.view.physicalSize = size;
                    await tester.pumpWidget(const PartyEarsApp());
            await tester.pumpAndSettle();
                    await tester.pump();
                    expect(tester.takeException(), isNull, reason: '$size');
                }
            }
        );

        testWidgets('Sin party no se muestra código de sala', 
            (WidgetTester tester,) async {
                _useDesktopSize(tester);
                await _login(tester);
                expect(find.text('Bienvenido a PartyEars'), findsOneWidget);
                expect(find.text('Crea o únete a una Party'), findsOneWidget);
                expect(find.text('K7Q2ZP'), findsNothing);
                expect(find.text('Sala activa'.toUpperCase()), findsNothing);
            }
        );

        testWidgets('Crear party muestra el código del servidor y salir lo quita', 
            (WidgetTester tester,) async {
                _useDesktopSize(tester);
                await _login(tester);
                await tester.tap(find.text('Party'));
                await tester.pumpAndSettle();
                await tester.enterText(find.byType(TextField).first, 'Fiesta de Mariana');
                await tester.tap(find.text('Crear Party'));
                await tester.pumpAndSettle();
                expect(find.text('K7Q2ZP'), findsNWidgets(2));
                await tester.ensureVisible(find.text('Salir de la party'));
                await tester.pumpAndSettle();
                await tester.tap(find.text('Salir de la party'));
                await tester.pumpAndSettle();
                await tester.tap(find.widgetWithText(FilledButton, 'Salir'));
                await tester.pumpAndSettle();
                expect(find.text('K7Q2ZP'), findsNothing);
            }
        );

        testWidgets('El código copiado coincide con el mostrado', 
            (WidgetTester tester,) async {
                _useDesktopSize(tester);
                String? copiado;
                tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, 
                    (call) async {
                        if (call.method == 'Clipboard.setData') {
                            copiado = (call.arguments as Map)['text'] as String?;
                        }
                        return null;
                    },
                );
                addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
                await _login(tester);
                await tester.tap(find.text('Party'));
                await tester.pumpAndSettle();
                await tester.enterText(find.byType(TextField).first, 'Fiesta');
                await tester.tap(find.text('Crear Party'));
                await tester.pumpAndSettle();
                await tester.tap(find.byTooltip('Copiar código'));
                await tester.pump();
                expect(copiado, 'K7Q2ZP');
                expect(find.text('K7Q2ZP'), findsWidgets);
            }
        );

        testWidgets('Crear party sin nombre pide un nombre', 
            (WidgetTester tester,) async {
                _useDesktopSize(tester);
                var llamadas = 0;
                await tester.pumpWidget(MaterialApp(
                    home: Scaffold(
                        body: PartyScreen(
                            partyCode: null,
                            onCreate: (nombre, {clave}) async {
                                llamadas++;
                            },
                            onLeave: (_) {},
                        ),
                    ),
                ));
                await tester.tap(find.widgetWithText(FilledButton, 'Crear Party'));
                await tester.pumpAndSettle();
                expect(llamadas, 0);
                expect(find.text('Ponle un nombre a la party.'), findsOneWidget);
            }
        );

        testWidgets('Muestra el error del servidor al crear', 
            (WidgetTester tester,) async {
                _useDesktopSize(tester);
                await tester.pumpWidget(MaterialApp(
                    home: Scaffold(
                        body: PartyScreen(
                            partyCode: null,
                            onCreate: (nombre, {clave}) async => throw const ApiException(
                                codigo: 'YA_EN_OTRA_PARTY',
                                mensaje: 'Ya estás en otra party. Sal de ella para continuar.',
                                estadoHttp: 409,
                            ),
                            onLeave: (_) {},
                        ),
                    ),
                ));
                await tester.enterText(find.byType(TextField).first, 'Fiesta');
                await tester.tap(find.text('Crear Party'));
                await tester.pumpAndSettle();
                expect(
                    find.text('Ya estás en otra party. Sal de ella para continuar.'),
                    findsOneWidget,
                );
            }
        );

        testWidgets('Tras un fallo de red, el reintento reutiliza la clave', 
            (WidgetTester tester,) async {
                _useDesktopSize(tester);
                final claves = <String?>[];
                await tester.pumpWidget(MaterialApp(
                    home: Scaffold(
                        body: PartyScreen(
                            partyCode: null,
                            onCreate: (nombre, {clave}) async {
                                claves.add(clave);
                                if (claves.length == 1) {
                                    throw const ApiException(
                                        codigo: ApiException.sinConexion,
                                        mensaje: 'No se pudo conectar con el servidor.',
                                        idempotencyKey: 'clave-1',
                                    );
                                }
                            },
                            onLeave: (_) {},
                        ),
                    ),
                ));
                await tester.enterText(find.byType(TextField).first, 'Fiesta');
                await tester.tap(find.text('Crear Party'));
                await tester.pumpAndSettle();
                await tester.tap(find.text('Crear Party'));
                await tester.pumpAndSettle();
                expect(claves, [null, 'clave-1']);
            }
        );

        testWidgets('Rechaza códigos con formato inválido', 
            (WidgetTester tester,) async {
                _useDesktopSize(tester);
                await _login(tester);
                await tester.tap(find.text('Party'));
                await tester.pumpAndSettle();
                await tester.enterText(find.byType(TextField).last, 'AB-12');
                await tester.tap(find.text('Unirse a una Party'));
                await tester.pump();
                expect(
                    find.text('Ingresa un código válido de seis caracteres'),
                    findsOneWidget,
                );
            }
        );

        testWidgets('En teléfono usa navegación inferior sin desbordarse', 
            (WidgetTester tester,) async {
                tester.view.physicalSize = const Size(390, 844);
                tester.view.devicePixelRatio = 1.0;
                addTearDown(tester.view.reset);
                await _login(tester);
                expect(find.byType(NavigationBar), findsOneWidget);
                await tester.tap(find.text('Música'));
                await tester.pumpAndSettle();
                expect(find.text('Catálogo musical'), findsOneWidget);
            }
        );

        testWidgets('Sin party se agrega una canción del catálogo a la cola individual',
            (WidgetTester tester) async {
                _useDesktopSize(tester);
                await _login(tester);
                await tester.tap(find.text('Música'));
                await tester.pumpAndSettle();
                await tester.tap(find.byTooltip('Agregar a mi cola').first);
                await tester.pump(const Duration(seconds: 1));
                await tester.pump();
                expect(find.byIcon(Icons.check), findsOneWidget); // a check on the button instead of a notice
                expect(find.textContaining('Mi cola ('), findsOneWidget);
                expect(find.textContaining('Únete a una party'), findsNothing);
            }
        );

        testWidgets('Agregar canciones desde la cola abierta en Inicio lleva al catálogo',
            (WidgetTester tester) async {
                _useDesktopSize(tester);
                await _login(tester);
                await tester.tap(find.text('Tu cola'));
                await tester.pumpAndSettle();
                expect(find.text('Mi cola'), findsOneWidget);

                await tester.tap(find.text('Agregar canciones'));
                await tester.pumpAndSettle();
                expect(find.text('Catálogo musical'), findsOneWidget);
            }
        );

        testWidgets('El catálogo busca en el servidor por título o artista',
            (WidgetTester tester) async {
                _useDesktopSize(tester);
                await _login(tester);

                await tester.tap(find.text('Música'));
                await tester.pumpAndSettle();
                expect(find.text('6 resultados'), findsOneWidget);

                await tester.enterText(find.byType(TextField).first, 'cafetales');
                await tester.pump(const Duration(seconds: 1));
                await tester.pumpAndSettle();
                expect(find.text('2 resultados'), findsOneWidget);
                expect(find.text('Camino a Xalapa'), findsOneWidget);
                expect(find.text('Marea Alta'), findsNothing);
            }
        );

        testWidgets('Solo se ofrece la instrumental cuando existe',
            (WidgetTester tester) async {
                _useDesktopSize(tester);
                await _login(tester);
                await tester.tap(find.text('Música'));
                await tester.pumpAndSettle();
                // In the simulated catalog only songs 1 and 3 have an instrumental version.
                expect(find.widgetWithText(FilterChip, 'Instrumental'), findsNWidgets(2));
            }
        );
    });
}
