import 'package:flutter_test/flutter_test.dart';
import 'package:partyears_frontend/core/network/api_client.dart';
import 'package:partyears_frontend/core/network/api_exception.dart';
import 'package:partyears_frontend/features/friends/amigos_controlador.dart';
import 'package:partyears_frontend/features/friends/data/amigos_service.dart';

class _SinApi implements ApiClient {
    @override
    dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _Servicio extends AmigosService {
    _Servicio() : super(_SinApi());

    ListaAmigos lista = const ListaAmigos();
    List<InvitacionParty> pendientes = [];
    ApiException? error;
    final solicitados = <String>[];

    @override
    Future<ListaAmigos> listar() async {
        if (error != null) throw error!;
        return lista;
    }

    @override
    Future<List<InvitacionParty>> invitaciones() async => pendientes;

    @override
    Future<void> solicitar(String nombreUsuario) async {
        if (error != null) throw error!;
        solicitados.add(nombreUsuario);
    }
}

InvitacionParty _invitacion(String id) => InvitacionParty(id: id, de: 'ana', codigo: 'K7Q2ZP', nombreParty: 'Viernes');

void main() {
    late _Servicio servicio;
    late AmigosControlador controlador;

    setUp(() {
        servicio = _Servicio();
        controlador = AmigosControlador(servicio);
    });

    tearDown(() => controlador.dispose());

    test('solo avisa de invitaciones que llegan después de la primera carga', () async {
        final avisadas = <String>[];
        controlador.nuevas.listen((i) => avisadas.add(i.id));
        servicio.pendientes = [_invitacion('vieja')];
        await controlador.refrescar();
        servicio.pendientes = [_invitacion('nueva'), _invitacion('vieja')];
        await controlador.refrescar();
        await Future<void>.delayed(Duration.zero);
        expect(avisadas, ['nueva']);
    });

    test('cuenta solicitudes recibidas e invitaciones como pendientes', () async {
        servicio.lista = const ListaAmigos(recibidas: [Amigo(amistadId: 'a1', usuarioId: 'u1', nombre: 'beto')]);
        servicio.pendientes = [_invitacion('i1')];
        await controlador.refrescar();
        expect(controlador.pendientes, 2);
    });

    test('sin red conserva lo que ya mostraba', () async {
        servicio.lista = const ListaAmigos(amigos: [Amigo(amistadId: 'a1', usuarioId: 'u1', nombre: 'beto')]);
        await controlador.refrescar();
        servicio.error = const ApiException(codigo: 'SIN_CONEXION', mensaje: 'Sin conexión');
        await controlador.refrescar();
        expect(controlador.lista.amigos.single.nombre, 'beto');
    });

    test('devuelve el mensaje del servidor si la solicitud falla', () async {
        expect(await controlador.solicitar('beto'), isNull);
        expect(servicio.solicitados, ['beto']);
        servicio.error = const ApiException(codigo: 'NO_ENCONTRADO', mensaje: 'No existe un usuario con ese nombre.');
        expect(await controlador.solicitar('nadie'), 'No existe un usuario con ese nombre.');
    });
}
