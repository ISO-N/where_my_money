import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:where_my_money/ui/core/choice_sheet.dart';
import 'package:where_my_money/ui/core/theme.dart';

void main() {
  testWidgets('searchable selectors fit above the keyboard and restore focus', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 568);
    addTearDown(t.view.reset);
    final focus = FocusNode();
    addTearDown(focus.dispose);
    int? selected;
    await t.pumpWidget(
      MaterialApp(
        theme: moneyTheme(brightness: Brightness.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(1.5)),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              focusNode: focus,
              onPressed: () async {
                selected = await showChoices<int>(
                  context,
                  title: '选择账户',
                  searchHint: '搜索账户或币种',
                  selected: 2,
                  options: [
                    for (var i = 0; i < 40; i++)
                      SheetOption(
                        i,
                        '储蓄账户 $i',
                        group: '银行账户',
                        detail: i == 19 ? 'JPY' : 'CNY',
                      ),
                  ],
                );
              },
              child: const Text('打开账户'),
            ),
          ),
        ),
      ),
    );
    focus.requestFocus();
    await t.pump();
    await t.tap(find.text('打开账户'));
    await t.pumpAndSettle();
    final search = find.byType(TextField);
    await t.showKeyboard(search);
    t.view.viewInsets = const FakeViewPadding(bottom: 260);
    await t.enterText(search, '找不到的账户');
    await t.pumpAndSettle();
    expect(find.text('未找到匹配项'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.tap(find.byTooltip('清除搜索'));
    await t.pumpAndSettle();
    expect(t.widget<TextField>(search).controller!.text, isEmpty);
    await t.enterText(search, 'JPY');
    await t.pumpAndSettle();
    expect(find.text('储蓄账户 19'), findsOneWidget);
    await t.ensureVisible(find.text('储蓄账户 19'));
    await t.pumpAndSettle();
    expect(t.getBottomRight(find.text('储蓄账户 19')).dy, lessThan(308));
    await t.tap(find.text('储蓄账户 19'));
    await t.pumpAndSettle();
    expect(selected, 19);
    expect(focus.hasFocus, isTrue);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox.shrink());
  });
}
