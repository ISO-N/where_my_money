enum BackupValueKind { text, integer, decimalInteger }

final class BackupColumnSpec {
  const BackupColumnSpec(this.name, this.kind, {this.nullable = false});

  final String name;
  final BackupValueKind kind;
  final bool nullable;
}

final class BackupTableSpec {
  const BackupTableSpec(this.name, this.columns);

  final String name;
  final List<BackupColumnSpec> columns;
  String get dataPath => 'data/$name.jsonl';
}

const v1BackupTableSpecs = <BackupTableSpec>[
  BackupTableSpec('accounts', [
    BackupColumnSpec('id', BackupValueKind.text),
    BackupColumnSpec('name', BackupValueKind.text),
    BackupColumnSpec('name_key', BackupValueKind.text),
    BackupColumnSpec('kind', BackupValueKind.text),
    BackupColumnSpec('parent_id', BackupValueKind.text, nullable: true),
    BackupColumnSpec('account_type', BackupValueKind.text),
    BackupColumnSpec('nature', BackupValueKind.text),
    BackupColumnSpec('currency_code', BackupValueKind.text, nullable: true),
    BackupColumnSpec('icon_key', BackupValueKind.text),
    BackupColumnSpec('color_argb', BackupValueKind.integer),
    BackupColumnSpec('sort_order', BackupValueKind.integer),
    BackupColumnSpec('is_hidden', BackupValueKind.integer),
    BackupColumnSpec('include_in_statistics', BackupValueKind.integer),
    BackupColumnSpec('note', BackupValueKind.text),
    BackupColumnSpec('statement_day', BackupValueKind.integer, nullable: true),
    BackupColumnSpec(
      'credit_limit_minor',
      BackupValueKind.decimalInteger,
      nullable: true,
    ),
    BackupColumnSpec(
      'reconciled_until_at',
      BackupValueKind.integer,
      nullable: true,
    ),
    BackupColumnSpec('created_at', BackupValueKind.integer),
    BackupColumnSpec('updated_at', BackupValueKind.integer),
    BackupColumnSpec('deleted_at', BackupValueKind.integer, nullable: true),
    BackupColumnSpec('revision', BackupValueKind.decimalInteger),
  ]),
  BackupTableSpec('transaction_categories', [
    BackupColumnSpec('id', BackupValueKind.text),
    BackupColumnSpec('kind', BackupValueKind.text),
    BackupColumnSpec('level', BackupValueKind.integer),
    BackupColumnSpec('parent_id', BackupValueKind.text, nullable: true),
    BackupColumnSpec('name', BackupValueKind.text),
    BackupColumnSpec('name_key', BackupValueKind.text),
    BackupColumnSpec('icon_key', BackupValueKind.text),
    BackupColumnSpec('color_argb', BackupValueKind.integer),
    BackupColumnSpec('sort_order', BackupValueKind.integer),
    BackupColumnSpec('is_hidden', BackupValueKind.integer),
    BackupColumnSpec('note', BackupValueKind.text),
    BackupColumnSpec('created_at', BackupValueKind.integer),
    BackupColumnSpec('updated_at', BackupValueKind.integer),
    BackupColumnSpec('deleted_at', BackupValueKind.integer, nullable: true),
    BackupColumnSpec('revision', BackupValueKind.decimalInteger),
  ]),
  BackupTableSpec('exchange_rates', [
    BackupColumnSpec('id', BackupValueKind.text),
    BackupColumnSpec('base_currency', BackupValueKind.text),
    BackupColumnSpec('quote_currency', BackupValueKind.text),
    BackupColumnSpec('numerator', BackupValueKind.decimalInteger),
    BackupColumnSpec('denominator', BackupValueKind.decimalInteger),
    BackupColumnSpec('quoted_at', BackupValueKind.integer),
    BackupColumnSpec('source', BackupValueKind.text),
    BackupColumnSpec('source_ref', BackupValueKind.text, nullable: true),
    BackupColumnSpec('note', BackupValueKind.text),
    BackupColumnSpec('created_at', BackupValueKind.integer),
    BackupColumnSpec('updated_at', BackupValueKind.integer),
    BackupColumnSpec('deleted_at', BackupValueKind.integer, nullable: true),
    BackupColumnSpec('revision', BackupValueKind.decimalInteger),
  ]),
  BackupTableSpec('app_settings', [
    BackupColumnSpec('id', BackupValueKind.text),
    BackupColumnSpec('setting_key', BackupValueKind.text),
    BackupColumnSpec('value_json', BackupValueKind.text),
    BackupColumnSpec('value_version', BackupValueKind.integer),
    BackupColumnSpec('created_at', BackupValueKind.integer),
    BackupColumnSpec('updated_at', BackupValueKind.integer),
    BackupColumnSpec('deleted_at', BackupValueKind.integer, nullable: true),
    BackupColumnSpec('revision', BackupValueKind.decimalInteger),
  ]),
  BackupTableSpec('tags', [
    BackupColumnSpec('id', BackupValueKind.text),
    BackupColumnSpec('name', BackupValueKind.text),
    BackupColumnSpec('name_key', BackupValueKind.text),
    BackupColumnSpec('sort_order', BackupValueKind.integer),
    BackupColumnSpec('is_hidden', BackupValueKind.integer),
    BackupColumnSpec('created_at', BackupValueKind.integer),
    BackupColumnSpec('updated_at', BackupValueKind.integer),
    BackupColumnSpec('deleted_at', BackupValueKind.integer, nullable: true),
    BackupColumnSpec('revision', BackupValueKind.decimalInteger),
  ]),
  BackupTableSpec('templates', [
    BackupColumnSpec('id', BackupValueKind.text),
    BackupColumnSpec('name', BackupValueKind.text),
    BackupColumnSpec('template_kind', BackupValueKind.text),
    BackupColumnSpec('transaction_kind', BackupValueKind.text),
    BackupColumnSpec('account_id', BackupValueKind.text),
    BackupColumnSpec('currency_code', BackupValueKind.text),
    BackupColumnSpec('amount_minor', BackupValueKind.decimalInteger),
    BackupColumnSpec(
      'counter_account_id',
      BackupValueKind.text,
      nullable: true,
    ),
    BackupColumnSpec(
      'counter_currency_code',
      BackupValueKind.text,
      nullable: true,
    ),
    BackupColumnSpec(
      'counter_amount_minor',
      BackupValueKind.decimalInteger,
      nullable: true,
    ),
    BackupColumnSpec('category_id', BackupValueKind.text),
    BackupColumnSpec('note', BackupValueKind.text),
    BackupColumnSpec('sort_order', BackupValueKind.integer),
    BackupColumnSpec('is_hidden', BackupValueKind.integer),
    BackupColumnSpec('schedule_enabled', BackupValueKind.integer),
    BackupColumnSpec(
      'schedule_rule_json',
      BackupValueKind.text,
      nullable: true,
    ),
    BackupColumnSpec('schedule_timezone', BackupValueKind.text, nullable: true),
    BackupColumnSpec('starts_at', BackupValueKind.integer, nullable: true),
    BackupColumnSpec('ends_at', BackupValueKind.integer, nullable: true),
    BackupColumnSpec('rule_version', BackupValueKind.integer),
    BackupColumnSpec(
      'scanned_through_local_date',
      BackupValueKind.text,
      nullable: true,
    ),
    BackupColumnSpec('created_at', BackupValueKind.integer),
    BackupColumnSpec('updated_at', BackupValueKind.integer),
    BackupColumnSpec('deleted_at', BackupValueKind.integer, nullable: true),
    BackupColumnSpec('revision', BackupValueKind.decimalInteger),
  ]),
  BackupTableSpec('scheduled_occurrences', [
    BackupColumnSpec('id', BackupValueKind.text),
    BackupColumnSpec('template_id', BackupValueKind.text),
    BackupColumnSpec('scheduled_local_date', BackupValueKind.text),
    BackupColumnSpec('slot_key', BackupValueKind.text),
    BackupColumnSpec('scheduled_at', BackupValueKind.integer),
    BackupColumnSpec('timezone_name', BackupValueKind.text),
    BackupColumnSpec('rule_version', BackupValueKind.integer),
    BackupColumnSpec('status', BackupValueKind.text),
    BackupColumnSpec('attempt_count', BackupValueKind.integer),
    BackupColumnSpec('last_error_code', BackupValueKind.text, nullable: true),
    BackupColumnSpec('created_at', BackupValueKind.integer),
    BackupColumnSpec('updated_at', BackupValueKind.integer),
    BackupColumnSpec('deleted_at', BackupValueKind.integer, nullable: true),
    BackupColumnSpec('revision', BackupValueKind.decimalInteger),
  ]),
  BackupTableSpec('transactions', [
    BackupColumnSpec('id', BackupValueKind.text),
    BackupColumnSpec('kind', BackupValueKind.text),
    BackupColumnSpec('account_id', BackupValueKind.text),
    BackupColumnSpec('currency_code', BackupValueKind.text),
    BackupColumnSpec('amount_minor', BackupValueKind.decimalInteger),
    BackupColumnSpec(
      'counter_account_id',
      BackupValueKind.text,
      nullable: true,
    ),
    BackupColumnSpec(
      'counter_currency_code',
      BackupValueKind.text,
      nullable: true,
    ),
    BackupColumnSpec(
      'counter_amount_minor',
      BackupValueKind.decimalInteger,
      nullable: true,
    ),
    BackupColumnSpec('category_id', BackupValueKind.text, nullable: true),
    BackupColumnSpec('occurred_at', BackupValueKind.integer),
    BackupColumnSpec('utc_offset_minutes', BackupValueKind.integer),
    BackupColumnSpec('note', BackupValueKind.text),
    BackupColumnSpec('hide_amount', BackupValueKind.integer),
    BackupColumnSpec(
      'scheduled_occurrence_id',
      BackupValueKind.text,
      nullable: true,
    ),
    BackupColumnSpec('creation_hash', BackupValueKind.text),
    BackupColumnSpec('created_at', BackupValueKind.integer),
    BackupColumnSpec('updated_at', BackupValueKind.integer),
    BackupColumnSpec('deleted_at', BackupValueKind.integer, nullable: true),
    BackupColumnSpec('revision', BackupValueKind.decimalInteger),
  ]),
  BackupTableSpec('transaction_tags', [
    BackupColumnSpec('id', BackupValueKind.text),
    BackupColumnSpec('transaction_id', BackupValueKind.text),
    BackupColumnSpec('tag_id', BackupValueKind.text),
    BackupColumnSpec('created_at', BackupValueKind.integer),
    BackupColumnSpec('updated_at', BackupValueKind.integer),
    BackupColumnSpec('deleted_at', BackupValueKind.integer, nullable: true),
    BackupColumnSpec('revision', BackupValueKind.decimalInteger),
  ]),
  BackupTableSpec('template_tags', [
    BackupColumnSpec('id', BackupValueKind.text),
    BackupColumnSpec('template_id', BackupValueKind.text),
    BackupColumnSpec('tag_id', BackupValueKind.text),
    BackupColumnSpec('created_at', BackupValueKind.integer),
    BackupColumnSpec('updated_at', BackupValueKind.integer),
    BackupColumnSpec('deleted_at', BackupValueKind.integer, nullable: true),
    BackupColumnSpec('revision', BackupValueKind.decimalInteger),
  ]),
];

const v2AddedBackupTableSpecs = <BackupTableSpec>[
  BackupTableSpec('import_presets', [
    BackupColumnSpec('id', BackupValueKind.text),
    BackupColumnSpec('name', BackupValueKind.text),
    BackupColumnSpec('name_key', BackupValueKind.text),
    BackupColumnSpec('source_format', BackupValueKind.text),
    BackupColumnSpec('config_version', BackupValueKind.integer),
    BackupColumnSpec('config_json', BackupValueKind.text),
    BackupColumnSpec('created_at', BackupValueKind.integer),
    BackupColumnSpec('updated_at', BackupValueKind.integer),
    BackupColumnSpec('deleted_at', BackupValueKind.integer, nullable: true),
    BackupColumnSpec('revision', BackupValueKind.decimalInteger),
  ]),
  BackupTableSpec('import_batches', [
    BackupColumnSpec('id', BackupValueKind.text),
    BackupColumnSpec('source_format', BackupValueKind.text),
    BackupColumnSpec('parser_version', BackupValueKind.integer),
    BackupColumnSpec('normalization_version', BackupValueKind.integer),
    BackupColumnSpec('source_file_sha256', BackupValueKind.text),
    BackupColumnSpec('source_file_bytes', BackupValueKind.integer),
    BackupColumnSpec('source_file_name', BackupValueKind.text, nullable: true),
    BackupColumnSpec('source_encoding', BackupValueKind.text),
    BackupColumnSpec('source_timezone', BackupValueKind.text),
    BackupColumnSpec('configuration_json', BackupValueKind.text),
    BackupColumnSpec('status', BackupValueKind.text),
    BackupColumnSpec('source_row_count', BackupValueKind.integer),
    BackupColumnSpec('created_transaction_count', BackupValueKind.integer),
    BackupColumnSpec(
      'linked_existing_transaction_count',
      BackupValueKind.integer,
    ),
    BackupColumnSpec('emitted_transaction_count', BackupValueKind.integer),
    BackupColumnSpec('skipped_source_row_count', BackupValueKind.integer),
    BackupColumnSpec('excluded_source_row_count', BackupValueKind.integer),
    BackupColumnSpec('created_at', BackupValueKind.integer),
    BackupColumnSpec('updated_at', BackupValueKind.integer),
    BackupColumnSpec('deleted_at', BackupValueKind.integer, nullable: true),
    BackupColumnSpec('revision', BackupValueKind.decimalInteger),
  ]),
  BackupTableSpec('transaction_import_links', [
    BackupColumnSpec('id', BackupValueKind.text),
    BackupColumnSpec('batch_id', BackupValueKind.text),
    BackupColumnSpec('transaction_id', BackupValueKind.text),
    BackupColumnSpec('source_identity_hash', BackupValueKind.text),
    BackupColumnSpec('effect_key', BackupValueKind.text),
    BackupColumnSpec('content_fingerprint_hash', BackupValueKind.text),
    BackupColumnSpec('created_transaction', BackupValueKind.integer),
    BackupColumnSpec('created_at', BackupValueKind.integer),
    BackupColumnSpec('updated_at', BackupValueKind.integer),
    BackupColumnSpec('deleted_at', BackupValueKind.integer, nullable: true),
    BackupColumnSpec('revision', BackupValueKind.decimalInteger),
  ]),
  BackupTableSpec('transaction_attachments', [
    BackupColumnSpec('id', BackupValueKind.text),
    BackupColumnSpec('transaction_id', BackupValueKind.text),
    BackupColumnSpec('original_name', BackupValueKind.text),
    BackupColumnSpec('media_type', BackupValueKind.text),
    BackupColumnSpec('byte_length', BackupValueKind.integer),
    BackupColumnSpec('sha256', BackupValueKind.text),
    BackupColumnSpec('width_px', BackupValueKind.integer),
    BackupColumnSpec('height_px', BackupValueKind.integer),
    BackupColumnSpec('sort_order', BackupValueKind.integer),
    BackupColumnSpec('purged_at', BackupValueKind.integer, nullable: true),
    BackupColumnSpec('created_at', BackupValueKind.integer),
    BackupColumnSpec('updated_at', BackupValueKind.integer),
    BackupColumnSpec('deleted_at', BackupValueKind.integer, nullable: true),
    BackupColumnSpec('revision', BackupValueKind.decimalInteger),
  ]),
];

const backupTableSpecs = <BackupTableSpec>[
  ...v1BackupTableSpecs,
  ...v2AddedBackupTableSpecs,
];

const v1BackupTableOrder = <String>[
  'accounts',
  'transaction_categories',
  'exchange_rates',
  'app_settings',
  'tags',
  'templates',
  'scheduled_occurrences',
  'transactions',
  'transaction_tags',
  'template_tags',
];

const backupTableOrder = <String>[
  ...v1BackupTableOrder,
  'import_presets',
  'import_batches',
  'transaction_import_links',
  'transaction_attachments',
];

final backupTableSpecByName = {
  for (final spec in backupTableSpecs) spec.name: spec,
};

List<BackupTableSpec> backupTableSpecsForVersion(int schemaVersion) =>
    switch (schemaVersion) {
      1 => v1BackupTableSpecs,
      2 => backupTableSpecs,
      _ => throw ArgumentError.value(
        schemaVersion,
        'schemaVersion',
        'Unsupported backup schema version',
      ),
    };
