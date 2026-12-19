import 'package:crypto/crypto.dart' as crypto;

import '../../core/errors/app_failure.dart';
import '../../core/errors/result.dart';
import '../../core/ids/uuid_v7_generator.dart';
import '../entities/attachment.dart';
import '../ports/attachment_blob_store.dart';
import '../ports/id_generator.dart';
import '../ports/ledger_unit_of_work.dart';
import '../value_objects/attachment_image.dart';
import '../value_objects/ledger_validation.dart';
import '../value_objects/revision.dart';
import 'ledger_result.dart';

final class AttachmentService {
  AttachmentService(this.unitOfWork, {required this.ids, required this.blobs});

  final LedgerUnitOfWork unitOfWork;
  final IdGenerator ids;
  final AttachmentBlobStore blobs;

  Future<Result<Attachment, LedgerFailure>> add({
    required String transactionId,
    required String originalName,
    required List<int> bytes,
    int sortOrder = 0,
  }) => ledgerResult(() async {
    UuidV7.parse(transactionId);
    final image = parseAttachmentImage(bytes);
    validateAttachmentNameForImage(originalName, image);
    if (bytes.isEmpty) {
      throw const ValidationFailure(
        'Attachment content cannot be empty.',
        field: 'attachment',
      );
    }
    final sha256 = crypto.sha256.convert(bytes).toString();
    return unitOfWork.run((tx) async {
      final transaction = await tx.transaction(transactionId);
      if (transaction == null) {
        throw const ReferenceNotFound(
          'Transaction for attachment was not found.',
          field: 'transaction_id',
        );
      }
      if (transaction.metadata.isDeleted) {
        throw const ReferenceDeleted(
          'Cannot attach an image to a deleted transaction.',
          field: 'transaction_id',
        );
      }
      final existing = await tx.attachments(transactionId: transactionId);
      if (existing.any((attachment) => attachment.sha256 == sha256)) {
        throw const ValidationFailure(
          'This image is already attached to the transaction.',
          field: 'attachment',
        );
      }
      final stored = await blobs.store(bytes);
      if (stored.sha256 != sha256 || stored.byteLength != bytes.length) {
        throw const IntegrityFailure(
          'Attachment blob storage returned inconsistent metadata.',
        );
      }
      final id = ids.generate().value;
      final stamp = tx.prepareMutation(const []);
      final attachment = Attachment(
        metadata: RowMetadata(
          id: id,
          createdAt: stamp.timeMs,
          updatedAt: stamp.timeMs,
          revision: 1,
        ),
        transactionId: transactionId,
        originalName: originalName,
        mediaType: image.mediaType,
        byteLength: bytes.length,
        sha256: sha256,
        widthPx: image.widthPx,
        heightPx: image.heightPx,
        sortOrder: sortOrder,
      );
      await tx.insertAttachment(attachment, stamp);
      return attachment;
    });
  });

  Future<Result<void, LedgerFailure>> delete(String id, Revision expected) =>
      ledgerResult(
        () => unitOfWork.run((tx) async {
          UuidV7.parse(id);
          final attachment = await tx.attachment(id);
          if (attachment == null) {
            throw const ReferenceNotFound(
              'Attachment was not found.',
              field: 'attachment',
            );
          }
          if (attachment.metadata.isDeleted) {
            throw const ReferenceDeleted(
              'Attachment is already deleted.',
              field: 'attachment',
            );
          }
          requireRevision(attachment.metadata, expected);
          await tx.deleteAttachment(
            attachment,
            expected,
            tx.prepareMutation([attachment.metadata]),
          );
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
              'Attachment blob is still retained by another reference.',
              field: 'attachment',
            );
          }
          final stamp = tx.prepareMutation([attachment.metadata]);
          await tx.markAttachmentPurged(attachment, expected, stamp);
          tx.afterCommit(() => blobs.delete(attachment.sha256));
        }),
      );

  Future<Result<AttachmentGarbageCollection, LedgerFailure>> collectGarbage() =>
      ledgerResult(
        () => unitOfWork.run((tx) async {
          final rows = await tx.attachments(includeDeleted: true);
          final physical = (await blobs.listHashes()).toSet();
          final byHash = <String, List<Attachment>>{};
          for (final row in rows) {
            byHash.putIfAbsent(row.sha256, () => []).add(row);
          }
          final purgedIds = <String>[];
          final removedHashes = <String>[];
          for (final entry in byHash.entries) {
            final group = entry.value;
            if (group.any((row) => !row.metadata.isDeleted)) {
              physical.remove(entry.key);
              continue;
            }
            final unpurged = group.where((row) => !row.isPurged).toList()
              ..sort((left, right) => left.id.compareTo(right.id));
            if (unpurged.isNotEmpty) {
              final stamp = tx.prepareMutation(
                unpurged.map((row) => row.metadata),
              );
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
              removedHashes.add(entry.key);
              final hash = entry.key;
              tx.afterCommit(() => blobs.delete(hash));
            }
          }
          for (final orphan in physical.toList()..sort()) {
            removedHashes.add(orphan);
            tx.afterCommit(() => blobs.delete(orphan));
          }
          removedHashes.sort();
          return AttachmentGarbageCollection(
            purgedAttachmentIds: List.unmodifiable(purgedIds),
            removedBlobHashes: List.unmodifiable(removedHashes),
          );
        }),
      );

  Future<AttachmentAuditReport> audit() => unitOfWork.run((tx) async {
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
  });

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
