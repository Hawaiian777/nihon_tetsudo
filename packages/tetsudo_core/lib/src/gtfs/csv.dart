/// Small RFC 4180 CSV reader tolerant of BOMs, CRLF and quoted newlines.
library;

class CsvTable {
  final List<String> header;
  final List<List<String>> rows;
  CsvTable(this.header, this.rows);

  int col(String name) => header.indexOf(name);

  Iterable<Map<String, String>> records() sync* {
    for (final r in rows) {
      final m = <String, String>{};
      for (var i = 0; i < header.length; i++) {
        m[header[i]] = i < r.length ? r[i] : '';
      }
      yield m;
    }
  }

  /// Hard limit to protect against malformed/huge files (§31).
  static const int maxRows = 20000000;

  static CsvTable parse(String text) {
    if (text.startsWith('﻿')) text = text.substring(1);
    final rows = <List<String>>[];
    var field = StringBuffer();
    var row = <String>[];
    var inQuotes = false;
    var i = 0;
    final n = text.length;
    while (i < n) {
      final c = text.codeUnitAt(i);
      if (inQuotes) {
        if (c == 0x22) {
          if (i + 1 < n && text.codeUnitAt(i + 1) == 0x22) {
            field.writeCharCode(0x22);
            i += 2;
            continue;
          }
          inQuotes = false;
        } else {
          field.writeCharCode(c);
        }
        i++;
        continue;
      }
      if (c == 0x22) {
        inQuotes = true;
      } else if (c == 0x2C) {
        row.add(field.toString());
        field = StringBuffer();
      } else if (c == 0x0A || c == 0x0D) {
        row.add(field.toString());
        field = StringBuffer();
        if (!(row.length == 1 && row[0].isEmpty)) rows.add(row);
        if (rows.length > maxRows) throw const FormatException('CSV too large');
        row = <String>[];
        if (c == 0x0D && i + 1 < n && text.codeUnitAt(i + 1) == 0x0A) i++;
      } else {
        field.writeCharCode(c);
      }
      i++;
    }
    if (field.isNotEmpty || row.isNotEmpty) {
      row.add(field.toString());
      if (!(row.length == 1 && row[0].isEmpty)) rows.add(row);
    }
    if (rows.isEmpty) return CsvTable(const [], const []);
    final header = [for (final h in rows.first) h.trim()];
    return CsvTable(header, rows.sublist(1));
  }
}
