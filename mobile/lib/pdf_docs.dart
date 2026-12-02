// Documentos PDF: recibo de planilla y reporte de producción para el cliente.
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'calc.dart';
import 'models.dart';
import 'plant_report.dart';
import 'theme.dart';
import 'widgets.dart' show numText;

const _yellow = PdfColor.fromInt(0xFFF5B800);
const _dark = PdfColor.fromInt(0xFF15191C);
const _gray = PdfColor.fromInt(0xFF6B7276);
const _line = PdfColor.fromInt(0xFFDDDFE0);

// Logo de Orvexa (mismo dibujo que brand/svg/): sobre papel blanco va en negro.
const _symbolSvg =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256"><g fill="#080A0B">'
    '<path d="M84 6H172A56 56 0 0 1 228 62V150A56 56 0 0 1 172 206H150V162H172A12 12 0 0 0 184 150V62A12 12 0 0 0 '
    '172 50H84A12 12 0 0 0 72 62V150A12 12 0 0 0 84 162H106V206H84A56 56 0 0 1 28 150V62A56 56 0 0 1 84 6Z"/>'
    '<path d="M116 86H140V234L128 250L116 234Z"/></g></svg>';
const _wordmarkSvg =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 654 100"><g fill="#080A0B" fill-rule="evenodd">'
    '<path d="M28 0H70A28 28 0 0 1 98 28V72A28 28 0 0 1 70 100H28A28 28 0 0 1 0 72V28A28 28 0 0 1 28 0Z'
    'M28 22A6 6 0 0 0 22 28V72A6 6 0 0 0 28 78H70A6 6 0 0 0 76 72V28A6 6 0 0 0 70 22Z"/>'
    '<path transform="translate(112 0)" d="M0 0H66A28 28 0 0 1 94 28V36A28 28 0 0 1 66 64H62L94 100H66L35 64H22V100H0Z'
    'M22 22V42H66A6 6 0 0 0 72 36V28A6 6 0 0 0 66 22Z"/>'
    '<path transform="translate(218 0)" d="M0 0H24L48 72L72 0H96L62 100H34Z"/>'
    '<path transform="translate(328 0)" d="M0 0H86V22H22V39H76V61H22V78H86V100H0Z"/>'
    '<path transform="translate(428 0)" d="M0 0H27L48 32L69 0H96L62 50L96 100H69L48 68L27 100H0L34 50Z"/>'
    '<path transform="translate(538 0)" d="M34 0H62L96 100H72L65 80H31L24 100H0ZM36 61H60L48 25Z"/>'
    '</g></svg>';

pw.Widget _header(String title, String subtitle) => pw.Container(
  padding: const pw.EdgeInsets.only(bottom: 12),
  decoration: const pw.BoxDecoration(
    border: pw.Border(bottom: pw.BorderSide(color: _yellow, width: 3)),
  ),
  child: pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.end,
    children: [
      pw.SvgImage(svg: _symbolSvg, width: 34, height: 34),
      pw.SizedBox(width: 10),
      pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SvgImage(svg: _wordmarkSvg, height: 16),
          pw.SizedBox(height: 4),
          pw.Text(
            'HEAVY MACHINERY & INFRASTRUCTURE',
            style: const pw.TextStyle(fontSize: 7, color: _gray, letterSpacing: 1.5),
          ),
        ],
      ),
      pw.Spacer(),
      pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: [
          pw.Text(title, style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
          pw.Text(subtitle, style: const pw.TextStyle(fontSize: 9, color: _gray)),
        ],
      ),
    ],
  ),
);

pw.Widget _kv(String k, String v, {bool bold = false, PdfColor? color}) => pw.Padding(
  padding: const pw.EdgeInsets.symmetric(vertical: 3),
  child: pw.Row(
    children: [
      pw.Expanded(
        child: pw.Text(k, style: pw.TextStyle(fontSize: 10, fontWeight: bold ? pw.FontWeight.bold : null)),
      ),
      pw.Text(
        v,
        style: pw.TextStyle(fontSize: bold ? 12 : 10, fontWeight: bold ? pw.FontWeight.bold : null, color: color),
      ),
    ],
  ),
);

/// Recibo de pago de planilla para una persona.
Future<Uint8List> payrollReceiptPdf(
  PayrollPayment p,
  PayrollPeriod period, {
  List<PayrollAdjustment> adjustments = const [],
  String? projectName,
}) async {
  final doc = pw.Document(title: 'Recibo ${p.personName}', author: 'ORVEXA');
  final roleLabel = p.role == 'ayudante' ? 'Ayudante' : (p.role == 'admin' ? 'Administrador' : 'Operador');
  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.letter,
      margin: const pw.EdgeInsets.all(40),
      build: (c) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          _header('RECIBO DE PAGO', 'Periodo ${fecha(period.start)} al ${fecha(period.end)}'),
          pw.SizedBox(height: 20),
          _kv('Nombre', p.personName, bold: true),
          _kv('Puesto', roleLabel),
          if (projectName != null) _kv('Proyecto', projectName),
          _kv('Fecha de pago', fecha(period.paidAt ?? DateTime.now())),
          pw.SizedBox(height: 16),
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: _line),
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Column(
              children: [
                _kv('Días trabajados', '${p.days}'),
                _kv('Salario por días', quetzal(p.gross)),
                if (p.bonuses > 0) _kv('(+) Bonos', quetzal(p.bonuses)),
                if (p.advances > 0) _kv('(-) Adelantos', quetzal(p.advances)),
                if (p.deductions > 0) _kv('(-) Descuentos', quetzal(p.deductions)),
                pw.Divider(color: _line),
                _kv('TOTAL A RECIBIR', quetzal(p.net), bold: true),
              ],
            ),
          ),
          if (adjustments.isNotEmpty) ...[
            pw.SizedBox(height: 14),
            pw.Text('Detalle de ajustes', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
            for (final a in adjustments)
              _kv(
                '${fecha(a.date)} - ${adjustmentKindLabels[a.kind]}${(a.note ?? '').isNotEmpty ? ': ${a.note}' : ''}',
                quetzal(a.amount),
              ),
          ],
          pw.Spacer(),
          pw.Row(
            children: [
              pw.Expanded(child: _signature('Recibí conforme')),
              pw.SizedBox(width: 40),
              pw.Expanded(child: _signature('Entregado por ORVEXA')),
            ],
          ),
          pw.SizedBox(height: 10),
          pw.Text('Generado con ORVEXA Operaciones', style: const pw.TextStyle(fontSize: 7, color: _gray)),
        ],
      ),
    ),
  );
  return doc.save();
}

pw.Widget _signature(String label) => pw.Column(
  children: [
    pw.Container(height: 1, color: PdfColors.black),
    pw.SizedBox(height: 4),
    pw.Text(label, style: const pw.TextStyle(fontSize: 9, color: _gray)),
  ],
);

/// Reporte de producción por rango de fechas para el cliente.
Future<Uint8List> clientReportPdf({
  required Project project,
  required List<DailyReport> reports, // ya filtrados por proyecto
  required Map<String, Machine> machines,
  required DateTime from,
  required DateTime to,
  required int unitsToDate, // acumulado del proyecto hasta "to"
  bool includeAmounts = false,
  bool includeNotes = true, // el cliente no ve las notas internas del operador
  CompanyInfo company = const CompanyInfo(),
}) async {
  final rs =
      reports.where((r) => !dayOnly(r.date).isBefore(dayOnly(from)) && !dayOnly(r.date).isAfter(dayOnly(to))).toList()
        ..sort((a, b) => a.date.compareTo(b.date));
  final units = rs.fold<int>(0, (a, r) => a + r.units);
  final days = rs.map((r) => dateKey(r.date)).toSet().length;
  final down = downtimeSummary(rs);
  final progress = project.totalUnits <= 0 ? null : unitsToDate / project.totalUnits;
  final amount = rs.fold<double>(0, (a, r) => a + reportRevenue(r, project));

  final doc = pw.Document(title: 'Reporte ${project.name}', author: 'ORVEXA');
  final headers = [
    'Fecha',
    'Máquina',
    project.perUnit ? 'Incas' : 'Unid.',
    'Horas',
    'Paro',
    if (includeNotes) 'Observaciones',
  ];
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.letter,
      margin: const pw.EdgeInsets.all(36),
      header: (c) => c.pageNumber == 1
          ? _header('REPORTE DE PRODUCCIÓN', '${fecha(from)} al ${fecha(to)}')
          : pw.Text(
              '${project.name} - ${fecha(from)} al ${fecha(to)}',
              style: const pw.TextStyle(fontSize: 8, color: _gray),
            ),
      footer: (c) => companyFooter(company, c.pageNumber, c.pagesCount),
      build: (c) => [
        pw.SizedBox(height: 14),
        pw.Text(project.name, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
        if ((project.client ?? '').isNotEmpty)
          pw.Text('Cliente: ${project.client}', style: const pw.TextStyle(fontSize: 10)),
        if ((project.location ?? '').isNotEmpty)
          pw.Text('Ubicación: ${project.location}', style: const pw.TextStyle(fontSize: 10)),
        pw.SizedBox(height: 14),
        pw.Row(
          children: [
            _box('${project.perUnit ? 'Incas' : 'Unidades'} en el periodo', number(units)),
            _box('Días trabajados', '$days'),
            _box('Promedio diario', days == 0 ? '-' : number((units / days).round())),
            if (progress != null) _box('Avance total', '${(progress * 100).toStringAsFixed(1)}%'),
            if (includeAmounts) _box('Monto del periodo', money(amount)),
          ],
        ),
        if (progress != null) ...[
          pw.SizedBox(height: 8),
          pw.Text(
            'Acumulado: ${number(unitsToDate)} de ${number(project.totalUnits)} ${project.unitName}',
            style: const pw.TextStyle(fontSize: 9, color: _gray),
          ),
          pw.SizedBox(height: 4),
          pw.Stack(
            children: [
              pw.Container(
                height: 6,
                decoration: pw.BoxDecoration(color: _line, borderRadius: pw.BorderRadius.circular(3)),
              ),
              pw.Container(
                height: 6,
                width: 540 * progress.clamp(0, 1),
                decoration: pw.BoxDecoration(color: _yellow, borderRadius: pw.BorderRadius.circular(3)),
              ),
            ],
          ),
        ],
        pw.SizedBox(height: 16),
        pw.TableHelper.fromTextArray(
          headers: headers,
          data: [
            for (final r in rs)
              [
                fechaCorta(r.date),
                machines[r.machineId]?.name ?? '',
                number(r.units),
                r.hours == null ? '' : numText(r.hours),
                r.hasDowntime ? '${numText(r.downtimeHours)} h ${downtimeReasonLabels[r.downtimeReason] ?? ''}' : '',
                if (includeNotes) r.notes ?? '',
              ],
            [
              'TOTAL',
              '',
              number(units),
              '',
              down.totalHours > 0 ? '${numText(down.totalHours)} h' : '',
              if (includeNotes) '',
            ],
          ],
          headerStyle: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
          headerDecoration: const pw.BoxDecoration(color: _dark),
          cellStyle: const pw.TextStyle(fontSize: 8),
          cellAlignments: {2: pw.Alignment.centerRight, 3: pw.Alignment.centerRight},
          columnWidths: {
            0: const pw.FixedColumnWidth(48),
            1: const pw.FlexColumnWidth(2),
            2: const pw.FixedColumnWidth(40),
            3: const pw.FixedColumnWidth(36),
            4: const pw.FlexColumnWidth(2),
            if (includeNotes) 5: const pw.FlexColumnWidth(3),
          },
          oddRowDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFF6F7F7)),
          border: null,
        ),
        if (down.lines.isNotEmpty) ...[
          pw.SizedBox(height: 16),
          pw.Text('Paros en el periodo', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 4),
          for (final l in down.lines)
            _kv('${downtimeReasonLabels[l.reason]}  (${l.days} día${l.days == 1 ? '' : 's'})', '${numText(l.hours)} h'),
          if (down.clientHours > 0)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 6),
              child: pw.Text(
                'Horas no atribuibles a ORVEXA (atraso del cliente / falta de material): ${numText(down.clientHours)} h',
                style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
              ),
            ),
        ],
        pw.SizedBox(height: 20),
        pw.Text('Generado el ${fecha(DateTime.now())}', style: const pw.TextStyle(fontSize: 7, color: _gray)),
      ],
    ),
  );
  return doc.save();
}

/// Pie de página con los datos de la empresa (en todas las páginas).
pw.Widget companyFooter(CompanyInfo c, int page, int pages) {
  pw.Widget col(List<String?> lines, {bool firstBold = false, pw.CrossAxisAlignment? align}) {
    final ls = lines.whereType<String>().toList();
    return pw.Column(
      crossAxisAlignment: align ?? pw.CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < ls.length; i++)
          pw.Text(
            ls[i],
            style: pw.TextStyle(
              fontSize: 7.5,
              color: i == 0 && firstBold ? PdfColors.black : _gray,
              fontWeight: i == 0 && firstBold ? pw.FontWeight.bold : null,
            ),
          ),
      ],
    );
  }

  return pw.Container(
    margin: const pw.EdgeInsets.only(top: 12),
    padding: const pw.EdgeInsets.only(top: 8),
    decoration: const pw.BoxDecoration(
      border: pw.Border(top: pw.BorderSide(color: _yellow, width: 2)),
    ),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(
          flex: 3,
          child: col([c.companyName, c.legalName, if (c.nit != null) 'NIT ${c.nit}'], firstBold: true),
        ),
        pw.Expanded(flex: 3, child: col([c.address])),
        pw.Expanded(flex: 3, child: col([if (c.phone != null) 'Tel. ${c.phone}', c.email, c.website])),
        pw.Text('Página $page de $pages', style: const pw.TextStyle(fontSize: 7.5, color: _gray)),
      ],
    ),
  );
}

pw.Widget _box(String label, String value) => pw.Expanded(
  child: pw.Container(
    margin: const pw.EdgeInsets.only(right: 6),
    padding: const pw.EdgeInsets.all(8),
    decoration: pw.BoxDecoration(
      border: pw.Border.all(color: _line),
      borderRadius: pw.BorderRadius.circular(4),
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(label, style: const pw.TextStyle(fontSize: 7, color: _gray)),
        pw.SizedBox(height: 2),
        pw.Text(value, style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
      ],
    ),
  ),
);

/// Avance de la planta: totales contra lo que falta, por grupo y por día.
Future<Uint8List> plantProgressPdf(PlantSummary s) async {
  final p = s.data.plant;
  // Sin marca de Orvexa: este informe lo manda el encargado.
  final doc = pw.Document(title: 'Avance ${p.name}');
  pw.Widget cell(String t, {bool bold = false, bool right = false}) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 4),
    child: pw.Text(
      t,
      textAlign: right ? pw.TextAlign.right : pw.TextAlign.left,
      style: pw.TextStyle(fontSize: 9, fontWeight: bold ? pw.FontWeight.bold : null),
    ),
  );
  pw.TableRow head(List<String> cols) => pw.TableRow(
    decoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFF2F3F3)),
    children: [for (final (i, c) in cols.indexed) cell(c, bold: true, right: i > 0)],
  );
  String pct(int done, int total) => total > 0 ? '${(s.pct(done, total) * 100).toStringAsFixed(1)} %' : 'sin total';
  String of(int done, int total) => total > 0 ? '${number(done)} de ${number(total)}' : number(done);
  const border = pw.TableBorder(horizontalInside: pw.BorderSide(color: _line));

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.letter,
      margin: const pw.EdgeInsets.all(40),
      header: (c) => c.pageNumber == 1
          ? pw.Container(
              padding: const pw.EdgeInsets.only(bottom: 10),
              decoration: const pw.BoxDecoration(
                border: pw.Border(bottom: pw.BorderSide(color: _dark, width: 1.5)),
              ),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Expanded(
                    child: pw.Text(p.name, style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text('AVANCE DE PLANTA', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
                      pw.Text(
                        s.firstDay == null ? 'Sin registros' : 'Del ${fecha(s.firstDay)} al ${fecha(s.generatedAt)}',
                        style: const pw.TextStyle(fontSize: 9, color: _gray),
                      ),
                    ],
                  ),
                ],
              ),
            )
          : pw.SizedBox(),
      footer: (c) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text(
          'Generado el ${fecha(s.generatedAt)} · página ${c.pageNumber} de ${c.pagesCount}',
          style: const pw.TextStyle(fontSize: 7, color: _gray),
        ),
      ),
      build: (c) => [
        pw.SizedBox(height: 16),
        pw.Row(
          children: [
            _box('ESTRUCTURAS · ${pct(s.structures, p.totalStructures)}', of(s.structures, p.totalStructures)),
            _box('PANELES · ${pct(s.panels, p.totalPanels)}', of(s.panels, p.totalPanels)),
          ],
        ),
        pw.SizedBox(height: 6),
        pw.Row(
          children: [
            _box('TRABAJO HECHO', quetzal(s.amount)),
            _box('PAGADO', quetzal(s.paid)),
            _box('POR PAGAR', quetzal(s.pending)),
          ],
        ),
        pw.SizedBox(height: 18),
        pw.Text('Por grupo', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 6),
        pw.Table(
          border: border,
          columnWidths: const {
            0: pw.FlexColumnWidth(3),
            1: pw.FlexColumnWidth(1),
            2: pw.FlexColumnWidth(1.4),
            3: pw.FlexColumnWidth(1.4),
            4: pw.FlexColumnWidth(1.8),
          },
          children: [
            head(['Grupo', 'Días', 'Estructuras', 'Paneles', 'Monto']),
            for (final g in s.byCrew)
              pw.TableRow(
                children: [
                  cell((g.crew?.leader ?? '').isEmpty ? g.name : '${g.name} (${g.crew!.leader})'),
                  cell('${g.days}', right: true),
                  cell(number(g.structures), right: true),
                  cell(number(g.panels), right: true),
                  cell(quetzal(g.amount), right: true),
                ],
              ),
            pw.TableRow(
              children: [
                cell('TOTAL', bold: true),
                cell(''),
                cell(number(s.structures), bold: true, right: true),
                cell(number(s.panels), bold: true, right: true),
                cell(quetzal(s.amount), bold: true, right: true),
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 18),
        pw.Text('Por día', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 6),
        pw.Table(
          border: border,
          columnWidths: const {
            0: pw.FlexColumnWidth(3),
            1: pw.FlexColumnWidth(1.4),
            2: pw.FlexColumnWidth(1.4),
            3: pw.FlexColumnWidth(1.8),
          },
          children: [
            head(['Fecha', 'Estructuras', 'Paneles', 'Monto']),
            for (final day in s.byDay.reversed)
              pw.TableRow(
                children: [
                  cell(fecha(day.day)),
                  cell(number(day.structures), right: true),
                  cell(number(day.panels), right: true),
                  cell(quetzal(day.amount), right: true),
                ],
              ),
          ],
        ),
      ],
    ),
  );
  return doc.save();
}
