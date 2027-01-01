import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:where_my_money/data/repositories/money_repository.dart';
import 'package:where_my_money/data/services/exchange_rate_service.dart';
import 'package:where_my_money/domain/account.dart';
import 'package:where_my_money/domain/journal.dart';
import 'package:where_my_money/domain/presets.dart';
import 'package:where_my_money/domain/rates.dart';
import 'package:where_my_money/domain/receipt.dart';
import 'package:where_my_money/ui/features/accounts/accounts_view_model.dart';
import 'package:where_my_money/ui/features/home/home_view_model.dart';
import 'package:where_my_money/ui/features/statistics/statistics_view_model.dart';

class _OfflineRates extends ExchangeRateService {
  const _OfflineRates();

  @override
  Future<Quote> fetch(String from, String to, {String? day}) =>
      Future.error(StateError('unexpected rate fetch'));
}

class _OfflineTables extends ExchangeRateTableService {
  const _OfflineTables();

  @override
  Future<RateTable> fetch(RateProvider provider) =>
      Future.error(StateError('unexpected table fetch'));
}

Future<MoneyRepository> _open(Directory dir, String name) =>
    MoneyRepository.open(
      factory: databaseFactoryFfi,
      path: '${dir.path}/$name',
      exchangeRates: const _OfflineRates(),
      tableRates: const _OfflineTables(),
    );

void main() {
  sqfliteFfiInit();

  test('restore clears stale filters and keeps presentation choices', () async {
    final dir = await Directory.systemTemp.createTemp('wmm-view-restore-');
    final source = await _open(dir, 'source.db');
    final target = await _open(dir, 'target.db');
    addTearDown(() async {
      await target.close();
      await source.close();
      await dir.delete(recursive: true);
    });

    final now = DateTime.now();
    final cny = await source.addAccount(const Account('恢复账户', 'ebk:8', 100000));
    await source.addBook('恢复账本');
    await source.save(
      Entry(
        id: 'restored',
        type: CategoryType.expense,
        time: DateTime(now.year, now.month, now.day),
        code: 'CNY',
        total: 1200,
        movements: [Movement(cny, -1200, 1200)],
        items: const [Item('午餐', 1200, 1000, Ledger.daily, Category.dairy)],
      ),
    );

    final staleBook = await target.addBook('旧账本');
    final usd = await target.addAccount(
      const Account('美元账户', 'ebk:8', 5000, code: 'USD'),
    );
    final home = HomeViewModel(target, autoRefresh: false);
    addTearDown(home.dispose);
    final retainedHome = HomeViewModel(target, autoRefresh: false)
      ..selectBook(Ledger.daily.id);
    addTearDown(retainedHome.dispose);
    final accounts = AccountsViewModel(target, home);
    addTearDown(accounts.dispose);

    final presentationMonth = DateTime(now.year, now.month, 1);
    home
      ..setTab(HomeTab.statistics)
      ..setGross(true)
      ..setMonth(presentationMonth)
      ..selectBook(staleBook.id)
      ..setAccountFilter(usd);
    accounts.selectCurrency('USD');
    expect(accounts.summary.code, 'USD');
    expect(accounts.summary.positions[usd]!.balance, 5000);

    final saved = await source.createBackup();
    final opened = await target.openBackup(saved.path);
    try {
      final plan = await target.previewRestore(opened);
      try {
        await target.restoreBackup(plan);
      } finally {
        await plan.dispose();
      }
    } finally {
      await opened.dispose();
    }

    expect(home.book, isNull);
    expect(
      identical(
        retainedHome.book,
        target.data.books.singleWhere((book) => book.id == Ledger.daily.id),
      ),
      isTrue,
    );
    expect(home.accountFilter, isNull);
    expect(accounts.currency, isNull);
    expect(accounts.summary.code, 'CNY');
    expect(accounts.summary.assets, 98800);
    expect(accounts.summary.positions.keys, [cny]);
    expect(accounts.summary.missing, isEmpty);
    expect(home.tab, HomeTab.statistics);
    expect(home.gross, isTrue);
    expect(home.month, presentationMonth);
    expect(home.focusDay, presentationMonth.day);
  });

  test(
    'normal publication refreshes warmed account summary and keeps currency',
    () async {
      final dir = await Directory.systemTemp.createTemp('wmm-view-accounts-');
      final repo = await _open(dir, 'money.db');
      addTearDown(() async {
        await repo.close();
        await dir.delete(recursive: true);
      });

      final bank = await repo.addAccount(const Account('储蓄卡', 'ebk:8', 100000));
      final home = HomeViewModel(repo, autoRefresh: false);
      addTearDown(home.dispose);
      final accounts = AccountsViewModel(repo, home);
      addTearDown(accounts.dispose);

      accounts.selectCurrency('CNY');
      final warmed = accounts.summary;
      expect(warmed.assets, 100000);
      expect(warmed.positions[bank]!.balance, 100000);

      final now = DateTime.now();
      await repo.save(
        Entry(
          id: 'normal-save',
          type: CategoryType.expense,
          time: DateTime(now.year, now.month, now.day),
          code: 'CNY',
          total: 1200,
          movements: [Movement(bank, -1200, 1200)],
          items: const [Item('午餐', 1200, 1000, Ledger.daily, Category.dairy)],
        ),
      );

      expect(accounts.currency, 'CNY');
      expect(identical(accounts.summary, warmed), isFalse);
      expect(accounts.summary.code, 'CNY');
      expect(accounts.summary.assets, 98800);
      expect(accounts.summary.positions[bank]!.balance, 98800);
      expect(accounts.summary.positions[bank]!.value, 98800);
    },
  );

  test(
    'hidden series agree across totals, drilldown and missing rates',
    () async {
      final dir = await Directory.systemTemp.createTemp('wmm-view-stats-');
      final repo = await _open(dir, 'money.db');
      addTearDown(() async {
        await repo.close();
        await dir.delete(recursive: true);
      });

      final now = DateTime.now();
      final occurred = DateTime(now.year, now.month, now.day);
      final bank = await repo.addAccount(
        const Account('人民币卡', 'ebk:8', 100000),
      );
      final usd = await repo.addAccount(
        const Account('美元卡', 'ebk:8', 50000, code: 'USD'),
      );
      await repo.save(
        Entry(
          id: 'mixed-cny',
          type: CategoryType.expense,
          time: occurred,
          code: 'CNY',
          total: 5000,
          movements: [Movement(bank, -5000, 5000)],
          items: const [
            Item('午餐', 3000, 1000, Ledger.daily, Category.dairy),
            Item('旅行用品', 2000, 1000, Ledger.trip, Category.travel),
          ],
        ),
      );
      await repo.save(
        Entry(
          id: 'missing-usd',
          type: CategoryType.expense,
          time: occurred,
          code: 'USD',
          total: 2000,
          movements: [Movement(usd, -2000, 2000)],
          items: const [Item('海外行程', 2000, 1000, Ledger.trip, Category.travel)],
        ),
      );
      final home = HomeViewModel(repo, autoRefresh: false)
        ..setTab(HomeTab.statistics);
      addTearDown(home.dispose);
      final stats = StatisticsViewModel(home);
      addTearDown(stats.dispose);

      final period = stats.periods.single;
      final full = stats.visibleChart(period);
      expect(full.total, 5000);
      expect(
        full.groups.keys,
        unorderedEquals(['legacy/expense/食品', 'legacy/expense/出行']),
      );
      expect(full.groups['legacy/expense/食品']!.amount, 3000);
      expect(full.groups['legacy/expense/出行']!.amount, 2000);
      expect(
        full.groups['legacy/expense/食品']!.receipts.keys.map(
          (entry) => entry.id,
        ),
        ['mixed-cny'],
      );
      expect(
        full.groups['legacy/expense/出行']!.receipts.keys.map(
          (entry) => entry.id,
        ),
        ['mixed-cny'],
      );
      expect(
        stats.visibleEntries(period).map((entry) => entry.id),
        unorderedEquals(['mixed-cny', 'missing-usd']),
      );
      expect(stats.visibleMissingCurrencies, {'USD'});
      expect(stats.visibleMissingEntries(period).map((entry) => entry.id), [
        'missing-usd',
      ]);

      stats.toggleSeries('legacy/expense/出行');
      final hidden = stats.visibleChart(period);
      expect(hidden.total, 3000);
      expect(hidden.groups.keys, ['legacy/expense/食品']);
      expect(
        hidden.groups['legacy/expense/食品']!.receipts.keys.map(
          (entry) => entry.id,
        ),
        ['mixed-cny'],
      );
      expect(stats.visibleEntries(period).map((entry) => entry.id), [
        'mixed-cny',
      ]);
      expect(stats.visibleMissingCurrencies, isEmpty);
      expect(stats.visibleMissingEntries(period), isEmpty);

      stats.toggleSeries('legacy/expense/出行');
      expect(stats.visibleChart(period).total, 5000);
      expect(stats.visibleMissingCurrencies, {'USD'});
      expect(stats.visibleEntries(period), hasLength(2));
    },
  );
}
