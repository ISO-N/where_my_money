import 'package:unorm_dart/unorm_dart.dart' as unicode;

import '../errors/app_failure.dart';
import 'unicode_case_folding.g.dart';

/// Unicode 17.0 default full case folding after trim and NFKC (not Turkic).
String nameKey(String name) {
  final normalized = unicode.nfkc(name.trim());
  return normalized.runes
      .map((rune) => unicodeCaseFolding[rune] ?? String.fromCharCode(rune))
      .join();
}

String validateName(String name) {
  final trimmed = name.trim();
  if (trimmed.runes.isEmpty ||
      trimmed.runes.length > 64 ||
      trimmed.contains(String.fromCharCode(0)) ||
      nameKey(trimmed).trim().isEmpty) {
    throw const ValidationFailure(
      'Name must contain 1–64 characters.',
      field: 'name',
    );
  }
  return trimmed;
}
