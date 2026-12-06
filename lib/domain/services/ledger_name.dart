import 'package:unorm_dart/unorm_dart.dart' as unorm;

/// Shared ledger object name normalization used by uniqueness checks.
///
/// Surrounding whitespace is removed, the remainder is normalized to Unicode
/// NFC and the original casing is preserved.
String normalizeLedgerName(String raw) => unorm.nfc(raw.trim());
