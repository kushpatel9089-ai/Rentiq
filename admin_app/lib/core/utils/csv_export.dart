import 'csv_export_io.dart' if (dart.library.html) 'csv_export_web.dart' as impl;

/// Escapes RFC-4180 CSV cells safely (quotes values containing commas/quotes/newlines).
String buildCsvContent(List<String> headers, List<List<String>> rows) {
  String esc(String v) {
    if (v.contains(',') || v.contains('"') || v.contains('\n')) {
      return '"${v.replaceAll('"', '""')}"';
    }
    return v;
  }

  final buf = StringBuffer()..writeln(headers.map(esc).join(','));
  for (final r in rows) {
    buf.writeln(r.map(esc).join(','));
  }
  return buf.toString();
}

Future<void> exportCsvFile({
  required String filename,
  required List<String> headers,
  required List<List<String>> rows,
}) {
  final content = buildCsvContent(headers, rows);
  return impl.saveOrShareCsv(filename, content);
}
