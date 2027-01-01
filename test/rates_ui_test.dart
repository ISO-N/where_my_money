import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:where_my_money/data/repositories/money_repository.dart';
import 'package:where_my_money/data/services/exchange_rate_service.dart';
import 'package:where_my_money/domain/rates.dart';
import 'package:where_my_money/ui/core/theme.dart';
import 'package:where_my_money/ui/features/rates/rate_settings_view.dart';
import 'package:where_my_money/ui/features/rates/rates_view.dart';
import 'package:where_my_money/ui/features/rates/rates_view_model.dart';

class _TableSource extends ExchangeRateTableService {
  Completer<RateTable>? pending;
  @override
  Future<RateTable> fetch(RateProvider provider) =>
      pending?.future ??
      Future.value(
        RateTable(
          provider: provider,
          base: 'EUR',
          quotes: [
            Quote(
              'EUR',
              'CNY',
              dayKey(DateTime.now()),
              '8.4',
              manual: false,
              providerId: provider.id,
            ),
            Quote(
              'EUR',
              'USD',
              dayKey(DateTime.now()),
              '1.2',
              manual: false,
              providerId: provider.id,
            ),
          ],
        ),
      );
}

void main() {
  sqfliteFfiInit();
  late Directory directory;
  late MoneyRepository repository;
  late _TableSource source;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('wmm-rates-ui-');
    source = _TableSource();
    repository = await MoneyRepository.open(
      factory: databaseFactoryFfi,
      path: '${directory.path}/ui.db',
      tableRates: source,
    );
  });
  tearDown(() async {
    await repository.close();
    await directory.delete(recursive: true);
  });

  Future<void> launch(
    WidgetTester tester, {
    Widget? home,
    bool compact = false,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = compact
        ? const Size(320, 640)
        : const Size(430, 980);
    addTearDown(tester.view.reset);
    await tester.runAsync(
      () => tester.pumpWidget(
        MaterialApp(
          theme: moneyTheme(
            brightness: Brightness.light,
            reducedMotion: compact,
          ),
          builder: compact
              ? (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    disableAnimations: true,
                    textScaler: TextScaler.linear(1.8),
                  ),
                  child: child!,
                )
              : null,
          home: home ?? RatesView(repository),
        ),
      ),
    );
    await tester.pump();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        finder,
        180,
        scrollable: find.byType(Scrollable).first,
      );
    }
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.runAsync(() => tester.tap(finder));
    await tester.pumpAndSettle();
  }

  Future<void> commit(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      final done = Completer<void>();
      void changed() {
        if (!done.isCompleted) done.complete();
      }

      repository.addListener(changed);
      try {
        await tester.tap(finder);
        await done.future.timeout(const Duration(seconds: 5));
        await Future<void>.delayed(Duration.zero);
      } finally {
        repository.removeListener(changed);
      }
    });
    await tester.pumpAndSettle();
  }

  testWidgets(
    'currency rows can become the conversion baseline without changing reports',
    (tester) async {
      await tester.runAsync(() async {
        await repository.setRateSettings(
          const RateSettings(provider: RateProvider.custom),
        );
        await repository.saveCustomRate('USD', '7', '1', expectedBase: 'CNY');
        await repository.saveCustomRate('JPY', '7', '150', expectedBase: 'CNY');
      });
      await launch(tester);
      await tester.enterText(
        find.byKey(const ValueKey('rate-conversion-amount')),
        '7',
      );
      await tester.pumpAndSettle();
      await tap(tester, find.byKey(const ValueKey('rate-row-USD')));
      await tap(tester, find.text('设为换算基准'));
      expect(
        tester
            .widget<TextField>(
              find.byKey(const ValueKey('rate-conversion-amount')),
            )
            .controller!
            .text,
        '1.00',
      );
      expect(repository.data.base, 'CNY');
      await tester.enterText(
        find.byKey(const ValueKey('rate-currency-search')),
        'JPY',
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('rate-row-JPY')));
      expect(find.byKey(const ValueKey('rate-row-USD')), findsNothing);
      expect(find.text('150'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'two-amount custom editor validates zero, retains its draft and saves locally',
    (tester) async {
      await tester.runAsync(
        () => repository.setRateSettings(
          const RateSettings(provider: RateProvider.custom),
        ),
      );
      await launch(tester);
      await tap(tester, find.byTooltip('添加汇率'));
      final base = find.byKey(const ValueKey('custom-rate-base-amount'));
      final target = find.byKey(const ValueKey('custom-rate-target-amount'));
      await tester.enterText(base, '0');
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '保存汇率'))
            .onPressed,
        isNull,
      );
      await tester.enterText(base, '7.2');
      await tester.enterText(target, '1');
      await tester.pumpAndSettle();
      await tap(tester, find.byTooltip('关闭'));
      await tap(tester, find.text('继续编辑'));
      expect(tester.widget<TextField>(base).controller!.text, '7.2');
      await commit(tester, find.text('保存汇率'));
      expect(base, findsNothing);
      expect(repository.data.quote('USD')!.convert(100), 720);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'rate settings clear only network cache and persist the automatic update switch',
    (tester) async {
      await tester.runAsync(
        () => repository.saveQuotes([
          const Quote('USD', 'CNY', '2025-01-01', '7', manual: false),
          const Quote('GBP', 'CNY', '2025-01-01', '9'),
        ]),
      );
      final model = RatesViewModel(repository);
      addTearDown(model.dispose);
      await launch(tester, home: RateSettingsView(model: model));
      await tap(tester, find.text('清除联网缓存'));
      await commit(tester, find.text('清除缓存'));
      expect(repository.data.quotes.single.manual, isTrue);
      await commit(tester, find.text('自动更新汇率'));
      expect(repository.data.rateSettings.autoUpdate, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'local conversion works during loading and after a failed request, then retry succeeds',
    (tester) async {
      await tester.runAsync(
        () => repository.saveQuotes([
          const Quote('USD', 'CNY', '2025-01-01', '7.2'),
        ]),
      );
      source.pending = Completer<RateTable>();
      await launch(tester);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('rate-conversion-amount')),
        '7.2',
      );
      await tester.pump();
      await tester.runAsync(() async {
        source.pending!.completeError(const SocketException('offline'));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
      expect(find.textContaining('暂时无法获取报价'), findsOneWidget);
      expect(repository.data.quote('USD')!.convert(100), 720);
      source.pending = null;
      await commit(tester, find.text('重试'));
      expect(find.textContaining('暂时无法获取报价'), findsNothing);
      expect(repository.data.quotes.any((q) => !q.manual), isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'empty rates and custom editor fit a narrow screen with enlarged text and reduced motion',
    (tester) async {
      await tester.runAsync(
        () => repository.setRateSettings(
          const RateSettings(provider: RateProvider.custom),
        ),
      );
      await launch(tester, compact: true);
      await tap(tester, find.byTooltip('添加汇率'));
      final base = find.byKey(const ValueKey('custom-rate-base-amount'));
      await tester.ensureVisible(base);
      await tester.enterText(base, '0');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('保存汇率'));
      await tester.pumpAndSettle();
      expect(find.textContaining('两边金额须大于 0'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
