import 'package:material_ui/material_ui.dart';

import '../../../../domain/repositories/account_repository.dart';
import '../../../../domain/repositories/category_repository.dart';
import '../../../../domain/repositories/scheduled_transaction_repository.dart';
import '../../../../domain/repositories/tag_repository.dart';
import '../../../../domain/repositories/transaction_template_repository.dart';
import '../../../../domain/time/ledger_time_service.dart';
import '../../../../domain/use_cases/scheduled_transaction_scheduler.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../core/async_part.dart';
import '../../../../domain/models/ledger_time.dart';
import '../../../../domain/models/scheduled_transaction.dart';
import '../../../../domain/models/transaction_template.dart';
import '../../../../domain/services/scheduled_transaction_rules.dart';
import 'template_form_controller.dart';

/// Form state and submission of one recurring plan.
///
/// The transaction fields are owned by the shared [TemplateFormController], so
/// amounts, currency review, accounts, categories and tags behave exactly like an
/// ordinary template save. This controller adds the recurrence fields, parses
/// their text, and saves the plan and its template in one write.
class ScheduledPlanFormController extends ChangeNotifier {
  ScheduledPlanFormController({
    required this.scheduledPlans,
    required this.scheduler,
    required this.timeService,
    required this.accounts,
    required this.categories,
    required this.tags,
    required this.templates,
    this.planId,
  });

  final ScheduledPlanRepository scheduledPlans;
  final ScheduledTransactionScheduler scheduler;
  final LedgerTimeService timeService;
  final AccountRepository accounts;
  final CategoryRepository categories;
  final TagRepository tags;
  final TransactionTemplateRepository templates;
  final int? planId;

  final TextEditingController startDateController = TextEditingController();
  final TextEditingController endDateController = TextEditingController();
  final TextEditingController timeController = TextEditingController();
  final TextEditingController intervalController = TextEditingController();

  TemplateFormController? _fields;
  ScheduledPlanView? _existingPlan;

  ScheduledFrequency _frequency = ScheduledFrequency.monthly;
  Set<int> _weekdays = <int>{};
  Set<MonthDayOption> _monthDays = <MonthDayOption>{
    const MonthDayOption.fixedDay(1),
  };
  YearlyDate? _yearlyDate = const YearlyDate(1, 1);
  String _timezoneId = 'UTC';

  AsyncPart<bool> _part = const AsyncPart<bool>.loading();
  bool _submitting = false;
  String? _formError;
  Map<String, String> _fieldErrors = const <String, String>{};
  String _initialSnapshot = '';

  bool get isLoading => _part.isLoading;
  bool get isSubmitting => _submitting;
  String? get loadError =>
      _part.hasError ? ledgerFailureMessage(_part.error, '无法读取计划') : null;

  /// Loading gate of the form's reference data.
  AsyncPart<bool> get part => _part;
  String? get formError => _formError;
  Map<String, String> get fieldErrors => _fieldErrors;
  bool get isEditing => planId != null;

  /// Transaction field controller, available after [load].
  TemplateFormController? get fields => _fields;

  ScheduledPlanView? get existingPlan => _existingPlan;

  ScheduledFrequency get frequency => _frequency;
  Set<int> get weekdays => <int>{..._weekdays};
  Set<MonthDayOption> get monthDays => <MonthDayOption>{..._monthDays};
  YearlyDate? get yearlyDate => _yearlyDate;
  String get timezoneId => _timezoneId;

  List<String> get timezoneIds => timeService.availableTimeZoneIds;

  /// Rule values the current frequency does not use stay stored so switching
  /// back and forth never loses the user's selection.
  bool get usesWeekdays => _frequency.usesWeekdays;
  bool get usesMonthDays => _frequency.usesMonthDays;
  bool get usesYearlyDate => _frequency.usesYearlyDate;
  bool get usesInterval => _frequency.usesIntervalDays;

  bool get isDirty => _snapshot() != _initialSnapshot;

  Future<void> load() async {
    _part = _part.withLoading(keepValue: false);
    _notify();
    try {
      final now = timeService.deviceNow();
      startDateController.text = now.localDate;
      timeController.text = '09:00';
      _timezoneId = timeService.normalizeZoneId(now.timezoneId);
      if (planId != null) {
        final plan = await scheduledPlans.findPlan(planId!);
        if (plan == null) {
          throw LedgerFailure.notFound('计划不存在');
        }
        _existingPlan = plan;
        final definition = plan.plan.definition;
        startDateController.text = formatLocalDate(definition.startDate);
        endDateController.text = definition.endDate == null
            ? ''
            : formatLocalDate(definition.endDate!);
        timeController.text = ScheduledTransactionRules.timeLabel(
          definition.minuteOfDay,
        );
        _timezoneId = definition.timezoneId;
        _frequency = definition.rule.frequency;
        _weekdays = <int>{...definition.rule.weekdays};
        _monthDays = <MonthDayOption>{...definition.rule.monthDays};
        _yearlyDate = definition.rule.yearlyDate;
        if (definition.rule.intervalDays != null) {
          intervalController.text = '${definition.rule.intervalDays}';
        }
      }
      final fields = TemplateFormController(
        accountRepository: accounts,
        categories: categories,
        tags: tags,
        templates: templates,
        templateId: _existingPlan?.template.template.id,
      );
      _fields = fields;
      fields.addListener(_onFieldsChanged);
      await fields.load();
      _part = fields.part.hasError
          ? _part.withFailure(fields.part.error!, keepValue: false)
          : const AsyncPart<bool>.ready(true);
    } on Object catch (error) {
      _part = _part.withFailure(error, keepValue: false);
    } finally {
      _initialSnapshot = _snapshot();
      _notify();
    }
  }

  void _onFieldsChanged() => _notify();

  void setFrequency(ScheduledFrequency frequency) {
    if (frequency == _frequency) {
      return;
    }
    _frequency = frequency;
    _notify();
  }

  void setWeekday(int weekday, bool selected) {
    final next = <int>{..._weekdays};
    if (selected) {
      next.add(weekday);
    } else {
      next.remove(weekday);
    }
    _weekdays = next;
    _notify();
  }

  void setMonthDay(MonthDayOption option, bool selected) {
    final next = <MonthDayOption>{..._monthDays};
    if (selected) {
      next.add(option);
    } else {
      next.remove(option);
    }
    _monthDays = next;
    _notify();
  }

  void setYearlyDate(int month, int day) {
    _yearlyDate = YearlyDate(month, day);
    _notify();
  }

  void setTimezone(String timezoneId) {
    _timezoneId = timezoneId;
    _notify();
  }

  /// Saves the plan; returns true only after the whole write committed.
  Future<bool> save() async {
    final fields = _fields;
    if (_submitting || fields == null) {
      return false;
    }
    _submitting = true;
    _formError = null;
    _fieldErrors = const <String, String>{};
    _notify();
    try {
      final templateDraft = fields.buildDraft();
      if (templateDraft == null) {
        _fieldErrors = fields.fieldErrors;
        _formError = '请检查计划';
        return false;
      }
      final input = _buildInput(templateDraft);
      if (input == null) {
        return false;
      }
      if (planId == null) {
        await scheduledPlans.createPlan(input);
      } else {
        await scheduledPlans.updatePlan(planId!, input);
      }
      // Editing a plan never changes its pause switch, so only the next due
      // instant has to be recomputed.
      await scheduler.refreshTimer();
      _initialSnapshot = _snapshot();
      return true;
    } on LedgerFailure catch (failure) {
      _formError = failure.message;
      _fieldErrors = failure.fieldErrors;
      return false;
    } on Object {
      _formError = '保存计划失败，请重试';
      return false;
    } finally {
      _submitting = false;
      _notify();
    }
  }

  ScheduledPlanInput? _buildInput(TransactionTemplateDraft templateDraft) {
    final errors = <String, String>{};
    final start = _parseDate(startDateController.text);
    if (startDateController.text.trim().isNotEmpty && start == null) {
      errors[ScheduledTransactionRules.startDateField] = '请输入有效的开始日期';
    }
    final endText = endDateController.text.trim();
    final end = endText.isEmpty ? null : _parseDate(endText);
    if (endText.isNotEmpty && end == null) {
      errors[ScheduledTransactionRules.endDateField] = '请输入有效的结束日期';
    }
    final minuteOfDay = _parseTime(timeController.text);
    if (timeController.text.trim().isNotEmpty && minuteOfDay == null) {
      errors[ScheduledTransactionRules.timeField] = '请输入有效的入账时间';
    }
    final interval = int.tryParse(intervalController.text.trim());
    if (_frequency == ScheduledFrequency.everyNDays &&
        (interval == null || interval <= 0)) {
      errors[ScheduledTransactionRules.intervalDaysField] = '每 N 天需要填写正整数天数';
    }
    if (errors.isNotEmpty) {
      _fieldErrors = errors;
      _formError = '请检查计划';
      return null;
    }
    return ScheduledPlanInput(
      template: templateDraft,
      timezoneId: _timezoneId,
      startDate: start,
      endDate: end,
      minuteOfDay: minuteOfDay,
      frequency: _frequency,
      weekdays: _weekdays,
      monthDays: _monthDays,
      yearlyDate: _yearlyDate,
      intervalDays: _frequency == ScheduledFrequency.everyNDays
          ? interval
          : null,
    );
  }

  /// Strict `YYYY-MM-DD` parser that rejects a normalised invalid day.
  static DateTime? _parseDate(String value) {
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value.trim());
    if (match == null) {
      return null;
    }
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    if (year < 1 || year > 9999) {
      return null;
    }
    final parsed = DateTime.utc(year, month, day);
    if (parsed.year != year || parsed.month != month || parsed.day != day) {
      return null;
    }
    return parsed;
  }

  static int? _parseTime(String value) {
    final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(value.trim());
    if (match == null) {
      return null;
    }
    final hour = int.parse(match.group(1)!);
    final minute = int.parse(match.group(2)!);
    if (hour > 23 || minute > 59) {
      return null;
    }
    return hour * 60 + minute;
  }

  String _snapshot() => <String>[
    _frequency.code,
    startDateController.text,
    endDateController.text,
    timeController.text,
    intervalController.text,
    _timezoneId,
    (_weekdays.toList()..sort()).join(','),
    (_monthDays.map((option) => option.storedValue).toList()..sort()).join(','),
    _yearlyDate?.storedValue.toString() ?? '',
    '${_fields?.isDirty ?? false}',
  ].join('|');

  void _notify() => notifyListeners();

  @override
  void dispose() {
    _fields?.removeListener(_onFieldsChanged);
    _fields?.dispose();
    startDateController.dispose();
    endDateController.dispose();
    timeController.dispose();
    intervalController.dispose();
    super.dispose();
  }
}
