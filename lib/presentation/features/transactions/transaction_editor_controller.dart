import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/di/providers.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/errors/result.dart';
import '../../../core/money/money_parser.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/ledger_calendar.dart';
import '../../../domain/entities/account.dart';
import '../../../domain/entities/app_setting.dart';
import '../../../domain/entities/category.dart';
import '../../../domain/entities/logical_transaction.dart';
import '../../../domain/entities/tag.dart';
import '../../../domain/repositories/app_settings_repository.dart';
import '../../../domain/services/account_service.dart';
import '../../../domain/services/transaction_service.dart';
import '../../../domain/value_objects/attachment_limits.dart';
import '../../../domain/value_objects/attachment_upload.dart';
import '../../../domain/value_objects/ledger_commands.dart';
import '../../../domain/value_objects/revision.dart';
import '../../../domain/value_objects/transaction_commands.dart';

typedef EditorRequest = ({
  String? id,
  String? draftId,
  String? accountId,
  TransactionKind? kind,
});

final transactionEditorProvider = FutureProvider.autoDispose
    .family<TransactionEditorController, EditorRequest>(
      (ref, request) => _loadTransactionEditor(ref, request),
      retry: (_, _) => null,
    );

typedef NewTransactionEditorRequest = ({
  String? draftId,
  String? accountId,
  TransactionKind? kind,
  LocalDate? occurredOn,
});

final newTransactionEditorProvider = FutureProvider.autoDispose
    .family<TransactionEditorController, NewTransactionEditorRequest>(
      (ref, request) => _loadTransactionEditor(ref, (
        id: null,
        draftId: request.draftId,
        accountId: request.accountId,
        kind: request.kind,
      ), occurredOn: request.occurredOn),
      retry: (_, _) => null,
    );

Future<TransactionEditorController> _loadTransactionEditor(
  Ref ref,
  EditorRequest request, {
  LocalDate? occurredOn,
}) async {
  final settings = ref.read(appSettingsRepositoryProvider);
  final queries = ref.read(ledgerQueriesProvider);
  final ids = ref.read(idGeneratorProvider);
  final accountRepository = ref.read(accountRepositoryProvider);
  final categoryRepository = ref.read(categoryRepositoryProvider);
  final tagRepository = ref.read(tagRepositoryProvider);
  final service = ref.read(transactionServiceProvider);
  final accountService = ref.read(accountServiceProvider);
  final clock = ref.read(clockProvider);
  TransactionEditorController? ownedController;
  var disposed = false;
  ref.onDispose(() {
    disposed = true;
    ownedController?.dispose();
  });
  final old = request.id == null
      ? null
      : await queries.watchTransaction(request.id!).first;
  if (request.id != null && old == null) {
    throw const ReferenceNotFound('交易不存在。');
  }
  if (old?.metadata.isDeleted == true) {
    throw const ReferenceDeleted('该交易已删除。');
  }
  final draft = request.draftId == null
      ? null
      : await settings.get('draft.transaction.${request.draftId!}');
  if (request.draftId != null && draft == null) {
    throw const ReferenceDeleted('草稿已提交或丢弃，请返回账单。');
  }
  final rows = await settings.list();
  final prefs =
      rows.where((s) => s.key == 'entry.preferences').firstOrNull?.value
          as Map? ??
      {};
  final timezone =
      rows.where((s) => s.key == 'ledger.timezone').firstOrNull?.value
          as String? ??
      'Etc/UTC';
  final tags = await tagRepository.list();
  Set<String> initialTags = {};
  if (old != null) {
    initialTags = await tagRepository.watchTransactionTagIds(old.id).first;
  } else if (draft != null) {
    final storedTags = (draft.value as Map?)?['tagIds'];
    if (storedTags is List) {
      initialTags = storedTags.whereType<String>().toSet();
    }
  }
  final controller = TransactionEditorController(
    id: old?.id ?? request.draftId ?? ids.generate().value,
    old: old,
    draft: draft,
    preferences: prefs,
    timezone: timezone,
    accounts: await accountRepository.list(),
    categories: await categoryRepository.list(),
    tags: tags,
    initialTagIds: initialTags,
    accountId: request.accountId,
    initialKind: request.kind,
    initialDate: occurredOn,
    settings: settings,
    service: service,
    accountService: accountService,
    clock: clock,
  );
  ownedController = controller;
  if (disposed) controller.dispose();
  return controller;
}

/// Owns one editor command and a serialized draft queue. Navigation never writes facts.
class TransactionEditorController extends ChangeNotifier {
  TransactionEditorController({
    required this.id,
    required this.old,
    required AppSetting? draft,
    required Map preferences,
    required this.timezone,
    required List<Account> accounts,
    required List<Category> categories,
    this.tags = const [],
    Set<String> initialTagIds = const {},
    required this.settings,
    required this.service,
    required this.accountService,
    required Clock clock,
    String? accountId,
    TransactionKind? initialKind,
    LocalDate? initialDate,
  }) : _draft = draft,
       tagIds = {...initialTagIds} {
    final stored = draft?.value as Map? ?? {};
    final d = old?.details;
    kind =
        d?.kind ??
        TransactionKind.values
            .where(
              (k) =>
                  k.name ==
                      (stored['kind'] ??
                          initialKind?.name ??
                          preferences['recentKind']) &&
                  k != TransactionKind.opening,
            )
            .firstOrNull ??
        TransactionKind.expense;
    this.accountId =
        d?.accountId ??
        stored['accountId'] as String? ??
        accountId ??
        preferences['accountId'] as String?;
    counterAccountId =
        d?.counterAccountId ??
        stored['counterAccountId'] as String? ??
        preferences['counterAccountId'] as String?;
    categoryId =
        d?.categoryId ??
        stored['categoryId'] as String? ??
        preferences['categoryId'] as String?;
    amount = d == null
        ? stored['amount'] as String? ?? ''
        : const MoneyParser().format(d.amountMinor);
    counterAmount = d?.counterAmountMinor == null
        ? stored['counterAmount'] as String? ?? ''
        : const MoneyParser().format(d!.counterAmountMinor!);
    occurredAt =
        d?.occurredAt ??
        stored['occurredAt'] as int? ??
        (initialDate == null
            ? clock.nowMs
            : LedgerCalendar(timezone).startOfDate(initialDate));
    note = d?.note ?? stored['note'] as String? ?? '';
    hideAmount = d?.hideAmount ?? stored['hideAmount'] as bool? ?? false;
    final selected = selectableAccounts(accounts).map((a) => a.id).toSet();
    if (this.accountId != null && !selected.contains(this.accountId)) {
      this.accountId = null;
      notice = '草稿或常用账户已失效，请重新选择。';
    }
    if (counterAccountId != null &&
        !selectableAccounts(
          accounts,
          counter: true,
        ).any((a) => a.id == counterAccountId)) {
      counterAccountId = null;
      notice = '转入账户已失效，请重新选择。';
    }
    if (categoryId != null &&
        !selectableCategories(categories).any((c) => c.id == categoryId)) {
      categoryId = null;
      notice = '分类已失效或与类型不符，请重新选择。';
    }
    final liveTags = tags
        .where((tag) => !tag.metadata.isDeleted)
        .map((tag) => tag.id)
        .toSet();
    final missingTags = tagIds.where((id) => !liveTags.contains(id)).toList();
    if (missingTags.isNotEmpty) {
      tagIds.removeAll(missingTags);
      notice = '部分标签已失效，已从草稿或历史选择中移除。';
    }
  }
  final String id;
  final LogicalTransaction? old;
  final String timezone;
  final AppSettingsRepository settings;
  final TransactionService service;
  final AccountService accountService;
  final List<Tag> tags;
  final Set<String> tagIds;
  final List<PendingAttachment> pendingAttachments = [];
  AppSetting? _draft;
  Future<void> _pending = Future.value();
  CreateTransaction? _fixed;
  bool _disposed = false;
  bool busy = false, dirty = false, done = false, uncertain = false;
  Object? error, draftError;
  String? notice;
  late TransactionKind kind;
  String? accountId, counterAccountId, categoryId;
  late String amount, counterAmount, note;
  late int occurredAt;
  late bool hideAmount;
  bool get opening => old?.details.kind == TransactionKind.opening;
  bool get locked => busy || uncertain || done;
  bool get needsLeaveConfirmation =>
      !done && (dirty || _draft != null || pendingAttachments.isNotEmpty);
  String get draftKey => 'draft.transaction.$id';
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  List<Account> selectableAccounts(List<Account> rows, {bool counter = false}) {
    bool effectivelyHidden(Account account) {
      if (account.details.isHidden) return true;
      final parentId = account.parentId;
      if (parentId == null) return false;
      return rows
              .where((candidate) => candidate.id == parentId)
              .firstOrNull
              ?.details
              .isHidden ==
          true;
    }

    return rows
        .where(
          (a) =>
              a.kind == 'leaf' &&
              !a.metadata.isDeleted &&
              (!effectivelyHidden(a) ||
                  (old?.details.accountIds.contains(a.id) == true &&
                      a.id == (counter ? counterAccountId : accountId))),
        )
        .toList();
  }

  List<Category> selectableCategories(List<Category> rows) => rows.where((c) {
    final p = rows.where((p) => p.id == c.details.parentId).firstOrNull;
    return !c.metadata.isDeleted &&
        c.details.level == 2 &&
        c.details.kind.name == kind.name &&
        p != null &&
        !p.metadata.isDeleted &&
        ((!c.details.isHidden && !p.details.isHidden) ||
            (old?.details.categoryId == c.id && categoryId == c.id));
  }).toList();
  List<Tag> selectableTags(List<Tag> rows) => rows
      .where(
        (tag) =>
            !tag.metadata.isDeleted &&
            (!tag.details.isHidden || tagIds.contains(tag.id)),
      )
      .toList();

  bool addPendingAttachments(Iterable<PendingAttachment> uploads) {
    if (old != null || locked) return false;
    final next = [...pendingAttachments];
    for (final upload in uploads) {
      if (next.length >= maxLiveAttachmentsPerTransaction) {
        error = const ValidationFailure(
          '单笔交易最多保存 10 张图片附件。',
          field: 'attachment',
        );
        _notify();
        return false;
      }
      if (next.any((existing) => existing.sha256 == upload.sha256)) {
        error = const ValidationFailure(
          '同一笔交易中不能重复添加相同图片。',
          field: 'attachment',
        );
        _notify();
        return false;
      }
      next.add(upload);
    }
    pendingAttachments
      ..clear()
      ..addAll(next);
    dirty = true;
    error = null;
    _fixed = null;
    _notify();
    return true;
  }

  void movePendingAttachment(int from, int to) {
    if (locked || from == to || from < 0 || to < 0) return;
    if (from >= pendingAttachments.length || to >= pendingAttachments.length) {
      return;
    }
    final item = pendingAttachments.removeAt(from);
    pendingAttachments.insert(to, item);
    dirty = true;
    error = null;
    _fixed = null;
    _notify();
  }

  void removePendingAttachment(String sha256) {
    if (locked) return;
    final before = pendingAttachments.length;
    pendingAttachments.removeWhere((upload) => upload.sha256 == sha256);
    if (pendingAttachments.length == before) return;
    dirty = true;
    error = null;
    _fixed = null;
    _notify();
  }

  void change(void Function() action, List<Account> accounts) {
    if (locked) return;
    action();
    dirty = true;
    error = null;
    _fixed = null;
    if (old == null) {
      final snapshot = _draftValue(accounts);
      _pending = _pending.then((_) async {
        if (done) return;
        try {
          _unwrap(
            await settings.set(
              draftKey,
              snapshot,
              expectedRevision: _draft == null
                  ? null
                  : Revision(_draft!.metadata.revision),
            ),
          );
          _draft = await settings.get(draftKey);
          draftError = null;
        } catch (e) {
          draftError = e;
        }
        _notify();
      });
    }
    _notify();
  }

  Map<String, Object?> _draftValue(List<Account> accounts) {
    String? currency(String? id) =>
        accounts.where((a) => a.id == id).firstOrNull?.details.currencyCode;
    return {
      'kind': kind.name,
      'accountId': accountId,
      'counterAccountId': counterAccountId,
      'categoryId': categoryId,
      'currencyCode': currency(accountId),
      'counterCurrencyCode': currency(counterAccountId),
      'amount': amount,
      'counterAmount': counterAmount,
      'occurredAt': occurredAt,
      'utcOffsetMinutes': LedgerCalendar(timezone).offsetMinutesAt(occurredAt),
      'note': note,
      'hideAmount': hideAmount,
      'tagIds': tagIds.toList()..sort(),
    }..removeWhere((key, value) => value == null);
  }

  Future<void> flush() => _pending;
  Future<bool> leave({required bool keep}) async {
    if (busy || uncertain) return false;
    busy = true;
    _notify();
    await flush();
    try {
      if (keep && draftError != null) throw draftError!;
      if (!keep && _draft != null) {
        _unwrap(
          await settings.delete(draftKey, Revision(_draft!.metadata.revision)),
        );
        _draft = null;
      }
      pendingAttachments.clear();
      return true;
    } catch (e) {
      error = e;
      return false;
    } finally {
      busy = false;
      _notify();
    }
  }

  Future<MutationReceipt?> submit(List<Account> accounts) async {
    if (busy || done) return null;
    busy = true;
    error = null;
    _notify();
    try {
      await flush();
      if (draftError != null) throw draftError!;
      int parse(String value) => _unwrap(const MoneyParser().parse(value));
      final primary = accounts.where((a) => a.id == accountId).firstOrNull;
      if (primary == null) {
        throw const ValidationFailure('请选择有效账户。', field: 'account');
      }
      MutationReceipt receipt;
      if (opening) {
        _unwrap(
          await accountService.updateOpening(
            UpdateOpening(
              accountId: old!.details.accountId,
              expectedRevision: Revision(old!.metadata.revision),
              amountMinor: parse(amount),
              tagIds: tagIds,
            ),
          ),
        );
        receipt = MutationReceipt(
          id,
          old!.metadata.revision + 1,
          MutationStatus.updated,
        );
      } else {
        final counter = accounts
            .where((a) => a.id == counterAccountId)
            .firstOrNull;
        final details = TransactionDetails(
          kind: kind,
          accountId: primary.id,
          currencyCode: primary.details.currencyCode,
          amountMinor: parse(amount),
          counterAccountId: kind == TransactionKind.transfer
              ? counter?.id
              : null,
          counterCurrencyCode: kind == TransactionKind.transfer
              ? counter?.details.currencyCode
              : null,
          counterAmountMinor: kind == TransactionKind.transfer
              ? parse(counterAmount)
              : null,
          categoryId: categoryId,
          occurredAt: occurredAt,
          utcOffsetMinutes: LedgerCalendar(timezone)
              .offsetMinutesAt(occurredAt),
          note: note,
          hideAmount: hideAmount,
          scheduledOccurrenceId: old?.details.scheduledOccurrenceId,
        );
        if (old == null) {
          _fixed ??= CreateTransaction(
            id: id,
            details: details,
            draftId: id,
            tagIds: tagIds,
          );
          receipt = _unwrap(
            await service.create(
              _fixed!,
              attachments: List.unmodifiable(pendingAttachments),
            ),
          );
        } else {
          receipt = _unwrap(
            await service.update(
              id,
              Revision(old!.metadata.revision),
              details,
              tagIds: tagIds,
            ),
          );
        }
        // Preference failure must never turn a committed transaction into failure.
        try {
          final previous = await settings.get('entry.preferences');
          _unwrap(
            await settings.set(
              'entry.preferences',
              {
                'recentKind': kind.name,
                'accountId': accountId,
                'counterAccountId': kind == TransactionKind.transfer
                    ? counterAccountId
                    : null,
                'categoryId': categoryId,
              },
              expectedRevision: previous == null
                  ? null
                  : Revision(previous.metadata.revision),
            ),
          );
        } catch (e) {
          notice = '交易已提交，常用选择未保存：$e';
        }
      }
      done = true;
      uncertain = false;
      dirty = false;
      pendingAttachments.clear();
      return receipt;
    } catch (e) {
      error = e;
      uncertain = old == null && e is StorageFailure && _fixed != null;
      if (!uncertain) _fixed = null;
      return null;
    } finally {
      busy = false;
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    pendingAttachments.clear();
    super.dispose();
  }
}

T _unwrap<T>(Result<T, AppFailure> result) =>
    result.fold(success: (value) => value, failure: (error) => throw error);
