/// Supplies UTC Unix milliseconds independently of business occurrence times.
abstract interface class Clock {
  int get nowMs;
}

final class SystemClock implements Clock {
  const SystemClock();

  @override
  int get nowMs => DateTime.now().millisecondsSinceEpoch;
}
