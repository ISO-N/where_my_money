import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../domain/receipt.dart';

const _addDefaultAccount =
    'ALTER TABLE ledgers ADD COLUMN default_account TEXT '
    'REFERENCES accounts(id) ON DELETE SET NULL';

Future<void> upgradeSchema(
  Database database,
  int oldVersion,
  int newVersion,
) async {
  final batch = database.batch();
  if (oldVersion < 2 && newVersion >= 2) batch.execute(_addDefaultAccount);
  if (oldVersion < 3 && newVersion >= 3) _createTemplates(batch);
  if (oldVersion < 4 && newVersion >= 4) _addRefunds(batch);
  if (oldVersion < 5 && newVersion >= 5) _extendRates(batch);
  await batch.commit(noResult: true);
}

void _extendRates(Batch batch) {
  batch.execute(
    "ALTER TABLE profile ADD COLUMN rate_provider TEXT NOT NULL DEFAULT 'frankfurter'",
  );
  batch.execute(
    'ALTER TABLE profile ADD COLUMN rate_auto_update INTEGER NOT NULL DEFAULT 1',
  );
  batch.execute(
    'ALTER TABLE profile ADD COLUMN rate_cache_seconds INTEGER NOT NULL DEFAULT 0',
  );
  for (final column in [
    'provider TEXT',
    'numerator TEXT',
    'denominator TEXT',
  ]) {
    batch.execute('ALTER TABLE transaction_fx ADD COLUMN $column');
  }
  batch.execute(
    "UPDATE transaction_fx SET provider=CASE WHEN manual=1 THEN 'user_custom' ELSE 'frankfurter' END",
  );
  batch.execute('''CREATE TABLE exchange_rate_v5 (
    source TEXT NOT NULL, target TEXT NOT NULL, day TEXT NOT NULL, rate TEXT NOT NULL,
    manual INTEGER NOT NULL, fetched INTEGER NOT NULL, provider TEXT NOT NULL,
    numerator TEXT, denominator TEXT,
    PRIMARY KEY(source,target,day,provider)
  )''');
  batch.execute(
    '''INSERT INTO exchange_rate_v5
    (source,target,day,rate,manual,fetched,provider)
    SELECT source,target,day,rate,manual,fetched,
      CASE WHEN manual=1 THEN 'user_custom' ELSE 'frankfurter' END FROM exchange_rate''',
  );
  batch.execute('DROP TABLE exchange_rate');
  batch.execute('ALTER TABLE exchange_rate_v5 RENAME TO exchange_rate');
  batch.execute('''CREATE TABLE rate_refresh (
    provider TEXT PRIMARY KEY, checked INTEGER NOT NULL, day TEXT NOT NULL,
    complete INTEGER NOT NULL DEFAULT 0
  )''');
}

void _addRefunds(Batch batch) {
  batch.execute(
    'ALTER TABLE transactions ADD COLUMN refund_of TEXT REFERENCES transactions(id)',
  );
  batch.execute(
    'ALTER TABLE line_item ADD COLUMN original_item TEXT REFERENCES line_item(id)',
  );
  batch.execute(
    'ALTER TABLE line_item ADD COLUMN returned_quantity INTEGER CHECK(returned_quantity>=0)',
  );
  batch.execute('CREATE INDEX refunds_by_original ON transactions(refund_of)');
  batch.execute(
    'CREATE UNIQUE INDEX refund_product_once ON line_item(tx,original_item) '
    'WHERE original_item IS NOT NULL',
  );
}

void _createTemplates(Batch batch) {
  batch.execute('''CREATE TABLE entry_template (
    id TEXT PRIMARY KEY, version INTEGER NOT NULL, name TEXT NOT NULL, type TEXT NOT NULL,
    currency TEXT NOT NULL, total INTEGER CHECK(total>0), title TEXT NOT NULL, note TEXT NOT NULL,
    ledger TEXT REFERENCES ledgers(id), category TEXT NOT NULL REFERENCES categories(id)
  )''');
  batch.execute('''CREATE TABLE template_item (
    template TEXT NOT NULL REFERENCES entry_template(id) ON DELETE CASCADE,
    position INTEGER NOT NULL, ledger TEXT NOT NULL REFERENCES ledgers(id),
    category TEXT NOT NULL REFERENCES categories(id), name TEXT NOT NULL,
    price INTEGER CHECK(price>0), quantity INTEGER CHECK(quantity>0),
    fixed_discount INTEGER CHECK(fixed_discount>=0), PRIMARY KEY(template,position)
  )''');
  batch.execute('''CREATE TABLE template_payment (
    template TEXT NOT NULL REFERENCES entry_template(id) ON DELETE CASCADE,
    position INTEGER NOT NULL, account TEXT NOT NULL REFERENCES accounts(id),
    settled INTEGER CHECK(settled>0), actual INTEGER CHECK(actual>0),
    PRIMARY KEY(template,position), UNIQUE(template,account)
  )''');
}

// One database corresponds to one personal data set on the device.
Future<void> createSchema(Database database, int version) async {
  final batch = database.batch();
  batch.execute('''CREATE TABLE profile (
    id TEXT PRIMARY KEY, base TEXT NOT NULL
  )''');
  batch.execute('''CREATE TABLE ledgers (
    id TEXT PRIMARY KEY, label TEXT NOT NULL UNIQUE
  )''');
  batch.execute('''CREATE TABLE categories (
    id TEXT PRIMARY KEY, parent TEXT NOT NULL, label TEXT NOT NULL,
    kind TEXT NOT NULL, color INTEGER NOT NULL, icon INTEGER NOT NULL
  )''');
  batch.execute('''CREATE TABLE accounts (
    id TEXT PRIMARY KEY, name TEXT NOT NULL, type TEXT NOT NULL,
    group_name TEXT NOT NULL, currency TEXT NOT NULL, opening INTEGER NOT NULL,
    icon INTEGER, color INTEGER NOT NULL, UNIQUE(group_name,name,currency)
  )''');
  if (version >= 2) batch.execute(_addDefaultAccount);
  if (version >= 3) _createTemplates(batch);
  batch.execute('''CREATE TABLE transactions (
    id TEXT PRIMARY KEY, version INTEGER NOT NULL, type TEXT NOT NULL,
    occurred INTEGER NOT NULL, offset_minutes INTEGER NOT NULL, currency TEXT NOT NULL,
    total INTEGER NOT NULL CHECK(total>0), title TEXT NOT NULL, note TEXT NOT NULL
  )''');
  batch.execute('CREATE INDEX by_time ON transactions(occurred DESC)');
  batch.execute('''CREATE TABLE account_movement (
    id TEXT PRIMARY KEY, tx TEXT NOT NULL REFERENCES transactions(id) ON DELETE CASCADE,
    position INTEGER NOT NULL, account TEXT NOT NULL REFERENCES accounts(id),
    amount INTEGER NOT NULL CHECK(amount<>0), settled INTEGER NOT NULL CHECK(settled>0),
    UNIQUE(tx,account), UNIQUE(tx,position)
  )''');
  batch.execute(
    'CREATE INDEX payments_by_account ON account_movement(account,tx)',
  );
  batch.execute('''CREATE TABLE line_item (
    id TEXT PRIMARY KEY, tx TEXT NOT NULL REFERENCES transactions(id) ON DELETE CASCADE,
    position INTEGER NOT NULL, ledger TEXT NOT NULL REFERENCES ledgers(id),
    category TEXT NOT NULL REFERENCES categories(id), name TEXT NOT NULL,
    price INTEGER NOT NULL CHECK(price>0), quantity INTEGER NOT NULL CHECK(quantity>0),
    fixed_discount INTEGER CHECK(fixed_discount>=0), actual INTEGER NOT NULL,
    UNIQUE(tx,position)
  )''');
  batch.execute('CREATE INDEX by_book ON line_item(ledger,category,tx)');
  batch.execute('''CREATE TABLE asset_valuation (
    id TEXT PRIMARY KEY, account TEXT NOT NULL REFERENCES accounts(id), version INTEGER NOT NULL,
    occurred INTEGER NOT NULL, offset_minutes INTEGER NOT NULL, value INTEGER NOT NULL CHECK(value>=0),
    note TEXT NOT NULL, UNIQUE(account,occurred)
  )''');
  batch.execute('''CREATE TABLE exchange_rate (
    source TEXT NOT NULL, target TEXT NOT NULL, day TEXT NOT NULL, rate TEXT NOT NULL,
    manual INTEGER NOT NULL, fetched INTEGER NOT NULL, PRIMARY KEY(source,target,day,manual)
  )''');
  batch.execute('''CREATE TABLE transaction_fx (
    tx TEXT NOT NULL REFERENCES transactions(id) ON DELETE CASCADE,
    source TEXT NOT NULL, target TEXT NOT NULL, day TEXT NOT NULL,
    rate TEXT NOT NULL, manual INTEGER NOT NULL, PRIMARY KEY(tx,target)
  )''');
  batch.execute('''CREATE TABLE attachments (
    file TEXT PRIMARY KEY, tx TEXT NOT NULL REFERENCES transactions(id) ON DELETE CASCADE
  )''');
  batch.execute('CREATE INDEX photos_by_entry ON attachments(tx)');
  // A new edit supersedes an unsent edit. Acknowledgements match the operation id.
  batch.execute('''CREATE TABLE pending_changes (
    entity TEXT NOT NULL, record_id TEXT NOT NULL, operation_id TEXT NOT NULL UNIQUE,
    deleted INTEGER NOT NULL, PRIMARY KEY(entity,record_id)
  )''');
  if (version >= 4) _addRefunds(batch);
  if (version >= 5) _extendRates(batch);
  batch.insert('profile', {'id': const Uuid().v4(), 'base': 'CNY'});
  for (final book in Ledger.values) {
    batch.insert('ledgers', {'id': book.id, 'label': book.label});
  }
  for (final c in Category.values) {
    batch.insert('categories', {
      'id': c.id,
      'parent': c.parent,
      'label': c.label,
      'kind': c.kind.name,
      'color': c.color,
      'icon': c.iconId,
    });
  }
  await batch.commit(noResult: true);
}
