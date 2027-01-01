import 'package:flutter/foundation.dart';

import '../../../data/repositories/money_repository.dart';
import '../../../domain/journal.dart';
import '../../../domain/recurring.dart';

class RecurringViewModel extends ChangeNotifier {
  RecurringViewModel(this.repository) {
    repository.addListener(_changed);
  }
  final MoneyRepository repository;
  Journal get data => repository.data;
  bool _busy = false;
  bool get busy => _busy;
  String? _error;
  String? get error => _error;
  bool _disposed = false;
  List<RecurringTask> get pending =>
      data.recurringTasks.where((task) => task.needsAction).toList();
  List<RecurringTask> get history =>
      data.recurringTasks.where((task) => !task.needsAction).take(30).toList();

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  Future<void> run(Future<void> Function() action) async {
    if (_busy) return;
    _busy = true;
    _error = null;
    _changed();
    try {
      await action();
    } catch (failure) {
      _error = failure is FormatException ? failure.message : '处理周期交易失败，请重试';
      rethrow;
    } finally {
      _busy = false;
      _changed();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    repository.removeListener(_changed);
    super.dispose();
  }
}

RecurringFrequency parseRecurringFrequency(int type, String input) {
  final parts = input
      .replaceAll('，', ',')
      .split(',')
      .map((value) => value.trim())
      .toList();
  int number(String text) =>
      int.tryParse(text) ?? (throw const FormatException('请按示例填写重复日期'));
  final RecurringFrequency value = switch (type) {
    0 => const RecurringDaily(),
    1 => RecurringEveryNDays(number(input.trim())),
    2 => RecurringWeekly(parts.map(number)),
    3 => RecurringMonthly([
      for (final part in parts)
        if (part.startsWith('末'))
          MonthlyLastDayOfMonth(number(part.substring(1)))
        else
          MonthlyDayOfMonth(number(part)),
    ]),
    4 => RecurringYearly([for (final part in parts) _yearlyDate(part)]),
    _ => throw const FormatException('请选择重复周期'),
  };
  value.validate();
  return value;
}

({int month, int day}) _yearlyDate(String text) {
  final parts = text.split('-');
  if (parts.length != 2 ||
      int.tryParse(parts[0]) == null ||
      int.tryParse(parts[1]) == null) {
    throw const FormatException('每年日期请按月-日填写，例如 2-29,12-31');
  }
  return (month: int.parse(parts[0]), day: int.parse(parts[1]));
}

(int, String) recurringFrequencyInput(RecurringFrequency frequency) =>
    switch (frequency) {
      RecurringDaily() => (0, ''),
      RecurringEveryNDays(:final intervalDays) => (1, '$intervalDays'),
      RecurringWeekly(:final weekdays) => (2, weekdays.join(',')),
      RecurringMonthly(:final days) => (
        3,
        days
            .map(
              (day) => switch (day) {
                MonthlyDayOfMonth(:final day) => '$day',
                MonthlyLastDayOfMonth(:final ordinal) => '末$ordinal',
              },
            )
            .join(','),
      ),
      RecurringYearly(:final dates) => (
        4,
        dates.map((date) => '${date.month}-${date.day}').join(','),
      ),
    };

String recurringFrequencyLabel(RecurringFrequency frequency) {
  final (type, input) = recurringFrequencyInput(frequency);
  return type == 0
      ? '每天'
      : '${const ['每天', '每隔 N 天', '每周', '每月', '每年'][type]} · $input';
}
