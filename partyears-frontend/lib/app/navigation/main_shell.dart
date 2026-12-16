import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/network/api_exception.dart';
import '../../core/network/red.dart';
import '../../core/network/sesion_usuario.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/friends/amigos_controlador.dart';
import '../../features/friends/data/amigos_service.dart';
import '../../features/friends/presentation/amigos_screen.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/music/data/catalogo_service.dart';
import '../../features/music/presentation/music_screen.dart';
import '../../features/party/data/party_models.dart';
import '../../features/party/data/party_service.dart';
import '../../features/party/presentation/party_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/queue/mi_cola.dart';
import '../../features/queue/presentation/queue_screen.dart';
import '../../core/widgets/aviso.dart';

const _sinConexion = Colors.orangeAccent;

class MainShell extends StatefulWidget {
    const MainShell({super.key});

    @override
    State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
    int _selectedIndex = 0;

    PartyActual? _party;

    // Members get no code from the server (contract 4); the screens that only show the code
    // keep using it, and "in a party" is decided by _party.
    String? get _partyCode => _party?.codigo;

    late final PartyService _partyService = PartyService.fabrica();
    late final ControladorMiCola _miCola = ControladorMiCola.fabrica();
    late final CatalogoService _catalogo = CatalogoService(Red.instancia.api);
    late final AmigosControlador _amigos = AmigosControlador(AmigosService.fabrica());
    StreamSubscription<InvitacionParty>? _invitaciones;

    StreamSubscription<void>? _expirada;
    // Every request made after the session ends reports it again: one logout, not one per report.
    bool _saliendo = false;
    UsuarioSesion? _usuario;

    @override
    void initState() {
        super.initState();
        // Back to login instead of failing every call: the saved refresh token stopped working.
        _expirada = Red.instancia.api.sesionExpirada.listen((_) {
            if (mounted) unawaited(_logout());
        });
        _restaurarParty();
        unawaited(_miCola.cargar());
        unawaited(_cargarUsuario());
        _invitaciones = _amigos.nuevas.listen(_avisarInvitacion);
        _amigos.iniciar();
    }

    // Only outside a party: inside one, joining another would need leaving first.
    void _avisarInvitacion(InvitacionParty invitacion) {
        if (!mounted || _party != null) return;
        avisar(context, '${invitacion.de} te invitó a ${invitacion.nombreParty}',
            duracion: const Duration(seconds: 10),
            accion: 'Unirse', alPulsar: () => unawaited(_unirseInvitado(invitacion)));
    }

    Future<void> _unirseInvitado(InvitacionParty invitacion) async {
        try {
            await _unirsePorAmigo(invitacion.codigo);
            await _amigos.descartar(invitacion);
        } on ApiException catch (e) {
            if (mounted) avisar(context, e.mensaje);
        }
    }

    Future<void> _unirsePorAmigo(String codigo) async {
        await _unirseParty(codigo);
        if (mounted) _go(2);
    }

    @override
    void dispose() {
        _expirada?.cancel();
        _invitaciones?.cancel();
        _amigos.dispose();
        _miCola.dispose();
        super.dispose();
    }

    Future<void> _cargarUsuario() async {
        final usuario = await UsuarioSesion.actual();
        if (mounted) setState(() => _usuario = usuario);
    }

    void _entrarAParty(PartyActual party) {
        // PRE-03 of CU-25: the individual queue never plays over the party.
        unawaited(_miCola.pausarPorParty());
        setState(() => _party = party);
    }

    Future<void> _abrirMiCola() async {
        final agregar = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => QueueScreen(controlador: _miCola)));
        // "Agregar canciones" closes the queue: opened from Home, it must land on the search.
        if (agregar == true && mounted) _go(_indiceMusica);
    }

    Future<void> _restaurarParty() async {
        try {
            var party = await _partyService.actual();
            // The server already closed the participation (app killed for more than 15 s):
            // come back with the saved code, as after any detected disconnection.
            final codigo = party == null ? await PartyService.codigoRecordado() : null;
            if (codigo != null) {
                try {
                    party = await _partyService.unirse(codigo);
                } on ApiException catch (e) {
                    // Expelled, ended or full: the saved code no longer leads anywhere.
                    if (!e.esDeRed) await PartyService.olvidar();
                }
            }

            if (!mounted || party == null) return;

            _entrarAParty(party);
        } on ApiException {
        // Sin sesión o sin conexión: se queda en "sin party".
        }
    }

    Future<void> _crearParty(String nombre, {String? clave}) async {
        final party = await _partyService.crear(nombre, clave: clave);

        if (!mounted) return;

        _entrarAParty(party);
    }

    Future<void> _unirseParty(String codigo, {String? clave}) async {
        final party = await _partyService.unirse(codigo, clave: clave);

        if (!mounted) return;

        _entrarAParty(party);
    }

    // CU-15 step 6 and CU-16 step 8: back to the main screen, with the message if there is one.
    void _salirDeParty(String? mensaje) {
        unawaited(PartyService.olvidar());
        setState(() {
            _party = null;
            _selectedIndex = 0;
        });
        if (mensaje != null) avisar(context, mensaje);
    }

    static const List<({String? section, String label, IconData icon})> _items = [
        (section: 'Descubrir', label: 'Inicio', icon: Icons.home_outlined),
        (section: null, label: 'Música', icon: Icons.music_note_outlined),
        (section: 'Tu experiencia', label: 'Party', icon: Icons.group_outlined),
        (section: null, label: 'Amigos', icon: Icons.people_alt_outlined),
        (section: 'Cuenta', label: 'Perfil', icon: Icons.person_outline),
    ];

    void _go(int index) => setState(() => _selectedIndex = index);

    static const _indiceMusica = 1;
    static const _indiceAmigos = 3;

    // The friends tab shows how many requests and invitations wait for an answer.
    Widget _icono(int indice, IconData icono) => indice != _indiceAmigos
        ? Icon(icono)
        : _ConPendientes(amigos: _amigos, child: Icon(icono));

    // CU-03: revoking on the server instead of only changing screens, or the refresh token
    // would stay valid for 7 days on this device.
    Future<void> _logout() async {
        if (_saliendo) return;
        _saliendo = true;
        try {
            // CU-03 stops the audio before closing the session; the queue itself stays on the server.
            await _miCola.pausarPorParty();
            await PartyService.olvidar();
            await Red.instancia.api.cerrarSesion();
        } catch (_) {
            _saliendo = false;
            rethrow;
        }
        if (!mounted) return;
        Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
            (_) => false,
        );
    }

    @override
    Widget build(BuildContext context) {
        final compact = isCompact(context);

        final content = Column(
            children: [
                _TopBar(
                    title: _items[_selectedIndex].label,
                    partyCode: _partyCode,
                    onLogout: _logout,
                    usuario: _usuario,
                    amigos: _amigos,
                    onAmigos: () => _go(_indiceAmigos),
                ),
                Expanded(
                    child: IndexedStack(
                        index: _selectedIndex,
                        children: [
                            HomeScreen(
                                partyCode: _partyCode,
                                party: _party,
                                onOpenParty: () => _go(2),
                                onExploreMusic: () => _go(1),
                                activa: _selectedIndex == 0,
                            ),
                            MusicScreen(
                                inParty: _party != null,
                                controlador: _miCola,
                                buscarPagina: (texto, pagina) => _catalogo.buscarPagina(texto, pagina: pagina),
                                onAbrirParty: () => _go(2),
                            ),
                            PartyScreen(
                                partyCode: _partyCode,
                                party: _party,
                                onCreate: _crearParty,
                                onJoin: _unirseParty,
                                onLeave: _salirDeParty,
                            ),
                            AmigosScreen(controlador: _amigos, onUnirse: _unirsePorAmigo, enParty: _party != null),
                            ProfileScreen(usuario: _usuario, onPerfilActualizado: _cargarUsuario),
                        ],
                    ),
                ),
                // The party screen has its own player; this one is the individual queue's.
                if (_party == null) _MiniPlayer(controlador: _miCola, onAbrir: _abrirMiCola),
            ],
        );

        if (compact) {
            return Scaffold(
                body: SafeArea(child: content),
                bottomNavigationBar: NavigationBar(
                    selectedIndex: _selectedIndex,
                    onDestinationSelected: _go,
                    destinations: [
                        for (final (i, item) in _items.indexed)
                        NavigationDestination(icon: _icono(i, item.icon), label: item.label),
                    ],
                ),
            );
        }

        return Scaffold(
            body: Row(
                children: [
                    _Sidebar(
                        icono: _icono,
                        items: _items,
                        selectedIndex: _selectedIndex,
                        onSelect: _go,
                        onLogout: _logout,
                        usuario: _usuario,
                    ),
                    Expanded(child: content),
                ],
            ),
        );
    }
}

class _Sidebar extends StatelessWidget {
    const _Sidebar({
        required this.icono,
        required this.items,
        required this.selectedIndex,
        required this.onSelect,
        required this.onLogout,
        this.usuario,
    });

    final UsuarioSesion? usuario;

    final List<({String? section, String label, IconData icon})> items;
    final Widget Function(int indice, IconData icono) icono;
    final int selectedIndex;
    final ValueChanged<int> onSelect;
    final VoidCallback onLogout;

    @override
    Widget build(BuildContext context) {
        return Container(
            width: 240,
            padding: const EdgeInsets.fromLTRB(12, 28, 12, 12),
            decoration: const BoxDecoration(
                color: AppColors.sidebar,
                border: Border(right: BorderSide(color: AppColors.border)),
            ),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12),
                    child: AppLogo(),
                ),
                const SizedBox(height: 16),
                for (var i = 0; i < items.length; i++) ...[
                    if (items[i].section != null)
                    Padding(
                        padding: const EdgeInsets.fromLTRB(16, 24, 16, 10),
                        child: Text(
                            items[i].section!.toUpperCase(),
                            style: const TextStyle(
                                color: AppColors.muted,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 2,
                            ),
                        ),
                    ),
                    _NavTile(
                    label: items[i].label,
                    icon: items[i].icon,
                    iconoConAviso: icono(i, items[i].icon),
                    selected: i == selectedIndex,
                    onTap: () => onSelect(i),
                    ),
                ],
                const Spacer(),
                _UserCard(onLogout: onLogout, usuario: usuario),
                ],
            ),
        );
    }
}

class _NavTile extends StatelessWidget {
    const _NavTile({
        required this.label,
        required this.icon,
        required this.iconoConAviso,
        required this.selected,
        required this.onTap,
    });

    final String label;
    final IconData icon;
    final Widget iconoConAviso;
    final bool selected;
    final VoidCallback onTap;

    @override
    Widget build(BuildContext context) {
        final color = selected ? Colors.white : const Color(0xFFD0D0E0);
        return Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Material(
                color: selected ? AppColors.primary.withValues(alpha: 0.18) : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
                child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: onTap,
                    child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        child: Row(
                            children: [
                                IconTheme(data: IconThemeData(size: 20, color: color), child: iconoConAviso),
                                const SizedBox(width: 12),
                                Expanded(
                                    child: Text(
                                        label,
                                        style: TextStyle(color: color, fontWeight: FontWeight.w500),
                                    ),
                                ),
                            ],
                        ),
                    ),
                ),
            ),
        );
    }
}

class _UserCard extends StatelessWidget {
    const _UserCard({required this.onLogout, this.usuario});

    final VoidCallback onLogout;
    final UsuarioSesion? usuario;

    @override
    Widget build(BuildContext context) {
        return Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: AppColors.surface,
                border: Border.all(color: AppColors.border),
                borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
                children: [
                    _Avatar(usuario: usuario),
                    const SizedBox(width: 10),
                    Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                                Text(
                                    usuario?.nombreUsuario ?? '',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                                ),
                                const SizedBox(height: 2),
                                ValueListenableBuilder<bool>(
                                    valueListenable: Red.instancia.conectado,
                                    builder: (context, conectado, _) => Row(
                                        children: [
                                            StatusDot(color: conectado ? AppColors.success : _sinConexion),
                                            const SizedBox(width: 6),
                                            Flexible(
                                                child: Text(
                                                    conectado ? 'Conectado' : 'Sin conexión',
                                                    style: const TextStyle(color: AppColors.muted, fontSize: 11),
                                                ),
                                            ),
                                        ],
                                    ),
                                ),
                            ],
                        ),
                    ),
                    IconButton(
                        tooltip: 'Cerrar sesión',
                        onPressed: onLogout,
                        icon: const Icon(Icons.logout, size: 20, color: AppColors.muted),
                    ),
                ],
            ),
        );
    }
}

class _Avatar extends StatelessWidget {
    const _Avatar({this.usuario});

    final UsuarioSesion? usuario;

    @override
    Widget build(BuildContext context) {
        return CircleAvatar(
            radius: 16,
            backgroundColor: AppColors.primary,
            child: Text(
                usuario?.iniciales ?? '',
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                ),
            ),
        );
    }
}

class _TopBar extends StatelessWidget {
    const _TopBar({
        required this.title,
        required this.partyCode,
        required this.onLogout,
        required this.amigos,
        required this.onAmigos,
        this.usuario,
    });

    final UsuarioSesion? usuario;
    final String title;
    final String? partyCode;
    final VoidCallback onLogout;
    final AmigosControlador amigos;
    final VoidCallback onAmigos;

    @override
    Widget build(BuildContext context) {
        final compact = isCompact(context);
        final code = partyCode;
        final campana = IconButton(
            tooltip: 'Invitaciones y solicitudes',
            onPressed: onAmigos,
            style: IconButton.styleFrom(
                side: const BorderSide(color: AppColors.border),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10),),
            ),
            icon: _ConPendientes(amigos: amigos, child: const Icon(Icons.notifications_none, size: 20)),
        );
        return Container(
            height: compact ? 64 : 80,
            padding: EdgeInsets.symmetric(horizontal: compact ? 16 : 36),
            decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: AppColors.border)),
            ),
            child: Row(
                children: [
                    if (!compact) ...[
                        const Text('PartyEars', style: TextStyle(color: AppColors.muted)),
                        const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 10),
                            child: Icon(Icons.chevron_right, size: 18, color: AppColors.muted),
                        ),
                    ],
                    Expanded(
                        child: Text(
                            title,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                    ),
                    if (code != null) ...[
                        _Pill(
                            onTap: () => copyPartyCode(context, code),
                            child: Row(
                                children: [
                                    const Icon(Icons.copy_outlined, size: 16),
                                    const SizedBox(width: 8),
                                    Text(code, style: const TextStyle(fontSize: 12)),
                                ],
                            ),
                        ),
                        const SizedBox(width: 12),
                    ],
                    if (compact) ...[
                        campana,
                        const SizedBox(width: 4),
                        IconButton(
                            tooltip: 'Cerrar sesión',
                            onPressed: onLogout,
                            icon: const Icon(Icons.logout, size: 20, color: AppColors.muted),
                        ),
                    ] else ...[
                        ValueListenableBuilder<bool>(
                            valueListenable: Red.instancia.conectado,
                            builder: (context, conectado, _) {
                                final color = conectado ? AppColors.success : _sinConexion;
                                return _Pill(
                                    color: color.withValues(alpha: 0.08),
                                    child: Row(
                                        children: [
                                            StatusDot(color: color),
                                            const SizedBox(width: 8),
                                            Text(
                                                conectado ? 'Servicios conectados' : 'No hay conexión',
                                                style: TextStyle(color: color, fontSize: 12),
                                            ),
                                        ],
                                    ),
                                );
                            },
                        ),
                        const SizedBox(width: 12),
                        campana,
                        const SizedBox(width: 12),
                        _Avatar(usuario: usuario),
                    ],
                ],
            ),
        );
    }
}

class _Pill extends StatelessWidget {
    const _Pill({required this.child, this.color = AppColors.surface, this.onTap});

    final Widget child;
    final Color color;
    final VoidCallback? onTap;

    @override
    Widget build(BuildContext context) {
        return Material(
            color: color,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: const BorderSide(color: AppColors.border),
            ),
            child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: child,
                ),
            ),
        );
    }
}

/// Barra inferior con la canción de la cola individual; al tocarla se abre la cola.
class _MiniPlayer extends StatelessWidget {
    const _MiniPlayer({required this.controlador, required this.onAbrir});

    final ControladorMiCola controlador;
    final VoidCallback onAbrir;

    @override
    Widget build(BuildContext context) {
        return ListenableBuilder(
            listenable: controlador,
            builder: (context, _) {
                final c = controlador;
                final recurso = c.reproduccion.recursoAudioId;
                final detalle = recurso == null ? null : c.detalleDe(recurso);
                final compact = isCompact(context);
                final totalMs = c.duracion.inMilliseconds;
                final progreso = totalMs > 0 ? (c.posicion.inMilliseconds / totalMs).clamp(0.0, 1.0) : 0.0;

                return Material(
                    color: AppColors.sidebar,
                    child: InkWell(
                        onTap: onAbrir,
                        child: Container(
                            height: 68,
                            padding: EdgeInsets.symmetric(horizontal: compact ? 16 : 24),
                            decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.border))),
                            child: Row(
                                children: [
                                    Expanded(
                                        child: Row(
                                            children: [
                                                AlbumCover(color: colorDePortada(detalle?.titulo ?? '')),
                                                const SizedBox(width: 14),
                                                Flexible(
                                                    child: Column(
                                                        mainAxisAlignment: MainAxisAlignment.center,
                                                        crossAxisAlignment: CrossAxisAlignment.start,
                                                        children: [
                                                            Text(
                                                                c.hayActual ? (detalle?.tituloConVariante ?? 'Canción') : 'Tu cola',
                                                                maxLines: 1,
                                                                overflow: TextOverflow.ellipsis,
                                                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                                                            ),
                                                            Text(
                                                                c.hayActual
                                                                    ? (detalle?.nombreArtistas ?? '')
                                                                    : '${c.pendientes.length} pendientes',
                                                                maxLines: 1,
                                                                overflow: TextOverflow.ellipsis,
                                                                style: const TextStyle(color: AppColors.muted, fontSize: 11),
                                                            ),
                                                        ],
                                                    ),
                                                ),
                                            ],
                                        ),
                                    ),
                                    IconButton.filled(
                                        tooltip: c.sonando ? 'Pausar' : 'Reproducir',
                                        onPressed: c.ocupado || (!c.hayActual && c.pendientes.isEmpty) ? null : c.alternar,
                                        icon: Icon(c.sonando ? Icons.pause : Icons.play_arrow, size: 18),
                                    ),
                                    IconButton(
                                        tooltip: 'Saltar',
                                        onPressed: c.ocupado || !c.hayActual ? null : c.saltar,
                                        icon: const Icon(Icons.skip_next_outlined),
                                    ),
                                    if (!compact) ...[
                                        const SizedBox(width: 24),
                                        SizedBox(
                                            width: 300,
                                            child: LinearProgressIndicator(
                                                value: progreso,
                                                minHeight: 4,
                                                color: AppColors.primaryLight,
                                                backgroundColor: AppColors.border,
                                                borderRadius: BorderRadius.circular(2),
                                            ),
                                        ),
                                        const Spacer(),
                                    ],
                                ],
                            ),
                        ),
                    ),
                );
            },
        );
    }
}


class _ConPendientes extends StatelessWidget {
    const _ConPendientes({required this.amigos, required this.child});

    final AmigosControlador amigos;
    final Widget child;

    @override
    Widget build(BuildContext context) => ListenableBuilder(
        listenable: amigos,
        builder: (context, _) => Badge(
            isLabelVisible: amigos.pendientes > 0,
            label: Text('${amigos.pendientes}'),
            child: child,
        ),
    );
}
