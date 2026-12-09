import 'dart:async';

import 'package:material_ui/material_ui.dart' show VoidCallback;

import '../../../../data/media/media_coordinator.dart';
import '../../../../data/media/media_file_store.dart';
import '../../../../data/platform/media_picker.dart';
import '../../../../domain/models/media_file.dart';
import '../../../../domain/models/transaction_attachment.dart';
import '../../../../domain/services/media_rules.dart';

/// One image of the form: either a saved attachment or an edit session lease.
class FormAttachment {
  FormAttachment.saved(TransactionAttachment attachment)
    : mediaId = attachment.mediaId,
      published = null,
      relativePath = attachment.relativePath,
      mimeType = attachment.mimeType;

  FormAttachment.published(PublishedMediaFile file)
    : mediaId = null,
      published = file,
      relativePath = file.relativePath,
      mimeType = file.mimeType;

  FormAttachment.fromSelection(AttachmentSelection selection)
    : mediaId = selection.mediaId,
      published = selection.published,
      relativePath = selection.relativePath,
      mimeType = selection.mimeType;

  final int? mediaId;
  final PublishedMediaFile? published;
  final String relativePath;
  final String mimeType;

  bool get isNew => published != null;

  bool get isSvg => mimeType == MediaFormat.svg.mimeType;

  AttachmentSelection toSelection() => mediaId != null
      ? AttachmentSelection.existing(
          mediaId!,
          relativePath: relativePath,
          mimeType: mimeType,
        )
      : AttachmentSelection.published(published!);
}

/// Picking, staging, publishing and lease bookkeeping of form images.
///
/// The controller keeps the fields, the draft and the submit flow; this module
/// keeps the media lifecycle, so a media rule can be tested without a form.
/// Its only coupling to the form is [beforePick] (persist the draft before the
/// platform picker may kill the process) and [onChanged] (mark the form dirty).
class AttachmentStaging {
  AttachmentStaging({
    required this.mediaFiles,
    required this.media,
    required this.picker,
    required this.beforePick,
    required this.onChanged,
    required this.onNotify,
    required this.isBlocked,
    required this.canRecoverLostImages,
  });

  final MediaFileStore mediaFiles;
  final MediaCoordinator media;
  final MediaPicker picker;

  /// Runs before the platform picker opens, e.g. to flush the draft.
  final Future<void> Function() beforePick;

  /// Called after a successful change so the owner can reschedule its draft.
  final Future<void> Function() onChanged;

  /// Notifies the owner's listeners.
  final VoidCallback onNotify;

  /// Whether the owner currently refuses media changes (submitting).
  final bool Function() isBlocked;

  /// Whether recovered images belong to this form (batch items do not).
  final bool Function() canRecoverLostImages;

  final List<FormAttachment> _attachments = <FormAttachment>[];
  final List<MediaPublishBatch> _batches = <MediaPublishBatch>[];
  String? _error;
  bool _picking = false;

  List<FormAttachment> get attachments =>
      List<FormAttachment>.unmodifiable(_attachments);

  int get count => _attachments.length;

  bool get canAdd => _attachments.length < kMaxTransactionAttachments;

  String? get error => _error;

  /// Reports a problem found while restoring attachments.
  void reportError(String message) {
    _error = message;
    onNotify();
  }

  bool get isPicking => _picking;

  List<AttachmentSelection> get selections => <AttachmentSelection>[
    for (final attachment in _attachments) attachment.toSelection(),
  ];

  /// Replaces the whole set, e.g. while loading an edited transaction.
  void replaceAll(Iterable<FormAttachment> attachments) {
    _attachments
      ..clear()
      ..addAll(attachments);
  }

  /// Binds the stored attachments of a saved transaction.
  void setSaved(Iterable<TransactionAttachment> attachments) {
    replaceAll(attachments.map(FormAttachment.saved));
  }

  /// Picks images through the platform picker and publishes each valid file.
  ///
  /// Every selected file is validated and published on its own, so one invalid
  /// file never discards the others. A failed file is reported with its name
  /// and nothing is linked.
  Future<void> addImages({
    MediaPickSource source = MediaPickSource.gallery,
  }) async {
    if (_picking || isBlocked()) {
      return;
    }
    final remaining = kMaxTransactionAttachments - _attachments.length;
    if (remaining <= 0) {
      _error = '每笔流水最多 $kMaxTransactionAttachments 张图片';
      onNotify();
      return;
    }
    _picking = true;
    _error = null;
    onNotify();

    // Persist the form before the platform picker may terminate the process, so
    // a recovered selection can be matched to a complete snapshot.
    await beforePick();
    final result = await _pick(source, remaining: remaining);
    final failures = <String>[];
    if (result.error != null) {
      failures.add(result.error!);
    }
    var accepted = 0;
    for (final file in result.files) {
      if (_attachments.length >= kMaxTransactionAttachments) {
        failures.add('已达到 $kMaxTransactionAttachments 张上限，仅保留前面的图片');
        break;
      }
      try {
        final prepared = await mediaFiles.stage(file, kind: MediaKind.receipt);
        final batch = await media.publish(<PreparedMediaFile>[prepared]);
        _batches.add(batch);
        _attachments.add(FormAttachment.published(batch.files.single));
        accepted++;
      } on MediaFailure catch (failure) {
        failures.add(
          failure.fileName == null
              ? failure.message
              : '${failure.fileName}：${failure.message}',
        );
      } on Object {
        failures.add('${file.name}：无法保存图片');
      }
    }
    _error = failures.isEmpty ? null : failures.join('；');
    _picking = false;
    onNotify();
    if (accepted > 0) {
      await onChanged();
    }
  }

  /// Adopts files the Android picker recovered after an interrupted session.
  Future<int> recoverLostImages() async {
    if (!canRecoverLostImages()) {
      return 0;
    }
    final List<PickedMediaFile> recovered;
    try {
      recovered = await picker.recoverLostImages();
    } on Object {
      return 0;
    }
    if (recovered.isEmpty) {
      return 0;
    }
    final failures = <String>[];
    var accepted = 0;
    for (final file in recovered) {
      if (_attachments.length >= kMaxTransactionAttachments) {
        failures.add('已达到 $kMaxTransactionAttachments 张上限，仅保留前面的图片');
        break;
      }
      try {
        final prepared = await mediaFiles.stage(file, kind: MediaKind.receipt);
        final batch = await media.publish(<PreparedMediaFile>[prepared]);
        _batches.add(batch);
        _attachments.add(FormAttachment.published(batch.files.single));
        accepted++;
      } on MediaFailure catch (failure) {
        failures.add(
          failure.fileName == null
              ? failure.message
              : '${failure.fileName}：${failure.message}',
        );
      } on Object {
        failures.add('${file.name}：无法保存图片');
      }
    }
    if (accepted > 0) {
      _error = failures.isEmpty ? null : failures.join('；');
      await onChanged();
    }
    return accepted;
  }

  /// Replaces one image with a newly picked file.
  Future<void> replaceAttachment(
    int index, {
    MediaPickSource source = MediaPickSource.gallery,
  }) async {
    if (index < 0 || index >= _attachments.length || _picking) {
      return;
    }
    _picking = true;
    _error = null;
    onNotify();
    await beforePick();
    final result = await _pick(source, remaining: 1);
    _picking = false;
    if (result.error != null) {
      _error = result.error;
      onNotify();
      return;
    }
    final file = result.files.firstOrNull;
    if (file == null) {
      onNotify();
      return;
    }
    try {
      final prepared = await mediaFiles.stage(file, kind: MediaKind.receipt);
      final batch = await media.publish(<PreparedMediaFile>[prepared]);
      _batches.add(batch);
      // The old image is dropped from the final set; its file stays until the
      // commit succeeds and cleanup proves nothing else needs it.
      _attachments[index] = FormAttachment.published(batch.files.single);
    } on MediaFailure catch (failure) {
      _error = failure.fileName == null
          ? failure.message
          : '${failure.fileName}：${failure.message}';
    } on Object {
      _error = '${file.name}：无法保存图片';
    }
    onNotify();
    await onChanged();
  }

  /// Removes one image from the final set.
  void removeAttachment(int index) {
    if (index < 0 || index >= _attachments.length) {
      return;
    }
    _attachments.removeAt(index);
    _error = null;
    onNotify();
    unawaited(onChanged());
  }

  /// Moves one image by [delta] positions, clamped to the list.
  void moveAttachment(int index, int delta) {
    final target = index + delta;
    if (index < 0 ||
        index >= _attachments.length ||
        target < 0 ||
        target >= _attachments.length) {
      return;
    }
    final attachment = _attachments.removeAt(index);
    _attachments.insert(target, attachment);
    onNotify();
    unawaited(onChanged());
  }

  /// Releases every lease this form holds.
  ///
  /// Called after a successful commit (the files are then referenced) and on
  /// dispose; files of a collected batch item keep their lease because the
  /// batch list takes it over.
  void releaseLeases() {
    for (final batch in _batches) {
      batch.release();
    }
    _batches.clear();
  }

  Future<MediaPickResult> _pick(
    MediaPickSource source, {
    required int remaining,
  }) {
    if (source == MediaPickSource.gallery) {
      return picker.pickImages(limit: remaining);
    }
    return picker.pickFile(
      extensions: kReceiptImageExtensions,
      source: MediaPickSource.files,
    );
  }
}
