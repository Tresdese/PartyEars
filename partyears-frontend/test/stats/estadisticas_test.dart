import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:partyears_frontend/core/network/api_exception.dart';
import 'package:partyears_frontend/features/stats/data/estadisticas.dart';
import 'package:partyears_frontend/features/stats/presentation/estadisticas_screen.dart';

Map<String, dynamic> respuesta({int hoy = 2, int mes = 9}) => {
    'zona_horaria': 'America/Mexico_City',
    'hoy': {'canciones': hoy, 'minutos': 7},
    'mes': {'canciones': mes, 'minutos': 31},
    'por_dia': [
        for (var i = 0; i < 30; i++) {'fecha': DateTime(2026, 11, 11 + i).toIso8601String().substring(0, 10), 'canciones': i == 29 ? hoy : 0},
    ],
    'top_canciones': [
        {'recurso_audio_id': 'r1', 'titulo': 'Locos', 'artistas': ['León Larregui'], 'veces': 4},
        {'recurso_audio_id': 'r2', 'titulo': null, 'artistas': <String>[], 'veces': 1},
    ],
    'top_artistas': [{'nombre': 'León Larregui', 'veces': 4}],
};

Future<void> abrir(WidgetTester tester, Future<Estadisticas> Function() cargar) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: EstadisticasScreen(cargar: cargar)));
    await tester.pumpAndSettle();
}

void main() {
    test('lee la respuesta del contrato 5.4', () {
        final datos = Estadisticas.desdeJson(respuesta());
        expect(datos.hoy, (canciones: 2, minutos: 7));
        expect(datos.porDia, hasLength(30));
        expect(datos.porDia.last.fecha, DateTime(2026, 12, 10));
        expect(datos.topCanciones.last.titulo, isNull);
        expect(datos.sinEscuchas, isFalse);
    });

    testWidgets('P-09: cifras, actividad y lo más escuchado', (tester) async {
        await abrir(tester, () async => Estadisticas.desdeJson(respuesta()));
        expect(find.text('Canciones hoy'), findsOneWidget);
        expect(find.text('9'), findsOneWidget);
        expect(find.text('31'), findsOneWidget);
        expect(find.text('Locos'), findsOneWidget);
        expect(find.text('4 veces'), findsOneWidget);
        expect(find.text('Canción no disponible'), findsOneWidget);
        expect(find.text('León Larregui'), findsNWidgets(2));
        expect(find.byTooltip('10 dic: 2 canciones'), findsOneWidget);
        expect(find.text('11 nov'), findsOneWidget);
    });

    testWidgets('sin escuchas muestra el mensaje y no la gráfica', (tester) async {
        final vacia = respuesta(hoy: 0, mes: 0)..['top_canciones'] = <Object>[]..['top_artistas'] = <Object>[];
        await abrir(tester, () async => Estadisticas.desdeJson(vacia));
        expect(find.text('Todavía no hay canciones escuchadas en este periodo.'), findsOneWidget);
        expect(find.text('Últimos 30 días'), findsNothing);
    });

    testWidgets('un error ofrece reintentar y no muestra cifras', (tester) async {
        var intentos = 0;
        await abrir(tester, () async {
            if (intentos++ == 0) throw const ApiException(codigo: 'SERVICIO_NO_DISPONIBLE', mensaje: 'x');
            return Estadisticas.desdeJson(respuesta());
        });
        expect(find.text('No fue posible cargar tus estadísticas'), findsOneWidget);
        expect(find.text('Canciones hoy'), findsNothing);
        await tester.tap(find.text('Reintentar'));
        await tester.pumpAndSettle();
        expect(find.text('Canciones hoy'), findsOneWidget);
    });
}
