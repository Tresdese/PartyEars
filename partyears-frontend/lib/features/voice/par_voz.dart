import 'dart:async';

import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../../core/network/red.dart';

/// El micrófono de este dispositivo. Se abre al entrar al canal y queda apagado hasta publicar.
abstract class Microfono {
    /// false si no hay permiso o no hay micrófono: se puede escuchar, pero no hablar.
    Future<bool> abrir();
    set activo(bool activo);
    Future<void> cerrar();
}

/// La conexión de audio con otra persona del canal (contrato 6.1).
abstract class ParVoz {
    /// Candidatos ICE de este lado, para mandarlos en voz.senal.
    set alCandidato(void Function(Map<String, dynamic> candidato) funcion);

    /// true si la conexión falló (sin TURN, algunas redes no se alcanzan); false si conectó.
    set alCambiarConexion(void Function(bool fallida) funcion);

    Future<Map<String, dynamic>> crearOferta();
    Future<Map<String, dynamic>> responder(Map<String, dynamic> oferta);
    Future<void> aplicarRespuesta(Map<String, dynamic> respuesta);
    Future<void> agregarCandidato(Map<String, dynamic> candidato);

    /// false deja de reproducir el audio de esa persona (silencio impuesto por el anfitrión).
    set escuchar(bool escuchar);
    Future<void> cerrar();
}

class MicrofonoWebRtc implements Microfono {
    MediaStream? flujo;

    @override
    Future<bool> abrir() async {
        try {
            // Asks for the permission on Android the first time.
            flujo = await navigator.mediaDevices.getUserMedia({'audio': true, 'video': false});
            activo = false;
            return true;
        } catch (_) {
            // Denied or no device: listening still works (T-58: denying the mic only stops publishing).
            return false;
        }
    }

    @override
    set activo(bool activo) {
        for (final pista in flujo?.getAudioTracks() ?? const <MediaStreamTrack>[]) {
            pista.enabled = activo;
        }
    }

    @override
    Future<void> cerrar() async {
        for (final pista in flujo?.getTracks() ?? const <MediaStreamTrack>[]) {
            await pista.stop();
        }
        await flujo?.dispose();
        flujo = null;
    }
}

class ParWebRtc implements ParVoz {
    ParWebRtc._(this._conexion);

    static const _turnUsuario = String.fromEnvironment('PARTYEARS_TURN_USUARIO', defaultValue: 'partyears');
    static const _turnClave = String.fromEnvironment('PARTYEARS_TURN_CLAVE');

    /// STUN público y, si se compiló con PARTYEARS_TURN_CLAVE, el TURN del servidor (contrato
    /// 6.1). Solo por TCP: hay redes (la de la escuela) que bloquean UDP. Por el 443 (compartido
    /// con OpenVPN), por el 3478 y, dentro de casa, por la IP de la LAN.
    static List<Map<String, dynamic>> servidoresIce({String usuario = _turnUsuario, String clave = _turnClave}) {
        final publico = Uri.parse(Red.servidorPublico).host;
        final casa = Uri.parse(Red.servidorCasa).host;
        return [
            {'urls': 'stun:stun.l.google.com:19302'},
            if (clave.isNotEmpty) {
                'urls': [
                    'turn:$publico:443?transport=tcp',
                    'turn:$publico:3478?transport=tcp',
                    'turn:$casa:3478?transport=tcp',
                ],
                'username': usuario,
                'credential': clave,
            },
        ];
    }

    static Future<ParWebRtc> crear(MicrofonoWebRtc microfono) async {
        final conexion = await createPeerConnection({
            'iceServers': servidoresIce(),
            'sdpSemantics': 'unified-plan',
        });
        final par = ParWebRtc._(conexion);
        final flujo = microfono.flujo;
        if (flujo != null) {
            for (final pista in flujo.getAudioTracks()) {
                await conexion.addTrack(pista, flujo);
            }
        } else {
            // Without a microphone this side only listens, but the offer must still ask for audio.
            await conexion.addTransceiver(kind: RTCRtpMediaType.RTCRtpMediaTypeAudio,
                                          init: RTCRtpTransceiverInit(direction: TransceiverDirection.RecvOnly));
        }
        conexion.onIceCandidate = (c) {
            if (c.candidate != null) par._alCandidato?.call(c.toMap() as Map<String, dynamic>);
        };
        conexion.onConnectionState = (estado) {
            par.estado = estado;
            if (estado == RTCPeerConnectionState.RTCPeerConnectionStateFailed) par._alCambiarConexion?.call(true);
            if (estado == RTCPeerConnectionState.RTCPeerConnectionStateConnected) par._alCambiarConexion?.call(false);
        };
        conexion.onTrack = (evento) {
            par._remotas.add(evento.track);
            evento.track.enabled = par._escuchar;
        };
        return par;
    }

    final RTCPeerConnection _conexion;

    /// Para diagnóstico y para la prueba de integración.
    RTCPeerConnectionState? estado;
    void Function(Map<String, dynamic>)? _alCandidato;
    void Function(bool)? _alCambiarConexion;
    final _remotas = <MediaStreamTrack>[];
    bool _escuchar = true;
    bool _hayRemota = false;
    // Candidates that arrive before the other side's description cannot be added yet.
    final _pendientes = <RTCIceCandidate>[];

    @override
    set alCandidato(void Function(Map<String, dynamic>) funcion) => _alCandidato = funcion;

    @override
    set alCambiarConexion(void Function(bool) funcion) => _alCambiarConexion = funcion;

    @override
    Future<Map<String, dynamic>> crearOferta() async {
        final oferta = await _conexion.createOffer();
        await _conexion.setLocalDescription(oferta);
        return oferta.toMap() as Map<String, dynamic>;
    }

    @override
    Future<Map<String, dynamic>> responder(Map<String, dynamic> oferta) async {
        await _ponerRemota(oferta);
        final respuesta = await _conexion.createAnswer();
        await _conexion.setLocalDescription(respuesta);
        return respuesta.toMap() as Map<String, dynamic>;
    }

    @override
    Future<void> aplicarRespuesta(Map<String, dynamic> respuesta) => _ponerRemota(respuesta);

    Future<void> _ponerRemota(Map<String, dynamic> sdp) async {
        await _conexion.setRemoteDescription(RTCSessionDescription(sdp['sdp'] as String?, sdp['type'] as String?));
        _hayRemota = true;
        for (final c in _pendientes) {
            await _conexion.addCandidate(c);
        }
        _pendientes.clear();
    }

    @override
    Future<void> agregarCandidato(Map<String, dynamic> candidato) async {
        final c = RTCIceCandidate(candidato['candidate'] as String?, candidato['sdpMid'] as String?,
                                  (candidato['sdpMLineIndex'] as num?)?.toInt());
        if (_hayRemota) {
            await _conexion.addCandidate(c);
        } else {
            _pendientes.add(c);
        }
    }

    @override
    set escuchar(bool escuchar) {
        _escuchar = escuchar;
        for (final pista in _remotas) {
            pista.enabled = escuchar;
        }
    }

    @override
    Future<void> cerrar() async {
        await _conexion.close();
        await _conexion.dispose();
    }
}
