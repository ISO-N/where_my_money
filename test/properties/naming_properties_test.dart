import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:unorm_dart/unorm_dart.dart' as unorm;
import 'package:where_my_money/domain/services/ledger_name.dart';

import '../support/property.dart';

/// E21/INV-21: uniqueness keys are trimmed, NFC canonical and idempotent, and
/// they never change letter case.
void main() {
  final alphabet = <String>[
    'a',
    'A',
    'b',
    ' ',
    '\t',
    '\n',
    '中',
    'é',
    'e',
    '\u0301',
    '\u00a0',
    '1',
    '-',
  ];

  final generator = stringOf(
    alphabet,
    maxLength: 10,
    allowSurroundingWhitespace: true,
  );

  test('normalization is idempotent and canonical', () async {
    await checkProperty<String>(
      description: 'normalize(normalize(x)) == normalize(x)',
      examples: 300,
      generate: generator,
      shrink: (value) sync* {
        for (var length = value.length ~/ 2; length >= 0; length ~/= 2) {
          yield value.substring(0, length);
        }
      },
      expectHolds: (raw) {
        final once = normalizeLedgerName(raw);
        expect(normalizeLedgerName(once), once);
        expect(once.trim(), once, reason: 'output must not keep outer space');
        expect(unorm.nfc(once), once, reason: 'output must be NFC');
      },
    );
  });

  test('surrounding whitespace never changes the key', () async {
    await checkProperty<String>(
      description: 'outer whitespace is ignored',
      examples: 150,
      generate: stringOf(alphabet, maxLength: 8),
      expectHolds: (raw) {
        final key = normalizeLedgerName(raw);
        expect(normalizeLedgerName(' $raw '), key);
        expect(normalizeLedgerName('\t\n$raw\u00a0'), key);
      },
    );
  });

  test('canonically equivalent spellings share one key', () async {
    await checkProperty<String>(
      description: 'NFC forms compare equal',
      examples: 150,
      generate: stringOf(alphabet, maxLength: 8),
      expectHolds: (raw) {
        final decomposed = raw.replaceAll('é', 'e\u0301');
        expect(
          normalizeLedgerName(decomposed),
          normalizeLedgerName(unorm.nfc(decomposed)),
        );
      },
    );
  });

  test('letter case is preserved', () async {
    await checkProperty<String>(
      description: 'case is not folded',
      examples: 100,
      generate: (Random random) {
        const letters = <String>['a', 'b', 'c', 'A', 'B', 'C'];
        final length = 1 + random.nextInt(6);
        return <String>[
          for (var i = 0; i < length; i++) letters[random.nextInt(6)],
        ].join();
      },
      expectHolds: (raw) {
        expect(normalizeLedgerName(raw), raw);
      },
    );
  });

  test('a non-blank name keeps its content', () async {
    await checkProperty<String>(
      description: 'non-blank input never normalizes to blank',
      examples: 100,
      generate: stringOf(alphabet, maxLength: 8),
      expectHolds: (raw) {
        if (raw.trim().isEmpty) {
          expect(normalizeLedgerName(raw), isEmpty);
        } else {
          expect(normalizeLedgerName(raw), isNotEmpty);
        }
      },
    );
  });
}
