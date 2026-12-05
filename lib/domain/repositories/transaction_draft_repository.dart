import '../models/transaction_draft.dart';

/// Durable storage of the unfinished forms.
///
/// A slot holds exactly one snapshot: saving replaces the previous snapshot of
/// the same slot atomically, so a crash during a write leaves either the old
/// complete snapshot or the new one, never a mix.
abstract interface class TransactionDraftRepository {
  /// The stored snapshot of [slot], or null when there is none.
  ///
  /// A snapshot written by another payload version is ignored instead of being
  /// reinterpreted.
  Future<TransactionDraft?> find(DraftSlot slot);

  /// Replaces the snapshot of [slot] with [payload] and [images].
  ///
  /// Images published by the current session are registered here so cleanup can
  /// see the draft reference; the whole replace runs in one write transaction.
  Future<TransactionDraft> save(
    DraftSlot slot,
    TransactionDraftPayload payload, {
    List<DraftImages> images = const <DraftImages>[],
  });

  /// Deletes the snapshot of [slot] and its image links.
  ///
  /// Image files stay until cleanup proves nothing else references them.
  Future<void> delete(DraftSlot slot);
}
