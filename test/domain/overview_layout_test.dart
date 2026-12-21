import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/domain/entities/overview_layout.dart';
import 'package:where_my_money/domain/value_objects/overview_layout_policy.dart';
import 'package:where_my_money/domain/value_objects/settings_policy.dart';

void main() {
  const policy = OverviewLayoutPolicy();
  const settingsPolicy = SettingsPolicy();

  Map<String, Object?> validJson({bool allHidden = false}) => {
    'schemaVersion': 1,
    'cards': [
      {'id': 'recent_transactions', 'visible': !allHidden},
      {'id': 'assets', 'visible': !allHidden},
    ],
  };

  test('accepts declarative schema v1 JSON, skips absent cards and defaults missing settings', () {
    final layout = policy.decode(validJson());
    expect(layout.cards.map((card) => card.id), [
      OverviewCardId.recentTransactions,
      OverviewCardId.assets,
    ]);
    expect(layout.cards.map((card) => card.visible), [true, true]);
    final completed = layout.completeForEditing();
    expect(completed.cards, hasLength(OverviewCardId.values.length));
    expect(
      completed.cards.where((card) => card.visible).map((card) => card.id),
      [OverviewCardId.recentTransactions, OverviewCardId.assets],
    );

    final encoded = settingsPolicy.encode('overview.layout', validJson());
    expect(jsonDecode(encoded), validJson());
    settingsPolicy.validateJson('overview.layout', encoded);
    expect(OverviewLayout.defaults().cards, hasLength(5));
    expect(OverviewLayout.defaults().visibleCount, 5);
  });

  test(
    'rejects malformed, unknown, duplicate, all-hidden and extra-field layouts',
    () {
      final invalid = <Object?>[
        'not-json-object',
        <String, Object?>{},
        {'schemaVersion': 2, 'cards': validJson()['cards']},
        {'schemaVersion': '1', 'cards': validJson()['cards']},
        {'schemaVersion': 1, 'cards': 'not-list'},
        {'schemaVersion': 1, 'cards': <Object?>[]},
        validJson(allHidden: true),
        {
          'schemaVersion': 1,
          'cards': [
            {'id': 'unknown', 'visible': true},
          ],
        },
        {
          'schemaVersion': 1,
          'cards': [
            {'id': 'assets', 'visible': true},
            {'id': 'assets', 'visible': false},
          ],
        },
        {
          'schemaVersion': 1,
          'cards': [
            {'id': 'assets', 'visible': true, 'title': '越界'},
          ],
        },
        {
          'schemaVersion': 1,
          'cards': [
            {'id': 'assets', 'visible': 1},
          ],
        },
      ];
      for (final value in invalid) {
        expect(
          () => policy.decode(value),
          throwsA(
            isA<ValidationFailure>().having(
              (error) => error.field,
              'field',
              'setting',
            ),
          ),
          reason: '$value',
        );
      }
      expect(
        () => policy.decodeJson('{broken'),
        throwsA(isA<ValidationFailure>()),
      );
      expect(
        () => settingsPolicy.validateJson(
          'overview.layout',
          jsonEncode(validJson(allHidden: true)),
        ),
        throwsA(isA<ValidationFailure>()),
      );
    },
  );

  test('reorders, toggles visibility and restores defaults while protecting the last visible card', () {
    final initial = OverviewLayout.defaults();
    final moved = initial.move(OverviewCardId.recentTransactions, -1);
    expect(moved.cards[2].id, OverviewCardId.recentTransactions);
    expect(moved.cards[3].id, OverviewCardId.quickActions);
    expect(initial.move(OverviewCardId.assets, -1), initial);
    expect(initial.move(OverviewCardId.quotes, 1), initial);

    final hidden = moved.withVisibility(OverviewCardId.assets, visible: false);
    expect(hidden.isVisible(OverviewCardId.assets), isFalse);
    var single = hidden;
    for (final id in OverviewCardId.values) {
      if (single.isVisible(id) && single.visibleCount > 1) {
        single = single.withVisibility(id, visible: false);
      }
    }
    expect(single.visibleCount, 1);
    expect(
      () => single.withVisibility(
        single.cards.singleWhere((card) => card.visible).id,
        visible: false,
      ),
      throwsA(isA<ValidationFailure>()),
    );
    expect(policy.defaults(), OverviewLayout.defaults());
  });
}
