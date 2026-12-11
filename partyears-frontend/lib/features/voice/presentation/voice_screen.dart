import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/common.dart';
import '../../party/sesion_party.dart';
import '../sesion_voz.dart';

/// Sala de voz de la party (P-05B, RF-27 a RF-29). La voz sigue abierta al volver a la party;
/// se cierra al salir de la sala o de la party.
class VoiceScreen extends StatelessWidget {
    const VoiceScreen({super.key, required this.sesion});

    final SesionParty sesion;

    @override
    Widget build(BuildContext context) {
        final voz = sesion.voz;
        return Scaffold(
            appBar: AppBar(title: const Text('Sala de voz')),
            body: ListenableBuilder(
                listenable: Listenable.merge([sesion, voz]),
                builder: (context, _) => ListView(
                    padding: const EdgeInsets.all(24),
                    children: [
                        _Estado(voz: voz),
                        if (voz.aviso != null)
                            Padding(
                                padding: const EdgeInsets.only(top: 12),
                                child: Text(voz.aviso!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                            ),
                        const SizedBox(height: 16),
                        Wrap(
                            spacing: 12,
                            runSpacing: 12,
                            children: [
                                if (voz.estado == EstadoVoz.fuera)
                                    FilledButton.icon(
                                        onPressed: sesion.conectada ? voz.entrar : null,
                                        icon: const Icon(Icons.headset_mic_outlined),
                                        label: const Text('Entrar a la sala'),
                                    )
                                else ...[
                                    FilledButton.icon(
                                        onPressed: voz.dentro && !voz.estoySilenciado ? () => voz.cambiarMicrofono(!voz.publicando) : null,
                                        icon: Icon(voz.publicando ? Icons.mic : Icons.mic_off),
                                        label: Text(voz.publicando ? 'Apagar micrófono' : 'Encender micrófono'),
                                    ),
                                    OutlinedButton.icon(
                                        onPressed: voz.salir,
                                        icon: const Icon(Icons.call_end),
                                        label: const Text('Salir de la sala'),
                                    ),
                                ],
                            ],
                        ),
                        if (voz.dentro && !voz.microfonoDisponible)
                            const Padding(
                                padding: EdgeInsets.only(top: 12),
                                child: Text('Sin acceso al micrófono: puedes escuchar, pero no hablar.',
                                            style: TextStyle(color: AppColors.muted)),
                            ),
                        if (voz.dentro) ...[
                            const Divider(height: 32),
                            Text('En la sala', style: Theme.of(context).textTheme.titleMedium),
                            _Persona(nombre: 'Tú', publicando: voz.publicando, silenciado: voz.estoySilenciado),
                            for (final MapEntry(key: id, value: publicando) in voz.participantes.entries)
                                _Persona(
                                    nombre: sesion.party.miembro(id)?.nombreVisible ?? 'Participante',
                                    publicando: publicando,
                                    silenciado: voz.restriccionDe(id, 'silencio') != null,
                                    sinConexion: voz.sinConexion.contains(id),
                                    restringir: sesion.esAnfitrion ? (tipo, activar) => _restringir(context, voz, id, tipo, activar) : null,
                                ),
                            if (voz.participantes.isEmpty)
                                const ListTile(title: Text('Todavía no entra nadie más.')),
                        ],
                        // Blocked people are outside the channel, so the host unblocks them here (RF-29).
                        if (sesion.esAnfitrion)
                            for (final r in voz.restricciones.where((r) => r.tipo == 'bloqueo'))
                                ListTile(
                                    leading: const Icon(Icons.block, color: AppColors.muted),
                                    title: Text(sesion.party.miembro(r.usuarioId)?.nombreVisible ?? 'Participante'),
                                    subtitle: const Text('Bloqueado en la sala de voz'),
                                    trailing: TextButton(
                                        onPressed: () => _restringir(context, voz, r.usuarioId, 'bloqueo', false),
                                        child: const Text('Desbloquear'),
                                    ),
                                ),
                    ],
                ),
            ),
        );
    }

    Future<void> _restringir(BuildContext context, SesionVoz voz, String id, String tipo, bool activar) async {
        final mensaje = await voz.restringir(id, tipo, activar: activar);
        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(mensaje)));
    }
}

class _Estado extends StatelessWidget {
    const _Estado({required this.voz});

    final SesionVoz voz;

    @override
    Widget build(BuildContext context) {
        final (texto, color) = switch (voz.estado) {
            EstadoVoz.dentro => ('En la sala de voz', AppColors.success),
            EstadoVoz.entrando => ('Entrando…', Colors.orangeAccent),
            EstadoVoz.fuera => ('Fuera de la sala', AppColors.muted),
        };
        return Row(children: [StatusDot(color: color), const SizedBox(width: 8), Text(texto, style: TextStyle(color: color))]);
    }
}

class _Persona extends StatelessWidget {
    const _Persona({required this.nombre, required this.publicando, required this.silenciado, this.sinConexion = false,
                    this.restringir});

    final String nombre;
    final bool publicando;
    final bool silenciado;
    final bool sinConexion;

    /// Solo para el anfitrión: tipo (`silencio` o `bloqueo`) y si se activa.
    final void Function(String tipo, bool activar)? restringir;

    @override
    Widget build(BuildContext context) {
        // Text besides the icon: the state must not depend only on color or shape (RNF-10).
        // Without a connection nothing is heard, whatever the microphone says.
        final estado = sinConexion ? 'Sin conexión de audio: su red no permite conectar'
            : silenciado ? 'Silenciado por el anfitrión' : publicando ? 'Micrófono encendido' : 'Micrófono apagado';
        return ListTile(
            leading: sinConexion
                ? Icon(Icons.wifi_off, color: Theme.of(context).colorScheme.error)
                : Icon(silenciado ? Icons.voice_over_off : publicando ? Icons.mic : Icons.mic_off,
                       color: publicando && !silenciado ? AppColors.success : AppColors.muted),
            title: Text(nombre),
            subtitle: Text(estado),
            trailing: restringir == null
                ? null
                : PopupMenuButton<(String, bool)>(
                    tooltip: 'Acciones de voz sobre $nombre',
                    onSelected: (opcion) => restringir!(opcion.$1, opcion.$2),
                    itemBuilder: (_) => [
                        PopupMenuItem(value: ('silencio', !silenciado), child: Text(silenciado ? 'Quitar silencio' : 'Silenciar')),
                        const PopupMenuItem(value: ('bloqueo', true), child: Text('Bloquear en la voz')),
                    ],
                ),
        );
    }
}
