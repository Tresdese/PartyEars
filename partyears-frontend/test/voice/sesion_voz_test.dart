import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:partyears_frontend/core/network/api_client.dart';
import 'package:partyears_frontend/core/network/api_exception.dart';
import 'package:partyears_frontend/core/network/ws_client.dart';
import 'package:partyears_frontend/features/voice/data/voz_service.dart';
import 'package:partyears_frontend/features/voice/par_voz.dart';
import 'package:partyears_frontend/features/voice/sesion_voz.dart';

class _Ws implements WsClient {
    final _eventos = StreamController<WsEvento>.broadcast();
    final _cierres = StreamController<WsMotivoCierre>.broadcast();
    final enviados = <Map<String, dynamic>>[];
    bool cerrado = false;

    void emitir(String tipo, [Map<String, dynamic> datos = const {}]) => _eventos.add(WsEvento(tipo: tipo, datos: datos));
    void cerrarCon(WsMotivoCierre motivo) => _cierres.add(motivo);

    @override
    Stream<WsEstado> get estado => const Stream.empty();
    @override
    WsEstado get estadoActual => WsEstado.conectado;
    @override
    Stream<WsEvento> get eventos => _eventos.stream;
    @override
    Stream<WsMotivoCierre> get cierres => _cierres.stream;
    @override
    Future<void> conectar() async => Timer.run(() => emitir('autenticado'));
    @override
    bool enviar(String tipo, [Map<String, dynamic>? datos]) {
        enviados.add({'tipo': tipo, ...?datos});
        return true;
    }
    @override
    Future<void> cerrar() async => cerrado = true;
}

class _Servicio extends VozService {
    _Servicio() : super(_SinApi());

    CanalVoz canal = const CanalVoz(participantes: {}, restricciones: []);
    Object? errorEntrar;
    Object? errorPublicar;
    final llamadas = <String>[];

    @override
    Future<CanalVoz> entrar(String partyId) async {
        llamadas.add('entrar');
        if (errorEntrar != null) throw errorEntrar!;
        return canal;
    }
    @override
    Future<void> salir(String partyId) async => llamadas.add('salir');
    @override
    Future<void> publicar(String partyId, bool publicando) async {
        if (errorPublicar != null) throw errorPublicar!;
        llamadas.add('publicar $publicando');
    }
    @override
    Future<RestriccionVoz> restringir(String partyId, String usuarioId, String tipo) async {
        llamadas.add('restringir $usuarioId $tipo');
        return RestriccionVoz(id: 'r1', usuarioId: usuarioId, tipo: tipo);
    }
    @override
    Future<void> quitarRestriccion(String partyId, String restriccionId) async => llamadas.add('quitar $restriccionId');
}

class _SinApi implements ApiClient {
    @override
    dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _Microfono implements Microfono {
    _Microfono({this.permitido = true});

    final bool permitido;
    bool activo = false;

    @override
    Future<bool> abrir() async => permitido;
    @override
    Future<void> cerrar() async {}
}

class _Par implements ParVoz {
    final hechos = <String>[];
    bool escuchando = true;
    bool cerrado = false;
    void Function(bool)? alCambiar;

    @override
    set alCandidato(void Function(Map<String, dynamic>) funcion) {}
    @override
    set alCambiarConexion(void Function(bool) funcion) => alCambiar = funcion;
    @override
    Future<Map<String, dynamic>> crearOferta() async {
        hechos.add('oferta');
        return {'type': 'offer', 'sdp': 'o'};
    }
    @override
    Future<Map<String, dynamic>> responder(Map<String, dynamic> oferta) async {
        hechos.add('responder ${oferta['sdp']}');
        return {'type': 'answer', 'sdp': 'r'};
    }
    @override
    Future<void> aplicarRespuesta(Map<String, dynamic> respuesta) async => hechos.add('respuesta ${respuesta['sdp']}');
    @override
    Future<void> agregarCandidato(Map<String, dynamic> candidato) async => hechos.add('candidato');
    @override
    set escuchar(bool escuchar) => escuchando = escuchar;
    @override
    Future<void> cerrar() async => cerrado = true;
}

void main() {
    late _Ws ws;
    late _Servicio servicio;
    late _Microfono microfono;
    late List<_Par> pares;
    late SesionVoz voz;

    SesionVoz crear({bool permitido = true}) {
        microfono = _Microfono(permitido: permitido);
        return SesionVoz(partyId: 'p1', usuarioId: 'yo', servicio: servicio, crearWs: () => ws = _Ws(), microfono: microfono,
                         crearPar: () async => (pares..add(_Par())).last);
    }

    Future<void> procesar() => Future<void>.delayed(const Duration(milliseconds: 20));

    setUp(() {
        servicio = _Servicio();
        pares = [];
        voz = crear();
    });

    test('quien entra ofrece a los que ya estaban y responde a quien llega después (contrato 6.1)', () async {
        servicio.canal = const CanalVoz(participantes: {'yo': false, 'ana': true}, restricciones: []);
        await voz.entrar();
        await procesar();
        expect(voz.dentro, isTrue);
        expect(voz.participantes, {'ana': true});
        expect(ws.enviados.single, {'tipo': 'voz.senal', 'para': 'ana', 'sdp': {'type': 'offer', 'sdp': 'o'}});

        ws.emitir('voz.senal', {'de': 'ana', 'sdp': {'type': 'answer', 'sdp': 'a'}});
        ws.emitir('voz.ingreso', {'usuario_id': 'beto'});
        ws.emitir('voz.senal', {'de': 'beto', 'sdp': {'type': 'offer', 'sdp': 'b'}});
        await procesar();
        expect(pares[0].hechos, ['oferta', 'respuesta a']);
        expect(pares[1].hechos, ['responder b']);
        expect(ws.enviados.last['para'], 'beto');
        expect(voz.participantes.keys, ['ana', 'beto']);
    });

    test('una conexión fallida se marca, se desmarca al conectar y se olvida al salir esa persona', () async {
        servicio.canal = const CanalVoz(participantes: {'yo': false, 'ana': true}, restricciones: []);
        await voz.entrar();
        await procesar();
        pares.single.alCambiar!(true);
        expect(voz.sinConexion, {'ana'});
        pares.single.alCambiar!(false);
        expect(voz.sinConexion, isEmpty);
        pares.single.alCambiar!(true);
        ws.emitir('voz.salida', {'usuario_id': 'ana'});
        await procesar();
        expect(voz.sinConexion, isEmpty);
        // A late callback from the closed connection is ignored.
        pares.single.alCambiar!(true);
        expect(voz.sinConexion, isEmpty);
    });

    test('al salir alguien se cierra su conexión', () async {
        servicio.canal = const CanalVoz(participantes: {'ana': false}, restricciones: []);
        await voz.entrar();
        await procesar();
        ws.emitir('voz.salida', {'usuario_id': 'ana'});
        await procesar();
        expect(pares.single.cerrado, isTrue);
        expect(voz.participantes, isEmpty);
    });

    test('el silencio de otro deja de reproducirlo; el bloqueo cierra su conexión (RF-29)', () async {
        servicio.canal = const CanalVoz(participantes: {'ana': true}, restricciones: []);
        await voz.entrar();
        await procesar();
        ws.emitir('voz.restriccion', {'restriccion_id': 'r1', 'usuario_id': 'ana', 'tipo': 'silencio', 'activa': true});
        await procesar();
        expect(pares.single.escuchando, isFalse);
        ws.emitir('voz.restriccion', {'restriccion_id': 'r1', 'usuario_id': 'ana', 'tipo': 'silencio', 'activa': false});
        await procesar();
        expect(pares.single.escuchando, isTrue);
        ws.emitir('voz.restriccion', {'restriccion_id': 'r2', 'usuario_id': 'ana', 'tipo': 'bloqueo', 'activa': true});
        await procesar();
        expect(pares.single.cerrado, isTrue);
    });

    test('el micrófono se anuncia antes de abrirse y se apaga si me silencian', () async {
        await voz.entrar();
        await procesar();
        await voz.cambiarMicrofono(true);
        expect(servicio.llamadas.last, 'publicar true');
        expect(microfono.activo, isTrue);
        ws.emitir('voz.restriccion', {'restriccion_id': 'r1', 'usuario_id': 'yo', 'tipo': 'silencio', 'activa': true});
        await procesar();
        expect(microfono.activo, isFalse);
        expect(voz.publicando, isFalse);
        expect(voz.estoySilenciado, isTrue);
    });

    test('sin permiso de micrófono puede escuchar pero no publicar (T-58)', () async {
        voz = crear(permitido: false);
        await voz.entrar();
        await procesar();
        expect(voz.dentro, isTrue);
        await voz.cambiarMicrofono(true);
        expect(servicio.llamadas, isNot(contains('publicar true')));
        expect(voz.aviso, contains('micrófono'));
    });

    test('bloqueado no entra y lo dice', () async {
        servicio.errorEntrar = const ApiException(codigo: 'VOZ_BLOQUEADA', mensaje: 'x');
        await voz.entrar();
        await procesar();
        expect(voz.estado, EstadoVoz.fuera);
        expect(voz.aviso, 'El anfitrión te bloqueó en la sala de voz');
        expect(ws.cerrado, isTrue);
    });

    test('si el servidor me saca de la voz, cierra todo y puede volver a entrar con otro WebSocket', () async {
        servicio.canal = const CanalVoz(participantes: {'ana': false}, restricciones: []);
        await voz.entrar();
        await procesar();
        final primero = ws;
        primero.cerrarCon(WsMotivoCierre.sinAcceso);
        await procesar();
        expect(voz.estado, EstadoVoz.fuera);
        expect(pares.single.cerrado, isTrue);
        expect(primero.cerrado, isTrue);

        await voz.entrar();
        await procesar();
        expect(identical(ws, primero), isFalse);
        expect(voz.dentro, isTrue);
    });

    test('salir avisa al servidor y cierra el WebSocket', () async {
        await voz.entrar();
        await procesar();
        await voz.salir();
        expect(servicio.llamadas.last, 'salir');
        expect(ws.cerrado, isTrue);
        expect(voz.estado, EstadoVoz.fuera);
    });
}
