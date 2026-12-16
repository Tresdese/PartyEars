import 'package:flutter/material.dart';

import '../../../core/network/red.dart';
import '../../../core/theme/app_theme.dart';
import '../data/estadisticas.dart';

const _meses = [
  'ene',
  'feb',
  'mar',
  'abr',
  'may',
  'jun',
  'jul',
  'ago',
  'sep',
  'oct',
  'nov',
  'dic',
];

String fechaCorta(DateTime d) => '${d.day} ${_meses[d.month - 1]}';

/// Tus estadísticas (P-09, CU-29).
class EstadisticasScreen extends StatefulWidget {
  const EstadisticasScreen({super.key, this.cargar});

  /// Para pruebas; por defecto pregunta al servidor.
  final Future<Estadisticas> Function()? cargar;

  @override
  State<EstadisticasScreen> createState() => _EstadisticasScreenState();
}

class _EstadisticasScreenState extends State<EstadisticasScreen> {
  late Future<Estadisticas> _futuro = _cargar();

  Future<Estadisticas> _cargar() =>
      (widget.cargar ?? EstadisticasService(Red.instancia.api).consultar)();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Tus estadísticas')),
      body: FutureBuilder<Estadisticas>(
        future: _futuro,
        builder: (context, estado) {
          if (estado.hasError) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('No fue posible cargar tus estadísticas'),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => setState(() {
                      _futuro = _cargar();
                    }),
                    child: const Text('Reintentar'),
                  ),
                ],
              ),
            );
          }
          final datos = estado.data;
          if (datos == null) {
            return const Center(child: CircularProgressIndicator());
          }
          return ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  _Cifra(valor: datos.hoy.canciones, etiqueta: 'Canciones hoy'),
                  _Cifra(
                    valor: datos.mes.canciones,
                    etiqueta: 'Canciones este mes',
                  ),
                  _Cifra(
                    valor: datos.mes.minutos,
                    etiqueta: 'Minutos este mes',
                  ),
                ],
              ),
              if (datos.sinEscuchas)
                const Padding(
                  padding: EdgeInsets.only(top: 24),
                  child: Text(
                    'Todavía no hay canciones escuchadas en este periodo.',
                    style: TextStyle(color: AppColors.muted),
                  ),
                )
              else ...[
                const SizedBox(height: 32),
                Text(
                  'Últimos 30 días',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                _Actividad(dias: datos.porDia),
                const SizedBox(height: 32),
                Text(
                  'Lo más escuchado del mes',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                for (final (i, c) in datos.topCanciones.indexed)
                  ListTile(
                    leading: Text(
                      '${i + 1}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    title: Text(c.titulo ?? 'Canción no disponible'),
                    subtitle: c.artistas.isEmpty
                        ? null
                        : Text(c.artistas.join(', ')),
                    trailing: Text(c.veces == 1 ? '1 vez' : '${c.veces} veces'),
                  ),
                if (datos.topArtistas.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    'Artistas del mes',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  for (final a in datos.topArtistas)
                    ListTile(
                      leading: const Icon(Icons.person_outline),
                      title: Text(a.nombre),
                      trailing: Text(
                        a.veces == 1 ? '1 canción' : '${a.veces} canciones',
                      ),
                    ),
                ],
              ],
            ],
          );
        },
      ),
    );
  }
}

class _Cifra extends StatelessWidget {
  const _Cifra({required this.valor, required this.etiqueta});

  final int valor;
  final String etiqueta;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 160,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$valor',
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            etiqueta,
            style: const TextStyle(color: AppColors.muted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

/// Una barra por día; cada una dice su cifra a los lectores de pantalla (RNF-10).
class _Actividad extends StatelessWidget {
  const _Actividad({required this.dias});

  final List<({DateTime fecha, int canciones})> dias;

  @override
  Widget build(BuildContext context) {
    final maximo = dias.fold(1, (m, d) => d.canciones > m ? d.canciones : m);
    return Column(
      children: [
        SizedBox(
          height: 120,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final d in dias)
                Expanded(
                  child: Tooltip(
                    message:
                        '${fechaCorta(d.fecha)}: ${d.canciones} ${d.canciones == 1 ? 'canción' : 'canciones'}',
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 1.5),
                      // A sliver even on zero days, so the axis reads as 30 days.
                      height: 2 + 118 * d.canciones / maximo,
                      decoration: BoxDecoration(
                        color: d.canciones == 0
                            ? AppColors.border
                            : AppColors.primaryLight,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              fechaCorta(dias.first.fecha),
              style: const TextStyle(color: AppColors.muted, fontSize: 12),
            ),
            Text(
              fechaCorta(dias.last.fecha),
              style: const TextStyle(color: AppColors.muted, fontSize: 12),
            ),
          ],
        ),
      ],
    );
  }
}
