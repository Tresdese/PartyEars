import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/network/api_exception.dart';
import 'data/amigos_service.dart';

/// Estado de amigos e invitaciones, consultado cada [periodo] mientras la app está abierta.
///
/// shortcut: polling instead of push; a new invitation shows up within 15 s. Move it to a
/// WebSocket or push notifications if that delay matters.
class AmigosControlador extends ChangeNotifier {
    AmigosControlador(this.servicio, {this.periodo = const Duration(seconds: 15)});

    final AmigosService servicio;
    final Duration periodo;

    ListaAmigos lista = const ListaAmigos();
    List<InvitacionParty> invitaciones = const [];
    /// Invitaciones que llegaron en la última consulta y que todavía no se habían visto.
    final _nuevas = StreamController<InvitacionParty>.broadcast();
    Stream<InvitacionParty> get nuevas => _nuevas.stream;

    Timer? _timer;
    bool _primera = true;
    bool _cerrado = false;

    /// Para el contador: lo que espera una respuesta de esta persona.
    int get pendientes => lista.recibidas.length + invitaciones.length;

    void iniciar() {
        unawaited(refrescar());
        _timer ??= Timer.periodic(periodo, (_) => unawaited(refrescar()));
    }

    Future<void> refrescar() async {
        try {
            final nuevaLista = await servicio.listar();
            final nuevasInvitaciones = await servicio.invitaciones();
            if (_cerrado) return;
            final vistas = {for (final i in invitaciones) i.id};
            // The first load is not news: those invitations were already waiting.
            if (!_primera) {
                for (final i in nuevasInvitaciones.where((i) => !vistas.contains(i.id))) {
                    _nuevas.add(i);
                }
            }
            _primera = false;
            lista = nuevaLista;
            invitaciones = nuevasInvitaciones;
            notifyListeners();
        } on ApiException {
            // Offline or the server is down: keep what was shown and try again on the next tick.
        }
    }

    /// Devuelve el mensaje de error, o null si salió bien.
    Future<String?> _hacer(Future<void> Function() accion) async {
        try {
            await accion();
        } on ApiException catch (e) {
            return e.mensaje;
        }
        await refrescar();
        return null;
    }

    Future<String?> solicitar(String nombre) => _hacer(() => servicio.solicitar(nombre));
    Future<String?> aceptar(Amigo a) => _hacer(() => servicio.aceptar(a.amistadId));
    Future<String?> eliminar(Amigo a) => _hacer(() => servicio.eliminar(a.amistadId));
    Future<String?> descartar(InvitacionParty i) => _hacer(() => servicio.descartar(i.id));

    @override
    void dispose() {
        _cerrado = true;
        _timer?.cancel();
        unawaited(_nuevas.close());
        super.dispose();
    }
}
