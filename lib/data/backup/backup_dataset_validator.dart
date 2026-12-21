import 'dart:convert';

import '../../core/errors/app_failure.dart';
import '../../core/ids/uuid_v7_generator.dart';
import '../../core/text/name_normalizer.dart';
import '../../core/time/ledger_calendar.dart';
import '../../domain/value_objects/currency.dart';
import '../../domain/value_objects/attachment_image.dart';
import '../../domain/value_objects/ledger_validation.dart';
import '../../domain/value_objects/schedule_rule.dart';
import '../../domain/value_objects/settings_policy.dart';
import '../../domain/entities/account.dart';
import 'backup_codec.dart';
import 'backup_manifest.dart';
import 'backup_table_specs.dart';

final class ValidatedBackupFacts {
  const ValidatedBackupFacts({
    required this.ledgerId,
    required this.ledgerTimezone,
  });

  final String ledgerId;
  final String ledgerTimezone;
}

const _requiredSettingKeys = {
  'ledger.identity',
  'display.currency',
  'ledger.timezone',
  'locale',
  'format.preferences',
  'ui.preferences',
  'entry.preferences',
  'reports.default_scope',
};

ValidatedBackupFacts validateBackupDataset(
  BackupDataset dataset, {
  String? expectedLedgerId,
  int schemaVersion = databaseSchemaVersion,
}) {
  try {
    return _validateBackupDataset(
      dataset,
      expectedLedgerId: expectedLedgerId,
      schemaVersion: schemaVersion,
    );
  } on BackupIncompatible {
    rethrow;
  } on AppFailure catch (error) {
    throw BackupIncompatible(
      'Backup facts violate the ledger contract.',
      cause: error,
    );
  } on Object catch (error) {
    throw BackupIncompatible('Backup facts are malformed.', cause: error);
  }
}

ValidatedBackupFacts _validateBackupDataset(
  BackupDataset dataset, {
  String? expectedLedgerId,
  required int schemaVersion,
}) {
  if (schemaVersion != legacyDatabaseSchemaVersion &&
      schemaVersion != databaseSchemaVersion) {
    throw BackupIncompatible(
      'Unsupported backup schema version $schemaVersion.',
    );
  }
  for (final spec in backupTableSpecsForVersion(schemaVersion)) {
    final rows = dataset.tables[spec.name]!;
    final ids = <String>{};
    for (final row in rows) {
      final id = _string(row, 'id');
      _uuid(id, '${spec.name}.id');
      if (!ids.add(id)) {
        throw BackupIncompatible('Duplicate ${spec.name} id: $id');
      }
      _metadata(spec.name, row);
    }
  }
  if (schemaVersion == legacyDatabaseSchemaVersion) {
    for (final spec in v2AddedBackupTableSpecs) {
      if (dataset.tables[spec.name]!.isNotEmpty) {
        throw BackupIncompatible('v1 backup must keep ${spec.name} empty.');
      }
    }
  }

  final accounts = _index('accounts', dataset);
  final categories = _index('transaction_categories', dataset);
  final rates = _index('exchange_rates', dataset);
  final settings = _index('app_settings', dataset);
  final tags = _index('tags', dataset);
  final templates = _index('templates', dataset);
  final occurrences = _index('scheduled_occurrences', dataset);
  final transactions = _index('transactions', dataset);
  final transactionTags = _index('transaction_tags', dataset);
  final templateTags = _index('template_tags', dataset);

  _validateAccounts(accounts);
  _validateCategories(categories);
  _validateRates(rates);
  final identities = _validateSettings(settings);
  if (expectedLedgerId != null && identities.$1 != expectedLedgerId) {
    throw const BackupIncompatible(
      'ledger.identity differs from manifest ledgerId.',
    );
  }
  _validateTags(tags);
  _validateTemplates(templates, accounts, categories);
  _validateOccurrences(occurrences, templates);
  _validateTransactions(transactions, accounts, categories, occurrences);
  _validateRelations(
    transactionTags,
    transactions,
    tags,
    'transaction_tags',
    'transaction_id',
  );
  _validateRelations(
    templateTags,
    templates,
    tags,
    'template_tags',
    'template_id',
  );
  _validateUniqueFacts(occurrences, transactionTags, templateTags);
  if (schemaVersion == databaseSchemaVersion) {
    final presets = _index('import_presets', dataset);
    final batches = _index('import_batches', dataset);
    final links = _index('transaction_import_links', dataset);
    final attachments = _index('transaction_attachments', dataset);
    _validateImportPresets(presets);
    _validateImportBatches(batches);
    _validateImportLinks(links, batches, transactions);
    _validateAttachments(attachments, transactions);
  }
  return ValidatedBackupFacts(
    ledgerId: identities.$1,
    ledgerTimezone: identities.$2,
  );
}

final _lowerSha256 = RegExp(r'^[0-9a-f]{64}$');

void _hash(String value, String field) {
  if (!_lowerSha256.hasMatch(value)) {
    throw BackupIncompatible(
      '$field must be 64 lowercase hexadecimal characters.',
    );
  }
}

Object? _jsonDocument(String value, String field) {
  try {
    return jsonDecode(value);
  } on FormatException catch (error) {
    throw BackupIncompatible('$field is not valid JSON.', cause: error);
  }
}

void _validateImportPresets(Map<String, Map<String, Object?>> rows) {
  final liveNames = <String>{};
  for (final row in rows.values) {
    final id = _string(row, 'id');
    final name = _string(row, 'name');
    try {
      validateName(name);
    } on AppFailure catch (error) {
      throw BackupIncompatible('Invalid import preset $id.', cause: error);
    }
    final key = _string(row, 'name_key');
    if (key != nameKey(name)) {
      throw BackupIncompatible('Import preset $id has invalid name_key.');
    }
    if (_live(row) && !liveNames.add(key)) {
      throw const BackupIncompatible('Duplicate live import preset name_key.');
    }
    final sourceFormat = _string(row, 'source_format');
    final config = _string(row, 'config_json');
    if (sourceFormat.runes.isEmpty ||
        sourceFormat.runes.length > 64 ||
        sourceFormat.contains(String.fromCharCode(0)) ||
        _integer(row, 'config_version') < 1 ||
        config.runes.length < 2 ||
        config.runes.length > 65536) {
      throw BackupIncompatible('Import preset $id has invalid fields.');
    }
    _jsonDocument(config, 'import_presets.config_json');
  }
}

void _validateImportBatches(Map<String, Map<String, Object?>> rows) {
  for (final row in rows.values) {
    final id = _string(row, 'id');
    if (_nullableInteger(row, 'deleted_at') != null) {
      throw BackupIncompatible(
        'Import batch $id must remain live when reverted.',
      );
    }
    final format = _string(row, 'source_format');
    final encoding = _string(row, 'source_encoding');
    final timezone = _string(row, 'source_timezone');
    final config = _string(row, 'configuration_json');
    final status = _string(row, 'status');
    final created = _integer(row, 'created_transaction_count');
    final linked = _integer(row, 'linked_existing_transaction_count');
    final emitted = _integer(row, 'emitted_transaction_count');
    if (format.runes.isEmpty ||
        format.runes.length > 64 ||
        _integer(row, 'parser_version') < 1 ||
        _integer(row, 'normalization_version') < 1 ||
        _integer(row, 'source_file_bytes') < 1 ||
        encoding.runes.isEmpty ||
        encoding.runes.length > 32 ||
        timezone.runes.isEmpty ||
        timezone.runes.length > 64 ||
        config.runes.length < 2 ||
        config.runes.length > 262144 ||
        !{'committed', 'reverted'}.contains(status) ||
        _integer(row, 'source_row_count') < 1 ||
        created < 0 ||
        linked < 0 ||
        emitted != created + linked ||
        _integer(row, 'skipped_source_row_count') < 0 ||
        _integer(row, 'excluded_source_row_count') < 0) {
      throw BackupIncompatible('Import batch $id has invalid summary fields.');
    }
    final name = _nullableString(row, 'source_file_name');
    if (name != null &&
        (name.runes.isEmpty ||
            name.runes.length > 255 ||
            name.contains(String.fromCharCode(0)))) {
      throw BackupIncompatible(
        'Import batch $id has invalid source_file_name.',
      );
    }
    _hash(
      _string(row, 'source_file_sha256'),
      'import_batches.source_file_sha256',
    );
    _jsonDocument(config, 'import_batches.configuration_json');
    try {
      LedgerCalendar(timezone);
    } on AppFailure catch (error) {
      throw BackupIncompatible(
        'Import batch $id has invalid source_timezone.',
        cause: error,
      );
    }
  }
}

void _validateImportLinks(
  Map<String, Map<String, Object?>> rows,
  Map<String, Map<String, Object?>> batches,
  Map<String, Map<String, Object?>> transactions,
) {
  final liveIdentities = <String>{};
  for (final row in rows.values) {
    final id = _string(row, 'id');
    final batchId = _string(row, 'batch_id');
    final transactionId = _string(row, 'transaction_id');
    _uuid(batchId, 'transaction_import_links.batch_id');
    _uuid(transactionId, 'transaction_import_links.transaction_id');
    final batch = batches[batchId];
    final transaction = transactions[transactionId];
    if (batch == null || transaction == null) {
      throw BackupIncompatible('Import link $id has a missing reference.');
    }
    if (_live(row) && !_live(transaction)) {
      throw BackupIncompatible(
        'Live import link $id references a deleted transaction.',
      );
    }
    final identity = _string(row, 'source_identity_hash');
    _hash(identity, 'transaction_import_links.source_identity_hash');
    _hash(
      _string(row, 'content_fingerprint_hash'),
      'transaction_import_links.content_fingerprint_hash',
    );
    final effectKey = _string(row, 'effect_key');
    if (effectKey.runes.isEmpty ||
        effectKey.runes.length > 32 ||
        effectKey.contains(String.fromCharCode(0))) {
      throw BackupIncompatible('Import link $id has invalid effect_key.');
    }
    if (_integer(row, 'created_transaction') != 0 &&
        _integer(row, 'created_transaction') != 1) {
      throw BackupIncompatible('Import link $id has invalid origin flag.');
    }
    if (_live(row) && !liveIdentities.add('$identity|$effectKey')) {
      throw const BackupIncompatible('Duplicate live import identity.');
    }
  }
}

void _validateAttachments(
  Map<String, Map<String, Object?>> rows,
  Map<String, Map<String, Object?>> transactions,
) {
  final livePairs = <String>{};
  const supportedTypes = {pngMediaType, jpegMediaType, webpMediaType};
  for (final row in rows.values) {
    final id = _string(row, 'id');
    final transactionId = _string(row, 'transaction_id');
    _uuid(transactionId, 'transaction_attachments.transaction_id');
    final transaction = transactions[transactionId];
    if (transaction == null) {
      throw BackupIncompatible('Attachment $id has a missing transaction.');
    }
    if (_live(row) && !_live(transaction)) {
      throw BackupIncompatible(
        'Live attachment $id references a deleted transaction.',
      );
    }
    final name = _string(row, 'original_name');
    final mediaType = _string(row, 'media_type');
    final byteLength = _integer(row, 'byte_length');
    final sha256 = _string(row, 'sha256');
    final width = _integer(row, 'width_px');
    final height = _integer(row, 'height_px');
    final deleted = _nullableInteger(row, 'deleted_at');
    final purged = _nullableInteger(row, 'purged_at');
    final updated = _integer(row, 'updated_at');
    if (name.runes.length > 255 ||
        name.contains(String.fromCharCode(0)) ||
        !supportedTypes.contains(mediaType) ||
        byteLength < 1 ||
        width < 1 ||
        height < 1 ||
        (purged != null &&
            (deleted == null || purged < deleted || purged > updated))) {
      throw BackupIncompatible('Attachment $id has invalid metadata.');
    }
    _hash(sha256, 'transaction_attachments.sha256');
    try {
      validateAttachmentNameForMediaType(name, mediaType);
    } on AppFailure catch (error) {
      throw BackupIncompatible(
        'Attachment $id has an invalid filename.',
        cause: error,
      );
    }
    if (_live(row) && !livePairs.add('$transactionId|$sha256')) {
      throw const BackupIncompatible(
        'Duplicate live attachment for transaction and blob.',
      );
    }
    if (_live(row) && purged != null) {
      throw BackupIncompatible('Live attachment $id cannot be purged.');
    }
  }
}

Map<String, Map<String, Object?>> _index(String table, BackupDataset dataset) =>
    {for (final row in dataset.tables[table]!) _string(row, 'id'): row};

void _metadata(String table, Map<String, Object?> row) {
  final created = _integer(row, 'created_at');
  final updated = _integer(row, 'updated_at');
  final deleted = _nullableInteger(row, 'deleted_at');
  final revision = _integer(row, 'revision');
  if (created < 0 ||
      updated < created ||
      revision < 1 ||
      (deleted != null && (deleted < created || deleted > updated))) {
    throw BackupIncompatible(
      '$table has invalid metadata timestamps/revision.',
    );
  }
}

String _string(Map<String, Object?> row, String field) {
  final value = row[field];
  if (value is! String) {
    throw BackupIncompatible('$field must be a string.');
  }
  return value;
}

String? _nullableString(Map<String, Object?> row, String field) {
  final value = row[field];
  if (value != null && value is! String) {
    throw BackupIncompatible('$field must be a string or NULL.');
  }
  return value as String?;
}

int _integer(Map<String, Object?> row, String field) {
  final value = row[field];
  if (value is! int) {
    throw BackupIncompatible('$field must be an integer.');
  }
  return value;
}

int? _nullableInteger(Map<String, Object?> row, String field) {
  final value = row[field];
  if (value != null && value is! int) {
    throw BackupIncompatible('$field must be an integer or NULL.');
  }
  return value as int?;
}

bool _live(Map<String, Object?> row) => row['deleted_at'] == null;

void _uuid(String value, String field) {
  try {
    UuidV7.parse(value);
  } on AppFailure catch (error) {
    throw BackupIncompatible('$field is not a canonical UUIDv7.', cause: error);
  }
}

String _currency(String value, String field) {
  try {
    return Currency(value).code;
  } on AppFailure catch (error) {
    throw BackupIncompatible(
      '$field is not a supported currency.',
      cause: error,
    );
  }
}

void _amount(int value, String field) {
  try {
    validateAmount(value);
  } on AppFailure catch (error) {
    throw BackupIncompatible(
      '$field exceeds the single-entry limit.',
      cause: error,
    );
  }
}

void _validateAccounts(Map<String, Map<String, Object?>> rows) {
  for (final row in rows.values) {
    final id = _string(row, 'id');
    final name = _string(row, 'name');
    final kind = _string(row, 'kind');
    final parentId = _nullableString(row, 'parent_id');
    final accountType = _string(row, 'account_type');
    final nature = _string(row, 'nature');
    final currency = _nullableString(row, 'currency_code');
    final statementDay = _nullableInteger(row, 'statement_day');
    final creditLimit = _nullableInteger(row, 'credit_limit_minor');
    final reconciledUntilAt = _nullableInteger(row, 'reconciled_until_at');
    if (!{'leaf', 'group'}.contains(kind) ||
        !{
          'cash',
          'bank',
          'credit_card',
          'investment',
          'receivable',
          'payable',
          'other',
        }.contains(accountType) ||
        !{'asset', 'liability'}.contains(nature)) {
      throw BackupIncompatible('Account $id has an unsupported type.');
    }
    try {
      validateName(name);
      validateAccountDetails(
        AccountDetails(
          name: name,
          currencyCode: currency ?? '',
          accountType: accountType == 'credit_card'
              ? AccountType.creditCard
              : AccountType.values.byName(accountType),
          nature: AccountNature.values.byName(nature),
          iconKey: _string(row, 'icon_key'),
          colorArgb: _integer(row, 'color_argb'),
          statementDay: statementDay,
          creditLimitMinor: creditLimit,
          note: _string(row, 'note'),
        ),
        kind: kind,
      );
    } on AppFailure catch (error) {
      throw BackupIncompatible('Invalid account $id.', cause: error);
    }
    if (_string(row, 'name_key') != nameKey(name)) {
      throw BackupIncompatible('Account $id has an invalid name_key.');
    }
    if (kind == 'group') {
      if (currency != null || parentId != null) {
        throw BackupIncompatible('Account group $id has leaf fields.');
      }
      if (reconciledUntilAt != null) {
        throw BackupIncompatible(
          'Account group $id has reconciliation progress.',
        );
      }
      continue;
    }
    if (currency == null) {
      throw BackupIncompatible('Leaf account $id has no currency.');
    }
    _currency(currency, 'accounts.currency_code');
    if (reconciledUntilAt != null && reconciledUntilAt < 0) {
      throw BackupIncompatible(
        'Account $id has a negative reconciliation watermark.',
      );
    }
    if (parentId != null) {
      _uuid(parentId, 'accounts.parent_id');
      final parent = rows[parentId];
      if (parent == null ||
          _string(parent, 'kind') != 'group' ||
          _nullableString(parent, 'parent_id') != null) {
        throw BackupIncompatible('Account $id has an invalid group parent.');
      }
      if (_live(row) && !_live(parent)) {
        throw BackupIncompatible(
          'Live account $id references a deleted group.',
        );
      }
      if (_string(parent, 'account_type') != accountType ||
          _string(parent, 'nature') != nature) {
        throw BackupIncompatible(
          'Account $id type/nature differs from its group parent.',
        );
      }
    }
  }
}

void _validateCategories(Map<String, Map<String, Object?>> rows) {
  for (final row in rows.values) {
    final id = _string(row, 'id');
    final kind = _string(row, 'kind');
    final level = _integer(row, 'level');
    final parentId = _nullableString(row, 'parent_id');
    final name = _string(row, 'name');
    try {
      validateName(name);
      validateAppearance(
        name: name,
        iconKey: _string(row, 'icon_key'),
        colorArgb: _integer(row, 'color_argb'),
        note: _string(row, 'note'),
      );
    } on AppFailure catch (error) {
      throw BackupIncompatible('Invalid category $id.', cause: error);
    }
    if (_string(row, 'name_key') != nameKey(name) ||
        !{'income', 'expense', 'transfer'}.contains(kind) ||
        !{1, 2}.contains(level)) {
      throw BackupIncompatible('Category $id has invalid fields.');
    }
    if (level == 1 && parentId != null) {
      throw BackupIncompatible('Level-one category $id has a parent.');
    }
    if (level == 2) {
      if (parentId == null) {
        throw BackupIncompatible('Level-two category $id has no parent.');
      }
      _uuid(parentId, 'transaction_categories.parent_id');
      final parent = rows[parentId];
      if (parent == null ||
          _integer(parent, 'level') != 1 ||
          _string(parent, 'kind') != kind ||
          parentId == id) {
        throw BackupIncompatible('Category $id has an invalid parent.');
      }
      if (_live(row) && !_live(parent)) {
        throw BackupIncompatible(
          'Live category $id references a deleted parent.',
        );
      }
    }
  }
}

void _validateRates(Map<String, Map<String, Object?>> rows) {
  for (final row in rows.values) {
    final id = _string(row, 'id');
    final base = _currency(
      _string(row, 'base_currency'),
      'exchange_rates.base_currency',
    );
    final quote = _currency(
      _string(row, 'quote_currency'),
      'exchange_rates.quote_currency',
    );
    if (base == quote ||
        _integer(row, 'numerator') <= 0 ||
        _integer(row, 'denominator') <= 0 ||
        _integer(row, 'quoted_at') < 0 ||
        !{'manual', 'provider'}.contains(_string(row, 'source')) ||
        _string(row, 'note').contains(String.fromCharCode(0)) ||
        _string(row, 'note').runes.length > 1000 ||
        (_nullableString(row, 'source_ref')?.contains(String.fromCharCode(0)) ??
            false)) {
      throw BackupIncompatible('Exchange rate $id has invalid fields.');
    }
  }
}

(String, String) _validateSettings(Map<String, Map<String, Object?>> rows) {
  const policy = SettingsPolicy();
  final liveByKey = <String, Map<String, Object?>>{};
  for (final row in rows.values) {
    final key = _string(row, 'setting_key');
    final version = _integer(row, 'value_version');
    if (version != 1) {
      throw BackupIncompatible('Setting $key has an unsupported JSON version.');
    }
    try {
      policy.validateJson(
        key,
        _string(row, 'value_json'),
        version: version,
        allowIdentity: true,
      );
    } on AppFailure catch (error) {
      throw BackupIncompatible(
        'Setting $key violates its JSON contract.',
        cause: error,
      );
    }
    if (_live(row)) {
      if (liveByKey.containsKey(key)) {
        throw BackupIncompatible('Duplicate live setting key: $key');
      }
      liveByKey[key] = row;
    }
  }
  if (!liveByKey.keys.toSet().containsAll(_requiredSettingKeys)) {
    throw const BackupIncompatible('Required settings are missing.');
  }
  final identityValue = jsonDecode(
    _string(liveByKey['ledger.identity']!, 'value_json'),
  );
  final ledgerId =
      (identityValue as Map<String, Object?>)['ledgerId'] as String;
  final timezone = jsonDecode(
    _string(liveByKey['ledger.timezone']!, 'value_json'),
  ) as String;
  LedgerCalendar(timezone);
  final display = jsonDecode(
    _string(liveByKey['display.currency']!, 'value_json'),
  ) as String;
  _currency(display, 'display.currency');
  return (ledgerId, timezone);
}

void _validateTags(Map<String, Map<String, Object?>> rows) {
  final liveNameKeys = <String>{};
  for (final row in rows.values) {
    final id = _string(row, 'id');
    final name = _string(row, 'name');
    try {
      validateName(name);
    } on AppFailure catch (error) {
      throw BackupIncompatible('Invalid tag $id.', cause: error);
    }
    if (_string(row, 'name_key') != nameKey(name)) {
      throw BackupIncompatible('Tag $id has an invalid name_key.');
    }
    final hidden = _integer(row, 'is_hidden');
    if (hidden != 0 && hidden != 1) {
      throw BackupIncompatible('Tag $id has an invalid hidden flag.');
    }
    if (_live(row) && !liveNameKeys.add(_string(row, 'name_key'))) {
      throw BackupIncompatible('Duplicate live tag name_key.');
    }
  }
}

void _validateTemplates(
  Map<String, Map<String, Object?>> rows,
  Map<String, Map<String, Object?>> accounts,
  Map<String, Map<String, Object?>> categories,
) {
  for (final row in rows.values) {
    final id = _string(row, 'id');
    final name = _string(row, 'name');
    try {
      validateName(name);
    } on AppFailure catch (error) {
      throw BackupIncompatible('Invalid template $id.', cause: error);
    }
    final kind = _string(row, 'transaction_kind');
    final templateKind = _string(row, 'template_kind');
    final scheduleEnabled = _integer(row, 'schedule_enabled');
    if (!{'income', 'expense', 'transfer'}.contains(kind) ||
        !{'normal', 'scheduled'}.contains(templateKind) ||
        _string(row, 'note').contains(String.fromCharCode(0)) ||
        _string(row, 'note').runes.length > 1000 ||
        !{0, 1}.contains(_integer(row, 'is_hidden')) ||
        !{0, 1}.contains(scheduleEnabled) ||
        _integer(row, 'rule_version') < 1) {
      throw BackupIncompatible('Template $id has an invalid kind.');
    }
    final starts = _nullableInteger(row, 'starts_at');
    final ends = _nullableInteger(row, 'ends_at');
    if ((starts != null && starts < 0) ||
        (ends != null && (starts == null || ends < starts))) {
      throw BackupIncompatible('Template $id has an invalid schedule range.');
    }
    final accountId = _string(row, 'account_id');
    final currency = _currency(
      _string(row, 'currency_code'),
      'templates.currency_code',
    );
    _uuid(accountId, 'templates.account_id');
    final account = accounts[accountId];
    if (account == null ||
        _string(account, 'kind') != 'leaf' ||
        _string(account, 'currency_code') != currency) {
      throw BackupIncompatible('Template $id has an invalid account.');
    }
    if (_live(row) && !_live(account)) {
      throw BackupIncompatible(
        'Live template $id references a deleted account.',
      );
    }
    _amount(_integer(row, 'amount_minor'), 'templates.amount_minor');
    final counterId = _nullableString(row, 'counter_account_id');
    final counterCurrency = _nullableString(row, 'counter_currency_code');
    final counterAmount = _nullableInteger(row, 'counter_amount_minor');
    if (kind == 'transfer') {
      if (counterId == null ||
          counterCurrency == null ||
          counterAmount == null ||
          counterId == accountId) {
        throw BackupIncompatible(
          'Transfer template $id has an invalid counter leg.',
        );
      }
      _uuid(counterId, 'templates.counter_account_id');
      _currency(counterCurrency, 'templates.counter_currency_code');
      _amount(counterAmount, 'templates.counter_amount_minor');
      final counter = accounts[counterId];
      if (counter == null ||
          _string(counter, 'kind') != 'leaf' ||
          _string(counter, 'currency_code') != counterCurrency) {
        throw BackupIncompatible(
          'Transfer template $id has an invalid counter account.',
        );
      }
      if (_live(row) && !_live(counter)) {
        throw BackupIncompatible(
          'Live template $id references a deleted counter account.',
        );
      }
      if (_integer(row, 'amount_minor') < 0 ||
          counterAmount < 0 ||
          (currency == counterCurrency &&
              _integer(row, 'amount_minor') != counterAmount)) {
        throw BackupIncompatible('Transfer template $id has invalid amounts.');
      }
    } else if (counterId != null ||
        counterCurrency != null ||
        counterAmount != null) {
      throw BackupIncompatible('Non-transfer template $id has a counter leg.');
    }
    final categoryId = _string(row, 'category_id');
    _uuid(categoryId, 'templates.category_id');
    final category = categories[categoryId];
    if (category == null ||
        _integer(category, 'level') != 2 ||
        _string(category, 'kind') != kind) {
      throw BackupIncompatible('Template $id has an invalid category.');
    }
    final parentId = _nullableString(category, 'parent_id');
    final parent = parentId == null ? null : categories[parentId];
    if (parent == null ||
        _integer(parent, 'level') != 1 ||
        _string(parent, 'kind') != kind) {
      throw BackupIncompatible('Template $id has an invalid category root.');
    }
    if (_live(row) && (!_live(category) || !_live(parent))) {
      throw BackupIncompatible(
        'Live template $id references a deleted category.',
      );
    }
    if (templateKind == 'normal') {
      if (scheduleEnabled != 0 ||
          row['schedule_rule_json'] != null ||
          row['schedule_timezone'] != null ||
          starts != null ||
          ends != null ||
          row['scanned_through_local_date'] != null) {
        throw BackupIncompatible(
          'Normal template $id contains schedule fields.',
        );
      }
    } else {
      final timezone = _nullableString(row, 'schedule_timezone');
      final rule = _nullableString(row, 'schedule_rule_json');
      if (timezone == null || rule == null || starts == null) {
        throw BackupIncompatible('Scheduled template $id is incomplete.');
      }
      try {
        ScheduleRule.decode(
          rule,
          timezone: timezone,
          startsAtMs: starts,
          endsAtMs: ends,
        );
      } on Object catch (error) {
        throw BackupIncompatible(
          'Scheduled template $id has invalid schedule data.',
          cause: error,
        );
      }
      if (scheduleEnabled != 1) {
        throw BackupIncompatible('Scheduled template $id is not enabled.');
      }
    }
    final scanned = _nullableString(row, 'scanned_through_local_date');
    if (scanned != null) {
      _localDate(scanned, 'templates.scanned_through_local_date');
    }
  }
}

void _validateOccurrences(
  Map<String, Map<String, Object?>> rows,
  Map<String, Map<String, Object?>> templates,
) {
  for (final row in rows.values) {
    final id = _string(row, 'id');
    final templateId = _string(row, 'template_id');
    _uuid(templateId, 'scheduled_occurrences.template_id');
    final template = templates[templateId];
    if (template == null) {
      throw BackupIncompatible('Occurrence $id has a missing template.');
    }
    final status = _string(row, 'status');
    if (_live(row) &&
        !_live(template) &&
        (status == 'pending' || status == 'failed')) {
      throw BackupIncompatible(
        'Unfinished occurrence $id references a deleted template.',
      );
    }
    _localDate(
      _string(row, 'scheduled_local_date'),
      'scheduled_occurrences.scheduled_local_date',
    );
    final timezone = _string(row, 'timezone_name');
    try {
      LedgerCalendar(timezone);
    } on AppFailure catch (error) {
      throw BackupIncompatible(
        'Occurrence $id has an invalid timezone.',
        cause: error,
      );
    }
    if (_integer(row, 'scheduled_at') < 0 ||
        _integer(row, 'rule_version') < 1 ||
        _integer(row, 'attempt_count') < 0 ||
        !{
          'pending',
          'applied',
          'skipped',
          'failed',
          'cancelled',
        }.contains(status)) {
      throw BackupIncompatible('Occurrence $id has invalid fields.');
    }
  }
}

void _validateTransactions(
  Map<String, Map<String, Object?>> rows,
  Map<String, Map<String, Object?>> accounts,
  Map<String, Map<String, Object?>> categories,
  Map<String, Map<String, Object?>> occurrences,
) {
  for (final row in rows.values) {
    final id = _string(row, 'id');
    final kind = _string(row, 'kind');
    if (!{'opening', 'income', 'expense', 'transfer'}.contains(kind)) {
      throw BackupIncompatible('Transaction $id has an invalid kind.');
    }
    final accountId = _string(row, 'account_id');
    final currency = _currency(
      _string(row, 'currency_code'),
      'transactions.currency_code',
    );
    _uuid(accountId, 'transactions.account_id');
    final account = accounts[accountId];
    if (account == null ||
        _string(account, 'kind') != 'leaf' ||
        _string(account, 'currency_code') != currency) {
      throw BackupIncompatible('Transaction $id has an invalid account.');
    }
    if (_live(row) && !_live(account)) {
      throw BackupIncompatible(
        'Live transaction $id references a deleted account.',
      );
    }
    _amount(_integer(row, 'amount_minor'), 'transactions.amount_minor');
    final offset = _integer(row, 'utc_offset_minutes');
    if (_integer(row, 'occurred_at') < 0 ||
        offset < -840 ||
        offset > 840 ||
        _integer(row, 'hide_amount') > 1 ||
        _integer(row, 'hide_amount') < 0) {
      throw BackupIncompatible('Transaction $id has invalid time/flags.');
    }
    final hash = _string(row, 'creation_hash');
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(hash)) {
      throw BackupIncompatible('Transaction $id has an invalid creation hash.');
    }
    final counterId = _nullableString(row, 'counter_account_id');
    final counterCurrency = _nullableString(row, 'counter_currency_code');
    final counterAmount = _nullableInteger(row, 'counter_amount_minor');
    if (kind == 'transfer') {
      if (counterId == null ||
          counterCurrency == null ||
          counterAmount == null ||
          counterId == accountId) {
        throw BackupIncompatible('Transfer $id has an invalid counter leg.');
      }
      _uuid(counterId, 'transactions.counter_account_id');
      _currency(counterCurrency, 'transactions.counter_currency_code');
      _amount(counterAmount, 'transactions.counter_amount_minor');
      final counter = accounts[counterId];
      if (counter == null ||
          _string(counter, 'kind') != 'leaf' ||
          _string(counter, 'currency_code') != counterCurrency) {
        throw BackupIncompatible(
          'Transfer $id has an invalid counter account.',
        );
      }
      if (_live(row) && !_live(counter)) {
        throw BackupIncompatible(
          'Live transfer $id references a deleted counter account.',
        );
      }
      if (_integer(row, 'amount_minor') < 0 ||
          counterAmount < 0 ||
          (currency == counterCurrency &&
              _integer(row, 'amount_minor') != counterAmount)) {
        throw BackupIncompatible('Transfer $id has invalid amounts.');
      }
    } else if (counterId != null ||
        counterCurrency != null ||
        counterAmount != null) {
      throw BackupIncompatible('Non-transfer $id has a counter leg.');
    }
    final categoryId = _nullableString(row, 'category_id');
    if (kind == 'opening') {
      if (categoryId != null || row['scheduled_occurrence_id'] != null) {
        throw BackupIncompatible(
          'Opening $id cannot reference a category or occurrence.',
        );
      }
      continue;
    }
    if (categoryId == null) {
      throw BackupIncompatible('Transaction $id has no category.');
    }
    _uuid(categoryId, 'transactions.category_id');
    final category = categories[categoryId];
    if (category == null ||
        _integer(category, 'level') != 2 ||
        _string(category, 'kind') != kind) {
      throw BackupIncompatible('Transaction $id has an invalid category.');
    }
    final parentId = _nullableString(category, 'parent_id');
    final parent = parentId == null ? null : categories[parentId];
    if (parent == null ||
        _integer(parent, 'level') != 1 ||
        _string(parent, 'kind') != kind) {
      throw BackupIncompatible('Transaction $id has an invalid category root.');
    }
    if (_live(row) && (!_live(category) || !_live(parent))) {
      throw BackupIncompatible(
        'Live transaction $id references a deleted category.',
      );
    }
    final occurrenceId = _nullableString(row, 'scheduled_occurrence_id');
    if (occurrenceId != null) {
      _uuid(occurrenceId, 'transactions.scheduled_occurrence_id');
      final occurrence = occurrences[occurrenceId];
      if (occurrence == null || (_live(row) && !_live(occurrence))) {
        throw BackupIncompatible(
          'Live transaction $id references an invalid occurrence.',
        );
      }
    }
  }
}

void _validateRelations(
  Map<String, Map<String, Object?>> rows,
  Map<String, Map<String, Object?>> owners,
  Map<String, Map<String, Object?>> tags,
  String table,
  String ownerField,
) {
  for (final row in rows.values) {
    final id = _string(row, 'id');
    final ownerId = _string(row, ownerField);
    final tagId = _string(row, 'tag_id');
    _uuid(ownerId, '$table.$ownerField');
    _uuid(tagId, '$table.tag_id');
    final owner = owners[ownerId];
    final tag = tags[tagId];
    if (owner == null || tag == null) {
      throw BackupIncompatible('$table row $id has a missing reference.');
    }
    if (_live(row) && (!_live(owner) || !_live(tag))) {
      throw BackupIncompatible('$table live row $id references a tombstone.');
    }
  }
}

void _validateUniqueFacts(
  Map<String, Map<String, Object?>> occurrences,
  Map<String, Map<String, Object?>> transactionTags,
  Map<String, Map<String, Object?>> templateTags,
) {
  final occurrenceKeys = <String>{};
  for (final row in occurrences.values) {
    final key =
        '${_string(row, 'template_id')}|${_string(row, 'scheduled_local_date')}|${_string(row, 'slot_key')}';
    if (!occurrenceKeys.add(key)) {
      throw const BackupIncompatible('Duplicate occurrence identity.');
    }
  }
  void pairs(
    Map<String, Map<String, Object?>> rows,
    String owner,
    String table,
  ) {
    final livePairs = <String>{};
    for (final row in rows.values) {
      if (!_live(row)) continue;
      final pair = '${_string(row, owner)}|${_string(row, 'tag_id')}';
      if (!livePairs.add(pair)) {
        throw BackupIncompatible('Duplicate live $table pair.');
      }
    }
  }

  pairs(transactionTags, 'transaction_id', 'transaction_tags');
  pairs(templateTags, 'template_id', 'template_tags');
}

LocalDate _localDate(String value, String field) {
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value);
  if (match == null) {
    throw BackupIncompatible('$field is not YYYY-MM-DD.');
  }
  try {
    return LocalDate(
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
      int.parse(match.group(3)!),
    );
  } on AppFailure catch (error) {
    throw BackupIncompatible('$field is not a valid local date.', cause: error);
  }
}
