import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;

import '../../core/errors/app_failure.dart';
import 'attachment_image.dart';
import 'attachment_limits.dart';

final class PendingAttachment {
  PendingAttachment._({
    required this.originalName,
    required this.bytes,
    required this.mediaType,
    required this.widthPx,
    required this.heightPx,
    required this.sha256,
  });

  factory PendingAttachment.fromBytes({
    required String originalName,
    required List<int> bytes,
  }) {
    if (bytes.isEmpty) {
      throw const ValidationFailure('图片文件不能为空。', field: 'attachment');
    }
    if (bytes.length > maxAttachmentBytes) {
      throw const ValidationFailure('单张图片不能超过 15 MiB。', field: 'attachment');
    }
    final AttachmentImageInfo image;
    try {
      image = parseAttachmentImage(bytes);
    } on AppFailure {
      throw const ValidationFailure(
        '图片文件已损坏或不是受支持的 PNG、JPEG 或 WebP 格式。',
        field: 'attachment',
      );
    }
    try {
      validateAttachmentNameForImage(originalName, image);
    } on AppFailure {
      throw const ValidationFailure(
        '图片文件名或扩展名与实际格式不一致，请使用 .png、.jpg/.jpeg 或 .webp。',
        field: 'attachment',
      );
    }
    final copy = Uint8List.fromList(bytes);
    return PendingAttachment._(
      originalName: originalName,
      bytes: copy,
      mediaType: image.mediaType,
      widthPx: image.widthPx,
      heightPx: image.heightPx,
      sha256: crypto.sha256.convert(copy).toString(),
    );
  }

  final String originalName;
  final Uint8List bytes;
  final String mediaType;
  final int widthPx;
  final int heightPx;
  final String sha256;
}

void validatePendingAttachmentBatch(List<PendingAttachment> attachments) {
  if (attachments.length > maxLiveAttachmentsPerTransaction) {
    throw const ValidationFailure('单笔交易最多保存 10 张图片附件。', field: 'attachment');
  }
  final hashes = <String>{};
  for (final attachment in attachments) {
    if (!hashes.add(attachment.sha256)) {
      throw const ValidationFailure('同一笔交易中不能重复添加相同图片。', field: 'attachment');
    }
  }
}
