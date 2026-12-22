import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../../core/errors/app_failure.dart';
import '../../domain/ports/external_picker_guard.dart';
import '../../domain/ports/platform_media_adapter.dart';
import '../../domain/value_objects/attachment_image.dart';
import '../backup/private_file_io.dart';

final class AndroidPlatformMediaAdapter implements PlatformMediaAdapter {
  AndroidPlatformMediaAdapter({
    this.channel = const MethodChannel('where_my_money/platform_files'),
    PrivateTempDirectoryFactory? createTempDirectory,
    this.externalPickerGuard,
  }) : _createTempDirectory = createTempDirectory ?? createPrivateTempDirectory;

  final MethodChannel channel;
  final PrivateTempDirectoryFactory _createTempDirectory;
  final ExternalPickerGuard? externalPickerGuard;

  @override
  Future<List<PickedMedia>> pickImages({
    required int maxBytes,
    int maxCount = 10,
  }) async {
    if (maxBytes < 1) {
      throw const PlatformMediaFailure(
        PlatformMediaFailureKind.storageIo,
        'The maximum image size must be positive.',
      );
    }
    if (maxCount < 1) {
      throw const PlatformMediaFailure(
        PlatformMediaFailureKind.tooMany,
        'The maximum image count must be positive.',
      );
    }
    Directory? working;
    try {
      final directory = await _createTempDirectory();
      working = directory;
      final response = await _guardExternalPicker(
        () => channel.invokeMapMethod<String, Object?>('pickImages', {
          'tempDirPath': directory.path,
          'maxBytes': maxBytes,
          'maxCount': maxCount,
          'mimeTypes': const [pngMediaType, jpegMediaType, webpMediaType],
        }),
      );
      if (response?['status'] == 'cancelled') return const [];
      if (response?['status'] != 'completed') {
        throw const PlatformMediaFailure(
          PlatformMediaFailureKind.storageIo,
          'The system image picker returned an unknown result.',
        );
      }
      final rawFiles = response?['files'];
      if (rawFiles is! List<Object?>) {
        throw const PlatformMediaFailure(
          PlatformMediaFailureKind.storageIo,
          'The system image picker returned invalid file metadata.',
        );
      }
      if (rawFiles.length > maxCount) {
        throw const PlatformMediaFailure(
          PlatformMediaFailureKind.tooMany,
          'Too many images were selected.',
        );
      }
      final root = p.canonicalize(directory.path);
      final items = <PickedMedia>[];
      for (final raw in rawFiles) {
        if (raw is! Map) {
          throw const PlatformMediaFailure(
            PlatformMediaFailureKind.storageIo,
            'The selected image metadata is invalid.',
          );
        }
        final path = raw['path'];
        final rawName = raw['displayName'];
        if (path is! String || path.isEmpty) {
          throw const PlatformMediaFailure(
            PlatformMediaFailureKind.storageIo,
            'The selected image path is missing.',
          );
        }
        final candidate = p.canonicalize(path);
        if (!p.isWithin(root, candidate)) {
          throw const PlatformMediaFailure(
            PlatformMediaFailureKind.storageIo,
            'The selected image escaped the private temporary directory.',
          );
        }
        final file = File(candidate);
        if (!await file.exists() ||
            await FileSystemEntity.isDirectory(candidate)) {
          throw const PlatformMediaFailure(
            PlatformMediaFailureKind.storageIo,
            'The selected image was not copied to private storage.',
          );
        }
        final length = await file.length();
        if (length > maxBytes) {
          throw const PlatformMediaFailure(
            PlatformMediaFailureKind.tooLarge,
            'The selected image exceeds the size limit.',
          );
        }
        final bytes = Uint8List.fromList(await file.readAsBytes());
        final displayName = rawName is String && rawName.trim().isNotEmpty
            ? rawName.trim()
            : p.basename(candidate);
        items.add(
          PickedMedia(
            displayName: _ensureImageExtension(displayName, bytes),
            bytes: bytes,
          ),
        );
      }
      return List.unmodifiable(items);
    } on PlatformMediaFailure {
      rethrow;
    } on MissingPluginException catch (error) {
      throw PlatformMediaFailure(
        PlatformMediaFailureKind.unavailable,
        'The Android image picker is unavailable.',
        cause: error,
      );
    } on PlatformException catch (error) {
      throw _mapPlatformException(error);
    } on FileSystemException catch (error) {
      throw PlatformMediaFailure(
        PlatformMediaFailureKind.storageIo,
        'Private temporary storage is unavailable.',
        cause: error,
      );
    } finally {
      if (working != null) await deleteTemporaryDirectory(working);
    }
  }

  @override
  Future<PickedMedia?> captureImage({required int maxBytes}) async {
    if (maxBytes < 1) {
      throw const PlatformMediaFailure(
        PlatformMediaFailureKind.storageIo,
        'The maximum image size must be positive.',
      );
    }
    Directory? working;
    try {
      working = await _createTempDirectory();
      final target = File(p.join(working.path, 'camera.jpg'));
      final response = await _guardExternalPicker(
        () => channel.invokeMapMethod<String, Object?>('captureImage', {
          'targetPath': target.path,
          'maxBytes': maxBytes,
        }),
      );
      if (response?['status'] == 'cancelled') return null;
      if (response?['status'] != 'completed') {
        throw const PlatformMediaFailure(
          PlatformMediaFailureKind.storageIo,
          'The camera returned an unknown result.',
        );
      }
      final rawPath = response?['path'];
      final path = rawPath is String && rawPath.isNotEmpty
          ? rawPath
          : target.path;
      final root = p.canonicalize(working.path);
      final candidate = p.canonicalize(path);
      if (!p.isWithin(root, candidate)) {
        throw const PlatformMediaFailure(
          PlatformMediaFailureKind.storageIo,
          'The captured image escaped the private temporary directory.',
        );
      }
      final file = File(candidate);
      if (!await file.exists() ||
          await FileSystemEntity.isDirectory(candidate)) {
        throw const PlatformMediaFailure(
          PlatformMediaFailureKind.storageIo,
          'The camera did not create a private image file.',
        );
      }
      if (await file.length() > maxBytes) {
        throw const PlatformMediaFailure(
          PlatformMediaFailureKind.tooLarge,
          'The captured image exceeds the size limit.',
        );
      }
      final bytes = Uint8List.fromList(await file.readAsBytes());
      final rawName = response?['displayName'];
      final displayName = rawName is String && rawName.trim().isNotEmpty
          ? rawName.trim()
          : 'camera-${DateTime.now().millisecondsSinceEpoch}';
      return PickedMedia(
        displayName: _ensureImageExtension(displayName, bytes),
        bytes: bytes,
      );
    } on PlatformMediaFailure {
      rethrow;
    } on MissingPluginException catch (error) {
      throw PlatformMediaFailure(
        PlatformMediaFailureKind.unavailable,
        'The Android camera is unavailable.',
        cause: error,
      );
    } on PlatformException catch (error) {
      throw _mapPlatformException(error);
    } on FileSystemException catch (error) {
      throw PlatformMediaFailure(
        PlatformMediaFailureKind.storageIo,
        'Private temporary storage is unavailable.',
        cause: error,
      );
    } finally {
      if (working != null) await deleteTemporaryDirectory(working);
    }
  }

  String _ensureImageExtension(String name, List<int> bytes) {
    if (p.extension(name).isNotEmpty) return name;
    try {
      final info = parseAttachmentImage(bytes);
      final extension = switch (info.mediaType) {
        pngMediaType => '.png',
        jpegMediaType => '.jpg',
        webpMediaType => '.webp',
        _ => '',
      };
      return extension.isEmpty ? name : '$name$extension';
    } on AppFailure {
      return name;
    }
  }

  Future<T> _guardExternalPicker<T>(Future<T> Function() action) async {
    final guard = externalPickerGuard;
    guard?.beginExternalPicker();
    try {
      return await action();
    } finally {
      guard?.endExternalPicker();
    }
  }

  PlatformMediaFailure _mapPlatformException(PlatformException error) {
    final message = error.message ?? 'The system image operation failed.';
    return switch (error.code) {
      'permission_denied' => PlatformMediaFailure(
        PlatformMediaFailureKind.permissionDenied,
        message,
        cause: error,
      ),
      'too_large' => PlatformMediaFailure(
        PlatformMediaFailureKind.tooLarge,
        message,
        cause: error,
      ),
      'too_many' => PlatformMediaFailure(
        PlatformMediaFailureKind.tooMany,
        message,
        cause: error,
      ),
      'unsupported_format' => PlatformMediaFailure(
        PlatformMediaFailureKind.unsupportedFormat,
        message,
        cause: error,
      ),
      'unavailable' => PlatformMediaFailure(
        PlatformMediaFailureKind.unavailable,
        message,
        cause: error,
      ),
      _ => PlatformMediaFailure(
        PlatformMediaFailureKind.storageIo,
        message,
        cause: error,
      ),
    };
  }
}
