import '../../core/errors/app_failure.dart';

final _sha256Pattern = RegExp(r'^[0-9a-f]{64}$');

void validateAttachmentSha256(String value) {
  if (!_sha256Pattern.hasMatch(value)) {
    throw const ValidationFailure(
      'Attachment SHA-256 must be 64 lowercase hexadecimal characters.',
      field: 'sha256',
    );
  }
}

String attachmentBlobRelativePath(String sha256) {
  validateAttachmentSha256(sha256);
  return 'attachments/sha256/${sha256.substring(0, 2)}/$sha256.bin';
}
