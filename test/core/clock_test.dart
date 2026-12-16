import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/time/clock.dart';

import '../support/mutable_clock.dart';

void main() {
  test('SystemClock returns UTC Unix milliseconds', () {
    final before = DateTime.now().toUtc().millisecondsSinceEpoch;
    final now = const SystemClock().nowMs;
    final after = DateTime.now().toUtc().millisecondsSinceEpoch;
    expect(now, inInclusiveRange(before, after));
  });

  test('clock can be substituted and moved backwards', () {
    final clock = MutableClock(1000);
    Clock injected = clock;
    expect(injected.nowMs, 1000);
    clock.nowMs = 900;
    expect(injected.nowMs, 900);
  });
}
