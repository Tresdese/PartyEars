import 'package:flutter/material.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/common.dart';
import '../amigos_controlador.dart';
import '../data/amigos_service.dart';

/// Amigos: agregar por nombre, responder solicitudes y entrar a las parties a las que te invitan.
class AmigosScreen extends StatefulWidget {
    const AmigosScreen({super.key, required this.controlador, required this.onUnirse, required this.enParty});

    final AmigosControlador controlador;
    /// Entra a la party con el código de la invitación; lanza ApiException si no se puede.
    final Future<void> Function(String codigo) onUnirse;
    final bool enParty;

    @override
    State<AmigosScreen> createState() => _AmigosScreenState();
}

class _AmigosScreenState extends State<AmigosScreen> {
    final _nombre = TextEditingController();
    bool _enviando = false;

    AmigosControlador get _c => widget.controlador;

    @override
    void dispose() {
        _nombre.dispose();
        super.dispose();
    }

    void _mostrar(String mensaje) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(mensaje)));
    }

    Future<void> _agregar() async {
        final nombre = _nombre.text.trim();
        if (nombre.isEmpty || _enviando) return;
        setState(() => _enviando = true);
        final error = await _c.solicitar(nombre);
        if (!mounted) return;
        setState(() => _enviando = false);
        if (error == null) _nombre.clear();
        _mostrar(error ?? 'Solicitud enviada a $nombre');
    }

    Future<void> _accion(Future<String?> Function() accion, String exito) async {
        final error = await accion();
        _mostrar(error ?? exito);
    }

    Future<void> _unirse(InvitacionParty invitacion) async {
        try {
            await widget.onUnirse(invitacion.codigo);
            await _c.descartar(invitacion);
        } on ApiException catch (e) {
            // The party may have ended since the invitation was sent.
            _mostrar(e.mensaje);
        }
    }

    Future<void> _eliminar(Amigo amigo) async {
        final si = await showDialog<bool>(
            context: context,
            builder: (contexto) => AlertDialog(
                title: Text('¿Eliminar a ${amigo.nombre}?'),
                content: const Text('Dejarán de ser amigos y ya no podrán invitarse a parties.'),
                actions: [
                    TextButton(onPressed: () => Navigator.of(contexto).pop(false), child: const Text('Cancelar')),
                    FilledButton(onPressed: () => Navigator.of(contexto).pop(true), child: const Text('Eliminar')),
                ],
            ),
        );
        if (si == true) await _accion(() => _c.eliminar(amigo), '${amigo.nombre} ya no es tu amigo');
    }

    @override
    Widget build(BuildContext context) {
        return ListenableBuilder(
            listenable: _c,
            builder: (context, _) {
                final lista = _c.lista;
                return RefreshIndicator(
                    onRefresh: _c.refrescar,
                    child: ListView(
                        padding: const EdgeInsets.all(24),
                        children: [
                            const PageHeader(eyebrow: 'Social', title: 'Amigos',
                                             subtitle: 'Agrega amigos para invitarlos a tus parties sin pasar el código.'),
                            const SizedBox(height: 24),
                            if (_c.invitaciones.isNotEmpty) ...[
                                _Titulo('Invitaciones a parties'),
                                for (final i in _c.invitaciones)
                                    ListTile(
                                        leading: const Icon(Icons.celebration_outlined, color: AppColors.primaryLight),
                                        title: Text(i.nombreParty),
                                        subtitle: Text('${i.de} te invitó'),
                                        trailing: Wrap(spacing: 8, children: [
                                            IconButton(tooltip: 'Descartar', icon: const Icon(Icons.close),
                                                       onPressed: () => _accion(() => _c.descartar(i), 'Invitación descartada')),
                                            FilledButton(
                                                // One party at a time: joining another needs leaving this one first.
                                                onPressed: widget.enParty ? null : () => _unirse(i),
                                                child: const Text('Unirse'),
                                            ),
                                        ]),
                                    ),
                                if (widget.enParty)
                                    const Padding(
                                        padding: EdgeInsets.symmetric(horizontal: 16),
                                        child: Text('Sal de tu party actual para unirte a otra.',
                                                    style: TextStyle(color: AppColors.muted)),
                                    ),
                                const SizedBox(height: 16),
                            ],
                            if (lista.recibidas.isNotEmpty) ...[
                                _Titulo('Solicitudes recibidas'),
                                for (final a in lista.recibidas)
                                    ListTile(
                                        leading: const Icon(Icons.person_add_alt_1_outlined),
                                        title: Text(a.nombre),
                                        trailing: Wrap(spacing: 8, children: [
                                            IconButton(tooltip: 'Rechazar', icon: const Icon(Icons.close),
                                                       onPressed: () => _accion(() => _c.eliminar(a), 'Solicitud rechazada')),
                                            FilledButton(onPressed: () => _accion(() => _c.aceptar(a), 'Ahora eres amigo de ${a.nombre}'),
                                                         child: const Text('Aceptar')),
                                        ]),
                                    ),
                                const SizedBox(height: 16),
                            ],
                            _Titulo('Agregar amigo'),
                            Row(children: [
                                Expanded(
                                    child: TextField(
                                        controller: _nombre,
                                        decoration: const InputDecoration(labelText: 'Nombre de usuario'),
                                        textInputAction: TextInputAction.send,
                                        onSubmitted: (_) => _agregar(),
                                    ),
                                ),
                                const SizedBox(width: 12),
                                FilledButton.icon(
                                    onPressed: _enviando ? null : _agregar,
                                    icon: const Icon(Icons.person_add_alt),
                                    label: const Text('Agregar'),
                                ),
                            ]),
                            const SizedBox(height: 24),
                            _Titulo('Tus amigos (${lista.amigos.length})'),
                            if (lista.amigos.isEmpty)
                                const ListTile(title: Text('Todavía no tienes amigos agregados.'))
                            else
                                for (final a in lista.amigos)
                                    ListTile(
                                        leading: CircleAvatar(child: Text(a.nombre.characters.first.toUpperCase())),
                                        title: Text(a.nombre),
                                        trailing: IconButton(tooltip: 'Eliminar amigo', icon: const Icon(Icons.person_remove_outlined),
                                                             onPressed: () => _eliminar(a)),
                                    ),
                            if (lista.enviadas.isNotEmpty) ...[
                                const SizedBox(height: 16),
                                _Titulo('Solicitudes enviadas'),
                                for (final a in lista.enviadas)
                                    ListTile(
                                        leading: const Icon(Icons.schedule, color: AppColors.muted),
                                        title: Text(a.nombre),
                                        subtitle: const Text('Esperando respuesta'),
                                        trailing: TextButton(onPressed: () => _accion(() => _c.eliminar(a), 'Solicitud cancelada'),
                                                             child: const Text('Cancelar')),
                                    ),
                            ],
                        ],
                    ),
                );
            },
        );
    }
}

class _Titulo extends StatelessWidget {
    const _Titulo(this.texto);

    final String texto;

    @override
    Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(texto, style: Theme.of(context).textTheme.titleMedium),
    );
}

/// Hoja para invitar amigos a la party en curso.
Future<void> mostrarInvitarAmigos(BuildContext context, {required String partyId, required String codigo,
                                                             required String nombreParty}) {
    return showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => _InvitarAmigos(partyId: partyId, codigo: codigo, nombreParty: nombreParty),
    );
}

class _InvitarAmigos extends StatefulWidget {
    const _InvitarAmigos({required this.partyId, required this.codigo, required this.nombreParty});

    final String partyId;
    final String codigo;
    final String nombreParty;

    @override
    State<_InvitarAmigos> createState() => _InvitarAmigosState();
}

class _InvitarAmigosState extends State<_InvitarAmigos> {
    final _servicio = AmigosService.fabrica();
    late final Future<ListaAmigos> _lista = _servicio.listar();
    final _invitados = <String>{};

    Future<void> _invitar(Amigo amigo) async {
        try {
            await _servicio.invitar(usuarioId: amigo.usuarioId, partyId: widget.partyId, codigo: widget.codigo,
                                    nombreParty: widget.nombreParty);
            if (mounted) setState(() => _invitados.add(amigo.usuarioId));
        } on ApiException {
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo invitar a ${amigo.nombre}')));
        }
    }

    @override
    Widget build(BuildContext context) {
        return SafeArea(
            child: Padding(
                padding: const EdgeInsets.all(16),
                child: FutureBuilder<ListaAmigos>(
                    future: _lista,
                    builder: (context, estado) {
                        final amigos = estado.data?.amigos;
                        return Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                                Text('Invitar amigos', style: Theme.of(context).textTheme.titleLarge),
                                const SizedBox(height: 8),
                                if (estado.hasError)
                                    const Text('No fue posible cargar tus amigos.')
                                else if (amigos == null)
                                    const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()))
                                else if (amigos.isEmpty)
                                    const Text('Todavía no tienes amigos. Agrégalos en la pestaña Amigos.')
                                else
                                    Flexible(
                                        child: ListView(
                                            shrinkWrap: true,
                                            children: [
                                                for (final a in amigos)
                                                    ListTile(
                                                        title: Text(a.nombre),
                                                        trailing: _invitados.contains(a.usuarioId)
                                                            ? const Text('Invitado', style: TextStyle(color: AppColors.success))
                                                            : FilledButton(onPressed: () => _invitar(a), child: const Text('Invitar')),
                                                    ),
                                            ],
                                        ),
                                    ),
                            ],
                        );
                    },
                ),
            ),
        );
    }
}
