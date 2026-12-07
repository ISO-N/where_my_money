import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:where_my_money/domain/models/exchange_rate_settings.dart';
import 'package:where_my_money/domain/models/ledger_failure.dart';
import 'package:where_my_money/domain/services/account_rules.dart';

import '../support/test_ledger.dart';

void main() {
  late TestLedger ledger;

  Future<void> openLedger() async {
    ledger = await openTestLedger();
    addTearDown(ledger.close);
  }

  test('automatic draft saving defaults to enabled', () async {
    await openLedger();
    expect(await ledger.store.settings.loadAutoSaveDraft(), isTrue);
    final row = await ledger.database
        .customSelect('SELECT auto_save_draft FROM app_settings WHERE id = 1')
        .getSingle();
    expect(row.read<bool>('auto_save_draft'), isTrue);
  });

  test('the automatic save switch persists', () async {
    await openLedger();
    await ledger.store.settings.saveAutoSaveDraft(false);
    expect(await ledger.store.settings.loadAutoSaveDraft(), isFalse);
    final row = await ledger.database
        .customSelect('SELECT auto_save_draft FROM app_settings WHERE id = 1')
        .getSingle();
    expect(row.read<bool>('auto_save_draft'), isFalse);

    await ledger.store.settings.saveAutoSaveDraft(true);
    expect(await ledger.store.settings.loadAutoSaveDraft(), isTrue);
  });

  test('the credit card display still round trips', () async {
    await openLedger();
    expect(
      await ledger.store.settings.loadCreditCardDisplay(),
      CreditCardDisplay.debt,
    );
    await ledger.store.settings.saveCreditCardDisplay(
      CreditCardDisplay.availableCredit,
    );
    expect(
      await ledger.store.settings.loadCreditCardDisplay(),
      CreditCardDisplay.availableCredit,
    );
    // The two settings share one row and do not overwrite each other.
    await ledger.store.settings.saveAutoSaveDraft(false);
    expect(
      await ledger.store.settings.loadCreditCardDisplay(),
      CreditCardDisplay.availableCredit,
    );
    expect(await ledger.store.settings.loadAutoSaveDraft(), isFalse);
  });

  test(
    'missing settings rows are reported instead of silently written',
    () async {
      await openLedger();
      await ledger.database.customStatement('DELETE FROM app_settings');
      await expectLater(
        ledger.store.settings.saveAutoSaveDraft(false),
        throwsA(isA<LedgerFailure>()),
      );
      // Without the row the default stays enabled, so a fresh form still saves.
      expect(await ledger.store.settings.loadAutoSaveDraft(), isTrue);
    },
  );

  test('the switch only touches its own column', () async {
    await openLedger();
    await ledger.store.settings.saveCreditCardDisplay(
      CreditCardDisplay.availableCredit,
    );
    final before = await ledger.database
        .customSelect(
          'SELECT credit_card_display, auto_save_draft, '
          'COUNT(*) AS c FROM app_settings WHERE id = ?',
          variables: <Variable<Object>>[Variable<int>(1)],
        )
        .getSingle();
    expect(before.read<int>('c'), 1);
    await ledger.store.settings.saveAutoSaveDraft(false);
    final after = await ledger.database
        .customSelect(
          'SELECT credit_card_display, auto_save_draft FROM app_settings '
          'WHERE id = 1',
        )
        .getSingle();
    expect(
      after.read<String>('credit_card_display'),
      before.read<String>('credit_card_display'),
    );
    expect(after.read<bool>('auto_save_draft'), isFalse);
  });

  group('exchange rate settings', () {
    test('a fresh ledger starts with the documented defaults', () async {
      await openLedger();
      final settings = await ledger.store.settings.loadExchangeRateSettings();
      expect(settings, ExchangeRateSettings.defaults);
      expect(settings.sourceId, 'euro_central_bank');
      expect(settings.cacheExpirationSeconds, 0);
      expect(settings.autoUpdate, isFalse);
      expect(settings.sort, ExchangeRateSort.code);
      expect(settings.proxy, ExchangeRateProxy.system);
      expect(settings.skipTlsVerify, isFalse);
      expect(settings.cachesForever, isTrue);
      expect(settings.cacheDisabled, isFalse);
    });

    test(
      'every value persists and does not reset the other settings',
      () async {
        await openLedger();
        await ledger.store.settings.saveHideBalances(true);
        const updated = ExchangeRateSettings(
          sourceId: 'bank_of_canada',
          cacheExpirationSeconds: 3600,
          autoUpdate: true,
          sort: ExchangeRateSort.rate,
          proxy: 'http://127.0.0.1:8080',
          skipTlsVerify: true,
        );
        await ledger.store.settings.saveExchangeRateSettings(updated);
        expect(await ledger.store.settings.loadExchangeRateSettings(), updated);
        expect(await ledger.store.settings.loadHideBalances(), isTrue);

        final restored = updated.copyWith(
          sourceId: 'user_custom',
          cacheExpirationSeconds: -1,
          autoUpdate: false,
          sort: ExchangeRateSort.name,
          proxy: ExchangeRateProxy.none,
          skipTlsVerify: false,
        );
        await ledger.store.settings.saveExchangeRateSettings(restored);
        final loaded = await ledger.store.settings.loadExchangeRateSettings();
        expect(loaded, restored);
        expect(loaded.cacheDisabled, isTrue);
      },
    );

    test('an unknown source is rejected and nothing is written', () async {
      await openLedger();
      await expectLater(
        ledger.store.settings.saveExchangeRateSettings(
          ExchangeRateSettings.defaults.copyWith(sourceId: 'mars_bank'),
        ),
        throwsA(
          isA<LedgerFailure>().having(
            (LedgerFailure failure) => failure.kind,
            'kind',
            LedgerFailureKind.validation,
          ),
        ),
      );
      expect(
        await ledger.store.settings.loadExchangeRateSettings(),
        ExchangeRateSettings.defaults,
      );
    });

    test('a blank proxy is rejected', () async {
      await openLedger();
      await expectLater(
        ledger.store.settings.saveExchangeRateSettings(
          ExchangeRateSettings.defaults.copyWith(proxy: '   '),
        ),
        throwsA(isA<LedgerFailure>()),
      );
      expect(
        await ledger.store.settings.loadExchangeRateSettings(),
        ExchangeRateSettings.defaults,
      );
    });
  });
}
