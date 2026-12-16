import 'dart:async';

import 'package:flutter/material.dart';

// Notices at the top of the window instead of SnackBars: at the bottom they covered the player.
// Flutter's SnackBar cannot go to the top without margins that break when the keyboard opens.
OverlayEntry? _actual;

void avisar(BuildContext context, String mensaje,
    {String? accion, VoidCallback? alPulsar, Duration duracion = const Duration(seconds: 4)}) {
  // One at a time: a new notice replaces the one on screen.
  _actual?.remove();
  _actual = null;
  late final OverlayEntry entrada;
  void cerrar() {
    if (_actual != entrada) return; // Already closed or replaced.
    _actual = null;
    entrada.remove();
  }

  entrada = OverlayEntry(
    builder: (_) => _Aviso(mensaje: mensaje, accion: accion, alPulsar: alPulsar, duracion: duracion, cerrar: cerrar),
  );
  _actual = entrada;
  Overlay.of(context, rootOverlay: true).insert(entrada);
}

class _Aviso extends StatefulWidget {
  const _Aviso({required this.mensaje, required this.accion, required this.alPulsar, required this.duracion, required this.cerrar});

  final String mensaje;
  final String? accion;
  final VoidCallback? alPulsar;
  final Duration duracion;
  final VoidCallback cerrar;

  @override
  State<_Aviso> createState() => _AvisoState();
}

class _AvisoState extends State<_Aviso> {
  late final Timer _temporizador;

  @override
  void initState() {
    super.initState();
    _temporizador = Timer(widget.duracion, widget.cerrar);
  }

  @override
  void dispose() {
    _temporizador.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colores = Theme.of(context).colorScheme;
    return SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Semantics(
              liveRegion: true,
              child: Material(
                color: colores.inverseSurface,
                elevation: 6,
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.only(left: 16),
                  child: Row(children: [
                    Expanded(child: Text(widget.mensaje, style: TextStyle(color: colores.onInverseSurface))),
                    if (widget.accion != null)
                      TextButton(
                        onPressed: () {
                          widget.cerrar();
                          widget.alPulsar?.call();
                        },
                        child: Text(widget.accion!, style: TextStyle(color: colores.inversePrimary)),
                      ),
                    IconButton(
                      tooltip: 'Cerrar',
                      icon: Icon(Icons.close, color: colores.onInverseSurface),
                      onPressed: widget.cerrar,
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
