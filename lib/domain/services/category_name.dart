import 'ledger_name.dart';

/// Category name normalization used by uniqueness checks.
///
/// Kept as a dedicated entry point so category rules stay stable even when the
/// shared ledger name rule changes.
String normalizeCategoryName(String raw) => normalizeLedgerName(raw);
