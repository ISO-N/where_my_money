import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/di/providers.dart';
import '../../core/errors/app_failure.dart';
import '../../core/errors/result.dart';
import '../../core/money/money_parser.dart';
import '../../core/time/ledger_calendar.dart';
import '../../domain/entities/account.dart';
import '../../domain/entities/app_setting.dart';
import '../../domain/entities/category.dart';
import '../../domain/value_objects/ledger_commands.dart';
import '../../domain/value_objects/reconciliation_commands.dart';
import '../../domain/value_objects/reference_report.dart';
import '../../domain/value_objects/revision.dart';

final class CommandState {
  const CommandState({this.busy = false, this.error});
  final bool busy;
  final Object? error;
}

abstract class CommandController extends Notifier<CommandState> {
  @override
  CommandState build() => const CommandState();
  void reset() {
    state = const CommandState();
  }

  Future<T?> execute<T>(
    Future<Result<T, LedgerFailure>> Function() command,
  ) async {
    if (state.busy) return null;
    state = const CommandState(busy: true);
    try {
      final result = await command();
      if (!ref.mounted) return null;
      switch (result) {
        case Success(:final value):
          state = const CommandState();
          return value;
        case Failure(:final error):
          state = CommandState(error: error);
          return null;
      }
    } catch (error) {
      if (ref.mounted) state = CommandState(error: error);
      return null;
    }
  }

  Future<bool> perform(
    Future<Result<void, LedgerFailure>> Function() command,
  ) async =>
      await execute(() async => (await command()).map((_) => true)) ?? false;
}

int _amount(String text) => const MoneyParser()
    .parse(text)
    .fold(success: (value) => value, failure: (error) => throw error);

final onboardingControllerProvider =
    NotifierProvider<OnboardingController, CommandState>(
      OnboardingController.new,
    );

class OnboardingController extends CommandController {
  Future<bool> create({
    required String currency,
    required String timezone,
    String? accountName,
    String amount = '0',
  }) async {
    final id = await execute(() async {
      final now = ref.read(clockProvider).nowMs;
      final calendar = LedgerCalendar(timezone);
      return ref
          .read(ledgerBootstrapServiceProvider)
          .createNewLedger(
            CreateLedger(
              timezone: timezone,
              displayCurrency: currency,
              firstAccount: accountName == null
                  ? null
                  : CreateAccountWithOpening(
                      details: AccountDetails(
                        name: accountName,
                        currencyCode: currency,
                      ),
                      occurredAt: now,
                      utcOffsetMinutes: calendar.offsetMinutesAt(now),
                      openingAmountMinor: _amount(amount),
                    ),
            ),
          );
    });
    if (id == null) return false;
    ref.read(appBootstrapProvider.notifier).ledgerCreated();
    return true;
  }
}

final accountControllerProvider =
    NotifierProvider<AccountController, CommandState>(AccountController.new);

class AccountController extends CommandController {
  Future<AccountId?> createGroup(CreateAccountGroup command) =>
      execute(() => ref.read(accountServiceProvider).createGroup(command));

  Future<AccountId?> createSubAccount(
    AccountId parentId,
    CreateAccountWithOpening child,
  ) => execute(
    () => ref
        .read(accountServiceProvider)
        .createSubAccount(CreateSubAccount(parentId: parentId, child: child)),
  );

  Future<bool> create(
    AccountDetails details,
    String amount,
    LocalDate date,
    String timezone,
  ) async =>
      await execute(() async {
        final calendar = LedgerCalendar(timezone);
        final time = calendar.startOfDate(date);
        return ref
            .read(accountServiceProvider)
            .create(
              CreateAccountWithOpening(
                details: details,
                openingAmountMinor: _amount(amount),
                occurredAt: time,
                utcOffsetMinutes: calendar.offsetMinutesAt(time),
              ),
            );
      }) !=
      null;
  Future<bool> update(Account old, AccountDetails details) => perform(
    () => ref
        .read(accountServiceProvider)
        .update(
          UpdateAccount(
            id: old.id,
            expectedRevision: Revision(old.metadata.revision),
            details: details,
          ),
        ),
  );
  Future<bool> reorderAccounts(List<Account> ordered) => perform(
    () => ref.read(accountServiceProvider).reorder(ReorderAccounts(ordered)),
  );
  Future<bool> updateOpening(OpeningTransaction old, String amount) => perform(
    () => ref
        .read(accountServiceProvider)
        .updateOpening(
          UpdateOpening(
            accountId: old.accountId,
            expectedRevision: Revision(old.metadata.revision),
            amountMinor: _amount(amount),
          ),
        ),
  );
  Future<ReferenceReport?> inspect(String id) => execute(
    () async =>
        Success(await ref.read(accountServiceProvider).inspectDelete(id)),
  );
  Future<bool> delete(Account old) => perform(
    () => ref
        .read(accountServiceProvider)
        .delete(old.id, Revision(old.metadata.revision)),
  );
  Future<bool> advanceReconciled(Account account, int timestamp) => perform(
    () => ref
        .read(accountReconciliationServiceProvider)
        .advance(
          AdvanceAccountReconciliation(
            accountId: account.id,
            expectedRevision: Revision(account.metadata.revision),
            reconciledUntilAt: timestamp,
          ),
        ),
  );
}

final categoryControllerProvider =
    NotifierProvider<CategoryController, CommandState>(CategoryController.new);

class CategoryController extends CommandController {
  Future<bool> save(Category? old, CategoryDetails details) async {
    if (old == null) {
      return await execute(
            () => ref
                .read(categoryServiceProvider)
                .create(CreateCategory(details)),
          ) !=
          null;
    }
    return perform(
      () => ref
          .read(categoryServiceProvider)
          .update(
            UpdateCategory(
              id: old.id,
              expectedRevision: Revision(old.metadata.revision),
              details: details,
            ),
          ),
    );
  }

  Future<bool> reorderCategories(List<Category> ordered) => perform(
    () => ref.read(categoryServiceProvider).reorder(ReorderCategories(ordered)),
  );

  Future<ReferenceReport?> inspect(String id) => execute(
    () async =>
        Success(await ref.read(categoryServiceProvider).inspectDelete(id)),
  );
  Future<bool> delete(Category old) => perform(
    () => ref
        .read(categoryServiceProvider)
        .delete(old.id, Revision(old.metadata.revision)),
  );
}

final settingsControllerProvider =
    NotifierProvider<SettingsController, CommandState>(SettingsController.new);

class SettingsController extends CommandController {
  Future<bool> save(String key, Object? value, AppSetting? old) => perform(
    () => ref
        .read(appSettingsRepositoryProvider)
        .set(
          key,
          value,
          expectedRevision: old == null
              ? null
              : Revision(old.metadata.revision),
        ),
  );
}
