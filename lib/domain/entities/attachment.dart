import '../value_objects/attachment_blob.dart';
import '../value_objects/revision.dart';

final class Attachment {
  const Attachment({
    required this.metadata,
    required this.transactionId,
    required this.originalName,
    required this.mediaType,
    required this.byteLength,
    required this.sha256,
    required this.widthPx,
    required this.heightPx,
    required this.sortOrder,
    this.purgedAt,
  });

  final RowMetadata metadata;
  final String transactionId;
  final String originalName;
  final String mediaType;
  final int byteLength;
  final String sha256;
  final int widthPx;
  final int heightPx;
  final int sortOrder;
  final int? purgedAt;

  String get id => metadata.id;
  bool get isPurged => purgedAt != null;
  String get blobRelativePath => attachmentBlobRelativePath(sha256);
}

final class AttachmentAuditIssue {
  const AttachmentAuditIssue({
    required this.code,
    required this.message,
    this.attachmentId,
    this.sha256,
  });

  final String code;
  final String message;
  final String? attachmentId;
  final String? sha256;
}

final class AttachmentAuditReport {
  AttachmentAuditReport(Iterable<AttachmentAuditIssue> issues)
    : issues = List.unmodifiable(issues);

  final List<AttachmentAuditIssue> issues;
  bool get isClean => issues.isEmpty;
}

final class AttachmentGarbageCollection {
  const AttachmentGarbageCollection({
    required this.purgedAttachmentIds,
    required this.removedBlobHashes,
    this.releasedBytes = 0,
  });

  final List<String> purgedAttachmentIds;
  final List<String> removedBlobHashes;
  final int releasedBytes;
}
