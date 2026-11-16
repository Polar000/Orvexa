// Reporte de avance de la planta (todo, desde el primer registro hasta hoy): en Excel y en PDF.

import 'dart:typed_data';

import 'calc.dart';
import 'plant.dart';
import 'xlsx.dart';

class CrewTotal {
  final Crew? crew;
  final String name;
  int days = 0, structures = 0, panels = 0;
  double amount = 0;
  CrewTotal(this.crew, this.name);
}

class DayTotal {
  final DateTime day;
  int structures = 0, panels = 0;
  double amount = 0;
  DayTotal(this.day);
}

/// Números del reporte: los usan el Excel y el PDF.
class PlantSummary {
  final PlantData data;
  final DateTime generatedAt;
  late final List<CrewTotal> byCrew;
  late final List<DayTotal> byDay; // del más antiguo al más reciente
  late final double amount; // generado (todo lo registrado)
  late final double paid;
  late final double pending;

  PlantSummary(this.data, {DateTime? now}) : generatedAt = now ?? DateTime.now() {
    final crews = <String, CrewTotal>{};
    final days = <DateTime, DayTotal>{};
    for (final r in data.reports) {
      final c = crews.putIfAbsent(
        r.crewId,
        () => CrewTotal(data.crewById[r.crewId], data.crewById[r.crewId]?.name ?? 'Grupo eliminado'),
      );
      if (r.structures > 0 || r.panels > 0) c.days++;
      c.structures += r.structures;
      c.panels += r.panels;
      c.amount += r.amount;
      final d = days.putIfAbsent(r.date, () => DayTotal(r.date));
      d.structures += r.structures;
      d.panels += r.panels;
      d.amount += r.amount;
    }
    byCrew = crews.values.toList()..sort((a, b) => a.name.compareTo(b.name));
    byDay = days.values.toList()..sort((a, b) => a.day.compareTo(b.day));
    amount = byCrew.fold(0.0, (a, c) => a + c.amount);
    paid = data.payouts.fold(0.0, (a, p) => a + p.total);
    pending = data.pending(dayOnly(generatedAt)).fold(0.0, (a, l) => a + l.amount);
  }

  int get structures => data.structuresDone;
  int get panels => data.panelsDone;
  double pct(int done, int total) => total > 0 ? done / total : 0;
  DateTime? get firstDay => byDay.isEmpty ? null : byDay.first.day;
}

/// Excel con cuatro hojas: Resumen, Por grupo, Por día y Detalle.
Uint8List plantProgressXlsx(PlantSummary s) {
  final d = s.data;
  final p = d.plant;
  const b = XBold.new;
  final detail = [...d.reports]
    ..sort((a, b) {
      final c = a.date.compareTo(b.date);
      return c != 0 ? c : (d.crewById[a.crewId]?.name ?? '').compareTo(d.crewById[b.crewId]?.name ?? '');
    });
  return buildXlsx([
    XSheet(
      'Resumen',
      [
        [b('Avance de ${p.name}')],
        ['Generado el', XDate(s.generatedAt)],
        if (s.firstDay != null) ['Desde', XDate(s.firstDay!)],
        [],
        [b(''), b('Hechas'), b('Total'), b('Avance'), b('Faltan')],
        [
          'Estructuras',
          s.structures,
          p.totalStructures,
          p.totalStructures > 0 ? '${(s.pct(s.structures, p.totalStructures) * 100).toStringAsFixed(1)} %' : '',
          p.totalStructures > 0 ? (p.totalStructures - s.structures).clamp(0, p.totalStructures) : '',
        ],
        [
          'Paneles',
          s.panels,
          p.totalPanels,
          p.totalPanels > 0 ? '${(s.pct(s.panels, p.totalPanels) * 100).toStringAsFixed(1)} %' : '',
          p.totalPanels > 0 ? (p.totalPanels - s.panels).clamp(0, p.totalPanels) : '',
        ],
        [],
        [b('Dinero')],
        ['Total del trabajo hecho', XMoney(s.amount)],
        ['Pagado a los grupos', XMoney(s.paid)],
        ['Por pagar', XMoney(s.pending)],
        [],
        ['Precio actual por estructura', XMoney(p.priceStructure)],
        ['Precio actual por panel', XMoney(p.pricePanel)],
      ],
      widths: [30, 14, 14, 12, 12],
    ),
    XSheet(
      'Por grupo',
      [
        [b('Grupo'), b('Jefe'), b('Días'), b('Estructuras'), b('Paneles'), b('Monto')],
        for (final c in s.byCrew) [c.name, c.crew?.leader ?? '', c.days, c.structures, c.panels, XMoney(c.amount)],
        [b('Total'), '', '', b(s.structures), b(s.panels), b(XMoney(s.amount))],
      ],
      widths: [20, 20, 8, 13, 12, 14],
    ),
    XSheet(
      'Por día',
      [
        [b('Fecha'), b('Estructuras'), b('Paneles'), b('Monto')],
        for (final day in s.byDay) [XDate(day.day), day.structures, day.panels, XMoney(day.amount)],
        [b('Total'), b(s.structures), b(s.panels), b(XMoney(s.amount))],
      ],
      widths: [13, 13, 12, 14],
    ),
    XSheet(
      'Detalle',
      [
        [b('Fecha'), b('Grupo'), b('Estructuras'), b('Paneles'), b('Monto'), b('Pagado'), b('Nota')],
        for (final r in detail)
          [
            XDate(r.date),
            d.crewById[r.crewId]?.name ?? 'Grupo eliminado',
            r.structures,
            r.panels,
            XMoney(r.amount),
            d.isPaid(r.date) ? 'Sí' : 'No',
            r.notes ?? '',
          ],
      ],
      widths: [13, 20, 13, 12, 14, 9, 36],
    ),
  ]);
}
