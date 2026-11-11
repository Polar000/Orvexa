// Generador mínimo de archivos de Excel (.xlsx): varias hojas con texto, números y fechas.
// Un .xlsx es un .zip con unos XML; así no hace falta otra librería.

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Celda con formato de fecha.
class XDate {
  final DateTime value;
  const XDate(this.value);
}

/// Celda en negrita (encabezados y totales).
class XBold {
  final Object? value;
  const XBold(this.value);
}

/// Celda con formato de dinero (Q #,##0.00).
class XMoney {
  final num value;
  const XMoney(this.value);
}

class XSheet {
  final String name;
  final List<List<Object?>> rows;
  final List<double> widths; // ancho de cada columna (en caracteres)
  XSheet(this.name, this.rows, {this.widths = const []});
}

String _esc(String s) =>
    s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');

String _col(int i) {
  var n = i + 1, s = '';
  while (n > 0) {
    final m = (n - 1) % 26;
    s = String.fromCharCode(65 + m) + s;
    n = (n - 1) ~/ 26;
  }
  return s;
}

// Estilos: 0 normal, 1 negrita, 2 fecha, 3 dinero, 4 dinero en negrita.
String _cell(String ref, Object? v) {
  var style = 0;
  var value = v;
  if (value is XBold) {
    style = 1;
    value = value.value;
    if (value is XMoney) return _num(ref, value.value, 4);
  }
  if (value == null) return '';
  if (value is XMoney) return _num(ref, value.value, 3);
  if (value is XDate) {
    final d = DateTime.utc(value.value.year, value.value.month, value.value.day);
    final serial = d.difference(DateTime.utc(1899, 12, 30)).inDays;
    return _num(ref, serial, 2);
  }
  if (value is num) return _num(ref, value, style);
  return '<c r="$ref" t="inlineStr"${style > 0 ? ' s="$style"' : ''}><is><t xml:space="preserve">${_esc(value.toString())}</t></is></c>';
}

String _num(String ref, num v, int style) => '<c r="$ref"${style > 0 ? ' s="$style"' : ''}><v>$v</v></c>';

String _sheetXml(XSheet s) {
  final b = StringBuffer(
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">',
  );
  if (s.widths.isNotEmpty) {
    b.write('<cols>');
    for (var i = 0; i < s.widths.length; i++) {
      b.write('<col min="${i + 1}" max="${i + 1}" width="${s.widths[i]}" customWidth="1"/>');
    }
    b.write('</cols>');
  }
  b.write('<sheetData>');
  for (var r = 0; r < s.rows.length; r++) {
    b.write('<row r="${r + 1}">');
    for (var c = 0; c < s.rows[r].length; c++) {
      b.write(_cell('${_col(c)}${r + 1}', s.rows[r][c]));
    }
    b.write('</row>');
  }
  b.write('</sheetData></worksheet>');
  return b.toString();
}

const _styles =
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
    '<numFmts count="2"><numFmt numFmtId="164" formatCode="dd/mm/yyyy"/>'
    '<numFmt numFmtId="165" formatCode="&quot;Q&quot;#,##0.00"/></numFmts>'
    '<fonts count="2"><font><sz val="11"/><name val="Calibri"/></font>'
    '<font><b/><sz val="11"/><name val="Calibri"/></font></fonts>'
    '<fills count="2"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills>'
    '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>'
    '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
    '<cellXfs count="5">'
    '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
    '<xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1"/>'
    '<xf numFmtId="164" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
    '<xf numFmtId="165" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
    '<xf numFmtId="165" fontId="1" fillId="0" borderId="0" xfId="0" applyNumberFormat="1" applyFont="1"/>'
    '</cellXfs>'
    '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>'
    '</styleSheet>';

/// Arma el .xlsx con las hojas dadas.
Uint8List buildXlsx(List<XSheet> sheets) {
  final files = <String, String>{
    '[Content_Types].xml':
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
        '${[for (var i = 1; i <= sheets.length; i++) '<Override PartName="/xl/worksheets/sheet$i.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'].join()}'
        '</Types>',
    '_rels/.rels':
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
        '</Relationships>',
    'xl/workbook.xml':
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>'
        '${[for (var i = 0; i < sheets.length; i++) '<sheet name="${_esc(sheets[i].name)}" sheetId="${i + 1}" r:id="rId${i + 1}"/>'].join()}'
        '</sheets></workbook>',
    'xl/_rels/workbook.xml.rels':
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '${[for (var i = 1; i <= sheets.length; i++) '<Relationship Id="rId$i" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet$i.xml"/>'].join()}'
        '<Relationship Id="rId${sheets.length + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
        '</Relationships>',
    'xl/styles.xml': _styles,
    for (var i = 0; i < sheets.length; i++) 'xl/worksheets/sheet${i + 1}.xml': _sheetXml(sheets[i]),
  };
  final archive = Archive();
  files.forEach((name, content) => archive.addFile(ArchiveFile.bytes(name, utf8.encode(content))));
  return Uint8List.fromList(ZipEncoder().encode(archive));
}
