import 'dart:async';
import 'dart:math';

/// Deterministic, dependency-free property test runner.
///
/// There is deliberately no new package: the suite keeps the repository's
/// offline, minimal dependency set. Every run is reproducible from the seed,
/// which is printed with any failure. Override it with:
///
///   flutter test test/properties --dart-define=PROPERTY_SEED=123
const int propertySeed = int.fromEnvironment(
  'PROPERTY_SEED',
  defaultValue: 20261206,
);

/// Produces one example from a seeded random source.
typedef Gen<T> = T Function(Random random);

/// Raised with the shrunk counterexample when a property fails.
class PropertyViolation<T> implements Exception {
  const PropertyViolation({
    required this.description,
    required this.seed,
    required this.example,
    required this.input,
    required this.original,
    required this.cause,
  });

  final String description;
  final int seed;
  final int example;
  final T input;
  final T original;
  final Object cause;

  @override
  String toString() {
    final buffer = StringBuffer()
      ..writeln('property "$description" failed')
      ..writeln('  seed: $seed (rerun with --dart-define=PROPERTY_SEED=$seed)')
      ..writeln('  example: $example')
      ..writeln('  shrunk input: $input');
    if (input != original) {
      buffer.writeln('  original input: $original');
    }
    buffer.writeln('  cause: $cause');
    return buffer.toString();
  }
}

/// Runs [expectHolds] against [examples] generated values.
///
/// [shrink] is only safe for pure properties: the shrinker re-runs
/// [expectHolds] on candidate values, so a stateful property must leave it out.
Future<void> checkProperty<T>({
  required String description,
  required Gen<T> generate,
  required FutureOr<void> Function(T value) expectHolds,
  int examples = 40,
  int? seed,
  Iterable<T> Function(T value)? shrink,
}) async {
  final resolvedSeed = seed ?? propertySeed;
  final random = Random(resolvedSeed);
  for (var index = 0; index < examples; index++) {
    final input = generate(random);
    try {
      await expectHolds(input);
    } on Object catch (error, stackTrace) {
      final minimal = shrink == null
          ? input
          : await _shrink(input, shrink, expectHolds);
      Error.throwWithStackTrace(
        PropertyViolation<T>(
          description: description,
          seed: resolvedSeed,
          example: index,
          input: minimal,
          original: input,
          cause: error,
        ),
        stackTrace,
      );
    }
  }
}

Future<T> _shrink<T>(
  T input,
  Iterable<T> Function(T) candidates,
  FutureOr<void> Function(T) check,
) async {
  var current = input;
  for (var round = 0; round < 50; round++) {
    T? next;
    for (final candidate in candidates(current)) {
      try {
        await check(candidate);
      } on Object {
        next = candidate;
        break;
      }
    }
    if (next == null) {
      return current;
    }
    current = next;
  }
  return current;
}

/// One element of [values].
Gen<T> elementOf<T>(List<T> values) {
  assert(values.isNotEmpty);
  return (Random random) => values[random.nextInt(values.length)];
}

/// A list of independently generated items.
Gen<List<T>> listOf<T>(Gen<T> item, {int minLength = 0, int maxLength = 8}) {
  assert(0 <= minLength && minLength <= maxLength);
  return (Random random) {
    final length = minLength + random.nextInt(maxLength - minLength + 1);
    return <T>[for (var i = 0; i < length; i++) item(random)];
  };
}

/// A string built from [alphabet], with surrounding whitespace sometimes.
Gen<String> stringOf(
  List<String> alphabet, {
  int minLength = 0,
  int maxLength = 8,
  bool allowSurroundingWhitespace = false,
}) {
  return (Random random) {
    final length = minLength + random.nextInt(maxLength - minLength + 1);
    final body = StringBuffer();
    for (var i = 0; i < length; i++) {
      body.write(alphabet[random.nextInt(alphabet.length)]);
    }
    if (!allowSurroundingWhitespace) {
      return body.toString();
    }
    final leading = random.nextBool() ? ' ' * random.nextInt(3) : '';
    final trailing = random.nextBool() ? '\t' * random.nextInt(2) : '';
    return '$leading$body$trailing';
  };
}

/// Shrinks an integer toward zero without changing its sign.
Iterable<int> shrinkInt(int value) sync* {
  if (value == 0) {
    return;
  }
  yield 0;
  var current = value ~/ 2;
  while (current.abs() >= 1 && current != value) {
    yield current;
    current ~/= 2;
  }
}

/// Shrinks a list by dropping elements, then by shrinking each element.
Iterable<List<T>> shrinkList<T>(
  List<T> value, {
  Iterable<T> Function(T element)? shrinkElement,
}) sync* {
  if (value.isEmpty) {
    return;
  }
  yield <T>[];
  for (var length = value.length ~/ 2; length >= 1; length ~/= 2) {
    yield value.sublist(0, length);
  }
  if (shrinkElement == null) {
    return;
  }
  for (var index = 0; index < value.length; index++) {
    for (final smaller in shrinkElement(value[index])) {
      yield <T>[
        ...value.sublist(0, index),
        smaller,
        ...value.sublist(index + 1),
      ];
    }
  }
}
