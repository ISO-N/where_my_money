import 'package:unorm_dart/unorm_dart.dart' as unorm;

/// Category name normalization used by uniqueness checks.
///
/// Surrounding whitespace is removed, the remainder is normalized to Unicode
/// NFC and the original casing is preserved.
String normalizeCategoryName(String raw) => unorm.nfc(raw.trim());
