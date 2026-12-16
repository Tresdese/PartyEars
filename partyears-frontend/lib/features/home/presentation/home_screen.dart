import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/common.dart';
import '../../../core/network/red.dart';
import '../../party/data/party_models.dart';
import '../../stats/data/estadisticas.dart';
import '../../stats/presentation/estadisticas_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.partyCode,
    required this.onOpenParty,
    required this.onExploreMusic,
    this.party,
    this.activa = true,
  });

  final String? partyCode;
  final PartyActual? party;
  final VoidCallback onOpenParty;
  final VoidCallback onExploreMusic;

  /// Whether the Home tab is showing: the listening summary reloads each time it comes back.
  final bool activa;

  @override
  Widget build(BuildContext context) {
    final compact = isCompact(context);
    final party = this.party;
    // party instead of the code alone: members get no code from the server (contract 4).
    final inParty = party != null || partyCode != null;
    final gap = compact ? 20.0 : 40.0;
    return ListView(
      padding: EdgeInsets.fromLTRB(gap, gap, gap, 32),
      children: [
        const PageHeader(
          eyebrow: 'Tu espacio musical',
          title: 'Bienvenido a PartyEars',
          subtitle: 'Tu música, tu gente y una sola experiencia compartida.',
        ),
        const SizedBox(height: 28),
        _HeroBanner(
          inParty: inParty,
          onOpenParty: onOpenParty,
          onExploreMusic: onExploreMusic,
        ),
        const SizedBox(height: 40),
        const Text('Tu escucha', style: _sectionStyle),
        const SizedBox(height: 16),
        _ResumenEscucha(compact: compact, activa: activa),
        if (party != null) ...[
          const SizedBox(height: 40),
          const Text('Un vistazo rápido', style: _sectionStyle),
          const SizedBox(height: 16),
          _Stats(compact: compact, party: party),
        ],
        if (inParty) ...[
          const SizedBox(height: 40),
          Row(
            children: [
              Expanded(
                child: Text(
                  party == null ? 'Tu party' : 'Tu party: ${party.nombre}',
                  style: _sectionStyle,
                ),
              ),
              TextButton(
                onPressed: onOpenParty,
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Ver Party'),
                    SizedBox(width: 6),
                    Icon(Icons.arrow_forward, size: 18),
                  ],
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

const _sectionStyle = TextStyle(fontSize: 18, fontWeight: FontWeight.w700);

final _cardDecoration = BoxDecoration(
  color: AppColors.surface,
  border: Border.all(color: AppColors.border),
  borderRadius: BorderRadius.circular(14),
);

class _HeroBanner extends StatelessWidget {
  const _HeroBanner({
    required this.inParty,
    required this.onOpenParty,
    required this.onExploreMusic,
  });

  final bool inParty;
  final VoidCallback onOpenParty;
  final VoidCallback onExploreMusic;

  @override
  Widget build(BuildContext context) {
    final compact = isCompact(context);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.4)),
        gradient: const LinearGradient(
          colors: [Color(0xFF241B42), Color(0xFF3B2C6B)],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -40,
            top: -60,
            child: Container(
              width: 420,
              height: 420,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.04),
              ),
            ),
          ),
          if (!compact)
            Positioned(
              right: 70,
              top: 0,
              bottom: 0,
              child: Center(
                child: Transform.rotate(
                  angle: -0.3,
                  child: const WaveBars(barWidth: 5, maxHeight: 110),
                ),
              ),
            ),
          Padding(
            padding: EdgeInsets.all(compact ? 24 : 40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (inParty) ...[
                  const StatusBadge(
                    label: 'Sala activa',
                    icon: Icons.volume_up_outlined,
                  ),
                  const SizedBox(height: 16),
                ],
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 500),
                  child: Text(
                    inParty
                        ? 'La música suena mejor cuando es compartida.'
                        : 'Crea o únete a una Party',
                    style: const TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                      height: 1.15,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Text(
                    inParty
                        ? 'Crea una party, invita a tus amigos y escuchen las '
                              'mismas canciones en tiempo real.'
                        : 'Crea una sala e invita a tus amigos con un código, '
                              'o ingresa con el código que te compartieron.',
                    style: const TextStyle(
                      color: Color(0xFFD0CDE0),
                      height: 1.4,
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    FilledButton(
                      onPressed: onOpenParty,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(inParty ? 'Ir a mi Party' : 'Crear o unirse'),
                          const SizedBox(width: 8),
                          const Icon(Icons.arrow_forward, size: 18),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: onExploreMusic,
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 18,
                        ),
                      ),
                      child: const Text('Explorar música'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Stats extends StatelessWidget {
  const _Stats({required this.compact, required this.party});

  final bool compact;
  final PartyActual party;

  @override
  Widget build(BuildContext context) {
    final cards = [
      _StatCard(
        icon: Icons.group_outlined,
        value: party.miembros.where((m) => m.conectado).length,
        label: 'Participantes conectados',
      ),
      _StatCard(
        icon: Icons.person_outline,
        value: party.miembros.length,
        label: 'Miembros de la party',
      ),
    ];
    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final card in cards)
            Padding(padding: const EdgeInsets.only(bottom: 12), child: card),
        ],
      );
    }
    return Row(
      children: [
        for (var i = 0; i < cards.length; i++) ...[
          if (i > 0) const SizedBox(width: 18),
          Expanded(child: cards[i]),
        ],
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final int value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: _cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20),
          const SizedBox(height: 12),
          Text(
            value.toString().padLeft(2, '0'),
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: const TextStyle(color: AppColors.muted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

/// Canciones de hoy y del mes (P-09); tocarla abre las estadísticas completas.
class _ResumenEscucha extends StatefulWidget {
  const _ResumenEscucha({required this.compact, required this.activa});

  final bool compact;
  final bool activa;

  @override
  State<_ResumenEscucha> createState() => _ResumenEscuchaState();
}

class _ResumenEscuchaState extends State<_ResumenEscucha> {
  Estadisticas? _datos;
  bool _fallo = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void didUpdateWidget(_ResumenEscucha anterior) {
    super.didUpdateWidget(anterior);
    if (widget.activa && !anterior.activa) _cargar();
  }

  Future<void> _cargar() async {
    try {
      final datos = await EstadisticasService(Red.instancia.api).consultar();
      if (mounted) {
        setState(() {
          _datos = datos;
          _fallo = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _fallo = true);
    }
  }

  Future<void> _abrir() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const EstadisticasScreen()));
    _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final datos = _datos;
    if (datos == null) {
      return _fallo
          ? Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text(
                  'No fue posible cargar tus estadísticas',
                  style: TextStyle(color: AppColors.muted),
                ),
                TextButton(onPressed: _cargar, child: const Text('Reintentar')),
              ],
            )
          : const SizedBox(
              height: 40,
              child: Center(child: CircularProgressIndicator()),
            );
    }
    final cards = [
      _StatCard(
        icon: Icons.today_outlined,
        value: datos.hoy.canciones,
        label: 'Canciones hoy',
      ),
      _StatCard(
        icon: Icons.calendar_month_outlined,
        value: datos.mes.canciones,
        label: 'Canciones este mes',
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.compact)
          for (final card in cards)
            Padding(padding: const EdgeInsets.only(bottom: 12), child: card)
        else
          Row(
            children: [
              for (var i = 0; i < cards.length; i++) ...[
                if (i > 0) const SizedBox(width: 18),
                Expanded(child: cards[i]),
              ],
            ],
          ),
        TextButton.icon(
          onPressed: _abrir,
          icon: const Icon(Icons.bar_chart),
          label: const Text('Ver tus estadísticas'),
        ),
      ],
    );
  }
}
