import 'package:flutter/material.dart';

import '../../calc.dart';
import '../../models.dart';
import '../../plant.dart';
import '../../theme.dart';
import '../../widgets.dart';
import '../plant/plant_home.dart';

/// Resumen de la planta en el Panel del admin: avance y lo que se debe a los grupos.
/// No se muestra si la planta todavía no tiene grupos o no se pudo cargar.
class PlantCard extends StatefulWidget {
  final Profile me;

  /// Para pruebas: de dónde salen los datos.
  final Future<PlantData> Function()? loader;
  const PlantCard({super.key, required this.me, this.loader});
  @override
  State<PlantCard> createState() => _PlantCardState();
}

class _PlantCardState extends State<PlantCard> {
  late Future<PlantData> _f = (widget.loader ?? PlantRepo.load)();

  @override
  Widget build(BuildContext context) => FutureBuilder<PlantData>(
    future: _f,
    builder: (context, snap) {
      final d = snap.data;
      if (d == null || d.crews.isEmpty) return const SizedBox.shrink();
      final today = dayOnly(DateTime.now());
      final owed = d.pending(today).fold<double>(0, (a, l) => a + l.amount);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionTitle('Planta'),
          Card(
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => PlantHome(me: widget.me, fromAdmin: true)),
                );
                if (mounted) {
                  setState(() {
                    _f = (widget.loader ?? PlantRepo.load)();
                  });
                }
              },
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.solar_power_outlined, color: Ox.yellow),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(d.plant.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                        ),
                        const Icon(Icons.chevron_right, color: Ox.lightGray),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _bar('Estructuras', d.structuresDone, d.plant.totalStructures),
                    _bar('Paneles', d.panelsDone, d.plant.totalPanels),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Expanded(
                          child: Text('Por pagar a los grupos', style: TextStyle(color: Ox.lightGray)),
                        ),
                        Text(
                          quetzal(owed),
                          style: TextStyle(fontWeight: FontWeight.w800, color: owed > 0 ? Ox.yellow : Ox.lightGray),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    },
  );

  Widget _bar(String label, int done, int total) {
    final pct = total > 0 ? (done / total).clamp(0.0, 1.0) : 0.0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(label, style: const TextStyle(fontSize: 13))),
              Text(
                total > 0 ? '${number(done)} de ${number(total)} · ${(pct * 100).toStringAsFixed(0)} %' : number(done),
                style: const TextStyle(fontSize: 13, color: Ox.lightGray),
              ),
            ],
          ),
          if (total > 0) ...[const SizedBox(height: 4), ProgressBar(pct)],
        ],
      ),
    );
  }
}
