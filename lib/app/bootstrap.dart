import '../core/time/ledger_calendar.dart';
import '../data/local/app_database.dart';
import '../domain/services/ledger_bootstrap_service.dart';

final class BootstrapInfo {
  const BootstrapInfo({required this.sqliteVersion, required this.isEmpty});
  final String sqliteVersion;
  final bool isEmpty;
}

/// Opening triggers the existing migration/PRAGMA checks. Never resets a file.
Future<BootstrapInfo> inspectBootstrap(
  AppDatabase database,
  LedgerBootstrapService ledger,
) async {
  LedgerCalendar.validateTimezone('Etc/UTC');
  final version =
      (await database
              .customSelect('SELECT sqlite_version() AS version')
              .getSingle())
          .read<String>('version');
  return BootstrapInfo(sqliteVersion: version, isEmpty: await ledger.isEmpty());
}
