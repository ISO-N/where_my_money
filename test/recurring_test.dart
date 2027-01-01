import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/entry_template.dart';
import 'package:where_my_money/domain/journal.dart';
import 'package:where_my_money/domain/presets.dart';
import 'package:where_my_money/domain/rates.dart';
import 'package:where_my_money/domain/receipt.dart';
import 'package:where_my_money/domain/recurring.dart';

import 'fixtures/receipts.dart';

const _bank = 'bank';
const _usd = 'usd';

EntryTemplate _template({
  String id = 'template',
  String name = '月底房租',
  CategoryType type = CategoryType.expense,
  String code = 'CNY',
  Ledger? book = Ledger.daily,
  Category category = Category.dairy,
  int? total = 300000,
  String title = '房租',
  List<Item> items = const [],
  List<TemplatePayment> payments = const [TemplatePayment(_bank)],
}) => EntryTemplate(
  id: id,
  name: name,
  type: type,
  code: code,
  book: book,
  category: category,
  total: total,
  title: title,
  items: items,
  payments: payments,
);

RecurringRule _rule({
  String id = 'rent',
  int version = 0,
  String name = '房租',
  EntryTemplate? template,
  bool enabled = true,
  RecurringMode mode = RecurringMode.automatic,
  DateTime? start,
  DateTime? end,
  int atMinutes = 9 * 60,
  int utcOffsetMinutes = 480,
  RecurringFrequency frequency = const RecurringDaily(),
}) => RecurringRule(
  id: id,
  version: version,
  name: name,
  template: template ?? _template(),
  enabled: enabled,
  mode: mode,
  startDate: start ?? DateTime.utc(2025, 1, 1),
  endDate: end,
  atMinutes: atMinutes,
  utcOffsetMinutes: utcOffsetMinutes,
  frequency: frequency,
);

List<String> _dates(Iterable<RecurringOccurrence> occurrences) => [
  for (final occurrence in occurrences)
    '${occurrence.localDate.year}-'
        '${occurrence.localDate.month.toString().padLeft(2, '0')}-'
        '${occurrence.localDate.day.toString().padLeft(2, '0')}',
];

void main() {
  group('rule validation', () {
    test('accepts complete automatic and blank confirmation rules', () {
      _rule().validate(receiptAccounts, Ledger.values);
      final blank = _rule(
        mode: RecurringMode.confirmation,
        template: _template(
          total: null,
          items: const [Item('', 0, 0, Ledger.daily, Category.dairy)],
        ),
      );
      expect(blank.scheduleErrors(), isEmpty);
      expect(blank.isActive, isTrue);
      blank.validate(receiptAccounts, Ledger.values);
    });

    test('reports blank identity, version and time bounds', () {
      expect(_rule(id: '  ').scheduleErrors(), contains('请填写周期规则标识'));
      expect(_rule(name: '  ').scheduleErrors(), contains('请填写周期规则名称'));
      expect(_rule(version: -1).scheduleErrors(), contains('规则版本不能为负数'));
      expect(
        _rule(atMinutes: -1).scheduleErrors(),
        contains('计划时刻应在当天 00:00 至 23:59 之间'),
      );
      expect(
        _rule(atMinutes: 1440).scheduleErrors(),
        contains('计划时刻应在当天 00:00 至 23:59 之间'),
      );
      expect(
        _rule(utcOffsetMinutes: -721).scheduleErrors(),
        contains('UTC 偏移应在 -12:00 至 +14:00 之间'),
      );
      expect(
        _rule(utcOffsetMinutes: 841).scheduleErrors(),
        contains('UTC 偏移应在 -12:00 至 +14:00 之间'),
      );
      expect(
        () => _rule(atMinutes: 1440).validateSyntax(),
        throwsFormatException,
      );
      expect(
        _rule(atMinutes: 1439, utcOffsetMinutes: 840).scheduleErrors(),
        isEmpty,
      );
      expect(
        _rule(atMinutes: 0, utcOffsetMinutes: -720).scheduleErrors(),
        isEmpty,
      );
    });

    test('rejects inverted dates and invalid recurrence options', () {
      expect(
        _rule(
          start: DateTime.utc(2025, 2, 2),
          end: DateTime.utc(2025, 2, 1),
        ).scheduleErrors(),
        contains('结束日期不能早于开始日期'),
      );
      for (final frequency in <RecurringFrequency>[
        const RecurringEveryNDays(0),
        const RecurringEveryNDays(-3),
        RecurringWeekly(const []),
        RecurringWeekly(const [0]),
        RecurringWeekly(const [8]),
        RecurringMonthly(const []),
        RecurringMonthly(const [MonthlyDayOfMonth(0)]),
        RecurringMonthly(const [MonthlyDayOfMonth(32)]),
        RecurringMonthly(const [MonthlyLastDayOfMonth(0)]),
        RecurringMonthly(const [MonthlyLastDayOfMonth(32)]),
        RecurringYearly(const []),
        RecurringYearly(const [(month: 13, day: 1)]),
        RecurringYearly(const [(month: 2, day: 30)]),
        RecurringYearly(const [(month: 4, day: 31)]),
      ]) {
        expect(frequency.isValid, isFalse, reason: '$frequency');
        expect(_rule(frequency: frequency).scheduleErrors(), isNotEmpty);
      }
      expect(RecurringWeekly(const [5, 1, 5, 3]).weekdays, [1, 3, 5]);
      expect(RecurringYearly(const [(month: 2, day: 29)]).isValid, isTrue);
    });

    test(
      'requires fixed book/account and complete payload for automatic rules',
      () {
        expect(
          () =>
              _rule(template: _template(book: null))
                  .validate(receiptAccounts, Ledger.values),
          throwsFormatException,
        );
        expect(
          () =>
              _rule(template: _template(payments: const []))
                  .validate(receiptAccounts, Ledger.values),
          throwsFormatException,
        );
        expect(
          () =>
              _rule(template: _template(total: null))
                  .validate(receiptAccounts, Ledger.values),
          throwsFormatException,
        );
        expect(
          () => _rule(
            template: _template(
              items: const [
                Item('房租', 100, 1000, Ledger.daily, Category.dairy),
              ],
            ),
          ).validate(receiptAccounts, Ledger.values),
          throwsFormatException,
        );
        expect(
          () => _rule(
            template: _template(payments: const [TemplatePayment('missing')]),
          ).validate(receiptAccounts, Ledger.values),
          throwsFormatException,
        );
      },
    );
  });

  group('deterministic calendar schedule', () {
    test(
      'daily and interval schedules use calendar days and inclusive bounds',
      () {
        final daily = _rule(
          start: DateTime.utc(2025, 1, 1),
          end: DateTime.utc(2025, 1, 5),
        );
        expect(
          _dates(
            RecurringSchedule(daily)
                .between(DateTime.utc(2025, 1, 1), DateTime.utc(2025, 1, 5)),
          ),
          [
            '2025-01-01',
            '2025-01-02',
            '2025-01-03',
            '2025-01-04',
            '2025-01-05',
          ],
        );
        expect(
          _dates(
            RecurringSchedule(daily).between(
              DateTime.utc(2025, 1, 1),
              DateTime.utc(2025, 1, 5),
              includeStart: false,
              includeEnd: false,
            ),
          ),
          ['2025-01-02', '2025-01-03', '2025-01-04'],
        );
        expect(
          RecurringSchedule(daily)
              .between(DateTime.utc(2025, 1, 6), DateTime.utc(2025, 1, 10)),
          isEmpty,
        );
        expect(
          RecurringSchedule(daily)
              .between(DateTime.utc(2025, 1, 5), DateTime.utc(2025, 1, 1)),
          isEmpty,
        );

        final interval = _rule(
          start: DateTime.utc(2025, 1, 1),
          frequency: const RecurringEveryNDays(3),
        );
        expect(
          _dates(
            RecurringSchedule(interval)
                .between(DateTime.utc(2025, 1, 2), DateTime.utc(2025, 1, 10)),
          ),
          ['2025-01-04', '2025-01-07', '2025-01-10'],
        );
      },
    );

    test('large intervals and decades stay bounded and anchored to start', () {
      final rule = _rule(
        start: DateTime.utc(2000, 1, 1),
        frequency: const RecurringEveryNDays(400),
      );
      final occurrences = RecurringSchedule(rule)
          .between(DateTime.utc(2000, 1, 1), DateTime.utc(2100, 1, 1))
          .toList();
      expect(occurrences, hasLength(92));
      expect(_dates(occurrences).first, '2000-01-01');
      expect(_dates(occurrences)[1], '2001-02-04');
      expect(
        occurrences.every(
          (o) => o.localDate.difference(rule.startDate).inDays % 400 == 0,
        ),
        isTrue,
      );
      final sparse = _rule(
        start: DateTime.utc(2000, 1, 1),
        frequency: const RecurringEveryNDays(1000000000000),
      );
      expect(
        _dates(
          RecurringSchedule(sparse)
              .between(DateTime.utc(2000, 1, 1), DateTime.utc(2100, 1, 1)),
        ),
        ['2000-01-01'],
      );
    });

    test('weekly supports multiple sorted weekdays and clipped boundaries', () {
      final rule = _rule(
        start: DateTime.utc(2025, 1, 2),
        end: DateTime.utc(2025, 1, 20),
        frequency: RecurringWeekly(const [5, 1, 3]),
      );
      expect(rule.frequency, RecurringWeekly(const [1, 3, 5]));
      expect(
        _dates(
          RecurringSchedule(rule)
              .between(DateTime.utc(2025, 1, 1), DateTime.utc(2025, 1, 31)),
        ),
        [
          '2025-01-03',
          '2025-01-06',
          '2025-01-08',
          '2025-01-10',
          '2025-01-13',
          '2025-01-15',
          '2025-01-17',
          '2025-01-20',
        ],
      );
    });

    test(
      'monthly fixed days skip missing dates while last-day follows month end',
      () {
        final skipMissing = _rule(
          start: DateTime.utc(2024, 1, 1),
          end: DateTime.utc(2024, 5, 31),
          frequency: RecurringMonthly(const [MonthlyDayOfMonth(31)]),
        );
        expect(
          _dates(
            RecurringSchedule(skipMissing)
                .between(DateTime.utc(2024, 1, 1), DateTime.utc(2024, 12, 31)),
          ),
          ['2024-01-31', '2024-03-31', '2024-05-31'],
        );
        final monthEnd = _rule(
          start: DateTime.utc(2024, 1, 1),
          frequency: RecurringMonthly(const [MonthlyLastDayOfMonth()]),
        );
        expect(
          _dates(
            RecurringSchedule(monthEnd)
                .between(DateTime.utc(2024, 1, 1), DateTime.utc(2025, 2, 28)),
          ),
          [
            '2024-01-31',
            '2024-02-29',
            '2024-03-31',
            '2024-04-30',
            '2024-05-31',
            '2024-06-30',
            '2024-07-31',
            '2024-08-31',
            '2024-09-30',
            '2024-10-31',
            '2024-11-30',
            '2024-12-31',
            '2025-01-31',
            '2025-02-28',
          ],
        );
        final secondLast = _rule(
          start: DateTime.utc(2024, 1, 1),
          frequency: RecurringMonthly(const [MonthlyLastDayOfMonth(2)]),
        );
        expect(
          _dates(
            RecurringSchedule(secondLast)
                .between(DateTime.utc(2024, 1, 1), DateTime.utc(2024, 3, 31)),
          ),
          ['2024-01-30', '2024-02-28', '2024-03-30'],
        );
        final combined = _rule(
          start: DateTime.utc(2024, 2, 1),
          frequency: RecurringMonthly(const [
            MonthlyDayOfMonth(29),
            MonthlyLastDayOfMonth(),
          ]),
        );
        expect(
          _dates(
            RecurringSchedule(combined)
                .between(DateTime.utc(2024, 2, 1), DateTime.utc(2024, 3, 31)),
          ),
          ['2024-02-29', '2024-03-29', '2024-03-31'],
        );
      },
    );

    test('yearly dates skip invalid leap days and short-month days', () {
      final rule = _rule(
        start: DateTime.utc(2023, 1, 1),
        end: DateTime.utc(2028, 12, 31),
        frequency: RecurringYearly(const [
          (month: 2, day: 29),
          (month: 12, day: 31),
        ]),
      );
      expect(
        _dates(
          RecurringSchedule(rule)
              .between(DateTime.utc(2023, 1, 1), DateTime.utc(2028, 12, 31)),
        ),
        [
          '2023-12-31',
          '2024-02-29',
          '2024-12-31',
          '2025-12-31',
          '2026-12-31',
          '2027-12-31',
          '2028-02-29',
          '2028-12-31',
        ],
      );
    });

    test('yearly recurrence finds leap days across maximum Gregorian gaps', () {
      final rule = _rule(
        start: DateTime.utc(2096, 2, 29),
        frequency: RecurringYearly(const [(month: 2, day: 29)]),
      );
      expect(
        _dates(
          RecurringSchedule(rule)
              .between(DateTime.utc(2096, 1, 1), DateTime.utc(2110, 12, 31)),
        ),
        ['2096-02-29', '2104-02-29', '2108-02-29'],
      );
    });

    test('disabled rules produce no occurrences', () {
      final rule = _rule(enabled: false);
      expect(rule.isPaused, isTrue);
      expect(rule.isActive, isFalse);
      expect(
        RecurringSchedule(rule)
            .between(DateTime.utc(2025, 1, 1), DateTime.utc(2025, 1, 31)),
        isEmpty,
      );
      expect(
        RecurringSchedule(rule).dueThrough(DateTime.utc(2025, 12, 1)).complete,
        isTrue,
      );
    });
  });

  group('fixed offset, stable keys and paging', () {
    test('planned UTC uses fixed offset across local day boundaries', () {
      final west = _rule(
        start: DateTime.utc(2025, 1, 1),
        atMinutes: 23 * 60 + 30,
        utcOffsetMinutes: -300,
      );
      final east = _rule(
        start: DateTime.utc(2025, 1, 2),
        atMinutes: 30,
        utcOffsetMinutes: 840,
      );
      final westOccurrence = RecurringOccurrence.fromRule(
        west,
        DateTime.utc(2025, 1, 1),
      );
      final eastOccurrence = RecurringOccurrence.fromRule(
        east,
        DateTime.utc(2025, 1, 2),
      );
      expect(westOccurrence.plannedTime, DateTime.utc(2025, 1, 2, 4, 30));
      expect(eastOccurrence.plannedTime, DateTime.utc(2025, 1, 1, 10, 30));
      expect(
        westOccurrence.key,
        'rent@${DateTime.utc(2025, 1, 2, 4, 30).millisecondsSinceEpoch}',
      );
      expect(
        eastOccurrence.key,
        'rent@${DateTime.utc(2025, 1, 1, 10, 30).millisecondsSinceEpoch}',
      );
      final entry = westOccurrence.buildEntry(accounts: receiptAccounts);
      expect(entry.time, DateTime.utc(2025, 1, 2, 4, 30));
      expect(entry.offset, -300);
      expect(entry.localTime, DateTime.utc(2025, 1, 1, 23, 30));
      expect(entry.id, westOccurrence.key);
      expect(
        occurrenceKey('rent', DateTime.utc(2025, 1, 2, 4, 30)),
        westOccurrence.key,
      );
      expect(
        () => RecurringOccurrence.fromRule(west, DateTime.utc(2025, 1, 2)),
        returnsNormally,
      );
      expect(
        () => occurrenceKey('', DateTime.utc(2025, 1, 1)),
        throwsFormatException,
      );
    });

    test('dueThrough injects now, pages without dropping occurrences', () {
      final rule = _rule(
        start: DateTime.utc(2025, 1, 1),
        end: DateTime.utc(2025, 1, 10),
        atMinutes: 9 * 60,
        utcOffsetMinutes: 480,
      );
      final schedule = RecurringSchedule(rule);
      expect(
        schedule.dueThrough(DateTime.utc(2025, 1, 1, 0, 59)).occurrences,
        isEmpty,
      );
      expect(
        schedule.dueThrough(DateTime.utc(2025, 1, 1, 1, 0)).occurrences,
        hasLength(1),
      );

      final seen = <String>[];
      DateTime? after;
      var pages = 0;
      while (true) {
        final page = schedule.dueThrough(
          DateTime.utc(2025, 2, 1),
          after: after,
          limit: 3,
        );
        pages++;
        seen.addAll(_dates(page.occurrences));
        if (page.complete) break;
        expect(page.nextAfter, isNotNull);
        expect(page.nextAfter!.isAfter(after ?? DateTime.utc(0)), isTrue);
        after = page.nextAfter;
      }
      expect(pages, 4);
      expect(seen, [
        '2025-01-01',
        '2025-01-02',
        '2025-01-03',
        '2025-01-04',
        '2025-01-05',
        '2025-01-06',
        '2025-01-07',
        '2025-01-08',
        '2025-01-09',
        '2025-01-10',
      ]);
      expect(
        () => schedule.dueThrough(DateTime.utc(2025, 1, 1), limit: 0),
        throwsFormatException,
      );
      final empty = schedule.dueThrough(DateTime.utc(2024, 12, 1));
      expect(empty.occurrences, isEmpty);
      expect(empty.complete, isTrue);
      expect(empty.nextAfter, isNull);
    });

    test('dueThrough handles a long offline history across many pages', () {
      final rule = _rule(
        start: DateTime.utc(2020, 1, 1),
        end: DateTime.utc(2025, 12, 31),
      );
      final schedule = RecurringSchedule(rule);
      final seen = <String>[];
      DateTime? after;
      var pages = 0;
      while (true) {
        final page = schedule.dueThrough(
          DateTime.utc(2026, 1, 2),
          after: after,
          limit: 100,
        );
        pages++;
        seen.addAll(_dates(page.occurrences));
        if (page.complete) break;
        after = page.nextAfter;
      }
      expect(pages, 22);
      expect(seen, hasLength(2192));
      expect(seen.toSet(), hasLength(seen.length));
      expect(seen.first, '2020-01-01');
      expect(seen.last, '2025-12-31');
    });

    test('occurrence state enforces status invariants', () {
      final automatic = _rule();
      final confirmation = _rule(
        id: 'confirm',
        mode: RecurringMode.confirmation,
      );
      final automaticOccurrence = RecurringOccurrence.fromRule(
        automatic,
        DateTime.utc(2025, 1, 1),
      );
      final confirmationOccurrence = RecurringOccurrence.fromRule(
        confirmation,
        DateTime.utc(2025, 1, 1),
      );
      expect(confirmationOccurrence.awaitsConfirmation, isTrue);
      expect(automaticOccurrence.awaitsConfirmation, isFalse);
      expect(
        () => RecurringOccurrenceState.pending(automaticOccurrence),
        throwsFormatException,
      );
      expect(
        () => RecurringOccurrenceState.failed(confirmationOccurrence),
        throwsFormatException,
      );
      final pending = RecurringOccurrenceState.pending(confirmationOccurrence);
      pending.validate();
      expect(pending.retryable, isFalse);
      final posted = RecurringOccurrenceState.posted(
        automaticOccurrence,
        entryId: 'entry',
      );
      posted.validate();
      final failed = RecurringOccurrenceState.failed(
        automaticOccurrence,
        error: '分类已隐藏',
      );
      failed.validate();
      expect(failed.retryable, isTrue);
      final skipped = RecurringOccurrenceState(
        key: pending.key,
        ruleId: pending.ruleId,
        plannedTime: pending.plannedTime,
        status: RecurringOccurrenceStatus.skipped,
      );
      skipped.validate();

      void rejects(RecurringOccurrenceState state) =>
          expect(state.validate, throwsFormatException);
      rejects(
        RecurringOccurrenceState(
          key: 'wrong',
          ruleId: pending.ruleId,
          plannedTime: pending.plannedTime,
          status: RecurringOccurrenceStatus.pending,
        ),
      );
      rejects(
        RecurringOccurrenceState(
          key: pending.key,
          ruleId: pending.ruleId,
          plannedTime: pending.plannedTime,
          status: RecurringOccurrenceStatus.pending,
          entryId: 'entry',
        ),
      );
      rejects(
        RecurringOccurrenceState(
          key: pending.key,
          ruleId: pending.ruleId,
          plannedTime: pending.plannedTime,
          status: RecurringOccurrenceStatus.skipped,
          error: '不应有',
        ),
      );
      rejects(
        RecurringOccurrenceState(
          key: failed.key,
          ruleId: failed.ruleId,
          plannedTime: failed.plannedTime,
          status: RecurringOccurrenceStatus.failed,
          entryId: 'entry',
        ),
      );
      rejects(
        RecurringOccurrenceState(
          key: posted.key,
          ruleId: posted.ruleId,
          plannedTime: posted.plannedTime,
          status: RecurringOccurrenceStatus.posted,
        ),
      );
      rejects(
        RecurringOccurrenceState(
          key: posted.key,
          ruleId: posted.ruleId,
          plannedTime: posted.plannedTime,
          status: RecurringOccurrenceStatus.posted,
          entryId: 'entry',
          error: '不应有',
        ),
      );
    });
  });

  group('entry generation', () {
    test('payroll preserves additions, deductions and expected totals', () {
      final rule = _rule(
        mode: RecurringMode.automatic,
        template: _template(
          name: '工资',
          type: CategoryType.income,
          book: Ledger.work,
          category: Category.salary,
          total: 1250000,
          title: '工资',
          items: payslipItems,
        ),
      );
      final occurrence = RecurringOccurrence.fromRule(
        rule,
        DateTime.utc(2025, 1, 10),
      );
      final entry = occurrence.buildEntry(
        accounts: receiptAccounts,
        books: Ledger.values,
      );
      entry.validate(receiptAccounts);
      expect(entry.type, CategoryType.income);
      expect(entry.total, 1250000);
      expect(entry.movements.single.amount, 1250000);
      expect(
        entry.totals.lines
            .where((line) => line.item.category.kind == LineKind.addition)
            .fold<int>(0, (sum, line) => sum + line.amount),
        1350000,
      );
      expect(entry.totals.deductions, 100000);
      expect(entry.totals.valid, isTrue);
      final report = Report([entry], 'CNY');
      expect(report.income, 1250000);
      expect(report.missing, isEmpty);
    });

    test(
      'split accounts preserve settlement and foreign-currency actual amounts',
      () {
        final rule = _rule(
          template: _template(
            total: 7200,
            payments: const [
              TemplatePayment(_bank, settled: 3600),
              TemplatePayment(_usd, settled: 3600, actual: 500),
            ],
          ),
        );
        final entry = RecurringOccurrence.fromRule(
          rule,
          DateTime.utc(2025, 1, 1),
        ).buildEntry(accounts: receiptAccounts);
        expect(entry.movements.map((m) => (m.accountId, m.amount, m.settled)), [
          (_bank, -3600, 3600),
          (_usd, -500, 3600),
        ]);
        final positions = Journal(
          base: 'CNY',
          accounts: receiptAccounts,
          books: Ledger.values,
          entries: [entry],
          valuations: const [],
          quotes: const [],
        ).positions(asOf: DateTime.utc(2025, 2, 1));
        expect(
          positions[_bank]!.balance,
          receiptAccounts[_bank]!.opening - 3600,
        );
        expect(positions[_usd]!.balance, receiptAccounts[_usd]!.opening - 500);
      },
    );

    test('transfer supports cross-currency destination actual and rejects missing actual', () {
      final transferCategory = Category.values.firstWhere(
        (category) => category.type == CategoryType.transfer,
      );
      final template = _template(
        type: CategoryType.transfer,
        book: Ledger.daily,
        category: transferCategory,
        total: 10000,
        title: '跨币种转账',
        payments: const [
          TemplatePayment(_bank),
          TemplatePayment(_usd, actual: 1350),
        ],
      );
      final rule = _rule(template: template);
      final entry = RecurringOccurrence.fromRule(
        rule,
        DateTime.utc(2025, 1, 1),
      ).buildEntry(accounts: receiptAccounts);
      expect(entry.transfer, isTrue);
      expect(entry.movements.map((m) => (m.accountId, m.amount, m.settled)), [
        (_bank, -10000, 10000),
        (_usd, 1350, 10000),
      ]);
      expect(
        () => _rule(
          template: _template(
            type: CategoryType.transfer,
            book: Ledger.daily,
            category: transferCategory,
            total: 10000,
            payments: const [TemplatePayment(_bank), TemplatePayment(_usd)],
          ),
        ).validate(receiptAccounts, Ledger.values),
        throwsFormatException,
      );
    });

    test('exchange rate snapshot is exact and missing rate keeps original currency', () {
      final template = _template(
        code: 'USD',
        total: 10000,
        payments: const [TemplatePayment(_usd)],
      );
      final rule = _rule(template: template);
      const quote = Quote('USD', 'CNY', '2025-01-01', '7.1234');
      final entry = RecurringOccurrence.fromRule(
        rule,
        DateTime.utc(2025, 1, 1),
      ).buildEntry(accounts: receiptAccounts, fx: const {'CNY': quote});
      expect(entry.fx['CNY']?.rate, '7.1234');
      expect(entry.inCurrency('CNY')!.single.amount, 71234);
      final missing = RecurringOccurrence.fromRule(
        rule,
        DateTime.utc(2025, 1, 2),
      ).buildEntry(accounts: receiptAccounts);
      expect(missing.code, 'USD');
      expect(missing.fx, isEmpty);
      expect(missing.inCurrency('CNY'), isNull);
      final report = Report([missing], 'CNY');
      expect(report.missing, [missing]);
      expect(report.additions, 0);
      expect(report.purchases, 0);
    });

    test('rejects mismatched plan time, totals and incomplete drafts', () {
      final rule = _rule(
        template: _template(
          items: const [Item('房租', 300000, 1000, Ledger.daily, Category.dairy)],
        ),
      );
      expect(
        () => rule.buildEntry(
          plannedTime: DateTime.utc(2025, 1, 1, 0),
          accounts: receiptAccounts,
        ),
        throwsFormatException,
      );
      expect(
        () => rule.buildEntry(
          plannedTime: rule.plannedUtc(DateTime.utc(2025, 1, 1)),
          accounts: receiptAccounts,
        ),
        returnsNormally,
      );
      expect(
        () =>
            _rule(
              template: _template(
                items: const [
                  Item('房租', 100, 1000, Ledger.daily, Category.dairy),
                ],
              ),
            ).buildEntry(
              plannedTime: DateTime.utc(2025, 1, 1, 1),
              accounts: receiptAccounts,
              books: Ledger.values,
            ),
        throwsFormatException,
      );
      expect(
        () =>
            _rule(
              mode: RecurringMode.confirmation,
              template: _template(total: null),
            ).buildEntry(
              plannedTime: DateTime.utc(2025, 1, 1, 1),
              accounts: receiptAccounts,
            ),
        throwsFormatException,
      );
    });

    test(
      'confirmation occurrence remains a draft without posting a transaction',
      () {
        final rule = _rule(
          id: 'draft',
          mode: RecurringMode.confirmation,
          template: _template(
            total: null,
            items: const [Item('', 0, 0, Ledger.daily, Category.dairy)],
          ),
        );
        final occurrence = RecurringOccurrence.fromRule(
          rule,
          DateTime.utc(2025, 1, 1),
        );
        expect(occurrence.awaitsConfirmation, isTrue);
        final state = RecurringOccurrenceState.pending(occurrence);
        expect(state.status, RecurringOccurrenceStatus.pending);
        expect(state.entryId, isNull);
        expect(rule.template.total, isNull);
        expect(rule.template.items.single.needsInput, isTrue);
      },
    );

    test('category and ledger validation reuse EntryTemplate rules', () {
      final wrongLedger = _rule(
        template: _template(book: Ledger.daily, category: Category.travel),
      );
      expect(
        () => wrongLedger.validate(receiptAccounts, Ledger.values),
        throwsFormatException,
      );
      final wrongKind = _template(
        type: CategoryType.income,
        book: Ledger.daily,
        category: Category.dairy,
      );
      expect(
        () =>
            _rule(template: wrongKind).validate(receiptAccounts, Ledger.values),
        throwsFormatException,
      );
      final splitTotalMismatch = _rule(
        template: _template(
          total: 1000,
          payments: const [
            TemplatePayment(_bank, settled: 400),
            TemplatePayment(_usd, settled: 500, actual: 100),
          ],
        ),
      );
      expect(
        () => splitTotalMismatch.validate(receiptAccounts, Ledger.values),
        throwsFormatException,
      );
      expect(
        () => _rule(
          mode: RecurringMode.confirmation,
          template: _template(book: null, total: null),
        ).validate(receiptAccounts, Ledger.values),
        throwsFormatException,
      );
    });
  });
}
