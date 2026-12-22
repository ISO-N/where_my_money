import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../../domain/ports/external_picker_guard.dart';
import 'private_file_io.dart';

enum PlatformFileFailureKind {
  permissionDenied,
  storageIo,
  unavailable,
  tooLarge,
}

final class PlatformFileFailure implements Exception {
  const PlatformFileFailure(this.kind, this.message, {this.cause});

  final PlatformFileFailureKind kind;
  final String message;
  final Object? cause;

  @override
  String toString() => 'PlatformFileFailure($kind): $message';
}

enum PlatformFileDeliveryStatus { completed, cancelled }

final class PlatformFileDeliveryResult {
  const PlatformFileDeliveryResult(this.status);

  const PlatformFileDeliveryResult.completed()
    : status = PlatformFileDeliveryStatus.completed;

  const PlatformFileDeliveryResult.cancelled()
    : status = PlatformFileDeliveryStatus.cancelled;

  final PlatformFileDeliveryStatus status;

  bool get isCompleted => status == PlatformFileDeliveryStatus.completed;
  bool get isCancelled => status == PlatformFileDeliveryStatus.cancelled;
}

sealed class PlatformFilePickResult {
  const PlatformFilePickResult();
}

final class PlatformFilePickCancelled extends PlatformFilePickResult {
  const PlatformFilePickCancelled();
}

final class PlatformFilePicked extends PlatformFilePickResult {
  const PlatformFilePicked(this.file);

  final PlatformPickedFile file;
}

final class PlatformPickedFile {
  PlatformPickedFile({
    required this.file,
    required this.displayName,
    required this.cleanup,
  });

  final File file;
  final String displayName;
  final Future<void> Function() cleanup;
  bool _disposed = false;

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await cleanup();
  }
}

abstract interface class PlatformFileAdapter {
  Future<PlatformFileDeliveryResult> saveFile({
    required File source,
    required String suggestedName,
    required String mimeType,
  });

  Future<PlatformFilePickResult> pickFile({
    required String mimeType,
    List<String> acceptedExtensions = const [],
    int? maxBytes,
  });

  Future<PlatformFileDeliveryResult> shareFile({
    required File source,
    required String suggestedName,
    required String mimeType,
    required String subject,
  });
}

final class AndroidSafFileAdapter implements PlatformFileAdapter {
  AndroidSafFileAdapter({
    this.channel = const MethodChannel('where_my_money/platform_files'),
    PrivateTempDirectoryFactory? createTempDirectory,
    this.externalPickerGuard,
  }) : _createTempDirectory = createTempDirectory ?? createPrivateTempDirectory;

  final MethodChannel channel;
  final PrivateTempDirectoryFactory _createTempDirectory;
  final ExternalPickerGuard? externalPickerGuard;

  @override
  Future<PlatformFileDeliveryResult> saveFile({
    required File source,
    required String suggestedName,
    required String mimeType,
  }) async {
    await _requireSource(source);
    try {
      final response = await _guardExternalPicker(
        () => channel.invokeMapMethod<String, Object?>('saveFile', {
          'sourcePath': source.path,
          'suggestedName': suggestedName,
          'mimeType': mimeType,
        }),
      );
      return _deliveryResult(response);
    } catch (error) {
      throw _mapFailure(error);
    }
  }

  @override
  Future<PlatformFilePickResult> pickFile({
    required String mimeType,
    List<String> acceptedExtensions = const [],
    int? maxBytes,
  }) async {
    Directory? directory;
    try {
      final working = await _createTempDirectory();
      directory = working;
      final target = File(p.join(working.path, 'selected.input'));
      final response = await _guardExternalPicker(
        () => channel.invokeMapMethod<String, Object?>('pickFile', {
          'targetPath': target.path,
          'mimeType': mimeType,
          'acceptedExtensions': acceptedExtensions,
          'maxBytes': maxBytes,
        }),
      );
      if (response?['status'] == 'cancelled') {
        await deleteTemporaryDirectory(working);
        directory = null;
        return const PlatformFilePickCancelled();
      }
      if (response?['status'] != 'completed' ||
          !await target.exists() ||
          !await FileSystemEntity.isFile(target.path)) {
        throw const PlatformFileFailure(
          PlatformFileFailureKind.storageIo,
          'The selected file could not be copied to private storage.',
        );
      }
      final displayName = response?['displayName'];
      final owned = working;
      directory = null;
      return PlatformFilePicked(
        PlatformPickedFile(
          file: target,
          displayName: displayName is String && displayName.isNotEmpty
              ? displayName
              : p.basename(target.path),
          cleanup: () => deleteTemporaryDirectory(owned),
        ),
      );
    } catch (error) {
      if (directory != null) {
        await deleteTemporaryDirectory(directory);
      }
      throw _mapFailure(error);
    }
  }

  @override
  Future<PlatformFileDeliveryResult> shareFile({
    required File source,
    required String suggestedName,
    required String mimeType,
    required String subject,
  }) async {
    await _requireSource(source);
    try {
      final response = await _guardExternalPicker(
        () => channel.invokeMapMethod<String, Object?>('shareFile', {
          'sourcePath': source.path,
          'suggestedName': suggestedName,
          'mimeType': mimeType,
          'subject': subject,
        }),
      );
      return _deliveryResult(response);
    } catch (error) {
      throw _mapFailure(error);
    }
  }

  Future<void> _requireSource(File source) async {
    if (!await source.exists() || !await FileSystemEntity.isFile(source.path)) {
      throw const PlatformFileFailure(
        PlatformFileFailureKind.storageIo,
        'The private source file is missing or unreadable.',
      );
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

  PlatformFileDeliveryResult _deliveryResult(Map<String, Object?>? response) =>
      switch (response?['status']) {
        'completed' => const PlatformFileDeliveryResult.completed(),
        'cancelled' => const PlatformFileDeliveryResult.cancelled(),
        _ => throw const PlatformFileFailure(
          PlatformFileFailureKind.storageIo,
          'The platform returned an unknown file operation result.',
        ),
      };

  PlatformFileFailure _mapFailure(Object error) {
    if (error is PlatformFileFailure) return error;
    if (error is MissingPluginException) {
      return PlatformFileFailure(
        PlatformFileFailureKind.unavailable,
        'The Android system file picker is unavailable.',
        cause: error,
      );
    }
    if (error is PlatformException) {
      return switch (error.code) {
        'permission_denied' => PlatformFileFailure(
          PlatformFileFailureKind.permissionDenied,
          error.message ?? 'The user denied file access.',
          cause: error,
        ),
        'too_large' => PlatformFileFailure(
          PlatformFileFailureKind.tooLarge,
          error.message ?? 'The selected file exceeds the size limit.',
          cause: error,
        ),
        'unavailable' => PlatformFileFailure(
          PlatformFileFailureKind.unavailable,
          error.message ?? 'The requested system file action is unavailable.',
          cause: error,
        ),
        _ => PlatformFileFailure(
          PlatformFileFailureKind.storageIo,
          error.message ?? 'The system file operation failed.',
          cause: error,
        ),
      };
    }
    return PlatformFileFailure(
      PlatformFileFailureKind.storageIo,
      'Private storage is unavailable or full.',
      cause: error,
    );
  }
}
