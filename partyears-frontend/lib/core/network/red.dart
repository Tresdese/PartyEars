import 'api_client.dart';
import 'api_config.dart';
import 'simulado.dart';
import 'token_store.dart';
import 'ws_client.dart';

class Red {
    Red._(this.api, this.config, this.simulado);

    // Real server by default: with the fake backend as default, the app looked like it worked
    // but kept accounts and songs only in memory. Tests ask for the fake one explicitly.
    static const _simuladoPorDefecto = bool.fromEnvironment('PARTYEARS_SIMULADO');
    static late Red instancia;

    final ApiClient api;
    final bool simulado;
    ApiConfig config;

    /// Servidor actual como se escribe en la app: la IP de una PC de desarrollo (http, un
    /// puerto por servicio) o la dirección https del servidor desplegado (T-22).
    String get servidor {
        final base = Uri.parse(config.urlBase(Servicio.auth));
        return base.scheme == 'https' ? '${base.scheme}://${base.authority}' : base.host;
    }

    /// The backend moves between machines (the professor picks whose PC runs it), so the host
    /// is chosen in the app and saved instead of fixed when compiling (PARTYEARS_HOST).
    Future<void> cambiarServidor(String servidor) async {
        final texto = servidor.trim();
        // https: one address for every service behind the proxy; otherwise a dev PC.
        config = texto.startsWith('https://')
            ? ApiConfig.desdeHost(texto.substring('https://'.length), seguro: true)
            : ApiConfig.desdeHost(texto);
        final cliente = api;
        if (cliente is HttpApiClient) cliente.config = config;
        await config.guardar();
    }

    static Future<void> iniciar({bool simulado = _simuladoPorDefecto}) async {
        final config = await ApiConfig.cargar();
        final ApiClient api = simulado ? MockApiClient() : HttpApiClient(config: config, tokens: TokenStoreSeguro());
        instancia = Red._(api, config, simulado);
    }

    WsClient crearWs(Servicio servicio, String recursoId) {
        if (simulado) return WsSimulado();
        
        return WsClientReal(api: api, config: config, servicio: servicio, recursoId: recursoId, usaLatido: servicio == Servicio.party,);
    }
}