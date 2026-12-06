import 'ledger_name.dart';

/// Tag and tag group name normalization used by uniqueness checks.
String normalizeTagName(String raw) => normalizeLedgerName(raw);
