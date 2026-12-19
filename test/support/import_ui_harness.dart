import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:where_my_money/app/di/providers.dart';
import 'package:where_my_money/app/router/app_router.dart';
import 'package:where_my_money/data/backup/platform_file_adapter.dart';

import 'ledger_harness.dart';

Future<void> settleImportUi(WidgetTester tester) async {
  for (var round = 0; round < 18; round++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 2)),
    );
    await tester.pump(const Duration(milliseconds: 50));
    for (var i = 0; i < 8 && tester.binding.hasScheduledFrame; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    if (!tester.binding.hasScheduledFrame) break;
  }
  expect(
    tester.binding.hasScheduledFrame,
    isFalse,
    reason: 'Import UI did not settle after bounded SQLite/frame pumping',
  );
  await tester.pump(const Duration(milliseconds: 1));
}

Future<void> waitForImportWidget(
  WidgetTester tester,
  Finder finder, {
  int attempts = 140,
}) async {
  for (var attempt = 0; attempt < attempts; attempt++) {
    if (finder.evaluate().isNotEmpty) {
      await settleImportUi(tester);
      return;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 20));
  }
  fail('Timed out waiting for import widget: $finder');
}

Future<void> waitForImportCondition(
  WidgetTester tester,
  bool Function() condition, {
  String reason = 'condition',
}) async {
  for (var attempt = 0; attempt < 140; attempt++) {
    if (condition()) {
      await settleImportUi(tester);
      return;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 20));
  }
  fail('Timed out waiting for import condition: $reason');
}

Future<void> revealImportWidget(WidgetTester tester, Finder finder) async {
  tester.testTextInput.hide();
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump();
  if (finder.evaluate().isEmpty) {
    final verticalScrollables = find.byWidgetPredicate(
      (widget) =>
          widget is Scrollable &&
          (widget.axisDirection == AxisDirection.down ||
              widget.axisDirection == AxisDirection.up),
    );
    final hitTestableScrollables = verticalScrollables.hitTestable();
    final scrollable = hitTestableScrollables.evaluate().isNotEmpty
        ? hitTestableScrollables.last
        : verticalScrollables.evaluate().isNotEmpty
        ? verticalScrollables.last
        : find.byType(Scrollable).last;
    tester.state<ScrollableState>(scrollable).position.jumpTo(0);
    await tester.pump();
    for (
      var attempt = 0;
      attempt < 36 && finder.evaluate().isEmpty;
      attempt++
    ) {
      await tester.drag(scrollable, const Offset(0, -240));
      await tester.pump(const Duration(milliseconds: 30));
    }
  }
  expect(finder, findsWidgets);
  await Scrollable.ensureVisible(tester.element(finder.first), alignment: 0.45);
  await settleImportUi(tester);
}

Future<void> pressImportWidget(WidgetTester tester, Finder finder) async {
  await revealImportWidget(tester, finder);
  await tester.runAsync(
    () => tester.tap(finder.first).timeout(const Duration(seconds: 5)),
  );
  await settleImportUi(tester);
}

Future<void> chooseImportDropdown(
  WidgetTester tester,
  Finder field,
  String label,
) async {
  await pressImportWidget(tester, field);
  await pressImportWidget(tester, find.text(label).last);
}

final class ImportTestFileAdapter implements PlatformFileAdapter {
  ImportTestFileAdapter(this.storage);

  final Directory storage;
  File? nextFile;
  String nextName = 'statement.csv';
  bool cancelPick = false;
  int pickCalls = 0;
  int cleanupCount = 0;
  int activeTemporaryDirectories = 0;
  int? lastMaxBytes;

  @override
  Future<PlatformFilePickResult> pickFile({
    required String mimeType,
    List<String> acceptedExtensions = const [],
    int? maxBytes,
  }) async {
    pickCalls++;
    lastMaxBytes = maxBytes;
    if (cancelPick) return const PlatformFilePickCancelled();
    final source = nextFile;
    if (source == null) {
      throw const PlatformFileFailure(
        PlatformFileFailureKind.unavailable,
        'No import file configured for test.',
      );
    }
    if (maxBytes != null && await source.length() > maxBytes) {
      throw const PlatformFileFailure(
        PlatformFileFailureKind.tooLarge,
        'The selected file exceeds the size limit.',
      );
    }
    final directory = await storage.createTemp('picked-');
    activeTemporaryDirectories++;
    final target = File(p.join(directory.path, 'selected.input'));
    await source.copy(target.path);
    return PlatformFilePicked(
      PlatformPickedFile(
        file: target,
        displayName: nextName,
        cleanup: () async {
          cleanupCount++;
          activeTemporaryDirectories--;
          if (await directory.exists()) {
            await directory.delete(recursive: true);
          }
        },
      ),
    );
  }

  @override
  Future<PlatformFileDeliveryResult> saveFile({
    required File source,
    required String suggestedName,
    required String mimeType,
  }) => throw UnimplementedError();

  @override
  Future<PlatformFileDeliveryResult> shareFile({
    required File source,
    required String suggestedName,
    required String mimeType,
    required String subject,
  }) => throw UnimplementedError();
}

Future<ProviderContainer> createImportScope({
  required LedgerHarness ledger,
  required ImportTestFileAdapter adapter,
  required String location,
  required List<ProviderSubscription<Object?>> subscriptions,
}) async {
  final scope = ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(ledger.db),
      clockProvider.overrideWithValue(ledger.clock),
      initialLocationProvider.overrideWithValue(location),
      platformFileAdapterProvider.overrideWithValue(adapter),
    ],
  );
  for (final provider in [
    accountsProvider,
    categoriesProvider,
    settingsProvider,
    tagsProvider,
  ]) {
    subscriptions.add(scope.listen(provider, (_, _) {}));
  }
  await scope.read(appBootstrapProvider.future);
  await scope.read(accountsProvider.future);
  await scope.read(categoriesProvider.future);
  await scope.read(settingsProvider.future);
  await scope.read(tagsProvider.future);
  return scope;
}
