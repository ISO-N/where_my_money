import 'package:drift/drift.dart';

import '../../domain/models/ledger_failure.dart';
import '../../domain/repositories/settings_repository.dart';
import '../../domain/services/account_rules.dart';
import '../database/app_database.dart';
import '../database/ledger_write_queue.dart';

/// SQLite backed settings repository.
class DriftSettingsRepository implements SettingsRepository {
  DriftSettingsRepository({required this.database, required this.writeQueue});

  final AppDatabase database;
  final LedgerWriteQueue writeQueue;

  @override
  Future<CreditCardDisplay> loadCreditCardDisplay() async {
    final row = await (database.select(
      database.appSettings,
    )..where((table) => table.id.equals(1))).getSingleOrNull();
    return CreditCardDisplay.fromCode(row?.creditCardDisplay);
  }

  @override
  Future<bool> loadAutoSaveDraft() async {
    final row = await (database.select(
      database.appSettings,
    )..where((table) => table.id.equals(1))).getSingleOrNull();
    // A missing settings row means the ledger predates the switch: the design
    // default is enabled.
    return row?.autoSaveDraft ?? true;
  }

  @override
  Future<void> saveAutoSaveDraft(bool enabled) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final affected =
            await (database.update(
              database.appSettings,
            )..where((table) => table.id.equals(1))).write(
              AppSettingsCompanion(autoSaveDraft: Value<bool>(enabled)),
            );
        if (affected == 0) {
          throw LedgerFailure.notFound('账本设置不存在');
        }
      });
    });
  }

  @override
  Future<bool> loadAutoPostScheduledTransactions() async {
    final row = await (database.select(
      database.appSettings,
    )..where((table) => table.id.equals(1))).getSingleOrNull();
    // A missing settings row means the ledger predates the switch: the design
    // default is enabled.
    return row?.autoPostScheduledTransactions ?? true;
  }

  @override
  Future<void> saveAutoPostScheduledTransactions(bool enabled) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final affected =
            await (database.update(
              database.appSettings,
            )..where((table) => table.id.equals(1))).write(
              AppSettingsCompanion(
                autoPostScheduledTransactions: Value<bool>(enabled),
              ),
            );
        if (affected == 0) {
          throw LedgerFailure.notFound('账本设置不存在');
        }
      });
    });
  }

  @override
  Future<void> saveCreditCardDisplay(CreditCardDisplay display) {
    return writeQueue.run(() {
      return database.transaction(() async {
        final affected =
            await (database.update(
              database.appSettings,
            )..where((table) => table.id.equals(1))).write(
              AppSettingsCompanion(
                creditCardDisplay: Value<String>(display.code),
              ),
            );
        if (affected == 0) {
          throw LedgerFailure.notFound('账本设置不存在');
        }
      });
    });
  }
}
