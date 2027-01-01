import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/repositories/money_repository.dart';
import '../../../domain/entry_template.dart';
import '../../../domain/presets.dart';
import '../../../domain/receipt.dart';
import '../../core/choice_sheet.dart';
import '../../core/interaction.dart';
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

typedef _QuickEntryStructure = ({
  bool busy,
  CategoryType type,
  Ledger book,
  String categoryId,
  Object data,
  String payments,
  bool templates,
  String templateName,
  bool canSave,
  String? bookError,
  String? accountNotice,
  String? categoryNotice,
  bool hasSelectableCategory,
  bool transfer,
  String code,
});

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

  Future<void> _openTemplates(BuildContext context) async {
    EntryTemplate? picked;
    var saveBoth = false;
    var create = false;
    var manage = false;
    await showMoneySheet<void>(
      context: context,
      builder: (sheet) => SafeArea(
        top: false,
        child: SizedBox(
          height: MediaQuery.sizeOf(sheet).height * .62,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 8, 6),
                child: Semantics(
                  header: true,
                  child: Text('模板', style: sheetTitle),
                ),
              ),
              Expanded(
                child: TemplateList(
                  store,
                  onSelect: (template) {
                    picked = template;
                    Navigator.pop(sheet);
                  },
                  onSaveBoth: model.canSave
                      ? () {
                          saveBoth = true;
                          Navigator.pop(sheet);
                        }
                      : null,
                  onCreate: () {
                    create = true;
                    Navigator.pop(sheet);
                  },
                  onManage: () {
                    manage = true;
                    Navigator.pop(sheet);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (!context.mounted) return;
    if (picked case final template?) {
      onUseTemplate(template);
    } else if (saveBoth) {
      onSaveBoth();
    } else if (create) {
      onCreateTemplate();
    } else if (manage) {
      onManageTemplates();
    }
  }

  @override
  Widget build(BuildContext context) => MoneySelector<_QuickEntryStructure>(
    listenable: model,
    select: () => (
      busy: model.busy,
      type: model.type,
      book: model.book,
      categoryId: model.category.id,
      data: model.data,
      payments: model.payments.map((row) => row.account).join('\u0000'),
      templates: model.template == null,
      templateName: model.template?.name ?? '',
      canSave: model.canSave,
      bookError: model.bookError,
      accountNotice: model.accountNotice,
      categoryNotice: model.categoryNotice,
      hasSelectableCategory: model.hasSelectableCategory,
      transfer: model.transfer,
      code: model.code,
    ),
    builder: (context, _) => _buildShell(context),
  );

  Widget _buildShell(BuildContext context) {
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
              MoneySelector<bool>(
                listenable: model,
                select: () => model.expression == null || model.total != null,
                builder: (context, canExpand) => MoneyPressable(
                  enabled: canExpand,
                  child: TextButton(
                    onPressed: canExpand ? onExpand : null,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    child: const Text('完整编辑'),
                  ),
                ),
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
    final keypad = ListenableBuilder(
      listenable: model,
      builder: (context, _) => AmountKeypad(
        model: model,
        keyHeight: keyHeight,
        compact: compact,
        onExpand: onExpand,
        onSave: onSave,
        onChangeTime: onChangeTime,
      ),
    );
    final keypadHeight = AmountKeypad.heightFor(
      compact: compact,
      keyHeight: keyHeight,
    );
    final noticeHeight = notices.isEmpty ? 0.0 : 72.0;
    final contentWidth = math.min(bounds.maxWidth, wide ? 1040.0 : 540.0);
    final upperWidth = wide
        ? math.max(0.0, (contentWidth - 16) / 2)
        : contentWidth;
    final accountMinHeight = _accountBarPlan(context, model, upperWidth).height;
    final labelHeight = MediaQuery.textScalerOf(context).scale(14) * 1.3;
    final fullCategoryMin = 48.0 + 12.0 + 20.0 + 3.0 + labelHeight;
    const compactCategoryMin = 48.0;
    final availableUpper = wide
        ? bounds.maxHeight
        : bounds.maxHeight - keypadHeight - 8;
    final hasCategories = model.options.isNotEmpty;
    final fullUpper = noticeHeight + fullCategoryMin + 10 + accountMinHeight;
    final compactUpper =
        noticeHeight + compactCategoryMin + 10 + accountMinHeight;
    final compactCategories = hasCategories && fullUpper > availableUpper;
    final minUpper = compactCategories ? compactUpper : fullUpper;
    final hasTemplates = model.template == null;
    final templates = hasTemplates && !compactCategories
        ? TemplateList(
            store,
            onSelect: onUseTemplate,
            onSaveBoth: model.canSave ? onSaveBoth : null,
            onCreate: onCreateTemplate,
            onManage: onManageTemplates,
          )
        : null;
    final categoryWidget = _Categories(
      model,
      store: store,
      templates: templates,
      compact: compactCategories,
      onOpenTemplates: compactCategories && hasTemplates
          ? () {
              _openTemplates(context);
            }
          : null,
    );
    final categories = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        if (compactCategories)
          categoryWidget
        else
          Expanded(child: categoryWidget),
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
    choiceTitle: '交易类型',
    onSelect: model.changeType,
  );
}

class _Categories extends StatelessWidget {
  const _Categories(
    this.model, {
    required this.store,
    required this.templates,
    this.compact = false,
    this.onOpenTemplates,
  });
  final EntryViewModel model;
  final MoneyRepository store;
  final Widget? templates;
  final bool compact;
  final VoidCallback? onOpenTemplates;

  Future<void> _pickCategory(
    BuildContext context,
    List<Category> options,
  ) async {
    final current = model.category;
    final choices = [
      ...options,
      if (!options.any((category) => category.id == current.id)) current,
    ];
    final next = await showChoices<Category>(
      context,
      title: '选择分类',
      selected: current,
      searchHint: choices.length > 8 ? '搜索一级或二级分类' : null,
      options: [
        for (final category in choices)
          SheetOption(
            category,
            category.id == current.id && !options.any((c) => c.id == current.id)
                ? '${category.label}（沿用当前）'
                : category.label,
            group: category.parent,
            icon: categoryIcons[category.iconId],
            color: context.presetColor(category.color),
          ),
      ],
    );
    if (!context.mounted || next == null || next.id == current.id) return;
    MoneyHaptics.selection();
    model.setCategory(next);
  }

  @override
  Widget build(BuildContext context) {
    final options = model.options.toList();
    if (compact && options.isNotEmpty) {
      final category = model.category;
      return Align(
        alignment: Alignment.topCenter,
        child: SizedBox(
          width: double.infinity,
          height: 48,
          key: const Key('compact_category'),
          child: Paper(
            children: [
              Row(
                children: [
                  Expanded(
                    child: MoneyFocusRing(
                      borderRadius: BorderRadius.circular(12),
                      child: Semantics(
                        button: true,
                        label: '分类：${category.label}',
                        child: ExcludeSemantics(
                          child: InkWell(
                            onTap: () => _pickCategory(context, options),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                              child: Row(
                                spacing: 6,
                                children: [
                                  Icon(
                                    categoryIcons[category.iconId],
                                    size: 22,
                                    color: context.presetColor(category.color),
                                  ),
                                  Expanded(
                                    child: Text(
                                      category.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: strong.copyWith(fontSize: 15),
                                    ),
                                  ),
                                  Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    size: 20,
                                    color: context.muted,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (onOpenTemplates != null)
                    IconButton(
                      tooltip: '模板',
                      icon: const Icon(Icons.bookmarks_outlined),
                      onPressed: onOpenTemplates,
                    ),
                ],
              ),
            ],
          ),
        ),
      );
    }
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
          ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (bounds) => LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: const [
                Color(0x00ffffff),
                Color(0xffffffff),
                Color(0xffffffff),
                Color(0x00ffffff),
              ],
              stops: const [0, .03, .97, 1],
            ).createShader(bounds),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: TabBar(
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
            ),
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
      final iconSize = (height - 3 - labelHeight).clamp(20.0, 42.0);
      final minimumExtent = iconSize + 3 + labelHeight;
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
          return MoneyPressable(
            scale: false,
            child: MoneyFocusRing(
              borderRadius: BorderRadius.circular(14),
              child: Semantics(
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
                        dimension: iconSize,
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
                                size: iconSize * .64,
                                color: active ? context.money.onPrimary : color,
                              ),
                              if (active)
                                Positioned(
                                  right: -2,
                                  bottom: -1,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: context.money.surface,
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      Icons.check_circle,
                                      color: context.green,
                                      size: (iconSize * .38).clamp(10.0, 16.0),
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
        key: ValueKey('account_choice_$index'),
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
      key: const ValueKey('book_choice'),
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
    return LayoutBuilder(
      builder: (context, bounds) {
        final stacked = _accountBarPlan(
          context,
          model,
          bounds.maxWidth,
        ).stacked;
        if (stacked) {
          return Paper(
            children: [
              account(0),
              const Divider(height: 1, indent: 12, endIndent: 12),
              book,
            ],
          );
        }
        return Paper(
          children: [
            Row(
              children: [
                Expanded(child: account(0)),
                if (model.transfer) ...[
                  if (rows.length == 2)
                    IconButton(
                      tooltip: '交换转出和转入账户',
                      icon: Icon(
                        Icons.swap_horiz_rounded,
                        color: context.green,
                      ),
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
      },
    );
  }
}

class _QuickChoice extends StatelessWidget {
  const _QuickChoice({
    super.key,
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
  Widget build(BuildContext context) => MoneyFocusRing(
    borderRadius: BorderRadius.circular(12),
    child: Semantics(
      label: label,
      button: true,
      child: InkWell(
        onTap: onTap,
        child: LayoutBuilder(
          builder: (context, bounds) {
            final metrics = _quickChoiceMetrics(context, bounds.maxWidth, text);
            final accent = context.readableAccent(color);
            return ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                child: Row(
                  spacing: 6,
                  children: [
                    if (metrics.icon)
                      Icon(icon, size: 22, color: accent)
                    else
                      SizedBox.square(
                        dimension: 8,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (caption != null)
                            Text(
                              caption!,
                              style: context.small,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          Text(
                            text,
                            style: strong.copyWith(fontSize: 15),
                            maxLines: metrics.lines,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 18,
                      color: context.muted,
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    ),
  );
}

TextStyle _quickNameStyle(BuildContext context) =>
    DefaultTextStyle.of(context).style.merge(strong.copyWith(fontSize: 15));

double _quickTextWidth(BuildContext context, String text, TextStyle style) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}

({bool icon, int lines}) _quickChoiceMetrics(
  BuildContext context,
  double width,
  String label,
) {
  final labelWidth = _quickTextWidth(context, label, _quickNameStyle(context));
  final iconRoom = width - 60;
  final dotRoom = width - 46;
  final icon = width > 126 && labelWidth <= iconRoom - 1;
  final room = icon ? iconRoom : dotRoom;
  return (icon: icon, lines: labelWidth <= room - 1 ? 1 : 2);
}

double _quickRowHeight(
  BuildContext context, {
  required String text,
  required double width,
  required bool caption,
}) {
  final metrics = _quickChoiceMetrics(context, width, text);
  final room = math.max(0.0, metrics.icon ? width - 60 : width - 46);
  final scaler = MediaQuery.textScalerOf(context);
  final name = TextPainter(
    text: TextSpan(text: text, style: _quickNameStyle(context)),
    textDirection: Directionality.of(context),
    textScaler: scaler,
    maxLines: metrics.lines,
    ellipsis: '…',
  )..layout(maxWidth: room);
  final nameHeight = name.height;
  name.dispose();
  var captionHeight = 0.0;
  if (caption) {
    final line = TextPainter(
      text: TextSpan(
        text: '样本',
        style: DefaultTextStyle.of(context).style.merge(context.small),
      ),
      textDirection: Directionality.of(context),
      textScaler: scaler,
      maxLines: 1,
      ellipsis: '…',
    )..layout();
    captionHeight = line.height;
    line.dispose();
  }
  return math.max(48.0, captionHeight + nameHeight + 8);
}

({double height, bool stacked}) _accountBarPlan(
  BuildContext context,
  EntryViewModel model,
  double width,
) {
  final accounts = model.data.accounts;
  final rows = model.payments;

  String labelFor(int index) {
    final current = accounts[rows.elementAtOrNull(index)?.account];
    if (current == null) return '选择转入账户';
    final duplicate = accounts.values.any(
      (other) => other != current && other.name == current.name,
    );
    return duplicate ? current.title : current.name;
  }

  double heightFor(String text, double cellWidth, {required bool caption}) {
    return _quickRowHeight(
      context,
      text: text,
      width: cellWidth,
      caption: caption,
    );
  }

  if (!model.transfer) {
    final cell = math.max(0.0, (width - 1) / 2);
    final accountLines = _quickChoiceMetrics(context, cell, labelFor(0)).lines;
    final bookLines = _quickChoiceMetrics(
      context,
      cell,
      model.book.label,
    ).lines;
    if (accountLines == 1 && bookLines == 1) {
      return (
        height: math.max(
          heightFor(labelFor(0), cell, caption: false),
          heightFor(model.book.label, cell, caption: false),
        ),
        stacked: false,
      );
    }
    return (
      height:
          heightFor(labelFor(0), width, caption: false) +
          1 +
          heightFor(model.book.label, width, caption: false),
      stacked: true,
    );
  }
  final swap = rows.length == 2 ? 48.0 : 18.0;
  final cell = math.max(0.0, (width - swap) / 2);
  final top = math.max(
    48.0,
    math.max(
      heightFor(
        labelFor(0),
        cell,
        caption: rows.elementAtOrNull(0)?.account != null,
      ),
      heightFor(
        labelFor(1),
        cell,
        caption: rows.elementAtOrNull(1)?.account != null,
      ),
    ),
  );
  return (
    height: top + 1 + heightFor(model.book.label, width, caption: false),
    stacked: false,
  );
}
