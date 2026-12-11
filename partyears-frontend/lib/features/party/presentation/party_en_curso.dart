import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/network/ws_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/common.dart';
import '../../friends/presentation/amigos_screen.dart';
import '../../voice/presentation/voice_screen.dart';
import '../data/party_service.dart';
import '../data/party_models.dart';
import '../sesion_party.dart';
import 'agregar_cancion_screen.dart';
import 'chat_screen.dart';

/// Pantalla de una party en curso (T-55): canción, cola, participantes y conexión.
class PartyEnCurso extends StatefulWidget {
    const PartyEnCurso({super.key, required this.party, required this.onLeave});

    final PartyActual party;

    /// Se llama al terminar la party para este usuario, con el mensaje que hay que mostrar.
    final void Function(String? mensaje) onLeave;

    @override
    State<PartyEnCurso> createState() => _PartyEnCursoState();
}

class _PartyEnCursoState extends State<PartyEnCurso> {
    late final SesionParty _sesion = SesionParty.fabrica(widget.party);

    bool _saliendo = false;

    // The code this device entered with (members get none from the server, contract 4).
    String? get _codigo => PartyService.codigosDeIngreso[_sesion.party.id] ?? _sesion.party.codigo;

    @override
    void initState() {
        super.initState();
        _sesion.addListener(_alCambiar);
        _sesion.iniciar();
    }

    void _alCambiar() {
        final mensaje = switch (_sesion.cierre) {
            WsMotivoCierre.sinAcceso => _sesion.meExpulsaron ? 'El anfitrión te expulsó de la party' : 'Ya no estás en esta party',
            WsMotivoCierre.partyNoExiste => 'Esta party no existe',
            _ => null,
        };
        if (mensaje != null && !_saliendo) {
            _saliendo = true;
            WidgetsBinding.instance.addPostFrameCallback((_) => widget.onLeave(mensaje));
        }
    }

    bool get _administra => _sesion.esAnfitrion && _sesion.conectada;
    bool get _esMovil => Theme.of(context).platform == TargetPlatform.android;
    bool get _terminada => _sesion.cierre == WsMotivoCierre.partyFinalizada && !_saliendo;

    Future<bool> _confirmar(String texto, String accion) async {
        final si = await showDialog<bool>(
            context: context,
            builder: (contexto) => AlertDialog(
                content: Text(texto),
                actions: [
                    TextButton(onPressed: () => Navigator.of(contexto).pop(false), child: const Text('Cancelar')),
                    FilledButton(onPressed: () => Navigator.of(contexto).pop(true), child: Text(accion)),
                ],
            ),
        );
        return si ?? false;
    }

    Future<void> _salir() async {
        if (!await _confirmar('¿Deseas salir de la party?', _esMovil ? 'Salir' : 'Confirmar salida')) return;
        _saliendo = true;
        final mensaje = await _sesion.salir();
        widget.onLeave(mensaje);
    }

    Future<void> _finalizar() async {
        const texto = '¿Deseas finalizar la party? La reproducción compartida terminará para todos los participantes';
        if (!await _confirmar(texto, _esMovil ? 'Finalizar' : 'Finalizar para todos')) return;
        _saliendo = true;
        final mensaje = await _sesion.finalizar();
        if (_sesion.cierre == WsMotivoCierre.partyFinalizada) {
            widget.onLeave(mensaje);
        } else {
            _saliendo = false;
            _mostrar(mensaje);
        }
    }

    @override
    void dispose() {
        _sesion.removeListener(_alCambiar);
        _sesion.dispose();
        super.dispose();
    }

    void _mostrar(String mensaje) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(mensaje)));
    }

    void _abrirCatalogo() {
        Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => AgregarCancionScreen(buscar: _sesion.buscarCanciones!, agregar: _sesion.agregar),
        ));
    }

    Future<void> _cambiarPermisos(MiembroParty miembro, bool aportar, bool modificar) async {
        _mostrar(await _sesion.cambiarPermisos(miembro, puedeAportar: aportar, puedeModificarCola: modificar));
    }

    Future<void> _transferir(MiembroParty miembro) async {
        final texto = '¿Deseas transferir el cargo de anfitrión a ${miembro.nombreVisible}? Perderás el control de la reproducción y de los participantes';
        if (!await _confirmar(texto, 'Transferir')) return;
        _mostrar(await _sesion.transferir(miembro));
    }

    Future<void> _expulsar(MiembroParty miembro) async {
        final texto = '¿Deseas expulsar a ${miembro.nombreVisible}? No podrá volver a entrar hasta que lo rehabilites';
        if (!await _confirmar(texto, 'Expulsar')) return;
        _mostrar(await _sesion.expulsar(miembro));
    }

    Future<void> _rehabilitar(MiembroParty miembro) async {
        if (!await _confirmar('¿Deseas permitir que ${miembro.nombreVisible} vuelva a unirse?', 'Rehabilitar')) return;
        _mostrar(await _sesion.rehabilitar(miembro));
    }

    @override
    Widget build(BuildContext context) {
        return ListenableBuilder(
            listenable: _sesion,
            builder: (context, _) => _terminada 
                   ? _PartyCerrada(motivo: _sesion.motivoFinalizacion, movil: _esMovil, alVolver: () => widget.onLeave(null)) 
                   : ListView(
                padding: const EdgeInsets.all(24),
                children: [
                    Text(_sesion.party.nombre, style: Theme.of(context).textTheme.headlineMedium),
                    const SizedBox(height: 8),
                    _Conexion(estado: _sesion.conexion, cierre: _sesion.cierre),
                    if (_sesion.cambioAnfitrion case final cambio?) ...[
                        const SizedBox(height: 8),
                        _AvisoAnfitrion(nuevo: cambio.nuevo, anteriorDesconectado: cambio.anteriorDesconectado, movil: _esMovil),
                    ],
                    const SizedBox(height: 16),
                    if (_sesion.party.codigo != null)
                        ListTile(
                            leading: const Icon(Icons.vpn_key_outlined),
                            title: const Text('Código de invitación'),
                            subtitle: Text(_sesion.party.codigo!),
                            trailing: IconButton(
                                tooltip: 'Copiar código',
                                onPressed: () => copyPartyCode(context, _sesion.party.codigo!),
                                icon: const Icon(Icons.copy_outlined),
                            ),
                        ),
                    if (_sesion.aviso != null) _Aviso(texto: _sesion.aviso!),
                    if (_sesion.errorAudio != null)
                        _Aviso(texto: _sesion.errorAudio!, accion: 'Reintentar', alPresionar: _sesion.reintentarAudio),
                    _Sonando(sesion: _sesion),
                    const Divider(height: 32),
                    Row(
                        children: [
                            Expanded(child: Text('Siguen en la cola', style: Theme.of(context).textTheme.titleMedium)),
                            // Hidden instead of disabled without permission (T-56: hide controls by permission).
                            if (_sesion.puedeAportar && _sesion.buscarCanciones != null)
                                TextButton.icon(
                                    onPressed: _sesion.conectada ? _abrirCatalogo : null,
                                    icon: const Icon(Icons.add),
                                    label: const Text('Agregar canción'),
                                ),
                        ],
                    ),
                    if (_sesion.cola.pendientes.isEmpty)
                        const ListTile(title: Text('La cola está vacía.')),
                    for (final (i, e) in _sesion.cola.pendientes.indexed)
                        ListTile(
                            leading: Text('${i + 1}'),
                            title: Text(nombreCancion(_sesion, e.recursoAudioId)),
                            subtitle: Text(_sesion.detalleDe(e.recursoAudioId)?.nombreArtistas ?? ''),
                        ),
                    const Divider(height: 32),
                    Text('Participantes', style: Theme.of(context).textTheme.titleMedium),
                    for (final m in _sesion.party.miembros)
                        if (m.usuarioId == _sesion.party.anfitrionId || !_administra)
                            _Participante(miembro: m, esAnfitrion: m.usuarioId == _sesion.party.anfitrionId)
                        else
                            // P-07 only for the host, and never on the host's own row (contract 4.4, 4.5).
                            _Participante(
                                miembro: m,
                                esAnfitrion: false,
                                permisos: m.expulsado ? null : (aportar, modificar) => _cambiarPermisos(m, aportar, modificar),
                                // Transfer needs the member connected and not expelled (contract 4.5).
                                transferir: m.conectado && !m.expulsado ? () => _transferir(m) : null,
                                expulsar: m.expulsado ? null : () => _expulsar(m),
                                rehabilitar: m.expulsado ? () => _rehabilitar(m) : null,
                            ),
                    const Divider(height: 32),
                    ListTile(
                        leading: Badge(
                            isLabelVisible: _sesion.noLeidos > 0,
                            label: Text('${_sesion.noLeidos}'),
                            child: const Icon(Icons.chat_bubble_outline),
                        ),
                        title: const Text('Chat'),
                        subtitle: switch (_sesion.noLeidos) {
                            0 => null,
                            1 => const Text('1 mensaje nuevo'),
                            final n => Text('$n mensajes nuevos'),
                        },
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ChatScreen(sesion: _sesion))),
                    ),
                    ListTile(
                        leading: const Icon(Icons.mic_none),
                        title: const Text('Sala de voz'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => VoiceScreen(sesion: _sesion))),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                            if (_codigo != null)
                                FilledButton.icon(
                                    onPressed: () => mostrarInvitarAmigos(context, partyId: _sesion.party.id, codigo: _codigo!,
                                                                          nombreParty: _sesion.party.nombre),
                                    icon: const Icon(Icons.person_add_alt),
                                    label: const Text('Invitar amigos'),
                                ),
                            OutlinedButton.icon(
                                onPressed: _salir,
                                icon: const Icon(Icons.exit_to_app),
                                label: const Text('Salir de la party'),
                            ),
                            if (_sesion.esAnfitrion)
                                OutlinedButton.icon(
                                    onPressed: _finalizar,
                                    icon: const Icon(Icons.stop_circle_outlined),
                                    label: const Text('Finalizar party'),
                                ),
                        ],
                    ),
                ],
            ),
        );
    }
}

/// Título de music (contrato 3.2), o un nombre genérico mientras llega o si music no responde.
String nombreCancion(SesionParty sesion, String recursoAudioId) =>
    sesion.detalleDe(recursoAudioId)?.tituloConVariante ?? 'Canción';

/// Barra de la canción: todos ven el avance; solo el anfitrión la mueve (RF-14).
class _Progreso extends StatefulWidget {
    const _Progreso({required this.sesion});

    final SesionParty sesion;

    @override
    State<_Progreso> createState() => _ProgresoState();
}

class _ProgresoState extends State<_Progreso> {
    Timer? _tic;
    double? _arrastre;

    @override
    void initState() {
        super.initState();
        // The player has no position stream here, so the bar is redrawn twice a second.
        _tic = Timer.periodic(const Duration(milliseconds: 500), (_) => setState(() {}));
    }

    @override
    void dispose() {
        _tic?.cancel();
        super.dispose();
    }

    @override
    Widget build(BuildContext context) {
        final sesion = widget.sesion;
        final total = sesion.duracionActual.inMilliseconds.toDouble();
        final maximo = total > 0 ? total : 1.0;
        final posicion = (_arrastre ?? sesion.reproductor.posicion.inMilliseconds.toDouble()).clamp(0.0, maximo);
        final puedeMover = sesion.esAnfitrion && sesion.conectada && total > 0;

        return Column(
            children: [
                Slider(
                    value: posicion,
                    max: maximo,
                    // Only on release instead of on every drag step: each change is a request to the server.
                    onChanged: puedeMover ? (ms) => setState(() => _arrastre = ms) : null,
                    onChangeEnd: puedeMover ? (ms) async {
                        await sesion.buscar(Duration(milliseconds: ms.round()));
                        if (mounted) setState(() => _arrastre = null);
                    } : null,
                ),
                Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                        Text(formatearDuracion(Duration(milliseconds: posicion.round())),
                             style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                        Text(total > 0 ? formatearDuracion(Duration(milliseconds: total.round())) : '',
                             style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                    ],
                ),
            ],
        );
    }
}

class _Sonando extends StatelessWidget {
    const _Sonando({required this.sesion});

    final SesionParty sesion;

    @override
    Widget build(BuildContext context) {
        final reproduccion = sesion.reproduccion;
        final hayActual = reproduccion.recursoAudioId != null;
        final habilitado = sesion.conectada;
        final estado = switch (reproduccion.estado) {
            'reproduciendo' => 'Sonando',
            'pausada' => 'En pausa',
            _ => 'Nada sonando',
        };

        return Card(
            child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                        Text(estado, style: const TextStyle(color: AppColors.muted)),
                        const SizedBox(height: 4),
                        Text(hayActual ? nombreCancion(sesion, reproduccion.recursoAudioId!) : '—',
                             style: Theme.of(context).textTheme.titleLarge),
                        if (hayActual) _Progreso(sesion: sesion),
                        const SizedBox(height: 12),
                        Wrap(
                            spacing: 8,
                            children: [
                                if (sesion.esAnfitrion && !hayActual)
                                    FilledButton.icon(
                                        onPressed: habilitado && sesion.cola.pendientes.isNotEmpty ? () => sesion.controlar('iniciar') : null,
                                        icon: const Icon(Icons.play_arrow),
                                        label: const Text('Iniciar'),
                                    ),
                                if (sesion.esAnfitrion && reproduccion.sonando)
                                    FilledButton.icon(
                                        onPressed: habilitado ? () => sesion.controlar('pausar') : null,
                                        icon: const Icon(Icons.pause),
                                        label: const Text('Pausar'),
                                    ),
                                if (sesion.esAnfitrion && reproduccion.estado == 'pausada')
                                    FilledButton.icon(
                                        onPressed: habilitado ? () => sesion.controlar('reanudar') : null,
                                        icon: const Icon(Icons.play_arrow),
                                        label: const Text('Reanudar'),
                                    ),
                                if (sesion.puedeSaltar && hayActual)
                                    OutlinedButton.icon(
                                        onPressed: habilitado ? () => sesion.controlar('saltar') : null,
                                        icon: const Icon(Icons.skip_next),
                                        label: const Text('Saltar'),
                                    ),
                            ],
                        ),
                    ],
                ),
            ),
        );
    }
}

class _Conexion extends StatelessWidget {
    const _Conexion({required this.estado, required this.cierre});

    final WsEstado estado;
    final WsMotivoCierre? cierre;

    @override
    Widget build(BuildContext context) {
        final (texto, color) = switch (cierre) {
            WsMotivoCierre.partyFinalizada => ('La party terminó', AppColors.muted),
            WsMotivoCierre.sinAcceso => ('Ya no estás en esta party', Colors.redAccent),
            WsMotivoCierre.partyNoExiste => ('Esta party no existe', Colors.redAccent),
            WsMotivoCierre.sesionInvalida => ('Tu sesión terminó', Colors.redAccent),
            null => switch (estado) {
                WsEstado.conectado => ('Conectado', AppColors.success),
                WsEstado.conectando => ('Conectando…', Colors.orangeAccent),
                _ => ('Sin conexión, modificaciones deshabilitadas', Colors.orangeAccent),
            },
        };
        return Row(children: [StatusDot(color: color), const SizedBox(width: 8), Text(texto, style: TextStyle(color: color))]);
    }
}

class _Participante extends StatelessWidget {
    const _Participante({required this.miembro, required this.esAnfitrion, this.permisos, this.transferir, this.expulsar,
                         this.rehabilitar});

    final MiembroParty miembro;
    final bool esAnfitrion;

    /// Solo para el anfitrión (P-07): recibe los dos permisos nuevos.
    final void Function(bool puedeAportar, bool puedeModificarCola)? permisos;

    /// Solo para el anfitrión (P-07, CU-23, CU-24); null oculta la opción.
    final VoidCallback? transferir;
    final VoidCallback? expulsar;
    final VoidCallback? rehabilitar;

    @override
    Widget build(BuildContext context) {
        final nombre = miembro.nombreVisible;
        final acciones = [
            if (transferir != null) ('Hacer anfitrión', transferir!),
            if (expulsar != null) ('Expulsar', expulsar!),
            if (rehabilitar != null) ('Rehabilitar', rehabilitar!),
        ];
        return ListTile(
            leading: StatusDot(color: miembro.conectado ? AppColors.success : AppColors.muted),
            title: Text(esAnfitrion ? '$nombre (anfitrión)' : nombre),
            trailing: acciones.isEmpty
                ? null
                : PopupMenuButton<VoidCallback>(
                    tooltip: 'Acciones sobre $nombre',
                    onSelected: (accion) => accion(),
                    itemBuilder: (_) => [for (final (texto, accion) in acciones) PopupMenuItem(value: accion, child: Text(texto))],
                ),
            // Chips under the name instead of as trailing: two chips overflow a 360 px phone row.
            subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                    Text(miembro.expulsado ? 'Expulsado' : miembro.conectado ? 'Conectado' : 'Desconectado'),
                    if (permisos != null)
                        Wrap(
                            spacing: 8,
                            children: [
                                // Granting needs the member connected (CU-13); taking away does not (CU-14).
                                FilterChip(
                                    label: const Text('Agregar canciones'),
                                    selected: miembro.puedeAportar,
                                    onSelected: miembro.conectado || miembro.puedeAportar
                                        ? (valor) => permisos!(valor, miembro.puedeModificarCola) : null,
                                ),
                                FilterChip(
                                    label: const Text('Modificar la cola'),
                                    selected: miembro.puedeModificarCola,
                                    onSelected: miembro.conectado || miembro.puedeModificarCola
                                        ? (valor) => permisos!(miembro.puedeAportar, valor) : null,
                                ),
                            ],
                        ),
                ],
            ),
        );
    }
}

class _Aviso extends StatelessWidget {
    const _Aviso({required this.texto, this.accion, this.alPresionar});

    final String texto;
    final String? accion;
    final VoidCallback? alPresionar;

    @override
    Widget build(BuildContext context) {
        return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
                children: [
                    Expanded(child: Text(texto, style: TextStyle(color: Theme.of(context).colorScheme.error))),
                    if (accion != null) TextButton(onPressed: alPresionar, child: Text(accion!)),
                ],
            ),
        );
    }
}

class _AvisoAnfitrion extends StatelessWidget {
    const _AvisoAnfitrion({required this.nuevo, required this.anteriorDesconectado, required this.movil});

    final String nuevo;
    final bool anteriorDesconectado;
    final bool movil;

    @override
    Widget build(BuildContext context) {
        final texto = anteriorDesconectado && !movil
            ? 'Anfitrión desconectado: $nuevo es el sucesor por orden de ingreso'
            : 'Nuevo anfitrión: $nuevo';
        return Row(children: [
            const Icon(Icons.info_outline, size: 18, color: AppColors.muted),
            const SizedBox(width: 8),
            Expanded(child: Text(texto)),
        ]);
    }
}


class _PartyCerrada extends StatelessWidget {
    const _PartyCerrada({required this.motivo, required this.movil, required this.alVolver});

    final String? motivo;
    final bool movil;
    final VoidCallback alVolver;

    @override
    Widget build(BuildContext context) {
        final texto = motivo == 'sin_conectados' 
                             ? (movil ? 'Sin conectados: party cerrada' : 'Sin miembros conectados: cierre automático')
                             : 'La party ha finalizado';
        return Center(
            child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                    const Icon(Icons.stop_circle_outlined, size: 48, color: AppColors.muted),
                    const SizedBox(height: 16),
                    Text(texto, style: Theme.of(context).textTheme.titleLarge, textAlign: TextAlign.center),
                    const SizedBox(height: 24),
                    FilledButton(onPressed: alVolver, child: const Text('Volver al catálogo')),
                ],
            ),
        );
    }
}
