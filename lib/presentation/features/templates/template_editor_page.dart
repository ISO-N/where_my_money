import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/providers.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/money/money_parser.dart';
import '../../../domain/entities/account.dart';
import '../../../domain/entities/category.dart';
import '../../../domain/entities/logical_transaction.dart';
import '../../../domain/entities/tag.dart';
import '../../../domain/entities/template.dart';
import '../../../domain/value_objects/ledger_validation.dart';
import '../../../domain/value_objects/revision.dart';
import '../../../domain/value_objects/template_commands.dart';
import '../../shared/draft_guard.dart';
import '../../shared/feedback.dart';
import '../../shared/local_preferences.dart';
import '../../shared/tag_selector.dart';
import '../transactions/transaction_widgets.dart';
import 'template_controller.dart';
import 'template_formatting.dart';

class TemplateEditorPage extends ConsumerWidget {
  const TemplateEditorPage({super.key, this.id});

  final String? id;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      asyncContent(ref.watch(settingsProvider), (settings) {
        final preferences = LocalPreferences(settings);
        return asyncContent(ref.watch(accountsProvider), (accountRows) {
          return asyncContent(ref.watch(categoriesProvider), (categories) {
            return asyncContent(ref.watch(tagsProvider), (tags) {
              final templates =
                  ref.watch(normalTemplatesProvider).asData?.value ?? const [];
              final old = id == null
                  ? null
                  : templates.where((row) => row.id == id).firstOrNull;
              if (id != null && old == null) {
                return Scaffold(
                  appBar: AppBar(title: const Text('普通模板')),
                  body: PageList(
                    children: [
                      const Text('模板不存在或已删除。'),
                      TextButton(
                        onPressed: () => context.go('/templates'),
                        child: const Text('返回模板列表'),
                      ),
                    ],
                  ),
                );
              }
              Widget form(Set<String> tagIds) => _TemplateForm(
                key: ValueKey(
                  old == null
                      ? 'new-normal-template'
                      : '${old.id}-${old.metadata.revision}',
                ),
                preferences: preferences,
                old: old,
                templates: templates,
                accounts: accountRows.map((row) => row.account).toList(),
                categories: categories,
                tags: tags,
                initialTagIds: tagIds,
              );
              if (old == null) return form(const {});
              return asyncContent(
                ref.watch(templateTagIdsProvider(old.id)),
                form,
                title: '普通模板',
              );
            });
          });
        }, title: '普通模板');
      }, title: '普通模板');
}

class _TemplateForm extends ConsumerStatefulWidget {
  const _TemplateForm({
    super.key,
    required this.preferences,
    required this.accounts,
    required this.categories,
    required this.templates,
    required this.tags,
    required this.initialTagIds,
    this.old,
  });

  final LocalPreferences preferences;
  final List<Account> accounts;
  final List<Category> categories;
  final List<Template> templates;
  final List<Tag> tags;
  final Set<String> initialTagIds;
  final Template? old;

  @override
  ConsumerState<_TemplateForm> createState() => _TemplateFormState();
}

class _TemplateFormState extends ConsumerState<_TemplateForm> {
  late final TextEditingController _name;
  late final TextEditingController _amount;
  late final TextEditingController _counterAmount;
  late final TextEditingController _note;
  late TransactionKind _kind;
  String? _accountId;
  String? _counterAccountId;
  String? _categoryId;
  late bool _hidden;
  late final Set<String> _tagIds = {...widget.initialTagIds};
  bool _dirty = false;
  Object? _localError;

  Template? get old => widget.old;

  List<Account> _accounts() => templateSelectableAccounts(
    widget.accounts,
    retainedIds: old?.details.accountIds ?? const {},
  );

  List<Category> _categories() => templateSelectableCategories(
    widget.categories,
    _kind,
    retainedId: old?.details.categoryId,
  );

  @override
  void initState() {
    super.initState();
    final details = old?.details;
    _kind = details?.transactionKind ?? TransactionKind.expense;
    _name = TextEditingController(text: details?.name ?? '');
    _note = TextEditingController(text: details?.note ?? '');
    final parser = const MoneyParser();
    _amount = TextEditingController(
      text: details == null ? '' : parser.format(details.amountMinor),
    );
    _counterAmount = TextEditingController(
      text: details?.counterAmountMinor == null
          ? ''
          : parser.format(details!.counterAmountMinor!),
    );
    _hidden = details?.isHidden ?? false;
    _accountId =
        details?.accountId ??
        _accounts().where((a) => !a.details.isHidden).firstOrNull?.id;
    _counterAccountId = details?.counterAccountId;
    _categoryId =
        details?.categoryId ??
        _categories().where((c) => !c.details.isHidden).firstOrNull?.id;
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    _counterAmount.dispose();
    _note.dispose();
    super.dispose();
  }

  void change(VoidCallback action) => setState(() {
    action();
    _dirty = true;
    _localError = null;
  });

  int _parse(String text) => const MoneyParser()
      .parse(text)
      .fold(success: (value) => value, failure: (error) => throw error);

  int _nextSortOrder() {
    var maximum = -1;
    for (final template in widget.templates) {
      if (template.details.sortOrder > maximum) {
        maximum = template.details.sortOrder;
      }
    }
    return maximum == maxInt64 ? maximum : maximum + 1;
  }

  TemplateDetails _details() {
    final account = _accounts()
        .where((row) => row.id == _accountId)
        .firstOrNull;
    if (account == null) {
      throw const ValidationFailure('请选择有效账户。', field: 'account');
    }
    final counter = _kind == TransactionKind.transfer
        ? _accounts().where((row) => row.id == _counterAccountId).firstOrNull
        : null;
    final category = _categoryId;
    if (category == null) {
      throw const ValidationFailure('请选择二级分类。', field: 'category');
    }
    return TemplateDetails(
      name: _name.text,
      templateKind: TemplateKind.normal,
      transactionKind: _kind,
      accountId: account.id,
      currencyCode: account.details.currencyCode,
      amountMinor: _parse(_amount.text),
      counterAccountId: _kind == TransactionKind.transfer ? counter?.id : null,
      counterCurrencyCode: _kind == TransactionKind.transfer
          ? counter?.details.currencyCode
          : null,
      counterAmountMinor: _kind == TransactionKind.transfer
          ? _parse(_counterAmount.text)
          : null,
      categoryId: category,
      note: _note.text,
      sortOrder: old?.details.sortOrder ?? _nextSortOrder(),
      isHidden: _hidden,
    );
  }

  Future<void> save() async {
    setState(() => _localError = null);
    final TemplateDetails details;
    try {
      details = _details();
    } on AppFailure catch (error) {
      setState(() => _localError = error);
      return;
    }
    final controller = ref.read(templateControllerProvider.notifier);
    final ok = old == null
        ? (await controller.create(details, tagIds: _tagIds)) != null
        : await controller.update(
            UpdateTemplate(
              id: old!.id,
              expectedRevision: Revision(old!.metadata.revision),
              details: details,
              tagIds: _tagIds,
            ),
          );
    if (ok && mounted) {
      setState(() => _dirty = false);
      context.go('/templates');
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(templateControllerProvider);
    final accounts = _accounts();
    final categories = _categories();
    return DraftGuard(
      dirty: _dirty,
      busy: state.busy,
      child: Scaffold(
        appBar: AppBar(title: Text(old == null ? '新建普通模板' : '编辑普通模板')),
        body: PageList(
          children: [
            const Text('模板仅保存记账字段，不写入交易；套用后仍需在记账页确认提交。'),
            const SizedBox(height: 8),
            TextField(
              key: const Key('template-name'),
              controller: _name,
              enabled: !state.busy,
              decoration: const InputDecoration(labelText: '模板名称'),
              onChanged: (_) => change(() {}),
            ),
            DropdownButtonFormField<TransactionKind>(
              key: ValueKey('template-kind-${_kind.name}'),
              initialValue: _kind,
              isExpanded: true,
              decoration: const InputDecoration(labelText: '交易类型'),
              items: [
                for (final kind in const [
                  TransactionKind.income,
                  TransactionKind.expense,
                  TransactionKind.transfer,
                ])
                  DropdownMenuItem(
                    value: kind,
                    child: Text(transactionLabels[kind]!),
                  ),
              ],
              onChanged: state.busy
                  ? null
                  : (value) => change(() {
                      _kind = value!;
                      _categoryId = templateSelectableCategories(
                        widget.categories,
                        _kind,
                      ).firstOrNull?.id;
                      if (_kind != TransactionKind.transfer) {
                        _counterAccountId = null;
                      }
                    }),
            ),
            DropdownButtonFormField<String>(
              key: ValueKey('template-account-${_accountId ?? ''}'),
              initialValue: accounts.any((row) => row.id == _accountId)
                  ? _accountId
                  : null,
              isExpanded: true,
              decoration: const InputDecoration(labelText: '账户 / 转出账户'),
              items: [
                for (final account in accounts)
                  DropdownMenuItem(
                    value: account.id,
                    child: Text(
                      '${account.details.name} · ${account.details.currencyCode}${account.details.isHidden ? '（已隐藏）' : ''}',
                    ),
                  ),
              ],
              onChanged: state.busy
                  ? null
                  : (value) => change(() => _accountId = value),
            ),
            if (_kind == TransactionKind.transfer)
              DropdownButtonFormField<String>(
                key: ValueKey(
                  'template-counter-account-${_counterAccountId ?? ''}',
                ),
                initialValue: accounts.any((row) => row.id == _counterAccountId)
                    ? _counterAccountId
                    : null,
                isExpanded: true,
                decoration: const InputDecoration(labelText: '转入账户'),
                items: [
                  for (final account in accounts)
                    DropdownMenuItem(
                      value: account.id,
                      child: Text(
                        '${account.details.name} · ${account.details.currencyCode}${account.details.isHidden ? '（已隐藏）' : ''}',
                      ),
                    ),
                ],
                onChanged: state.busy
                    ? null
                    : (value) => change(() => _counterAccountId = value),
              ),
            TextField(
              key: const Key('template-amount'),
              controller: _amount,
              enabled: !state.busy,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
              decoration: const InputDecoration(
                labelText: '原币金额 / 转出金额',
                helperText: '最多两位小数；转账必须非负。',
              ),
              onChanged: (_) => change(() {}),
            ),
            if (_kind == TransactionKind.transfer)
              TextField(
                key: const Key('template-counter-amount'),
                controller: _counterAmount,
                enabled: !state.busy,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: '转入原币金额',
                  helperText: '同币种必须等额；跨币种填实际到账金额。',
                ),
                onChanged: (_) => change(() {}),
              ),
            DropdownButtonFormField<String>(
              key: ValueKey(
                'template-category-${_kind.name}-${_categoryId ?? ''}',
              ),
              initialValue: categories.any((row) => row.id == _categoryId)
                  ? _categoryId
                  : null,
              isExpanded: true,
              decoration: const InputDecoration(labelText: '二级分类'),
              items: [
                for (final category in categories)
                  DropdownMenuItem(
                    value: category.id,
                    child: Text(
                      templateCategoryLabel(widget.categories, category.id),
                    ),
                  ),
              ],
              onChanged: state.busy
                  ? null
                  : (value) => change(() => _categoryId = value),
            ),
            TagSelector(
              keyPrefix: 'template-tag',
              tags: widget.tags,
              selected: _tagIds,
              enabled: !state.busy,
              onChanged: (next) => change(() {
                _tagIds
                  ..clear()
                  ..addAll(next);
              }),
            ),
            TextField(
              key: const Key('template-note'),
              controller: _note,
              enabled: !state.busy,
              maxLength: 1000,
              minLines: 2,
              maxLines: null,
              decoration: const InputDecoration(labelText: '备注'),
              onChanged: (_) => change(() {}),
            ),
            SwitchListTile(
              key: const Key('template-hidden'),
              contentPadding: EdgeInsets.zero,
              title: const Text('隐藏模板'),
              subtitle: const Text('仅影响列表可见性，不会删除模板。'),
              value: _hidden,
              onChanged: state.busy
                  ? null
                  : (value) => change(() => _hidden = value),
            ),
            if (state.busy) const LinearProgressIndicator(),
            if (_localError != null) ErrorNotice(_localError!),
            if (state.error != null) ErrorNotice(state.error!),
            FilledButton(
              key: const Key('save-template'),
              onPressed: state.busy ? null : save,
              child: Text(state.busy ? '正在保存…' : '保存模板'),
            ),
          ],
        ),
      ),
    );
  }
}
