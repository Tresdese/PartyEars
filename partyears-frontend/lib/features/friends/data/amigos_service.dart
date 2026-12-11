import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';
import '../../../core/network/red.dart';

class Amigo {
    const Amigo({required this.amistadId, required this.usuarioId, required this.nombre});

    factory Amigo.desdeJson(Map<String, dynamic> json) {
        final usuario = json['usuario'] as Map<String, dynamic>;
        return Amigo(amistadId: json['amistad_id'] as String, usuarioId: usuario['id'] as String,
                     nombre: usuario['nombre_usuario'] as String);
    }

    final String amistadId;
    final String usuarioId;
    final String nombre;
}

class ListaAmigos {
    const ListaAmigos({this.amigos = const [], this.recibidas = const [], this.enviadas = const []});

    factory ListaAmigos.desdeJson(Map<String, dynamic> json) {
        List<Amigo> lista(String clave) =>
            [for (final e in (json[clave] as List? ?? const [])) Amigo.desdeJson(e as Map<String, dynamic>)];
        return ListaAmigos(amigos: lista('amigos'), recibidas: lista('recibidas'), enviadas: lista('enviadas'));
    }

    final List<Amigo> amigos;
    final List<Amigo> recibidas;
    final List<Amigo> enviadas;
}

class InvitacionParty {
    const InvitacionParty({required this.id, required this.de, required this.codigo, required this.nombreParty});

    factory InvitacionParty.desdeJson(Map<String, dynamic> json) => InvitacionParty(
        id: json['id'] as String,
        de: (json['de'] as Map<String, dynamic>)['nombre_usuario'] as String,
        codigo: json['codigo'] as String,
        nombreParty: json['nombre_party'] as String,
    );

    final String id;
    final String de;
    final String codigo;
    final String nombreParty;
}

/// Amigos e invitaciones a parties (auth, /amigos y /invitaciones).
class AmigosService {
    AmigosService(this._api);

    static AmigosService Function() fabrica = () => AmigosService(Red.instancia.api);

    final ApiClient _api;

    Future<ListaAmigos> listar() async =>
        ListaAmigos.desdeJson(await _api.get(Servicio.auth, '/amigos') as Map<String, dynamic>);

    Future<void> solicitar(String nombreUsuario) =>
        _api.post(Servicio.auth, '/amigos', cuerpo: {'nombre_usuario': nombreUsuario.trim()});

    Future<void> aceptar(String amistadId) => _api.post(Servicio.auth, '/amigos/$amistadId/aceptar');

    /// Rechaza, cancela o elimina: el servidor no distingue.
    Future<void> eliminar(String amistadId) => _api.delete(Servicio.auth, '/amigos/$amistadId');

    Future<List<InvitacionParty>> invitaciones() async {
        final respuesta = await _api.get(Servicio.auth, '/invitaciones') as Map<String, dynamic>;
        return [for (final e in respuesta['resultados'] as List) InvitacionParty.desdeJson(e as Map<String, dynamic>)];
    }

    Future<void> invitar({required String usuarioId, required String partyId, required String codigo,
                          required String nombreParty}) =>
        _api.post(Servicio.auth, '/invitaciones',
                  cuerpo: {'para': usuarioId, 'party_id': partyId, 'codigo': codigo, 'nombre_party': nombreParty});

    Future<void> descartar(String invitacionId) => _api.delete(Servicio.auth, '/invitaciones/$invitacionId');
}
