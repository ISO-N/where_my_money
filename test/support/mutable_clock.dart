import 'package:where_my_money/core/time/clock.dart';

final class MutableClock implements Clock {
  MutableClock(this.nowMs);

  @override
  int nowMs;
}
