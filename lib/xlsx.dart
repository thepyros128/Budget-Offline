/// Petit générateur de classeurs Excel (.xlsx), sans dépendance externe.
/// Textes alignés à gauche (lecture de droite à gauche pour l'hébreu),
/// montants numériques au format « #,##0.00 ₪ ».
library;

import 'dart:convert';
import 'dart:typed_data';

class XCell {
  final Object? value; // String, int (agorot -> converti par l'appelant), double, null
  final bool bold;
  final bool money;
  final bool header;
  const XCell(this.value, {this.bold = false, this.money = false, this.header = false});
}

class XSheet {
  final String name;
  final List<List<XCell>> rows = [];
  final List<double> widths;
  XSheet(this.name, {this.widths = const [34, 20]});
  void add(List<XCell> row) => rows.add(row);
  void blank() => rows.add(const []);
}

String _esc(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

String _col(int i) {
  var n = i + 1, s = '';
  while (n > 0) {
    final r = (n - 1) % 26;
    s = String.fromCharCode(65 + r) + s;
    n = (n - 1) ~/ 26;
  }
  return s;
}

String _sheetName(String n) {
  var s = n.replaceAll(RegExp(r'[\[\]\*\?/\\:]'), ' ');
  return s.length > 31 ? s.substring(0, 31) : s;
}

// styles : 0 normal, 1 texte, 2 texte gras, 3 montant, 4 montant gras, 5 en-tête (gras + fond)
int _style(XCell c) {
  if (c.money) return c.bold || c.header ? 4 : 3;
  if (c.header) return 5;
  return c.bold ? 2 : 1;
}

String _sheetXml(XSheet sh) {
  final b = StringBuffer('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
      '<sheetViews><sheetView workbookViewId="0"/></sheetViews><cols>');
  for (var i = 0; i < sh.widths.length; i++) {
    b.write('<col min="${i + 1}" max="${i + 1}" width="${sh.widths[i]}" customWidth="1"/>');
  }
  b.write('</cols><sheetData>');
  for (var r = 0; r < sh.rows.length; r++) {
    b.write('<row r="${r + 1}">');
    final row = sh.rows[r];
    for (var c = 0; c < row.length; c++) {
      final cell = row[c];
      final ref = '${_col(c)}${r + 1}';
      final s = _style(cell);
      final v = cell.value;
      if (v == null) {
        b.write('<c r="$ref" s="$s"/>');
      } else if (v is num) {
        b.write('<c r="$ref" s="$s"><v>$v</v></c>');
      } else {
        b.write('<c r="$ref" s="$s" t="inlineStr"><is><t xml:space="preserve">${_esc(v.toString())}</t></is></c>');
      }
    }
    b.write('</row>');
  }
  b.write('</sheetData></worksheet>');
  return b.toString();
}

const _styles = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
    '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
    '<numFmts count="1"><numFmt numFmtId="164" formatCode="#,##0.00\\ &quot;₪&quot;;[Red]\\-#,##0.00\\ &quot;₪&quot;"/></numFmts>'
    '<fonts count="2"><font><sz val="11"/><name val="Arial"/></font><font><b/><sz val="11"/><name val="Arial"/></font></fonts>'
    '<fills count="3"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill>'
    '<fill><patternFill patternType="solid"><fgColor rgb="FFE8EEF6"/><bgColor indexed="64"/></patternFill></fill></fills>'
    '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>'
    '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
    '<cellXfs count="6">'
    '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
    '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0" applyAlignment="1"><alignment horizontal="left" readingOrder="2"/></xf>'
    '<xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1" applyAlignment="1"><alignment horizontal="left" readingOrder="2"/></xf>'
    '<xf numFmtId="164" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1" applyAlignment="1"><alignment horizontal="left"/></xf>'
    '<xf numFmtId="164" fontId="1" fillId="0" borderId="0" xfId="0" applyNumberFormat="1" applyFont="1" applyAlignment="1"><alignment horizontal="left"/></xf>'
    '<xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" applyFont="1" applyFill="1" applyAlignment="1"><alignment horizontal="left" readingOrder="2"/></xf>'
    '</cellXfs></styleSheet>';

Uint8List buildXlsx(List<XSheet> sheets) {
  final files = <String, String>{};
  final ct = StringBuffer('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
      '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>');
  final wb = StringBuffer('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>');
  final rels = StringBuffer('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">');
  final used = <String>{};
  for (var i = 0; i < sheets.length; i++) {
    var name = _sheetName(sheets[i].name);
    var n = 2;
    final base = name;
    while (used.contains(name)) {
      name = '${base.length > 27 ? base.substring(0, 27) : base} ($n)';
      n++;
    }
    used.add(name);
    files['xl/worksheets/sheet${i + 1}.xml'] = _sheetXml(sheets[i]);
    ct.write('<Override PartName="/xl/worksheets/sheet${i + 1}.xml" '
        'ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>');
    wb.write('<sheet name="${_esc(name)}" sheetId="${i + 1}" r:id="rId${i + 1}"/>');
    rels.write('<Relationship Id="rId${i + 1}" '
        'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" '
        'Target="worksheets/sheet${i + 1}.xml"/>');
  }
  rels.write('<Relationship Id="rId${sheets.length + 1}" '
      'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
      '</Relationships>');
  ct.write('</Types>');
  wb.write('</sheets></workbook>');
  files['[Content_Types].xml'] = ct.toString();
  files['_rels/.rels'] = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" '
      'Target="xl/workbook.xml"/></Relationships>';
  files['xl/workbook.xml'] = wb.toString();
  files['xl/_rels/workbook.xml.rels'] = rels.toString();
  files['xl/styles.xml'] = _styles;
  return buildZip(files.map((k, v) => MapEntry(k, utf8.encode(v))));
}

// ------------------------------------------------------------------ ZIP
final List<int> _crcTable = List<int>.generate(256, (n) {
  var c = n;
  for (var k = 0; k < 8; k++) {
    c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
  }
  return c;
});

int crc32(List<int> data) {
  var c = 0xFFFFFFFF;
  for (final b in data) {
    c = _crcTable[(c ^ b) & 0xFF] ^ (c >> 8);
  }
  return c ^ 0xFFFFFFFF;
}

/// Archive ZIP sans compression (méthode « stored »), suffisante pour Excel.
Uint8List buildZip(Map<String, List<int>> files) {
  final out = BytesBuilder();
  final central = BytesBuilder();
  var count = 0;
  void u16(BytesBuilder b, int v) => b.add([v & 0xFF, (v >> 8) & 0xFF]);
  void u32(BytesBuilder b, int v) => b.add([v & 0xFF, (v >> 8) & 0xFF, (v >> 16) & 0xFF, (v >> 24) & 0xFF]);
  files.forEach((name, data) {
    final nameBytes = utf8.encode(name);
    final crc = crc32(data);
    final offset = out.length;
    u32(out, 0x04034b50);
    u16(out, 20);
    u16(out, 0x0800); // noms en UTF-8
    u16(out, 0); // stored
    u16(out, 0);
    u16(out, 0x21);
    u32(out, crc);
    u32(out, data.length);
    u32(out, data.length);
    u16(out, nameBytes.length);
    u16(out, 0);
    out.add(nameBytes);
    out.add(data);

    u32(central, 0x02014b50);
    u16(central, 20);
    u16(central, 20);
    u16(central, 0x0800);
    u16(central, 0);
    u16(central, 0);
    u16(central, 0x21);
    u32(central, crc);
    u32(central, data.length);
    u32(central, data.length);
    u16(central, nameBytes.length);
    u16(central, 0);
    u16(central, 0);
    u16(central, 0);
    u16(central, 0);
    u32(central, 0);
    u32(central, offset);
    central.add(nameBytes);
    count++;
  });
  final cdOffset = out.length;
  final cd = central.takeBytes();
  out.add(cd);
  u32(out, 0x06054b50);
  u16(out, 0);
  u16(out, 0);
  u16(out, count);
  u16(out, count);
  u32(out, cd.length);
  u32(out, cdOffset);
  u16(out, 0);
  return out.takeBytes();
}
