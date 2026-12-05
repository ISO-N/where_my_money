# Design

## Context

See `proposal.md` for the motivation and scope. The repository currently has a v3 Drift database, one `LedgerWriteQueue` for business writes, transaction and batch form controllers, and an Android `MethodChannel` that exposes the no-backup private root. No media, draft, or custom-icon persistence exists. Account and category rows store only nullable `builtin_icon_key`; the UI renders null keys with type, folder, or label fallbacks.

## Goals / Non-Goals

**Goals:**

- Preserve the existing ledger transaction boundaries while adding durable file references.
- Make database references and private files recoverable after errors and process interruption.
- Restore the most recently persisted form state without treating it as posted ledger data.
- Reuse stable icon identity across account groups, accounts, and categories.
- Upgrade v1, v2, and v3 ledgers to v4 without changing balances, transaction identity, reconciliation state, or existing rendered icons.

**Non-Goals:**

- Cloud storage, export, synchronization, or user-accessible file paths.
- OCR, image annotation, background uploading, or files beyond receipt images and custom icons.
- Transaction templates, scheduled posting, or moving media outside the Android app-private no-backup area.

## Decisions

### One private media store with typed database references

Use one application-private no-backup media root and one `media_files` registry for receipt images and icon files. `transaction_attachments`, `draft_attachments`, and `custom_icons` refer to registered media rows, so cleanup can consider every durable reference uniformly. Keep only relative, app-generated paths in SQLite; do not persist picker URIs or source file names as usable paths. Receipt images accept PNG, JPEG, and WebP. Icons accept PNG and self-contained SVG; reject external resources and active SVG content before rendering.

This follows the existing Android no-backup root and avoids storing large binary data in SQLite. Separate directories may distinguish temporary, receipt, and icon files, but file identity and reference checks remain centralized.

### Publish files before committing database references

Prepare a selected file in a temporary file on the media filesystem, validate its actual format and readability, flush it, then rename it to a new immutable generated path and flush the containing directory. Only after publication succeeds may a database transaction register the file and change attachment, draft, or icon references. For replacement, keep old references and files until the new database state commits. A failed database commit leaves the old state intact; an unregistered published file is a safe orphan for later cleanup.

Keep large copies and validation outside SQLite transactions. A media coordinator serializes file publication, database reference changes, and garbage collection against one another, and invokes the existing ledger write queue only at the transaction boundary. It must not enqueue a public repository operation from inside an already-running write, which would wait on itself. Cleanup first removes an unreferenced registry row in a write transaction and then removes the file; startup and idle cleanup can safely repeat after interruption. Runtime edit sessions hold short-lived leases for prepared files that are not yet represented by durable database references.

This staged protocol is preferred to writing files from inside a long database transaction: SQLite cannot atomically commit filesystem bytes, while publishing first guarantees every committed reference already points to a complete file. Orphans are recoverable; a committed dangling reference is avoided.

### Version drafts as durable payloads, with relational media links

Add `transaction_drafts` with a unique logical `slot_key`, `payload_version`, serialized payload, and update time. Use separate logical slots for new entry, each transaction edit, and batch entry. Store incomplete amount and date text as entered, selected IDs, transaction kind, notes, and attachment decisions in the versioned payload. Keep draft image links in `draft_attachments`, keyed by draft and stable batch item key, so image retention does not depend on decoding an old payload format.

Persist snapshots through the ledger write queue with a debounced controller, but report a snapshot as recoverable only after its write succeeds. A successful transaction save updates transaction fields, tags, attachment references, reconciliation effects, and draft cleanup in the same SQLite transaction. A batch save does this for the whole batch once. Restore validates account, category, tag, and original transaction references against current data while preserving other draft fields for correction. If the edited transaction no longer exists, remove that edit slot.

The automatic-save setting defaults to enabled. When disabled, stop writing newer automatic snapshots and require confirmation before leaving a dirty form. Per the user's clarification, previously saved drafts remain available for an explicit continue or discard choice while automatic saving is disabled. Do not silently delete them when the setting changes.

### Share custom icons by stable identity

Add `custom_icons` as a one-to-one owner of an icon media row. Add nullable `custom_icon_id` references to account groups, accounts, and categories. Each object must have exactly one of a bundled icon key or custom icon ID. The library UI is shared from each existing account/category icon picker; imported icons remain independent of the original source file. Deletion checks all three entity types and refuses to remove an icon while any are using it.

For v3 rows whose `builtin_icon_key` is null, the migration will write the same visible fallback as a stable bundled key: the account type's default key, a folder key for groups, and a label-outline key for categories. Add the two fallback keys to the bundled icon map. This allows the v4 exactly-one constraint without changing the current rendered appearance. Existing non-null keys and all other object data remain as-is.

### Upgrade the ledger schema from v3 to v4

Add `app_settings.auto_save_draft` with default true; `media_files`; `transaction_attachments`; `transaction_drafts`; `draft_attachments`; `custom_icons`; and the `custom_icon_id` columns and constraints for account groups, accounts, and categories. Keep the v1→v2 and v2→v3 steps unchanged and add v3→v4. The existing migration strategy remains one transaction for schema, data backfill, foreign-key validation, and `user_version`. Preserve versioned schema snapshots and generated migration helpers; test both each adjacent upgrade and v1→v4 using real older fixtures.

The ledger database migration does not move existing external files because v3 has no media references. File publication is independent of schema upgrade, and an upgrade failure leaves the original database version intact. Draft payload versioning is separate from the ledger schema version so future form changes can be decoded or rejected without guessing.

## Risks / Trade-offs

- **A process can stop after a file is published but before its row is committed.** The next cleanup pass removes unregistered files; it never removes files with durable references.
- **Disk exhaustion or corrupt picker data can interrupt a replacement.** Prepare and validate the new copy before changing database references; preserve the old image and all form fields until commit succeeds.
- **Draft payloads can outlive referenced objects or app versions.** Version payloads, revalidate references on resume, surface item-level repair, and clear only an edit slot whose source transaction was deleted.
- **Large images and SVG inputs can consume memory or expose unsupported content.** Validate actual formats, render from private copies, reject non-self-contained SVGs, and show file-specific errors. Select practical size limits during implementation based on supported Android devices.
- **The v4 icon constraint requires converting existing null icon keys.** Backfill values that match the current UI fallbacks and verify rendered results with v3 fixtures before considering the migration complete.

## Migration Plan

1. Add v4 Drift table definitions, icon reference columns, constraints, default settings, and the v3→v4 migration; generate the v4 schema snapshot and migration helpers.
2. Verify v1→v2→v3→v4 and v3→v4 data preservation, null-icon fallback preservation, foreign keys, migration rollback, and reopen behavior using versioned fixtures.
3. Add the private media coordinator and Android photo/file pickers. Publish complete immutable file copies before registering references, then add idempotent cleanup.
4. Add attachment, custom-icon, and draft repositories and connect each to existing transaction, batch, and account-migration transactions.
5. Add UI recovery and management flows, then verify focused database, widget, and Android lifecycle paths. On upgrade failure, keep the original v3 file and retry after the cause is resolved; no downgrade or destructive rollback is attempted.

## Open Questions

None. The automatic-save-off behavior is defined in the specs from the user's clarification.
