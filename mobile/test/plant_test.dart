import 'package:flutter_test/flutter_test.dart';
import 'package:orvexa_app/plant.dart';

void main() {
  CrewReport r(String crew, int day, int s, int p, double price) => CrewReport(
    id: '$crew$day',
    crewId: crew,
    date: DateTime(2026, 11, day),
    structures: s,
    panels: p,
    amount: s * price + p * 3,
  );
  final crews = [
    Crew(id: 'g1', name: 'Grupo 1', leader: 'Pedro', active: true),
    Crew(id: 'g2', name: 'Grupo 2', active: true),
  ];
  final reports = [r('g1', 3, 10, 200, 15), r('g2', 3, 8, 150, 15), r('g1', 4, 12, 0, 15), r('g1', 6, 5, 100, 20)];

  test('sin pagos: se debe todo desde el primer registro', () {
    final d = PlantData(plant: Plant.empty, crews: crews, reports: reports, payouts: []);
    expect(d.nextPayStart, DateTime(2026, 11, 3));
    final lines = d.pending(DateTime(2026, 11, 4));
    expect(lines.map((l) => l.crewName), ['Grupo 1', 'Grupo 2']);
    expect(lines.first.amount, 750 + 180); // del 3 y del 4, con el precio de cada día
    expect(lines.first.days, 2);
    expect(lines.last.amount, 120 + 450);
    expect(d.structuresDone, 35);
    expect(d.panelsDone, 450);
  });

  test('después de un pago: solo lo posterior y los días pagados quedan cerrados', () {
    final d = PlantData(
      plant: Plant.empty,
      crews: crews,
      reports: reports,
      payouts: [CrewPayout(id: 'p', start: DateTime(2026, 11, 3), end: DateTime(2026, 11, 4), lines: [])],
    );
    expect(d.isPaid(DateTime(2026, 11, 4)), isTrue);
    expect(d.isPaid(DateTime(2026, 11, 5)), isFalse);
    expect(d.nextPayStart, DateTime(2026, 11, 5));
    final lines = d.pending(DateTime(2026, 11, 10));
    expect(lines.single.crewName, 'Grupo 1');
    expect(lines.single.amount, 5 * 20 + 300);
  });

  test('fecha estimada: ritmo de los últimos días y cuándo se termina', () {
    Plant plant(int total) =>
        Plant(name: 'P', totalStructures: total, totalPanels: 0, priceStructure: 15, pricePanel: 3);
    final d = PlantData(plant: plant(105), crews: crews, reports: reports, payouts: []);
    // 35 estructuras del 3 al 6 (4 días) = 8.75 por día; faltan 70 → 8 días.
    final e = d.estimate((r) => r.structures, 105, now: DateTime(2026, 11, 7))!; // hoy sin registro: mide hasta ayer
    expect(e.perDay, 8.75);
    expect(e.end, DateTime(2026, 11, 15));
    expect(d.estimate((r) => r.structures, 105, now: DateTime(2026, 11, 6))!.end, DateTime(2026, 11, 14));
    // Sin total, ya terminado o sin trabajo reciente: no hay estimado.
    expect(d.estimate((r) => r.structures, 0), isNull);
    expect(d.estimate((r) => r.structures, 35, now: DateTime(2026, 11, 7)), isNull);
    expect(d.estimate((r) => r.structures, 105, now: DateTime(2027, 3, 1)), isNull);
  });
}
