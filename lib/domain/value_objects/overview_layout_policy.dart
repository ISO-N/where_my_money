import 'dart:convert';

import '../../core/errors/app_failure.dart';
import '../entities/overview_layout.dart';

final class OverviewLayoutPolicy {
  const OverviewLayoutPolicy();

  static const schemaVersion = 1;

  OverviewLayout defaults() => OverviewLayout.defaults();

  OverviewLayout decode(Object? value) {
    if (value is! Map) _invalid('Expected a JSON object.');
    final keys = value.keys.toList();
    if (keys.length != 2 ||
        !keys.contains('schemaVersion') ||
        !keys.contains('cards') ||
        keys.any((key) => key is! String)) {
      _invalid('Expected keys schemaVersion and cards.');
    }
    final version = value['schemaVersion'];
    if (version is! int || version != schemaVersion) {
      _invalid('Unsupported overview layout schemaVersion.');
    }
    final rawCards = value['cards'];
    if (rawCards is! List) _invalid('cards must be a list.');
    final cards = <OverviewCardConfig>[];
    final seen = <OverviewCardId>{};
    for (final raw in rawCards) {
      if (raw is! Map) _invalid('Each overview card must be an object.');
      final fields = raw.keys.toList();
      if (fields.length != 2 ||
          !fields.contains('id') ||
          !fields.contains('visible') ||
          fields.any((key) => key is! String)) {
        _invalid('Each overview card expects id and visible.');
      }
      final idValue = raw['id'];
      if (idValue is! String) _invalid('Overview card id must be a string.');
      final id = OverviewCardId.fromWireName(idValue);
      if (id == null) _invalid('Unknown overview card id: $idValue.');
      if (!seen.add(id)) _invalid('Duplicate overview card id: $idValue.');
      final visible = raw['visible'];
      if (visible is! bool) _invalid('Overview card visible must be boolean.');
      cards.add(OverviewCardConfig(id: id, visible: visible));
    }
    if (cards.isEmpty || cards.every((card) => !card.visible)) {
      _invalid('Overview layout must keep at least one visible card.');
    }
    try {
      return OverviewLayout(cards: cards);
    } on AppFailure catch (error) {
      throw ValidationFailure(error.message, field: 'setting');
    }
  }

  OverviewLayout decodeJson(String text) {
    try {
      return decode(jsonDecode(text));
    } on FormatException {
      _invalid('Invalid JSON syntax.');
    }
  }

  void validateJson(String text) {
    decodeJson(text);
  }

  String encode(OverviewLayout layout) => jsonEncode(layout.toJson());

  Never _invalid(String message) =>
      throw ValidationFailure(message, field: 'setting');
}
