import 'package:flutter/material.dart';

import '../../../core/network/api_exception.dart';
import '../data/party_models.dart';
import 'party_en_curso.dart';

class PartyScreen extends StatefulWidget {
    const PartyScreen({
        super.key,
        required this.partyCode,
        required this.onCreate,
        required this.onLeave,
        this.party,
        this.onJoin,
    });

    final String? partyCode;

    /// La party completa cuando el usuario está dentro; sin ella solo se muestra el código.
    final PartyActual? party;
    final Future<void> Function(String codigo, {String? clave})? onJoin;

    final Future<void> Function(String nombre, {String? clave}) onCreate;
    final void Function(String? mensaje) onLeave;

    @override
    State<PartyScreen> createState() => _PartyScreenState();
}

class _PartyScreenState extends State<PartyScreen> {
    static final _codeFormat = RegExp(r'^[A-Z0-9]{6}$');

    final _codeController = TextEditingController();
    final _nombreController = TextEditingController();

    bool _creando = false;
    String? _error;

    String? _claveReintento;
    String? _nombreReintento;

    bool _uniendose = false;
    String? _claveUnirse;
    String? _codigoReintento;

    @override
    void dispose() {
        _codeController.dispose();
        _nombreController.dispose();
        super.dispose();
    }

    void _showMessage(String message) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    }

    Future<void> _join() async {
        final code = _codeController.text.trim().toUpperCase();
        final onJoin = widget.onJoin;

        if (!_codeFormat.hasMatch(code)) {
            _showMessage('Ingresa un código válido de seis caracteres');
            return;
        }
        if (onJoin == null) {
            _showMessage('Unirse requiere el backend');
            return;
        }

        setState(() => _uniendose = true);
        // Same key on a retry after a network failure (contract 1.6), like creating a party.
        final clave = code == _codigoReintento ? _claveUnirse : null;

        try {
            await onJoin(code, clave: clave);
            _claveUnirse = null;
            _codigoReintento = null;
        } on ApiException catch (e) {
            if (!mounted) return;
            _claveUnirse = e.esDeRed ? e.idempotencyKey : null;
            _codigoReintento = e.esDeRed ? code : null;
            _showMessage(e.mensaje);
        } finally {
            if (mounted) setState(() => _uniendose = false);
        }
    }

    Future<void> _crear() async {
        final nombre = _nombreController.text.trim();

        if (nombre.isEmpty) {
            setState(() => _error = 'Ponle un nombre a la party.');
            
            return;
        }

        setState(() {
            _creando = true;
            _error = null;
        });

        final clave = nombre == _nombreReintento ? _claveReintento : null;

        try {
            await widget.onCreate(nombre, clave: clave);
            _claveReintento = null;
            _nombreReintento = null;
        } on ApiException catch (e) {
            if (!mounted) return;

            setState(() {
                _error = e.mensaje;
                _claveReintento = e.esDeRed ? e.idempotencyKey : null;
                _nombreReintento = e.esDeRed ? nombre : null;
            });
        } finally {
            if (mounted) setState(() => _creando = false);
        }
    }

    @override
    Widget build(BuildContext context) {
        final party = widget.party;
        if (party != null) {
            return PartyEnCurso(key: ValueKey(party.id), party: party, onLeave: widget.onLeave);
        }

        return ListView(padding: const EdgeInsets.all(24), children: _noParty());
    }

    List<Widget> _noParty() => [
        Text('Tus parties', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 16),
        TextField(
            controller: _nombreController, 
            maxLength: 100, 
            enabled: !_creando, 
            decoration: const InputDecoration(
                labelText: 'Nombre de la party', 
                hintText: 'Fiesta del sábado',
            ), 
            onSubmitted: (_) => _crear(),
        ),
        if (_error != null)
        Padding(
            padding: const EdgeInsets.only(bottom: 8), 
            child: Text(
                _error!, 
                style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ),
        FilledButton.icon(
            onPressed: _creando ? null : _crear, 
            icon: _creando ? const SizedBox(
                width: 18, 
                height: 18, 
                child: CircularProgressIndicator(strokeWidth: 2),
            ) : const Icon(Icons.add), 
            label: const Text('Crear Party'),
        ),
        const SizedBox(height: 12),
        TextField(
            controller: _codeController, 
            maxLength: 6, 
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
                labelText: 'Código de invitación', 
                hintText: 'ABC123',
            ), 
            onSubmitted: (_) => _join(),
        ),
        OutlinedButton(
            onPressed: _uniendose ? null : _join,
            child: const Text('Unirse a una Party'),
        ),
    ];
}