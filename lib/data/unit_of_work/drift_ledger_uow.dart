import 'dart:async';

import 'package:drift/drift.dart' show Variable;

import '../../core/errors/app_failure.dart';
import '../../core/text/name_normalizer.dart';
import '../../core/time/clock.dart';
import '../../domain/entities/account.dart' as domain;
import '../../domain/entities/app_setting.dart' as domain;
import '../../domain/entities/category.dart' as domain;
import '../../domain/ports/ledger_unit_of_work.dart';
import '../../domain/value_objects/reference_report.dart';
import '../../domain/value_objects/revision.dart';
import '../local/app_database.dart';
import '../local/dao/ledger_dao.dart';
import '../local/mutation_writer.dart';

final class _WriteQueue {
  Future<void> tail = Future.value();
  Future<T> run<T>(Future<T> Function() action) {
    final result = Completer<T>();
    tail = tail.then((_) async {
      try {
        result.complete(await action());
      } catch (error, stack) {
        result.completeError(error, stack);
      }
    });
    return result.future;
  }
}

final class DriftLedgerUnitOfWork implements LedgerUnitOfWork {
  DriftLedgerUnitOfWork(this.database, {this.clock = const SystemClock()})
    : _queue = _queues[database] ??= _WriteQueue();
  static final _queues = Expando<_WriteQueue>('ledger write queue');
  static final Object _zoneKey = Object();
  final AppDatabase database;
  final Clock clock;
  final _WriteQueue _queue;

  @override
  Future<T> run<T>(Future<T> Function(LedgerTx tx) body) {
    if (identical(Zone.current[_zoneKey], _queue)) {
      throw StateError(
        'Nested UoW.run would deadlock; reuse the current LedgerTx.',
      );
    }
    return _queue.run(
      () => runZoned(
        () => database.transaction(() async {
          final tx = DriftLedgerTx(database, clock);
          try {
            return await body(tx);
          } finally {
            tx._active = false;
          }
        }),
        zoneValues: {_zoneKey: _queue},
      ),
    );
  }
}

/// Data adapter: its writer is available to infrastructure jobs inside this tx.
final class DriftLedgerTx implements LedgerTx {
  DriftLedgerTx(this._db, Clock clock) {
    dao = LedgerDao(_db, ensureActive: _ensureActive);
    writer = MutationWriter(_db, clock, _ensureActive);
  }
  final AppDatabase _db;
  bool _active = true;
  late final LedgerDao dao;
  late final MutationWriter writer;
  void _ensureActive() {
    if (!_active) {
      throw StateError('LedgerTx cannot be used after its transaction.');
    }
  }

  @override
  MutationStamp prepareMutation(Iterable<RowMetadata> existing) =>
      writer.prepare(existing);
  @override
  Future<bool> isEmpty() => dao.isEmpty();
  @override
  Future<domain.Account?> account(String id) => dao.account(id);
  @override
  Future<List<domain.Account>> accounts({bool includeDeleted = false}) =>
      dao.accounts(includeDeleted: includeDeleted);
  @override
  Future<domain.Category?> category(String id) => dao.category(id);
  @override
  Future<List<domain.Category>> categories({bool includeDeleted = false}) =>
      dao.categories(includeDeleted: includeDeleted);
  @override
  Future<domain.AppSetting?> setting(String key) => dao.setting(key);
  @override
  Future<List<domain.AppSetting>> settings({bool includeDeleted = false}) =>
      dao.settings(includeDeleted: includeDeleted);
  @override
  Future<domain.OpeningTransaction?> opening(String id) => dao.opening(id);
  @override
  Future<domain.BalanceProjection?> projection(String id) => dao.projection(id);
  @override
  Future<List<RowMetadata>> transactionTagRelations(String transactionId) =>
      dao.transactionTagRelations(transactionId);
  @override
  Future<void> deleteTransactionTag(
    RowMetadata relation,
    MutationStamp stamp,
  ) => writer.update(
    BusinessTable.transactionTags,
    relation.id,
    Revision(relation.revision),
    {},
    stamp,
    deleted: true,
  );
  @override
  Future<bool> accountCurrencyReferenced(String id) =>
      dao.accountCurrencyReferenced(id);
  @override
  Future<ReferenceReport> accountReferences(String id) =>
      dao.accountReferences(id);
  @override
  Future<ReferenceReport> categoryReferences(Set<String> ids) =>
      dao.categoryReferences(ids);

  Map<String, Object?> _accountFields(domain.AccountDetails value) => {
    'name': validateName(value.name),
    'name_key': nameKey(value.name),
    'currency_code': value.currencyCode,
    'account_type': value.accountType == domain.AccountType.creditCard
        ? 'credit_card'
        : value.accountType.name,
    'nature': value.nature.name,
    'icon_key': value.iconKey,
    'color_argb': value.colorArgb,
    'sort_order': value.sortOrder,
    'is_hidden': value.isHidden ? 1 : 0,
    'include_in_statistics': value.includeInStatistics ? 1 : 0,
    'note': value.note,
  };
  Map<String, Object?> _categoryFields(domain.CategoryDetails value) => {
    'name': validateName(value.name),
    'name_key': nameKey(value.name),
    'kind': value.kind.name,
    'level': value.level,
    'parent_id': value.parentId,
    'icon_key': value.iconKey,
    'color_argb': value.colorArgb,
    'sort_order': value.sortOrder,
    'is_hidden': value.isHidden ? 1 : 0,
    'note': value.note,
  };

  @override
  Future<void> insertAccount(
    String id,
    domain.AccountDetails details,
    MutationStamp stamp,
  ) =>
      writer.insert(BusinessTable.accounts, id, _accountFields(details), stamp);
  @override
  Future<void> updateAccount(
    domain.Account account,
    domain.AccountDetails details,
    Revision expected,
    MutationStamp stamp,
  ) => writer.update(
    BusinessTable.accounts,
    account.id,
    expected,
    _accountFields(details),
    stamp,
  );
  @override
  Future<void> deleteAccount(
    domain.Account account,
    Revision expected,
    MutationStamp stamp,
  ) => writer.update(
    BusinessTable.accounts,
    account.id,
    expected,
    {},
    stamp,
    deleted: true,
  );
  @override
  Future<void> insertOpening(
    domain.OpeningTransaction opening,
    MutationStamp stamp,
  ) => writer.insert(BusinessTable.transactions, opening.metadata.id, {
    'kind': 'opening',
    'account_id': opening.accountId,
    'currency_code': opening.currencyCode,
    'amount_minor': opening.amountMinor,
    'occurred_at': opening.occurredAt,
    'utc_offset_minutes': opening.utcOffsetMinutes,
    'creation_hash': opening.creationHash,
  }, stamp);
  @override
  Future<void> updateOpening(
    domain.OpeningTransaction opening,
    int amountMinor,
    Revision expected,
    MutationStamp stamp,
  ) => writer.update(
    BusinessTable.transactions,
    opening.metadata.id,
    expected,
    {'amount_minor': amountMinor},
    stamp,
  );
  @override
  Future<void> deleteOpening(
    domain.OpeningTransaction opening,
    MutationStamp stamp,
  ) => writer.update(
    BusinessTable.transactions,
    opening.metadata.id,
    Revision(opening.metadata.revision),
    {},
    stamp,
    deleted: true,
  );

  @override
  Future<void> writeProjection(
    String id,
    int balanceMinor,
    MutationStamp stamp, {
    int? expectedBalance,
  }) async {
    _ensureActive();
    if (expectedBalance == null) {
      await _db.customInsert(
        'INSERT INTO account_balance_projections (account_id, balance_minor, calculated_at) VALUES (?, ?, ?)',
        variables: [
          Variable(id),
          Variable(balanceMinor),
          Variable(stamp.timeMs),
        ],
        updates: {_db.accountBalanceProjections},
      );
    } else {
      final count = await _db.customUpdate(
        'UPDATE account_balance_projections SET balance_minor = ?, calculated_at = ? WHERE account_id = ? AND balance_minor = ?',
        variables: [
          Variable(balanceMinor),
          Variable(stamp.timeMs),
          Variable(id),
          Variable(expectedBalance),
        ],
        updates: {_db.accountBalanceProjections},
      );
      if (count != 1) {
        throw const IntegrityFailure('Projection changed or is missing.');
      }
    }
  }

  @override
  Future<void> insertCategory(
    String id,
    domain.CategoryDetails details,
    MutationStamp stamp,
  ) => writer.insert(
    BusinessTable.categories,
    id,
    _categoryFields(details),
    stamp,
  );
  @override
  Future<void> updateCategory(
    domain.Category category,
    domain.CategoryDetails details,
    Revision expected,
    MutationStamp stamp,
  ) => writer.update(
    BusinessTable.categories,
    category.id,
    expected,
    _categoryFields(details),
    stamp,
  );
  @override
  Future<void> deleteCategory(
    domain.Category category,
    Revision expected,
    MutationStamp stamp,
  ) => writer.update(
    BusinessTable.categories,
    category.id,
    expected,
    {},
    stamp,
    deleted: true,
  );
  @override
  Future<void> insertSetting(
    String id,
    String key,
    String valueJson,
    int valueVersion,
    MutationStamp stamp,
  ) => writer.insert(BusinessTable.settings, id, {
    'setting_key': key,
    'value_json': valueJson,
    'value_version': valueVersion,
  }, stamp);
  @override
  Future<void> updateSetting(
    domain.AppSetting setting,
    String valueJson,
    int valueVersion,
    Revision expected,
    MutationStamp stamp,
  ) => writer.update(BusinessTable.settings, setting.metadata.id, expected, {
    'value_json': valueJson,
    'value_version': valueVersion,
  }, stamp);
  @override
  Future<void> deleteSetting(
    domain.AppSetting setting,
    Revision expected,
    MutationStamp stamp,
  ) => writer.update(
    BusinessTable.settings,
    setting.metadata.id,
    expected,
    {},
    stamp,
    deleted: true,
  );
}
