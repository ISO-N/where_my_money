import 'dart:convert';

enum DraftMode { automatic, ask, off }

/// A local, versioned editor snapshot. Unfinished inputs are never parsed as
/// posted amounts. Attachment paths are supplied separately by the database.
class DraftRecord {
  DraftRecord({
    required this.id,
    required this.version,
    required this.updated,
    required this.title,
    required this.payload,
    required List<String> photos,
  }) : photos = List.unmodifiable(photos);

  final String id;
  final int version;
  final DateTime updated;
  final String title;
  final String payload;
  final List<String> photos;

  bool referencesBook(String id) {
    // Match structured selections only. A name or note can also contain the ID.
    final Object? fields;
    try {
      fields = jsonDecode(payload);
    } on FormatException {
      return false;
    }
    if (fields is! Map) return false;
    bool matches(Object? row) => row is Map && row['book'] == id;
    final items = fields['items'];
    return matches(fields) ||
        matches(fields['itemInput']) ||
        items is List && items.any(matches);
  }
}

class DraftLibrary {
  DraftLibrary(this.mode, Iterable<DraftRecord> records)
    : records = List.unmodifiable(records);

  final DraftMode mode;
  final List<DraftRecord> records;
}
