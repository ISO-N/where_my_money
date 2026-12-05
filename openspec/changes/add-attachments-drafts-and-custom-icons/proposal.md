# Proposal

## Why

Transactions cannot yet retain receipt images or unfinished input across process loss, and accounts and categories can only use bundled icons. This change adds reliable offline media handling and reusable local drafts on top of the completed ledger, batch, and account-migration flows.

## What Changes

- Add receipt-image selection from Android photos or local files, private durable copies, offline preview, replacement and removal, with a maximum of ten images per transaction, including manual balance adjustments.
- Add automatic draft persistence for new transactions, edits, and batch entry, with a default-enabled setting, recovery and discard choices, stable batch-item identities, and preservation of partially entered values and media decisions.
- Add one local custom-icon library shared by account groups, funding accounts, and categories, supporting imported PNG icons and self-contained SVG files.
- Make media publication, database references, draft cleanup, and orphan-file cleanup recoverable across storage errors and process interruption; preserve attachment references during transaction edits, deletes, and account migration.
- Upgrade the existing v3 ledger schema to v4 while preserving all existing ledger data and icon assignments.

## Capabilities

### New Capabilities

- `transaction-attachments`: Local receipt-image selection, private copies, transaction attachment references, and safe replacement and cleanup.
- `transaction-drafts`: Persisted new, edit, and batch-entry drafts with recovery, discard, and reference validation.
- `custom-icons`: A shared offline library of imported icons for account groups, accounts, and categories.

### Modified Capabilities

- `ledger-transactions`: Include attachment references in transaction create, edit, and delete behavior.
- `batch-transactions`: Persist batch-entry drafts while retaining stable identities for pending rows.
- `account-transaction-migration`: Preserve attachment associations when moving transactions between accounts.
- `account-management`: Allow shared custom icons on accounts and account groups.
- `transaction-categories`: Allow shared custom icons on categories.
- `offline-ledger`: Persist local media and drafts across restarts, update batch-exit recovery, and define the v3-to-v4 upgrade behavior.

## Impact

The change affects Drift schema and migration files, transaction and batch repositories, form controllers and navigation, account/category icon models and repositories, Android photo/file selection and private file storage, app settings, and focused domain, database, widget, and Android integration tests. The existing single write queue and transaction boundaries remain the coordination point for database references; file preparation and cleanup must follow the established local-file recovery design.
