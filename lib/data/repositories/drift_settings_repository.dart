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
