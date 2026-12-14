import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';

/// A minimal one-sheet, right-to-left .xlsx. Cells that parse as numbers are written as numbers,
/// except codes with a leading zero.
Uint8List xlsxBytes(List<List<String>> rows) {
  String esc(String s) => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');
  bool isNumber(String s) => RegExp(r'^-?(0|[1-9]\d{0,14})(\.\d+)?$').hasMatch(s);
  String ref(int col, int row) => '${col < 26 ? '' : String.fromCharCode(64 + col ~/ 26)}${String.fromCharCode(65 + col % 26)}$row';

  final sheet = StringBuffer('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetViews><sheetView rightToLeft="1" workbookViewId="0"/></sheetViews><sheetData>');
  for (var r = 0; r < rows.length; r++) {
    sheet.write('<row r="${r + 1}">');
    for (var c = 0; c < rows[r].length; c++) {
      final v = rows[r][c];
      sheet.write(isNumber(v) ? '<c r="${ref(c, r + 1)}"><v>$v</v></c>' : '<c r="${ref(c, r + 1)}" t="inlineStr"><is><t>${esc(v)}</t></is></c>');
    }
    sheet.write('</row>');
  }
  sheet.write('</sheetData></worksheet>');

  const head = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';
  const rel = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  const type = 'application/vnd.openxmlformats-officedocument.spreadsheetml';
  final files = {
    '[Content_Types].xml': '$head<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="$type.sheet.main+xml"/><Override PartName="/xl/worksheets/sheet1.xml" ContentType="$type.worksheet+xml"/></Types>',
    '_rels/.rels': '$head<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="$rel/officeDocument" Target="xl/workbook.xml"/></Relationships>',
    'xl/workbook.xml': '$head<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="$rel"><sheets><sheet name="Sheet1" sheetId="1" r:id="rId1"/></sheets></workbook>',
    'xl/_rels/workbook.xml.rels': '$head<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="$rel/worksheet" Target="worksheets/sheet1.xml"/></Relationships>',
    'xl/worksheets/sheet1.xml': sheet.toString(),
  };
  final archive = Archive();
  for (final f in files.entries) {
    final bytes = utf8.encode(f.value);
    archive.addFile(ArchiveFile(f.key, bytes.length, bytes));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive)!);
}

String _unesc(String s) => s.replaceAll('&lt;', '<').replaceAll('&gt;', '>').replaceAll('&quot;', '"').replaceAll('&apos;', "'").replaceAll('&amp;', '&');

/// Minimal xlsx reader (first sheet, shared strings, inline strings, numbers).
List<List<String>> readXlsx(Uint8List bytes) {
  final z = ZipDecoder().decodeBytes(bytes);
  String text(String name) {
    for (final f in z.files) {
      if (f.name == name) return utf8.decode(f.content as List<int>, allowMalformed: true);
    }
    return '';
  }
  final shared = <String>[
    for (final m in RegExp(r'<si>(.*?)</si>', dotAll: true).allMatches(text('xl/sharedStrings.xml')))
      _unesc([for (final t in RegExp(r'<t[^>]*>(.*?)</t>', dotAll: true).allMatches(m.group(1)!)) t.group(1)!].join())
  ];
  var sheet = text('xl/worksheets/sheet1.xml');
  if (sheet.isEmpty) {
    final f = z.files.where((f) => f.name.startsWith('xl/worksheets/sheet') && f.name.endsWith('.xml')).toList();
    if (f.isNotEmpty) sheet = utf8.decode(f.first.content as List<int>, allowMalformed: true);
  }
  final rows = <List<String>>[];
  for (final r in RegExp(r'<row[^>]*>(.*?)</row>', dotAll: true).allMatches(sheet)) {
    final row = <String>[];
    for (final c in RegExp(r'<c ([^>]*?)(?:/>|>(.*?)</c>)', dotAll: true).allMatches(r.group(1)!)) {
      final attrs = c.group(1)!;
      final ref = RegExp(r'r="([A-Z]+)\d+"').firstMatch(attrs)?.group(1) ?? 'A';
      var idx = 0;
      for (final ch in ref.codeUnits) {
        idx = idx * 26 + (ch - 64);
      }
      idx -= 1;
      final body = c.group(2) ?? '';
      final type = RegExp(r't="(\w+)"').firstMatch(attrs)?.group(1);
      String v = RegExp(r'<v>(.*?)</v>', dotAll: true).firstMatch(body)?.group(1) ?? '';
      if (type == 's') {
        v = shared[int.tryParse(v) ?? 0];
      } else if (type == 'inlineStr') {
        v = _unesc([for (final t in RegExp(r'<t[^>]*>(.*?)</t>', dotAll: true).allMatches(body)) t.group(1)!].join());
      } else {
        v = _unesc(v);
      }
      while (row.length <= idx) {
        row.add('');
      }
      row[idx] = v.trim();
    }
    rows.add(row);
  }
  return rows;
}
