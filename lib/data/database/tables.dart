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

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};

  @override
  List<String> get customConstraints => <String>[
    'CHECK (id = 1)',
    "CHECK (credit_card_display IN ('debt', 'available_credit'))",
    'CHECK (auto_save_draft IN (0, 1))',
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
  IntColumn get draftId =>
      integer().references(TransactionDrafts, #id, onDelete: KeyAction.cascade)();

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
  IntColumn get destinationAccountId => integer()
      .nullable()
      .references(Accounts, #id, onDelete: KeyAction.restrict)();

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
  IntColumn get templateId => integer()
      .references(TransactionTemplates, #id, onDelete: KeyAction.cascade)();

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
