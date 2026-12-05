import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:image_picker/image_picker.dart';

/// Where a user selected a file from.
enum MediaPickSource {
  /// The Android photo picker.
  gallery,

  /// The system file picker (SAF), also used for imported icon files.
  files,
}

/// One file the user selected.
///
/// The path is a readable copy owned by the picking plugin (usually in the
/// application cache). The media store copies it into the private media root
/// before the source can change or disappear, so this path is never stored.
class PickedMediaFile {
  const PickedMediaFile({
    required this.path,
    required this.name,
    required this.byteSize,
  });

  final String path;
  final String name;

  /// Size reported by the picker, or 0 when it did not report one.
  final int byteSize;
}

/// Result of a picker request, including the cancelled and recovered states.
class MediaPickResult {
  const MediaPickResult({this.files = const <PickedMediaFile>[], this.error});

  const MediaPickResult.cancelled() : this();

  final List<PickedMediaFile> files;

  /// Reason the picker or the selected content could not be used.
  final String? error;

  bool get isEmpty => files.isEmpty;
}

/// Photo and file selection with Android process-death recovery.
abstract interface class MediaPicker {
  /// Picks images from the gallery. Cancelling yields an empty result.
  Future<MediaPickResult> pickImages({int limit = kMaxPickedImages});

  /// Picks one local file with one of [extensions].
  Future<MediaPickResult> pickFile({
    required List<String> extensions,
    required MediaPickSource source,
  });

  /// Photos selected before Android destroyed the activity, if any.
  ///
  /// Only the Android photo picker can hand a result back after process death;
  /// every other source simply returns an empty list.
  Future<List<PickedMediaFile>> recoverLostImages();
}

/// Maximum images requested from the photo picker in one go.
const int kMaxPickedImages = 10;

/// Opens the platform file picker for [extensions].
///
/// Kept as a callback so tests can supply a fake without a running platform
/// channel.
typedef PlatformFilePickCallback =
    Future<List<PlatformFile>> Function(List<String> extensions);

/// [MediaPicker] backed by `image_picker` and `file_picker`.
class PlatformMediaPicker implements MediaPicker {
  PlatformMediaPicker({
    ImagePicker? imagePicker,
    PlatformFilePickCallback? filePicker,
  }) : _imagePicker = imagePicker ?? ImagePicker(),
       _filePicker = filePicker ?? _pickPlatformFiles;

  final ImagePicker _imagePicker;
  final PlatformFilePickCallback _filePicker;

  static Future<List<PlatformFile>> _pickPlatformFiles(
    List<String> extensions,
  ) {
    return FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: extensions,
    );
  }

  @override
  Future<MediaPickResult> pickImages({int limit = kMaxPickedImages}) async {
    try {
      final images = await _imagePicker.pickMultiImage(
        limit: limit,
        requestFullMetadata: false,
      );
      return MediaPickResult(
        files: <PickedMediaFile>[
          for (final image in images) await _fromXFile(image),
        ],
      );
    } on Object catch (error) {
      return MediaPickResult(error: _describePickerFailure(error));
    }
  }

  @override
  Future<MediaPickResult> pickFile({
    required List<String> extensions,
    required MediaPickSource source,
  }) async {
    if (source == MediaPickSource.gallery && _isGalleryExtension(extensions)) {
      return pickImages(limit: 1);
    }
    try {
      final files = await _filePicker(extensions);
      final file = files.singleOrNull;
      if (file == null) {
        return const MediaPickResult.cancelled();
      }
      final path = file.path;
      if (path == null || path.isEmpty) {
        return const MediaPickResult(error: '无法读取所选文件，请重新选择');
      }
      return MediaPickResult(
        files: <PickedMediaFile>[
          PickedMediaFile(
            path: path,
            name: file.name,
            byteSize: await _safeLength(file),
          ),
        ],
      );
    } on Object catch (error) {
      return MediaPickResult(error: _describePickerFailure(error));
    }
  }

  @override
  Future<List<PickedMediaFile>> recoverLostImages() async {
    if (!Platform.isAndroid) {
      return const <PickedMediaFile>[];
    }
    try {
      // The Android photo picker can hand its result to a restarted process.
      final response = await _imagePicker.retrieveLostData();
      if (response.isEmpty) {
        return const <PickedMediaFile>[];
      }
      final files = response.files;
      if (files == null || files.isEmpty) {
        return const <PickedMediaFile>[];
      }
      return <PickedMediaFile>[for (final file in files) await _fromXFile(file)];
    } on Object {
      // A lost result that cannot be read is simply not recovered; the user
      // keeps the saved form and can pick the image again.
      return const <PickedMediaFile>[];
    }
  }

  static bool _isGalleryExtension(List<String> extensions) {
    if (extensions.isEmpty) {
      return true;
    }
    const gallery = <String>{'png', 'jpg', 'jpeg', 'webp'};
    return extensions.every(gallery.contains);
  }

  static Future<int> _safeLength(PlatformFile file) async {
    try {
      return await file.length() ?? 0;
    } on Object {
      return 0;
    }
  }

  static Future<PickedMediaFile> _fromXFile(XFile file) async {
    var size = 0;
    try {
      size = await file.length();
    } on Object {
      size = 0;
    }
    return PickedMediaFile(path: file.path, name: file.name, byteSize: size);
  }

  static String _describePickerFailure(Object error) {
    if (error is PlatformException) {
      return '无法打开系统选择器：${error.message ?? error.code}';
    }
    return '无法打开系统选择器，请重试';
  }
}

/// Test double and non-Android fallback that never selects anything.
class DisabledMediaPicker implements MediaPicker {
  const DisabledMediaPicker();

  @override
  Future<MediaPickResult> pickImages({int limit = kMaxPickedImages}) async =>
      MediaPickResult(error: '当前平台不支持选择图片');

  @override
  Future<MediaPickResult> pickFile({
    required List<String> extensions,
    required MediaPickSource source,
  }) async => MediaPickResult(error: '当前平台不支持选择文件');

  @override
  Future<List<PickedMediaFile>> recoverLostImages() async =>
      const <PickedMediaFile>[];
}
