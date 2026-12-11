import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/red.dart';

/// Cambia nombre de usuario, correo o contraseña. Devuelve true al guardar.
class EditarPerfilScreen extends StatefulWidget {
    const EditarPerfilScreen({super.key});

    @override
    State<EditarPerfilScreen> createState() => _EditarPerfilScreenState();
}

class _EditarPerfilScreenState extends State<EditarPerfilScreen> {
    final _campos = {
        for (final c in ['nombre_usuario', 'correo', 'contrasena_nueva', 'confirmacion', 'contrasena_actual'])
            c: TextEditingController(),
    };
    Map<String, dynamic> _perfil = {};
    Map<String, dynamic> _errores = {};
    bool _cargando = true;
    bool _enviando = false;

    @override
    void initState() {
        super.initState();
        _cargar();
    }

    @override
    void dispose() {
        for (final c in _campos.values) {
            c.dispose();
        }
        super.dispose();
    }

    void _avisar(String mensaje) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(mensaje)));

    Future<void> _cargar() async {
        try {
            final perfil = await Red.instancia.api.get(Servicio.auth, '/perfil') as Map<String, dynamic>;
            if (!mounted) return;
            _campos['nombre_usuario']!.text = perfil['nombre_usuario'] as String? ?? '';
            _campos['correo']!.text = perfil['correo'] as String? ?? '';
            setState(() {
                _perfil = perfil;
                _cargando = false;
            });
        } on ApiException catch (e) {
            if (!mounted) return;
            _avisar(e.mensaje);
            Navigator.of(context).pop(false);
        }
    }

    Future<void> _guardar() async {
        String texto(String c) => _campos[c]!.text.trim();
        // Only what changed: an unchanged field must not trip the duplicate check of another one.
        final cuerpo = <String, dynamic>{
            'contrasena_actual': _campos['contrasena_actual']!.text,
            if (texto('nombre_usuario') != _perfil['nombre_usuario']) 'nombre_usuario': texto('nombre_usuario'),
            if (texto('correo').toLowerCase() != _perfil['correo']) 'correo': texto('correo'),
            if (_campos['contrasena_nueva']!.text.isNotEmpty) ...{
                'contrasena_nueva': _campos['contrasena_nueva']!.text,
                'confirmacion': _campos['confirmacion']!.text,
            },
        };
        if (cuerpo.length == 1) {
            _avisar('No cambiaste ningún dato.');
            return;
        }

        setState(() {
            _enviando = true;
            _errores = {};
        });
        try {
            await Red.instancia.api.patch(Servicio.auth, '/perfil', cuerpo: cuerpo);
            // A fresh access token carries the new username to the other services.
            await Red.instancia.api.renovarSesion();
            if (!mounted) return;
            _avisar('Perfil actualizado.');
            Navigator.of(context).pop(true);
        } on ApiException catch (e) {
            if (!mounted) return;
            setState(() => _errores = e.detalles ?? {});
            _avisar(e.mensaje);
        } finally {
            if (mounted) setState(() => _enviando = false);
        }
    }

    String? _error(String campo) {
        final mensajes = _errores[campo];
        return mensajes is List && mensajes.isNotEmpty ? mensajes.join(' ') : null;
    }

    Widget _campo(String campo, String etiqueta, {bool oculto = false, TextInputType? teclado}) {
        return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: TextField(
                controller: _campos[campo],
                obscureText: oculto,
                keyboardType: teclado,
                decoration: InputDecoration(labelText: etiqueta, errorText: _error(campo)),
            ),
        );
    }

    @override
    Widget build(BuildContext context) {
        return Scaffold(
            appBar: AppBar(title: const Text('Editar perfil')),
            body: _cargando
                ? const Center(child: CircularProgressIndicator())
                : Center(
                    child: SingleChildScrollView(
                        padding: const EdgeInsets.all(24),
                        child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 420),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                    _campo('nombre_usuario', 'Nombre de usuario'),
                                    _campo('correo', 'Correo electrónico', teclado: TextInputType.emailAddress),
                                    const SizedBox(height: 12),
                                    Text('Deja la contraseña nueva vacía para conservar la actual.',
                                        style: Theme.of(context).textTheme.bodySmall),
                                    const SizedBox(height: 8),
                                    _campo('contrasena_nueva', 'Contraseña nueva (mínimo 10 caracteres)', oculto: true),
                                    _campo('confirmacion', 'Confirmar contraseña nueva', oculto: true),
                                    const Divider(height: 32),
                                    _campo('contrasena_actual', 'Contraseña actual (obligatoria)', oculto: true),
                                    const SizedBox(height: 8),
                                    FilledButton(
                                        onPressed: _enviando ? null : _guardar,
                                        child: const Text('Guardar cambios'),
                                    ),
                                ],
                            ),
                        ),
                    ),
                ),
        );
    }
}
