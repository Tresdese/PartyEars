import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../data/party_models.dart';
import '../sesion_party.dart';

/// Chat de la party (P-05A, RF-26).
class ChatScreen extends StatefulWidget {
    const ChatScreen({super.key, required this.sesion});

    final SesionParty sesion;

    @override
    State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
    final _texto = TextEditingController();
    final _foco = FocusNode();
    bool _enviando = false;

    SesionParty get _sesion => widget.sesion;

    @override
    void initState() {
        super.initState();
        // After the first frame: clearing the unread count rebuilds the party screen below,
        // which cannot happen while this route is being built.
        WidgetsBinding.instance.addPostFrameCallback((_) => _sesion.chatAbierto = true);
    }

    @override
    void dispose() {
        _sesion.chatAbierto = false;
        _texto.dispose();
        _foco.dispose();
        super.dispose();
    }

    Future<void> _enviar() async {
        if (_enviando || _texto.text.trim().isEmpty) return;
        setState(() => _enviando = true);
        final enviado = _texto.text;
        final error = await _sesion.enviarMensaje(enviado);
        if (!mounted) return;
        setState(() => _enviando = false);
        // Only if unchanged: whatever was typed while sending was never sent.
        if (error != null) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
        } else if (_texto.text == enviado) {
            _texto.clear();
        }
        _foco.requestFocus();
    }

    @override
    Widget build(BuildContext context) {
        return Scaffold(
            appBar: AppBar(title: const Text('Chat de la party')),
            body: ListenableBuilder(
                listenable: _sesion,
                builder: (context, _) {
                    final mensajes = _sesion.mensajes;
                    return Column(
                        children: [
                            Expanded(
                                child: mensajes.isEmpty
                                    ? const Center(child: Text('Todavía no hay mensajes.', style: TextStyle(color: AppColors.muted)))
                                    // Reversed so it opens at the newest message and stays there as more arrive.
                                    : ListView.builder(
                                        reverse: true,
                                        padding: const EdgeInsets.all(16),
                                        itemCount: mensajes.length + (_sesion.hayMasMensajes ? 1 : 0),
                                        itemBuilder: (context, i) {
                                            if (i == mensajes.length) {
                                                return Center(
                                                    child: TextButton(
                                                        onPressed: _sesion.cargarMensajesAnteriores,
                                                        child: const Text('Ver mensajes anteriores'),
                                                    ),
                                                );
                                            }
                                            final mensaje = mensajes[mensajes.length - 1 - i];
                                            return _Burbuja(
                                                mensaje: mensaje,
                                                propio: mensaje.autorId == _sesion.usuarioId,
                                                autor: _sesion.party.miembro(mensaje.autorId)?.nombreVisible,
                                            );
                                        },
                                    ),
                            ),
                            const Divider(height: 1),
                            SafeArea(
                                top: false,
                                child: Padding(
                                    padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                                    child: Row(
                                        children: [
                                            Expanded(
                                                child: TextField(
                                                    controller: _texto,
                                                    focusNode: _foco,
                                                    enabled: _sesion.conectada,
                                                    autofocus: true,
                                                    textInputAction: TextInputAction.send,
                                                    onSubmitted: (_) => _enviar(),
                                                    decoration: InputDecoration(
                                                        hintText: _sesion.conectada ? 'Escribe un mensaje' : 'Sin conexión',
                                                    ),
                                                ),
                                            ),
                                            IconButton(
                                                tooltip: 'Enviar',
                                                onPressed: _sesion.conectada && !_enviando ? _enviar : null,
                                                icon: const Icon(Icons.send),
                                            ),
                                        ],
                                    ),
                                ),
                            ),
                        ],
                    );
                },
            ),
        );
    }
}

class _Burbuja extends StatelessWidget {
    const _Burbuja({required this.mensaje, required this.propio, this.autor});

    final MensajeChat mensaje;
    final bool propio;
    final String? autor;

    @override
    Widget build(BuildContext context) {
        final hora = '${mensaje.creadoEn.hour.toString().padLeft(2, '0')}:${mensaje.creadoEn.minute.toString().padLeft(2, '0')}';
        final nombre = propio ? 'Tú' : (mensaje.nombreUsuario ?? autor ?? 'Participante');
        final colores = Theme.of(context).colorScheme;
        return Align(
            alignment: propio ? Alignment.centerRight : Alignment.centerLeft,
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Card(
                    color: propio ? colores.primaryContainer : null,
                    child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                                Text('$nombre · $hora', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                                const SizedBox(height: 2),
                                Text(mensaje.contenido),
                            ],
                        ),
                    ),
                ),
            ),
        );
    }
}
