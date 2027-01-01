import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/repositories/money_repository.dart';
import '../../../domain/entry_template.dart';
import '../../../domain/presets.dart';
import '../../../domain/receipt.dart';
import '../../core/motion.dart';
import '../../core/preset_icons.g.dart';
import '../../core/receipt_view.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../categories/category_management_view.dart';
import 'amount_keypad.dart';
import 'entry_view_model.dart';
import 'payment_editor.dart';
import 'template_views.dart';

class QuickEntry extends StatelessWidget {
  const QuickEntry({
    super.key,
    required this.store,
    required this.model,
    required this.onExpand,
    required this.onSave,
    required this.onUseTemplate,
    required this.onSaveBoth,
    required this.onChangeTime,
    required this.onCreateTemplate,
    required this.onManageTemplates,
  });

  final MoneyRepository store;
  final EntryViewModel model;
  final VoidCallback onExpand, onSave, onChangeTime, onSaveBoth;
  final ValueChanged<EntryTemplate> onUseTemplate;
  final VoidCallback onCreateTemplate, onManageTemplates;

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    if (event is KeyUpEvent ||
        model.busy ||
        keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        keyboard.isAltPressed) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final text = event.character ?? '';
    if (key == LogicalKeyboardKey.backspace) {
      model.backspace();
    } else if (key == LogicalKeyboardKey.delete) {
      model.setAmount('');
    } else if (text == '=' ||
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      if (model.expression != null) {
        model.finishCalculation();
      } else if (node.hasPrimaryFocus && model.canSave) {
        onSave();
      } else {
        return KeyEventResult.ignored;
      }
    } else if (text.length == 1 && '0123456789.+-*/×÷−'.contains(text)) {
      model.appendAmount(switch (text) {
        '-' => '−',
        '*' => '×',
        '/' => '÷',
        _ => text,
      });
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final shortLandscape = size.height <= 400 && size.width > size.height;
    return AbsorbPointer(
      absorbing: model.busy,
      child: Focus(
        autofocus: true,
        onKeyEvent: _handleKey,
        child: Scaffold(
          appBar: AppBar(
            toolbarHeight: shortLandscape ? 48 : null,
            leadingWidth: 48,
            titleSpacing: 0,
            title: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: EntryTypeSwitch(model),
              ),
            ),
            actions: [
              TextButton(
                onPressed: model.expression != null && model.total == null
                    ? null
                    : onExpand,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                child: const Text('完整编辑'),
              ),
            ],
          ),
          body: SafeArea(
            child: Padding(
              padding: shortLandscape
                  ? const EdgeInsets.fromLTRB(10, 2, 10, 4)
                  : const EdgeInsets.fromLTRB(14, 6, 14, 12),
              child: LayoutBuilder(builder: _layout),
            ),
          ),
        ),
      ),
    );
  }

  Widget _layout(BuildContext context, BoxConstraints bounds) {
    final wide = bounds.maxWidth >= 510 && bounds.maxWidth > bounds.maxHeight;
    final compact = bounds.maxHeight < 480;
    final notices = [
      ?model.bookError,
      ?model.accountNotice,
      if (model.hasSelectableCategory) ?model.categoryNotice,
    ];
    final keyHeight =
        (wide
                ? (bounds.maxHeight -
                          (compact
                              ? AmountKeypad.compactAmountHeight +
                                    AmountKeypad.compactGap
                              : AmountKeypad.regularAmountHeight +
                                    AmountKeypad.regularGap) -
                          18) /
                      4
                : bounds.maxHeight * .08)
            .clamp(48.0, 64.0);
    final keypad = AmountKeypad(
      model: model,
      keyHeight: keyHeight,
      compact: compact,
      onExpand: onExpand,
      onSave: onSave,
      onChangeTime: onChangeTime,
    );
    final keypadHeight = AmountKeypad.heightFor(
      compact: compact,
      keyHeight: keyHeight,
    );
    final categories = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Expanded(
          child: _Categories(
            model,
            store: store,
            templates: model.template != null
                ? null
                : TemplateList(
                    store,
                    onSelect: onUseTemplate,
                    onSaveBoth: model.canSave ? onSaveBoth : null,
                    onCreate: onCreateTemplate,
                    onManage: onManageTemplates,
                  ),
          ),
        ),
        _AccountsAndBook(store, model),
      ],
    );
    final upper = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (notices.isNotEmpty)
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 72),
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final notice in notices)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(notice, style: context.small),
                    ),
                ],
              ),
            ),
          ),
        Expanded(child: categories),
      ],
    );
    // Keep the category tabs mounted when the keyboard moves to the side.
    final content = Flex(
      direction: wide ? Axis.horizontal : Axis.vertical,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: wide ? 16 : 8,
      children: [
        Expanded(child: upper),
        if (wide) Expanded(child: Center(child: keypad)) else keypad,
      ],
    );
    final noticeHeight = notices.isEmpty ? 0.0 : 72.0;
    final minUpper = (model.transfer ? 97.0 : 48.0) + 10 + 96 + noticeHeight;
    final needed = wide
        ? (keypadHeight > minUpper ? keypadHeight : minUpper)
        : keypadHeight + 8 + minUpper;
    final needsScroll = bounds.maxHeight < needed;
    final contentHeight = needsScroll ? needed : bounds.maxHeight;
    final box = SizedBox(
      width: double.infinity,
      height: contentHeight,
      child: content,
    );
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: wide ? 1040 : 540),
        child: SingleChildScrollView(
          physics: needsScroll ? null : const NeverScrollableScrollPhysics(),
          child: box,
        ),
      ),
    );
  }
}

class EntryTypeSwitch extends StatelessWidget {
  const EntryTypeSwitch(this.model, {super.key});
  final EntryViewModel model;

  @override
  Widget build(BuildContext context) => MoneySegments(
    options: {for (final type in CategoryType.values) type: type.label},
    selected: model.type,
    onSelect: model.changeType,
  );
}

class _Categories extends StatelessWidget {
  const _Categories(this.model, {required this.store, required this.templates});
  final EntryViewModel model;
  final MoneyRepository store;
  final Widget? templates;

  @override
  Widget build(BuildContext context) {
    final options = model.options.toList();
    final frequent = model.frequent;
    final groups = <String, List<Category>>{};
    for (final category in options) {
      (groups[category.parent] ??= []).add(category);
    }
    if (options.isEmpty) {
      return Paper(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(18, 20, 18, 8),
            child: Text(
              '当前账本暂无可选分类，请先新增、恢复分类或调整分类显示范围。',
              textAlign: TextAlign.center,
              style: context.small,
            ),
          ),
          Center(
            child: TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => CategoryManagementPage(store),
                ),
              ),
              child: const Text('管理分类'),
            ),
          ),
          ?templates,
        ],
      );
    }
    return DefaultTabController(
      key: ValueKey((model.type, model.book)),
      length: groups.length + (templates == null ? 2 : 3),
      initialIndex: frequent.contains(model.category) ? 0 : 1,
      animationDuration: MoneyMotion.of(context, MoneyMotion.expand),
      child: Paper(
        children: [
          TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelPadding: const EdgeInsets.symmetric(horizontal: 14),
            labelStyle: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
            unselectedLabelColor: context.muted,
            dividerColor: context.paperBackground,
            tabs: [
              const Tab(text: '常用', height: 48),
              const Tab(text: '全部', height: 48),
              if (templates != null) const Tab(text: '模板', height: 48),
              for (final name in groups.keys) Tab(text: name, height: 48),
            ],
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: TabBarView(
                children: [
                  if (frequent.isEmpty)
                    Center(child: Text('近 30 天还没有常用分类', style: context.small))
                  else
                    _CategoryGrid(frequent, model.category, model.setCategory),
                  _CategoryGrid(options, model.category, model.setCategory),
                  ?templates,
                  for (final list in groups.values)
                    _CategoryGrid(list, model.category, model.setCategory),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryGrid extends StatelessWidget {
  const _CategoryGrid(this.options, this.selected, this.onSelect);
  final List<Category> options;
  final Category selected;
  final ValueChanged<Category> onSelect;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final width = bounds.maxWidth - 12;
      final height = bounds.maxHeight;
      final labelHeight = MediaQuery.textScalerOf(context).scale(14) * 1.3;
      final minimumExtent = 42 + 3 + labelHeight + 8;
      final step = labelHeight > 24 ? 94 : 73;
      final columns = (width / step).floor().clamp(3, 6);
      final rows = (height / minimumExtent).floor().clamp(1, 6);
      final extent = (height / rows).clamp(minimumExtent, minimumExtent + 16);
      return GridView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          mainAxisExtent: extent,
        ),
        itemCount: options.length,
        itemBuilder: (context, index) {
          final category = options[index];
          final active = selected == category;
          final color = context.presetColor(category.color);
          return Semantics(
            selected: active,
            button: true,
            child: InkWell(
              key: ValueKey(category.id),
              borderRadius: BorderRadius.circular(14),
              onTap: () {
                MoneyHaptics.selection();
                onSelect(category);
              },
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 3,
                children: [
                  SizedBox.square(
                    dimension: 42,
                    child: AnimatedContainer(
                      duration: MoneyMotion.of(context),
                      curve: MoneyMotion.curve,
                      decoration: BoxDecoration(
                        color: active
                            ? context.green
                            : color.withValues(
                                alpha:
                                    Theme.of(context).brightness ==
                                        Brightness.dark
                                    ? .16
                                    : .10,
                              ),
                        shape: BoxShape.circle,
                      ),
                      child: Stack(
                        clipBehavior: Clip.none,
                        alignment: Alignment.center,
                        children: [
                          Icon(
                            categoryIcons[category.iconId],
                            size: 27,
                            color: active ? context.money.onPrimary : color,
                          ),
                          if (active)
                            Positioned(
                              right: -3,
                              bottom: -1,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: context.money.surface,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Icons.check_circle,
                                  color: context.green,
                                  size: 16,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(
                    height: labelHeight,
                    child: Text(
                      category.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        color: active ? context.green : null,
                        fontWeight: active
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

class _AccountsAndBook extends StatelessWidget {
  const _AccountsAndBook(this.store, this.model);
  final MoneyRepository store;
  final EntryViewModel model;

  @override
  Widget build(BuildContext context) {
    final accounts = model.data.accounts;
    final rows = model.payments;
    Widget account(int index) {
      final current = accounts[rows.elementAtOrNull(index)?.account];
      final label = model.paymentLabel(index);
      final duplicate =
          current != null &&
          accounts.values.any(
            (other) => other != current && other.name == current.name,
          );
      return _QuickChoice(
        label: '$label账户',
        caption: model.transfer && current != null
            ? '$label · ${current.code}'
            : null,
        text: current == null
            ? '选择转入账户'
            : duplicate
            ? current.title
            : current.name,
        icon: current == null ? Icons.add : accountIcons[current.iconId],
        color: context.presetColor(current?.color ?? 0),
        onTap: () => choosePayment(
          context,
          store,
          model,
          index,
          useAccountCurrency: true,
        ),
      );
    }

    final book = _QuickChoice(
      label: '选择账本',
      text: model.book.label,
      icon: Icons.menu_book_rounded,
      color: model.book.color,
      onTap: () async {
        final next = await pickBook(
          context,
          model.data.visibleBooks,
          model.book,
        );
        if (context.mounted && next != null) model.setBook(next);
      },
    );
    return Paper(
      children: [
        Row(
          children: [
            Expanded(child: account(0)),
            if (model.transfer) ...[
              if (rows.length == 2)
                IconButton(
                  tooltip: '交换转出和转入账户',
                  icon: Icon(Icons.swap_horiz_rounded, color: context.green),
                  onPressed: model.swapTransferAccounts,
                )
              else
                Icon(
                  Icons.arrow_forward_rounded,
                  color: context.muted,
                  size: 18,
                ),
              Expanded(child: account(1)),
            ] else ...[
              const SizedBox(height: 20, child: VerticalDivider(width: 1)),
              Expanded(child: book),
            ],
          ],
        ),
        if (model.transfer) ...[
          const Divider(height: 1, indent: 12, endIndent: 12),
          book,
        ],
      ],
    );
  }
}

class _QuickChoice extends StatelessWidget {
  const _QuickChoice({
    required this.label,
    this.caption,
    required this.text,
    required this.icon,
    required this.color,
    required this.onTap,
  });
  final String label, text;
  final String? caption;
  final IconData? icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    button: true,
    child: InkWell(
      onTap: onTap,
      child: SizedBox(
        height: 48,
        child: LayoutBuilder(
          builder: (context, bounds) => Row(
            spacing: 6,
            children: [
              const SizedBox(width: 4),
              if (bounds.maxWidth > 126)
                Icon(icon, size: 22, color: context.readableAccent(color)),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (caption != null)
                      Flexible(
                        child: Text(
                          caption!,
                          style: context.small,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    Flexible(
                      child: Text(
                        text,
                        style: strong.copyWith(fontSize: 15),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 18,
                color: context.muted,
              ),
              const SizedBox(width: 4),
            ],
          ),
        ),
      ),
    ),
  );
}
