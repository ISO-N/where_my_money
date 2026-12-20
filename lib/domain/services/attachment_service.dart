import '../../core/errors/app_failure.dart';
import '../../core/errors/result.dart';
import '../../core/ids/uuid_v7_generator.dart';
import '../entities/attachment.dart';
import '../entities/storage_usage.dart';
import '../ports/attachment_blob_store.dart';
import '../ports/id_generator.dart';
import '../ports/ledger_unit_of_work.dart';
import '../value_objects/attachment_image.dart';
import '../value_objects/attachment_limits.dart';
import '../value_objects/attachment_upload.dart';
import '../value_objects/ledger_validation.dart';
import '../value_objects/revision.dart';
import 'balance_projection_service.dart';
import 'ledger_result.dart';
import 'transaction_mutation_support.dart';

final class AttachmentService {
  AttachmentService(this.unitOfWork, {required this.ids, required this.blobs});

  final LedgerUnitOfWork unitOfWork;
  final IdGenerator ids;
  final AttachmentBlobStore blobs;

  Future<Result<Attachment, LedgerFailure>> add({
    required String transactionId,
    required String originalName,
    required List<int> bytes,
    int? sortOrder,
  }) async {
    final PendingAttachment pending;
    try {
      pending = PendingAttachment.fromBytes(
        originalName: originalName,
        bytes: bytes,
      );
    } on AppFailure catch (error) {
      return Failure(error);
    } catch (error) {
      return Failure(StorageFailure('图片附件读取失败，请重试。', cause: error));
    }
    final result = await addMany(
      transactionId: transactionId,
      uploads: [pending],
      startSortOrder: sortOrder,
    );
    return switch (result) {
      Success(:final value) => Success(value.single),
      Failure(:final error) => Failure(error),
    };
  }

  Future<Result<List<Attachment>, LedgerFailure>> addMany({
    required String transactionId,
    required List<PendingAttachment> uploads,
    int? startSortOrder,
  }) async {
    final newlyStoredHashes = <String>{};
    final result = await ledgerResult(() async {
      validatePendingAttachmentBatch(uploads);
      if (startSortOrder != null && startSortOrder < 0) {
        throw const ValidationFailure('附件排序序号不能为负数。', field: 'attachment');
      }
      if (uploads.isEmpty) return const <Attachment>[];
      return unitOfWork.run(
        (tx) => _insertPending(
          tx,
          transactionId: transactionId,
          uploads: uploads,
          startSortOrder: startSortOrder,
          newlyStoredHashes: newlyStoredHashes,
        ),
      );
    });
    if (result is Failure<List<Attachment>, LedgerFailure>) {
      await _deleteNewlyStored(newlyStoredHashes);
    }
    return result;
  }

  Future<List<Attachment>> _insertPending(
    LedgerTx tx, {
    required String transactionId,
    required List<PendingAttachment> uploads,
    required int? startSortOrder,
    required Set<String> newlyStoredHashes,
  }) async {
    UuidV7.parse(transactionId);
    final transaction = await tx.transaction(transactionId);
    if (transaction == null) {
      throw const ReferenceNotFound('交易不存在，无法添加图片附件。', field: 'transaction_id');
    }
    if (transaction.metadata.isDeleted) {
      throw const ReferenceDeleted('已删除的交易不能添加图片附件。', field: 'transaction_id');
    }
    final policy = await loadTransactionEditScopePolicy(tx);
    await requireTransactionEditable(
      tx,
      policy,
      transaction.details,
      transactionId: transactionId,
    );
    final existing = await tx.attachments(transactionId: transactionId);
    final existingHashes = {
      for (final attachment in existing) attachment.sha256,
    };
    for (final upload in uploads) {
      if (existingHashes.contains(upload.sha256)) {
        throw const ValidationFailure(
          '同一笔交易中已存在相同图片，请勿重复添加。',
          field: 'attachment',
        );
      }
      final priorRows = await tx.attachmentsBySha256(upload.sha256);
      if (priorRows.any((row) => row.isPurged)) {
        throw const ValidationFailure(
          purgedAttachmentReuseMessage,
          field: 'attachment',
        );
      }
    }
    if (existing.length + uploads.length > maxLiveAttachmentsPerTransaction) {
      throw const ValidationFailure('单笔交易最多保存 10 张图片附件。', field: 'attachment');
    }
    var nextOrder = startSortOrder ?? 0;
    if (startSortOrder == null) {
      for (final attachment in existing) {
        if (attachment.sortOrder >= nextOrder) {
          nextOrder = attachment.sortOrder + 1;
        }
      }
    }
    final stamp = tx.prepareMutation(const []);
    final created = <Attachment>[];
    for (var index = 0; index < uploads.length; index++) {
      final upload = uploads[index];
      final existedBefore = await blobs.contains(upload.sha256);
      final stored = await blobs.store(upload.bytes);
      if (stored.sha256 != upload.sha256 ||
          stored.byteLength != upload.bytes.length) {
        throw const IntegrityFailure('附件文件存储返回的元数据与原图不一致。');
      }
      if (!existedBefore) newlyStoredHashes.add(upload.sha256);
      final attachment = Attachment(
        metadata: RowMetadata(
          id: ids.generate().value,
          createdAt: stamp.timeMs,
          updatedAt: stamp.timeMs,
          revision: 1,
        ),
        transactionId: transactionId,
        originalName: upload.originalName,
        mediaType: upload.mediaType,
        byteLength: upload.bytes.length,
        sha256: upload.sha256,
        widthPx: upload.widthPx,
        heightPx: upload.heightPx,
        sortOrder: nextOrder + index,
      );
      await tx.insertAttachment(attachment, stamp);
      created.add(attachment);
    }
    return List.unmodifiable(created);
  }

  Future<Result<void, LedgerFailure>> reorder({
    required String transactionId,
    required List<String> orderedAttachmentIds,
    Map<String, Revision> expectedRevisions = const {},
  }) => ledgerResult(
    () => unitOfWork.run((tx) async {
      UuidV7.parse(transactionId);
      for (final id in orderedAttachmentIds) {
        UuidV7.parse(id);
      }
      for (final id in expectedRevisions.keys) {
        UuidV7.parse(id);
      }
      final transaction = await tx.transaction(transactionId);
      if (transaction == null) {
        throw const ReferenceNotFound(
          '交易不存在，无法调整图片顺序。',
          field: 'transaction_id',
        );
      }
      if (transaction.metadata.isDeleted) {
        throw const ReferenceDeleted(
          '已删除的交易不能调整图片顺序。',
          field: 'transaction_id',
        );
      }
      final policy = await loadTransactionEditScopePolicy(tx);
      await requireTransactionEditable(
        tx,
        policy,
        transaction.details,
        transactionId: transactionId,
      );
      final existing = await tx.attachments(transactionId: transactionId);
      final byId = {
        for (final attachment in existing) attachment.id: attachment,
      };
      final expectedIds = orderedAttachmentIds.toSet();
      if (expectedIds.length != orderedAttachmentIds.length ||
          expectedIds.length != existing.length ||
          !byId.keys.toSet().containsAll(expectedIds)) {
        throw const ValidationFailure('附件排序列表已过期，请刷新后重试。', field: 'attachment');
      }
      for (final entry in expectedRevisions.entries) {
        final attachment = byId[entry.key];
        if (attachment == null) {
          throw const ValidationFailure(
            '附件排序列表已过期，请刷新后重试。',
            field: 'attachment',
          );
        }
        requireRevision(attachment.metadata, entry.value);
      }
      final changed = <({Attachment attachment, int order})>[];
      for (var index = 0; index < orderedAttachmentIds.length; index++) {
        final attachment = byId[orderedAttachmentIds[index]]!;
        if (attachment.sortOrder != index) {
          changed.add((attachment: attachment, order: index));
        }
      }
      if (changed.isEmpty) return;
      final stamp = tx.prepareMutation(
        changed.map((entry) => entry.attachment.metadata),
      );
      for (final entry in changed) {
        await tx.updateAttachmentSortOrder(
          entry.attachment,
          entry.order,
          Revision(entry.attachment.metadata.revision),
          stamp,
        );
      }
    }),
  );

  Future<Result<void, LedgerFailure>> delete(String id, Revision expected) =>
      deleteMany({id: expected});

  Future<Result<void, LedgerFailure>> deleteMany(
    Map<String, Revision> expectedRevisions,
  ) => ledgerResult(
    () => unitOfWork.run((tx) async {
      if (expectedRevisions.isEmpty) return;
      final policy = await loadTransactionEditScopePolicy(tx);
      final loaded = <Attachment>[];
      final checkedTransactions = <String>{};
      final keys = expectedRevisions.keys.toList()..sort();
      for (final id in keys) {
        UuidV7.parse(id);
        final attachment = await tx.attachment(id);
        if (attachment == null) {
          throw const ReferenceNotFound('图片附件不存在。', field: 'attachment');
        }
        if (attachment.metadata.isDeleted) {
          throw const ReferenceDeleted('图片附件已删除。', field: 'attachment');
        }
        requireRevision(attachment.metadata, expectedRevisions[id]!);
        if (checkedTransactions.add(attachment.transactionId)) {
          final transaction = await tx.transaction(attachment.transactionId);
          if (transaction == null) {
            throw const ReferenceNotFound(
              '图片附件所属交易不存在。',
              field: 'transaction_id',
            );
          }
          if (transaction.metadata.isDeleted) {
            throw const ReferenceDeleted(
              '已删除的交易不能修改图片附件。',
              field: 'transaction_id',
            );
          }
          await requireTransactionEditable(
            tx,
            policy,
            transaction.details,
            transactionId: transaction.id,
          );
        }
        loaded.add(attachment);
      }
      final stamp = tx.prepareMutation(
        loaded.map((attachment) => attachment.metadata),
      );
      for (final attachment in loaded) {
        await tx.deleteAttachment(
          attachment,
          Revision(attachment.metadata.revision),
          stamp,
        );
      }
    }),
  );

  Future<Result<void, LedgerFailure>> purge(String id, Revision expected) =>
      ledgerResult(
        () => unitOfWork.run((tx) async {
          final attachment = await _deletedAttachment(tx, id, expected);
          final siblings = await tx.attachmentsBySha256(attachment.sha256);
          final retainedElsewhere = siblings.any(
            (row) => row.id != attachment.id && !row.isPurged,
          );
          if (retainedElsewhere) {
            throw const ReferenceInUse(
              '该图片仍被其他记录引用，不能清理原图文件。',
              field: 'attachment',
            );
          }
          final stamp = tx.prepareMutation([attachment.metadata]);
          await tx.markAttachmentPurged(attachment, expected, stamp);
          tx.afterCommit(() => blobs.delete(attachment.sha256));
        }),
      );

  Future<Result<AttachmentGarbageCollection, LedgerFailure>> collectGarbage() =>
      ledgerResult(() => unitOfWork.run(_collectGarbageInTransaction));

  Future<Result<AttachmentGcReport, LedgerFailure>> collectGarbageWithAudit() =>
      ledgerResult(() async {
        final collected = await collectGarbage();
        final garbage = collected.fold(
          success: (value) => value,
          failure: (error) => throw error,
        );
        final attachmentAudit = await audit();
        final ledgerAudit = await unitOfWork.run(auditLedger);
        return AttachmentGcReport(
          garbage: garbage,
          attachmentAudit: attachmentAudit,
          ledgerAudit: ledgerAudit,
        );
      });

  Future<AttachmentGarbageCollection> _collectGarbageInTransaction(
    LedgerTx tx,
  ) async {
    final rows = await tx.attachments(includeDeleted: true);
    final physical = (await blobs.listHashes()).toSet();
    final byHash = <String, List<Attachment>>{};
    for (final row in rows) {
      byHash.putIfAbsent(row.sha256, () => []).add(row);
    }
    final purgedIds = <String>[];
    final removedHashes = <String>[];
    var releasedBytes = 0;
    for (final entry in byHash.entries) {
      final group = entry.value;
      if (group.any((row) => !row.metadata.isDeleted)) {
        physical.remove(entry.key);
        continue;
      }
      final unpurged = group.where((row) => !row.isPurged).toList()
        ..sort((left, right) => left.id.compareTo(right.id));
      if (unpurged.isNotEmpty) {
        final stamp = tx.prepareMutation(unpurged.map((row) => row.metadata));
        for (final row in unpurged) {
          await tx.markAttachmentPurged(
            row,
            Revision(row.metadata.revision),
            stamp,
          );
          purgedIds.add(row.id);
        }
      }
      if (physical.remove(entry.key)) {
        releasedBytes +=
            await blobs.byteLength(entry.key) ?? group.first.byteLength;
        removedHashes.add(entry.key);
        final hash = entry.key;
        tx.afterCommit(() => blobs.delete(hash));
      }
    }
    for (final orphan in physical.toList()..sort()) {
      releasedBytes += await blobs.byteLength(orphan) ?? 0;
      removedHashes.add(orphan);
      tx.afterCommit(() => blobs.delete(orphan));
    }
    removedHashes.sort();
    return AttachmentGarbageCollection(
      purgedAttachmentIds: List.unmodifiable(purgedIds),
      removedBlobHashes: List.unmodifiable(removedHashes),
      releasedBytes: releasedBytes,
    );
  }

  Future<AttachmentAuditReport> audit() => unitOfWork.run(_auditInTransaction);

  Future<AttachmentAuditReport> _auditInTransaction(LedgerTx tx) async {
    final rows = await tx.attachments(includeDeleted: true);
    final physical = (await blobs.listHashes()).toSet();
    final byHash = <String, List<Attachment>>{};
    for (final row in rows) {
      byHash.putIfAbsent(row.sha256, () => []).add(row);
    }
    final issues = <AttachmentAuditIssue>[];
    for (final row in rows) {
      try {
        validateAttachmentNameForMediaType(row.originalName, row.mediaType);
      } on AppFailure catch (error) {
        issues.add(
          AttachmentAuditIssue(
            code: 'invalid_attachment_metadata',
            message: error.message,
            attachmentId: row.id,
            sha256: row.sha256,
          ),
        );
      }
    }
    for (final entry in byHash.entries) {
      final group = entry.value;
      final retained = group.any((row) => !row.isPurged);
      if (physical.contains(entry.key)) {
        for (final row in group) {
          if (row.isPurged) {
            issues.add(
              AttachmentAuditIssue(
                code: 'purged_blob_present',
                message: 'A purged attachment still has a blob.',
                attachmentId: row.id,
                sha256: entry.key,
              ),
            );
          }
        }
      }
      if (!retained) {
        continue;
      }
      if (!physical.contains(entry.key)) {
        for (final row in group) {
          if (!row.isPurged) {
            issues.add(
              AttachmentAuditIssue(
                code: 'missing_blob',
                message: 'A retained attachment blob is missing.',
                attachmentId: row.id,
                sha256: entry.key,
              ),
            );
          }
        }
        continue;
      }
      try {
        final bytes = await blobs.readVerified(
          entry.key,
          expectedLength: group.first.byteLength,
        );
        final image = parseAttachmentImage(bytes);
        for (final row in group) {
          if (row.byteLength != bytes.length ||
              row.sha256 != entry.key ||
              row.mediaType != image.mediaType ||
              row.widthPx != image.widthPx ||
              row.heightPx != image.heightPx) {
            issues.add(
              AttachmentAuditIssue(
                code: 'blob_metadata_mismatch',
                message: 'Attachment metadata differs from its blob header.',
                attachmentId: row.id,
                sha256: entry.key,
              ),
            );
          }
        }
      } on AppFailure catch (error) {
        issues.add(
          AttachmentAuditIssue(
            code: 'invalid_blob',
            message: error.message,
            attachmentId: group.first.id,
            sha256: entry.key,
          ),
        );
      }
    }
    for (final hash in physical) {
      if (!byHash.containsKey(hash)) {
        issues.add(
          AttachmentAuditIssue(
            code: 'orphan_blob',
            message: 'An unreferenced attachment blob remains.',
            sha256: hash,
          ),
        );
      }
    }
    return AttachmentAuditReport(issues);
  }

  Future<void> _deleteNewlyStored(Set<String> hashes) async {
    for (final hash in hashes) {
      try {
        await blobs.delete(hash);
      } on Object {
        // Unreferenced blobs remain recoverable through attachment GC.
      }
    }
  }

  Future<Attachment> _deletedAttachment(
    LedgerTx tx,
    String id,
    Revision expected,
  ) async {
    UuidV7.parse(id);
    final attachment = await tx.attachment(id);
    if (attachment == null) {
      throw const ReferenceNotFound(
        'Attachment tombstone was not found.',
        field: 'attachment',
      );
    }
    if (!attachment.metadata.isDeleted) {
      throw const ValidationFailure(
        'Only soft-deleted attachments can be purged.',
        field: 'attachment',
      );
    }
    if (attachment.isPurged || attachment.metadata.revision != expected.value) {
      throw const RevisionConflict(
        'Attachment tombstone changed or was already purged.',
      );
    }
    return attachment;
  }
}
