import 'dart:typed_data';

import '../entities/storage_usage.dart';

abstract interface class ThumbnailCache {
  Future<Uint8List> load({
    required String sha256,
    required int expectedByteLength,
    required int targetWidth,
  });

  Future<ThumbnailCacheUsage> usage();
  Future<ThumbnailCacheUsage> clear();
}
