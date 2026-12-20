import 'dart:typed_data';

enum PlatformMediaFailureKind {
  permissionDenied,
  storageIo,
  unavailable,
  tooLarge,
  tooMany,
  unsupportedFormat,
}

final class PlatformMediaFailure implements Exception {
  const PlatformMediaFailure(this.kind, this.message, {this.cause});

  final PlatformMediaFailureKind kind;
  final String message;
  final Object? cause;

  @override
  String toString() => 'PlatformMediaFailure($kind): $message';
}

final class PickedMedia {
  PickedMedia({required this.displayName, required this.bytes});

  final String displayName;
  final Uint8List bytes;
}

abstract interface class PlatformMediaAdapter {
  Future<List<PickedMedia>> pickImages({
    required int maxBytes,
    int maxCount = 10,
  });

  Future<PickedMedia?> captureImage({required int maxBytes});
}
