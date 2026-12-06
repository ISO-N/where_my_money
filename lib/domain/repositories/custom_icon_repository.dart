import '../../data/platform/media_picker.dart';

/// One imported icon shared by account groups, accounts and categories.
///
/// The bytes live in the private media root; only the relative path is stored,
/// so an icon keeps rendering after the imported file is moved or deleted.
class CustomIcon {
  const CustomIcon({
    required this.id,
    required this.name,
    required this.relativePath,
    required this.mimeType,
    required this.createdAtMs,
  });

  final int id;
  final String name;
  final String relativePath;
  final String mimeType;
  final int createdAtMs;

  bool get isSvg => mimeType == 'image/svg+xml';
}

/// Import, listing and deletion of the shared local icon library.
abstract interface class CustomIconRepository {
  /// Every imported icon, oldest first.
  Future<List<CustomIcon>> loadIcons();

  /// One icon, or null after it was deleted.
  Future<CustomIcon?> find(int id);

  /// Copies [file] into the private icon directory and registers it.
  ///
  /// A file that cannot be copied, is not a PNG/SVG or is not a self contained
  /// SVG fails with a file level error and nothing is stored.
  Future<CustomIcon> importIcon({
    required String name,
    required PickedMediaFile file,
  });

  /// Owners that still use [id]; empty when it can be deleted.
  Future<List<String>> usages(int id);

  /// Deletes the records and the private copy of one unreferenced icon.
  Future<void> deleteIcon(int id);
}
