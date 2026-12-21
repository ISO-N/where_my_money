import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../app/di/providers.dart';
import '../../../core/time/ledger_calendar.dart';
import '../../../domain/entities/account.dart';
import '../../../domain/entities/category.dart';
import '../../../domain/entities/logical_transaction.dart';
import '../../../domain/entities/tag.dart';
import '../attachments/attachment_widgets.dart';
import '../../shared/feedback.dart';
import '../../shared/tag_selector.dart';
import 'transaction_editor_controller.dart';
import 'transaction_widgets.dart';

class TransactionEditorPage extends ConsumerWidget {
  const TransactionEditorPage({
    super.key,
    required this.request,
    this.occurredOn,
  });
  final EditorRequest request;
  final LocalDate? occurredOn;
  @override
  Widget build(BuildContext context, WidgetRef ref) => asyncContent(
    ref.watch(
      occurredOn == null
          ? transactionEditorProvider(request)
          : newTransactionEditorProvider((
              draftId: request.draftId,
              accountId: request.accountId,
              kind: request.kind,
              occurredOn: occurredOn,
            )),
    ),
    (editor) => asyncContent(
      ref.watch(allAccountsProvider),
      (accounts) => asyncContent(
        ref.watch(categoriesProvider),
        (categories) => asyncContent(
          ref.watch(tagsProvider),
          (tags) => _EditorForm(
            key: ValueKey(editor),
            editor: editor,
            accounts: accounts,
            categories: categories,
            tags: tags,
          ),
        ),
      ),
    ),
    title: '记账',
  );
}

List<DropdownMenuItem<String>> _hierarchicalAccountItems(
  List<Account> allAccounts,
  Set<String> selectableIds,
) {
  final roots =
      allAccounts.where((account) => account.parentId == null).toList()
        ..sort(_compareAccounts);
  final items = <DropdownMenuItem<String>>[];
  for (final root in roots) {
    if (root.isGroup) {
      items.add(
        DropdownMenuItem(
          value: 'group:${root.id}',
          enabled: false,
          child: Text(
            '${root.details.name}（组合分组，不可记账）${root.details.isHidden ? '（隐藏）' : ''}',
            overflow: TextOverflow.ellipsis,
          ),
        ),
      );
      final children =
          allAccounts
              .where((account) => account.parentId == root.id)
              .where((account) => selectableIds.contains(account.id))
              .toList()
            ..sort(_compareAccounts);
      for (final child in children) {
        items.add(
          DropdownMenuItem(
            value: child.id,
            child: Text(
              '　↳ ${child.details.name} · ${child.details.currencyCode}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
        );
      }
    } else if (selectableIds.contains(root.id)) {
      items.add(
        DropdownMenuItem(
          value: root.id,
          child: Text(
            '${root.details.name} · ${root.details.currencyCode}',
            overflow: TextOverflow.ellipsis,
          ),
        ),
      );
    }
  }
  return items;
}

int _compareAccounts(Account left, Account right) {
  final order = left.details.sortOrder.compareTo(right.details.sortOrder);
  return order != 0 ? order : left.id.compareTo(right.id);
}

class _EditorForm extends StatefulWidget {
  const _EditorForm({
    super.key,
    required this.editor,
    required this.accounts,
    required this.categories,
    required this.tags,
  });
  final TransactionEditorController editor;
  final List<Account> accounts;
  final List<Category> categories;
  final List<Tag> tags;
  @override
  State<_EditorForm> createState() => _EditorFormState();
}

class _EditorFormState extends State<_EditorForm> {
  late final _amount = TextEditingController(text: e.amount);
  late final _counter = TextEditingController(text: e.counterAmount);
  late final _note = TextEditingController(text: e.note);
  bool _allowPop = false, _asking = false;
  TransactionEditorController get e => widget.editor;
  @override
  void dispose() {
    _amount.dispose();
    _counter.dispose();
    _note.dispose();
    super.dispose();
  }

  void change(VoidCallback action) => e.change(action, widget.accounts);
  Future<void> chooseTime() async {
    final calendar = LedgerCalendar(e.timezone);
    final old = tz.TZDateTime.fromMillisecondsSinceEpoch(
      calendar.location,
      e.occurredAt,
    );
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime(old.year, old.month, old.day),
      firstDate: DateTime(1970),
      lastDate: DateTime(2100, 12, 31),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: old.hour, minute: old.minute),
    );
    if (time == null || !mounted) return;
    final value = tz.TZDateTime(
      calendar.location,
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    if (value.year != date.year ||
        value.month != date.month ||
        value.day != date.day ||
        value.hour != time.hour ||
        value.minute != time.minute) {
      change(() => e.notice = '该当地时间因时区切换不存在，请重新选择。');
      return;
    }
    change(() => e.occurredAt = value.millisecondsSinceEpoch);
  }

  Future<void> leave() async {
    if (_asking || e.locked) return;
    _asking = true;
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(e.old == null ? '保留这笔草稿？' : '放弃未保存修改？'),
        content: Text(
          e.old == null
              ? '返回后可从账单页继续未提交的新增草稿；尚未保存的图片附件不会跨页面保留。'
              : '本次修改尚未提交。放弃修改后将保留原交易。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('继续编辑'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, 'discard'),
            child: const Text('丢弃并返回'),
          ),
          if (e.old == null)
            FilledButton(
              onPressed: () => Navigator.pop(context, 'keep'),
              child: const Text('保留并返回'),
            ),
        ],
      ),
    );
    _asking = false;
    if (choice == null || !mounted) return;
    if (await e.leave(keep: choice == 'keep') && mounted) {
      setState(() => _allowPop = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).maybePop();
      });
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: e,
    builder: (context, _) {
      final accounts = e.selectableAccounts(widget.accounts);
      final counterAccounts = e.selectableAccounts(
        widget.accounts,
        counter: true,
      );
      final categories = e.selectableCategories(widget.categories);
      final validAccount = accounts.any((a) => a.id == e.accountId)
          ? e.accountId
          : null;
      final validCounter =
          counterAccounts.any((a) => a.id == e.counterAccountId)
          ? e.counterAccountId
          : null;
      final validCategory = categories.any((c) => c.id == e.categoryId)
          ? e.categoryId
          : null;
      Widget accountField({bool counter = false}) {
        final rows = counter ? counterAccounts : accounts;
        final id = counter ? validCounter : validAccount;
        final selected = rows.where((a) => a.id == id).firstOrNull;
        final hidden =
            selected != null &&
            (selected.details.isHidden ||
                (selected.parentId != null &&
                    widget.accounts
                            .where((row) => row.id == selected.parentId)
                            .firstOrNull
                            ?.details
                            .isHidden ==
                        true));
        final current = hidden
            ? Text(
                '${selected.details.name} · ${selected.details.currencyCode}（历史隐藏）',
              )
            : null;
        return DropdownButtonFormField<String>(
          key: ValueKey(
            'tx-${counter ? 'counter-account' : 'account'}-$id-$hidden',
          ),
          initialValue: hidden ? null : id,
          hint: current,
          disabledHint: current,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: counter ? '转入账户' : '账户 / 转出账户',
            helperText: '组合账户仅作分组标题，不可作为记账目标；请选择其叶子子账户或独立账户。',
            helperMaxLines: 3,
          ),
          items: _hierarchicalAccountItems(
            widget.accounts,
            rows
                .where(
                  (a) =>
                      !a.details.isHidden &&
                      !(a.parentId != null &&
                          widget.accounts
                                  .where((row) => row.id == a.parentId)
                                  .firstOrNull
                                  ?.details
                                  .isHidden ==
                              true),
                )
                .map((a) => a.id)
                .toSet(),
          ),
          onChanged: e.locked || e.opening
              ? null
              : (value) => change(() {
                  if (counter) {
                    e.counterAccountId = value;
                  } else {
                    e.accountId = value;
                  }
                }),
        );
      }

      bool categoryHidden(Category c) =>
          c.details.isHidden ||
          widget.categories
                  .where((p) => p.id == c.details.parentId)
                  .firstOrNull
                  ?.details
                  .isHidden ==
              true;
      String categoryLabel(Category c) =>
          '${widget.categories.where((p) => p.id == c.details.parentId).firstOrNull?.details.name ?? ''} / ${c.details.name}';
      final selectedCategory = categories
          .where((c) => c.id == validCategory)
          .firstOrNull;
      final historicalCategory =
          selectedCategory != null && categoryHidden(selectedCategory);
      return PopScope(
        canPop: _allowPop || (!e.needsLeaveConfirmation && !e.locked),
        onPopInvokedWithResult: (popped, _) {
          if (!popped) leave();
        },
        child: Scaffold(
          appBar: AppBar(
            title: Text(
              e.opening
                  ? '维护期初金额'
                  : e.old == null
                  ? '新增交易'
                  : '编辑交易',
            ),
          ),
          body: PageList(
            children: [
              if (e.notice != null) Text(e.notice!),
              if (e.opening) const Text('期初账户、类型、发生时刻固定。仅通过账户服务调整期初差额，保留后续流水。'),
              DropdownButtonFormField<TransactionKind>(
                key: ValueKey('tx-kind-${e.kind}'),
                initialValue: e.kind,
                isExpanded: true,
                decoration: const InputDecoration(labelText: '交易类型'),
                items: [
                  for (final k in TransactionKind.values.where(
                    (k) => e.opening
                        ? k == TransactionKind.opening
                        : k != TransactionKind.opening,
                  ))
                    DropdownMenuItem(
                      value: k,
                      child: Text(transactionLabels[k]!),
                    ),
                ],
                onChanged: e.locked || e.opening
                    ? null
                    : (value) => change(() {
                        e.kind = value!;
                        e.categoryId = null;
                      }),
              ),
              accountField(),
              if (e.kind == TransactionKind.transfer)
                accountField(counter: true),
              TextField(
                key: const Key('tx-amount'),
                controller: _amount,
                enabled: !e.locked,
                maxLength: 128,
                decoration: const InputDecoration(
                  labelText: '原币金额 / 转出金额',
                  helperText: '最多两位小数；收入/支出允许负值，转账必须非负。',
                  helperMaxLines: 3,
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                onChanged: (value) => change(() => e.amount = value),
              ),
              if (e.kind == TransactionKind.transfer) ...[
                TextField(
                  key: const Key('tx-counter-amount'),
                  controller: _counter,
                  enabled: !e.locked,
                  maxLength: 128,
                  decoration: const InputDecoration(
                    labelText: '转入原币金额',
                    helperText: '同币种必须等额；跨币种填实际到账金额。',
                    helperMaxLines: 3,
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (value) => change(() => e.counterAmount = value),
                ),
              ],
              if (!e.opening)
                DropdownButtonFormField<String>(
                  key: ValueKey(
                    'tx-category-${e.kind}-$validCategory-$historicalCategory',
                  ),
                  initialValue: historicalCategory ? null : validCategory,
                  hint: historicalCategory
                      ? Text('${categoryLabel(selectedCategory)}（历史隐藏）')
                      : null,
                  disabledHint: historicalCategory
                      ? Text('${categoryLabel(selectedCategory)}（历史隐藏）')
                      : null,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: '二级分类'),
                  items: [
                    for (final c in categories.where((c) => !categoryHidden(c)))
                      DropdownMenuItem(
                        value: c.id,
                        child: Text(categoryLabel(c)),
                      ),
                  ],
                  onChanged: e.locked
                      ? null
                      : (value) => change(() => e.categoryId = value),
                ),
              TagSelector(
                keyPrefix: 'tx-tag',
                tags: widget.tags,
                selected: e.tagIds,
                enabled: !e.locked,
                onChanged: (next) => change(() {
                  e.tagIds
                    ..clear()
                    ..addAll(next);
                }),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(localTimestamp(e.occurredAt, e.timezone)),
                subtitle: Text(
                  '账本时区 ${e.timezone}${e.opening ? ' · 期初时刻固定' : ' · 点击选择日期和时间'}',
                ),
                onTap: e.opening || e.locked ? null : chooseTime,
              ),
              if (!e.opening) ...[
                TextField(
                  key: const Key('tx-note'),
                  controller: _note,
                  enabled: !e.locked,
                  maxLength: 1000,
                  minLines: 2,
                  maxLines: null,
                  decoration: const InputDecoration(labelText: '备注'),
                  onChanged: (value) => change(() => e.note = value),
                ),
                SwitchListTile(
                  title: const Text('隐藏本笔金额'),
                  value: e.hideAmount,
                  onChanged: e.locked
                      ? null
                      : (value) => change(() => e.hideAmount = value),
                ),
              ],
              if (e.draftError != null) ...[
                const Text('草稿未保存，请处理错误后再提交。'),
                ErrorNotice(e.draftError!),
              ],
              if (!e.opening) ...[
                const Divider(height: 32),
                if (e.old == null)
                  PendingAttachmentSection(editor: e)
                else
                  ExistingAttachmentSection(
                    transaction: e.old!,
                    enabled: !e.locked,
                  ),
              ],
              if (e.error != null) ErrorNotice(e.error!),
              if (e.uncertain) const Text('上次提交结果尚未确认。重试将沿用同一交易 ID 和命令。'),
              FilledButton(
                key: const Key('save-transaction'),
                onPressed: e.busy || e.done
                    ? null
                    : () async {
                        final result = await e.submit(widget.accounts);
                        if (result != null && context.mounted) {
                          context.go('/transactions/${result.id}');
                        }
                      },
                child: Text(
                  e.busy
                      ? '正在提交…'
                      : e.uncertain
                      ? '重试同一笔交易'
                      : '保存交易',
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
