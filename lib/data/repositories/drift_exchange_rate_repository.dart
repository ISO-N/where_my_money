import 'package:drift/drift.dart';

import '../../domain/models/exchange_rate.dart';
import '../../domain/models/ledger_failure.dart';
import '../../domain/repositories/exchange_rate_repository.dart';
import '../../domain/services/exchange_rate_rules.dart';
import '../../domain/time/ledger_time_service.dart';
import '../database/app_database.dart';
import '../database/ledger_write_queue.dart';

/// SQLite backed exchange rate repository.
class DriftExchangeRateRepository implements ExchangeRateRepository {
  DriftExchangeRateRepository({
    required this.database,
    required this.writeQueue,
    required this.timeSource,
  });

  final AppDatabase database;
  final LedgerWriteQueue writeQueue;
  final TimeSource timeSource;

  @override
  Future<ExchangeRatesSnapshot> loadSnapshot() async {
    final rows = await database
        .customSelect(
          'SELECT c.code AS currency, r.rate_scaled, r.source, r.fetched_at_ms, '
          'o.rate_scaled AS override_rate_scaled, '
          'o.updated_at_ms AS override_updated_at_ms '
          'FROM currencies c '
          'LEFT JOIN exchange_rates r ON r.currency = c.code '
          'LEFT JOIN exchange_rate_overrides o '
          'ON o.currency = c.code AND o.deleted_at_ms = 0 '
          'ORDER BY c.code',
        )
        .get();
    final metadata = await database
        .customSelect(
          'SELECT source, fetched_at_ms FROM exchange_rates '
          'WHERE fetched_at_ms IS NOT NULL '
          'ORDER BY fetched_at_ms DESC LIMIT 1',
        )
        .getSingleOrNull();
    return ExchangeRatesSnapshot(
      entries: <ExchangeRateEntry>[for (final row in rows) _mapEntry(row)],
      sourceId: metadata?.readNullable<String>('source'),
      fetchedAtMs: metadata?.readNullable<int>('fetched_at_ms'),
    );
  }

  @override
  Future<ExchangeRateEntry?> loadEntry(String currency) async {
    final row = await database
        .customSelect(
          'SELECT c.code AS currency, r.rate_scaled, r.source, r.fetched_at_ms, '
          'o.rate_scaled AS override_rate_scaled, '
          'o.updated_at_ms AS override_updated_at_ms '
          'FROM currencies c '
          'LEFT JOIN exchange_rates r ON r.currency = c.code '
          'LEFT JOIN exchange_rate_overrides o '
          'ON o.currency = c.code AND o.deleted_at_ms = 0 '
          'WHERE c.code = ?',
          variables: <Variable<Object>>[Variable<String>(currency)],
        )
        .getSingleOrNull();
    return row == null ? null : _mapEntry(row);
  }

  @override
  Future<ExchangeRateOverrideResult> saveOverride({
    required String currency,
    required int rateScaled,
  }) async {
    if (!ExchangeRateRules.canOverride(currency)) {
      throw LedgerFailure.validation('$currency 是基准币，汇率恒为 1，不能覆盖');
    }
    if (!ExchangeRateRules.isRepresentable(rateScaled)) {
      throw LedgerFailure.validation('汇率超出可保存范围');
    }
    return writeQueue.run(() {
      return database.transaction(() async {
        final existing = await _requireCurrency(currency);
        final active = await _activeOverride(currency);
        if (active != null && active.rateScaled == rateScaled) {
          // Saving the value that is already current is not a new version.
          return ExchangeRateOverrideResult(
            entry: existing,
            previousRateScaled: rateScaled,
          );
        }
        final now = timeSource.nowUtc().millisecondsSinceEpoch;
        final stoppedAt = await _nextDeletedAtMarker(currency, now);
        if (active != null) {
          await (database.update(database.exchangeRateOverrides)..where(
                (table) =>
                    table.currency.equals(currency) &
                    table.deletedAtMs.equals(kActiveExchangeRateOverride),
              ))
              .write(
                ExchangeRateOverridesCompanion(
                  deletedAtMs: Value<int>(stoppedAt),
                  updatedAtMs: Value<int>(now),
                ),
              );
        }
        await database
            .into(database.exchangeRateOverrides)
            .insert(
              ExchangeRateOverridesCompanion.insert(
                currency: currency,
                deletedAtMs: kActiveExchangeRateOverride,
                rateScaled: rateScaled,
                createdAtMs: now,
                updatedAtMs: now,
              ),
            );
        final updated = await _requireCurrency(currency);
        return ExchangeRateOverrideResult(
          entry: updated,
          previousRateScaled: active?.rateScaled,
        );
      });
    });
  }

  @override
  Future<int> deleteOverride(String currency) async {
    if (!ExchangeRateRules.canOverride(currency)) {
      throw LedgerFailure.validation('$currency 是基准币，汇率恒为 1，不能删除');
    }
    return writeQueue.run(() {
      return database.transaction(() async {
        final active = await _activeOverride(currency);
        if (active == null) {
          throw LedgerFailure.notFound('$currency 没有可删除的手工覆盖');
        }
        final now = timeSource.nowUtc().millisecondsSinceEpoch;
        final stoppedAt = await _nextDeletedAtMarker(currency, now);
        await (database.update(database.exchangeRateOverrides)..where(
              (table) =>
                  table.currency.equals(currency) &
                  table.deletedAtMs.equals(kActiveExchangeRateOverride),
            ))
            .write(
              ExchangeRateOverridesCompanion(
                deletedAtMs: Value<int>(stoppedAt),
                updatedAtMs: Value<int>(now),
              ),
            );
        return active.rateScaled;
      });
    });
  }

  @override
  Future<void> replaceFetchedRates({
    required Map<String, int> rates,
    required String sourceId,
    required int fetchedAtMs,
  }) async {
    final baseRate = rates[kBaseCurrencyCode];
    if (baseRate != kExchangeRateScale) {
      throw LedgerFailure.validation('刷新结果缺少基准币汇率');
    }
    return writeQueue.run(() {
      return database.transaction(() async {
        await database
            .update(database.exchangeRates)
            .write(
              const ExchangeRatesCompanion(
                rateScaled: Value<int?>(null),
                source: Value<String?>(null),
                fetchedAtMs: Value<int?>(null),
              ),
            );
        await _restoreBaseRow();
        for (final entry in rates.entries) {
          if (entry.key == kBaseCurrencyCode) {
            continue;
          }
          await (database.update(
            database.exchangeRates,
          )..where((table) => table.currency.equals(entry.key))).write(
            ExchangeRatesCompanion(
              rateScaled: Value<int?>(entry.value),
              source: Value<String?>(sourceId),
              fetchedAtMs: Value<int?>(fetchedAtMs),
            ),
          );
        }
      });
    });
  }

  @override
  Future<void> clearFetchedRates() {
    return writeQueue.run(() {
      return database.transaction(() async {
        await database
            .update(database.exchangeRates)
            .write(
              const ExchangeRatesCompanion(
                rateScaled: Value<int?>(null),
                source: Value<String?>(null),
                fetchedAtMs: Value<int?>(null),
              ),
            );
        await _restoreBaseRow();
      });
    });
  }

  @override
  Future<bool> clearFetchedRatesOlderThan(int maxAgeSeconds) async {
    if (maxAgeSeconds <= 0) {
      return false;
    }
    final now = timeSource.nowUtc().millisecondsSinceEpoch;
    final cutoff = now - maxAgeSeconds * Duration.millisecondsPerSecond;
    final expired = await database
        .customSelect(
          'SELECT COUNT(*) AS c FROM exchange_rates '
          'WHERE fetched_at_ms IS NOT NULL AND fetched_at_ms < ?',
          variables: <Variable<Object>>[Variable<int>(cutoff)],
        )
        .getSingle();
    if (expired.read<int>('c') == 0) {
      return false;
    }
    await clearFetchedRates();
    return true;
  }

  /// Writes the fixed base row back after a bulk clear.
  Future<void> _restoreBaseRow() async {
    await (database.update(
      database.exchangeRates,
    )..where((table) => table.currency.equals(kBaseCurrencyCode))).write(
      const ExchangeRatesCompanion(
        rateScaled: Value<int?>(kExchangeRateScale),
        source: Value<String?>(null),
        fetchedAtMs: Value<int?>(null),
      ),
    );
  }

  /// Stored values of [currency], rejected when the ledger does not have it.
  Future<ExchangeRateEntry> _requireCurrency(String currency) async {
    final entry = await loadEntry(currency);
    if (entry == null) {
      throw LedgerFailure.notFound('币种 $currency 不在本账本中');
    }
    return entry;
  }

  Future<_ActiveOverride?> _activeOverride(String currency) async {
    final row = await database
        .customSelect(
          'SELECT rate_scaled FROM exchange_rate_overrides '
          'WHERE currency = ? AND deleted_at_ms = 0',
          variables: <Variable<Object>>[Variable<String>(currency)],
        )
        .getSingleOrNull();
    if (row == null) {
      return null;
    }
    return _ActiveOverride(rateScaled: row.read<int>('rate_scaled'));
  }

  /// Stop marker of the version being replaced.
  ///
  /// Two modifications inside the same millisecond would collide on the
  /// `(currency, deleted_at_ms)` key, so the marker moves past every stop
  /// marker already stored for the currency.
  Future<int> _nextDeletedAtMarker(String currency, int now) async {
    final row = await database
        .customSelect(
          'SELECT MAX(deleted_at_ms) AS m FROM exchange_rate_overrides '
          'WHERE currency = ? AND deleted_at_ms > 0',
          variables: <Variable<Object>>[Variable<String>(currency)],
        )
        .getSingle();
    final previous = row.readNullable<int>('m') ?? 0;
    return previous >= now ? previous + 1 : now;
  }

  ExchangeRateEntry _mapEntry(QueryRow row) {
    return ExchangeRateEntry(
      currency: row.read<String>('currency'),
      fetchedRateScaled: row.readNullable<int>('rate_scaled'),
      fetchedAtMs: row.readNullable<int>('fetched_at_ms'),
      sourceId: row.readNullable<String>('source'),
      overrideRateScaled: row.readNullable<int>('override_rate_scaled'),
      overrideAtMs: row.readNullable<int>('override_updated_at_ms'),
    );
  }
}

class _ActiveOverride {
  const _ActiveOverride({required this.rateScaled});

  final int rateScaled;
}
