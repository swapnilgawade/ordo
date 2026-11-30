/// Turns a ranked list into text or CSV for exporting.
class Exporter {
  /// A numbered list, ready to paste into a message.
  static String toText(String title, List<({String name, String note})> items) {
    final b = StringBuffer('$title\n\n');
    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      b.write('${i + 1}. ${item.name}');
      if (item.note.isNotEmpty) {
        b.write(' (${item.note.replaceAll('\n', ' ')})');
      }
      b.write('\n');
    }
    b.write('\nRanked with Ordo');
    return b.toString();
  }

  /// Rank, name and note columns, quoted per RFC 4180.
  static String toCsv(List<({String name, String note})> items) {
    final b = StringBuffer('rank,name,note\r\n');
    for (var i = 0; i < items.length; i++) {
      b.write('${i + 1},${_cell(items[i].name)},${_cell(items[i].note)}\r\n');
    }
    return b.toString();
  }

  static String _cell(String v) {
    // Guard against spreadsheet formula injection.
    final safe = RegExp(r'^[=+\-@\t\r]').hasMatch(v) ? "'$v" : v;
    if (safe.contains(RegExp(r'[",\r\n]'))) {
      return '"${safe.replaceAll('"', '""')}"';
    }
    return safe;
  }

  /// A file-name-safe version of a list title.
  static String fileName(String title, String extension) {
    final base = title
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return '${base.isEmpty ? 'ordo-list' : base}.$extension';
  }
}
