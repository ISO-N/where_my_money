import 'package:drift/drift.dart';

/// Currencies used by the ledger. Seeded from the bundled ISO 4217 data.
@DataClassName('CurrencyRow')
class Currencies extends Table {
  TextColumn get code => text().withLength(min: 3, max: 3)();

  IntColumn get minorDigits => integer()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{code};

  @override
  List<String> get customConstraints => <String>[
    'CHECK (minor_digits BETWEEN 0 AND 4)',
  ];
}

/// The nine account types and their persisted display order.
@DataClassName('AccountTypeRow')
class AccountTypes extends Table {
  TextColumn get code => text()();

  IntColumn get sortOrder => integer()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{code};

  @override
  List<String> get customConstraints => <String>['CHECK (sort_order >= 0)'];
}

/// First level account groups.
@DataClassName('AccountGroupRow')
@TableIndex(name: 'account_groups_sort', columns: <Symbol>{#sortOrder, #id})
class AccountGroups extends Table {
  IntColumn get id => integer().autoIncrement()();

  TextColumn get name => text()();

  IntColumn get sortOrder => integer()();

  BoolColumn get hidden => boolean().withDefault(const Constant(false))();

  TextColumn get builtinIconKey => text().nullable()();

  /// Shared custom icon of the local icon library; exactly one icon is set.
  IntColumn get customIconId =>
      integer().nullable().references(CustomIcons, #id)();

  @override
  List<String> get customConstraints => <String>[
    "CHECK (length(trim(name)) > 0)",
    'CHECK (sort_order >= 0)',
    'CHECK (hidden IN (0, 1))',
    'CHECK ((builtin_icon_key IS NULL) = (custom_icon_id IS NOT NULL))',
  ];
}

/// Funding accounts. `group_id` is null for standalone accounts.
@DataClassName('AccountRow')
@TableIndex(
  name: 'accounts_group_sort',
  columns: <Symbol>{#groupId, #sortOrder, #id},
)
@TableIndex(
  name: 'accounts_type_sort',
  columns: <Symbol>{#typeCode, #sortOrder, #id},
)
class Accounts extends Table {
  IntColumn get id => integer().autoIncrement()();

  IntColumn get groupId =>
      integer().nullable().references(AccountGroups, #id)();

  TextColumn get typeCode => text().references(AccountTypes, #code)();

  TextColumn get currencyCode => text().references(Currencies, #code)();

  TextColumn get name => text()();

  IntColumn get sortOrder => integer()();

  BoolColumn get hidden => boolean().withDefault(const Constant(false))();

  TextColumn get builtinIconKey => text().nullable()();

  /// Shared custom icon of the local icon library; exactly one icon is set.
  IntColumn get customIconId =>
      integer().nullable().references(CustomIcons, #id)();

  /// Non negative credit limit in minor units, credit cards only.
  IntColumn get creditLimitMinor => integer().nullable()();

  /// Billing day between 1 and 31, credit cards only.
  IntColumn get statementDay => integer().nullable()();

  /// Incremented whenever a transaction changes this account.
  IntColumn get ledgerRevision => integer().withDefault(const Constant(0))();

  @override
  List<String> get customConstraints => <String>[
    "CHECK (length(trim(name)) > 0)",
    'CHECK (sort_order >= 0)',
    'CHECK (hidden IN (0, 1))',
    'CHECK (ledger_revision >= 0)',
    'CHECK (credit_limit_minor IS NULL OR '
        '(credit_limit_minor >= 0 AND credit_limit_minor <= 999999999999999))',
    'CHECK (statement_day IS NULL OR statement_day BETWEEN 1 AND 31)',
    "CHECK ((credit_limit_minor IS NULL AND statement_day IS NULL) OR "
        "type_code = 'credit_card')",
    'CHECK ((builtin_icon_key IS NULL) = (custom_icon_id IS NOT NULL))',
  ];
}

/// Latest reconciliation state of one funding account.
///
/// A missing row means "never reconciled": no invented date and no half filled
/// row is stored. The row keeps the last confirmed cutoff boundary together
/// with the earliest instant still needing a review, so deleting every
/// transaction of an account cannot erase the "needs review" reminder.
@DataClassName('AccountReconciliationRow')
class AccountReconciliations extends Table {
  IntColumn get accountId =>
      integer().references(Accounts, #id, onDelete: KeyAction.cascade)();

  /// Fixed width `YYYY-MM-DD` of the last confirmed cutoff day.
  TextColumn get confirmedLocalDate => text()();

  /// Zone the user confirmed the cutoff in; offline IANA identifier.
  TextColumn get timezoneId => text()();

  /// Exclusive cutoff instant: the first valid moment after the confirmed day.
  IntColumn get cutoffAtMs => integer()();

  /// When the confirmation was actually saved.
  IntColumn get confirmedAtMs => integer()();

  /// Earliest instant that invalidated this confirmation, null when clean.
  IntColumn get reviewFromMs => integer().nullable()();

  /// Monotonic state version, 1 on the first confirmation.
  ///
  /// Comparing instants alone cannot detect a second confirmation within the
  /// same millisecond or a clock rollback, so previews carry this version.
  IntColumn get stateRevision => integer()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{accountId};

  @override
  List<String> get customConstraints => <String>[
    "CHECK (confirmed_local_date GLOB "
        "'[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]')",
    'CHECK (length(timezone_id) > 0)',
    'CHECK (typeof(cutoff_at_ms) = \'integer\')',
    'CHECK (cutoff_at_ms >= 0)',
    'CHECK (confirmed_at_ms >= 0)',
    'CHECK (review_from_ms IS NULL OR '
        '(review_from_ms >= 0 AND review_from_ms < cutoff_at_ms))',
    'CHECK (state_revision > 0)',
  ];
}

/// Two level transaction categories.
@DataClassName('CategoryRow')
@TableIndex(
  name: 'categories_parent_sort',
  columns: <Symbol>{#parentId, #sortOrder, #id},
)
@TableIndex(
  name: 'categories_kind_parent',
  columns: <Symbol>{#kind, #parentId, #sortOrder},
)
@TableIndex.sql(
  'CREATE UNIQUE INDEX categories_root_name_key ON categories '
  '(kind, name_key) WHERE parent_id IS NULL',
)
@TableIndex.sql(
  'CREATE UNIQUE INDEX categories_child_name_key ON categories '
  '(kind, parent_id, name_key) WHERE parent_id IS NOT NULL',
)
class Categories extends Table {
  IntColumn get id => integer().autoIncrement()();

  IntColumn get parentId => integer().nullable().references(Categories, #id)();

  TextColumn get kind => text()();

  TextColumn get name => text()();

  /// Trimmed and NFC normalized name used for uniqueness.
  TextColumn get nameKey => text()();

  IntColumn get colorRgb => integer()();

  IntColumn get sortOrder => integer()();

  BoolColumn get hidden => boolean().withDefault(const Constant(false))();

  TextColumn get builtinIconKey => text().nullable()();

  /// Shared custom icon of the local icon library; exactly one icon is set.
  IntColumn get customIconId =>
      integer().nullable().references(CustomIcons, #id)();

  @override
  List<String> get customConstraints => <String>[
    "CHECK (kind IN ('income', 'expense', 'transfer'))",
    "CHECK (length(trim(name)) > 0)",
    'CHECK (length(name_key) > 0)',
    'CHECK (color_rgb BETWEEN 0 AND 16777215)',
    'CHECK (sort_order >= 0)',
    'CHECK (hidden IN (0, 1))',
    'CHECK (parent_id IS NULL OR parent_id <> id)',
    'CHECK ((builtin_icon_key IS NULL) = (custom_icon_id IS NOT NULL))',
  ];
}

/// Committed ledger transactions. A transfer keeps both sides on one row.
@DataClassName('TransactionRow')
@TableIndex.sql(
  'CREATE INDEX transactions_time_id ON transactions '
  '(occurred_at_ms DESC, id DESC)',
)
@TableIndex.sql(
  'CREATE INDEX transactions_local_date ON transactions (local_date)',
)
@TableIndex.sql(
  'CREATE INDEX transactions_source_time ON transactions '
  '(source_account_id, occurred_at_ms, id)',
)
@TableIndex.sql(
  'CREATE INDEX transactions_destination_time ON transactions '
  '(destination_account_id, occurred_at_ms, id) '
  'WHERE destination_account_id IS NOT NULL',
)
@TableIndex.sql(
  'CREATE INDEX transactions_category_time ON transactions '
  '(category_id, occurred_at_ms, id)',
)
@TableIndex.sql(
  'CREATE INDEX transactions_local_date_kind ON transactions '
  '(local_date, kind)',
)
@TableIndex.sql(
  'CREATE INDEX transactions_source_local_date ON transactions '
  '(source_account_id, local_date)',
)
@TableIndex.sql(
  'CREATE INDEX transactions_destination_local_date ON transactions '
  '(destination_account_id, local_date) WHERE destination_account_id IS NOT NULL',
)
@TableIndex.sql(
  'CREATE UNIQUE INDEX transactions_schedule_occurrence '
  'ON transactions (schedule_occurrence_id) '
  'WHERE schedule_occurrence_id IS NOT NULL',
)
class Transactions extends Table {
  IntColumn get id => integer().autoIncrement()();

  TextColumn get kind => text()();

  @ReferenceName('sourceTransactions')
  IntColumn get sourceAccountId => integer().references(Accounts, #id)();

  @ReferenceName('sourceTransactions')
  TextColumn get currencyCode => text().references(Currencies, #code)();

  /// Positive source amount for ordinary kinds, signed difference for
  /// adjustments.
  IntColumn get amountMinor => integer()();

  @ReferenceName('destinationTransactions')
  IntColumn get destinationAccountId =>
      integer().nullable().references(Accounts, #id)();

  @ReferenceName('destinationTransactions')
  TextColumn get destinationCurrencyCode =>
      text().nullable().references(Currencies, #code)();

  IntColumn get destinationAmountMinor => integer().nullable()();

  IntColumn get categoryId =>
      integer().nullable().references(Categories, #id)();

  /// UTC milliseconds of the recorded instant.
  IntColumn get occurredAtMs => integer()();

  /// Fixed width `YYYY-MM-DD` in the recorded zone.
  TextColumn get localDate => text()();

  TextColumn get timezoneId => text()();

  IntColumn get utcOffsetMinutes => integer()();

  TextColumn get note => text().withDefault(const Constant(''))();

  BoolColumn get isOpeningBalance =>
      boolean().withDefault(const Constant(false))();

  IntColumn get createdAtMs => integer()();

  IntColumn get updatedAtMs => integer()();

  /// Occurrence that automatically produced this row, null for manual entries.
  ///
  /// A deleted transaction leaves its occurrence untouched, so the calendar can
  /// keep showing "posted" and the history of the schedule stays readable.
  @ReferenceName('scheduledTransactions')
  IntColumn get scheduleOccurrenceId =>
      integer().nullable().references(ScheduledOccurrences, #id)();

  @override
  List<String> get customConstraints => <String>[
    "CHECK (kind IN ('income', 'expense', 'transfer', 'adjustment'))",
    "CHECK (typeof(amount_minor) = 'integer')",
    'CHECK (amount_minor BETWEEN -999999999999999 AND 999999999999999)',
    "CHECK (kind = 'adjustment' OR amount_minor > 0)",
    "CHECK (kind <> 'adjustment' OR category_id IS NULL)",
    "CHECK (kind = 'adjustment' OR category_id IS NOT NULL)",
    'CHECK (destination_account_id IS NULL OR '
        '(destination_currency_code IS NOT NULL AND '
        'destination_amount_minor IS NOT NULL))',
    'CHECK (destination_account_id IS NOT NULL OR '
        '(destination_currency_code IS NULL AND '
        'destination_amount_minor IS NULL))',
    "CHECK ((kind = 'transfer') = (destination_account_id IS NOT NULL))",
    'CHECK (destination_account_id IS NULL OR '
        'destination_account_id <> source_account_id)',
    'CHECK (destination_amount_minor IS NULL OR '
        'destination_amount_minor BETWEEN 1 AND 999999999999999)',
    'CHECK (destination_currency_code IS NULL OR '
        'destination_currency_code <> currency_code OR '
        'destination_amount_minor = amount_minor)',
    'CHECK (is_opening_balance IN (0, 1))',
    "CHECK (is_opening_balance = 0 OR kind = 'adjustment')",
    "CHECK (local_date GLOB "
        "'[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]')",
    'CHECK (utc_offset_minutes BETWEEN -720 AND 840)',
    'CHECK (occurred_at_ms >= 0)',
    'CHECK (length(timezone_id) > 0)',
    'CHECK (created_at_ms >= 0)',
    'CHECK (updated_at_ms >= 0)',
  ];
}

/// First level transaction tag groups.
@DataClassName('TagGroupRow')
@TableIndex(name: 'tag_groups_sort', columns: <Symbol>{#sortOrder, #id})
@TableIndex.sql(
  'CREATE UNIQUE INDEX tag_groups_name_key ON tag_groups (name_key)',
)
class TagGroups extends Table {
  IntColumn get id => integer().autoIncrement()();

  TextColumn get name => text()();

  /// Trimmed and NFC normalized name used for uniqueness.
  TextColumn get nameKey => text()();

  IntColumn get sortOrder => integer()();

  @override
  List<String> get customConstraints => <String>[
    "CHECK (length(trim(name)) > 0)",
    'CHECK (length(name_key) > 0)',
    'CHECK (sort_order >= 0)',
  ];
}

/// Transaction tags. Every tag belongs to exactly one group.
@DataClassName('TagRow')
@TableIndex(
  name: 'tags_group_sort',
  columns: <Symbol>{#groupId, #sortOrder, #id},
)
@TableIndex.sql('CREATE UNIQUE INDEX tags_name_key ON tags (name_key)')
class Tags extends Table {
  IntColumn get id => integer().autoIncrement()();

  IntColumn get groupId =>
      integer().references(TagGroups, #id, onDelete: KeyAction.restrict)();

  TextColumn get name => text()();

  /// Trimmed and NFC normalized name used for uniqueness.
  TextColumn get nameKey => text()();

  IntColumn get sortOrder => integer()();

  /// Hidden tags stay on saved transactions and in history filters, but can no
  /// longer be selected for new references.
  BoolColumn get hidden => boolean().withDefault(const Constant(false))();

  @override
  List<String> get customConstraints => <String>[
    "CHECK (length(trim(name)) > 0)",
    'CHECK (length(name_key) > 0)',
    'CHECK (sort_order >= 0)',
    'CHECK (hidden IN (0, 1))',
  ];
}

/// Many to many association between transactions and tags.
///
/// Deleting a transaction clears its associations; deleting a tag that is still
/// referenced is rejected.
@DataClassName('TransactionTagRow')
@TableIndex(
  name: 'transaction_tags_tag_transaction',
  columns: <Symbol>{#tagId, #transactionId},
)
class TransactionTags extends Table {
  IntColumn get transactionId =>
      integer().references(Transactions, #id, onDelete: KeyAction.cascade)();

  IntColumn get tagId =>
      integer().references(Tags, #id, onDelete: KeyAction.restrict)();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{transactionId, tagId};
}

/// Single row application settings.
@DataClassName('AppSettingRow')
class AppSettings extends Table {
  IntColumn get id => integer()();

  TextColumn get creditCardDisplay =>
      text().withDefault(const Constant('debt'))();

  /// Whether form input is snapshotted to `transaction_drafts` automatically.
  BoolColumn get autoSaveDraft => boolean().withDefault(const Constant(true))();

  /// Whether due schedule occurrences are posted without asking.
  ///
  /// Enabled by default on a fresh ledger and when upgrading an older one; a
  /// plan level pause stays independent of this switch.
  BoolColumn get autoPostScheduledTransactions =>
      boolean().withDefault(const Constant(true))();

  /// Whether statistics and the overview mask every amount.
  ///
  /// A presentation only switch: counts, shares and chart shapes stay visible
  /// and no read or derived value is affected.
  BoolColumn get hideBalances => boolean().withDefault(const Constant(false))();

  /// Saved overview component layout, null means the default layout.
  ///
  /// A versioned JSON document; `null` instead of a copy of the default keeps
  /// "this ledger was never customised" readable without comparing documents.
  TextColumn get overviewLayout => text().nullable()();

  /// Saved statistics view preferences, null means every default applies.
  ///
  /// A versioned JSON document holding the period, filter, metric, dimension,
  /// sort and chart type the view last used.
  TextColumn get statisticsPreferences => text().nullable()();

  /// Identifier of the exchange rate data source used by the next refresh.
  TextColumn get exchangeRateSource =>
      text().withDefault(const Constant('euro_central_bank'))();

  /// Seconds a fetched rate stays usable before it is dropped.
  ///
  /// `0` means cached without expiry, any negative value disables the cache so
  /// every visit refreshes, matching the reference product.
  IntColumn get exchangeRateCacheExpiration =>
      integer().withDefault(const Constant(0))();

  /// Whether opening the rates page refreshes once; default off.
  BoolColumn get autoUpdateExchangeRates =>
      boolean().withDefault(const Constant(false))();

  /// Sort order of the rates list: `code`, `name` or `rate`.
  TextColumn get exchangeRateSort =>
      text().withDefault(const Constant('code'))();

  /// Proxy of the refresh requests: `system`, `none` or a proxy URL.
  TextColumn get exchangeRateProxy =>
      text().withDefault(const Constant('system'))();

  /// Whether TLS certificates are accepted unchecked; default off.
  BoolColumn get exchangeRateSkipTlsVerify =>
      boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};

  @override
  List<String> get customConstraints => <String>[
    'CHECK (id = 1)',
    "CHECK (credit_card_display IN ('debt', 'available_credit'))",
    'CHECK (auto_save_draft IN (0, 1))',
    'CHECK (auto_post_scheduled_transactions IN (0, 1))',
    'CHECK (hide_balances IN (0, 1))',
    "CHECK (exchange_rate_source IN ('central_bank_of_argentina', "
        "'national_bank_of_belarus', 'bank_of_canada', "
        "'czech_national_bank', 'danmarks_national_bank', "
        "'euro_central_bank', 'national_bank_of_georgia', "
        "'central_bank_of_hungary', 'bank_of_israel', 'bank_of_italy', "
        "'national_bank_of_kazakhstan', 'central_bank_of_malaysia', "
        "'central_bank_of_myanmar', 'norges_bank', "
        "'national_bank_of_poland', 'national_bank_of_romania', "
        "'bank_of_russia', 'swiss_national_bank', "
        "'national_bank_of_ukraine', 'central_bank_of_uzbekistan', "
        "'user_custom'))",
    'CHECK (exchange_rate_cache_expiration BETWEEN -1 AND 315360000)',
    'CHECK (auto_update_exchange_rates IN (0, 1))',
    "CHECK (exchange_rate_sort IN ('code', 'name', 'rate'))",
    'CHECK (length(trim(exchange_rate_proxy)) > 0)',
    'CHECK (exchange_rate_skip_tls_verify IN (0, 1))',
  ];
}

/// Latest fetched rate of one currency, relative to the base currency.
///
/// The table holds one row per bundled currency, seeded when the ledger is
/// created: a missing value is therefore a real "not set" answer instead of a
/// missing row that would have to be interpreted. A refresh replaces every
/// fetched value at once; manual overrides live in [ExchangeRateOverrides] and
/// are never touched by a refresh.
@DataClassName('ExchangeRateRow')
class ExchangeRates extends Table {
  TextColumn get currency => text().references(Currencies, #code)();

  /// `1 base unit = rateScaled / 1e8` units of this currency; null when the
  /// selected data source did not publish it.
  IntColumn get rateScaled => integer().nullable()();

  /// Identifier of the data source that produced [rateScaled].
  TextColumn get source => text().nullable()();

  /// When [rateScaled] was saved, UTC milliseconds.
  IntColumn get fetchedAtMs => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{currency};

  @override
  List<String> get customConstraints => <String>[
    "CHECK (currency GLOB '[A-Z][A-Z][A-Z]')",
    // Same bounds as `kMinRateScaled` / `kMaxRateScaled` in the domain: drift
    // can only verify literal constraints, so the values are repeated here.
    'CHECK (rate_scaled IS NULL OR '
        '(rate_scaled >= 1 AND rate_scaled <= 9223372036854775807))',
    'CHECK (fetched_at_ms IS NULL OR fetched_at_ms >= 0)',
    'CHECK (source IS NULL OR length(source) > 0)',
    // A refresh time always belongs to a value; only the fixed base row may
    // carry a value without a source, because it is never fetched.
    'CHECK (fetched_at_ms IS NULL OR rate_scaled IS NOT NULL)',
    'CHECK (rate_scaled IS NOT NULL OR source IS NULL)',
    "CHECK (currency <> 'CNY' OR rate_scaled IS NULL OR "
        'rate_scaled = 100000000)',
  ];
}

/// Versioned manual exchange rate overrides.
///
/// The primary key is `(currency, deleted_at_ms)`: every modification marks the
/// current row with the time it stopped being current and inserts a new row at
/// zero. Historical rows are kept for audit, never read by a conversion, and a
/// partial unique index guarantees at most one current row per currency.
@DataClassName('ExchangeRateOverrideRow')
@TableIndex.sql(
  'CREATE UNIQUE INDEX exchange_rate_overrides_current '
  'ON exchange_rate_overrides (currency) WHERE deleted_at_ms = 0',
)
class ExchangeRateOverrides extends Table {
  TextColumn get currency => text().references(Currencies, #code)();

  /// Zero for the current version, the stop time in milliseconds otherwise.
  IntColumn get deletedAtMs => integer()();

  IntColumn get rateScaled => integer()();

  IntColumn get createdAtMs => integer()();

  IntColumn get updatedAtMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{currency, deletedAtMs};

  @override
  List<String> get customConstraints => <String>[
    'CHECK (deleted_at_ms >= 0)',
    'CHECK (rate_scaled >= 1 AND rate_scaled <= 9223372036854775807)',
    'CHECK (created_at_ms >= 0)',
    'CHECK (updated_at_ms >= created_at_ms)',
    "CHECK (currency <> 'CNY')",
  ];
}

/// Registry of complete, readable files in the private no-backup media root.
///
/// Only relative, application generated paths are stored. A row exists only
/// after its file has been fully published, so a committed reference always
/// points at a complete file. Receipt images and imported icons share this
/// registry so reference and cleanup checks stay uniform.
@DataClassName('MediaFileRow')
@TableIndex.sql(
  'CREATE UNIQUE INDEX media_files_relative_path '
  'ON media_files (relative_path)',
)
class MediaFiles extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// Path relative to the media root, e.g. `receipt/2026/…png`.
  TextColumn get relativePath => text()();

  TextColumn get mimeType => text()();

  IntColumn get byteSize => integer()();

  IntColumn get createdAtMs => integer()();

  @override
  List<String> get customConstraints => <String>[
    'CHECK (length(relative_path) > 0)',
    'CHECK (length(relative_path) < 256)',
    "CHECK (relative_path NOT LIKE '/%')",
    "CHECK (relative_path NOT LIKE '%..%')",
    "CHECK (mime_type IN ('image/png', 'image/jpeg', 'image/webp', "
        "'image/svg+xml'))",
    'CHECK (byte_size > 0)',
    'CHECK (created_at_ms >= 0)',
  ];
}

/// Ordered receipt images of one committed transaction.
///
/// A transaction keeps at most ten images; the limit is enforced by the
/// attachment rules before the reference rows are written.
@DataClassName('TransactionAttachmentRow')
@TableIndex(
  name: 'transaction_attachments_media',
  columns: <Symbol>{#mediaFileId},
)
class TransactionAttachments extends Table {
  IntColumn get transactionId =>
      integer().references(Transactions, #id, onDelete: KeyAction.cascade)();

  IntColumn get mediaFileId =>
      integer().references(MediaFiles, #id, onDelete: KeyAction.restrict)();

  IntColumn get sortOrder => integer()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{
    transactionId,
    mediaFileId,
  };

  @override
  List<String> get customConstraints => <String>[
    'CHECK (sort_order BETWEEN 0 AND 9)',
  ];
}

/// Persisted, unfinished form input of one logical editing slot.
///
/// [slotKey] is either `new`, `edit:<transactionId>` or `batch`. The payload is
/// versioned independently of the ledger schema so old input can be decoded or
/// rejected without guessing. A draft is not ledger data: it never affects
/// balances and is revalidated before it can be submitted.
@DataClassName('TransactionDraftRow')
@TableIndex.sql(
  'CREATE UNIQUE INDEX transaction_drafts_slot_key '
  'ON transaction_drafts (slot_key)',
)
class TransactionDrafts extends Table {
  IntColumn get id => integer().autoIncrement()();

  TextColumn get slotKey => text()();

  IntColumn get payloadVersion => integer()();

  TextColumn get payloadJson => text()();

  IntColumn get updatedAtMs => integer()();

  @override
  List<String> get customConstraints => <String>[
    'CHECK (length(slot_key) > 0)',
    'CHECK (payload_version > 0)',
    'CHECK (length(payload_json) > 0)',
    'CHECK (updated_at_ms >= 0)',
  ];
}

/// Media decisions of a draft, keyed by draft and stable batch item key.
///
/// Keeping image links relational means a draft can restore retained images
/// without decoding an old payload format. [draftItemKey] is empty for single
/// entry and the stable local batch identity otherwise.
@DataClassName('DraftAttachmentRow')
@TableIndex(name: 'draft_attachments_media', columns: <Symbol>{#mediaFileId})
class DraftAttachments extends Table {
  IntColumn get draftId => integer().references(
    TransactionDrafts,
    #id,
    onDelete: KeyAction.cascade,
  )();

  TextColumn get draftItemKey => text().withDefault(const Constant(''))();

  IntColumn get mediaFileId =>
      integer().references(MediaFiles, #id, onDelete: KeyAction.restrict)();

  IntColumn get sortOrder => integer()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{
    draftId,
    draftItemKey,
    mediaFileId,
  };

  @override
  List<String> get customConstraints => <String>[
    'CHECK (sort_order BETWEEN 0 AND 9)',
  ];
}

/// One ordinary (income, expense or transfer) transaction template.
///
/// A template stores the fields a new entry needs and nothing that belongs to a
/// single occurrence: no occurrence time, no attachment, no adjustment target
/// and no schedule. Amounts are interpreted by the referenced accounts, so no
/// redundant currency column is stored and a template reference locks the
/// account currency exactly like a transaction reference does.
///
/// Names are not unique: duplicate names stay separate identities chosen by
/// stable id and order.
@DataClassName('TransactionTemplateRow')
@TableIndex(
  name: 'transaction_templates_sort',
  columns: <Symbol>{#sortOrder, #id},
)
@TableIndex(
  name: 'transaction_templates_source',
  columns: <Symbol>{#sourceAccountId},
)
@TableIndex.sql(
  'CREATE INDEX transaction_templates_destination '
  'ON transaction_templates (destination_account_id) '
  'WHERE destination_account_id IS NOT NULL',
)
@TableIndex(
  name: 'transaction_templates_category',
  columns: <Symbol>{#categoryId},
)
class TransactionTemplates extends Table {
  IntColumn get id => integer().autoIncrement()();

  TextColumn get name => text()();

  TextColumn get kind => text()();

  @ReferenceName('sourceTemplates')
  IntColumn get sourceAccountId =>
      integer().references(Accounts, #id, onDelete: KeyAction.restrict)();

  IntColumn get amountMinor => integer()();

  @ReferenceName('destinationTemplates')
  IntColumn get destinationAccountId => integer().nullable().references(
    Accounts,
    #id,
    onDelete: KeyAction.restrict,
  )();

  IntColumn get destinationAmountMinor => integer().nullable()();

  @ReferenceName('categoryTemplates')
  IntColumn get categoryId =>
      integer().references(Categories, #id, onDelete: KeyAction.restrict)();

  TextColumn get note => text().withDefault(const Constant(''))();

  BoolColumn get hidden => boolean().withDefault(const Constant(false))();

  IntColumn get sortOrder => integer()();

  @override
  List<String> get customConstraints => <String>[
    "CHECK (kind IN ('income', 'expense', 'transfer'))",
    "CHECK (length(trim(name)) > 0)",
    'CHECK (amount_minor BETWEEN 1 AND 999999999999999)',
    'CHECK (destination_account_id IS NULL OR '
        '(destination_amount_minor BETWEEN 1 AND 999999999999999))',
    'CHECK ((destination_account_id IS NULL) = '
        '(destination_amount_minor IS NULL))',
    'CHECK (destination_account_id IS NULL OR '
        'destination_account_id <> source_account_id)',
    "CHECK ((kind = 'transfer') = (destination_account_id IS NOT NULL))",
    'CHECK (hidden IN (0, 1))',
    'CHECK (sort_order >= 0)',
  ];
}

/// Many to many association between templates and their final tag set.
///
/// Deleting a template clears its own tag links; deleting a tag that a template
/// still uses is rejected.
@DataClassName('TemplateTagRow')
@TableIndex(
  name: 'template_tags_tag_template',
  columns: <Symbol>{#tagId, #templateId},
)
class TemplateTags extends Table {
  IntColumn get templateId => integer().references(
    TransactionTemplates,
    #id,
    onDelete: KeyAction.cascade,
  )();

  IntColumn get tagId =>
      integer().references(Tags, #id, onDelete: KeyAction.restrict)();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{templateId, tagId};
}

/// One imported icon shared by account groups, accounts and categories.
///
/// Each custom icon owns exactly one media row. Deletion is rejected while an
/// account group, account or category still references the icon.
@DataClassName('CustomIconRow')
class CustomIcons extends Table {
  IntColumn get id => integer().autoIncrement()();

  TextColumn get name => text()();

  IntColumn get mediaFileId =>
      integer().references(MediaFiles, #id, onDelete: KeyAction.restrict)();

  IntColumn get createdAtMs => integer()();

  @override
  List<String> get customConstraints => <String>[
    "CHECK (length(trim(name)) > 0)",
    'CHECK (created_at_ms >= 0)',
  ];

  @override
  List<Set<Column<Object>>> get uniqueKeys => <Set<Column<Object>>>[
    <Column<Object>>{mediaFileId},
  ];
}

/// One recurring plan: a template plus a calendar rule, a zone and a cursor.
///
/// The plan owns exactly one ordinary template row through [templateId]; a plan
/// without a template is a soft deleted plan that keeps its identity for history
/// while its pending occurrences are cancelled and its future dates stop being
/// generated. [nextScanFromMs] is the inclusive UTC boundary of the next range
/// that has not been scanned yet, so a committed scan can always be resumed.
@DataClassName('ScheduledPlanRow')
@TableIndex(name: 'scheduled_plans_template', columns: <Symbol>{#templateId})
@TableIndex.sql(
  'CREATE INDEX scheduled_plans_scan ON scheduled_plans '
  '(deleted_at_ms, next_scan_from_ms)',
)
class ScheduledPlans extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// Ordinary template holding the transaction fields of this plan.
  ///
  /// Restricted so a template owned by a plan is never deleted by the ordinary
  /// template maintenance path; deleting the plan clears the relation first.
  IntColumn get templateId => integer().nullable().references(
    TransactionTemplates,
    #id,
    onDelete: KeyAction.restrict,
  )();

  /// Offline IANA identifier the rule is evaluated in.
  TextColumn get timezoneId => text()();

  /// Inclusive first nominal day, fixed width `YYYY-MM-DD`.
  TextColumn get startDate => text()();

  /// Inclusive last nominal day, null when the plan never ends.
  TextColumn get endDate => text().nullable()();

  /// Wall clock time of day in [timezoneId], minutes from local midnight.
  IntColumn get localMinuteOfDay => integer()();

  /// Calendar rule kind: `daily`, `weekly`, `monthly`, `yearly`, `every_n_days`.
  TextColumn get frequency => text()();

  /// Positive day interval of `every_n_days`, null for every other rule.
  IntColumn get intervalDays => integer().nullable()();

  /// Whether the plan itself is paused. The global switch stays separate.
  BoolColumn get paused => boolean().withDefault(const Constant(false))();

  /// Inclusive UTC boundary the next scan starts from.
  IntColumn get nextScanFromMs => integer()();

  /// Soft delete marker: history stays readable, nothing is generated after it.
  IntColumn get deletedAtMs => integer().nullable()();

  IntColumn get createdAtMs => integer()();

  IntColumn get updatedAtMs => integer()();

  @override
  List<Set<Column<Object>>> get uniqueKeys => <Set<Column<Object>>>[
    <Column<Object>>{templateId},
  ];

  @override
  List<String> get customConstraints => <String>[
    "CHECK (frequency IN ('daily', 'weekly', 'monthly', 'yearly', "
        "'every_n_days'))",
    "CHECK (local_minute_of_day BETWEEN 0 AND 1439)",
    "CHECK (start_date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]')",
    "CHECK (end_date IS NULL OR "
        "end_date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]')",
    'CHECK (end_date IS NULL OR end_date >= start_date)',
    'CHECK (length(timezone_id) > 0)',
    'CHECK (paused IN (0, 1))',
    "CHECK ((frequency = 'every_n_days') = (interval_days IS NOT NULL))",
    'CHECK (interval_days IS NULL OR interval_days > 0)',
    'CHECK (next_scan_from_ms >= 0)',
    'CHECK (deleted_at_ms IS NULL OR deleted_at_ms > 0)',
    'CHECK (created_at_ms >= 0)',
    'CHECK (updated_at_ms >= 0)',
  ];
}

/// One selected value of a plan rule, keyed by rule kind.
///
/// [kind] is `weekday` (ISO 1 Monday to 7 Sunday), `month_day` (1 to 28 for a
/// fixed day, 29 for the month end, 30 for the second last and 31 for the third
/// last day) or `yearly_date` (month times 100 plus day, e.g. 229 for 29 Feb).
@DataClassName('ScheduledPlanRuleValueRow')
class ScheduledPlanRuleValues extends Table {
  IntColumn get planId =>
      integer().references(ScheduledPlans, #id, onDelete: KeyAction.cascade)();

  TextColumn get kind => text()();

  IntColumn get value => integer()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{planId, kind, value};

  @override
  List<String> get customConstraints => <String>[
    "CHECK (kind IN ('weekday', 'month_day', 'yearly_date'))",
    "CHECK ((kind = 'weekday' AND value BETWEEN 1 AND 7) "
        "OR (kind = 'month_day' AND value BETWEEN 1 AND 31) "
        "OR (kind = 'yearly_date' AND value BETWEEN 101 AND 1231))",
  ];
}

/// One due occurrence of a plan, persisted with its own snapshot.
///
/// The row is the stable identity `(plan_id, scheduled_local_date)` used to
/// de-duplicate repeated triggers. Its transaction snapshot columns are plain
/// values, not foreign keys: a historical or pending occurrence never blocks
/// deleting a category, tag or account, and posting re-checks every reference
/// against the current ledger instead.
@DataClassName('ScheduledOccurrenceRow')
@TableIndex.sql(
  'CREATE UNIQUE INDEX scheduled_occurrences_nominal_day '
  'ON scheduled_occurrences (plan_id, scheduled_local_date)',
)
@TableIndex(
  name: 'scheduled_occurrences_status_time',
  columns: <Symbol>{#status, #actualOccurredAtMs},
)
@TableIndex(
  name: 'scheduled_occurrences_actual_date',
  columns: <Symbol>{#actualLocalDate},
)
@TableIndex(
  name: 'scheduled_occurrences_nominal',
  columns: <Symbol>{#scheduledLocalDate},
)
class ScheduledOccurrences extends Table {
  IntColumn get id => integer().autoIncrement()();

  IntColumn get planId =>
      integer().references(ScheduledPlans, #id, onDelete: KeyAction.restrict)();

  /// Nominal day of the rule, `YYYY-MM-DD`; the de-duplication identity.
  TextColumn get scheduledLocalDate => text()();

  /// Plan zone the nominal wall clock was resolved in.
  TextColumn get timezoneId => text()();

  /// Resolved UTC instant actually recorded on the transaction.
  IntColumn get actualOccurredAtMs => integer()();

  /// Local calendar day of [actualOccurredAtMs] in [timezoneId].
  TextColumn get actualLocalDate => text()();

  IntColumn get utcOffsetMinutes => integer()();

  /// `pending`, `posted`, `skipped` or `cancelled`.
  TextColumn get status => text()();

  /// Why a `skipped` row was not posted: `plan_paused` or `auto_post_disabled`.
  TextColumn get skipReason => text().nullable()();

  // ---------------------------------------------------------------------------
  // Snapshot of the template fields at scan time
  // ---------------------------------------------------------------------------

  TextColumn get planName => text()();

  TextColumn get kind => text()();

  IntColumn get sourceAccountId => integer()();

  IntColumn get amountMinor => integer()();

  /// Source side currency this amount was captured with.
  ///
  /// Posting compares it with the latest account currency, so an amount is never
  /// reinterpreted after the account gained or lost its currency lock.
  TextColumn get currencyCode => text()();

  IntColumn get destinationAccountId => integer().nullable()();

  IntColumn get destinationAmountMinor => integer().nullable()();

  /// Destination side currency, present exactly when the target account is.
  TextColumn get destinationCurrencyCode => text().nullable()();

  IntColumn get categoryId => integer().nullable()();

  TextColumn get note => text().withDefault(const Constant(''))();

  /// Snapshot of the final tag set, as a JSON array of tag ids.
  TextColumn get tagIdsJson => text().withDefault(const Constant('[]'))();

  /// Structured failure of the last posting attempt; null while clean.
  TextColumn get failureCode => text().nullable()();

  /// Field of the occurrence the failure points at, for the correction form.
  TextColumn get failureField => text().nullable()();

  TextColumn get failureMessage => text().nullable()();

  IntColumn get createdAtMs => integer()();

  IntColumn get updatedAtMs => integer()();

  @override
  List<String> get customConstraints => <String>[
    "CHECK (status IN ('pending', 'posted', 'skipped', 'cancelled'))",
    "CHECK (status = 'skipped' OR skip_reason IS NULL)",
    "CHECK (skip_reason IS NULL OR skip_reason IN ('plan_paused', "
        "'auto_post_disabled'))",
    "CHECK (kind IN ('income', 'expense', 'transfer'))",
    "CHECK (scheduled_local_date GLOB "
        "'[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]')",
    "CHECK (actual_local_date GLOB "
        "'[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]')",
    'CHECK (utc_offset_minutes BETWEEN -720 AND 840)',
    'CHECK (actual_occurred_at_ms >= 0)',
    'CHECK (amount_minor BETWEEN 1 AND 999999999999999)',
    'CHECK (destination_amount_minor IS NULL OR '
        '(destination_amount_minor BETWEEN 1 AND 999999999999999))',
    'CHECK ((destination_account_id IS NULL) = '
        '(destination_amount_minor IS NULL))',
    "CHECK ((kind = 'transfer') = (destination_account_id IS NOT NULL))",
    'CHECK (length(currency_code) > 0)',
    'CHECK ((destination_account_id IS NULL) = '
        '(destination_currency_code IS NULL))',
    'CHECK (plan_name <> \'\')',
    'CHECK (created_at_ms >= 0)',
    'CHECK (updated_at_ms >= 0)',
  ];
}
