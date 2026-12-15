import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';
import 'api_config.dart';
import 'simulado.dart';
import 'token_store.dart';
import 'ws_client.dart';

class Red {
    Red._(this.api, this.config, this.simulado, this.automatico);

    // Real server by default: with the fake backend as default, the app looked like it worked
    // but kept accounts and songs only in memory. Tests ask for the fake one explicitly.
    static const _simuladoPorDefecto = bool.fromEnvironment('PARTYEARS_SIMULADO');
    static late Red instancia;

    /// El servidor desplegado visto desde su LAN o el VPN, y desde internet. Son el mismo
    /// backend: el router no devuelve hacia dentro su nombre público, por eso hay dos.
    static const servidorCasa = 'https://192.168.1.75:8443';
    static const servidorPublico = 'https://tresdesevpn.ddns.net:8443';

    /// Lo que guarda el selector de servidor para elegir entre los dos solo.
    static const modoAutomatico = 'auto';
    static const _claveAutomatico = 'partyears.servidor_automatico';

    /// Si un servidor responde. Reemplazable en las pruebas.
    static Future<bool> Function(String servidor) responde = _responde;

    /// Si el servidor contesta: lo muestran los indicadores de conexión de la app.
    final conectado = ValueNotifier<bool>(true);
    Timer? _reintento;

    final ApiClient api;
    final bool simulado;
    ApiConfig config;
    bool automatico;
    Future<void>? _detectando;

    /// Servidor actual como se escribe en la app: la IP de una PC de desarrollo (http, un
    /// puerto por servicio) o la dirección https del servidor desplegado (T-22).
    String get servidor {
        final base = Uri.parse(config.urlBase(Servicio.auth));
        return base.scheme == 'https' ? '${base.scheme}://${base.authority}' : base.host;
    }

    /// Lo elegido en el selector: [modoAutomatico] o un servidor fijo.
    String get eleccion => automatico ? modoAutomatico : servidor;

    /// The backend moves between machines (the professor picks whose PC runs it), so the host
    /// is chosen in the app and saved instead of fixed when compiling (PARTYEARS_HOST).
    Future<void> cambiarServidor(String servidor) async {
        automatico = servidor == modoAutomatico;
        await (await SharedPreferences.getInstance()).setBool(_claveAutomatico, automatico);
        if (automatico) {
            await redetectar();
        } else {
            await _usar(servidor);
        }
    }

    /// En modo automático vuelve a elegir entre casa y público: tras perder la red, prender o
    /// apagar el VPN o cambiar de wifi a datos. Una sola detección a la vez para todos.
    Future<void> redetectar() {
        if (!automatico) return Future.value();
        return _detectando ??= _detectar().whenComplete(() => _detectando = null);
    }

    Future<void> _detectar() async {
        // Public first: away from home it answers at once, while home's address would wait out
        // the whole timeout. At home the public one fails fast (no NAT loopback in the router).
        final elegido = await responde(servidorPublico) ? servidorPublico
            : await responde(servidorCasa) ? servidorCasa
            : null;
        _marcar(elegido != null);
        // Neither answers: no network at all, keep the current address instead of guessing.
        // A manual choice made while probing wins over the probe.
        if (elegido != null && automatico && elegido != servidor) await _usar(elegido);
    }

    void _marcar(bool hay) {
        if (conectado.value == hay) return;
        conectado.value = hay;
        _reintento?.cancel();
        // Offline nothing else would notice the network coming back until the user acts.
        if (!hay) _reintento = Timer.periodic(const Duration(seconds: 10), (_) => unawaited(_comprobar()));
    }

    Future<void> _comprobar() async {
        await redetectar();
        final base = config.urlBase(Servicio.auth);
        if (await responde(base.endsWith('/') ? base.substring(0, base.length - 1) : base)) _marcar(true);
    }

    Future<void> _usar(String servidor) async {
        config = ApiConfig.desdeTexto(servidor);
        final cliente = api;
        if (cliente is HttpApiClient) cliente.config = config;
        await config.guardar();
    }

    // Any answer over TLS counts, even a 404: the app trusts only its own CA there, so another
    // device that happens to have 192.168.1.75 on a different network fails the handshake.
    static Future<bool> _responde(String servidor) async {
        final cliente = HttpClient()..connectionTimeout = const Duration(milliseconds: 1500);
        try {
            final peticion = await cliente.getUrl(Uri.parse('$servidor/api/v1/auth/'));
            final respuesta = await peticion.close().timeout(const Duration(milliseconds: 1500));
            await respuesta.drain<void>();
            return true;
        } catch (_) {
            return false;
        } finally {
            cliente.close(force: true);
        }
    }

    static Future<void> iniciar({bool simulado = _simuladoPorDefecto}) async {
        final config = await ApiConfig.cargar();
        bool? decidido;
        try {
            decidido = (await SharedPreferences.getInstance()).getBool(_claveAutomatico);
        } catch (_) {}
        final ApiClient api = simulado ? MockApiClient() : HttpApiClient(config: config, tokens: TokenStoreSeguro());
        final red = instancia = Red._(api, config, simulado, false);
        // Nobody chose yet (a new install, or one saved before this option existed): automatic
        // when it points at the deployed server. A dev PC or a typed address stays as it is.
        red.automatico = decidido ?? (red.servidor == servidorPublico || red.servidor == servidorCasa);
        if (api is HttpApiClient) {
            api.alFallarRed = () {
                red._marcar(false);
                unawaited(red.redetectar());
            };
            api.alResponder = () => red._marcar(true);
        }
        // Before the first request instead of after it fails: up to 1.5 s more on startup away
        // from home, instead of a first error every time.
        await red.redetectar();
    }

    WsClient crearWs(Servicio servicio, String recursoId) {
        if (simulado) return WsSimulado();

        // The current address on every reconnect instead of the one at creation, so a party
        // survives switching between home, the VPN and the internet.
        return WsClientReal(api: api, config: () => config, servicio: servicio, recursoId: recursoId,
                            usaLatido: servicio == Servicio.party, antesDeReintentar: redetectar);
    }
}
