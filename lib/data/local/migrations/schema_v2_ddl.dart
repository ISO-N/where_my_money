/// Frozen DDL for the additive SQLite schema v2 migration.
///
/// These statements mirror `schema/ledger.drift` and are intentionally fixed
/// strings: migration must not accept dynamic identifiers or silently skip an
/// existing conflicting object with `IF NOT EXISTS`.
const v2SchemaStatements = <String>[
  '''
CREATE TABLE import_presets (
  id TEXT NOT NULL PRIMARY KEY
    CHECK (length(id)=36 AND substr(id,15,1)='7'
      AND substr(id,20,1) IN ('8','9','a','b')),
  name TEXT NOT NULL CHECK (length(trim(name)) BETWEEN 1 AND 64),
  name_key TEXT NOT NULL CHECK (length(name_key)>0),
  source_format TEXT NOT NULL CHECK (length(source_format) BETWEEN 1 AND 64),
  config_version INTEGER NOT NULL CHECK (config_version>=1),
  config_json TEXT NOT NULL CHECK (length(config_json) BETWEEN 2 AND 65536),
  created_at INTEGER NOT NULL CHECK (created_at>=0),
  updated_at INTEGER NOT NULL CHECK (updated_at>=created_at),
  deleted_at INTEGER CHECK (deleted_at IS NULL OR
    (deleted_at>=created_at AND updated_at>=deleted_at)),
  revision INTEGER NOT NULL DEFAULT 1 CHECK (revision>=1)
) STRICT
''',
  '''
CREATE UNIQUE INDEX ux_import_presets_live_name
  ON import_presets(name_key) WHERE deleted_at IS NULL
''',
  '''
CREATE INDEX ix_import_presets_changes
  ON import_presets(updated_at, id)
''',
  '''
CREATE TABLE import_batches (
  id TEXT NOT NULL PRIMARY KEY
    CHECK (length(id)=36 AND substr(id,15,1)='7'
      AND substr(id,20,1) IN ('8','9','a','b')),
  source_format TEXT NOT NULL CHECK (length(source_format) BETWEEN 1 AND 64),
  parser_version INTEGER NOT NULL CHECK (parser_version>=1),
  normalization_version INTEGER NOT NULL CHECK (normalization_version>=1),
  source_file_sha256 TEXT NOT NULL CHECK
    (length(source_file_sha256)=64
      AND source_file_sha256 NOT GLOB '*[^0-9a-f]*'),
  source_file_bytes INTEGER NOT NULL CHECK (source_file_bytes>0),
  source_file_name TEXT CHECK
    (source_file_name IS NULL OR length(source_file_name) BETWEEN 1 AND 255),
  source_encoding TEXT NOT NULL CHECK (length(source_encoding) BETWEEN 1 AND 32),
  source_timezone TEXT NOT NULL CHECK (length(source_timezone) BETWEEN 1 AND 64),
  configuration_json TEXT NOT NULL CHECK
    (length(configuration_json) BETWEEN 2 AND 262144),
  status TEXT NOT NULL CHECK (status IN ('committed','reverted')),
  source_row_count INTEGER NOT NULL CHECK (source_row_count>=1),
  created_transaction_count INTEGER NOT NULL CHECK (created_transaction_count>=0),
  linked_existing_transaction_count INTEGER NOT NULL
    CHECK (linked_existing_transaction_count>=0),
  emitted_transaction_count INTEGER NOT NULL
    CHECK (emitted_transaction_count=
      created_transaction_count+linked_existing_transaction_count),
  skipped_source_row_count INTEGER NOT NULL CHECK (skipped_source_row_count>=0),
  excluded_source_row_count INTEGER NOT NULL CHECK (excluded_source_row_count>=0),
  created_at INTEGER NOT NULL CHECK (created_at>=0),
  updated_at INTEGER NOT NULL CHECK (updated_at>=created_at),
  deleted_at INTEGER CHECK (deleted_at IS NULL OR
    (deleted_at>=created_at AND updated_at>=deleted_at)),
  revision INTEGER NOT NULL DEFAULT 1 CHECK (revision>=1)
) STRICT
''',
  '''
CREATE INDEX ix_import_batches_file
  ON import_batches(source_file_sha256, created_at DESC, id DESC)
''',
  '''
CREATE INDEX ix_import_batches_changes
  ON import_batches(updated_at, id)
''',
  '''
CREATE TABLE transaction_import_links (
  id TEXT NOT NULL PRIMARY KEY
    CHECK (length(id)=36 AND substr(id,15,1)='7'
      AND substr(id,20,1) IN ('8','9','a','b')),
  batch_id TEXT NOT NULL REFERENCES import_batches(id) ON DELETE RESTRICT,
  transaction_id TEXT NOT NULL REFERENCES transactions(id) ON DELETE RESTRICT,
  source_identity_hash TEXT NOT NULL CHECK
    (length(source_identity_hash)=64
      AND source_identity_hash NOT GLOB '*[^0-9a-f]*'),
  effect_key TEXT NOT NULL CHECK (length(effect_key) BETWEEN 1 AND 32),
  content_fingerprint_hash TEXT NOT NULL CHECK
    (length(content_fingerprint_hash)=64
      AND content_fingerprint_hash NOT GLOB '*[^0-9a-f]*'),
  created_transaction INTEGER NOT NULL CHECK (created_transaction IN (0,1)),
  created_at INTEGER NOT NULL CHECK (created_at>=0),
  updated_at INTEGER NOT NULL CHECK (updated_at>=created_at),
  deleted_at INTEGER CHECK (deleted_at IS NULL OR
    (deleted_at>=created_at AND updated_at>=deleted_at)),
  revision INTEGER NOT NULL DEFAULT 1 CHECK (revision>=1)
) STRICT
''',
  '''
CREATE UNIQUE INDEX ux_import_links_live_identity
  ON transaction_import_links(source_identity_hash, effect_key)
  WHERE deleted_at IS NULL
''',
  '''
CREATE INDEX ix_import_links_live_batch
  ON transaction_import_links(batch_id, transaction_id)
  WHERE deleted_at IS NULL
''',
  '''
CREATE INDEX ix_import_links_live_transaction
  ON transaction_import_links(transaction_id)
  WHERE deleted_at IS NULL
''',
  '''
CREATE INDEX ix_import_links_live_fingerprint
  ON transaction_import_links(content_fingerprint_hash, transaction_id)
  WHERE deleted_at IS NULL
''',
  '''
CREATE INDEX ix_import_links_changes
  ON transaction_import_links(updated_at, id)
''',
  '''
CREATE TABLE transaction_attachments (
  id TEXT NOT NULL PRIMARY KEY
    CHECK (length(id)=36 AND substr(id,15,1)='7'
      AND substr(id,20,1) IN ('8','9','a','b')),
  transaction_id TEXT NOT NULL REFERENCES transactions(id) ON DELETE RESTRICT,
  original_name TEXT NOT NULL CHECK (length(original_name)<=255),
  media_type TEXT NOT NULL CHECK (length(media_type) BETWEEN 3 AND 127),
  byte_length INTEGER NOT NULL CHECK (byte_length>0),
  sha256 TEXT NOT NULL CHECK
    (length(sha256)=64 AND sha256 NOT GLOB '*[^0-9a-f]*'),
  width_px INTEGER NOT NULL CHECK (width_px>0),
  height_px INTEGER NOT NULL CHECK (height_px>0),
  sort_order INTEGER NOT NULL DEFAULT 0,
  purged_at INTEGER,
  created_at INTEGER NOT NULL CHECK (created_at>=0),
  updated_at INTEGER NOT NULL CHECK (updated_at>=created_at),
  deleted_at INTEGER CHECK (deleted_at IS NULL OR
    (deleted_at>=created_at AND updated_at>=deleted_at)),
  revision INTEGER NOT NULL DEFAULT 1 CHECK (revision>=1),
  CHECK (purged_at IS NULL OR
    (deleted_at IS NOT NULL AND purged_at>=deleted_at
      AND purged_at<=updated_at))
) STRICT
''',
  '''
CREATE UNIQUE INDEX ux_attachment_live_transaction_blob
  ON transaction_attachments(transaction_id, sha256)
  WHERE deleted_at IS NULL
''',
  '''
CREATE INDEX ix_attachment_live_transaction
  ON transaction_attachments(transaction_id, sort_order, id)
  WHERE deleted_at IS NULL
''',
  '''
CREATE INDEX ix_attachment_retained_blob
  ON transaction_attachments(sha256) WHERE purged_at IS NULL
''',
  '''
CREATE INDEX ix_attachments_changes
  ON transaction_attachments(updated_at, id)
''',
];
