import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:orvexa_app/pdf_docs.dart';
import 'package:orvexa_app/plant.dart';
import 'package:orvexa_app/plant_report.dart';

void main() {
  setUpAll(() => initializeDateFormatting('es'));

  PlantData sample() {
    final crews = [
      for (var i = 1; i <= 6; i++)
        Crew(id: 'g$i', name: 'Grupo $i', leader: i.isEven ? 'Jefe $i' : null, active: i < 6),
    ];
    final reports = <CrewReport>[
      for (var day = 1; day <= 10; day++)
        for (var i = 1; i <= 5; i++)
          CrewReport(
            id: '$day-$i',
            crewId: 'g$i',
            date: DateTime(2026, 11, day),
            structures: 8 + i,
            panels: 150 + i * 10,
            amount: (8 + i) * 15.0 + (150 + i * 10) * 3.0,
          ),
    ];
    return PlantData(
      plant: Plant(
        name: 'Planta Solara & Asociados',
        totalStructures: 2000,
        totalPanels: 40000,
        priceStructure: 15,
        pricePanel: 3,
      ),
      crews: crews,
      reports: reports,
      payouts: [
        CrewPayout(
          id: 'p1',
          start: DateTime(2026, 11, 1),
          end: DateTime(2026, 11, 5),
          lines: [CrewPayoutLine(crewName: 'x', days: 5, structures: 1, panels: 1, amount: 1000)],
        ),
      ],
    );
  }

  test('resumen: totales por grupo, por día y dinero', () {
    final s = PlantSummary(sample(), now: DateTime(2026, 11, 10, 18));
    expect(s.byCrew.length, 5);
    expect(s.byDay.length, 10);
    expect(s.structures, 10 * (9 + 10 + 11 + 12 + 13));
    expect(s.byDay.first.day, DateTime(2026, 11, 1));
    expect(s.paid, 1000);
    // por pagar: del 6 al 10
    final perDay = s.byDay.first.amount;
    expect(s.pending, closeTo(perDay * 5, 0.001));
  });

  test('genera el Excel y el PDF', () async {
    final s = PlantSummary(sample(), now: DateTime(2026, 11, 10, 18));
    final xlsx = plantProgressXlsx(s);
    final zip = ZipDecoder().decodeBytes(xlsx);
    final names = zip.files.map((f) => f.name).toSet();
    expect(names, containsAll(['xl/workbook.xml', 'xl/styles.xml', 'xl/worksheets/sheet4.xml', '[Content_Types].xml']));
    final wb = String.fromCharCodes(zip.findFile('xl/workbook.xml')!.content);
    expect(wb, contains('name="Por grupo"'));
    final pdf = await plantProgressPdf(s);
    expect(pdf.length, greaterThan(1000));
    final out = Platform.environment['EXPORT_DIR'];
    if (out != null) {
      File('$out/avance.xlsx').writeAsBytesSync(xlsx);
      File('$out/avance.pdf').writeAsBytesSync(pdf);
    }
  });
}
