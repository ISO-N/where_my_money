import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../data/repositories/money_repository.dart';
import '../../../domain/account.dart';
import '../../../domain/balance.dart';
import '../../../domain/journal.dart';
import '../../../domain/rates.dart';
import '../../../domain/receipt.dart';
import '../../core/motion.dart';
import '../../core/preset_icons.g.dart';
import '../../core/receipt_view.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../entries/entry_editor.dart';
import '../rates/rates_view.dart';
import 'accounts_view_model.dart';
import 'account_management_view.dart';
import 'account_navigation.dart';

class AccountsPage extends StatelessWidget {
  const AccountsPage(this.store, this.model, {super.key});
  final MoneyRepository store;
  final AccountsViewModel model;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final data = model.data;
      final currency = model.currency;
      final AccountSummary(
        :code,
        :positions,
        :groups,
        :missing,
        :dates,
        :assets,
        :liabilities,
        :groupNet,
        :incomplete,
      ) = model.summary;
      final foot = [
        if (missing.isNotEmpty) '待折算 ${missing.join('、')}',
        ...dates,
      ];
      final codes = data.accounts.values.map((a) => a.code).toSet();
      return ListView(
        key: PageStorageKey(('accounts', currency)),
        padding: padding,
        children: [
          if (codes.length > 1 || !codes.contains(data.base)) ...[
            if (codes.length <= 3)
              MoneySegments<String?>(
                options: {null: '全部折算', for (final code in codes) code: code},
                selected: currency,
                choiceTitle: '显示币种',
                onSelect: model.selectCurrency,
              )
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  spacing: 8,
                  children: [
                    for (final c in <String?>[null, ...codes])
                      ChoiceChip(
                        label: Text(c ?? '全部折算'),
                        selected: currency == c,
                        onSelected: (_) => model.selectCurrency(c),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 14),
          ],
          TotalCard(
            label: missing.isEmpty ? '净资产' : '净资产小计',
            value: assets - liabilities,
            code: code,
            left: ('总资产', assets),
            right: ('总负债', liabilities),
            foot: foot.isEmpty ? null : foot.join('  ·  '),
          ),
          Row(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Text(
                    '${groups.values.fold<int>(0, (n, group) => n + group.length)} 个账户',
                    style: context.small,
                  ),
                ),
              ),
              IconButton(
                tooltip: '账户管理',
                icon: const Icon(Icons.tune_rounded),
                onPressed: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => AccountManagementPage(store),
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(builder: (_) => RatesView(store)),
                ),
                icon: const Icon(Icons.currency_exchange_rounded, size: 17),
                label: const Text('汇率与本位币'),
              ),
            ],
          ),
          for (final group in groups.entries) ...[
            Heading(
              group.key.isEmpty ? '独立账户' : group.key,
              action: Text(
                incomplete.contains(group.key)
                    ? '部分待折算'
                    : '净额 ${displayMoney(groupNet[group.key] ?? 0, code: code)}',
                style: context.small,
              ),
            ),
            Paper(
              children: [
                for (final id in group.value)
                  Builder(
                    builder: (ctx) {
                      final account = data.accounts[id]!;
                      final position = positions[id]!;
                      return LedgerRow(
                        leading: IconTile(
                          accountIcons[account.iconId],
                          context.presetColor(account.color),
                        ),
                        title: account.name,
                        subtitle:
                            '${account.type.label} · ${account.code}${account.hidden ? ' · 已停用' : ''}${account.includeInAssets ? '' : ' · 不计入资产'}',
                        value: displayMoney(position.value, code: account.code),
                        valueColor: position.value < 0
                            ? context.caution
                            : context.ink,
                        onTap: () => Navigator.push(
                          ctx,
                          MaterialPageRoute<void>(
                            builder: (_) => AccountPage(store, model, id),
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ],
        ],
      );
    },
  );
}

class AccountPage extends StatelessWidget {
  const AccountPage(this.store, this.model, this.id, {super.key});
  final AccountsViewModel model;
  final MoneyRepository store;
  final String id;

  Future<void> editValue(BuildContext context, [Valuation? point]) async {
    await showMoneySheet<void>(
      context: context,
      builder: (_) => _ValuationEditor(store, id, point),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final account = model.data.accounts[id];
      if (account == null) {
        return Scaffold(
          appBar: AppBar(title: const Text('账户')),
          body: const Center(child: Text('账户已删除或已从备份恢复，请返回账户列表')),
        );
      }
      final code = account.code;
      final position = model.summary.positions[id]!;
      final points = model.valuationsFor(id);
      final flow = model.movementsFor(id).toList();
      String amount(int n) => displayMoney(n, code: code);
      return Scaffold(
        appBar: AppBar(
          title: Text(
            account.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          actions: [
            IconButton(
              tooltip: '编辑账户',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => editAccount(context, store, id),
            ),
            IconButton(
              tooltip: '账户管理',
              icon: const Icon(Icons.tune_rounded),
              onPressed: () => Navigator.push<void>(
                context,
                MaterialPageRoute(builder: (_) => AccountManagementPage(store)),
              ),
            ),
            IconButton(
              tooltip: '记一笔',
              icon: const Icon(Icons.add),
              onPressed: account.hidden
                  ? null
                  : () => Navigator.push(
                      context,
                      MaterialPageRoute<bool>(
                        builder: (_) => EntryEditor(store, initialAccount: id),
                      ),
                    ),
            ),
          ],
        ),
        body: ReadingArea(
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                sliver: SliverList.list(
                  children: [
                    if (account.supportsValuation) ...[
                      TotalCard(
                        label: position.point == null ? '账面价值' : '当前推算价值',
                        value: position.value,
                        code: code,
                        left: ('期初及净投入', position.invested),
                        right: ('累计增减值', position.gain),
                        foot: position.point == null
                            ? null
                            : '最近估值  ${dateTimeLabel(position.point!.localTime)}',
                      ),
                      Heading(
                        '历史估值',
                        action: TextButton.icon(
                          onPressed: () => editValue(context),
                          icon: const Icon(Icons.add),
                          label: const Text('记录估值'),
                        ),
                      ),
                      Paper(
                        children: [
                          if (points.isEmpty)
                            Padding(
                              padding: EdgeInsets.all(20),
                              child: Text(
                                '录入投资或固定资产的总价值，查看累计增减值。',
                                style: context.small,
                              ),
                            ),
                          if (points.length > 1)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(22, 22, 22, 8),
                              child: Column(
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '最高 ${amount(points.map((v) => v.value).reduce(math.max))}',
                                          style: context.small,
                                        ),
                                      ),
                                      Expanded(
                                        child: Text(
                                          '最低 ${amount(points.map((v) => v.value).reduce(math.min))}',
                                          style: context.small,
                                          textAlign: TextAlign.end,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  SizedBox(
                                    height: 108,
                                    width: double.infinity,
                                    child: CustomPaint(
                                      painter: _ValueCurve(
                                        points,
                                        context.green,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    spacing: 12,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          dayKey(points.last.localTime),
                                          style: context.small,
                                        ),
                                      ),
                                      Expanded(
                                        child: Text(
                                          dayKey(points.first.localTime),
                                          style: context.small,
                                          textAlign: TextAlign.end,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          for (final point in points)
                            ListTile(
                              title: Text(
                                amount(point.value),
                                style: amountStyle,
                              ),
                              subtitle: Text(
                                [
                                  dateTimeLabel(point.localTime),
                                  if (point.note.isNotEmpty) point.note,
                                ].join(' · '),
                              ),
                              trailing: const Icon(
                                Icons.edit_outlined,
                                size: 18,
                              ),
                              onTap: () => editValue(context, point),
                            ),
                        ],
                      ),
                    ] else
                      Paper(
                        inset: const EdgeInsets.all(20),
                        children: [
                          Row(
                            spacing: 12,
                            children: [
                              IconTile(
                                accountIcons[account.iconId],
                                context.presetColor(account.color),
                              ),
                              Expanded(
                                child: Text(
                                  '${account.type.label} · 当前余额 · $code',
                                  style: context.captionStyle,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                amount(position.balance),
                                style: amountStyle.copyWith(
                                  fontSize: 34,
                                  color: position.balance < 0
                                      ? context.caution
                                      : context.pine,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    Heading(
                      '账户流水',
                      action: Text('${flow.length} 笔', style: context.small),
                    ),
                  ],
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                sliver: SliverList.builder(
                  itemCount: flow.length + 1,
                  itemBuilder: (context, index) {
                    final opening = index == flow.length;
                    const corners = Radius.circular(18);
                    return Material(
                      color: context.money.surface,
                      borderRadius: BorderRadius.vertical(
                        top: index == 0 ? corners : Radius.zero,
                        bottom: opening ? corners : Radius.zero,
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: opening
                          ? LedgerRow(
                              title: '期初余额',
                              value: amount(account.opening),
                              valueColor: context.muted,
                            )
                          : _MovementRow(
                              store,
                              flow[index].$1,
                              amount(flow[index].$2.amount),
                              flow[index].$2.amount > 0,
                            ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _MovementRow extends StatelessWidget {
  const _MovementRow(this.store, this.entry, this.amount, this.incoming);
  final MoneyRepository store;
  final Entry entry;
  final String amount;
  final bool incoming;

  @override
  Widget build(BuildContext context) {
    final category = entry.items.first.category;
    final books = entry.items.map((item) => item.ledger).toSet();
    final time = entry.localTime;
    final date = time.year == DateTime.now().year
        ? '${time.month}/${time.day} ${shortTime(time)}'
        : dateTimeLabel(time);
    return LedgerRow(
      leading: IconTile(
        categoryIcons[category.iconId],
        context.presetColor(category.color),
      ),
      title: entry.label,
      subtitle: [
        date,
        books.length == 1 ? books.single.label : '${books.length} 个账本',
      ].join(' · '),
      detail: entry.movements.length > 1 && !entry.transfer ? '多账户' : null,
      value: incoming ? '+$amount' : amount,
      valueColor: incoming ? context.green : context.ink,
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute<bool>(
          builder: (_) => EntryEditor(store, entry: entry),
        ),
      ),
    );
  }
}

class _ValueCurve extends CustomPainter {
  _ValueCurve(this.points, this.color);
  final List<Valuation> points;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final values = points.map((p) => p.value);
    final low = values.reduce(math.min);
    final high = values.reduce(math.max);
    final start = points.last.time.millisecondsSinceEpoch;
    final span = points.first.time.millisecondsSinceEpoch - start;
    final pen = Paint()
      ..color = color
      ..strokeWidth = 2.5
      ..strokeJoin = StrokeJoin.round;
    final line = Path();
    for (final (i, point) in points.reversed.indexed) {
      final x = span == 0
          ? size.width / 2
          : size.width * (point.time.millisecondsSinceEpoch - start) / span;
      final y = high == low
          ? size.height / 2
          : size.height * (high - point.value) / (high - low);
      if (i == 0) {
        line.moveTo(x, y);
      } else {
        line.lineTo(x, y);
      }
      canvas.drawCircle(Offset(x, y), i == points.length - 1 ? 5 : 3, pen);
    }
    canvas.drawPath(line, pen..style = PaintingStyle.stroke);
    line
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      line,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: .20), color.withValues(alpha: .02)],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_ValueCurve oldDelegate) =>
      oldDelegate.points != points || oldDelegate.color != color;
}

class _ValuationEditor extends StatefulWidget {
  const _ValuationEditor(this.store, this.id, this.original);
  final MoneyRepository store;
  final String id;
  final Valuation? original;
  @override
  State<_ValuationEditor> createState() => _ValuationEditorState();
}

class _ValuationEditorState extends State<_ValuationEditor> {
  late final model = ValuationViewModel(
    widget.store,
    widget.id,
    widget.original,
  );
  bool busy = false;

  @override
  void dispose() {
    model.dispose();
    super.dispose();
  }

  Future<void> write({bool delete = false}) async {
    if (busy) return;
    if (delete && (!await confirmDelete(context, '本次估值') || !mounted)) return;
    setState(() => busy = true);
    final ok = await tryWrite(context, delete ? model.delete : model.save);
    if (!mounted) return;
    setState(() => busy = false);
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final local = model.localTime;
      final code = model.code;
      final value = model.value;
      return SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20,
            0,
            20,
            20 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.original == null ? '记录估值' : '编辑估值',
                      style: sheetTitle,
                    ),
                  ),
                  if (widget.original != null)
                    IconButton(
                      tooltip: '删除估值',
                      icon: Icon(Icons.delete_outline, color: context.danger),
                      onPressed: busy ? null : () => write(delete: true),
                    ),
                ],
              ),
              Text(
                widget.store.data.accounts[widget.id]!.title,
                style: context.captionStyle,
              ),
              TextFormField(
                initialValue: value == null ? '' : formatAmount(value, code),
                selectAllOnFocus: true,
                keyboardType: numberKeyboard,
                decoration: InputDecoration(
                  labelText: '账户总价值',
                  suffixText: code,
                ),
                enabled: !busy,
                style: amountStyle.copyWith(fontSize: 23),
                onChanged: model.setValue,
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(dateTimeLabel(local)),
                leading: const Icon(Icons.calendar_today_outlined),
                onTap: () async {
                  if (busy) return;
                  final date = await pickDate(context, local, withTime: true);
                  if (mounted && date != null) {
                    model.setTime(date);
                  }
                },
              ),
              TextFormField(
                enabled: !busy,
                initialValue: model.note,
                decoration: const InputDecoration(labelText: '备注'),
                onChanged: (s) => model.note = s,
              ),
              FilledButton(
                onPressed: busy || value == null ? null : write,
                child: Text(busy ? '保存中…' : '保存估值'),
              ),
            ],
          ),
        ),
      );
    },
  );
}
