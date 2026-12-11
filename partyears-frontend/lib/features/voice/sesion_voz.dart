import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/network/api_config.dart';
import '../../core/network/api_exception.dart';
import '../../core/network/red.dart';
import '../../core/network/ws_client.dart';
import 'data/voz_service.dart';
import 'par_voz.dart';

enum EstadoVoz { fuera, entrando, dentro }

/// El canal de voz de una party (T-58, P-05B, contrato 6.1): una conexión WebRTC con cada
/// participante; el servidor solo reenvía la señalización y avisa quién entra, sale o se restringe.
class SesionVoz extends ChangeNotifier {
    SesionVoz({
        required this.partyId,
        required this.usuarioId,
        required this.servicio,
        required this.crearWs,
        required this.microfono,
        required this.crearPar,
    });

    static SesionVoz Function(String partyId, String? usuarioId) fabrica = (partyId, usuarioId) {
        final red = Red.instancia;
        final microfono = MicrofonoWebRtc();
        return SesionVoz(
            partyId: partyId,
            usuarioId: usuarioId,
            servicio: VozService(red.api),
            crearWs: () => red.crearWs(Servicio.streaming, partyId),
            microfono: microfono,
            crearPar: () => ParWebRtc.crear(microfono),
        );
    };

    final String partyId;
    final String? usuarioId;
    final VozService servicio;
    /// A new socket on every entry: a closed WsClient cannot be opened again.
    final WsClient Function() crearWs;
    WsClient? _ws;
    final Microfono microfono;
    final Future<ParVoz> Function() crearPar;

    EstadoVoz estado = EstadoVoz.fuera;
    bool microfonoDisponible = true;
    bool publicando = false;
    String? aviso;

    /// usuario_id -> publicando, sin incluirme.
    final participantes = <String, bool>{};
    final restricciones = <RestriccionVoz>[];
    /// Personas con las que no se pudo conectar el audio: siguen en la sala, pero no se oyen.
    final sinConexion = <String>{};
    final _pares = <String, ParVoz>{};
    final _suscripciones = <StreamSubscription<Object?>>[];
    bool _cerrada = false;

    bool get dentro => estado == EstadoVoz.dentro;
    RestriccionVoz? restriccionDe(String usuarioId, String tipo) {
        for (final r in restricciones) {
            if (r.usuarioId == usuarioId && r.tipo == tipo) return r;
        }
        return null;
    }

    bool get estoySilenciado => usuarioId != null && restriccionDe(usuarioId!, 'silencio') != null;

    Future<void> entrar() async {
        if (estado != EstadoVoz.fuera || _cerrada) return;
        _cambiar(() {
            estado = EstadoVoz.entrando;
            aviso = null;
        });
        microfonoDisponible = await microfono.abrir();
        final ws = _ws = crearWs();
        _suscripciones
            ..add(ws.eventos.listen((e) => unawaited(_alEvento(e))))
            ..add(ws.cierres.listen(_alCerrarWs));
        // The channel is entered once the socket is authenticated (contract 6.1 step 1).
        await ws.conectar();
    }

    Future<void> _unirse() async {
        await _cerrarPares();
        try {
            final canal = await servicio.entrar(partyId);
            _cambiar(() {
                estado = EstadoVoz.dentro;
                participantes
                    ..clear()
                    ..addAll(canal.participantes)
                    ..remove(usuarioId);
                restricciones
                    ..clear()
                    ..addAll(canal.restricciones);
                publicando = false;
            });
            // Whoever enters offers to those already inside; they only answer, so offers never cross.
            for (final otro in participantes.keys.toList()) {
                final par = await _par(otro);
                _enviar({'para': otro, 'sdp': await par.crearOferta()});
            }
        } on ApiException catch (e) {
            await _quedarFuera(switch (e.codigo) {
                'VOZ_BLOQUEADA' => 'El anfitrión te bloqueó en la sala de voz',
                'NO_ES_MIEMBRO' || 'PARTY_FINALIZADA' => 'Ya no estás en esta party',
                _ => 'No fue posible entrar a la sala de voz',
            });
        }
    }

    void _enviar(Map<String, dynamic> senal) => _ws?.enviar('voz.senal', senal);

    Future<ParVoz> _par(String otro) async {
        final existente = _pares[otro];
        if (existente != null) return existente;
        final par = await crearPar();
        par.alCandidato = (c) => _enviar({'para': otro, 'candidato': c});
        par.escuchar = restriccionDe(otro, 'silencio') == null;
        par.alCambiarConexion = (fallida) {
            // A late callback from a connection already closed must not mark its replacement.
            if (_pares[otro] != par) return;
            _cambiar(() => fallida ? sinConexion.add(otro) : sinConexion.remove(otro));
        };
        _pares[otro] = par;
        return par;
    }

    Future<void> _alEvento(WsEvento evento) async {
        final datos = evento.datos;
        final quien = datos['usuario_id'] as String?;
        switch (evento.tipo) {
            case 'autenticado':
                // Also after a reconnection: a dropped voice socket means this person already left (6.1 step 5).
                await _unirse();
            case 'voz.ingreso':
                if (quien != null && quien != usuarioId) _cambiar(() => participantes[quien] = false);
            case 'voz.salida':
                if (quien == usuarioId) {
                    await _quedarFuera(null);
                } else if (quien != null) {
                    await _quitarPar(quien);
                    _cambiar(() => participantes.remove(quien));
                }
            case 'voz.publicando':
                if (quien == usuarioId) {
                    _cambiar(() => publicando = datos['publicando'] == true);
                    if (!publicando) microfono.activo = false;
                } else if (quien != null && participantes.containsKey(quien)) {
                    _cambiar(() => participantes[quien] = datos['publicando'] == true);
                }
            case 'voz.restriccion':
                await _aplicarRestriccion(datos);
            case 'voz.senal':
                await _alSenal(datos);
        }
    }

    // Contract 6.1: the server cannot touch the audio, so each client applies restrictions.
    Future<void> _aplicarRestriccion(Map<String, dynamic> datos) async {
        final restriccion = RestriccionVoz(id: datos['restriccion_id'] as String, usuarioId: datos['usuario_id'] as String,
                                           tipo: datos['tipo'] as String);
        final activa = datos['activa'] == true;
        _cambiar(() {
            restricciones.removeWhere((r) => r.id == restriccion.id);
            if (activa) restricciones.add(restriccion);
        });
        final quien = restriccion.usuarioId;
        if (quien == usuarioId) {
            if (activa && restriccion.tipo == 'silencio') {
                microfono.activo = false;
                _cambiar(() => publicando = false);
            }
            if (activa && restriccion.tipo == 'bloqueo') await _quedarFuera('El anfitrión te bloqueó en la sala de voz');
            return;
        }
        if (restriccion.tipo == 'silencio') {
            _pares[quien]?.escuchar = !activa;
        } else if (activa) {
            await _quitarPar(quien);
            _cambiar(() => participantes.remove(quien));
        }
    }

    Future<void> _alSenal(Map<String, dynamic> datos) async {
        final de = datos['de'] as String?;
        if (de == null || !dentro) return;
        final sdp = datos['sdp'];
        final candidato = datos['candidato'];
        try {
            if (sdp is Map && sdp['type'] == 'offer') {
                final par = await _par(de);
                _enviar({'para': de, 'sdp': await par.responder(Map<String, dynamic>.from(sdp))});
            } else if (sdp is Map && sdp['type'] == 'answer') {
                await _pares[de]?.aplicarRespuesta(Map<String, dynamic>.from(sdp));
            } else if (candidato is Map) {
                await _pares[de]?.agregarCandidato(Map<String, dynamic>.from(candidato));
            }
        } catch (e) {
            // One broken connection must not take the whole channel down; that person is just not heard.
            debugPrint('voz: señal de $de rechazada: $e');
        }
    }

    /// Enciende o apaga el micrófono para todos (RF-28).
    Future<void> cambiarMicrofono(bool encender) async {
        if (!dentro) return;
        if (encender && !microfonoDisponible) {
            _cambiar(() => aviso = 'Permite el acceso al micrófono para hablar en la sala de voz');
            return;
        }
        if (!encender) microfono.activo = false;
        try {
            // Announced before sending audio (contract 6.1 step 3).
            await servicio.publicar(partyId, encender);
            if (encender) microfono.activo = true;
            _cambiar(() {
                publicando = encender;
                aviso = null;
            });
        } on ApiException catch (e) {
            _cambiar(() => aviso = switch (e.codigo) {
                'VOZ_SILENCIADA' => 'El anfitrión te silenció',
                'FUERA_DEL_CANAL' => 'Ya no estás en la sala de voz',
                _ => 'No fue posible cambiar el micrófono',
            });
        }
    }

    /// Solo el anfitrión (RF-29): silencio o bloqueo. Devuelve el mensaje para mostrar.
    Future<String> restringir(String otro, String tipo, {required bool activar}) async {
        try {
            if (activar) {
                await servicio.restringir(partyId, otro, tipo);
            } else {
                final r = restriccionDe(otro, tipo);
                if (r != null) await servicio.quitarRestriccion(partyId, r.id);
            }
            return switch ((tipo, activar)) {
                ('silencio', true) => 'Participante silenciado',
                ('silencio', false) => 'Ya puede volver a hablar',
                ('bloqueo', true) => 'Participante bloqueado en la sala de voz',
                _ => 'Ya puede volver a entrar a la sala de voz',
            };
        } on ApiException catch (e) {
            return switch (e.codigo) {
                'NO_ES_ANFITRION' => 'Solo el anfitrión puede restringir la voz',
                'NO_ENCONTRADO' => 'Esa persona ya no está en la party',
                _ => 'No fue posible aplicar el cambio',
            };
        }
    }

    Future<void> salir() async {
        if (estado == EstadoVoz.fuera) return;
        try {
            await servicio.salir(partyId);
        } on ApiException {
            // Closing the socket below also takes this person out of the channel (contract 6.1).
        }
        await _quedarFuera(null);
    }

    void _alCerrarWs(WsMotivoCierre motivo) {
        unawaited(_quedarFuera(motivo == WsMotivoCierre.sinAcceso && estado != EstadoVoz.fuera ? 'Saliste de la sala de voz' : null));
    }

    Future<void> _quedarFuera(String? motivo) async {
        await _cerrarPares();
        microfono.activo = false;
        final ws = _ws;
        _ws = null;
        for (final s in _suscripciones) {
            await s.cancel();
        }
        _suscripciones.clear();
        await ws?.cerrar();
        _cambiar(() {
            estado = EstadoVoz.fuera;
            publicando = false;
            participantes.clear();
            if (motivo != null) aviso = motivo;
        });
    }

    Future<void> _quitarPar(String otro) async {
        sinConexion.remove(otro);
        await _pares.remove(otro)?.cerrar();
    }

    Future<void> _cerrarPares() async {
        final pares = _pares.values.toList();
        _pares.clear();
        sinConexion.clear();
        for (final par in pares) {
            await par.cerrar();
        }
    }

    void _cambiar(void Function() cambio) {
        if (_cerrada) return;
        cambio();
        notifyListeners();
    }

    Future<void> cerrar() async {
        if (_cerrada) return;
        await salir();
        _cerrada = true;
        await microfono.cerrar();
    }

    @override
    void dispose() {
        unawaited(cerrar());
        super.dispose();
    }
}
