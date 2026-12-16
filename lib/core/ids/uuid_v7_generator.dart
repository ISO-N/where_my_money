import 'dart:math';

import '../errors/app_failure.dart';
import '../time/clock.dart';
import 'id_generator.dart';

/// A validated canonical, lowercase RFC 9562 UUIDv7.
final class UuidV7 implements Comparable<UuidV7> {
  const UuidV7._(this.value);

  factory UuidV7.parse(String value) {
    final match = _canonical.firstMatch(value);
    if (match == null || match.end != value.length) {
      throw const ValidationFailure(
        'Expected a canonical lowercase UUIDv7.',
        field: 'id',
      );
    }
    return UuidV7._(value);
  }

  static final _canonical = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
  );

  final String value;

  /// Identity ordering only; never use this as a transaction occurrence time.
  int get unixMilliseconds =>
      int.parse(value.substring(0, 13).replaceAll('-', ''), radix: 16);

  @override
  int compareTo(UuidV7 other) => value.compareTo(other.value);

  @override
  bool operator ==(Object other) => other is UuidV7 && value == other.value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}

/// In one generator, IDs increase even at the same millisecond or after rollback.
/// Each new timestamp receives 74 secure random bits, independent of device IDs.
final class UuidV7Generator implements IdGenerator {
  UuidV7Generator({this.clock = const SystemClock(), Random? random})
    : _random = random ?? Random.secure();

  static const _maxTimestamp = 0xffffffffffff;
  static final _maxRandom = (BigInt.one << 74) - BigInt.one;
  static final _randBMask = (BigInt.one << 62) - BigInt.one;
  static final _low48Mask = (BigInt.one << 48) - BigInt.one;

  final Clock clock;
  final Random _random;
  int? _lastTimestamp;
  BigInt _payload = BigInt.zero;

  @override
  UuidV7 generate() {
    final now = clock.nowMs;
    if (now < 0 || now > _maxTimestamp) {
      throw const ValidationFailure(
        'UUIDv7 clock exceeds unsigned 48-bit time.',
        field: 'clock',
      );
    }

    final previous = _lastTimestamp;
    var timestamp = now;
    BigInt payload;
    if (previous == null || now > previous) {
      payload = BigInt.zero;
      for (var i = 0; i < 10; i++) {
        payload = (payload << 8) | BigInt.from(_random.nextInt(256));
      }
      payload &= _maxRandom;
    } else {
      timestamp = previous;
      payload = _payload + BigInt.one;
      if (payload > _maxRandom) {
        if (timestamp == _maxTimestamp) {
          throw const ValidationFailure(
            'UUIDv7 monotonic range exhausted.',
            field: 'clock',
          );
        }
        timestamp++;
        payload = BigInt.zero;
      }
    }
    _lastTimestamp = timestamp;
    _payload = payload;

    final time = timestamp.toRadixString(16).padLeft(12, '0');
    final randA = (payload >> 62).toRadixString(16).padLeft(3, '0');
    final randB = payload & _randBMask;
    final variant = ((randB >> 48).toInt() | 0x8000)
        .toRadixString(16)
        .padLeft(4, '0');
    final tail = (randB & _low48Mask).toRadixString(16).padLeft(12, '0');
    return UuidV7._(
      '${time.substring(0, 8)}-${time.substring(8)}-7$randA-$variant-$tail',
    );
  }
}
