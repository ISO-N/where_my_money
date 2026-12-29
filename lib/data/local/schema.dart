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
  await batch.commit(noResult: true);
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
