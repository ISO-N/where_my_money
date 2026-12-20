import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/di/providers.dart';
import '../../../domain/entities/attachment.dart';

final transactionAttachmentsProvider = StreamProvider.autoDispose
    .family<List<Attachment>, String>(
      (ref, transactionId) => ref
          .watch(attachmentRepositoryProvider)
          .watchForTransaction(transactionId),
    );

typedef AttachmentThumbnailKey = ({String sha256, int byteLength, int width});

final thumbnailGenerationProvider =
    NotifierProvider.autoDispose<ThumbnailGenerationController, int>(
      ThumbnailGenerationController.new,
    );

class ThumbnailGenerationController extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final attachmentThumbnailProvider = FutureProvider.autoDispose
    .family<Uint8List, AttachmentThumbnailKey>((ref, key) async {
      ref.watch(thumbnailGenerationProvider);
      return ref
          .watch(thumbnailCacheProvider)
          .load(
            sha256: key.sha256,
            expectedByteLength: key.byteLength,
            targetWidth: key.width,
          );
    });

typedef AttachmentOriginalKey = ({String sha256, int byteLength});

final attachmentOriginalProvider = FutureProvider.autoDispose
    .family<Uint8List, AttachmentOriginalKey>((ref, key) async {
      final bytes = await ref
          .watch(attachmentBlobStoreProvider)
          .readVerified(key.sha256, expectedLength: key.byteLength);
      return Uint8List.fromList(bytes);
    });
