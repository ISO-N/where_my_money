import '../services/media_rules.dart';

/// A registered private file copy.
class MediaFile {
  const MediaFile({
    required this.id,
    required this.relativePath,
    required this.mimeType,
    required this.byteSize,
    required this.createdAtMs,
  });

  final int id;

  /// Path relative to the private media root; never an absolute path and never
  /// the original picker path.
  final String relativePath;
  final String mimeType;
  final int byteSize;
  final int createdAtMs;

  bool get isSvg => mimeType == MediaFormat.svg.mimeType;
}

/// A complete, validated copy waiting in the media root's staging directory.
///
/// [relativePath] is already reserved, but the file only becomes readable at
/// that path after [MediaFileStore.publish]. Until then every reference to it
/// is process local, so an abandoned staging file is a safe orphan.
class PreparedMediaFile {
  const PreparedMediaFile({
    required this.kind,
    required this.sourceName,
    required this.temporaryPath,
    required this.relativePath,
    required this.mimeType,
    required this.byteSize,
    required this.format,
  });

  final MediaKind kind;

  /// Name the user selected, used only for error messages.
  final String sourceName;

  /// Absolute path of the fully copied and flushed staging file.
  final String temporaryPath;

  /// Reserved path relative to the media root after publication.
  final String relativePath;
  final String mimeType;
  final int byteSize;
  final MediaFormat format;
}

/// A file that has been published into the immutable media tree.
class PublishedMediaFile {
  const PublishedMediaFile({
    required this.relativePath,
    required this.mimeType,
    required this.byteSize,
  });

  final String relativePath;
  final String mimeType;
  final int byteSize;
}

/// A file found below the media root, used by cleanup.
class StoredMediaFile {
  const StoredMediaFile({
    required this.relativePath,
    required this.byteSize,
    required this.isTemporary,
  });

  final String relativePath;
  final int byteSize;

  /// True for files still in the staging directory.
  final bool isTemporary;
}

/// A file level failure the user must be able to locate and retry.
class MediaFailure implements Exception {
  const MediaFailure(this.message, {this.fileName, this.cause});

  final String message;

  /// Selected file the failure belongs to, null when it concerns the storage.
  final String? fileName;
  final Object? cause;

  @override
  String toString() => 'MediaFailure: $message';
}
