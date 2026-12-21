final class StoredAttachmentBlob {
  const StoredAttachmentBlob({required this.sha256, required this.byteLength});

  final String sha256;
  final int byteLength;
}

abstract interface class AttachmentBlobStore {
  Future<StoredAttachmentBlob> store(List<int> bytes);
  Future<List<int>> readVerified(String sha256, {int? expectedLength});
  Future<bool> contains(String sha256);
  Future<int?> byteLength(String sha256);
  Future<void> delete(String sha256);
  Future<List<String>> listHashes();
  Future<void> clearAll();
}
