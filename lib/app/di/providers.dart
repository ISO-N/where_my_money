import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ids/id_generator.dart';
import '../../core/ids/uuid_v7_generator.dart';
import '../../core/time/clock.dart';
import '../../core/time/ledger_calendar.dart';
import '../../data/local/app_database.dart' show AppDatabase;
import '../../data/repositories/drift_app_settings_repository.dart';
import '../../data/repositories/drift_ledger_repositories.dart';
import '../../data/unit_of_work/drift_ledger_uow.dart';
import '../../domain/entities/account_snapshot.dart';
import '../../domain/entities/app_setting.dart';
import '../../domain/entities/category.dart';
import '../../domain/ports/ledger_unit_of_work.dart';
import '../../domain/repositories/account_repository.dart';
import '../../domain/repositories/app_settings_repository.dart';
import '../../domain/repositories/category_repository.dart';
import '../../domain/services/account_service.dart';
import '../../domain/services/category_service.dart';
import '../../domain/services/ledger_bootstrap_service.dart';
import '../bootstrap.dart';

final clockProvider = Provider<Clock>((ref) => const SystemClock());
final idGeneratorProvider = Provider<IdGenerator>(
  (ref) => UuidV7Generator(clock: ref.watch(clockProvider)),
);

/// One owned instance per root container. Navigation never recreates it.
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final database = AppDatabase();
  ref.onDispose(() => unawaited(database.close()));
  return database;
});
final ledgerUnitOfWorkProvider = Provider<LedgerUnitOfWork>(
  (ref) => DriftLedgerUnitOfWork(
    ref.watch(appDatabaseProvider),
    clock: ref.watch(clockProvider),
  ),
);
final accountServiceProvider = Provider<AccountService>(
  (ref) => AccountService(
    ref.watch(ledgerUnitOfWorkProvider),
    ids: ref.watch(idGeneratorProvider),
  ),
);
final categoryServiceProvider = Provider<CategoryService>(
  (ref) => CategoryService(
    ref.watch(ledgerUnitOfWorkProvider),
    ids: ref.watch(idGeneratorProvider),
  ),
);
final appSettingsRepositoryProvider = Provider<AppSettingsRepository>(
  (ref) => DriftAppSettingsRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(ledgerUnitOfWorkProvider),
    ids: ref.watch(idGeneratorProvider),
  ),
);
final ledgerBootstrapServiceProvider = Provider<LedgerBootstrapService>(
  (ref) => LedgerBootstrapService(
    ref.watch(ledgerUnitOfWorkProvider),
    ids: ref.watch(idGeneratorProvider),
  ),
);
final accountRepositoryProvider = Provider<AccountRepository>(
  (ref) => DriftAccountRepository(ref.watch(appDatabaseProvider)),
);
final categoryRepositoryProvider = Provider<CategoryRepository>(
  (ref) => DriftCategoryRepository(ref.watch(appDatabaseProvider)),
);

final accountsProvider = StreamProvider<List<AccountWithBalance>>(
  (ref) => ref.watch(accountRepositoryProvider).watchWithBalances(),
);
final categoriesProvider = StreamProvider<List<Category>>(
  (ref) => ref.watch(categoryRepositoryProvider).watch(),
);
final settingsProvider = StreamProvider<List<AppSetting>>(
  (ref) => ref.watch(appSettingsRepositoryProvider).watch(),
);
final ledgerCalendarProvider = Provider<AsyncValue<LedgerCalendar>>(
  (ref) => ref.watch(settingsProvider).whenData((rows) {
    final zones = rows.where((row) => row.key == 'ledger.timezone');
    return LedgerCalendar(
      zones.isEmpty ? 'Etc/UTC' : zones.single.value as String,
    );
  }),
);
final accountEditorProvider = FutureProvider.autoDispose
    .family<AccountEditorSnapshot?, String>(
      (ref, id) => ref.watch(accountRepositoryProvider).loadEditor(id),
    );

final appBootstrapProvider =
    AsyncNotifierProvider<BootstrapController, BootstrapInfo>(
      BootstrapController.new,
      retry: (_, _) => null,
    );

class BootstrapController extends AsyncNotifier<BootstrapInfo> {
  @override
  Future<BootstrapInfo> build() => _inspect();
  Future<BootstrapInfo> _inspect() => inspectBootstrap(
    ref.read(appDatabaseProvider),
    ref.read(ledgerBootstrapServiceProvider),
  );
  Future<void> retry() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(_inspect);
  }

  void ledgerCreated() {
    final info = state.requireValue;
    state = AsyncData(
      BootstrapInfo(sqliteVersion: info.sqliteVersion, isEmpty: false),
    );
  }
}
