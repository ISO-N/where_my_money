import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/core/ids/uuid_v7_generator.dart';

import '../support/mutable_clock.dart';

void main() {
  test('IDs encode 48-bit UTC milliseconds, version 7 and RFC variant', () {
    for (final now in [0, 1, 1700000000123, 0xffffffffffff]) {
      final generator = UuidV7Generator(clock: MutableClock(now));
      final id = generator.generate();
      expect(
        id.value,
        matches(
          RegExp(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
          ),
        ),
      );
      expect(id.unixMilliseconds, now);
      expect(UuidV7.parse(id.value), id);
      expect(UuidV7.parse(id.value).hashCode, id.hashCode);
      expect(id.toString(), id.value);
    }
  });

  test('10,000 IDs in one millisecond are unique and strictly increasing', () {
    final generator = UuidV7Generator(clock: MutableClock(1700000000123));
    final ids = List.generate(10000, (_) => generator.generate());
    expect(ids.map((id) => id.value).toSet(), hasLength(10000));
    for (var i = 1; i < ids.length; i++) {
      expect(ids[i].compareTo(ids[i - 1]), greaterThan(0));
      expect(ids[i].unixMilliseconds, 1700000000123);
    }
  });

  test('clock rollback and catch-up preserve monotonic identity ordering', () {
    final clock = MutableClock(1700000000123);
    final generator = UuidV7Generator(clock: clock, random: Random(42));
    var previous = generator.generate();
    for (final now in [1700000000123, 1, 0, 1700000000122, 1700000000123]) {
      clock.nowMs = now;
      final id = generator.generate();
      expect(id.compareTo(previous), greaterThan(0));
      expect(id.unixMilliseconds, 1700000000123);
      previous = id;
    }
    clock.nowMs = 1700000000124;
    final caughtUp = generator.generate();
    expect(caughtUp.compareTo(previous), greaterThan(0));
    expect(caughtUp.unixMilliseconds, clock.nowMs);
  });

  test('independent secure generators do not reuse same-millisecond IDs', () {
    final clock = MutableClock(1700000000123);
    final ids = List.generate(
      200,
      (_) => UuidV7Generator(clock: clock).generate(),
    );
    expect(ids.toSet(), hasLength(ids.length));
  });

  test('payload exhaustion advances logical millisecond, retaining version/variant', () {
    final clock = MutableClock(1000);
    final generator = UuidV7Generator(clock: clock, random: _MaxRandom());
    final last = generator.generate();
    expect(last.value, '00000000-03e8-7fff-bfff-ffffffffffff');
    final next = generator.generate();
    expect(next.value, '00000000-03e9-7000-8000-000000000000');
    expect(next.compareTo(last), greaterThan(0));
    expect(generator.generate().compareTo(next), greaterThan(0));
  });

  test('out-of-range clocks and exhausted timestamp fail without wrapping', () {
    for (final now in [-1, 0x1000000000000]) {
      expect(
        UuidV7Generator(clock: MutableClock(now)).generate,
        throwsA(isA<ValidationFailure>()),
      );
    }
    final generator = UuidV7Generator(
      clock: MutableClock(0xffffffffffff),
      random: _MaxRandom(),
    );
    generator.generate();
    expect(generator.generate, throwsA(isA<ValidationFailure>()));
    expect(generator.generate, throwsA(isA<ValidationFailure>()));
  });

  for (final invalid in [
    '',
    '019b2619-b800-7000-8000-00000000000',
    '019B2619-B800-7000-8000-000000000000',
    '019b2619-b800-4000-8000-000000000000',
    '019b2619-b800-7000-c000-000000000000',
    '019b2619_b800-7000-8000-000000000000',
    '019b2619-b800-7000-8000-00000000000g',
    '019b2619-b800-7000-8000-000000000000${String.fromCharCode(10)}',
  ]) {
    test('value object rejects noncanonical ID: $invalid', () {
      expect(() => UuidV7.parse(invalid), throwsA(isA<ValidationFailure>()));
    });
  }
}

final class _MaxRandom implements Random {
  @override
  int nextInt(int max) => max - 1;

  @override
  bool nextBool() => throw UnsupportedError('Not used');

  @override
  double nextDouble() => throw UnsupportedError('Not used');
}
