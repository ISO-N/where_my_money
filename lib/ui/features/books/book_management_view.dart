import 'package:material_ui/material_ui.dart';

import '../../../data/repositories/money_repository.dart';
import '../../../domain/receipt.dart';
import '../../core/motion.dart';
import '../../core/receipt_view.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../accounts/account_navigation.dart';
import 'book_management_view_model.dart';

Future<void> editBookName(
  BuildContext context,
  List<Ledger> books,
  Future<void> Function(String name) save, {
  Ledger? book,
}) async {
  var name = book?.label ?? '';
  var saving = false;
  String? error;
  await showDialog<void>(
    context: context,
    animationStyle: MoneyMotion.dialog(context),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, update) {
        final duplicate = books.any((b) => b != book && b.label == name);
        final disabled =
            saving || duplicate || name.isEmpty || name == book?.label;
        Future<void> submit() async {
          if (saving || disabled) return;
          update(() => saving = true);
          try {
            await save(name);
            if (ctx.mounted) Navigator.pop(ctx);
          } catch (failure) {
            if (!ctx.mounted) return;
            update(() {
              saving = false;
              error = failure is FormatException ? failure.message : '保存失败，请重试';
            });
          }
        }

        return PopScope(
          canPop: !saving,
          child: AlertDialog(
            scrollable: true,
            title: Text(book == null ? '新建账本' : '重命名账本'),
            content: TextFormField(
              key: const Key('book_name'),
              initialValue: book?.label,
              enabled: !saving,
              autofocus: true,
              maxLength: 24,
              decoration: InputDecoration(
                labelText: '账本名称',
                errorText: duplicate ? '已存在同名账本' : error,
                errorMaxLines: 3,
              ),
              onChanged: (value) => update(() {
                name = value.trim();
                error = null;
              }),
              onFieldSubmitted: (_) => submit(),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: disabled ? null : submit,
                child: Text(
                  saving
                      ? '保存中…'
                      : book == null
                      ? '创建'
                      : '保存',
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

class BookManagementPage extends StatefulWidget {
  const BookManagementPage(this.store, {super.key});
  final MoneyRepository store;

  @override
  State<BookManagementPage> createState() => _BookManagementPageState();
}

class _BookManagementPageState extends State<BookManagementPage> {
  late final model = BookManagementViewModel(widget.store);

  @override
  void dispose() {
    model.dispose();
    super.dispose();
  }

  Future<void> edit([Ledger? book]) => editBookName(
    context,
    model.data.books,
    (name) => model.saveName(book, name),
    book: book,
  );

  Future<void> toggle(Ledger book) async {
    if (!book.hidden &&
        model.data.recurringRules.any(
          (rule) => rule.enabled && rule.template.referencesBook(book),
        )) {
      final confirmed = await showDialog<bool>(
        context: context,
        animationStyle: MoneyMotion.dialog(context),
        builder: (ctx) => AlertDialog(
          scrollable: true,
          title: const Text('隐藏周期交易使用的账本？'),
          content: Text('隐藏「${book.label}」后，关联的自动入账会失败，待确认事项需要重选账本。恢复账本后可重试。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('隐藏账本'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
    }
    await tryWrite(context, () => model.setHidden(book, !book.hidden));
  }

  Future<void> remove(Ledger book) async {
    final references = model.references(book);
    final used = references.isNotEmpty;
    final details = references.entries
        .map((e) => '${e.key} ${e.value} 项')
        .join('、');
    final confirmed = await showDialog<bool>(
      context: context,
      animationStyle: MoneyMotion.dialog(context),
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(used ? '账本仍被引用' : '删除账本？'),
        content: Text(
          used
              ? '「${book.label}」关联$details。请先处理这些记录，再删除账本。'
              : '将永久删除「${book.label}」及其默认付款和分类显示设置。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          if (!used || !book.hidden)
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(used ? '隐藏账本' : '删除'),
            ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    if (used) return toggle(book);
    await tryWrite(context, () => model.delete(book));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) => Scaffold(
      appBar: AppBar(
        title: const Text('账本管理'),
        actions: [
          IconButton(
            tooltip: '新建账本',
            onPressed: model.busy ? null : edit,
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: ReadingArea(
        child: ListView(
          key: const PageStorageKey('book_management'),
          padding: padding,
          children: [
            const Text('隐藏后仍可搜索历史交易，收支继续计入全部账本。', style: small),
            for (final (index, book) in model.data.books.indexed) ...[
              const SizedBox(height: 12),
              _bookRow(index, book),
            ],
          ],
        ),
      ),
    ),
  );

  Widget _bookRow(int index, Ledger book) {
    final data = model.data;
    final fixed = data.accounts[data.fixedAccounts[book]];
    final payment = fixed == null
        ? '跟随上次使用'
        : '${fixed.title}${fixed.hidden ? '（已停用）' : ''}';
    final last = model.isLastVisible(book);
    return Paper(
      key: ValueKey('book_${book.id}'),
      children: [
        ListTile(
          leading: IconTile(
            book.hidden
                ? Icons.visibility_off_outlined
                : Icons.menu_book_rounded,
            book.hidden ? muted : book.color,
          ),
          title: Text(book.label, style: strong),
          subtitle: book.hidden
              ? const Text('已隐藏')
              : last
              ? const Text('至少保留一个可用账本')
              : null,
          trailing: IconButton(
            tooltip: '重命名${book.label}',
            onPressed: model.busy ? null : () => edit(book),
            icon: const Icon(Icons.edit_outlined),
          ),
        ),
        ListTile(
          key: ValueKey('book_default_${book.id}'),
          title: Text('默认付款账户 · $payment', style: captionStyle),
          trailing: const Icon(Icons.chevron_right_rounded, color: muted),
          enabled: !model.busy && data.accounts.isNotEmpty,
          onTap: () => chooseDefaultPaymentAccount(
            context,
            data,
            book,
            (id) => model.setDefault(book, id),
          ),
        ),
        const Divider(height: 1, indent: 16, endIndent: 16, color: hairline),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: Row(
            children: [
              IconButton(
                tooltip: '上移${book.label}',
                onPressed: model.busy || index == 0
                    ? null
                    : () => tryWrite(context, () => model.move(book, -1)),
                icon: const Icon(Icons.arrow_upward_rounded),
              ),
              IconButton(
                tooltip: '下移${book.label}',
                onPressed: model.busy || index == data.books.length - 1
                    ? null
                    : () => tryWrite(context, () => model.move(book, 1)),
                icon: const Icon(Icons.arrow_downward_rounded),
              ),
              const Spacer(),
              TextButton.icon(
                key: ValueKey('book_hidden_${book.id}'),
                onPressed: model.busy || last ? null : () => toggle(book),
                icon: Icon(
                  book.hidden
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  size: 20,
                ),
                label: Text(book.hidden ? '恢复' : '隐藏'),
              ),
              IconButton(
                tooltip: '删除${book.label}',
                onPressed: model.busy || last ? null : () => remove(book),
                icon: const Icon(Icons.delete_outline_rounded),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
