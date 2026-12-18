import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/core/errors/app_failure.dart';
import 'package:where_my_money/core/errors/result.dart';
import 'package:where_my_money/core/ids/uuid_v7_generator.dart';
import 'package:where_my_money/data/local/app_database.dart';
import 'package:where_my_money/data/repositories/drift_app_settings_repository.dart';
import 'package:where_my_money/data/repositories/drift_ledger_repositories.dart';
import 'package:where_my_money/data/repositories/drift_template_repository.dart';
import 'package:where_my_money/data/unit_of_work/drift_ledger_uow.dart';
import 'package:where_my_money/domain/entities/account.dart';
import 'package:where_my_money/domain/entities/category.dart';
import 'package:where_my_money/domain/services/account_service.dart';
import 'package:where_my_money/domain/services/category_service.dart';
import 'package:where_my_money/domain/services/ledger_bootstrap_service.dart';
import 'package:where_my_money/domain/services/schedule_service.dart';
import 'package:where_my_money/domain/services/template_service.dart';
import 'package:where_my_money/domain/value_objects/ledger_commands.dart';

import 'mutable_clock.dart';

T success<T>(Result<T, LedgerFailure> result) {
  if (result case Success<T, LedgerFailure>(:final value)) return value;
  fail('Expected success, got ${(result as Failure<T, LedgerFailure>).error}');
}

LedgerFailure failure<T>(Result<T, LedgerFailure> result) {
  expect(result, isA<Failure<T, LedgerFailure>>());
  return (result as Failure<T, LedgerFailure>).error;
}

final class LedgerHarness {
  LedgerHarness([AppDatabase? database])
    : db = database ?? AppDatabase.inMemory() {
    uow = DriftLedgerUnitOfWork(db, clock: clock);
    accounts = AccountService(uow, ids: ids);
    categories = CategoryService(uow, ids: ids);
    settings = DriftAppSettingsRepository(db, uow, ids: ids);
    bootstrap = LedgerBootstrapService(uow, ids: ids);
    accountReads = DriftAccountRepository(db);
    categoryReads = DriftCategoryRepository(db);
    templateService = TemplateService(uow, ids: ids);
    scheduleService = ScheduleService(uow, ids: ids);
    templateReads = DriftTemplateRepository(db);
  }
  final AppDatabase db;
  final clock = MutableClock(1700000000000);
  final ids = UuidV7Generator();
  late final DriftLedgerUnitOfWork uow;
  late final AccountService accounts;
  late final CategoryService categories;
  late final DriftAppSettingsRepository settings;
  late final LedgerBootstrapService bootstrap;
  late final DriftAccountRepository accountReads;
  late final DriftCategoryRepository categoryReads;
  late final TemplateService templateService;
  late final ScheduleService scheduleService;
  late final DriftTemplateRepository templateReads;

  Future<String> createAccount({
    String name = '现金',
    String currency = 'CNY',
    int amount = 0,
    AccountNature nature = AccountNature.asset,
    AccountType type = AccountType.cash,
  }) async => success(
    await accounts.create(
      CreateAccountWithOpening(
        details: AccountDetails(
          name: name,
          currencyCode: currency,
          nature: nature,
          accountType: type,
        ),
        occurredAt: 12345,
        openingAmountMinor: amount,
        utcOffsetMinutes: 480,
      ),
    ),
  );
  Future<String> createCategory(
    String name, {
    CategoryKind kind = CategoryKind.expense,
    String? parent,
  }) async => success(
    await categories.create(
      CreateCategory(CategoryDetails(name: name, kind: kind, parentId: parent)),
    ),
  );
  Future<int> count(String table) async =>
      (await db.customSelect('SELECT COUNT(*) AS n FROM $table').getSingle())
          .read<int>('n');
  Future<void> close() => db.close();
}
