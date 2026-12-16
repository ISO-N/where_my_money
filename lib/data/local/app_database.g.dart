// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class Accounts extends Table with TableInfo<Accounts, Account> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  Accounts(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL PRIMARY KEY CHECK (length(id) = 36 AND substr(id, 15, 1) = \'7\' AND substr(id, 20, 1) IN (\'8\', \'9\', \'a\', \'b\'))',
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (length(trim(name)) BETWEEN 1 AND 64)',
  );
  static const VerificationMeta _nameKeyMeta = const VerificationMeta(
    'nameKey',
  );
  late final GeneratedColumn<String> nameKey = GeneratedColumn<String>(
    'name_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (length(name_key) > 0)',
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints:
        'NOT NULL DEFAULT \'leaf\' CHECK (kind IN (\'leaf\', \'group\'))',
    defaultValue: const CustomExpression('\'leaf\''),
  );
  static const VerificationMeta _parentIdMeta = const VerificationMeta(
    'parentId',
  );
  late final GeneratedColumn<String> parentId = GeneratedColumn<String>(
    'parent_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: 'REFERENCES accounts(id) ON DELETE RESTRICT',
  );
  static const VerificationMeta _accountTypeMeta = const VerificationMeta(
    'accountType',
  );
  late final GeneratedColumn<String> accountType = GeneratedColumn<String>(
    'account_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (account_type IN (\'cash\', \'bank\', \'credit_card\', \'investment\', \'receivable\', \'payable\', \'other\'))',
  );
  static const VerificationMeta _natureMeta = const VerificationMeta('nature');
  late final GeneratedColumn<String> nature = GeneratedColumn<String>(
    'nature',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (nature IN (\'asset\', \'liability\'))',
  );
  static const VerificationMeta _currencyCodeMeta = const VerificationMeta(
    'currencyCode',
  );
  late final GeneratedColumn<String> currencyCode = GeneratedColumn<String>(
    'currency_code',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: 'CHECK (currency_code IS NULL OR (length(currency_code) = 3 AND currency_code NOT GLOB \'*[^A-Z]*\'))',
  );
  static const VerificationMeta _iconKeyMeta = const VerificationMeta(
    'iconKey',
  );
  late final GeneratedColumn<String> iconKey = GeneratedColumn<String>(
    'icon_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT \'wallet\'',
    defaultValue: const CustomExpression('\'wallet\''),
  );
  static const VerificationMeta _colorArgbMeta = const VerificationMeta(
    'colorArgb',
  );
  late final GeneratedColumn<int> colorArgb = GeneratedColumn<int>(
    'color_argb',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 4283215696 CHECK (color_argb BETWEEN 0 AND 4294967295)',
    defaultValue: const CustomExpression('4283215696'),
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 0',
    defaultValue: const CustomExpression('0'),
  );
  static const VerificationMeta _isHiddenMeta = const VerificationMeta(
    'isHidden',
  );
  late final GeneratedColumn<int> isHidden = GeneratedColumn<int>(
    'is_hidden',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 0 CHECK (is_hidden IN (0, 1))',
    defaultValue: const CustomExpression('0'),
  );
  static const VerificationMeta _includeInStatisticsMeta =
      const VerificationMeta('includeInStatistics');
  late final GeneratedColumn<int> includeInStatistics = GeneratedColumn<int>(
    'include_in_statistics',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints:
        'NOT NULL DEFAULT 1 CHECK (include_in_statistics IN (0, 1))',
    defaultValue: const CustomExpression('1'),
  );
  static const VerificationMeta _noteMeta = const VerificationMeta('note');
  late final GeneratedColumn<String> note = GeneratedColumn<String>(
    'note',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT \'\' CHECK (length(note) <= 1000)',
    defaultValue: const CustomExpression('\'\''),
  );
  static const VerificationMeta _statementDayMeta = const VerificationMeta(
    'statementDay',
  );
  late final GeneratedColumn<int> statementDay = GeneratedColumn<int>(
    'statement_day',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'CHECK (statement_day BETWEEN 1 AND 31)',
  );
  static const VerificationMeta _creditLimitMinorMeta = const VerificationMeta(
    'creditLimitMinor',
  );
  late final GeneratedColumn<int> creditLimitMinor = GeneratedColumn<int>(
    'credit_limit_minor',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'CHECK (credit_limit_minor >= 0)',
  );
  static const VerificationMeta _reconciledUntilAtMeta = const VerificationMeta(
    'reconciledUntilAt',
  );
  late final GeneratedColumn<int> reconciledUntilAt = GeneratedColumn<int>(
    'reconciled_until_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'CHECK (reconciled_until_at >= 0)',
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (created_at >= 0)',
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (updated_at >= created_at)',
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'CHECK (deleted_at IS NULL OR (deleted_at >= created_at AND updated_at >= deleted_at))',
  );
  static const VerificationMeta _revisionMeta = const VerificationMeta(
    'revision',
  );
  late final GeneratedColumn<int> revision = GeneratedColumn<int>(
    'revision',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 1 CHECK (revision >= 1)',
    defaultValue: const CustomExpression('1'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    nameKey,
    kind,
    parentId,
    accountType,
    nature,
    currencyCode,
    iconKey,
    colorArgb,
    sortOrder,
    isHidden,
    includeInStatistics,
    note,
    statementDay,
    creditLimitMinor,
    reconciledUntilAt,
    createdAt,
    updatedAt,
    deletedAt,
    revision,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'accounts';
  @override
  VerificationContext validateIntegrity(
    Insertable<Account> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('name_key')) {
      context.handle(
        _nameKeyMeta,
        nameKey.isAcceptableOrUnknown(data['name_key']!, _nameKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_nameKeyMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    }
    if (data.containsKey('parent_id')) {
      context.handle(
        _parentIdMeta,
        parentId.isAcceptableOrUnknown(data['parent_id']!, _parentIdMeta),
      );
    }
    if (data.containsKey('account_type')) {
      context.handle(
        _accountTypeMeta,
        accountType.isAcceptableOrUnknown(
          data['account_type']!,
          _accountTypeMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_accountTypeMeta);
    }
    if (data.containsKey('nature')) {
      context.handle(
        _natureMeta,
        nature.isAcceptableOrUnknown(data['nature']!, _natureMeta),
      );
    } else if (isInserting) {
      context.missing(_natureMeta);
    }
    if (data.containsKey('currency_code')) {
      context.handle(
        _currencyCodeMeta,
        currencyCode.isAcceptableOrUnknown(
          data['currency_code']!,
          _currencyCodeMeta,
        ),
      );
    }
    if (data.containsKey('icon_key')) {
      context.handle(
        _iconKeyMeta,
        iconKey.isAcceptableOrUnknown(data['icon_key']!, _iconKeyMeta),
      );
    }
    if (data.containsKey('color_argb')) {
      context.handle(
        _colorArgbMeta,
        colorArgb.isAcceptableOrUnknown(data['color_argb']!, _colorArgbMeta),
      );
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    }
    if (data.containsKey('is_hidden')) {
      context.handle(
        _isHiddenMeta,
        isHidden.isAcceptableOrUnknown(data['is_hidden']!, _isHiddenMeta),
      );
    }
    if (data.containsKey('include_in_statistics')) {
      context.handle(
        _includeInStatisticsMeta,
        includeInStatistics.isAcceptableOrUnknown(
          data['include_in_statistics']!,
          _includeInStatisticsMeta,
        ),
      );
    }
    if (data.containsKey('note')) {
      context.handle(
        _noteMeta,
        note.isAcceptableOrUnknown(data['note']!, _noteMeta),
      );
    }
    if (data.containsKey('statement_day')) {
      context.handle(
        _statementDayMeta,
        statementDay.isAcceptableOrUnknown(
          data['statement_day']!,
          _statementDayMeta,
        ),
      );
    }
    if (data.containsKey('credit_limit_minor')) {
      context.handle(
        _creditLimitMinorMeta,
        creditLimitMinor.isAcceptableOrUnknown(
          data['credit_limit_minor']!,
          _creditLimitMinorMeta,
        ),
      );
    }
    if (data.containsKey('reconciled_until_at')) {
      context.handle(
        _reconciledUntilAtMeta,
        reconciledUntilAt.isAcceptableOrUnknown(
          data['reconciled_until_at']!,
          _reconciledUntilAtMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('revision')) {
      context.handle(
        _revisionMeta,
        revision.isAcceptableOrUnknown(data['revision']!, _revisionMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {id, currencyCode},
  ];
  @override
  Account map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Account(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      nameKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name_key'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      parentId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}parent_id'],
      ),
      accountType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}account_type'],
      )!,
      nature: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}nature'],
      )!,
      currencyCode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}currency_code'],
      ),
      iconKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}icon_key'],
      )!,
      colorArgb: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}color_argb'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      isHidden: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}is_hidden'],
      )!,
      includeInStatistics: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}include_in_statistics'],
      )!,
      note: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}note'],
      )!,
      statementDay: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}statement_day'],
      ),
      creditLimitMinor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}credit_limit_minor'],
      ),
      reconciledUntilAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}reconciled_until_at'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      revision: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}revision'],
      )!,
    );
  }

  @override
  Accounts createAlias(String alias) {
    return Accounts(attachedDatabase, alias);
  }

  @override
  bool get isStrict => true;
  @override
  List<String> get customConstraints => const [
    'UNIQUE (id, currency_code)',
    'CHECK (parent_id IS NULL OR parent_id <> id)',
    'CHECK ((kind = \'leaf\' AND currency_code IS NOT NULL) OR (kind = \'group\' AND currency_code IS NULL AND parent_id IS NULL))',
  ];
  @override
  bool get dontWriteConstraints => true;
}

class Account extends DataClass implements Insertable<Account> {
  final String id;
  final String name;
  final String nameKey;
  final String kind;
  final String? parentId;
  final String accountType;
  final String nature;
  final String? currencyCode;
  final String iconKey;
  final int colorArgb;
  final int sortOrder;
  final int isHidden;
  final int includeInStatistics;
  final String note;
  final int? statementDay;
  final int? creditLimitMinor;
  final int? reconciledUntilAt;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;
  final int revision;
  const Account({
    required this.id,
    required this.name,
    required this.nameKey,
    required this.kind,
    this.parentId,
    required this.accountType,
    required this.nature,
    this.currencyCode,
    required this.iconKey,
    required this.colorArgb,
    required this.sortOrder,
    required this.isHidden,
    required this.includeInStatistics,
    required this.note,
    this.statementDay,
    this.creditLimitMinor,
    this.reconciledUntilAt,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    required this.revision,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['name_key'] = Variable<String>(nameKey);
    map['kind'] = Variable<String>(kind);
    if (!nullToAbsent || parentId != null) {
      map['parent_id'] = Variable<String>(parentId);
    }
    map['account_type'] = Variable<String>(accountType);
    map['nature'] = Variable<String>(nature);
    if (!nullToAbsent || currencyCode != null) {
      map['currency_code'] = Variable<String>(currencyCode);
    }
    map['icon_key'] = Variable<String>(iconKey);
    map['color_argb'] = Variable<int>(colorArgb);
    map['sort_order'] = Variable<int>(sortOrder);
    map['is_hidden'] = Variable<int>(isHidden);
    map['include_in_statistics'] = Variable<int>(includeInStatistics);
    map['note'] = Variable<String>(note);
    if (!nullToAbsent || statementDay != null) {
      map['statement_day'] = Variable<int>(statementDay);
    }
    if (!nullToAbsent || creditLimitMinor != null) {
      map['credit_limit_minor'] = Variable<int>(creditLimitMinor);
    }
    if (!nullToAbsent || reconciledUntilAt != null) {
      map['reconciled_until_at'] = Variable<int>(reconciledUntilAt);
    }
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['revision'] = Variable<int>(revision);
    return map;
  }

  AccountsCompanion toCompanion(bool nullToAbsent) {
    return AccountsCompanion(
      id: Value(id),
      name: Value(name),
      nameKey: Value(nameKey),
      kind: Value(kind),
      parentId: parentId == null && nullToAbsent
          ? const Value.absent()
          : Value(parentId),
      accountType: Value(accountType),
      nature: Value(nature),
      currencyCode: currencyCode == null && nullToAbsent
          ? const Value.absent()
          : Value(currencyCode),
      iconKey: Value(iconKey),
      colorArgb: Value(colorArgb),
      sortOrder: Value(sortOrder),
      isHidden: Value(isHidden),
      includeInStatistics: Value(includeInStatistics),
      note: Value(note),
      statementDay: statementDay == null && nullToAbsent
          ? const Value.absent()
          : Value(statementDay),
      creditLimitMinor: creditLimitMinor == null && nullToAbsent
          ? const Value.absent()
          : Value(creditLimitMinor),
      reconciledUntilAt: reconciledUntilAt == null && nullToAbsent
          ? const Value.absent()
          : Value(reconciledUntilAt),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      revision: Value(revision),
    );
  }

  factory Account.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Account(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      nameKey: serializer.fromJson<String>(json['name_key']),
      kind: serializer.fromJson<String>(json['kind']),
      parentId: serializer.fromJson<String?>(json['parent_id']),
      accountType: serializer.fromJson<String>(json['account_type']),
      nature: serializer.fromJson<String>(json['nature']),
      currencyCode: serializer.fromJson<String?>(json['currency_code']),
      iconKey: serializer.fromJson<String>(json['icon_key']),
      colorArgb: serializer.fromJson<int>(json['color_argb']),
      sortOrder: serializer.fromJson<int>(json['sort_order']),
      isHidden: serializer.fromJson<int>(json['is_hidden']),
      includeInStatistics: serializer.fromJson<int>(
        json['include_in_statistics'],
      ),
      note: serializer.fromJson<String>(json['note']),
      statementDay: serializer.fromJson<int?>(json['statement_day']),
      creditLimitMinor: serializer.fromJson<int?>(json['credit_limit_minor']),
      reconciledUntilAt: serializer.fromJson<int?>(json['reconciled_until_at']),
      createdAt: serializer.fromJson<int>(json['created_at']),
      updatedAt: serializer.fromJson<int>(json['updated_at']),
      deletedAt: serializer.fromJson<int?>(json['deleted_at']),
      revision: serializer.fromJson<int>(json['revision']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'name_key': serializer.toJson<String>(nameKey),
      'kind': serializer.toJson<String>(kind),
      'parent_id': serializer.toJson<String?>(parentId),
      'account_type': serializer.toJson<String>(accountType),
      'nature': serializer.toJson<String>(nature),
      'currency_code': serializer.toJson<String?>(currencyCode),
      'icon_key': serializer.toJson<String>(iconKey),
      'color_argb': serializer.toJson<int>(colorArgb),
      'sort_order': serializer.toJson<int>(sortOrder),
      'is_hidden': serializer.toJson<int>(isHidden),
      'include_in_statistics': serializer.toJson<int>(includeInStatistics),
      'note': serializer.toJson<String>(note),
      'statement_day': serializer.toJson<int?>(statementDay),
      'credit_limit_minor': serializer.toJson<int?>(creditLimitMinor),
      'reconciled_until_at': serializer.toJson<int?>(reconciledUntilAt),
      'created_at': serializer.toJson<int>(createdAt),
      'updated_at': serializer.toJson<int>(updatedAt),
      'deleted_at': serializer.toJson<int?>(deletedAt),
      'revision': serializer.toJson<int>(revision),
    };
  }

  Account copyWith({
    String? id,
    String? name,
    String? nameKey,
    String? kind,
    Value<String?> parentId = const Value.absent(),
    String? accountType,
    String? nature,
    Value<String?> currencyCode = const Value.absent(),
    String? iconKey,
    int? colorArgb,
    int? sortOrder,
    int? isHidden,
    int? includeInStatistics,
    String? note,
    Value<int?> statementDay = const Value.absent(),
    Value<int?> creditLimitMinor = const Value.absent(),
    Value<int?> reconciledUntilAt = const Value.absent(),
    int? createdAt,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    int? revision,
  }) => Account(
    id: id ?? this.id,
    name: name ?? this.name,
    nameKey: nameKey ?? this.nameKey,
    kind: kind ?? this.kind,
    parentId: parentId.present ? parentId.value : this.parentId,
    accountType: accountType ?? this.accountType,
    nature: nature ?? this.nature,
    currencyCode: currencyCode.present ? currencyCode.value : this.currencyCode,
    iconKey: iconKey ?? this.iconKey,
    colorArgb: colorArgb ?? this.colorArgb,
    sortOrder: sortOrder ?? this.sortOrder,
    isHidden: isHidden ?? this.isHidden,
    includeInStatistics: includeInStatistics ?? this.includeInStatistics,
    note: note ?? this.note,
    statementDay: statementDay.present ? statementDay.value : this.statementDay,
    creditLimitMinor: creditLimitMinor.present
        ? creditLimitMinor.value
        : this.creditLimitMinor,
    reconciledUntilAt: reconciledUntilAt.present
        ? reconciledUntilAt.value
        : this.reconciledUntilAt,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    revision: revision ?? this.revision,
  );
  Account copyWithCompanion(AccountsCompanion data) {
    return Account(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      nameKey: data.nameKey.present ? data.nameKey.value : this.nameKey,
      kind: data.kind.present ? data.kind.value : this.kind,
      parentId: data.parentId.present ? data.parentId.value : this.parentId,
      accountType: data.accountType.present
          ? data.accountType.value
          : this.accountType,
      nature: data.nature.present ? data.nature.value : this.nature,
      currencyCode: data.currencyCode.present
          ? data.currencyCode.value
          : this.currencyCode,
      iconKey: data.iconKey.present ? data.iconKey.value : this.iconKey,
      colorArgb: data.colorArgb.present ? data.colorArgb.value : this.colorArgb,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      isHidden: data.isHidden.present ? data.isHidden.value : this.isHidden,
      includeInStatistics: data.includeInStatistics.present
          ? data.includeInStatistics.value
          : this.includeInStatistics,
      note: data.note.present ? data.note.value : this.note,
      statementDay: data.statementDay.present
          ? data.statementDay.value
          : this.statementDay,
      creditLimitMinor: data.creditLimitMinor.present
          ? data.creditLimitMinor.value
          : this.creditLimitMinor,
      reconciledUntilAt: data.reconciledUntilAt.present
          ? data.reconciledUntilAt.value
          : this.reconciledUntilAt,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      revision: data.revision.present ? data.revision.value : this.revision,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Account(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('nameKey: $nameKey, ')
          ..write('kind: $kind, ')
          ..write('parentId: $parentId, ')
          ..write('accountType: $accountType, ')
          ..write('nature: $nature, ')
          ..write('currencyCode: $currencyCode, ')
          ..write('iconKey: $iconKey, ')
          ..write('colorArgb: $colorArgb, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('isHidden: $isHidden, ')
          ..write('includeInStatistics: $includeInStatistics, ')
          ..write('note: $note, ')
          ..write('statementDay: $statementDay, ')
          ..write('creditLimitMinor: $creditLimitMinor, ')
          ..write('reconciledUntilAt: $reconciledUntilAt, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('revision: $revision')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hashAll([
    id,
    name,
    nameKey,
    kind,
    parentId,
    accountType,
    nature,
    currencyCode,
    iconKey,
    colorArgb,
    sortOrder,
    isHidden,
    includeInStatistics,
    note,
    statementDay,
    creditLimitMinor,
    reconciledUntilAt,
    createdAt,
    updatedAt,
    deletedAt,
    revision,
  ]);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Account &&
          other.id == this.id &&
          other.name == this.name &&
          other.nameKey == this.nameKey &&
          other.kind == this.kind &&
          other.parentId == this.parentId &&
          other.accountType == this.accountType &&
          other.nature == this.nature &&
          other.currencyCode == this.currencyCode &&
          other.iconKey == this.iconKey &&
          other.colorArgb == this.colorArgb &&
          other.sortOrder == this.sortOrder &&
          other.isHidden == this.isHidden &&
          other.includeInStatistics == this.includeInStatistics &&
          other.note == this.note &&
          other.statementDay == this.statementDay &&
          other.creditLimitMinor == this.creditLimitMinor &&
          other.reconciledUntilAt == this.reconciledUntilAt &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.revision == this.revision);
}

class AccountsCompanion extends UpdateCompanion<Account> {
  final Value<String> id;
  final Value<String> name;
  final Value<String> nameKey;
  final Value<String> kind;
  final Value<String?> parentId;
  final Value<String> accountType;
  final Value<String> nature;
  final Value<String?> currencyCode;
  final Value<String> iconKey;
  final Value<int> colorArgb;
  final Value<int> sortOrder;
  final Value<int> isHidden;
  final Value<int> includeInStatistics;
  final Value<String> note;
  final Value<int?> statementDay;
  final Value<int?> creditLimitMinor;
  final Value<int?> reconciledUntilAt;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<int> revision;
  final Value<int> rowid;
  const AccountsCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.nameKey = const Value.absent(),
    this.kind = const Value.absent(),
    this.parentId = const Value.absent(),
    this.accountType = const Value.absent(),
    this.nature = const Value.absent(),
    this.currencyCode = const Value.absent(),
    this.iconKey = const Value.absent(),
    this.colorArgb = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.isHidden = const Value.absent(),
    this.includeInStatistics = const Value.absent(),
    this.note = const Value.absent(),
    this.statementDay = const Value.absent(),
    this.creditLimitMinor = const Value.absent(),
    this.reconciledUntilAt = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.revision = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AccountsCompanion.insert({
    required String id,
    required String name,
    required String nameKey,
    this.kind = const Value.absent(),
    this.parentId = const Value.absent(),
    required String accountType,
    required String nature,
    this.currencyCode = const Value.absent(),
    this.iconKey = const Value.absent(),
    this.colorArgb = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.isHidden = const Value.absent(),
    this.includeInStatistics = const Value.absent(),
    this.note = const Value.absent(),
    this.statementDay = const Value.absent(),
    this.creditLimitMinor = const Value.absent(),
    this.reconciledUntilAt = const Value.absent(),
    required int createdAt,
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    this.revision = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       nameKey = Value(nameKey),
       accountType = Value(accountType),
       nature = Value(nature),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<Account> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? nameKey,
    Expression<String>? kind,
    Expression<String>? parentId,
    Expression<String>? accountType,
    Expression<String>? nature,
    Expression<String>? currencyCode,
    Expression<String>? iconKey,
    Expression<int>? colorArgb,
    Expression<int>? sortOrder,
    Expression<int>? isHidden,
    Expression<int>? includeInStatistics,
    Expression<String>? note,
    Expression<int>? statementDay,
    Expression<int>? creditLimitMinor,
    Expression<int>? reconciledUntilAt,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<int>? revision,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (nameKey != null) 'name_key': nameKey,
      if (kind != null) 'kind': kind,
      if (parentId != null) 'parent_id': parentId,
      if (accountType != null) 'account_type': accountType,
      if (nature != null) 'nature': nature,
      if (currencyCode != null) 'currency_code': currencyCode,
      if (iconKey != null) 'icon_key': iconKey,
      if (colorArgb != null) 'color_argb': colorArgb,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (isHidden != null) 'is_hidden': isHidden,
      if (includeInStatistics != null)
        'include_in_statistics': includeInStatistics,
      if (note != null) 'note': note,
      if (statementDay != null) 'statement_day': statementDay,
      if (creditLimitMinor != null) 'credit_limit_minor': creditLimitMinor,
      if (reconciledUntilAt != null) 'reconciled_until_at': reconciledUntilAt,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (revision != null) 'revision': revision,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AccountsCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<String>? nameKey,
    Value<String>? kind,
    Value<String?>? parentId,
    Value<String>? accountType,
    Value<String>? nature,
    Value<String?>? currencyCode,
    Value<String>? iconKey,
    Value<int>? colorArgb,
    Value<int>? sortOrder,
    Value<int>? isHidden,
    Value<int>? includeInStatistics,
    Value<String>? note,
    Value<int?>? statementDay,
    Value<int?>? creditLimitMinor,
    Value<int?>? reconciledUntilAt,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<int>? revision,
    Value<int>? rowid,
  }) {
    return AccountsCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      nameKey: nameKey ?? this.nameKey,
      kind: kind ?? this.kind,
      parentId: parentId ?? this.parentId,
      accountType: accountType ?? this.accountType,
      nature: nature ?? this.nature,
      currencyCode: currencyCode ?? this.currencyCode,
      iconKey: iconKey ?? this.iconKey,
      colorArgb: colorArgb ?? this.colorArgb,
      sortOrder: sortOrder ?? this.sortOrder,
      isHidden: isHidden ?? this.isHidden,
      includeInStatistics: includeInStatistics ?? this.includeInStatistics,
      note: note ?? this.note,
      statementDay: statementDay ?? this.statementDay,
      creditLimitMinor: creditLimitMinor ?? this.creditLimitMinor,
      reconciledUntilAt: reconciledUntilAt ?? this.reconciledUntilAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      revision: revision ?? this.revision,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (nameKey.present) {
      map['name_key'] = Variable<String>(nameKey.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (parentId.present) {
      map['parent_id'] = Variable<String>(parentId.value);
    }
    if (accountType.present) {
      map['account_type'] = Variable<String>(accountType.value);
    }
    if (nature.present) {
      map['nature'] = Variable<String>(nature.value);
    }
    if (currencyCode.present) {
      map['currency_code'] = Variable<String>(currencyCode.value);
    }
    if (iconKey.present) {
      map['icon_key'] = Variable<String>(iconKey.value);
    }
    if (colorArgb.present) {
      map['color_argb'] = Variable<int>(colorArgb.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (isHidden.present) {
      map['is_hidden'] = Variable<int>(isHidden.value);
    }
    if (includeInStatistics.present) {
      map['include_in_statistics'] = Variable<int>(includeInStatistics.value);
    }
    if (note.present) {
      map['note'] = Variable<String>(note.value);
    }
    if (statementDay.present) {
      map['statement_day'] = Variable<int>(statementDay.value);
    }
    if (creditLimitMinor.present) {
      map['credit_limit_minor'] = Variable<int>(creditLimitMinor.value);
    }
    if (reconciledUntilAt.present) {
      map['reconciled_until_at'] = Variable<int>(reconciledUntilAt.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (revision.present) {
      map['revision'] = Variable<int>(revision.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AccountsCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('nameKey: $nameKey, ')
          ..write('kind: $kind, ')
          ..write('parentId: $parentId, ')
          ..write('accountType: $accountType, ')
          ..write('nature: $nature, ')
          ..write('currencyCode: $currencyCode, ')
          ..write('iconKey: $iconKey, ')
          ..write('colorArgb: $colorArgb, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('isHidden: $isHidden, ')
          ..write('includeInStatistics: $includeInStatistics, ')
          ..write('note: $note, ')
          ..write('statementDay: $statementDay, ')
          ..write('creditLimitMinor: $creditLimitMinor, ')
          ..write('reconciledUntilAt: $reconciledUntilAt, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('revision: $revision, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class TransactionCategories extends Table
    with TableInfo<TransactionCategories, TransactionCategory> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  TransactionCategories(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL PRIMARY KEY CHECK (length(id) = 36 AND substr(id, 15, 1) = \'7\' AND substr(id, 20, 1) IN (\'8\', \'9\', \'a\', \'b\'))',
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints:
        'NOT NULL CHECK (kind IN (\'income\', \'expense\', \'transfer\'))',
  );
  static const VerificationMeta _levelMeta = const VerificationMeta('level');
  late final GeneratedColumn<int> level = GeneratedColumn<int>(
    'level',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (level IN (1, 2))',
  );
  static const VerificationMeta _parentIdMeta = const VerificationMeta(
    'parentId',
  );
  late final GeneratedColumn<String> parentId = GeneratedColumn<String>(
    'parent_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (length(trim(name)) BETWEEN 1 AND 64)',
  );
  static const VerificationMeta _nameKeyMeta = const VerificationMeta(
    'nameKey',
  );
  late final GeneratedColumn<String> nameKey = GeneratedColumn<String>(
    'name_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (length(name_key) > 0)',
  );
  static const VerificationMeta _iconKeyMeta = const VerificationMeta(
    'iconKey',
  );
  late final GeneratedColumn<String> iconKey = GeneratedColumn<String>(
    'icon_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT \'category\'',
    defaultValue: const CustomExpression('\'category\''),
  );
  static const VerificationMeta _colorArgbMeta = const VerificationMeta(
    'colorArgb',
  );
  late final GeneratedColumn<int> colorArgb = GeneratedColumn<int>(
    'color_argb',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 4283215696 CHECK (color_argb BETWEEN 0 AND 4294967295)',
    defaultValue: const CustomExpression('4283215696'),
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 0',
    defaultValue: const CustomExpression('0'),
  );
  static const VerificationMeta _isHiddenMeta = const VerificationMeta(
    'isHidden',
  );
  late final GeneratedColumn<int> isHidden = GeneratedColumn<int>(
    'is_hidden',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 0 CHECK (is_hidden IN (0, 1))',
    defaultValue: const CustomExpression('0'),
  );
  static const VerificationMeta _noteMeta = const VerificationMeta('note');
  late final GeneratedColumn<String> note = GeneratedColumn<String>(
    'note',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT \'\' CHECK (length(note) <= 1000)',
    defaultValue: const CustomExpression('\'\''),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (created_at >= 0)',
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (updated_at >= created_at)',
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'CHECK (deleted_at IS NULL OR (deleted_at >= created_at AND updated_at >= deleted_at))',
  );
  static const VerificationMeta _revisionMeta = const VerificationMeta(
    'revision',
  );
  late final GeneratedColumn<int> revision = GeneratedColumn<int>(
    'revision',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 1 CHECK (revision >= 1)',
    defaultValue: const CustomExpression('1'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    kind,
    level,
    parentId,
    name,
    nameKey,
    iconKey,
    colorArgb,
    sortOrder,
    isHidden,
    note,
    createdAt,
    updatedAt,
    deletedAt,
    revision,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'transaction_categories';
  @override
  VerificationContext validateIntegrity(
    Insertable<TransactionCategory> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('level')) {
      context.handle(
        _levelMeta,
        level.isAcceptableOrUnknown(data['level']!, _levelMeta),
      );
    } else if (isInserting) {
      context.missing(_levelMeta);
    }
    if (data.containsKey('parent_id')) {
      context.handle(
        _parentIdMeta,
        parentId.isAcceptableOrUnknown(data['parent_id']!, _parentIdMeta),
      );
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('name_key')) {
      context.handle(
        _nameKeyMeta,
        nameKey.isAcceptableOrUnknown(data['name_key']!, _nameKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_nameKeyMeta);
    }
    if (data.containsKey('icon_key')) {
      context.handle(
        _iconKeyMeta,
        iconKey.isAcceptableOrUnknown(data['icon_key']!, _iconKeyMeta),
      );
    }
    if (data.containsKey('color_argb')) {
      context.handle(
        _colorArgbMeta,
        colorArgb.isAcceptableOrUnknown(data['color_argb']!, _colorArgbMeta),
      );
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    }
    if (data.containsKey('is_hidden')) {
      context.handle(
        _isHiddenMeta,
        isHidden.isAcceptableOrUnknown(data['is_hidden']!, _isHiddenMeta),
      );
    }
    if (data.containsKey('note')) {
      context.handle(
        _noteMeta,
        note.isAcceptableOrUnknown(data['note']!, _noteMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('revision')) {
      context.handle(
        _revisionMeta,
        revision.isAcceptableOrUnknown(data['revision']!, _revisionMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {id, kind},
  ];
  @override
  TransactionCategory map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TransactionCategory(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      level: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}level'],
      )!,
      parentId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}parent_id'],
      ),
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      nameKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name_key'],
      )!,
      iconKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}icon_key'],
      )!,
      colorArgb: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}color_argb'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      isHidden: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}is_hidden'],
      )!,
      note: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}note'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      revision: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}revision'],
      )!,
    );
  }

  @override
  TransactionCategories createAlias(String alias) {
    return TransactionCategories(attachedDatabase, alias);
  }

  @override
  bool get isStrict => true;
  @override
  List<String> get customConstraints => const [
    'UNIQUE (id, kind)',
    'FOREIGN KEY (parent_id, kind) REFERENCES transaction_categories(id, kind) ON DELETE RESTRICT',
    'CHECK ((level = 1 AND parent_id IS NULL) OR (level = 2 AND parent_id IS NOT NULL AND parent_id <> id))',
  ];
  @override
  bool get dontWriteConstraints => true;
}

class TransactionCategory extends DataClass
    implements Insertable<TransactionCategory> {
  final String id;
  final String kind;
  final int level;
  final String? parentId;
  final String name;
  final String nameKey;
  final String iconKey;
  final int colorArgb;
  final int sortOrder;
  final int isHidden;
  final String note;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;
  final int revision;
  const TransactionCategory({
    required this.id,
    required this.kind,
    required this.level,
    this.parentId,
    required this.name,
    required this.nameKey,
    required this.iconKey,
    required this.colorArgb,
    required this.sortOrder,
    required this.isHidden,
    required this.note,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    required this.revision,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['kind'] = Variable<String>(kind);
    map['level'] = Variable<int>(level);
    if (!nullToAbsent || parentId != null) {
      map['parent_id'] = Variable<String>(parentId);
    }
    map['name'] = Variable<String>(name);
    map['name_key'] = Variable<String>(nameKey);
    map['icon_key'] = Variable<String>(iconKey);
    map['color_argb'] = Variable<int>(colorArgb);
    map['sort_order'] = Variable<int>(sortOrder);
    map['is_hidden'] = Variable<int>(isHidden);
    map['note'] = Variable<String>(note);
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['revision'] = Variable<int>(revision);
    return map;
  }

  TransactionCategoriesCompanion toCompanion(bool nullToAbsent) {
    return TransactionCategoriesCompanion(
      id: Value(id),
      kind: Value(kind),
      level: Value(level),
      parentId: parentId == null && nullToAbsent
          ? const Value.absent()
          : Value(parentId),
      name: Value(name),
      nameKey: Value(nameKey),
      iconKey: Value(iconKey),
      colorArgb: Value(colorArgb),
      sortOrder: Value(sortOrder),
      isHidden: Value(isHidden),
      note: Value(note),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      revision: Value(revision),
    );
  }

  factory TransactionCategory.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TransactionCategory(
      id: serializer.fromJson<String>(json['id']),
      kind: serializer.fromJson<String>(json['kind']),
      level: serializer.fromJson<int>(json['level']),
      parentId: serializer.fromJson<String?>(json['parent_id']),
      name: serializer.fromJson<String>(json['name']),
      nameKey: serializer.fromJson<String>(json['name_key']),
      iconKey: serializer.fromJson<String>(json['icon_key']),
      colorArgb: serializer.fromJson<int>(json['color_argb']),
      sortOrder: serializer.fromJson<int>(json['sort_order']),
      isHidden: serializer.fromJson<int>(json['is_hidden']),
      note: serializer.fromJson<String>(json['note']),
      createdAt: serializer.fromJson<int>(json['created_at']),
      updatedAt: serializer.fromJson<int>(json['updated_at']),
      deletedAt: serializer.fromJson<int?>(json['deleted_at']),
      revision: serializer.fromJson<int>(json['revision']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'kind': serializer.toJson<String>(kind),
      'level': serializer.toJson<int>(level),
      'parent_id': serializer.toJson<String?>(parentId),
      'name': serializer.toJson<String>(name),
      'name_key': serializer.toJson<String>(nameKey),
      'icon_key': serializer.toJson<String>(iconKey),
      'color_argb': serializer.toJson<int>(colorArgb),
      'sort_order': serializer.toJson<int>(sortOrder),
      'is_hidden': serializer.toJson<int>(isHidden),
      'note': serializer.toJson<String>(note),
      'created_at': serializer.toJson<int>(createdAt),
      'updated_at': serializer.toJson<int>(updatedAt),
      'deleted_at': serializer.toJson<int?>(deletedAt),
      'revision': serializer.toJson<int>(revision),
    };
  }

  TransactionCategory copyWith({
    String? id,
    String? kind,
    int? level,
    Value<String?> parentId = const Value.absent(),
    String? name,
    String? nameKey,
    String? iconKey,
    int? colorArgb,
    int? sortOrder,
    int? isHidden,
    String? note,
    int? createdAt,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    int? revision,
  }) => TransactionCategory(
    id: id ?? this.id,
    kind: kind ?? this.kind,
    level: level ?? this.level,
    parentId: parentId.present ? parentId.value : this.parentId,
    name: name ?? this.name,
    nameKey: nameKey ?? this.nameKey,
    iconKey: iconKey ?? this.iconKey,
    colorArgb: colorArgb ?? this.colorArgb,
    sortOrder: sortOrder ?? this.sortOrder,
    isHidden: isHidden ?? this.isHidden,
    note: note ?? this.note,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    revision: revision ?? this.revision,
  );
  TransactionCategory copyWithCompanion(TransactionCategoriesCompanion data) {
    return TransactionCategory(
      id: data.id.present ? data.id.value : this.id,
      kind: data.kind.present ? data.kind.value : this.kind,
      level: data.level.present ? data.level.value : this.level,
      parentId: data.parentId.present ? data.parentId.value : this.parentId,
      name: data.name.present ? data.name.value : this.name,
      nameKey: data.nameKey.present ? data.nameKey.value : this.nameKey,
      iconKey: data.iconKey.present ? data.iconKey.value : this.iconKey,
      colorArgb: data.colorArgb.present ? data.colorArgb.value : this.colorArgb,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      isHidden: data.isHidden.present ? data.isHidden.value : this.isHidden,
      note: data.note.present ? data.note.value : this.note,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      revision: data.revision.present ? data.revision.value : this.revision,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TransactionCategory(')
          ..write('id: $id, ')
          ..write('kind: $kind, ')
          ..write('level: $level, ')
          ..write('parentId: $parentId, ')
          ..write('name: $name, ')
          ..write('nameKey: $nameKey, ')
          ..write('iconKey: $iconKey, ')
          ..write('colorArgb: $colorArgb, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('isHidden: $isHidden, ')
          ..write('note: $note, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('revision: $revision')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    kind,
    level,
    parentId,
    name,
    nameKey,
    iconKey,
    colorArgb,
    sortOrder,
    isHidden,
    note,
    createdAt,
    updatedAt,
    deletedAt,
    revision,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TransactionCategory &&
          other.id == this.id &&
          other.kind == this.kind &&
          other.level == this.level &&
          other.parentId == this.parentId &&
          other.name == this.name &&
          other.nameKey == this.nameKey &&
          other.iconKey == this.iconKey &&
          other.colorArgb == this.colorArgb &&
          other.sortOrder == this.sortOrder &&
          other.isHidden == this.isHidden &&
          other.note == this.note &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.revision == this.revision);
}

class TransactionCategoriesCompanion
    extends UpdateCompanion<TransactionCategory> {
  final Value<String> id;
  final Value<String> kind;
  final Value<int> level;
  final Value<String?> parentId;
  final Value<String> name;
  final Value<String> nameKey;
  final Value<String> iconKey;
  final Value<int> colorArgb;
  final Value<int> sortOrder;
  final Value<int> isHidden;
  final Value<String> note;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<int> revision;
  final Value<int> rowid;
  const TransactionCategoriesCompanion({
    this.id = const Value.absent(),
    this.kind = const Value.absent(),
    this.level = const Value.absent(),
    this.parentId = const Value.absent(),
    this.name = const Value.absent(),
    this.nameKey = const Value.absent(),
    this.iconKey = const Value.absent(),
    this.colorArgb = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.isHidden = const Value.absent(),
    this.note = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.revision = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TransactionCategoriesCompanion.insert({
    required String id,
    required String kind,
    required int level,
    this.parentId = const Value.absent(),
    required String name,
    required String nameKey,
    this.iconKey = const Value.absent(),
    this.colorArgb = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.isHidden = const Value.absent(),
    this.note = const Value.absent(),
    required int createdAt,
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    this.revision = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       kind = Value(kind),
       level = Value(level),
       name = Value(name),
       nameKey = Value(nameKey),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<TransactionCategory> custom({
    Expression<String>? id,
    Expression<String>? kind,
    Expression<int>? level,
    Expression<String>? parentId,
    Expression<String>? name,
    Expression<String>? nameKey,
    Expression<String>? iconKey,
    Expression<int>? colorArgb,
    Expression<int>? sortOrder,
    Expression<int>? isHidden,
    Expression<String>? note,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<int>? revision,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (kind != null) 'kind': kind,
      if (level != null) 'level': level,
      if (parentId != null) 'parent_id': parentId,
      if (name != null) 'name': name,
      if (nameKey != null) 'name_key': nameKey,
      if (iconKey != null) 'icon_key': iconKey,
      if (colorArgb != null) 'color_argb': colorArgb,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (isHidden != null) 'is_hidden': isHidden,
      if (note != null) 'note': note,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (revision != null) 'revision': revision,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TransactionCategoriesCompanion copyWith({
    Value<String>? id,
    Value<String>? kind,
    Value<int>? level,
    Value<String?>? parentId,
    Value<String>? name,
    Value<String>? nameKey,
    Value<String>? iconKey,
    Value<int>? colorArgb,
    Value<int>? sortOrder,
    Value<int>? isHidden,
    Value<String>? note,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<int>? revision,
    Value<int>? rowid,
  }) {
    return TransactionCategoriesCompanion(
      id: id ?? this.id,
      kind: kind ?? this.kind,
      level: level ?? this.level,
      parentId: parentId ?? this.parentId,
      name: name ?? this.name,
      nameKey: nameKey ?? this.nameKey,
      iconKey: iconKey ?? this.iconKey,
      colorArgb: colorArgb ?? this.colorArgb,
      sortOrder: sortOrder ?? this.sortOrder,
      isHidden: isHidden ?? this.isHidden,
      note: note ?? this.note,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      revision: revision ?? this.revision,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (level.present) {
      map['level'] = Variable<int>(level.value);
    }
    if (parentId.present) {
      map['parent_id'] = Variable<String>(parentId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (nameKey.present) {
      map['name_key'] = Variable<String>(nameKey.value);
    }
    if (iconKey.present) {
      map['icon_key'] = Variable<String>(iconKey.value);
    }
    if (colorArgb.present) {
      map['color_argb'] = Variable<int>(colorArgb.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (isHidden.present) {
      map['is_hidden'] = Variable<int>(isHidden.value);
    }
    if (note.present) {
      map['note'] = Variable<String>(note.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (revision.present) {
      map['revision'] = Variable<int>(revision.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TransactionCategoriesCompanion(')
          ..write('id: $id, ')
          ..write('kind: $kind, ')
          ..write('level: $level, ')
          ..write('parentId: $parentId, ')
          ..write('name: $name, ')
          ..write('nameKey: $nameKey, ')
          ..write('iconKey: $iconKey, ')
          ..write('colorArgb: $colorArgb, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('isHidden: $isHidden, ')
          ..write('note: $note, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('revision: $revision, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class ExchangeRates extends Table with TableInfo<ExchangeRates, ExchangeRate> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  ExchangeRates(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL PRIMARY KEY CHECK (length(id) = 36 AND substr(id, 15, 1) = \'7\' AND substr(id, 20, 1) IN (\'8\', \'9\', \'a\', \'b\'))',
  );
  static const VerificationMeta _baseCurrencyMeta = const VerificationMeta(
    'baseCurrency',
  );
  late final GeneratedColumn<String> baseCurrency = GeneratedColumn<String>(
    'base_currency',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (length(base_currency) = 3 AND base_currency NOT GLOB \'*[^A-Z]*\')',
  );
  static const VerificationMeta _quoteCurrencyMeta = const VerificationMeta(
    'quoteCurrency',
  );
  late final GeneratedColumn<String> quoteCurrency = GeneratedColumn<String>(
    'quote_currency',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (length(quote_currency) = 3 AND quote_currency NOT GLOB \'*[^A-Z]*\')',
  );
  static const VerificationMeta _numeratorMeta = const VerificationMeta(
    'numerator',
  );
  late final GeneratedColumn<int> numerator = GeneratedColumn<int>(
    'numerator',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (numerator > 0)',
  );
  static const VerificationMeta _denominatorMeta = const VerificationMeta(
    'denominator',
  );
  late final GeneratedColumn<int> denominator = GeneratedColumn<int>(
    'denominator',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (denominator > 0)',
  );
  static const VerificationMeta _quotedAtMeta = const VerificationMeta(
    'quotedAt',
  );
  late final GeneratedColumn<int> quotedAt = GeneratedColumn<int>(
    'quoted_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (quoted_at >= 0)',
  );
  static const VerificationMeta _sourceMeta = const VerificationMeta('source');
  late final GeneratedColumn<String> source = GeneratedColumn<String>(
    'source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (source IN (\'manual\', \'provider\'))',
  );
  static const VerificationMeta _sourceRefMeta = const VerificationMeta(
    'sourceRef',
  );
  late final GeneratedColumn<String> sourceRef = GeneratedColumn<String>(
    'source_ref',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  static const VerificationMeta _noteMeta = const VerificationMeta('note');
  late final GeneratedColumn<String> note = GeneratedColumn<String>(
    'note',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT \'\' CHECK (length(note) <= 1000)',
    defaultValue: const CustomExpression('\'\''),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (created_at >= 0)',
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (updated_at >= created_at)',
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'CHECK (deleted_at IS NULL OR (deleted_at >= created_at AND updated_at >= deleted_at))',
  );
  static const VerificationMeta _revisionMeta = const VerificationMeta(
    'revision',
  );
  late final GeneratedColumn<int> revision = GeneratedColumn<int>(
    'revision',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 1 CHECK (revision >= 1)',
    defaultValue: const CustomExpression('1'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    baseCurrency,
    quoteCurrency,
    numerator,
    denominator,
    quotedAt,
    source,
    sourceRef,
    note,
    createdAt,
    updatedAt,
    deletedAt,
    revision,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'exchange_rates';
  @override
  VerificationContext validateIntegrity(
    Insertable<ExchangeRate> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('base_currency')) {
      context.handle(
        _baseCurrencyMeta,
        baseCurrency.isAcceptableOrUnknown(
          data['base_currency']!,
          _baseCurrencyMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_baseCurrencyMeta);
    }
    if (data.containsKey('quote_currency')) {
      context.handle(
        _quoteCurrencyMeta,
        quoteCurrency.isAcceptableOrUnknown(
          data['quote_currency']!,
          _quoteCurrencyMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_quoteCurrencyMeta);
    }
    if (data.containsKey('numerator')) {
      context.handle(
        _numeratorMeta,
        numerator.isAcceptableOrUnknown(data['numerator']!, _numeratorMeta),
      );
    } else if (isInserting) {
      context.missing(_numeratorMeta);
    }
    if (data.containsKey('denominator')) {
      context.handle(
        _denominatorMeta,
        denominator.isAcceptableOrUnknown(
          data['denominator']!,
          _denominatorMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_denominatorMeta);
    }
    if (data.containsKey('quoted_at')) {
      context.handle(
        _quotedAtMeta,
        quotedAt.isAcceptableOrUnknown(data['quoted_at']!, _quotedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_quotedAtMeta);
    }
    if (data.containsKey('source')) {
      context.handle(
        _sourceMeta,
        source.isAcceptableOrUnknown(data['source']!, _sourceMeta),
      );
    } else if (isInserting) {
      context.missing(_sourceMeta);
    }
    if (data.containsKey('source_ref')) {
      context.handle(
        _sourceRefMeta,
        sourceRef.isAcceptableOrUnknown(data['source_ref']!, _sourceRefMeta),
      );
    }
    if (data.containsKey('note')) {
      context.handle(
        _noteMeta,
        note.isAcceptableOrUnknown(data['note']!, _noteMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('revision')) {
      context.handle(
        _revisionMeta,
        revision.isAcceptableOrUnknown(data['revision']!, _revisionMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ExchangeRate map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ExchangeRate(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      baseCurrency: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}base_currency'],
      )!,
      quoteCurrency: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}quote_currency'],
      )!,
      numerator: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}numerator'],
      )!,
      denominator: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}denominator'],
      )!,
      quotedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}quoted_at'],
      )!,
      source: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source'],
      )!,
      sourceRef: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_ref'],
      ),
      note: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}note'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      revision: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}revision'],
      )!,
    );
  }

  @override
  ExchangeRates createAlias(String alias) {
    return ExchangeRates(attachedDatabase, alias);
  }

  @override
  bool get isStrict => true;
  @override
  List<String> get customConstraints => const [
    'CHECK (base_currency <> quote_currency)',
  ];
  @override
  bool get dontWriteConstraints => true;
}

class ExchangeRate extends DataClass implements Insertable<ExchangeRate> {
  final String id;
  final String baseCurrency;
  final String quoteCurrency;
  final int numerator;
  final int denominator;
  final int quotedAt;
  final String source;
  final String? sourceRef;
  final String note;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;
  final int revision;
  const ExchangeRate({
    required this.id,
    required this.baseCurrency,
    required this.quoteCurrency,
    required this.numerator,
    required this.denominator,
    required this.quotedAt,
    required this.source,
    this.sourceRef,
    required this.note,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    required this.revision,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['base_currency'] = Variable<String>(baseCurrency);
    map['quote_currency'] = Variable<String>(quoteCurrency);
    map['numerator'] = Variable<int>(numerator);
    map['denominator'] = Variable<int>(denominator);
    map['quoted_at'] = Variable<int>(quotedAt);
    map['source'] = Variable<String>(source);
    if (!nullToAbsent || sourceRef != null) {
      map['source_ref'] = Variable<String>(sourceRef);
    }
    map['note'] = Variable<String>(note);
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['revision'] = Variable<int>(revision);
    return map;
  }

  ExchangeRatesCompanion toCompanion(bool nullToAbsent) {
    return ExchangeRatesCompanion(
      id: Value(id),
      baseCurrency: Value(baseCurrency),
      quoteCurrency: Value(quoteCurrency),
      numerator: Value(numerator),
      denominator: Value(denominator),
      quotedAt: Value(quotedAt),
      source: Value(source),
      sourceRef: sourceRef == null && nullToAbsent
          ? const Value.absent()
          : Value(sourceRef),
      note: Value(note),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      revision: Value(revision),
    );
  }

  factory ExchangeRate.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ExchangeRate(
      id: serializer.fromJson<String>(json['id']),
      baseCurrency: serializer.fromJson<String>(json['base_currency']),
      quoteCurrency: serializer.fromJson<String>(json['quote_currency']),
      numerator: serializer.fromJson<int>(json['numerator']),
      denominator: serializer.fromJson<int>(json['denominator']),
      quotedAt: serializer.fromJson<int>(json['quoted_at']),
      source: serializer.fromJson<String>(json['source']),
      sourceRef: serializer.fromJson<String?>(json['source_ref']),
      note: serializer.fromJson<String>(json['note']),
      createdAt: serializer.fromJson<int>(json['created_at']),
      updatedAt: serializer.fromJson<int>(json['updated_at']),
      deletedAt: serializer.fromJson<int?>(json['deleted_at']),
      revision: serializer.fromJson<int>(json['revision']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'base_currency': serializer.toJson<String>(baseCurrency),
      'quote_currency': serializer.toJson<String>(quoteCurrency),
      'numerator': serializer.toJson<int>(numerator),
      'denominator': serializer.toJson<int>(denominator),
      'quoted_at': serializer.toJson<int>(quotedAt),
      'source': serializer.toJson<String>(source),
      'source_ref': serializer.toJson<String?>(sourceRef),
      'note': serializer.toJson<String>(note),
      'created_at': serializer.toJson<int>(createdAt),
      'updated_at': serializer.toJson<int>(updatedAt),
      'deleted_at': serializer.toJson<int?>(deletedAt),
      'revision': serializer.toJson<int>(revision),
    };
  }

  ExchangeRate copyWith({
    String? id,
    String? baseCurrency,
    String? quoteCurrency,
    int? numerator,
    int? denominator,
    int? quotedAt,
    String? source,
    Value<String?> sourceRef = const Value.absent(),
    String? note,
    int? createdAt,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    int? revision,
  }) => ExchangeRate(
    id: id ?? this.id,
    baseCurrency: baseCurrency ?? this.baseCurrency,
    quoteCurrency: quoteCurrency ?? this.quoteCurrency,
    numerator: numerator ?? this.numerator,
    denominator: denominator ?? this.denominator,
    quotedAt: quotedAt ?? this.quotedAt,
    source: source ?? this.source,
    sourceRef: sourceRef.present ? sourceRef.value : this.sourceRef,
    note: note ?? this.note,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    revision: revision ?? this.revision,
  );
  ExchangeRate copyWithCompanion(ExchangeRatesCompanion data) {
    return ExchangeRate(
      id: data.id.present ? data.id.value : this.id,
      baseCurrency: data.baseCurrency.present
          ? data.baseCurrency.value
          : this.baseCurrency,
      quoteCurrency: data.quoteCurrency.present
          ? data.quoteCurrency.value
          : this.quoteCurrency,
      numerator: data.numerator.present ? data.numerator.value : this.numerator,
      denominator: data.denominator.present
          ? data.denominator.value
          : this.denominator,
      quotedAt: data.quotedAt.present ? data.quotedAt.value : this.quotedAt,
      source: data.source.present ? data.source.value : this.source,
      sourceRef: data.sourceRef.present ? data.sourceRef.value : this.sourceRef,
      note: data.note.present ? data.note.value : this.note,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      revision: data.revision.present ? data.revision.value : this.revision,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ExchangeRate(')
          ..write('id: $id, ')
          ..write('baseCurrency: $baseCurrency, ')
          ..write('quoteCurrency: $quoteCurrency, ')
          ..write('numerator: $numerator, ')
          ..write('denominator: $denominator, ')
          ..write('quotedAt: $quotedAt, ')
          ..write('source: $source, ')
          ..write('sourceRef: $sourceRef, ')
          ..write('note: $note, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('revision: $revision')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    baseCurrency,
    quoteCurrency,
    numerator,
    denominator,
    quotedAt,
    source,
    sourceRef,
    note,
    createdAt,
    updatedAt,
    deletedAt,
    revision,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ExchangeRate &&
          other.id == this.id &&
          other.baseCurrency == this.baseCurrency &&
          other.quoteCurrency == this.quoteCurrency &&
          other.numerator == this.numerator &&
          other.denominator == this.denominator &&
          other.quotedAt == this.quotedAt &&
          other.source == this.source &&
          other.sourceRef == this.sourceRef &&
          other.note == this.note &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.revision == this.revision);
}

class ExchangeRatesCompanion extends UpdateCompanion<ExchangeRate> {
  final Value<String> id;
  final Value<String> baseCurrency;
  final Value<String> quoteCurrency;
  final Value<int> numerator;
  final Value<int> denominator;
  final Value<int> quotedAt;
  final Value<String> source;
  final Value<String?> sourceRef;
  final Value<String> note;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<int> revision;
  final Value<int> rowid;
  const ExchangeRatesCompanion({
    this.id = const Value.absent(),
    this.baseCurrency = const Value.absent(),
    this.quoteCurrency = const Value.absent(),
    this.numerator = const Value.absent(),
    this.denominator = const Value.absent(),
    this.quotedAt = const Value.absent(),
    this.source = const Value.absent(),
    this.sourceRef = const Value.absent(),
    this.note = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.revision = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ExchangeRatesCompanion.insert({
    required String id,
    required String baseCurrency,
    required String quoteCurrency,
    required int numerator,
    required int denominator,
    required int quotedAt,
    required String source,
    this.sourceRef = const Value.absent(),
    this.note = const Value.absent(),
    required int createdAt,
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    this.revision = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       baseCurrency = Value(baseCurrency),
       quoteCurrency = Value(quoteCurrency),
       numerator = Value(numerator),
       denominator = Value(denominator),
       quotedAt = Value(quotedAt),
       source = Value(source),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<ExchangeRate> custom({
    Expression<String>? id,
    Expression<String>? baseCurrency,
    Expression<String>? quoteCurrency,
    Expression<int>? numerator,
    Expression<int>? denominator,
    Expression<int>? quotedAt,
    Expression<String>? source,
    Expression<String>? sourceRef,
    Expression<String>? note,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<int>? revision,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (baseCurrency != null) 'base_currency': baseCurrency,
      if (quoteCurrency != null) 'quote_currency': quoteCurrency,
      if (numerator != null) 'numerator': numerator,
      if (denominator != null) 'denominator': denominator,
      if (quotedAt != null) 'quoted_at': quotedAt,
      if (source != null) 'source': source,
      if (sourceRef != null) 'source_ref': sourceRef,
      if (note != null) 'note': note,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (revision != null) 'revision': revision,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ExchangeRatesCompanion copyWith({
    Value<String>? id,
    Value<String>? baseCurrency,
    Value<String>? quoteCurrency,
    Value<int>? numerator,
    Value<int>? denominator,
    Value<int>? quotedAt,
    Value<String>? source,
    Value<String?>? sourceRef,
    Value<String>? note,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<int>? revision,
    Value<int>? rowid,
  }) {
    return ExchangeRatesCompanion(
      id: id ?? this.id,
      baseCurrency: baseCurrency ?? this.baseCurrency,
      quoteCurrency: quoteCurrency ?? this.quoteCurrency,
      numerator: numerator ?? this.numerator,
      denominator: denominator ?? this.denominator,
      quotedAt: quotedAt ?? this.quotedAt,
      source: source ?? this.source,
      sourceRef: sourceRef ?? this.sourceRef,
      note: note ?? this.note,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      revision: revision ?? this.revision,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (baseCurrency.present) {
      map['base_currency'] = Variable<String>(baseCurrency.value);
    }
    if (quoteCurrency.present) {
      map['quote_currency'] = Variable<String>(quoteCurrency.value);
    }
    if (numerator.present) {
      map['numerator'] = Variable<int>(numerator.value);
    }
    if (denominator.present) {
      map['denominator'] = Variable<int>(denominator.value);
    }
    if (quotedAt.present) {
      map['quoted_at'] = Variable<int>(quotedAt.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(source.value);
    }
    if (sourceRef.present) {
      map['source_ref'] = Variable<String>(sourceRef.value);
    }
    if (note.present) {
      map['note'] = Variable<String>(note.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (revision.present) {
      map['revision'] = Variable<int>(revision.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ExchangeRatesCompanion(')
          ..write('id: $id, ')
          ..write('baseCurrency: $baseCurrency, ')
          ..write('quoteCurrency: $quoteCurrency, ')
          ..write('numerator: $numerator, ')
          ..write('denominator: $denominator, ')
          ..write('quotedAt: $quotedAt, ')
          ..write('source: $source, ')
          ..write('sourceRef: $sourceRef, ')
          ..write('note: $note, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('revision: $revision, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class AppSettings extends Table with TableInfo<AppSettings, AppSetting> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  AppSettings(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL PRIMARY KEY CHECK (length(id) = 36 AND substr(id, 15, 1) = \'7\' AND substr(id, 20, 1) IN (\'8\', \'9\', \'a\', \'b\'))',
  );
  static const VerificationMeta _settingKeyMeta = const VerificationMeta(
    'settingKey',
  );
  late final GeneratedColumn<String> settingKey = GeneratedColumn<String>(
    'setting_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints:
        'NOT NULL CHECK (length(setting_key) BETWEEN 1 AND 128)',
  );
  static const VerificationMeta _valueJsonMeta = const VerificationMeta(
    'valueJson',
  );
  late final GeneratedColumn<String> valueJson = GeneratedColumn<String>(
    'value_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _valueVersionMeta = const VerificationMeta(
    'valueVersion',
  );
  late final GeneratedColumn<int> valueVersion = GeneratedColumn<int>(
    'value_version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 1 CHECK (value_version >= 1)',
    defaultValue: const CustomExpression('1'),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (created_at >= 0)',
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (updated_at >= created_at)',
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'CHECK (deleted_at IS NULL OR (deleted_at >= created_at AND updated_at >= deleted_at))',
  );
  static const VerificationMeta _revisionMeta = const VerificationMeta(
    'revision',
  );
  late final GeneratedColumn<int> revision = GeneratedColumn<int>(
    'revision',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 1 CHECK (revision >= 1)',
    defaultValue: const CustomExpression('1'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    settingKey,
    valueJson,
    valueVersion,
    createdAt,
    updatedAt,
    deletedAt,
    revision,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'app_settings';
  @override
  VerificationContext validateIntegrity(
    Insertable<AppSetting> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('setting_key')) {
      context.handle(
        _settingKeyMeta,
        settingKey.isAcceptableOrUnknown(data['setting_key']!, _settingKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_settingKeyMeta);
    }
    if (data.containsKey('value_json')) {
      context.handle(
        _valueJsonMeta,
        valueJson.isAcceptableOrUnknown(data['value_json']!, _valueJsonMeta),
      );
    } else if (isInserting) {
      context.missing(_valueJsonMeta);
    }
    if (data.containsKey('value_version')) {
      context.handle(
        _valueVersionMeta,
        valueVersion.isAcceptableOrUnknown(
          data['value_version']!,
          _valueVersionMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('revision')) {
      context.handle(
        _revisionMeta,
        revision.isAcceptableOrUnknown(data['revision']!, _revisionMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  AppSetting map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AppSetting(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      settingKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}setting_key'],
      )!,
      valueJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}value_json'],
      )!,
      valueVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}value_version'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      revision: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}revision'],
      )!,
    );
  }

  @override
  AppSettings createAlias(String alias) {
    return AppSettings(attachedDatabase, alias);
  }

  @override
  bool get isStrict => true;
  @override
  bool get dontWriteConstraints => true;
}

class AppSetting extends DataClass implements Insertable<AppSetting> {
  final String id;
  final String settingKey;
  final String valueJson;
  final int valueVersion;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;
  final int revision;
  const AppSetting({
    required this.id,
    required this.settingKey,
    required this.valueJson,
    required this.valueVersion,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    required this.revision,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['setting_key'] = Variable<String>(settingKey);
    map['value_json'] = Variable<String>(valueJson);
    map['value_version'] = Variable<int>(valueVersion);
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['revision'] = Variable<int>(revision);
    return map;
  }

  AppSettingsCompanion toCompanion(bool nullToAbsent) {
    return AppSettingsCompanion(
      id: Value(id),
      settingKey: Value(settingKey),
      valueJson: Value(valueJson),
      valueVersion: Value(valueVersion),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      revision: Value(revision),
    );
  }

  factory AppSetting.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AppSetting(
      id: serializer.fromJson<String>(json['id']),
      settingKey: serializer.fromJson<String>(json['setting_key']),
      valueJson: serializer.fromJson<String>(json['value_json']),
      valueVersion: serializer.fromJson<int>(json['value_version']),
      createdAt: serializer.fromJson<int>(json['created_at']),
      updatedAt: serializer.fromJson<int>(json['updated_at']),
      deletedAt: serializer.fromJson<int?>(json['deleted_at']),
      revision: serializer.fromJson<int>(json['revision']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'setting_key': serializer.toJson<String>(settingKey),
      'value_json': serializer.toJson<String>(valueJson),
      'value_version': serializer.toJson<int>(valueVersion),
      'created_at': serializer.toJson<int>(createdAt),
      'updated_at': serializer.toJson<int>(updatedAt),
      'deleted_at': serializer.toJson<int?>(deletedAt),
      'revision': serializer.toJson<int>(revision),
    };
  }

  AppSetting copyWith({
    String? id,
    String? settingKey,
    String? valueJson,
    int? valueVersion,
    int? createdAt,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    int? revision,
  }) => AppSetting(
    id: id ?? this.id,
    settingKey: settingKey ?? this.settingKey,
    valueJson: valueJson ?? this.valueJson,
    valueVersion: valueVersion ?? this.valueVersion,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    revision: revision ?? this.revision,
  );
  AppSetting copyWithCompanion(AppSettingsCompanion data) {
    return AppSetting(
      id: data.id.present ? data.id.value : this.id,
      settingKey: data.settingKey.present
          ? data.settingKey.value
          : this.settingKey,
      valueJson: data.valueJson.present ? data.valueJson.value : this.valueJson,
      valueVersion: data.valueVersion.present
          ? data.valueVersion.value
          : this.valueVersion,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      revision: data.revision.present ? data.revision.value : this.revision,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AppSetting(')
          ..write('id: $id, ')
          ..write('settingKey: $settingKey, ')
          ..write('valueJson: $valueJson, ')
          ..write('valueVersion: $valueVersion, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('revision: $revision')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    settingKey,
    valueJson,
    valueVersion,
    createdAt,
    updatedAt,
    deletedAt,
    revision,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AppSetting &&
          other.id == this.id &&
          other.settingKey == this.settingKey &&
          other.valueJson == this.valueJson &&
          other.valueVersion == this.valueVersion &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.revision == this.revision);
}

class AppSettingsCompanion extends UpdateCompanion<AppSetting> {
  final Value<String> id;
  final Value<String> settingKey;
  final Value<String> valueJson;
  final Value<int> valueVersion;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<int> revision;
  final Value<int> rowid;
  const AppSettingsCompanion({
    this.id = const Value.absent(),
    this.settingKey = const Value.absent(),
    this.valueJson = const Value.absent(),
    this.valueVersion = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.revision = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AppSettingsCompanion.insert({
    required String id,
    required String settingKey,
    required String valueJson,
    this.valueVersion = const Value.absent(),
    required int createdAt,
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    this.revision = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       settingKey = Value(settingKey),
       valueJson = Value(valueJson),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<AppSetting> custom({
    Expression<String>? id,
    Expression<String>? settingKey,
    Expression<String>? valueJson,
    Expression<int>? valueVersion,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<int>? revision,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (settingKey != null) 'setting_key': settingKey,
      if (valueJson != null) 'value_json': valueJson,
      if (valueVersion != null) 'value_version': valueVersion,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (revision != null) 'revision': revision,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AppSettingsCompanion copyWith({
    Value<String>? id,
    Value<String>? settingKey,
    Value<String>? valueJson,
    Value<int>? valueVersion,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<int>? revision,
    Value<int>? rowid,
  }) {
    return AppSettingsCompanion(
      id: id ?? this.id,
      settingKey: settingKey ?? this.settingKey,
      valueJson: valueJson ?? this.valueJson,
      valueVersion: valueVersion ?? this.valueVersion,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      revision: revision ?? this.revision,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (settingKey.present) {
      map['setting_key'] = Variable<String>(settingKey.value);
    }
    if (valueJson.present) {
      map['value_json'] = Variable<String>(valueJson.value);
    }
    if (valueVersion.present) {
      map['value_version'] = Variable<int>(valueVersion.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (revision.present) {
      map['revision'] = Variable<int>(revision.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AppSettingsCompanion(')
          ..write('id: $id, ')
          ..write('settingKey: $settingKey, ')
          ..write('valueJson: $valueJson, ')
          ..write('valueVersion: $valueVersion, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('revision: $revision, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class Tags extends Table with TableInfo<Tags, Tag> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  Tags(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL PRIMARY KEY CHECK (length(id) = 36 AND substr(id, 15, 1) = \'7\' AND substr(id, 20, 1) IN (\'8\', \'9\', \'a\', \'b\'))',
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (length(trim(name)) BETWEEN 1 AND 64)',
  );
  static const VerificationMeta _nameKeyMeta = const VerificationMeta(
    'nameKey',
  );
  late final GeneratedColumn<String> nameKey = GeneratedColumn<String>(
    'name_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (length(name_key) > 0)',
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 0',
    defaultValue: const CustomExpression('0'),
  );
  static const VerificationMeta _isHiddenMeta = const VerificationMeta(
    'isHidden',
  );
  late final GeneratedColumn<int> isHidden = GeneratedColumn<int>(
    'is_hidden',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 0 CHECK (is_hidden IN (0, 1))',
    defaultValue: const CustomExpression('0'),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (created_at >= 0)',
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (updated_at >= created_at)',
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'CHECK (deleted_at IS NULL OR (deleted_at >= created_at AND updated_at >= deleted_at))',
  );
  static const VerificationMeta _revisionMeta = const VerificationMeta(
    'revision',
  );
  late final GeneratedColumn<int> revision = GeneratedColumn<int>(
    'revision',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 1 CHECK (revision >= 1)',
    defaultValue: const CustomExpression('1'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    nameKey,
    sortOrder,
    isHidden,
    createdAt,
    updatedAt,
    deletedAt,
    revision,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'tags';
  @override
  VerificationContext validateIntegrity(
    Insertable<Tag> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('name_key')) {
      context.handle(
        _nameKeyMeta,
        nameKey.isAcceptableOrUnknown(data['name_key']!, _nameKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_nameKeyMeta);
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    }
    if (data.containsKey('is_hidden')) {
      context.handle(
        _isHiddenMeta,
        isHidden.isAcceptableOrUnknown(data['is_hidden']!, _isHiddenMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('revision')) {
      context.handle(
        _revisionMeta,
        revision.isAcceptableOrUnknown(data['revision']!, _revisionMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Tag map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Tag(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      nameKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name_key'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      isHidden: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}is_hidden'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      revision: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}revision'],
      )!,
    );
  }

  @override
  Tags createAlias(String alias) {
    return Tags(attachedDatabase, alias);
  }

  @override
  bool get isStrict => true;
  @override
  bool get dontWriteConstraints => true;
}

class Tag extends DataClass implements Insertable<Tag> {
  final String id;
  final String name;
  final String nameKey;
  final int sortOrder;
  final int isHidden;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;
  final int revision;
  const Tag({
    required this.id,
    required this.name,
    required this.nameKey,
    required this.sortOrder,
    required this.isHidden,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    required this.revision,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['name_key'] = Variable<String>(nameKey);
    map['sort_order'] = Variable<int>(sortOrder);
    map['is_hidden'] = Variable<int>(isHidden);
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['revision'] = Variable<int>(revision);
    return map;
  }

  TagsCompanion toCompanion(bool nullToAbsent) {
    return TagsCompanion(
      id: Value(id),
      name: Value(name),
      nameKey: Value(nameKey),
      sortOrder: Value(sortOrder),
      isHidden: Value(isHidden),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      revision: Value(revision),
    );
  }

  factory Tag.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Tag(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      nameKey: serializer.fromJson<String>(json['name_key']),
      sortOrder: serializer.fromJson<int>(json['sort_order']),
      isHidden: serializer.fromJson<int>(json['is_hidden']),
      createdAt: serializer.fromJson<int>(json['created_at']),
      updatedAt: serializer.fromJson<int>(json['updated_at']),
      deletedAt: serializer.fromJson<int?>(json['deleted_at']),
      revision: serializer.fromJson<int>(json['revision']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'name_key': serializer.toJson<String>(nameKey),
      'sort_order': serializer.toJson<int>(sortOrder),
      'is_hidden': serializer.toJson<int>(isHidden),
      'created_at': serializer.toJson<int>(createdAt),
      'updated_at': serializer.toJson<int>(updatedAt),
      'deleted_at': serializer.toJson<int?>(deletedAt),
      'revision': serializer.toJson<int>(revision),
    };
  }

  Tag copyWith({
    String? id,
    String? name,
    String? nameKey,
    int? sortOrder,
    int? isHidden,
    int? createdAt,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    int? revision,
  }) => Tag(
    id: id ?? this.id,
    name: name ?? this.name,
    nameKey: nameKey ?? this.nameKey,
    sortOrder: sortOrder ?? this.sortOrder,
    isHidden: isHidden ?? this.isHidden,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    revision: revision ?? this.revision,
  );
  Tag copyWithCompanion(TagsCompanion data) {
    return Tag(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      nameKey: data.nameKey.present ? data.nameKey.value : this.nameKey,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      isHidden: data.isHidden.present ? data.isHidden.value : this.isHidden,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      revision: data.revision.present ? data.revision.value : this.revision,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Tag(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('nameKey: $nameKey, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('isHidden: $isHidden, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('revision: $revision')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    nameKey,
    sortOrder,
    isHidden,
    createdAt,
    updatedAt,
    deletedAt,
    revision,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Tag &&
          other.id == this.id &&
          other.name == this.name &&
          other.nameKey == this.nameKey &&
          other.sortOrder == this.sortOrder &&
          other.isHidden == this.isHidden &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.revision == this.revision);
}

class TagsCompanion extends UpdateCompanion<Tag> {
  final Value<String> id;
  final Value<String> name;
  final Value<String> nameKey;
  final Value<int> sortOrder;
  final Value<int> isHidden;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<int> revision;
  final Value<int> rowid;
  const TagsCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.nameKey = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.isHidden = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.revision = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TagsCompanion.insert({
    required String id,
    required String name,
    required String nameKey,
    this.sortOrder = const Value.absent(),
    this.isHidden = const Value.absent(),
    required int createdAt,
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    this.revision = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       nameKey = Value(nameKey),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<Tag> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? nameKey,
    Expression<int>? sortOrder,
    Expression<int>? isHidden,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<int>? revision,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (nameKey != null) 'name_key': nameKey,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (isHidden != null) 'is_hidden': isHidden,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (revision != null) 'revision': revision,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TagsCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<String>? nameKey,
    Value<int>? sortOrder,
    Value<int>? isHidden,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<int>? revision,
    Value<int>? rowid,
  }) {
    return TagsCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      nameKey: nameKey ?? this.nameKey,
      sortOrder: sortOrder ?? this.sortOrder,
      isHidden: isHidden ?? this.isHidden,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      revision: revision ?? this.revision,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (nameKey.present) {
      map['name_key'] = Variable<String>(nameKey.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (isHidden.present) {
      map['is_hidden'] = Variable<int>(isHidden.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (revision.present) {
      map['revision'] = Variable<int>(revision.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TagsCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('nameKey: $nameKey, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('isHidden: $isHidden, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('revision: $revision, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class Templates extends Table with TableInfo<Templates, Template> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  Templates(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL PRIMARY KEY CHECK (length(id) = 36 AND substr(id, 15, 1) = \'7\' AND substr(id, 20, 1) IN (\'8\', \'9\', \'a\', \'b\'))',
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (length(trim(name)) BETWEEN 1 AND 64)',
  );
  static const VerificationMeta _templateKindMeta = const VerificationMeta(
    'templateKind',
  );
  late final GeneratedColumn<String> templateKind = GeneratedColumn<String>(
    'template_kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints:
        'NOT NULL CHECK (template_kind IN (\'normal\', \'scheduled\'))',
  );
  static const VerificationMeta _transactionKindMeta = const VerificationMeta(
    'transactionKind',
  );
  late final GeneratedColumn<String> transactionKind = GeneratedColumn<String>(
    'transaction_kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (transaction_kind IN (\'income\', \'expense\', \'transfer\'))',
  );
  static const VerificationMeta _accountIdMeta = const VerificationMeta(
    'accountId',
  );
  late final GeneratedColumn<String> accountId = GeneratedColumn<String>(
    'account_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _currencyCodeMeta = const VerificationMeta(
    'currencyCode',
  );
  late final GeneratedColumn<String> currencyCode = GeneratedColumn<String>(
    'currency_code',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _amountMinorMeta = const VerificationMeta(
    'amountMinor',
  );
  late final GeneratedColumn<int> amountMinor = GeneratedColumn<int>(
    'amount_minor',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (amount_minor BETWEEN -999999999999999 AND 999999999999999)',
  );
  static const VerificationMeta _counterAccountIdMeta = const VerificationMeta(
    'counterAccountId',
  );
  late final GeneratedColumn<String> counterAccountId = GeneratedColumn<String>(
    'counter_account_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  static const VerificationMeta _counterCurrencyCodeMeta =
      const VerificationMeta('counterCurrencyCode');
  late final GeneratedColumn<String> counterCurrencyCode =
      GeneratedColumn<String>(
        'counter_currency_code',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        $customConstraints: '',
      );
  static const VerificationMeta _counterAmountMinorMeta =
      const VerificationMeta('counterAmountMinor');
  late final GeneratedColumn<int> counterAmountMinor = GeneratedColumn<int>(
    'counter_amount_minor',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  static const VerificationMeta _categoryIdMeta = const VerificationMeta(
    'categoryId',
  );
  late final GeneratedColumn<String> categoryId = GeneratedColumn<String>(
    'category_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints:
        'NOT NULL REFERENCES transaction_categories(id) ON DELETE RESTRICT',
  );
  static const VerificationMeta _noteMeta = const VerificationMeta('note');
  late final GeneratedColumn<String> note = GeneratedColumn<String>(
    'note',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT \'\' CHECK (length(note) <= 1000)',
    defaultValue: const CustomExpression('\'\''),
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 0',
    defaultValue: const CustomExpression('0'),
  );
  static const VerificationMeta _isHiddenMeta = const VerificationMeta(
    'isHidden',
  );
  late final GeneratedColumn<int> isHidden = GeneratedColumn<int>(
    'is_hidden',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 0 CHECK (is_hidden IN (0, 1))',
    defaultValue: const CustomExpression('0'),
  );
  static const VerificationMeta _scheduleEnabledMeta = const VerificationMeta(
    'scheduleEnabled',
  );
  late final GeneratedColumn<int> scheduleEnabled = GeneratedColumn<int>(
    'schedule_enabled',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 0 CHECK (schedule_enabled IN (0, 1))',
    defaultValue: const CustomExpression('0'),
  );
  static const VerificationMeta _scheduleRuleJsonMeta = const VerificationMeta(
    'scheduleRuleJson',
  );
  late final GeneratedColumn<String> scheduleRuleJson = GeneratedColumn<String>(
    'schedule_rule_json',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  static const VerificationMeta _scheduleTimezoneMeta = const VerificationMeta(
    'scheduleTimezone',
  );
  late final GeneratedColumn<String> scheduleTimezone = GeneratedColumn<String>(
    'schedule_timezone',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  static const VerificationMeta _startsAtMeta = const VerificationMeta(
    'startsAt',
  );
  late final GeneratedColumn<int> startsAt = GeneratedColumn<int>(
    'starts_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'CHECK (starts_at >= 0)',
  );
  static const VerificationMeta _endsAtMeta = const VerificationMeta('endsAt');
  late final GeneratedColumn<int> endsAt = GeneratedColumn<int>(
    'ends_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'CHECK (ends_at >= 0)',
  );
  static const VerificationMeta _ruleVersionMeta = const VerificationMeta(
    'ruleVersion',
  );
  late final GeneratedColumn<int> ruleVersion = GeneratedColumn<int>(
    'rule_version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 1 CHECK (rule_version >= 1)',
    defaultValue: const CustomExpression('1'),
  );
  static const VerificationMeta _scannedThroughLocalDateMeta =
      const VerificationMeta('scannedThroughLocalDate');
  late final GeneratedColumn<String> scannedThroughLocalDate =
      GeneratedColumn<String>(
        'scanned_through_local_date',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        $customConstraints: '',
      );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (created_at >= 0)',
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (updated_at >= created_at)',
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'CHECK (deleted_at IS NULL OR (deleted_at >= created_at AND updated_at >= deleted_at))',
  );
  static const VerificationMeta _revisionMeta = const VerificationMeta(
    'revision',
  );
  late final GeneratedColumn<int> revision = GeneratedColumn<int>(
    'revision',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 1 CHECK (revision >= 1)',
    defaultValue: const CustomExpression('1'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    templateKind,
    transactionKind,
    accountId,
    currencyCode,
    amountMinor,
    counterAccountId,
    counterCurrencyCode,
    counterAmountMinor,
    categoryId,
    note,
    sortOrder,
    isHidden,
    scheduleEnabled,
    scheduleRuleJson,
    scheduleTimezone,
    startsAt,
    endsAt,
    ruleVersion,
    scannedThroughLocalDate,
    createdAt,
    updatedAt,
    deletedAt,
    revision,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'templates';
  @override
  VerificationContext validateIntegrity(
    Insertable<Template> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('template_kind')) {
      context.handle(
        _templateKindMeta,
        templateKind.isAcceptableOrUnknown(
          data['template_kind']!,
          _templateKindMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_templateKindMeta);
    }
    if (data.containsKey('transaction_kind')) {
      context.handle(
        _transactionKindMeta,
        transactionKind.isAcceptableOrUnknown(
          data['transaction_kind']!,
          _transactionKindMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_transactionKindMeta);
    }
    if (data.containsKey('account_id')) {
      context.handle(
        _accountIdMeta,
        accountId.isAcceptableOrUnknown(data['account_id']!, _accountIdMeta),
      );
    } else if (isInserting) {
      context.missing(_accountIdMeta);
    }
    if (data.containsKey('currency_code')) {
      context.handle(
        _currencyCodeMeta,
        currencyCode.isAcceptableOrUnknown(
          data['currency_code']!,
          _currencyCodeMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_currencyCodeMeta);
    }
    if (data.containsKey('amount_minor')) {
      context.handle(
        _amountMinorMeta,
        amountMinor.isAcceptableOrUnknown(
          data['amount_minor']!,
          _amountMinorMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_amountMinorMeta);
    }
    if (data.containsKey('counter_account_id')) {
      context.handle(
        _counterAccountIdMeta,
        counterAccountId.isAcceptableOrUnknown(
          data['counter_account_id']!,
          _counterAccountIdMeta,
        ),
      );
    }
    if (data.containsKey('counter_currency_code')) {
      context.handle(
        _counterCurrencyCodeMeta,
        counterCurrencyCode.isAcceptableOrUnknown(
          data['counter_currency_code']!,
          _counterCurrencyCodeMeta,
        ),
      );
    }
    if (data.containsKey('counter_amount_minor')) {
      context.handle(
        _counterAmountMinorMeta,
        counterAmountMinor.isAcceptableOrUnknown(
          data['counter_amount_minor']!,
          _counterAmountMinorMeta,
        ),
      );
    }
    if (data.containsKey('category_id')) {
      context.handle(
        _categoryIdMeta,
        categoryId.isAcceptableOrUnknown(data['category_id']!, _categoryIdMeta),
      );
    } else if (isInserting) {
      context.missing(_categoryIdMeta);
    }
    if (data.containsKey('note')) {
      context.handle(
        _noteMeta,
        note.isAcceptableOrUnknown(data['note']!, _noteMeta),
      );
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    }
    if (data.containsKey('is_hidden')) {
      context.handle(
        _isHiddenMeta,
        isHidden.isAcceptableOrUnknown(data['is_hidden']!, _isHiddenMeta),
      );
    }
    if (data.containsKey('schedule_enabled')) {
      context.handle(
        _scheduleEnabledMeta,
        scheduleEnabled.isAcceptableOrUnknown(
          data['schedule_enabled']!,
          _scheduleEnabledMeta,
        ),
      );
    }
    if (data.containsKey('schedule_rule_json')) {
      context.handle(
        _scheduleRuleJsonMeta,
        scheduleRuleJson.isAcceptableOrUnknown(
          data['schedule_rule_json']!,
          _scheduleRuleJsonMeta,
        ),
      );
    }
    if (data.containsKey('schedule_timezone')) {
      context.handle(
        _scheduleTimezoneMeta,
        scheduleTimezone.isAcceptableOrUnknown(
          data['schedule_timezone']!,
          _scheduleTimezoneMeta,
        ),
      );
    }
    if (data.containsKey('starts_at')) {
      context.handle(
        _startsAtMeta,
        startsAt.isAcceptableOrUnknown(data['starts_at']!, _startsAtMeta),
      );
    }
    if (data.containsKey('ends_at')) {
      context.handle(
        _endsAtMeta,
        endsAt.isAcceptableOrUnknown(data['ends_at']!, _endsAtMeta),
      );
    }
    if (data.containsKey('rule_version')) {
      context.handle(
        _ruleVersionMeta,
        ruleVersion.isAcceptableOrUnknown(
          data['rule_version']!,
          _ruleVersionMeta,
        ),
      );
    }
    if (data.containsKey('scanned_through_local_date')) {
      context.handle(
        _scannedThroughLocalDateMeta,
        scannedThroughLocalDate.isAcceptableOrUnknown(
          data['scanned_through_local_date']!,
          _scannedThroughLocalDateMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('revision')) {
      context.handle(
        _revisionMeta,
        revision.isAcceptableOrUnknown(data['revision']!, _revisionMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Template map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Template(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      templateKind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}template_kind'],
      )!,
      transactionKind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}transaction_kind'],
      )!,
      accountId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}account_id'],
      )!,
      currencyCode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}currency_code'],
      )!,
      amountMinor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}amount_minor'],
      )!,
      counterAccountId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}counter_account_id'],
      ),
      counterCurrencyCode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}counter_currency_code'],
      ),
      counterAmountMinor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}counter_amount_minor'],
      ),
      categoryId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}category_id'],
      )!,
      note: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}note'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      isHidden: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}is_hidden'],
      )!,
      scheduleEnabled: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}schedule_enabled'],
      )!,
      scheduleRuleJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}schedule_rule_json'],
      ),
      scheduleTimezone: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}schedule_timezone'],
      ),
      startsAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}starts_at'],
      ),
      endsAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}ends_at'],
      ),
      ruleVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}rule_version'],
      )!,
      scannedThroughLocalDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}scanned_through_local_date'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      revision: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}revision'],
      )!,
    );
  }

  @override
  Templates createAlias(String alias) {
    return Templates(attachedDatabase, alias);
  }

  @override
  bool get isStrict => true;
  @override
  List<String> get customConstraints => const [
    'FOREIGN KEY (account_id, currency_code) REFERENCES accounts(id, currency_code) ON DELETE RESTRICT',
    'FOREIGN KEY (counter_account_id, counter_currency_code) REFERENCES accounts(id, currency_code) ON DELETE RESTRICT',
    'CHECK ((transaction_kind IN (\'income\', \'expense\') AND counter_account_id IS NULL AND counter_currency_code IS NULL AND counter_amount_minor IS NULL) OR (transaction_kind = \'transfer\' AND amount_minor >= 0 AND counter_account_id IS NOT NULL AND counter_account_id <> account_id AND counter_currency_code IS NOT NULL AND counter_amount_minor IS NOT NULL AND counter_amount_minor BETWEEN 0 AND 999999999999999 AND (currency_code <> counter_currency_code OR amount_minor = counter_amount_minor)))',
    'CHECK (ends_at IS NULL OR (starts_at IS NOT NULL AND ends_at >= starts_at))',
    'CHECK ((template_kind = \'normal\' AND schedule_enabled = 0 AND schedule_rule_json IS NULL AND schedule_timezone IS NULL AND starts_at IS NULL AND ends_at IS NULL AND scanned_through_local_date IS NULL) OR (template_kind = \'scheduled\' AND schedule_rule_json IS NOT NULL AND schedule_timezone IS NOT NULL AND starts_at IS NOT NULL))',
  ];
  @override
  bool get dontWriteConstraints => true;
}

class Template extends DataClass implements Insertable<Template> {
  final String id;
  final String name;
  final String templateKind;
  final String transactionKind;
  final String accountId;
  final String currencyCode;
  final int amountMinor;
  final String? counterAccountId;
  final String? counterCurrencyCode;
  final int? counterAmountMinor;
  final String categoryId;
  final String note;
  final int sortOrder;
  final int isHidden;
  final int scheduleEnabled;
  final String? scheduleRuleJson;
  final String? scheduleTimezone;
  final int? startsAt;
  final int? endsAt;
  final int ruleVersion;
  final String? scannedThroughLocalDate;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;
  final int revision;
  const Template({
    required this.id,
    required this.name,
    required this.templateKind,
    required this.transactionKind,
    required this.accountId,
    required this.currencyCode,
    required this.amountMinor,
    this.counterAccountId,
    this.counterCurrencyCode,
    this.counterAmountMinor,
    required this.categoryId,
    required this.note,
    required this.sortOrder,
    required this.isHidden,
    required this.scheduleEnabled,
    this.scheduleRuleJson,
    this.scheduleTimezone,
    this.startsAt,
    this.endsAt,
    required this.ruleVersion,
    this.scannedThroughLocalDate,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    required this.revision,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['template_kind'] = Variable<String>(templateKind);
    map['transaction_kind'] = Variable<String>(transactionKind);
    map['account_id'] = Variable<String>(accountId);
    map['currency_code'] = Variable<String>(currencyCode);
    map['amount_minor'] = Variable<int>(amountMinor);
    if (!nullToAbsent || counterAccountId != null) {
      map['counter_account_id'] = Variable<String>(counterAccountId);
    }
    if (!nullToAbsent || counterCurrencyCode != null) {
      map['counter_currency_code'] = Variable<String>(counterCurrencyCode);
    }
    if (!nullToAbsent || counterAmountMinor != null) {
      map['counter_amount_minor'] = Variable<int>(counterAmountMinor);
    }
    map['category_id'] = Variable<String>(categoryId);
    map['note'] = Variable<String>(note);
    map['sort_order'] = Variable<int>(sortOrder);
    map['is_hidden'] = Variable<int>(isHidden);
    map['schedule_enabled'] = Variable<int>(scheduleEnabled);
    if (!nullToAbsent || scheduleRuleJson != null) {
      map['schedule_rule_json'] = Variable<String>(scheduleRuleJson);
    }
    if (!nullToAbsent || scheduleTimezone != null) {
      map['schedule_timezone'] = Variable<String>(scheduleTimezone);
    }
    if (!nullToAbsent || startsAt != null) {
      map['starts_at'] = Variable<int>(startsAt);
    }
    if (!nullToAbsent || endsAt != null) {
      map['ends_at'] = Variable<int>(endsAt);
    }
    map['rule_version'] = Variable<int>(ruleVersion);
    if (!nullToAbsent || scannedThroughLocalDate != null) {
      map['scanned_through_local_date'] = Variable<String>(
        scannedThroughLocalDate,
      );
    }
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['revision'] = Variable<int>(revision);
    return map;
  }

  TemplatesCompanion toCompanion(bool nullToAbsent) {
    return TemplatesCompanion(
      id: Value(id),
      name: Value(name),
      templateKind: Value(templateKind),
      transactionKind: Value(transactionKind),
      accountId: Value(accountId),
      currencyCode: Value(currencyCode),
      amountMinor: Value(amountMinor),
      counterAccountId: counterAccountId == null && nullToAbsent
          ? const Value.absent()
          : Value(counterAccountId),
      counterCurrencyCode: counterCurrencyCode == null && nullToAbsent
          ? const Value.absent()
          : Value(counterCurrencyCode),
      counterAmountMinor: counterAmountMinor == null && nullToAbsent
          ? const Value.absent()
          : Value(counterAmountMinor),
      categoryId: Value(categoryId),
      note: Value(note),
      sortOrder: Value(sortOrder),
      isHidden: Value(isHidden),
      scheduleEnabled: Value(scheduleEnabled),
      scheduleRuleJson: scheduleRuleJson == null && nullToAbsent
          ? const Value.absent()
          : Value(scheduleRuleJson),
      scheduleTimezone: scheduleTimezone == null && nullToAbsent
          ? const Value.absent()
          : Value(scheduleTimezone),
      startsAt: startsAt == null && nullToAbsent
          ? const Value.absent()
          : Value(startsAt),
      endsAt: endsAt == null && nullToAbsent
          ? const Value.absent()
          : Value(endsAt),
      ruleVersion: Value(ruleVersion),
      scannedThroughLocalDate: scannedThroughLocalDate == null && nullToAbsent
          ? const Value.absent()
          : Value(scannedThroughLocalDate),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      revision: Value(revision),
    );
  }

  factory Template.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Template(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      templateKind: serializer.fromJson<String>(json['template_kind']),
      transactionKind: serializer.fromJson<String>(json['transaction_kind']),
      accountId: serializer.fromJson<String>(json['account_id']),
      currencyCode: serializer.fromJson<String>(json['currency_code']),
      amountMinor: serializer.fromJson<int>(json['amount_minor']),
      counterAccountId: serializer.fromJson<String?>(
        json['counter_account_id'],
      ),
      counterCurrencyCode: serializer.fromJson<String?>(
        json['counter_currency_code'],
      ),
      counterAmountMinor: serializer.fromJson<int?>(
        json['counter_amount_minor'],
      ),
      categoryId: serializer.fromJson<String>(json['category_id']),
      note: serializer.fromJson<String>(json['note']),
      sortOrder: serializer.fromJson<int>(json['sort_order']),
      isHidden: serializer.fromJson<int>(json['is_hidden']),
      scheduleEnabled: serializer.fromJson<int>(json['schedule_enabled']),
      scheduleRuleJson: serializer.fromJson<String?>(
        json['schedule_rule_json'],
      ),
      scheduleTimezone: serializer.fromJson<String?>(json['schedule_timezone']),
      startsAt: serializer.fromJson<int?>(json['starts_at']),
      endsAt: serializer.fromJson<int?>(json['ends_at']),
      ruleVersion: serializer.fromJson<int>(json['rule_version']),
      scannedThroughLocalDate: serializer.fromJson<String?>(
        json['scanned_through_local_date'],
      ),
      createdAt: serializer.fromJson<int>(json['created_at']),
      updatedAt: serializer.fromJson<int>(json['updated_at']),
      deletedAt: serializer.fromJson<int?>(json['deleted_at']),
      revision: serializer.fromJson<int>(json['revision']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'template_kind': serializer.toJson<String>(templateKind),
      'transaction_kind': serializer.toJson<String>(transactionKind),
      'account_id': serializer.toJson<String>(accountId),
      'currency_code': serializer.toJson<String>(currencyCode),
      'amount_minor': serializer.toJson<int>(amountMinor),
      'counter_account_id': serializer.toJson<String?>(counterAccountId),
      'counter_currency_code': serializer.toJson<String?>(counterCurrencyCode),
      'counter_amount_minor': serializer.toJson<int?>(counterAmountMinor),
      'category_id': serializer.toJson<String>(categoryId),
      'note': serializer.toJson<String>(note),
      'sort_order': serializer.toJson<int>(sortOrder),
      'is_hidden': serializer.toJson<int>(isHidden),
      'schedule_enabled': serializer.toJson<int>(scheduleEnabled),
      'schedule_rule_json': serializer.toJson<String?>(scheduleRuleJson),
      'schedule_timezone': serializer.toJson<String?>(scheduleTimezone),
      'starts_at': serializer.toJson<int?>(startsAt),
      'ends_at': serializer.toJson<int?>(endsAt),
      'rule_version': serializer.toJson<int>(ruleVersion),
      'scanned_through_local_date': serializer.toJson<String?>(
        scannedThroughLocalDate,
      ),
      'created_at': serializer.toJson<int>(createdAt),
      'updated_at': serializer.toJson<int>(updatedAt),
      'deleted_at': serializer.toJson<int?>(deletedAt),
      'revision': serializer.toJson<int>(revision),
    };
  }

  Template copyWith({
    String? id,
    String? name,
    String? templateKind,
    String? transactionKind,
    String? accountId,
    String? currencyCode,
    int? amountMinor,
    Value<String?> counterAccountId = const Value.absent(),
    Value<String?> counterCurrencyCode = const Value.absent(),
    Value<int?> counterAmountMinor = const Value.absent(),
    String? categoryId,
    String? note,
    int? sortOrder,
    int? isHidden,
    int? scheduleEnabled,
    Value<String?> scheduleRuleJson = const Value.absent(),
    Value<String?> scheduleTimezone = const Value.absent(),
    Value<int?> startsAt = const Value.absent(),
    Value<int?> endsAt = const Value.absent(),
    int? ruleVersion,
    Value<String?> scannedThroughLocalDate = const Value.absent(),
    int? createdAt,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    int? revision,
  }) => Template(
    id: id ?? this.id,
    name: name ?? this.name,
    templateKind: templateKind ?? this.templateKind,
    transactionKind: transactionKind ?? this.transactionKind,
    accountId: accountId ?? this.accountId,
    currencyCode: currencyCode ?? this.currencyCode,
    amountMinor: amountMinor ?? this.amountMinor,
    counterAccountId: counterAccountId.present
        ? counterAccountId.value
        : this.counterAccountId,
    counterCurrencyCode: counterCurrencyCode.present
        ? counterCurrencyCode.value
        : this.counterCurrencyCode,
    counterAmountMinor: counterAmountMinor.present
        ? counterAmountMinor.value
        : this.counterAmountMinor,
    categoryId: categoryId ?? this.categoryId,
    note: note ?? this.note,
    sortOrder: sortOrder ?? this.sortOrder,
    isHidden: isHidden ?? this.isHidden,
    scheduleEnabled: scheduleEnabled ?? this.scheduleEnabled,
    scheduleRuleJson: scheduleRuleJson.present
        ? scheduleRuleJson.value
        : this.scheduleRuleJson,
    scheduleTimezone: scheduleTimezone.present
        ? scheduleTimezone.value
        : this.scheduleTimezone,
    startsAt: startsAt.present ? startsAt.value : this.startsAt,
    endsAt: endsAt.present ? endsAt.value : this.endsAt,
    ruleVersion: ruleVersion ?? this.ruleVersion,
    scannedThroughLocalDate: scannedThroughLocalDate.present
        ? scannedThroughLocalDate.value
        : this.scannedThroughLocalDate,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    revision: revision ?? this.revision,
  );
  Template copyWithCompanion(TemplatesCompanion data) {
    return Template(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      templateKind: data.templateKind.present
          ? data.templateKind.value
          : this.templateKind,
      transactionKind: data.transactionKind.present
          ? data.transactionKind.value
          : this.transactionKind,
      accountId: data.accountId.present ? data.accountId.value : this.accountId,
      currencyCode: data.currencyCode.present
          ? data.currencyCode.value
          : this.currencyCode,
      amountMinor: data.amountMinor.present
          ? data.amountMinor.value
          : this.amountMinor,
      counterAccountId: data.counterAccountId.present
          ? data.counterAccountId.value
          : this.counterAccountId,
      counterCurrencyCode: data.counterCurrencyCode.present
          ? data.counterCurrencyCode.value
          : this.counterCurrencyCode,
      counterAmountMinor: data.counterAmountMinor.present
          ? data.counterAmountMinor.value
          : this.counterAmountMinor,
      categoryId: data.categoryId.present
          ? data.categoryId.value
          : this.categoryId,
      note: data.note.present ? data.note.value : this.note,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      isHidden: data.isHidden.present ? data.isHidden.value : this.isHidden,
      scheduleEnabled: data.scheduleEnabled.present
          ? data.scheduleEnabled.value
          : this.scheduleEnabled,
      scheduleRuleJson: data.scheduleRuleJson.present
          ? data.scheduleRuleJson.value
          : this.scheduleRuleJson,
      scheduleTimezone: data.scheduleTimezone.present
          ? data.scheduleTimezone.value
          : this.scheduleTimezone,
      startsAt: data.startsAt.present ? data.startsAt.value : this.startsAt,
      endsAt: data.endsAt.present ? data.endsAt.value : this.endsAt,
      ruleVersion: data.ruleVersion.present
          ? data.ruleVersion.value
          : this.ruleVersion,
      scannedThroughLocalDate: data.scannedThroughLocalDate.present
          ? data.scannedThroughLocalDate.value
          : this.scannedThroughLocalDate,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      revision: data.revision.present ? data.revision.value : this.revision,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Template(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('templateKind: $templateKind, ')
          ..write('transactionKind: $transactionKind, ')
          ..write('accountId: $accountId, ')
          ..write('currencyCode: $currencyCode, ')
          ..write('amountMinor: $amountMinor, ')
          ..write('counterAccountId: $counterAccountId, ')
          ..write('counterCurrencyCode: $counterCurrencyCode, ')
          ..write('counterAmountMinor: $counterAmountMinor, ')
          ..write('categoryId: $categoryId, ')
          ..write('note: $note, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('isHidden: $isHidden, ')
          ..write('scheduleEnabled: $scheduleEnabled, ')
          ..write('scheduleRuleJson: $scheduleRuleJson, ')
          ..write('scheduleTimezone: $scheduleTimezone, ')
          ..write('startsAt: $startsAt, ')
          ..write('endsAt: $endsAt, ')
          ..write('ruleVersion: $ruleVersion, ')
          ..write('scannedThroughLocalDate: $scannedThroughLocalDate, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('revision: $revision')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hashAll([
    id,
    name,
    templateKind,
    transactionKind,
    accountId,
    currencyCode,
    amountMinor,
    counterAccountId,
    counterCurrencyCode,
    counterAmountMinor,
    categoryId,
    note,
    sortOrder,
    isHidden,
    scheduleEnabled,
    scheduleRuleJson,
    scheduleTimezone,
    startsAt,
    endsAt,
    ruleVersion,
    scannedThroughLocalDate,
    createdAt,
    updatedAt,
    deletedAt,
    revision,
  ]);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Template &&
          other.id == this.id &&
          other.name == this.name &&
          other.templateKind == this.templateKind &&
          other.transactionKind == this.transactionKind &&
          other.accountId == this.accountId &&
          other.currencyCode == this.currencyCode &&
          other.amountMinor == this.amountMinor &&
          other.counterAccountId == this.counterAccountId &&
          other.counterCurrencyCode == this.counterCurrencyCode &&
          other.counterAmountMinor == this.counterAmountMinor &&
          other.categoryId == this.categoryId &&
          other.note == this.note &&
          other.sortOrder == this.sortOrder &&
          other.isHidden == this.isHidden &&
          other.scheduleEnabled == this.scheduleEnabled &&
          other.scheduleRuleJson == this.scheduleRuleJson &&
          other.scheduleTimezone == this.scheduleTimezone &&
          other.startsAt == this.startsAt &&
          other.endsAt == this.endsAt &&
          other.ruleVersion == this.ruleVersion &&
          other.scannedThroughLocalDate == this.scannedThroughLocalDate &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.revision == this.revision);
}

class TemplatesCompanion extends UpdateCompanion<Template> {
  final Value<String> id;
  final Value<String> name;
  final Value<String> templateKind;
  final Value<String> transactionKind;
  final Value<String> accountId;
  final Value<String> currencyCode;
  final Value<int> amountMinor;
  final Value<String?> counterAccountId;
  final Value<String?> counterCurrencyCode;
  final Value<int?> counterAmountMinor;
  final Value<String> categoryId;
  final Value<String> note;
  final Value<int> sortOrder;
  final Value<int> isHidden;
  final Value<int> scheduleEnabled;
  final Value<String?> scheduleRuleJson;
  final Value<String?> scheduleTimezone;
  final Value<int?> startsAt;
  final Value<int?> endsAt;
  final Value<int> ruleVersion;
  final Value<String?> scannedThroughLocalDate;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<int> revision;
  final Value<int> rowid;
  const TemplatesCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.templateKind = const Value.absent(),
    this.transactionKind = const Value.absent(),
    this.accountId = const Value.absent(),
    this.currencyCode = const Value.absent(),
    this.amountMinor = const Value.absent(),
    this.counterAccountId = const Value.absent(),
    this.counterCurrencyCode = const Value.absent(),
    this.counterAmountMinor = const Value.absent(),
    this.categoryId = const Value.absent(),
    this.note = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.isHidden = const Value.absent(),
    this.scheduleEnabled = const Value.absent(),
    this.scheduleRuleJson = const Value.absent(),
    this.scheduleTimezone = const Value.absent(),
    this.startsAt = const Value.absent(),
    this.endsAt = const Value.absent(),
    this.ruleVersion = const Value.absent(),
    this.scannedThroughLocalDate = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.revision = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TemplatesCompanion.insert({
    required String id,
    required String name,
    required String templateKind,
    required String transactionKind,
    required String accountId,
    required String currencyCode,
    required int amountMinor,
    this.counterAccountId = const Value.absent(),
    this.counterCurrencyCode = const Value.absent(),
    this.counterAmountMinor = const Value.absent(),
    required String categoryId,
    this.note = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.isHidden = const Value.absent(),
    this.scheduleEnabled = const Value.absent(),
    this.scheduleRuleJson = const Value.absent(),
    this.scheduleTimezone = const Value.absent(),
    this.startsAt = const Value.absent(),
    this.endsAt = const Value.absent(),
    this.ruleVersion = const Value.absent(),
    this.scannedThroughLocalDate = const Value.absent(),
    required int createdAt,
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    this.revision = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       templateKind = Value(templateKind),
       transactionKind = Value(transactionKind),
       accountId = Value(accountId),
       currencyCode = Value(currencyCode),
       amountMinor = Value(amountMinor),
       categoryId = Value(categoryId),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<Template> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? templateKind,
    Expression<String>? transactionKind,
    Expression<String>? accountId,
    Expression<String>? currencyCode,
    Expression<int>? amountMinor,
    Expression<String>? counterAccountId,
    Expression<String>? counterCurrencyCode,
    Expression<int>? counterAmountMinor,
    Expression<String>? categoryId,
    Expression<String>? note,
    Expression<int>? sortOrder,
    Expression<int>? isHidden,
    Expression<int>? scheduleEnabled,
    Expression<String>? scheduleRuleJson,
    Expression<String>? scheduleTimezone,
    Expression<int>? startsAt,
    Expression<int>? endsAt,
    Expression<int>? ruleVersion,
    Expression<String>? scannedThroughLocalDate,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<int>? revision,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (templateKind != null) 'template_kind': templateKind,
      if (transactionKind != null) 'transaction_kind': transactionKind,
      if (accountId != null) 'account_id': accountId,
      if (currencyCode != null) 'currency_code': currencyCode,
      if (amountMinor != null) 'amount_minor': amountMinor,
      if (counterAccountId != null) 'counter_account_id': counterAccountId,
      if (counterCurrencyCode != null)
        'counter_currency_code': counterCurrencyCode,
      if (counterAmountMinor != null)
        'counter_amount_minor': counterAmountMinor,
      if (categoryId != null) 'category_id': categoryId,
      if (note != null) 'note': note,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (isHidden != null) 'is_hidden': isHidden,
      if (scheduleEnabled != null) 'schedule_enabled': scheduleEnabled,
      if (scheduleRuleJson != null) 'schedule_rule_json': scheduleRuleJson,
      if (scheduleTimezone != null) 'schedule_timezone': scheduleTimezone,
      if (startsAt != null) 'starts_at': startsAt,
      if (endsAt != null) 'ends_at': endsAt,
      if (ruleVersion != null) 'rule_version': ruleVersion,
      if (scannedThroughLocalDate != null)
        'scanned_through_local_date': scannedThroughLocalDate,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (revision != null) 'revision': revision,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TemplatesCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<String>? templateKind,
    Value<String>? transactionKind,
    Value<String>? accountId,
    Value<String>? currencyCode,
    Value<int>? amountMinor,
    Value<String?>? counterAccountId,
    Value<String?>? counterCurrencyCode,
    Value<int?>? counterAmountMinor,
    Value<String>? categoryId,
    Value<String>? note,
    Value<int>? sortOrder,
    Value<int>? isHidden,
    Value<int>? scheduleEnabled,
    Value<String?>? scheduleRuleJson,
    Value<String?>? scheduleTimezone,
    Value<int?>? startsAt,
    Value<int?>? endsAt,
    Value<int>? ruleVersion,
    Value<String?>? scannedThroughLocalDate,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<int>? revision,
    Value<int>? rowid,
  }) {
    return TemplatesCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      templateKind: templateKind ?? this.templateKind,
      transactionKind: transactionKind ?? this.transactionKind,
      accountId: accountId ?? this.accountId,
      currencyCode: currencyCode ?? this.currencyCode,
      amountMinor: amountMinor ?? this.amountMinor,
      counterAccountId: counterAccountId ?? this.counterAccountId,
      counterCurrencyCode: counterCurrencyCode ?? this.counterCurrencyCode,
      counterAmountMinor: counterAmountMinor ?? this.counterAmountMinor,
      categoryId: categoryId ?? this.categoryId,
      note: note ?? this.note,
      sortOrder: sortOrder ?? this.sortOrder,
      isHidden: isHidden ?? this.isHidden,
      scheduleEnabled: scheduleEnabled ?? this.scheduleEnabled,
      scheduleRuleJson: scheduleRuleJson ?? this.scheduleRuleJson,
      scheduleTimezone: scheduleTimezone ?? this.scheduleTimezone,
      startsAt: startsAt ?? this.startsAt,
      endsAt: endsAt ?? this.endsAt,
      ruleVersion: ruleVersion ?? this.ruleVersion,
      scannedThroughLocalDate:
          scannedThroughLocalDate ?? this.scannedThroughLocalDate,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      revision: revision ?? this.revision,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (templateKind.present) {
      map['template_kind'] = Variable<String>(templateKind.value);
    }
    if (transactionKind.present) {
      map['transaction_kind'] = Variable<String>(transactionKind.value);
    }
    if (accountId.present) {
      map['account_id'] = Variable<String>(accountId.value);
    }
    if (currencyCode.present) {
      map['currency_code'] = Variable<String>(currencyCode.value);
    }
    if (amountMinor.present) {
      map['amount_minor'] = Variable<int>(amountMinor.value);
    }
    if (counterAccountId.present) {
      map['counter_account_id'] = Variable<String>(counterAccountId.value);
    }
    if (counterCurrencyCode.present) {
      map['counter_currency_code'] = Variable<String>(
        counterCurrencyCode.value,
      );
    }
    if (counterAmountMinor.present) {
      map['counter_amount_minor'] = Variable<int>(counterAmountMinor.value);
    }
    if (categoryId.present) {
      map['category_id'] = Variable<String>(categoryId.value);
    }
    if (note.present) {
      map['note'] = Variable<String>(note.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (isHidden.present) {
      map['is_hidden'] = Variable<int>(isHidden.value);
    }
    if (scheduleEnabled.present) {
      map['schedule_enabled'] = Variable<int>(scheduleEnabled.value);
    }
    if (scheduleRuleJson.present) {
      map['schedule_rule_json'] = Variable<String>(scheduleRuleJson.value);
    }
    if (scheduleTimezone.present) {
      map['schedule_timezone'] = Variable<String>(scheduleTimezone.value);
    }
    if (startsAt.present) {
      map['starts_at'] = Variable<int>(startsAt.value);
    }
    if (endsAt.present) {
      map['ends_at'] = Variable<int>(endsAt.value);
    }
    if (ruleVersion.present) {
      map['rule_version'] = Variable<int>(ruleVersion.value);
    }
    if (scannedThroughLocalDate.present) {
      map['scanned_through_local_date'] = Variable<String>(
        scannedThroughLocalDate.value,
      );
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (revision.present) {
      map['revision'] = Variable<int>(revision.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TemplatesCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('templateKind: $templateKind, ')
          ..write('transactionKind: $transactionKind, ')
          ..write('accountId: $accountId, ')
          ..write('currencyCode: $currencyCode, ')
          ..write('amountMinor: $amountMinor, ')
          ..write('counterAccountId: $counterAccountId, ')
          ..write('counterCurrencyCode: $counterCurrencyCode, ')
          ..write('counterAmountMinor: $counterAmountMinor, ')
          ..write('categoryId: $categoryId, ')
          ..write('note: $note, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('isHidden: $isHidden, ')
          ..write('scheduleEnabled: $scheduleEnabled, ')
          ..write('scheduleRuleJson: $scheduleRuleJson, ')
          ..write('scheduleTimezone: $scheduleTimezone, ')
          ..write('startsAt: $startsAt, ')
          ..write('endsAt: $endsAt, ')
          ..write('ruleVersion: $ruleVersion, ')
          ..write('scannedThroughLocalDate: $scannedThroughLocalDate, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('revision: $revision, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class ScheduledOccurrences extends Table
    with TableInfo<ScheduledOccurrences, ScheduledOccurrence> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  ScheduledOccurrences(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL PRIMARY KEY CHECK (length(id) = 36 AND substr(id, 15, 1) = \'7\' AND substr(id, 20, 1) IN (\'8\', \'9\', \'a\', \'b\'))',
  );
  static const VerificationMeta _templateIdMeta = const VerificationMeta(
    'templateId',
  );
  late final GeneratedColumn<String> templateId = GeneratedColumn<String>(
    'template_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL REFERENCES templates(id) ON DELETE RESTRICT',
  );
  static const VerificationMeta _scheduledLocalDateMeta =
      const VerificationMeta('scheduledLocalDate');
  late final GeneratedColumn<String> scheduledLocalDate =
      GeneratedColumn<String>(
        'scheduled_local_date',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
        $customConstraints:
            'NOT NULL CHECK (length(scheduled_local_date) = 10)',
      );
  static const VerificationMeta _slotKeyMeta = const VerificationMeta(
    'slotKey',
  );
  late final GeneratedColumn<String> slotKey = GeneratedColumn<String>(
    'slot_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints:
        'NOT NULL DEFAULT \'main\' CHECK (length(slot_key) > 0)',
    defaultValue: const CustomExpression('\'main\''),
  );
  static const VerificationMeta _scheduledAtMeta = const VerificationMeta(
    'scheduledAt',
  );
  late final GeneratedColumn<int> scheduledAt = GeneratedColumn<int>(
    'scheduled_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (scheduled_at >= 0)',
  );
  static const VerificationMeta _timezoneNameMeta = const VerificationMeta(
    'timezoneName',
  );
  late final GeneratedColumn<String> timezoneName = GeneratedColumn<String>(
    'timezone_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _ruleVersionMeta = const VerificationMeta(
    'ruleVersion',
  );
  late final GeneratedColumn<int> ruleVersion = GeneratedColumn<int>(
    'rule_version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (rule_version >= 1)',
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT \'pending\' CHECK (status IN (\'pending\', \'applied\', \'skipped\', \'failed\', \'cancelled\'))',
    defaultValue: const CustomExpression('\'pending\''),
  );
  static const VerificationMeta _attemptCountMeta = const VerificationMeta(
    'attemptCount',
  );
  late final GeneratedColumn<int> attemptCount = GeneratedColumn<int>(
    'attempt_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 0 CHECK (attempt_count >= 0)',
    defaultValue: const CustomExpression('0'),
  );
  static const VerificationMeta _lastErrorCodeMeta = const VerificationMeta(
    'lastErrorCode',
  );
  late final GeneratedColumn<String> lastErrorCode = GeneratedColumn<String>(
    'last_error_code',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (created_at >= 0)',
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (updated_at >= created_at)',
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'CHECK (deleted_at IS NULL OR (deleted_at >= created_at AND updated_at >= deleted_at))',
  );
  static const VerificationMeta _revisionMeta = const VerificationMeta(
    'revision',
  );
  late final GeneratedColumn<int> revision = GeneratedColumn<int>(
    'revision',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 1 CHECK (revision >= 1)',
    defaultValue: const CustomExpression('1'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    templateId,
    scheduledLocalDate,
    slotKey,
    scheduledAt,
    timezoneName,
    ruleVersion,
    status,
    attemptCount,
    lastErrorCode,
    createdAt,
    updatedAt,
    deletedAt,
    revision,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'scheduled_occurrences';
  @override
  VerificationContext validateIntegrity(
    Insertable<ScheduledOccurrence> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('template_id')) {
      context.handle(
        _templateIdMeta,
        templateId.isAcceptableOrUnknown(data['template_id']!, _templateIdMeta),
      );
    } else if (isInserting) {
      context.missing(_templateIdMeta);
    }
    if (data.containsKey('scheduled_local_date')) {
      context.handle(
        _scheduledLocalDateMeta,
        scheduledLocalDate.isAcceptableOrUnknown(
          data['scheduled_local_date']!,
          _scheduledLocalDateMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_scheduledLocalDateMeta);
    }
    if (data.containsKey('slot_key')) {
      context.handle(
        _slotKeyMeta,
        slotKey.isAcceptableOrUnknown(data['slot_key']!, _slotKeyMeta),
      );
    }
    if (data.containsKey('scheduled_at')) {
      context.handle(
        _scheduledAtMeta,
        scheduledAt.isAcceptableOrUnknown(
          data['scheduled_at']!,
          _scheduledAtMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_scheduledAtMeta);
    }
    if (data.containsKey('timezone_name')) {
      context.handle(
        _timezoneNameMeta,
        timezoneName.isAcceptableOrUnknown(
          data['timezone_name']!,
          _timezoneNameMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_timezoneNameMeta);
    }
    if (data.containsKey('rule_version')) {
      context.handle(
        _ruleVersionMeta,
        ruleVersion.isAcceptableOrUnknown(
          data['rule_version']!,
          _ruleVersionMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_ruleVersionMeta);
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    }
    if (data.containsKey('attempt_count')) {
      context.handle(
        _attemptCountMeta,
        attemptCount.isAcceptableOrUnknown(
          data['attempt_count']!,
          _attemptCountMeta,
        ),
      );
    }
    if (data.containsKey('last_error_code')) {
      context.handle(
        _lastErrorCodeMeta,
        lastErrorCode.isAcceptableOrUnknown(
          data['last_error_code']!,
          _lastErrorCodeMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('revision')) {
      context.handle(
        _revisionMeta,
        revision.isAcceptableOrUnknown(data['revision']!, _revisionMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {templateId, scheduledLocalDate, slotKey},
  ];
  @override
  ScheduledOccurrence map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ScheduledOccurrence(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      templateId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}template_id'],
      )!,
      scheduledLocalDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}scheduled_local_date'],
      )!,
      slotKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}slot_key'],
      )!,
      scheduledAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}scheduled_at'],
      )!,
      timezoneName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}timezone_name'],
      )!,
      ruleVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}rule_version'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      attemptCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}attempt_count'],
      )!,
      lastErrorCode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_error_code'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      revision: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}revision'],
      )!,
    );
  }

  @override
  ScheduledOccurrences createAlias(String alias) {
    return ScheduledOccurrences(attachedDatabase, alias);
  }

  @override
  bool get isStrict => true;
  @override
  List<String> get customConstraints => const [
    'UNIQUE (template_id, scheduled_local_date, slot_key)',
  ];
  @override
  bool get dontWriteConstraints => true;
}

class ScheduledOccurrence extends DataClass
    implements Insertable<ScheduledOccurrence> {
  final String id;
  final String templateId;
  final String scheduledLocalDate;
  final String slotKey;
  final int scheduledAt;
  final String timezoneName;
  final int ruleVersion;
  final String status;
  final int attemptCount;
  final String? lastErrorCode;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;
  final int revision;
  const ScheduledOccurrence({
    required this.id,
    required this.templateId,
    required this.scheduledLocalDate,
    required this.slotKey,
    required this.scheduledAt,
    required this.timezoneName,
    required this.ruleVersion,
    required this.status,
    required this.attemptCount,
    this.lastErrorCode,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    required this.revision,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['template_id'] = Variable<String>(templateId);
    map['scheduled_local_date'] = Variable<String>(scheduledLocalDate);
    map['slot_key'] = Variable<String>(slotKey);
    map['scheduled_at'] = Variable<int>(scheduledAt);
    map['timezone_name'] = Variable<String>(timezoneName);
    map['rule_version'] = Variable<int>(ruleVersion);
    map['status'] = Variable<String>(status);
    map['attempt_count'] = Variable<int>(attemptCount);
    if (!nullToAbsent || lastErrorCode != null) {
      map['last_error_code'] = Variable<String>(lastErrorCode);
    }
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['revision'] = Variable<int>(revision);
    return map;
  }

  ScheduledOccurrencesCompanion toCompanion(bool nullToAbsent) {
    return ScheduledOccurrencesCompanion(
      id: Value(id),
      templateId: Value(templateId),
      scheduledLocalDate: Value(scheduledLocalDate),
      slotKey: Value(slotKey),
      scheduledAt: Value(scheduledAt),
      timezoneName: Value(timezoneName),
      ruleVersion: Value(ruleVersion),
      status: Value(status),
      attemptCount: Value(attemptCount),
      lastErrorCode: lastErrorCode == null && nullToAbsent
          ? const Value.absent()
          : Value(lastErrorCode),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      revision: Value(revision),
    );
  }

  factory ScheduledOccurrence.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ScheduledOccurrence(
      id: serializer.fromJson<String>(json['id']),
      templateId: serializer.fromJson<String>(json['template_id']),
      scheduledLocalDate: serializer.fromJson<String>(
        json['scheduled_local_date'],
      ),
      slotKey: serializer.fromJson<String>(json['slot_key']),
      scheduledAt: serializer.fromJson<int>(json['scheduled_at']),
      timezoneName: serializer.fromJson<String>(json['timezone_name']),
      ruleVersion: serializer.fromJson<int>(json['rule_version']),
      status: serializer.fromJson<String>(json['status']),
      attemptCount: serializer.fromJson<int>(json['attempt_count']),
      lastErrorCode: serializer.fromJson<String?>(json['last_error_code']),
      createdAt: serializer.fromJson<int>(json['created_at']),
      updatedAt: serializer.fromJson<int>(json['updated_at']),
      deletedAt: serializer.fromJson<int?>(json['deleted_at']),
      revision: serializer.fromJson<int>(json['revision']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'template_id': serializer.toJson<String>(templateId),
      'scheduled_local_date': serializer.toJson<String>(scheduledLocalDate),
      'slot_key': serializer.toJson<String>(slotKey),
      'scheduled_at': serializer.toJson<int>(scheduledAt),
      'timezone_name': serializer.toJson<String>(timezoneName),
      'rule_version': serializer.toJson<int>(ruleVersion),
      'status': serializer.toJson<String>(status),
      'attempt_count': serializer.toJson<int>(attemptCount),
      'last_error_code': serializer.toJson<String?>(lastErrorCode),
      'created_at': serializer.toJson<int>(createdAt),
      'updated_at': serializer.toJson<int>(updatedAt),
      'deleted_at': serializer.toJson<int?>(deletedAt),
      'revision': serializer.toJson<int>(revision),
    };
  }

  ScheduledOccurrence copyWith({
    String? id,
    String? templateId,
    String? scheduledLocalDate,
    String? slotKey,
    int? scheduledAt,
    String? timezoneName,
    int? ruleVersion,
    String? status,
    int? attemptCount,
    Value<String?> lastErrorCode = const Value.absent(),
    int? createdAt,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    int? revision,
  }) => ScheduledOccurrence(
    id: id ?? this.id,
    templateId: templateId ?? this.templateId,
    scheduledLocalDate: scheduledLocalDate ?? this.scheduledLocalDate,
    slotKey: slotKey ?? this.slotKey,
    scheduledAt: scheduledAt ?? this.scheduledAt,
    timezoneName: timezoneName ?? this.timezoneName,
    ruleVersion: ruleVersion ?? this.ruleVersion,
    status: status ?? this.status,
    attemptCount: attemptCount ?? this.attemptCount,
    lastErrorCode: lastErrorCode.present
        ? lastErrorCode.value
        : this.lastErrorCode,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    revision: revision ?? this.revision,
  );
  ScheduledOccurrence copyWithCompanion(ScheduledOccurrencesCompanion data) {
    return ScheduledOccurrence(
      id: data.id.present ? data.id.value : this.id,
      templateId: data.templateId.present
          ? data.templateId.value
          : this.templateId,
      scheduledLocalDate: data.scheduledLocalDate.present
          ? data.scheduledLocalDate.value
          : this.scheduledLocalDate,
      slotKey: data.slotKey.present ? data.slotKey.value : this.slotKey,
      scheduledAt: data.scheduledAt.present
          ? data.scheduledAt.value
          : this.scheduledAt,
      timezoneName: data.timezoneName.present
          ? data.timezoneName.value
          : this.timezoneName,
      ruleVersion: data.ruleVersion.present
          ? data.ruleVersion.value
          : this.ruleVersion,
      status: data.status.present ? data.status.value : this.status,
      attemptCount: data.attemptCount.present
          ? data.attemptCount.value
          : this.attemptCount,
      lastErrorCode: data.lastErrorCode.present
          ? data.lastErrorCode.value
          : this.lastErrorCode,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      revision: data.revision.present ? data.revision.value : this.revision,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ScheduledOccurrence(')
          ..write('id: $id, ')
          ..write('templateId: $templateId, ')
          ..write('scheduledLocalDate: $scheduledLocalDate, ')
          ..write('slotKey: $slotKey, ')
          ..write('scheduledAt: $scheduledAt, ')
          ..write('timezoneName: $timezoneName, ')
          ..write('ruleVersion: $ruleVersion, ')
          ..write('status: $status, ')
          ..write('attemptCount: $attemptCount, ')
          ..write('lastErrorCode: $lastErrorCode, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('revision: $revision')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    templateId,
    scheduledLocalDate,
    slotKey,
    scheduledAt,
    timezoneName,
    ruleVersion,
    status,
    attemptCount,
    lastErrorCode,
    createdAt,
    updatedAt,
    deletedAt,
    revision,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ScheduledOccurrence &&
          other.id == this.id &&
          other.templateId == this.templateId &&
          other.scheduledLocalDate == this.scheduledLocalDate &&
          other.slotKey == this.slotKey &&
          other.scheduledAt == this.scheduledAt &&
          other.timezoneName == this.timezoneName &&
          other.ruleVersion == this.ruleVersion &&
          other.status == this.status &&
          other.attemptCount == this.attemptCount &&
          other.lastErrorCode == this.lastErrorCode &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.revision == this.revision);
}

class ScheduledOccurrencesCompanion
    extends UpdateCompanion<ScheduledOccurrence> {
  final Value<String> id;
  final Value<String> templateId;
  final Value<String> scheduledLocalDate;
  final Value<String> slotKey;
  final Value<int> scheduledAt;
  final Value<String> timezoneName;
  final Value<int> ruleVersion;
  final Value<String> status;
  final Value<int> attemptCount;
  final Value<String?> lastErrorCode;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<int> revision;
  final Value<int> rowid;
  const ScheduledOccurrencesCompanion({
    this.id = const Value.absent(),
    this.templateId = const Value.absent(),
    this.scheduledLocalDate = const Value.absent(),
    this.slotKey = const Value.absent(),
    this.scheduledAt = const Value.absent(),
    this.timezoneName = const Value.absent(),
    this.ruleVersion = const Value.absent(),
    this.status = const Value.absent(),
    this.attemptCount = const Value.absent(),
    this.lastErrorCode = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.revision = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ScheduledOccurrencesCompanion.insert({
    required String id,
    required String templateId,
    required String scheduledLocalDate,
    this.slotKey = const Value.absent(),
    required int scheduledAt,
    required String timezoneName,
    required int ruleVersion,
    this.status = const Value.absent(),
    this.attemptCount = const Value.absent(),
    this.lastErrorCode = const Value.absent(),
    required int createdAt,
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    this.revision = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       templateId = Value(templateId),
       scheduledLocalDate = Value(scheduledLocalDate),
       scheduledAt = Value(scheduledAt),
       timezoneName = Value(timezoneName),
       ruleVersion = Value(ruleVersion),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<ScheduledOccurrence> custom({
    Expression<String>? id,
    Expression<String>? templateId,
    Expression<String>? scheduledLocalDate,
    Expression<String>? slotKey,
    Expression<int>? scheduledAt,
    Expression<String>? timezoneName,
    Expression<int>? ruleVersion,
    Expression<String>? status,
    Expression<int>? attemptCount,
    Expression<String>? lastErrorCode,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<int>? revision,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (templateId != null) 'template_id': templateId,
      if (scheduledLocalDate != null)
        'scheduled_local_date': scheduledLocalDate,
      if (slotKey != null) 'slot_key': slotKey,
      if (scheduledAt != null) 'scheduled_at': scheduledAt,
      if (timezoneName != null) 'timezone_name': timezoneName,
      if (ruleVersion != null) 'rule_version': ruleVersion,
      if (status != null) 'status': status,
      if (attemptCount != null) 'attempt_count': attemptCount,
      if (lastErrorCode != null) 'last_error_code': lastErrorCode,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (revision != null) 'revision': revision,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ScheduledOccurrencesCompanion copyWith({
    Value<String>? id,
    Value<String>? templateId,
    Value<String>? scheduledLocalDate,
    Value<String>? slotKey,
    Value<int>? scheduledAt,
    Value<String>? timezoneName,
    Value<int>? ruleVersion,
    Value<String>? status,
    Value<int>? attemptCount,
    Value<String?>? lastErrorCode,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<int>? revision,
    Value<int>? rowid,
  }) {
    return ScheduledOccurrencesCompanion(
      id: id ?? this.id,
      templateId: templateId ?? this.templateId,
      scheduledLocalDate: scheduledLocalDate ?? this.scheduledLocalDate,
      slotKey: slotKey ?? this.slotKey,
      scheduledAt: scheduledAt ?? this.scheduledAt,
      timezoneName: timezoneName ?? this.timezoneName,
      ruleVersion: ruleVersion ?? this.ruleVersion,
      status: status ?? this.status,
      attemptCount: attemptCount ?? this.attemptCount,
      lastErrorCode: lastErrorCode ?? this.lastErrorCode,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      revision: revision ?? this.revision,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (templateId.present) {
      map['template_id'] = Variable<String>(templateId.value);
    }
    if (scheduledLocalDate.present) {
      map['scheduled_local_date'] = Variable<String>(scheduledLocalDate.value);
    }
    if (slotKey.present) {
      map['slot_key'] = Variable<String>(slotKey.value);
    }
    if (scheduledAt.present) {
      map['scheduled_at'] = Variable<int>(scheduledAt.value);
    }
    if (timezoneName.present) {
      map['timezone_name'] = Variable<String>(timezoneName.value);
    }
    if (ruleVersion.present) {
      map['rule_version'] = Variable<int>(ruleVersion.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (attemptCount.present) {
      map['attempt_count'] = Variable<int>(attemptCount.value);
    }
    if (lastErrorCode.present) {
      map['last_error_code'] = Variable<String>(lastErrorCode.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (revision.present) {
      map['revision'] = Variable<int>(revision.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ScheduledOccurrencesCompanion(')
          ..write('id: $id, ')
          ..write('templateId: $templateId, ')
          ..write('scheduledLocalDate: $scheduledLocalDate, ')
          ..write('slotKey: $slotKey, ')
          ..write('scheduledAt: $scheduledAt, ')
          ..write('timezoneName: $timezoneName, ')
          ..write('ruleVersion: $ruleVersion, ')
          ..write('status: $status, ')
          ..write('attemptCount: $attemptCount, ')
          ..write('lastErrorCode: $lastErrorCode, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('revision: $revision, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class Transactions extends Table with TableInfo<Transactions, Transaction> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  Transactions(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL PRIMARY KEY CHECK (length(id) = 36 AND substr(id, 15, 1) = \'7\' AND substr(id, 20, 1) IN (\'8\', \'9\', \'a\', \'b\'))',
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (kind IN (\'opening\', \'income\', \'expense\', \'transfer\'))',
  );
  static const VerificationMeta _accountIdMeta = const VerificationMeta(
    'accountId',
  );
  late final GeneratedColumn<String> accountId = GeneratedColumn<String>(
    'account_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _currencyCodeMeta = const VerificationMeta(
    'currencyCode',
  );
  late final GeneratedColumn<String> currencyCode = GeneratedColumn<String>(
    'currency_code',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL',
  );
  static const VerificationMeta _amountMinorMeta = const VerificationMeta(
    'amountMinor',
  );
  late final GeneratedColumn<int> amountMinor = GeneratedColumn<int>(
    'amount_minor',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (amount_minor BETWEEN -999999999999999 AND 999999999999999)',
  );
  static const VerificationMeta _counterAccountIdMeta = const VerificationMeta(
    'counterAccountId',
  );
  late final GeneratedColumn<String> counterAccountId = GeneratedColumn<String>(
    'counter_account_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  static const VerificationMeta _counterCurrencyCodeMeta =
      const VerificationMeta('counterCurrencyCode');
  late final GeneratedColumn<String> counterCurrencyCode =
      GeneratedColumn<String>(
        'counter_currency_code',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        $customConstraints: '',
      );
  static const VerificationMeta _counterAmountMinorMeta =
      const VerificationMeta('counterAmountMinor');
  late final GeneratedColumn<int> counterAmountMinor = GeneratedColumn<int>(
    'counter_amount_minor',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: '',
  );
  static const VerificationMeta _categoryIdMeta = const VerificationMeta(
    'categoryId',
  );
  late final GeneratedColumn<String> categoryId = GeneratedColumn<String>(
    'category_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints:
        'REFERENCES transaction_categories(id) ON DELETE RESTRICT',
  );
  static const VerificationMeta _occurredAtMeta = const VerificationMeta(
    'occurredAt',
  );
  late final GeneratedColumn<int> occurredAt = GeneratedColumn<int>(
    'occurred_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (occurred_at >= 0)',
  );
  static const VerificationMeta _utcOffsetMinutesMeta = const VerificationMeta(
    'utcOffsetMinutes',
  );
  late final GeneratedColumn<int> utcOffsetMinutes = GeneratedColumn<int>(
    'utc_offset_minutes',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints:
        'NOT NULL CHECK (utc_offset_minutes BETWEEN -840 AND 840)',
  );
  static const VerificationMeta _noteMeta = const VerificationMeta('note');
  late final GeneratedColumn<String> note = GeneratedColumn<String>(
    'note',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT \'\' CHECK (length(note) <= 1000)',
    defaultValue: const CustomExpression('\'\''),
  );
  static const VerificationMeta _hideAmountMeta = const VerificationMeta(
    'hideAmount',
  );
  late final GeneratedColumn<int> hideAmount = GeneratedColumn<int>(
    'hide_amount',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 0 CHECK (hide_amount IN (0, 1))',
    defaultValue: const CustomExpression('0'),
  );
  static const VerificationMeta _scheduledOccurrenceIdMeta =
      const VerificationMeta('scheduledOccurrenceId');
  late final GeneratedColumn<String> scheduledOccurrenceId =
      GeneratedColumn<String>(
        'scheduled_occurrence_id',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        $customConstraints:
            'REFERENCES scheduled_occurrences(id) ON DELETE RESTRICT',
      );
  static const VerificationMeta _creationHashMeta = const VerificationMeta(
    'creationHash',
  );
  late final GeneratedColumn<String> creationHash = GeneratedColumn<String>(
    'creation_hash',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (length(creation_hash) = 64)',
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (created_at >= 0)',
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (updated_at >= created_at)',
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'CHECK (deleted_at IS NULL OR (deleted_at >= created_at AND updated_at >= deleted_at))',
  );
  static const VerificationMeta _revisionMeta = const VerificationMeta(
    'revision',
  );
  late final GeneratedColumn<int> revision = GeneratedColumn<int>(
    'revision',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 1 CHECK (revision >= 1)',
    defaultValue: const CustomExpression('1'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    kind,
    accountId,
    currencyCode,
    amountMinor,
    counterAccountId,
    counterCurrencyCode,
    counterAmountMinor,
    categoryId,
    occurredAt,
    utcOffsetMinutes,
    note,
    hideAmount,
    scheduledOccurrenceId,
    creationHash,
    createdAt,
    updatedAt,
    deletedAt,
    revision,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'transactions';
  @override
  VerificationContext validateIntegrity(
    Insertable<Transaction> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('account_id')) {
      context.handle(
        _accountIdMeta,
        accountId.isAcceptableOrUnknown(data['account_id']!, _accountIdMeta),
      );
    } else if (isInserting) {
      context.missing(_accountIdMeta);
    }
    if (data.containsKey('currency_code')) {
      context.handle(
        _currencyCodeMeta,
        currencyCode.isAcceptableOrUnknown(
          data['currency_code']!,
          _currencyCodeMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_currencyCodeMeta);
    }
    if (data.containsKey('amount_minor')) {
      context.handle(
        _amountMinorMeta,
        amountMinor.isAcceptableOrUnknown(
          data['amount_minor']!,
          _amountMinorMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_amountMinorMeta);
    }
    if (data.containsKey('counter_account_id')) {
      context.handle(
        _counterAccountIdMeta,
        counterAccountId.isAcceptableOrUnknown(
          data['counter_account_id']!,
          _counterAccountIdMeta,
        ),
      );
    }
    if (data.containsKey('counter_currency_code')) {
      context.handle(
        _counterCurrencyCodeMeta,
        counterCurrencyCode.isAcceptableOrUnknown(
          data['counter_currency_code']!,
          _counterCurrencyCodeMeta,
        ),
      );
    }
    if (data.containsKey('counter_amount_minor')) {
      context.handle(
        _counterAmountMinorMeta,
        counterAmountMinor.isAcceptableOrUnknown(
          data['counter_amount_minor']!,
          _counterAmountMinorMeta,
        ),
      );
    }
    if (data.containsKey('category_id')) {
      context.handle(
        _categoryIdMeta,
        categoryId.isAcceptableOrUnknown(data['category_id']!, _categoryIdMeta),
      );
    }
    if (data.containsKey('occurred_at')) {
      context.handle(
        _occurredAtMeta,
        occurredAt.isAcceptableOrUnknown(data['occurred_at']!, _occurredAtMeta),
      );
    } else if (isInserting) {
      context.missing(_occurredAtMeta);
    }
    if (data.containsKey('utc_offset_minutes')) {
      context.handle(
        _utcOffsetMinutesMeta,
        utcOffsetMinutes.isAcceptableOrUnknown(
          data['utc_offset_minutes']!,
          _utcOffsetMinutesMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_utcOffsetMinutesMeta);
    }
    if (data.containsKey('note')) {
      context.handle(
        _noteMeta,
        note.isAcceptableOrUnknown(data['note']!, _noteMeta),
      );
    }
    if (data.containsKey('hide_amount')) {
      context.handle(
        _hideAmountMeta,
        hideAmount.isAcceptableOrUnknown(data['hide_amount']!, _hideAmountMeta),
      );
    }
    if (data.containsKey('scheduled_occurrence_id')) {
      context.handle(
        _scheduledOccurrenceIdMeta,
        scheduledOccurrenceId.isAcceptableOrUnknown(
          data['scheduled_occurrence_id']!,
          _scheduledOccurrenceIdMeta,
        ),
      );
    }
    if (data.containsKey('creation_hash')) {
      context.handle(
        _creationHashMeta,
        creationHash.isAcceptableOrUnknown(
          data['creation_hash']!,
          _creationHashMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_creationHashMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('revision')) {
      context.handle(
        _revisionMeta,
        revision.isAcceptableOrUnknown(data['revision']!, _revisionMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Transaction map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Transaction(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      accountId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}account_id'],
      )!,
      currencyCode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}currency_code'],
      )!,
      amountMinor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}amount_minor'],
      )!,
      counterAccountId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}counter_account_id'],
      ),
      counterCurrencyCode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}counter_currency_code'],
      ),
      counterAmountMinor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}counter_amount_minor'],
      ),
      categoryId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}category_id'],
      ),
      occurredAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}occurred_at'],
      )!,
      utcOffsetMinutes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}utc_offset_minutes'],
      )!,
      note: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}note'],
      )!,
      hideAmount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}hide_amount'],
      )!,
      scheduledOccurrenceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}scheduled_occurrence_id'],
      ),
      creationHash: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}creation_hash'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      revision: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}revision'],
      )!,
    );
  }

  @override
  Transactions createAlias(String alias) {
    return Transactions(attachedDatabase, alias);
  }

  @override
  bool get isStrict => true;
  @override
  List<String> get customConstraints => const [
    'FOREIGN KEY (account_id, currency_code) REFERENCES accounts(id, currency_code) ON DELETE RESTRICT',
    'FOREIGN KEY (counter_account_id, counter_currency_code) REFERENCES accounts(id, currency_code) ON DELETE RESTRICT',
    'CHECK ((kind = \'opening\' AND category_id IS NULL AND scheduled_occurrence_id IS NULL) OR (kind IN (\'income\', \'expense\', \'transfer\') AND category_id IS NOT NULL))',
    'CHECK ((kind IN (\'opening\', \'income\', \'expense\') AND counter_account_id IS NULL AND counter_currency_code IS NULL AND counter_amount_minor IS NULL) OR (kind = \'transfer\' AND amount_minor >= 0 AND counter_account_id IS NOT NULL AND counter_account_id <> account_id AND counter_currency_code IS NOT NULL AND counter_amount_minor IS NOT NULL AND counter_amount_minor BETWEEN 0 AND 999999999999999 AND (currency_code <> counter_currency_code OR amount_minor = counter_amount_minor)))',
  ];
  @override
  bool get dontWriteConstraints => true;
}

class Transaction extends DataClass implements Insertable<Transaction> {
  final String id;
  final String kind;
  final String accountId;
  final String currencyCode;
  final int amountMinor;
  final String? counterAccountId;
  final String? counterCurrencyCode;
  final int? counterAmountMinor;
  final String? categoryId;
  final int occurredAt;
  final int utcOffsetMinutes;
  final String note;
  final int hideAmount;
  final String? scheduledOccurrenceId;
  final String creationHash;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;
  final int revision;
  const Transaction({
    required this.id,
    required this.kind,
    required this.accountId,
    required this.currencyCode,
    required this.amountMinor,
    this.counterAccountId,
    this.counterCurrencyCode,
    this.counterAmountMinor,
    this.categoryId,
    required this.occurredAt,
    required this.utcOffsetMinutes,
    required this.note,
    required this.hideAmount,
    this.scheduledOccurrenceId,
    required this.creationHash,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    required this.revision,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['kind'] = Variable<String>(kind);
    map['account_id'] = Variable<String>(accountId);
    map['currency_code'] = Variable<String>(currencyCode);
    map['amount_minor'] = Variable<int>(amountMinor);
    if (!nullToAbsent || counterAccountId != null) {
      map['counter_account_id'] = Variable<String>(counterAccountId);
    }
    if (!nullToAbsent || counterCurrencyCode != null) {
      map['counter_currency_code'] = Variable<String>(counterCurrencyCode);
    }
    if (!nullToAbsent || counterAmountMinor != null) {
      map['counter_amount_minor'] = Variable<int>(counterAmountMinor);
    }
    if (!nullToAbsent || categoryId != null) {
      map['category_id'] = Variable<String>(categoryId);
    }
    map['occurred_at'] = Variable<int>(occurredAt);
    map['utc_offset_minutes'] = Variable<int>(utcOffsetMinutes);
    map['note'] = Variable<String>(note);
    map['hide_amount'] = Variable<int>(hideAmount);
    if (!nullToAbsent || scheduledOccurrenceId != null) {
      map['scheduled_occurrence_id'] = Variable<String>(scheduledOccurrenceId);
    }
    map['creation_hash'] = Variable<String>(creationHash);
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['revision'] = Variable<int>(revision);
    return map;
  }

  TransactionsCompanion toCompanion(bool nullToAbsent) {
    return TransactionsCompanion(
      id: Value(id),
      kind: Value(kind),
      accountId: Value(accountId),
      currencyCode: Value(currencyCode),
      amountMinor: Value(amountMinor),
      counterAccountId: counterAccountId == null && nullToAbsent
          ? const Value.absent()
          : Value(counterAccountId),
      counterCurrencyCode: counterCurrencyCode == null && nullToAbsent
          ? const Value.absent()
          : Value(counterCurrencyCode),
      counterAmountMinor: counterAmountMinor == null && nullToAbsent
          ? const Value.absent()
          : Value(counterAmountMinor),
      categoryId: categoryId == null && nullToAbsent
          ? const Value.absent()
          : Value(categoryId),
      occurredAt: Value(occurredAt),
      utcOffsetMinutes: Value(utcOffsetMinutes),
      note: Value(note),
      hideAmount: Value(hideAmount),
      scheduledOccurrenceId: scheduledOccurrenceId == null && nullToAbsent
          ? const Value.absent()
          : Value(scheduledOccurrenceId),
      creationHash: Value(creationHash),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      revision: Value(revision),
    );
  }

  factory Transaction.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Transaction(
      id: serializer.fromJson<String>(json['id']),
      kind: serializer.fromJson<String>(json['kind']),
      accountId: serializer.fromJson<String>(json['account_id']),
      currencyCode: serializer.fromJson<String>(json['currency_code']),
      amountMinor: serializer.fromJson<int>(json['amount_minor']),
      counterAccountId: serializer.fromJson<String?>(
        json['counter_account_id'],
      ),
      counterCurrencyCode: serializer.fromJson<String?>(
        json['counter_currency_code'],
      ),
      counterAmountMinor: serializer.fromJson<int?>(
        json['counter_amount_minor'],
      ),
      categoryId: serializer.fromJson<String?>(json['category_id']),
      occurredAt: serializer.fromJson<int>(json['occurred_at']),
      utcOffsetMinutes: serializer.fromJson<int>(json['utc_offset_minutes']),
      note: serializer.fromJson<String>(json['note']),
      hideAmount: serializer.fromJson<int>(json['hide_amount']),
      scheduledOccurrenceId: serializer.fromJson<String?>(
        json['scheduled_occurrence_id'],
      ),
      creationHash: serializer.fromJson<String>(json['creation_hash']),
      createdAt: serializer.fromJson<int>(json['created_at']),
      updatedAt: serializer.fromJson<int>(json['updated_at']),
      deletedAt: serializer.fromJson<int?>(json['deleted_at']),
      revision: serializer.fromJson<int>(json['revision']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'kind': serializer.toJson<String>(kind),
      'account_id': serializer.toJson<String>(accountId),
      'currency_code': serializer.toJson<String>(currencyCode),
      'amount_minor': serializer.toJson<int>(amountMinor),
      'counter_account_id': serializer.toJson<String?>(counterAccountId),
      'counter_currency_code': serializer.toJson<String?>(counterCurrencyCode),
      'counter_amount_minor': serializer.toJson<int?>(counterAmountMinor),
      'category_id': serializer.toJson<String?>(categoryId),
      'occurred_at': serializer.toJson<int>(occurredAt),
      'utc_offset_minutes': serializer.toJson<int>(utcOffsetMinutes),
      'note': serializer.toJson<String>(note),
      'hide_amount': serializer.toJson<int>(hideAmount),
      'scheduled_occurrence_id': serializer.toJson<String?>(
        scheduledOccurrenceId,
      ),
      'creation_hash': serializer.toJson<String>(creationHash),
      'created_at': serializer.toJson<int>(createdAt),
      'updated_at': serializer.toJson<int>(updatedAt),
      'deleted_at': serializer.toJson<int?>(deletedAt),
      'revision': serializer.toJson<int>(revision),
    };
  }

  Transaction copyWith({
    String? id,
    String? kind,
    String? accountId,
    String? currencyCode,
    int? amountMinor,
    Value<String?> counterAccountId = const Value.absent(),
    Value<String?> counterCurrencyCode = const Value.absent(),
    Value<int?> counterAmountMinor = const Value.absent(),
    Value<String?> categoryId = const Value.absent(),
    int? occurredAt,
    int? utcOffsetMinutes,
    String? note,
    int? hideAmount,
    Value<String?> scheduledOccurrenceId = const Value.absent(),
    String? creationHash,
    int? createdAt,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    int? revision,
  }) => Transaction(
    id: id ?? this.id,
    kind: kind ?? this.kind,
    accountId: accountId ?? this.accountId,
    currencyCode: currencyCode ?? this.currencyCode,
    amountMinor: amountMinor ?? this.amountMinor,
    counterAccountId: counterAccountId.present
        ? counterAccountId.value
        : this.counterAccountId,
    counterCurrencyCode: counterCurrencyCode.present
        ? counterCurrencyCode.value
        : this.counterCurrencyCode,
    counterAmountMinor: counterAmountMinor.present
        ? counterAmountMinor.value
        : this.counterAmountMinor,
    categoryId: categoryId.present ? categoryId.value : this.categoryId,
    occurredAt: occurredAt ?? this.occurredAt,
    utcOffsetMinutes: utcOffsetMinutes ?? this.utcOffsetMinutes,
    note: note ?? this.note,
    hideAmount: hideAmount ?? this.hideAmount,
    scheduledOccurrenceId: scheduledOccurrenceId.present
        ? scheduledOccurrenceId.value
        : this.scheduledOccurrenceId,
    creationHash: creationHash ?? this.creationHash,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    revision: revision ?? this.revision,
  );
  Transaction copyWithCompanion(TransactionsCompanion data) {
    return Transaction(
      id: data.id.present ? data.id.value : this.id,
      kind: data.kind.present ? data.kind.value : this.kind,
      accountId: data.accountId.present ? data.accountId.value : this.accountId,
      currencyCode: data.currencyCode.present
          ? data.currencyCode.value
          : this.currencyCode,
      amountMinor: data.amountMinor.present
          ? data.amountMinor.value
          : this.amountMinor,
      counterAccountId: data.counterAccountId.present
          ? data.counterAccountId.value
          : this.counterAccountId,
      counterCurrencyCode: data.counterCurrencyCode.present
          ? data.counterCurrencyCode.value
          : this.counterCurrencyCode,
      counterAmountMinor: data.counterAmountMinor.present
          ? data.counterAmountMinor.value
          : this.counterAmountMinor,
      categoryId: data.categoryId.present
          ? data.categoryId.value
          : this.categoryId,
      occurredAt: data.occurredAt.present
          ? data.occurredAt.value
          : this.occurredAt,
      utcOffsetMinutes: data.utcOffsetMinutes.present
          ? data.utcOffsetMinutes.value
          : this.utcOffsetMinutes,
      note: data.note.present ? data.note.value : this.note,
      hideAmount: data.hideAmount.present
          ? data.hideAmount.value
          : this.hideAmount,
      scheduledOccurrenceId: data.scheduledOccurrenceId.present
          ? data.scheduledOccurrenceId.value
          : this.scheduledOccurrenceId,
      creationHash: data.creationHash.present
          ? data.creationHash.value
          : this.creationHash,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      revision: data.revision.present ? data.revision.value : this.revision,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Transaction(')
          ..write('id: $id, ')
          ..write('kind: $kind, ')
          ..write('accountId: $accountId, ')
          ..write('currencyCode: $currencyCode, ')
          ..write('amountMinor: $amountMinor, ')
          ..write('counterAccountId: $counterAccountId, ')
          ..write('counterCurrencyCode: $counterCurrencyCode, ')
          ..write('counterAmountMinor: $counterAmountMinor, ')
          ..write('categoryId: $categoryId, ')
          ..write('occurredAt: $occurredAt, ')
          ..write('utcOffsetMinutes: $utcOffsetMinutes, ')
          ..write('note: $note, ')
          ..write('hideAmount: $hideAmount, ')
          ..write('scheduledOccurrenceId: $scheduledOccurrenceId, ')
          ..write('creationHash: $creationHash, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('revision: $revision')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    kind,
    accountId,
    currencyCode,
    amountMinor,
    counterAccountId,
    counterCurrencyCode,
    counterAmountMinor,
    categoryId,
    occurredAt,
    utcOffsetMinutes,
    note,
    hideAmount,
    scheduledOccurrenceId,
    creationHash,
    createdAt,
    updatedAt,
    deletedAt,
    revision,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Transaction &&
          other.id == this.id &&
          other.kind == this.kind &&
          other.accountId == this.accountId &&
          other.currencyCode == this.currencyCode &&
          other.amountMinor == this.amountMinor &&
          other.counterAccountId == this.counterAccountId &&
          other.counterCurrencyCode == this.counterCurrencyCode &&
          other.counterAmountMinor == this.counterAmountMinor &&
          other.categoryId == this.categoryId &&
          other.occurredAt == this.occurredAt &&
          other.utcOffsetMinutes == this.utcOffsetMinutes &&
          other.note == this.note &&
          other.hideAmount == this.hideAmount &&
          other.scheduledOccurrenceId == this.scheduledOccurrenceId &&
          other.creationHash == this.creationHash &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.revision == this.revision);
}

class TransactionsCompanion extends UpdateCompanion<Transaction> {
  final Value<String> id;
  final Value<String> kind;
  final Value<String> accountId;
  final Value<String> currencyCode;
  final Value<int> amountMinor;
  final Value<String?> counterAccountId;
  final Value<String?> counterCurrencyCode;
  final Value<int?> counterAmountMinor;
  final Value<String?> categoryId;
  final Value<int> occurredAt;
  final Value<int> utcOffsetMinutes;
  final Value<String> note;
  final Value<int> hideAmount;
  final Value<String?> scheduledOccurrenceId;
  final Value<String> creationHash;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<int> revision;
  final Value<int> rowid;
  const TransactionsCompanion({
    this.id = const Value.absent(),
    this.kind = const Value.absent(),
    this.accountId = const Value.absent(),
    this.currencyCode = const Value.absent(),
    this.amountMinor = const Value.absent(),
    this.counterAccountId = const Value.absent(),
    this.counterCurrencyCode = const Value.absent(),
    this.counterAmountMinor = const Value.absent(),
    this.categoryId = const Value.absent(),
    this.occurredAt = const Value.absent(),
    this.utcOffsetMinutes = const Value.absent(),
    this.note = const Value.absent(),
    this.hideAmount = const Value.absent(),
    this.scheduledOccurrenceId = const Value.absent(),
    this.creationHash = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.revision = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TransactionsCompanion.insert({
    required String id,
    required String kind,
    required String accountId,
    required String currencyCode,
    required int amountMinor,
    this.counterAccountId = const Value.absent(),
    this.counterCurrencyCode = const Value.absent(),
    this.counterAmountMinor = const Value.absent(),
    this.categoryId = const Value.absent(),
    required int occurredAt,
    required int utcOffsetMinutes,
    this.note = const Value.absent(),
    this.hideAmount = const Value.absent(),
    this.scheduledOccurrenceId = const Value.absent(),
    required String creationHash,
    required int createdAt,
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    this.revision = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       kind = Value(kind),
       accountId = Value(accountId),
       currencyCode = Value(currencyCode),
       amountMinor = Value(amountMinor),
       occurredAt = Value(occurredAt),
       utcOffsetMinutes = Value(utcOffsetMinutes),
       creationHash = Value(creationHash),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<Transaction> custom({
    Expression<String>? id,
    Expression<String>? kind,
    Expression<String>? accountId,
    Expression<String>? currencyCode,
    Expression<int>? amountMinor,
    Expression<String>? counterAccountId,
    Expression<String>? counterCurrencyCode,
    Expression<int>? counterAmountMinor,
    Expression<String>? categoryId,
    Expression<int>? occurredAt,
    Expression<int>? utcOffsetMinutes,
    Expression<String>? note,
    Expression<int>? hideAmount,
    Expression<String>? scheduledOccurrenceId,
    Expression<String>? creationHash,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<int>? revision,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (kind != null) 'kind': kind,
      if (accountId != null) 'account_id': accountId,
      if (currencyCode != null) 'currency_code': currencyCode,
      if (amountMinor != null) 'amount_minor': amountMinor,
      if (counterAccountId != null) 'counter_account_id': counterAccountId,
      if (counterCurrencyCode != null)
        'counter_currency_code': counterCurrencyCode,
      if (counterAmountMinor != null)
        'counter_amount_minor': counterAmountMinor,
      if (categoryId != null) 'category_id': categoryId,
      if (occurredAt != null) 'occurred_at': occurredAt,
      if (utcOffsetMinutes != null) 'utc_offset_minutes': utcOffsetMinutes,
      if (note != null) 'note': note,
      if (hideAmount != null) 'hide_amount': hideAmount,
      if (scheduledOccurrenceId != null)
        'scheduled_occurrence_id': scheduledOccurrenceId,
      if (creationHash != null) 'creation_hash': creationHash,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (revision != null) 'revision': revision,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TransactionsCompanion copyWith({
    Value<String>? id,
    Value<String>? kind,
    Value<String>? accountId,
    Value<String>? currencyCode,
    Value<int>? amountMinor,
    Value<String?>? counterAccountId,
    Value<String?>? counterCurrencyCode,
    Value<int?>? counterAmountMinor,
    Value<String?>? categoryId,
    Value<int>? occurredAt,
    Value<int>? utcOffsetMinutes,
    Value<String>? note,
    Value<int>? hideAmount,
    Value<String?>? scheduledOccurrenceId,
    Value<String>? creationHash,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<int>? revision,
    Value<int>? rowid,
  }) {
    return TransactionsCompanion(
      id: id ?? this.id,
      kind: kind ?? this.kind,
      accountId: accountId ?? this.accountId,
      currencyCode: currencyCode ?? this.currencyCode,
      amountMinor: amountMinor ?? this.amountMinor,
      counterAccountId: counterAccountId ?? this.counterAccountId,
      counterCurrencyCode: counterCurrencyCode ?? this.counterCurrencyCode,
      counterAmountMinor: counterAmountMinor ?? this.counterAmountMinor,
      categoryId: categoryId ?? this.categoryId,
      occurredAt: occurredAt ?? this.occurredAt,
      utcOffsetMinutes: utcOffsetMinutes ?? this.utcOffsetMinutes,
      note: note ?? this.note,
      hideAmount: hideAmount ?? this.hideAmount,
      scheduledOccurrenceId:
          scheduledOccurrenceId ?? this.scheduledOccurrenceId,
      creationHash: creationHash ?? this.creationHash,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      revision: revision ?? this.revision,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (accountId.present) {
      map['account_id'] = Variable<String>(accountId.value);
    }
    if (currencyCode.present) {
      map['currency_code'] = Variable<String>(currencyCode.value);
    }
    if (amountMinor.present) {
      map['amount_minor'] = Variable<int>(amountMinor.value);
    }
    if (counterAccountId.present) {
      map['counter_account_id'] = Variable<String>(counterAccountId.value);
    }
    if (counterCurrencyCode.present) {
      map['counter_currency_code'] = Variable<String>(
        counterCurrencyCode.value,
      );
    }
    if (counterAmountMinor.present) {
      map['counter_amount_minor'] = Variable<int>(counterAmountMinor.value);
    }
    if (categoryId.present) {
      map['category_id'] = Variable<String>(categoryId.value);
    }
    if (occurredAt.present) {
      map['occurred_at'] = Variable<int>(occurredAt.value);
    }
    if (utcOffsetMinutes.present) {
      map['utc_offset_minutes'] = Variable<int>(utcOffsetMinutes.value);
    }
    if (note.present) {
      map['note'] = Variable<String>(note.value);
    }
    if (hideAmount.present) {
      map['hide_amount'] = Variable<int>(hideAmount.value);
    }
    if (scheduledOccurrenceId.present) {
      map['scheduled_occurrence_id'] = Variable<String>(
        scheduledOccurrenceId.value,
      );
    }
    if (creationHash.present) {
      map['creation_hash'] = Variable<String>(creationHash.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (revision.present) {
      map['revision'] = Variable<int>(revision.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TransactionsCompanion(')
          ..write('id: $id, ')
          ..write('kind: $kind, ')
          ..write('accountId: $accountId, ')
          ..write('currencyCode: $currencyCode, ')
          ..write('amountMinor: $amountMinor, ')
          ..write('counterAccountId: $counterAccountId, ')
          ..write('counterCurrencyCode: $counterCurrencyCode, ')
          ..write('counterAmountMinor: $counterAmountMinor, ')
          ..write('categoryId: $categoryId, ')
          ..write('occurredAt: $occurredAt, ')
          ..write('utcOffsetMinutes: $utcOffsetMinutes, ')
          ..write('note: $note, ')
          ..write('hideAmount: $hideAmount, ')
          ..write('scheduledOccurrenceId: $scheduledOccurrenceId, ')
          ..write('creationHash: $creationHash, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('revision: $revision, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class TransactionTags extends Table
    with TableInfo<TransactionTags, TransactionTag> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  TransactionTags(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL PRIMARY KEY CHECK (length(id) = 36 AND substr(id, 15, 1) = \'7\' AND substr(id, 20, 1) IN (\'8\', \'9\', \'a\', \'b\'))',
  );
  static const VerificationMeta _transactionIdMeta = const VerificationMeta(
    'transactionId',
  );
  late final GeneratedColumn<String> transactionId = GeneratedColumn<String>(
    'transaction_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints:
        'NOT NULL REFERENCES transactions(id) ON DELETE RESTRICT',
  );
  static const VerificationMeta _tagIdMeta = const VerificationMeta('tagId');
  late final GeneratedColumn<String> tagId = GeneratedColumn<String>(
    'tag_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL REFERENCES tags(id) ON DELETE RESTRICT',
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (created_at >= 0)',
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (updated_at >= created_at)',
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'CHECK (deleted_at IS NULL OR (deleted_at >= created_at AND updated_at >= deleted_at))',
  );
  static const VerificationMeta _revisionMeta = const VerificationMeta(
    'revision',
  );
  late final GeneratedColumn<int> revision = GeneratedColumn<int>(
    'revision',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 1 CHECK (revision >= 1)',
    defaultValue: const CustomExpression('1'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    transactionId,
    tagId,
    createdAt,
    updatedAt,
    deletedAt,
    revision,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'transaction_tags';
  @override
  VerificationContext validateIntegrity(
    Insertable<TransactionTag> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('transaction_id')) {
      context.handle(
        _transactionIdMeta,
        transactionId.isAcceptableOrUnknown(
          data['transaction_id']!,
          _transactionIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_transactionIdMeta);
    }
    if (data.containsKey('tag_id')) {
      context.handle(
        _tagIdMeta,
        tagId.isAcceptableOrUnknown(data['tag_id']!, _tagIdMeta),
      );
    } else if (isInserting) {
      context.missing(_tagIdMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('revision')) {
      context.handle(
        _revisionMeta,
        revision.isAcceptableOrUnknown(data['revision']!, _revisionMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  TransactionTag map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TransactionTag(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      transactionId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}transaction_id'],
      )!,
      tagId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tag_id'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      revision: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}revision'],
      )!,
    );
  }

  @override
  TransactionTags createAlias(String alias) {
    return TransactionTags(attachedDatabase, alias);
  }

  @override
  bool get isStrict => true;
  @override
  bool get dontWriteConstraints => true;
}

class TransactionTag extends DataClass implements Insertable<TransactionTag> {
  final String id;
  final String transactionId;
  final String tagId;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;
  final int revision;
  const TransactionTag({
    required this.id,
    required this.transactionId,
    required this.tagId,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    required this.revision,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['transaction_id'] = Variable<String>(transactionId);
    map['tag_id'] = Variable<String>(tagId);
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['revision'] = Variable<int>(revision);
    return map;
  }

  TransactionTagsCompanion toCompanion(bool nullToAbsent) {
    return TransactionTagsCompanion(
      id: Value(id),
      transactionId: Value(transactionId),
      tagId: Value(tagId),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      revision: Value(revision),
    );
  }

  factory TransactionTag.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TransactionTag(
      id: serializer.fromJson<String>(json['id']),
      transactionId: serializer.fromJson<String>(json['transaction_id']),
      tagId: serializer.fromJson<String>(json['tag_id']),
      createdAt: serializer.fromJson<int>(json['created_at']),
      updatedAt: serializer.fromJson<int>(json['updated_at']),
      deletedAt: serializer.fromJson<int?>(json['deleted_at']),
      revision: serializer.fromJson<int>(json['revision']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'transaction_id': serializer.toJson<String>(transactionId),
      'tag_id': serializer.toJson<String>(tagId),
      'created_at': serializer.toJson<int>(createdAt),
      'updated_at': serializer.toJson<int>(updatedAt),
      'deleted_at': serializer.toJson<int?>(deletedAt),
      'revision': serializer.toJson<int>(revision),
    };
  }

  TransactionTag copyWith({
    String? id,
    String? transactionId,
    String? tagId,
    int? createdAt,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    int? revision,
  }) => TransactionTag(
    id: id ?? this.id,
    transactionId: transactionId ?? this.transactionId,
    tagId: tagId ?? this.tagId,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    revision: revision ?? this.revision,
  );
  TransactionTag copyWithCompanion(TransactionTagsCompanion data) {
    return TransactionTag(
      id: data.id.present ? data.id.value : this.id,
      transactionId: data.transactionId.present
          ? data.transactionId.value
          : this.transactionId,
      tagId: data.tagId.present ? data.tagId.value : this.tagId,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      revision: data.revision.present ? data.revision.value : this.revision,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TransactionTag(')
          ..write('id: $id, ')
          ..write('transactionId: $transactionId, ')
          ..write('tagId: $tagId, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('revision: $revision')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    transactionId,
    tagId,
    createdAt,
    updatedAt,
    deletedAt,
    revision,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TransactionTag &&
          other.id == this.id &&
          other.transactionId == this.transactionId &&
          other.tagId == this.tagId &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.revision == this.revision);
}

class TransactionTagsCompanion extends UpdateCompanion<TransactionTag> {
  final Value<String> id;
  final Value<String> transactionId;
  final Value<String> tagId;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<int> revision;
  final Value<int> rowid;
  const TransactionTagsCompanion({
    this.id = const Value.absent(),
    this.transactionId = const Value.absent(),
    this.tagId = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.revision = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TransactionTagsCompanion.insert({
    required String id,
    required String transactionId,
    required String tagId,
    required int createdAt,
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    this.revision = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       transactionId = Value(transactionId),
       tagId = Value(tagId),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<TransactionTag> custom({
    Expression<String>? id,
    Expression<String>? transactionId,
    Expression<String>? tagId,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<int>? revision,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (transactionId != null) 'transaction_id': transactionId,
      if (tagId != null) 'tag_id': tagId,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (revision != null) 'revision': revision,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TransactionTagsCompanion copyWith({
    Value<String>? id,
    Value<String>? transactionId,
    Value<String>? tagId,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<int>? revision,
    Value<int>? rowid,
  }) {
    return TransactionTagsCompanion(
      id: id ?? this.id,
      transactionId: transactionId ?? this.transactionId,
      tagId: tagId ?? this.tagId,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      revision: revision ?? this.revision,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (transactionId.present) {
      map['transaction_id'] = Variable<String>(transactionId.value);
    }
    if (tagId.present) {
      map['tag_id'] = Variable<String>(tagId.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (revision.present) {
      map['revision'] = Variable<int>(revision.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TransactionTagsCompanion(')
          ..write('id: $id, ')
          ..write('transactionId: $transactionId, ')
          ..write('tagId: $tagId, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('revision: $revision, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class TemplateTags extends Table with TableInfo<TemplateTags, TemplateTag> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  TemplateTags(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL PRIMARY KEY CHECK (length(id) = 36 AND substr(id, 15, 1) = \'7\' AND substr(id, 20, 1) IN (\'8\', \'9\', \'a\', \'b\'))',
  );
  static const VerificationMeta _templateIdMeta = const VerificationMeta(
    'templateId',
  );
  late final GeneratedColumn<String> templateId = GeneratedColumn<String>(
    'template_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL REFERENCES templates(id) ON DELETE RESTRICT',
  );
  static const VerificationMeta _tagIdMeta = const VerificationMeta('tagId');
  late final GeneratedColumn<String> tagId = GeneratedColumn<String>(
    'tag_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL REFERENCES tags(id) ON DELETE RESTRICT',
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (created_at >= 0)',
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (updated_at >= created_at)',
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'CHECK (deleted_at IS NULL OR (deleted_at >= created_at AND updated_at >= deleted_at))',
  );
  static const VerificationMeta _revisionMeta = const VerificationMeta(
    'revision',
  );
  late final GeneratedColumn<int> revision = GeneratedColumn<int>(
    'revision',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 1 CHECK (revision >= 1)',
    defaultValue: const CustomExpression('1'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    templateId,
    tagId,
    createdAt,
    updatedAt,
    deletedAt,
    revision,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'template_tags';
  @override
  VerificationContext validateIntegrity(
    Insertable<TemplateTag> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('template_id')) {
      context.handle(
        _templateIdMeta,
        templateId.isAcceptableOrUnknown(data['template_id']!, _templateIdMeta),
      );
    } else if (isInserting) {
      context.missing(_templateIdMeta);
    }
    if (data.containsKey('tag_id')) {
      context.handle(
        _tagIdMeta,
        tagId.isAcceptableOrUnknown(data['tag_id']!, _tagIdMeta),
      );
    } else if (isInserting) {
      context.missing(_tagIdMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('revision')) {
      context.handle(
        _revisionMeta,
        revision.isAcceptableOrUnknown(data['revision']!, _revisionMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  TemplateTag map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TemplateTag(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      templateId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}template_id'],
      )!,
      tagId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tag_id'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      revision: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}revision'],
      )!,
    );
  }

  @override
  TemplateTags createAlias(String alias) {
    return TemplateTags(attachedDatabase, alias);
  }

  @override
  bool get isStrict => true;
  @override
  bool get dontWriteConstraints => true;
}

class TemplateTag extends DataClass implements Insertable<TemplateTag> {
  final String id;
  final String templateId;
  final String tagId;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;
  final int revision;
  const TemplateTag({
    required this.id,
    required this.templateId,
    required this.tagId,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    required this.revision,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['template_id'] = Variable<String>(templateId);
    map['tag_id'] = Variable<String>(tagId);
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['revision'] = Variable<int>(revision);
    return map;
  }

  TemplateTagsCompanion toCompanion(bool nullToAbsent) {
    return TemplateTagsCompanion(
      id: Value(id),
      templateId: Value(templateId),
      tagId: Value(tagId),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      revision: Value(revision),
    );
  }

  factory TemplateTag.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TemplateTag(
      id: serializer.fromJson<String>(json['id']),
      templateId: serializer.fromJson<String>(json['template_id']),
      tagId: serializer.fromJson<String>(json['tag_id']),
      createdAt: serializer.fromJson<int>(json['created_at']),
      updatedAt: serializer.fromJson<int>(json['updated_at']),
      deletedAt: serializer.fromJson<int?>(json['deleted_at']),
      revision: serializer.fromJson<int>(json['revision']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'template_id': serializer.toJson<String>(templateId),
      'tag_id': serializer.toJson<String>(tagId),
      'created_at': serializer.toJson<int>(createdAt),
      'updated_at': serializer.toJson<int>(updatedAt),
      'deleted_at': serializer.toJson<int?>(deletedAt),
      'revision': serializer.toJson<int>(revision),
    };
  }

  TemplateTag copyWith({
    String? id,
    String? templateId,
    String? tagId,
    int? createdAt,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    int? revision,
  }) => TemplateTag(
    id: id ?? this.id,
    templateId: templateId ?? this.templateId,
    tagId: tagId ?? this.tagId,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    revision: revision ?? this.revision,
  );
  TemplateTag copyWithCompanion(TemplateTagsCompanion data) {
    return TemplateTag(
      id: data.id.present ? data.id.value : this.id,
      templateId: data.templateId.present
          ? data.templateId.value
          : this.templateId,
      tagId: data.tagId.present ? data.tagId.value : this.tagId,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      revision: data.revision.present ? data.revision.value : this.revision,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TemplateTag(')
          ..write('id: $id, ')
          ..write('templateId: $templateId, ')
          ..write('tagId: $tagId, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('revision: $revision')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    templateId,
    tagId,
    createdAt,
    updatedAt,
    deletedAt,
    revision,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TemplateTag &&
          other.id == this.id &&
          other.templateId == this.templateId &&
          other.tagId == this.tagId &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.revision == this.revision);
}

class TemplateTagsCompanion extends UpdateCompanion<TemplateTag> {
  final Value<String> id;
  final Value<String> templateId;
  final Value<String> tagId;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<int> revision;
  final Value<int> rowid;
  const TemplateTagsCompanion({
    this.id = const Value.absent(),
    this.templateId = const Value.absent(),
    this.tagId = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.revision = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TemplateTagsCompanion.insert({
    required String id,
    required String templateId,
    required String tagId,
    required int createdAt,
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    this.revision = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       templateId = Value(templateId),
       tagId = Value(tagId),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<TemplateTag> custom({
    Expression<String>? id,
    Expression<String>? templateId,
    Expression<String>? tagId,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<int>? revision,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (templateId != null) 'template_id': templateId,
      if (tagId != null) 'tag_id': tagId,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (revision != null) 'revision': revision,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TemplateTagsCompanion copyWith({
    Value<String>? id,
    Value<String>? templateId,
    Value<String>? tagId,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<int>? revision,
    Value<int>? rowid,
  }) {
    return TemplateTagsCompanion(
      id: id ?? this.id,
      templateId: templateId ?? this.templateId,
      tagId: tagId ?? this.tagId,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      revision: revision ?? this.revision,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (templateId.present) {
      map['template_id'] = Variable<String>(templateId.value);
    }
    if (tagId.present) {
      map['tag_id'] = Variable<String>(tagId.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (revision.present) {
      map['revision'] = Variable<int>(revision.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TemplateTagsCompanion(')
          ..write('id: $id, ')
          ..write('templateId: $templateId, ')
          ..write('tagId: $tagId, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('revision: $revision, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class AccountBalanceProjections extends Table
    with TableInfo<AccountBalanceProjections, AccountBalanceProjection> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  AccountBalanceProjections(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _accountIdMeta = const VerificationMeta(
    'accountId',
  );
  late final GeneratedColumn<String> accountId = GeneratedColumn<String>(
    'account_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    $customConstraints:
        'NOT NULL PRIMARY KEY REFERENCES accounts(id) ON DELETE RESTRICT',
  );
  static const VerificationMeta _balanceMinorMeta = const VerificationMeta(
    'balanceMinor',
  );
  late final GeneratedColumn<int> balanceMinor = GeneratedColumn<int>(
    'balance_minor',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    $customConstraints: 'NOT NULL DEFAULT 0',
    defaultValue: const CustomExpression('0'),
  );
  static const VerificationMeta _calculatedAtMeta = const VerificationMeta(
    'calculatedAt',
  );
  late final GeneratedColumn<int> calculatedAt = GeneratedColumn<int>(
    'calculated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    $customConstraints: 'NOT NULL CHECK (calculated_at >= 0)',
  );
  @override
  List<GeneratedColumn> get $columns => [accountId, balanceMinor, calculatedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'account_balance_projections';
  @override
  VerificationContext validateIntegrity(
    Insertable<AccountBalanceProjection> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('account_id')) {
      context.handle(
        _accountIdMeta,
        accountId.isAcceptableOrUnknown(data['account_id']!, _accountIdMeta),
      );
    } else if (isInserting) {
      context.missing(_accountIdMeta);
    }
    if (data.containsKey('balance_minor')) {
      context.handle(
        _balanceMinorMeta,
        balanceMinor.isAcceptableOrUnknown(
          data['balance_minor']!,
          _balanceMinorMeta,
        ),
      );
    }
    if (data.containsKey('calculated_at')) {
      context.handle(
        _calculatedAtMeta,
        calculatedAt.isAcceptableOrUnknown(
          data['calculated_at']!,
          _calculatedAtMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_calculatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {accountId};
  @override
  AccountBalanceProjection map(
    Map<String, dynamic> data, {
    String? tablePrefix,
  }) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AccountBalanceProjection(
      accountId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}account_id'],
      )!,
      balanceMinor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}balance_minor'],
      )!,
      calculatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}calculated_at'],
      )!,
    );
  }

  @override
  AccountBalanceProjections createAlias(String alias) {
    return AccountBalanceProjections(attachedDatabase, alias);
  }

  @override
  bool get isStrict => true;
  @override
  bool get dontWriteConstraints => true;
}

class AccountBalanceProjection extends DataClass
    implements Insertable<AccountBalanceProjection> {
  final String accountId;
  final int balanceMinor;
  final int calculatedAt;
  const AccountBalanceProjection({
    required this.accountId,
    required this.balanceMinor,
    required this.calculatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['account_id'] = Variable<String>(accountId);
    map['balance_minor'] = Variable<int>(balanceMinor);
    map['calculated_at'] = Variable<int>(calculatedAt);
    return map;
  }

  AccountBalanceProjectionsCompanion toCompanion(bool nullToAbsent) {
    return AccountBalanceProjectionsCompanion(
      accountId: Value(accountId),
      balanceMinor: Value(balanceMinor),
      calculatedAt: Value(calculatedAt),
    );
  }

  factory AccountBalanceProjection.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AccountBalanceProjection(
      accountId: serializer.fromJson<String>(json['account_id']),
      balanceMinor: serializer.fromJson<int>(json['balance_minor']),
      calculatedAt: serializer.fromJson<int>(json['calculated_at']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'account_id': serializer.toJson<String>(accountId),
      'balance_minor': serializer.toJson<int>(balanceMinor),
      'calculated_at': serializer.toJson<int>(calculatedAt),
    };
  }

  AccountBalanceProjection copyWith({
    String? accountId,
    int? balanceMinor,
    int? calculatedAt,
  }) => AccountBalanceProjection(
    accountId: accountId ?? this.accountId,
    balanceMinor: balanceMinor ?? this.balanceMinor,
    calculatedAt: calculatedAt ?? this.calculatedAt,
  );
  AccountBalanceProjection copyWithCompanion(
    AccountBalanceProjectionsCompanion data,
  ) {
    return AccountBalanceProjection(
      accountId: data.accountId.present ? data.accountId.value : this.accountId,
      balanceMinor: data.balanceMinor.present
          ? data.balanceMinor.value
          : this.balanceMinor,
      calculatedAt: data.calculatedAt.present
          ? data.calculatedAt.value
          : this.calculatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AccountBalanceProjection(')
          ..write('accountId: $accountId, ')
          ..write('balanceMinor: $balanceMinor, ')
          ..write('calculatedAt: $calculatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(accountId, balanceMinor, calculatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AccountBalanceProjection &&
          other.accountId == this.accountId &&
          other.balanceMinor == this.balanceMinor &&
          other.calculatedAt == this.calculatedAt);
}

class AccountBalanceProjectionsCompanion
    extends UpdateCompanion<AccountBalanceProjection> {
  final Value<String> accountId;
  final Value<int> balanceMinor;
  final Value<int> calculatedAt;
  final Value<int> rowid;
  const AccountBalanceProjectionsCompanion({
    this.accountId = const Value.absent(),
    this.balanceMinor = const Value.absent(),
    this.calculatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AccountBalanceProjectionsCompanion.insert({
    required String accountId,
    this.balanceMinor = const Value.absent(),
    required int calculatedAt,
    this.rowid = const Value.absent(),
  }) : accountId = Value(accountId),
       calculatedAt = Value(calculatedAt);
  static Insertable<AccountBalanceProjection> custom({
    Expression<String>? accountId,
    Expression<int>? balanceMinor,
    Expression<int>? calculatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (accountId != null) 'account_id': accountId,
      if (balanceMinor != null) 'balance_minor': balanceMinor,
      if (calculatedAt != null) 'calculated_at': calculatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AccountBalanceProjectionsCompanion copyWith({
    Value<String>? accountId,
    Value<int>? balanceMinor,
    Value<int>? calculatedAt,
    Value<int>? rowid,
  }) {
    return AccountBalanceProjectionsCompanion(
      accountId: accountId ?? this.accountId,
      balanceMinor: balanceMinor ?? this.balanceMinor,
      calculatedAt: calculatedAt ?? this.calculatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (accountId.present) {
      map['account_id'] = Variable<String>(accountId.value);
    }
    if (balanceMinor.present) {
      map['balance_minor'] = Variable<int>(balanceMinor.value);
    }
    if (calculatedAt.present) {
      map['calculated_at'] = Variable<int>(calculatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AccountBalanceProjectionsCompanion(')
          ..write('accountId: $accountId, ')
          ..write('balanceMinor: $balanceMinor, ')
          ..write('calculatedAt: $calculatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class AccountPosting extends DataClass {
  final String transactionId;
  final String? accountId;
  final String? currencyCode;
  final int occurredAt;
  final String kind;
  final int? deltaMinor;
  final String leg;
  const AccountPosting({
    required this.transactionId,
    this.accountId,
    this.currencyCode,
    required this.occurredAt,
    required this.kind,
    this.deltaMinor,
    required this.leg,
  });
  factory AccountPosting.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AccountPosting(
      transactionId: serializer.fromJson<String>(json['transaction_id']),
      accountId: serializer.fromJson<String?>(json['account_id']),
      currencyCode: serializer.fromJson<String?>(json['currency_code']),
      occurredAt: serializer.fromJson<int>(json['occurred_at']),
      kind: serializer.fromJson<String>(json['kind']),
      deltaMinor: serializer.fromJson<int?>(json['delta_minor']),
      leg: serializer.fromJson<String>(json['leg']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'transaction_id': serializer.toJson<String>(transactionId),
      'account_id': serializer.toJson<String?>(accountId),
      'currency_code': serializer.toJson<String?>(currencyCode),
      'occurred_at': serializer.toJson<int>(occurredAt),
      'kind': serializer.toJson<String>(kind),
      'delta_minor': serializer.toJson<int?>(deltaMinor),
      'leg': serializer.toJson<String>(leg),
    };
  }

  AccountPosting copyWith({
    String? transactionId,
    Value<String?> accountId = const Value.absent(),
    Value<String?> currencyCode = const Value.absent(),
    int? occurredAt,
    String? kind,
    Value<int?> deltaMinor = const Value.absent(),
    String? leg,
  }) => AccountPosting(
    transactionId: transactionId ?? this.transactionId,
    accountId: accountId.present ? accountId.value : this.accountId,
    currencyCode: currencyCode.present ? currencyCode.value : this.currencyCode,
    occurredAt: occurredAt ?? this.occurredAt,
    kind: kind ?? this.kind,
    deltaMinor: deltaMinor.present ? deltaMinor.value : this.deltaMinor,
    leg: leg ?? this.leg,
  );
  @override
  String toString() {
    return (StringBuffer('AccountPosting(')
          ..write('transactionId: $transactionId, ')
          ..write('accountId: $accountId, ')
          ..write('currencyCode: $currencyCode, ')
          ..write('occurredAt: $occurredAt, ')
          ..write('kind: $kind, ')
          ..write('deltaMinor: $deltaMinor, ')
          ..write('leg: $leg')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    transactionId,
    accountId,
    currencyCode,
    occurredAt,
    kind,
    deltaMinor,
    leg,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AccountPosting &&
          other.transactionId == this.transactionId &&
          other.accountId == this.accountId &&
          other.currencyCode == this.currencyCode &&
          other.occurredAt == this.occurredAt &&
          other.kind == this.kind &&
          other.deltaMinor == this.deltaMinor &&
          other.leg == this.leg);
}

class AccountPostings extends ViewInfo<AccountPostings, AccountPosting>
    implements HasResultSet {
  final String? _alias;
  @override
  final _$AppDatabase attachedDatabase;
  AccountPostings(this.attachedDatabase, [this._alias]);
  @override
  List<GeneratedColumn> get $columns => [
    transactionId,
    accountId,
    currencyCode,
    occurredAt,
    kind,
    deltaMinor,
    leg,
  ];
  @override
  String get aliasedName => _alias ?? entityName;
  @override
  String get entityName => 'account_postings';
  @override
  Map<SqlDialect, String> get createViewStatements => {
    SqlDialect.sqlite: 'CREATE VIEW account_postings AS SELECT id AS transaction_id, account_id, currency_code, occurred_at, kind, CASE kind WHEN \'expense\' THEN -amount_minor WHEN \'transfer\' THEN -amount_minor ELSE amount_minor END AS delta_minor, \'primary\' AS leg FROM transactions WHERE deleted_at IS NULL UNION ALL SELECT id AS transaction_id, counter_account_id AS account_id, counter_currency_code AS currency_code, occurred_at, kind, counter_amount_minor AS delta_minor, \'counter\' AS leg FROM transactions WHERE deleted_at IS NULL AND kind = \'transfer\'',
  };
  @override
  AccountPostings get asDslTable => this;
  @override
  AccountPosting map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AccountPosting(
      transactionId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}transaction_id'],
      )!,
      accountId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}account_id'],
      ),
      currencyCode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}currency_code'],
      ),
      occurredAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}occurred_at'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      deltaMinor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}delta_minor'],
      ),
      leg: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}leg'],
      )!,
    );
  }

  late final GeneratedColumn<String> transactionId = GeneratedColumn<String>(
    'transaction_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
  );
  late final GeneratedColumn<String> accountId = GeneratedColumn<String>(
    'account_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
  );
  late final GeneratedColumn<String> currencyCode = GeneratedColumn<String>(
    'currency_code',
    aliasedName,
    true,
    type: DriftSqlType.string,
  );
  late final GeneratedColumn<int> occurredAt = GeneratedColumn<int>(
    'occurred_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
  );
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
  );
  late final GeneratedColumn<int> deltaMinor = GeneratedColumn<int>(
    'delta_minor',
    aliasedName,
    true,
    type: DriftSqlType.int,
  );
  late final GeneratedColumn<String> leg = GeneratedColumn<String>(
    'leg',
    aliasedName,
    false,
    type: DriftSqlType.string,
  );
  @override
  AccountPostings createAlias(String alias) {
    return AccountPostings(attachedDatabase, alias);
  }

  @override
  Query? get query => null;
  @override
  Set<String> get readTables => const {
    'transactions',
    'transaction_categories',
    'scheduled_occurrences',
    'accounts',
    'templates',
  };
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final Accounts accounts = Accounts(this);
  late final Index uxAccountsLiveName = Index(
    'ux_accounts_live_name',
    'CREATE UNIQUE INDEX ux_accounts_live_name ON accounts (COALESCE(parent_id, \'\'), name_key) WHERE deleted_at IS NULL',
  );
  late final Index ixAccountsLiveOrder = Index(
    'ix_accounts_live_order',
    'CREATE INDEX ix_accounts_live_order ON accounts (parent_id, sort_order, id) WHERE deleted_at IS NULL',
  );
  late final TransactionCategories transactionCategories =
      TransactionCategories(this);
  late final Index uxCategoriesLiveName = Index(
    'ux_categories_live_name',
    'CREATE UNIQUE INDEX ux_categories_live_name ON transaction_categories (kind, COALESCE(parent_id, \'\'), name_key) WHERE deleted_at IS NULL',
  );
  late final Index ixCategoriesLiveTree = Index(
    'ix_categories_live_tree',
    'CREATE INDEX ix_categories_live_tree ON transaction_categories (kind, parent_id, sort_order, id) WHERE deleted_at IS NULL',
  );
  late final ExchangeRates exchangeRates = ExchangeRates(this);
  late final Index ixRatesLivePairTime = Index(
    'ix_rates_live_pair_time',
    'CREATE INDEX ix_rates_live_pair_time ON exchange_rates (base_currency, quote_currency, quoted_at DESC, updated_at DESC, id DESC) WHERE deleted_at IS NULL',
  );
  late final AppSettings appSettings = AppSettings(this);
  late final Index uxSettingsLiveKey = Index(
    'ux_settings_live_key',
    'CREATE UNIQUE INDEX ux_settings_live_key ON app_settings (setting_key) WHERE deleted_at IS NULL',
  );
  late final Tags tags = Tags(this);
  late final Index uxTagsLiveName = Index(
    'ux_tags_live_name',
    'CREATE UNIQUE INDEX ux_tags_live_name ON tags (name_key) WHERE deleted_at IS NULL',
  );
  late final Templates templates = Templates(this);
  late final Index ixTemplatesLiveAccount = Index(
    'ix_templates_live_account',
    'CREATE INDEX ix_templates_live_account ON templates (account_id) WHERE deleted_at IS NULL',
  );
  late final Index ixTemplatesLiveCounter = Index(
    'ix_templates_live_counter',
    'CREATE INDEX ix_templates_live_counter ON templates (counter_account_id) WHERE deleted_at IS NULL AND counter_account_id IS NOT NULL',
  );
  late final Index ixTemplatesLiveCategory = Index(
    'ix_templates_live_category',
    'CREATE INDEX ix_templates_live_category ON templates (category_id) WHERE deleted_at IS NULL',
  );
  late final ScheduledOccurrences scheduledOccurrences = ScheduledOccurrences(
    this,
  );
  late final Index ixOccurrencesDue = Index(
    'ix_occurrences_due',
    'CREATE INDEX ix_occurrences_due ON scheduled_occurrences (status, scheduled_at) WHERE deleted_at IS NULL AND status IN (\'pending\', \'failed\')',
  );
  late final Transactions transactions = Transactions(this);
  late final Index ixTxLiveTime = Index(
    'ix_tx_live_time',
    'CREATE INDEX ix_tx_live_time ON transactions (occurred_at DESC, id DESC) WHERE deleted_at IS NULL',
  );
  late final Index ixTxLiveAccountTime = Index(
    'ix_tx_live_account_time',
    'CREATE INDEX ix_tx_live_account_time ON transactions (account_id, occurred_at DESC, id DESC) WHERE deleted_at IS NULL',
  );
  late final Index ixTxLiveCounterTime = Index(
    'ix_tx_live_counter_time',
    'CREATE INDEX ix_tx_live_counter_time ON transactions (counter_account_id, occurred_at DESC, id DESC) WHERE deleted_at IS NULL AND counter_account_id IS NOT NULL',
  );
  late final Index ixTxLiveCategoryTime = Index(
    'ix_tx_live_category_time',
    'CREATE INDEX ix_tx_live_category_time ON transactions (category_id, occurred_at DESC, id DESC) WHERE deleted_at IS NULL AND category_id IS NOT NULL',
  );
  late final Index ixTxLiveKindTime = Index(
    'ix_tx_live_kind_time',
    'CREATE INDEX ix_tx_live_kind_time ON transactions (kind, occurred_at DESC, id DESC) WHERE deleted_at IS NULL',
  );
  late final Index uxTxOpeningAccount = Index(
    'ux_tx_opening_account',
    'CREATE UNIQUE INDEX ux_tx_opening_account ON transactions (account_id) WHERE kind = \'opening\'',
  );
  late final Index uxTxOccurrence = Index(
    'ux_tx_occurrence',
    'CREATE UNIQUE INDEX ux_tx_occurrence ON transactions (scheduled_occurrence_id) WHERE scheduled_occurrence_id IS NOT NULL',
  );
  late final TransactionTags transactionTags = TransactionTags(this);
  late final Index uxTxTagsLivePair = Index(
    'ux_tx_tags_live_pair',
    'CREATE UNIQUE INDEX ux_tx_tags_live_pair ON transaction_tags (transaction_id, tag_id) WHERE deleted_at IS NULL',
  );
  late final Index ixTxTagsLiveTag = Index(
    'ix_tx_tags_live_tag',
    'CREATE INDEX ix_tx_tags_live_tag ON transaction_tags (tag_id, transaction_id) WHERE deleted_at IS NULL',
  );
  late final TemplateTags templateTags = TemplateTags(this);
  late final Index uxTemplateTagsLivePair = Index(
    'ux_template_tags_live_pair',
    'CREATE UNIQUE INDEX ux_template_tags_live_pair ON template_tags (template_id, tag_id) WHERE deleted_at IS NULL',
  );
  late final Index ixTemplateTagsLiveTag = Index(
    'ix_template_tags_live_tag',
    'CREATE INDEX ix_template_tags_live_tag ON template_tags (tag_id, template_id) WHERE deleted_at IS NULL',
  );
  late final AccountBalanceProjections accountBalanceProjections =
      AccountBalanceProjections(this);
  late final AccountPostings accountPostings = AccountPostings(this);
  late final Index ixAccountsChanges = Index(
    'ix_accounts_changes',
    'CREATE INDEX ix_accounts_changes ON accounts (updated_at, id)',
  );
  late final Index ixTransactionCategoriesChanges = Index(
    'ix_transaction_categories_changes',
    'CREATE INDEX ix_transaction_categories_changes ON transaction_categories (updated_at, id)',
  );
  late final Index ixExchangeRatesChanges = Index(
    'ix_exchange_rates_changes',
    'CREATE INDEX ix_exchange_rates_changes ON exchange_rates (updated_at, id)',
  );
  late final Index ixAppSettingsChanges = Index(
    'ix_app_settings_changes',
    'CREATE INDEX ix_app_settings_changes ON app_settings (updated_at, id)',
  );
  late final Index ixTagsChanges = Index(
    'ix_tags_changes',
    'CREATE INDEX ix_tags_changes ON tags (updated_at, id)',
  );
  late final Index ixTemplatesChanges = Index(
    'ix_templates_changes',
    'CREATE INDEX ix_templates_changes ON templates (updated_at, id)',
  );
  late final Index ixScheduledOccurrencesChanges = Index(
    'ix_scheduled_occurrences_changes',
    'CREATE INDEX ix_scheduled_occurrences_changes ON scheduled_occurrences (updated_at, id)',
  );
  late final Index ixTransactionsChanges = Index(
    'ix_transactions_changes',
    'CREATE INDEX ix_transactions_changes ON transactions (updated_at, id)',
  );
  late final Index ixTransactionTagsChanges = Index(
    'ix_transaction_tags_changes',
    'CREATE INDEX ix_transaction_tags_changes ON transaction_tags (updated_at, id)',
  );
  late final Index ixTemplateTagsChanges = Index(
    'ix_template_tags_changes',
    'CREATE INDEX ix_template_tags_changes ON template_tags (updated_at, id)',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    accounts,
    uxAccountsLiveName,
    ixAccountsLiveOrder,
    transactionCategories,
    uxCategoriesLiveName,
    ixCategoriesLiveTree,
    exchangeRates,
    ixRatesLivePairTime,
    appSettings,
    uxSettingsLiveKey,
    tags,
    uxTagsLiveName,
    templates,
    ixTemplatesLiveAccount,
    ixTemplatesLiveCounter,
    ixTemplatesLiveCategory,
    scheduledOccurrences,
    ixOccurrencesDue,
    transactions,
    ixTxLiveTime,
    ixTxLiveAccountTime,
    ixTxLiveCounterTime,
    ixTxLiveCategoryTime,
    ixTxLiveKindTime,
    uxTxOpeningAccount,
    uxTxOccurrence,
    transactionTags,
    uxTxTagsLivePair,
    ixTxTagsLiveTag,
    templateTags,
    uxTemplateTagsLivePair,
    ixTemplateTagsLiveTag,
    accountBalanceProjections,
    accountPostings,
    ixAccountsChanges,
    ixTransactionCategoriesChanges,
    ixExchangeRatesChanges,
    ixAppSettingsChanges,
    ixTagsChanges,
    ixTemplatesChanges,
    ixScheduledOccurrencesChanges,
    ixTransactionsChanges,
    ixTransactionTagsChanges,
    ixTemplateTagsChanges,
  ];
}

typedef $AccountsCreateCompanionBuilder = AccountsCompanion Function({
  required String id,
  required String name,
  required String nameKey,
  Value<String> kind,
  Value<String?> parentId,
  required String accountType,
  required String nature,
  Value<String?> currencyCode,
  Value<String> iconKey,
  Value<int> colorArgb,
  Value<int> sortOrder,
  Value<int> isHidden,
  Value<int> includeInStatistics,
  Value<String> note,
  Value<int?> statementDay,
  Value<int?> creditLimitMinor,
  Value<int?> reconciledUntilAt,
  required int createdAt,
  required int updatedAt,
  Value<int?> deletedAt,
  Value<int> revision,
  Value<int> rowid,
});
typedef $AccountsUpdateCompanionBuilder = AccountsCompanion Function({
  Value<String> id,
  Value<String> name,
  Value<String> nameKey,
  Value<String> kind,
  Value<String?> parentId,
  Value<String> accountType,
  Value<String> nature,
  Value<String?> currencyCode,
  Value<String> iconKey,
  Value<int> colorArgb,
  Value<int> sortOrder,
  Value<int> isHidden,
  Value<int> includeInStatistics,
  Value<String> note,
  Value<int?> statementDay,
  Value<int?> creditLimitMinor,
  Value<int?> reconciledUntilAt,
  Value<int> createdAt,
  Value<int> updatedAt,
  Value<int?> deletedAt,
  Value<int> revision,
  Value<int> rowid,
});

final class $AccountsReferences
    extends BaseReferences<_$AppDatabase, Accounts, Account> {
  $AccountsReferences(super.$_db, super.$_table, super.$_typedResult);

  static Accounts _parentIdTable(_$AppDatabase db) =>
      db.accounts.createAlias('accounts__parent_id__accounts__id');

  $AccountsProcessedTableManager? get parentId {
    final $_column = $_itemColumn<String>('parent_id');
    if ($_column == null) return null;
    final manager = $AccountsTableManager(
      $_db,
      $_db.accounts,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_parentIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<
    AccountBalanceProjections,
    List<AccountBalanceProjection>
  >
  _accountBalanceProjectionsRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.accountBalanceProjections,
        aliasName: 'accounts__id__account_balance_projections__account_id',
      );

  $AccountBalanceProjectionsProcessedTableManager
  get accountBalanceProjectionsRefs {
    final manager = $AccountBalanceProjectionsTableManager(
      $_db,
      $_db.accountBalanceProjections,
    ).filter((f) => f.accountId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _accountBalanceProjectionsRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $AccountsFilterComposer extends Composer<_$AppDatabase, Accounts> {
  $AccountsFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get nameKey => $composableBuilder(
    column: $table.nameKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get accountType => $composableBuilder(
    column: $table.accountType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get nature => $composableBuilder(
    column: $table.nature,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get currencyCode => $composableBuilder(
    column: $table.currencyCode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get iconKey => $composableBuilder(
    column: $table.iconKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get colorArgb => $composableBuilder(
    column: $table.colorArgb,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get isHidden => $composableBuilder(
    column: $table.isHidden,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get includeInStatistics => $composableBuilder(
    column: $table.includeInStatistics,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get statementDay => $composableBuilder(
    column: $table.statementDay,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get creditLimitMinor => $composableBuilder(
    column: $table.creditLimitMinor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get reconciledUntilAt => $composableBuilder(
    column: $table.reconciledUntilAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get revision => $composableBuilder(
    column: $table.revision,
    builder: (column) => ColumnFilters(column),
  );

  $AccountsFilterComposer get parentId {
    final $AccountsFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.parentId,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $AccountsFilterComposer(
            $db: $db,
            $table: $db.accounts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> accountBalanceProjectionsRefs(
    Expression<bool> Function($AccountBalanceProjectionsFilterComposer f) f,
  ) {
    final $AccountBalanceProjectionsFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.accountBalanceProjections,
      getReferencedColumn: (t) => t.accountId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $AccountBalanceProjectionsFilterComposer(
            $db: $db,
            $table: $db.accountBalanceProjections,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $AccountsOrderingComposer extends Composer<_$AppDatabase, Accounts> {
  $AccountsOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get nameKey => $composableBuilder(
    column: $table.nameKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get accountType => $composableBuilder(
    column: $table.accountType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get nature => $composableBuilder(
    column: $table.nature,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get currencyCode => $composableBuilder(
    column: $table.currencyCode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get iconKey => $composableBuilder(
    column: $table.iconKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get colorArgb => $composableBuilder(
    column: $table.colorArgb,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get isHidden => $composableBuilder(
    column: $table.isHidden,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get includeInStatistics => $composableBuilder(
    column: $table.includeInStatistics,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get statementDay => $composableBuilder(
    column: $table.statementDay,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get creditLimitMinor => $composableBuilder(
    column: $table.creditLimitMinor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get reconciledUntilAt => $composableBuilder(
    column: $table.reconciledUntilAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get revision => $composableBuilder(
    column: $table.revision,
    builder: (column) => ColumnOrderings(column),
  );

  $AccountsOrderingComposer get parentId {
    final $AccountsOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.parentId,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $AccountsOrderingComposer(
            $db: $db,
            $table: $db.accounts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $AccountsAnnotationComposer extends Composer<_$AppDatabase, Accounts> {
  $AccountsAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get nameKey =>
      $composableBuilder(column: $table.nameKey, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get accountType => $composableBuilder(
    column: $table.accountType,
    builder: (column) => column,
  );

  GeneratedColumn<String> get nature =>
      $composableBuilder(column: $table.nature, builder: (column) => column);

  GeneratedColumn<String> get currencyCode => $composableBuilder(
    column: $table.currencyCode,
    builder: (column) => column,
  );

  GeneratedColumn<String> get iconKey =>
      $composableBuilder(column: $table.iconKey, builder: (column) => column);

  GeneratedColumn<int> get colorArgb =>
      $composableBuilder(column: $table.colorArgb, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<int> get isHidden =>
      $composableBuilder(column: $table.isHidden, builder: (column) => column);

  GeneratedColumn<int> get includeInStatistics => $composableBuilder(
    column: $table.includeInStatistics,
    builder: (column) => column,
  );

  GeneratedColumn<String> get note =>
      $composableBuilder(column: $table.note, builder: (column) => column);

  GeneratedColumn<int> get statementDay => $composableBuilder(
    column: $table.statementDay,
    builder: (column) => column,
  );

  GeneratedColumn<int> get creditLimitMinor => $composableBuilder(
    column: $table.creditLimitMinor,
    builder: (column) => column,
  );

  GeneratedColumn<int> get reconciledUntilAt => $composableBuilder(
    column: $table.reconciledUntilAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<int> get revision =>
      $composableBuilder(column: $table.revision, builder: (column) => column);

  $AccountsAnnotationComposer get parentId {
    final $AccountsAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.parentId,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $AccountsAnnotationComposer(
            $db: $db,
            $table: $db.accounts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> accountBalanceProjectionsRefs<T extends Object>(
    Expression<T> Function($AccountBalanceProjectionsAnnotationComposer a) f,
  ) {
    final $AccountBalanceProjectionsAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.accountBalanceProjections,
          getReferencedColumn: (t) => t.accountId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $AccountBalanceProjectionsAnnotationComposer(
                $db: $db,
                $table: $db.accountBalanceProjections,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }
}

class $AccountsTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          Accounts,
          Account,
          $AccountsFilterComposer,
          $AccountsOrderingComposer,
          $AccountsAnnotationComposer,
          $AccountsCreateCompanionBuilder,
          $AccountsUpdateCompanionBuilder,
          (Account, $AccountsReferences),
          Account,
          PrefetchHooks Function({
            bool parentId,
            bool accountBalanceProjectionsRefs,
          })
        > {
  $AccountsTableManager(_$AppDatabase db, Accounts table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $AccountsFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $AccountsOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $AccountsAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> nameKey = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String?> parentId = const Value.absent(),
                Value<String> accountType = const Value.absent(),
                Value<String> nature = const Value.absent(),
                Value<String?> currencyCode = const Value.absent(),
                Value<String> iconKey = const Value.absent(),
                Value<int> colorArgb = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<int> isHidden = const Value.absent(),
                Value<int> includeInStatistics = const Value.absent(),
                Value<String> note = const Value.absent(),
                Value<int?> statementDay = const Value.absent(),
                Value<int?> creditLimitMinor = const Value.absent(),
                Value<int?> reconciledUntilAt = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<int> revision = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AccountsCompanion(
                id: id,
                name: name,
                nameKey: nameKey,
                kind: kind,
                parentId: parentId,
                accountType: accountType,
                nature: nature,
                currencyCode: currencyCode,
                iconKey: iconKey,
                colorArgb: colorArgb,
                sortOrder: sortOrder,
                isHidden: isHidden,
                includeInStatistics: includeInStatistics,
                note: note,
                statementDay: statementDay,
                creditLimitMinor: creditLimitMinor,
                reconciledUntilAt: reconciledUntilAt,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                revision: revision,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                required String nameKey,
                Value<String> kind = const Value.absent(),
                Value<String?> parentId = const Value.absent(),
                required String accountType,
                required String nature,
                Value<String?> currencyCode = const Value.absent(),
                Value<String> iconKey = const Value.absent(),
                Value<int> colorArgb = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<int> isHidden = const Value.absent(),
                Value<int> includeInStatistics = const Value.absent(),
                Value<String> note = const Value.absent(),
                Value<int?> statementDay = const Value.absent(),
                Value<int?> creditLimitMinor = const Value.absent(),
                Value<int?> reconciledUntilAt = const Value.absent(),
                required int createdAt,
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                Value<int> revision = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AccountsCompanion.insert(
                id: id,
                name: name,
                nameKey: nameKey,
                kind: kind,
                parentId: parentId,
                accountType: accountType,
                nature: nature,
                currencyCode: currencyCode,
                iconKey: iconKey,
                colorArgb: colorArgb,
                sortOrder: sortOrder,
                isHidden: isHidden,
                includeInStatistics: includeInStatistics,
                note: note,
                statementDay: statementDay,
                creditLimitMinor: creditLimitMinor,
                reconciledUntilAt: reconciledUntilAt,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                revision: revision,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<Accounts, Account>(table),
                  $AccountsReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({parentId = false, accountBalanceProjectionsRefs = false}) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (accountBalanceProjectionsRefs)
                      db.accountBalanceProjections,
                  ],
                  addJoins:
                      <
                        T extends TableManagerState<
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic
                        >
                      >(state) {
                        if (parentId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.parentId,
                            referencedTable: $AccountsReferences._parentIdTable(
                              db,
                            ),
                            referencedColumn: $AccountsReferences
                                ._parentIdTable(db)
                                .id,
                          ) as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (accountBalanceProjectionsRefs)
                        await $_getPrefetchedDataByColumns<
                          Account,
                          Accounts,
                          AccountBalanceProjection,
                          AccountBalanceProjections
                        >(
                          currentTable: table,
                          referencedTable: $AccountsReferences
                              ._accountBalanceProjectionsRefsTable(db),
                          managerFromTypedResult: (p0) => $AccountsReferences(
                            db,
                            table,
                            p0,
                          ).accountBalanceProjectionsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'account_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $AccountsProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      Accounts,
      Account,
      $AccountsFilterComposer,
      $AccountsOrderingComposer,
      $AccountsAnnotationComposer,
      $AccountsCreateCompanionBuilder,
      $AccountsUpdateCompanionBuilder,
      (Account, $AccountsReferences),
      Account,
      PrefetchHooks Function({
        bool parentId,
        bool accountBalanceProjectionsRefs,
      })
    >;
typedef $TransactionCategoriesCreateCompanionBuilder =
    TransactionCategoriesCompanion Function({
      required String id,
      required String kind,
      required int level,
      Value<String?> parentId,
      required String name,
      required String nameKey,
      Value<String> iconKey,
      Value<int> colorArgb,
      Value<int> sortOrder,
      Value<int> isHidden,
      Value<String> note,
      required int createdAt,
      required int updatedAt,
      Value<int?> deletedAt,
      Value<int> revision,
      Value<int> rowid,
    });
typedef $TransactionCategoriesUpdateCompanionBuilder =
    TransactionCategoriesCompanion Function({
      Value<String> id,
      Value<String> kind,
      Value<int> level,
      Value<String?> parentId,
      Value<String> name,
      Value<String> nameKey,
      Value<String> iconKey,
      Value<int> colorArgb,
      Value<int> sortOrder,
      Value<int> isHidden,
      Value<String> note,
      Value<int> createdAt,
      Value<int> updatedAt,
      Value<int?> deletedAt,
      Value<int> revision,
      Value<int> rowid,
    });

final class $TransactionCategoriesReferences
    extends
        BaseReferences<
          _$AppDatabase,
          TransactionCategories,
          TransactionCategory
        > {
  $TransactionCategoriesReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static MultiTypedResultKey<Templates, List<Template>> _templatesRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(
    db.templates,
    aliasName: 'transaction_categories__id__templates__category_id',
  );

  $TemplatesProcessedTableManager get templatesRefs {
    final manager = $TemplatesTableManager(
      $_db,
      $_db.templates,
    ).filter((f) => f.categoryId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_templatesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<Transactions, List<Transaction>>
  _transactionsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.transactions,
    aliasName: 'transaction_categories__id__transactions__category_id',
  );

  $TransactionsProcessedTableManager get transactionsRefs {
    final manager = $TransactionsTableManager(
      $_db,
      $_db.transactions,
    ).filter((f) => f.categoryId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_transactionsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $TransactionCategoriesFilterComposer
    extends Composer<_$AppDatabase, TransactionCategories> {
  $TransactionCategoriesFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get level => $composableBuilder(
    column: $table.level,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get parentId => $composableBuilder(
    column: $table.parentId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get nameKey => $composableBuilder(
    column: $table.nameKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get iconKey => $composableBuilder(
    column: $table.iconKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get colorArgb => $composableBuilder(
    column: $table.colorArgb,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get isHidden => $composableBuilder(
    column: $table.isHidden,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get revision => $composableBuilder(
    column: $table.revision,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> templatesRefs(
    Expression<bool> Function($TemplatesFilterComposer f) f,
  ) {
    final $TemplatesFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.templates,
      getReferencedColumn: (t) => t.categoryId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $TemplatesFilterComposer(
            $db: $db,
            $table: $db.templates,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> transactionsRefs(
    Expression<bool> Function($TransactionsFilterComposer f) f,
  ) {
    final $TransactionsFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.transactions,
      getReferencedColumn: (t) => t.categoryId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $TransactionsFilterComposer(
            $db: $db,
            $table: $db.transactions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $TransactionCategoriesOrderingComposer
    extends Composer<_$AppDatabase, TransactionCategories> {
  $TransactionCategoriesOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get level => $composableBuilder(
    column: $table.level,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get parentId => $composableBuilder(
    column: $table.parentId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get nameKey => $composableBuilder(
    column: $table.nameKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get iconKey => $composableBuilder(
    column: $table.iconKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get colorArgb => $composableBuilder(
    column: $table.colorArgb,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get isHidden => $composableBuilder(
    column: $table.isHidden,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get revision => $composableBuilder(
    column: $table.revision,
    builder: (column) => ColumnOrderings(column),
  );
}

class $TransactionCategoriesAnnotationComposer
    extends Composer<_$AppDatabase, TransactionCategories> {
  $TransactionCategoriesAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<int> get level =>
      $composableBuilder(column: $table.level, builder: (column) => column);

  GeneratedColumn<String> get parentId =>
      $composableBuilder(column: $table.parentId, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get nameKey =>
      $composableBuilder(column: $table.nameKey, builder: (column) => column);

  GeneratedColumn<String> get iconKey =>
      $composableBuilder(column: $table.iconKey, builder: (column) => column);

  GeneratedColumn<int> get colorArgb =>
      $composableBuilder(column: $table.colorArgb, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<int> get isHidden =>
      $composableBuilder(column: $table.isHidden, builder: (column) => column);

  GeneratedColumn<String> get note =>
      $composableBuilder(column: $table.note, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<int> get revision =>
      $composableBuilder(column: $table.revision, builder: (column) => column);

  Expression<T> templatesRefs<T extends Object>(
    Expression<T> Function($TemplatesAnnotationComposer a) f,
  ) {
    final $TemplatesAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.templates,
      getReferencedColumn: (t) => t.categoryId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $TemplatesAnnotationComposer(
            $db: $db,
            $table: $db.templates,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> transactionsRefs<T extends Object>(
    Expression<T> Function($TransactionsAnnotationComposer a) f,
  ) {
    final $TransactionsAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.transactions,
      getReferencedColumn: (t) => t.categoryId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $TransactionsAnnotationComposer(
            $db: $db,
            $table: $db.transactions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $TransactionCategoriesTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          TransactionCategories,
          TransactionCategory,
          $TransactionCategoriesFilterComposer,
          $TransactionCategoriesOrderingComposer,
          $TransactionCategoriesAnnotationComposer,
          $TransactionCategoriesCreateCompanionBuilder,
          $TransactionCategoriesUpdateCompanionBuilder,
          (TransactionCategory, $TransactionCategoriesReferences),
          TransactionCategory,
          PrefetchHooks Function({bool templatesRefs, bool transactionsRefs})
        > {
  $TransactionCategoriesTableManager(
    _$AppDatabase db,
    TransactionCategories table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $TransactionCategoriesFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $TransactionCategoriesOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $TransactionCategoriesAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<int> level = const Value.absent(),
                Value<String?> parentId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> nameKey = const Value.absent(),
                Value<String> iconKey = const Value.absent(),
                Value<int> colorArgb = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<int> isHidden = const Value.absent(),
                Value<String> note = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<int> revision = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TransactionCategoriesCompanion(
                id: id,
                kind: kind,
                level: level,
                parentId: parentId,
                name: name,
                nameKey: nameKey,
                iconKey: iconKey,
                colorArgb: colorArgb,
                sortOrder: sortOrder,
                isHidden: isHidden,
                note: note,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                revision: revision,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String kind,
                required int level,
                Value<String?> parentId = const Value.absent(),
                required String name,
                required String nameKey,
                Value<String> iconKey = const Value.absent(),
                Value<int> colorArgb = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<int> isHidden = const Value.absent(),
                Value<String> note = const Value.absent(),
                required int createdAt,
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                Value<int> revision = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TransactionCategoriesCompanion.insert(
                id: id,
                kind: kind,
                level: level,
                parentId: parentId,
                name: name,
                nameKey: nameKey,
                iconKey: iconKey,
                colorArgb: colorArgb,
                sortOrder: sortOrder,
                isHidden: isHidden,
                note: note,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                revision: revision,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<TransactionCategories, TransactionCategory>(
                    table,
                  ),
                  $TransactionCategoriesReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({templatesRefs = false, transactionsRefs = false}) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (templatesRefs) db.templates,
                    if (transactionsRefs) db.transactions,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (templatesRefs)
                        await $_getPrefetchedDataByColumns<
                          TransactionCategory,
                          TransactionCategories,
                          Template,
                          Templates
                        >(
                          currentTable: table,
                          referencedTable: $TransactionCategoriesReferences
                              ._templatesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $TransactionCategoriesReferences(
                                db,
                                table,
                                p0,
                              ).templatesRefs,
                          currentColumn: 'id',
                          referencedColumn: 'category_id',
                          typedResults: items,
                        ),
                      if (transactionsRefs)
                        await $_getPrefetchedDataByColumns<
                          TransactionCategory,
                          TransactionCategories,
                          Transaction,
                          Transactions
                        >(
                          currentTable: table,
                          referencedTable: $TransactionCategoriesReferences
                              ._transactionsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $TransactionCategoriesReferences(
                                db,
                                table,
                                p0,
                              ).transactionsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'category_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $TransactionCategoriesProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      TransactionCategories,
      TransactionCategory,
      $TransactionCategoriesFilterComposer,
      $TransactionCategoriesOrderingComposer,
      $TransactionCategoriesAnnotationComposer,
      $TransactionCategoriesCreateCompanionBuilder,
      $TransactionCategoriesUpdateCompanionBuilder,
      (TransactionCategory, $TransactionCategoriesReferences),
      TransactionCategory,
      PrefetchHooks Function({bool templatesRefs, bool transactionsRefs})
    >;
typedef $ExchangeRatesCreateCompanionBuilder = ExchangeRatesCompanion Function({
  required String id,
  required String baseCurrency,
  required String quoteCurrency,
  required int numerator,
  required int denominator,
  required int quotedAt,
  required String source,
  Value<String?> sourceRef,
  Value<String> note,
  required int createdAt,
  required int updatedAt,
  Value<int?> deletedAt,
  Value<int> revision,
  Value<int> rowid,
});
typedef $ExchangeRatesUpdateCompanionBuilder = ExchangeRatesCompanion Function({
  Value<String> id,
  Value<String> baseCurrency,
  Value<String> quoteCurrency,
  Value<int> numerator,
  Value<int> denominator,
  Value<int> quotedAt,
  Value<String> source,
  Value<String?> sourceRef,
  Value<String> note,
  Value<int> createdAt,
  Value<int> updatedAt,
  Value<int?> deletedAt,
  Value<int> revision,
  Value<int> rowid,
});

class $ExchangeRatesFilterComposer
    extends Composer<_$AppDatabase, ExchangeRates> {
  $ExchangeRatesFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get baseCurrency => $composableBuilder(
    column: $table.baseCurrency,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get quoteCurrency => $composableBuilder(
    column: $table.quoteCurrency,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get numerator => $composableBuilder(
    column: $table.numerator,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get denominator => $composableBuilder(
    column: $table.denominator,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get quotedAt => $composableBuilder(
    column: $table.quotedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sourceRef => $composableBuilder(
    column: $table.sourceRef,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get revision => $composableBuilder(
    column: $table.revision,
    builder: (column) => ColumnFilters(column),
  );
}

class $ExchangeRatesOrderingComposer
    extends Composer<_$AppDatabase, ExchangeRates> {
  $ExchangeRatesOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get baseCurrency => $composableBuilder(
    column: $table.baseCurrency,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get quoteCurrency => $composableBuilder(
    column: $table.quoteCurrency,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get numerator => $composableBuilder(
    column: $table.numerator,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get denominator => $composableBuilder(
    column: $table.denominator,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get quotedAt => $composableBuilder(
    column: $table.quotedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sourceRef => $composableBuilder(
    column: $table.sourceRef,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get revision => $composableBuilder(
    column: $table.revision,
    builder: (column) => ColumnOrderings(column),
  );
}

class $ExchangeRatesAnnotationComposer
    extends Composer<_$AppDatabase, ExchangeRates> {
  $ExchangeRatesAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get baseCurrency => $composableBuilder(
    column: $table.baseCurrency,
    builder: (column) => column,
  );

  GeneratedColumn<String> get quoteCurrency => $composableBuilder(
    column: $table.quoteCurrency,
    builder: (column) => column,
  );

  GeneratedColumn<int> get numerator =>
      $composableBuilder(column: $table.numerator, builder: (column) => column);

  GeneratedColumn<int> get denominator => $composableBuilder(
    column: $table.denominator,
    builder: (column) => column,
  );

  GeneratedColumn<int> get quotedAt =>
      $composableBuilder(column: $table.quotedAt, builder: (column) => column);

  GeneratedColumn<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => column);

  GeneratedColumn<String> get sourceRef =>
      $composableBuilder(column: $table.sourceRef, builder: (column) => column);

  GeneratedColumn<String> get note =>
      $composableBuilder(column: $table.note, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<int> get revision =>
      $composableBuilder(column: $table.revision, builder: (column) => column);
}

class $ExchangeRatesTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          ExchangeRates,
          ExchangeRate,
          $ExchangeRatesFilterComposer,
          $ExchangeRatesOrderingComposer,
          $ExchangeRatesAnnotationComposer,
          $ExchangeRatesCreateCompanionBuilder,
          $ExchangeRatesUpdateCompanionBuilder,
          (
            ExchangeRate,
            BaseReferences<_$AppDatabase, ExchangeRates, ExchangeRate>,
          ),
          ExchangeRate,
          PrefetchHooks Function()
        > {
  $ExchangeRatesTableManager(_$AppDatabase db, ExchangeRates table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $ExchangeRatesFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $ExchangeRatesOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $ExchangeRatesAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> baseCurrency = const Value.absent(),
                Value<String> quoteCurrency = const Value.absent(),
                Value<int> numerator = const Value.absent(),
                Value<int> denominator = const Value.absent(),
                Value<int> quotedAt = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<String?> sourceRef = const Value.absent(),
                Value<String> note = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<int> revision = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ExchangeRatesCompanion(
                id: id,
                baseCurrency: baseCurrency,
                quoteCurrency: quoteCurrency,
                numerator: numerator,
                denominator: denominator,
                quotedAt: quotedAt,
                source: source,
                sourceRef: sourceRef,
                note: note,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                revision: revision,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String baseCurrency,
                required String quoteCurrency,
                required int numerator,
                required int denominator,
                required int quotedAt,
                required String source,
                Value<String?> sourceRef = const Value.absent(),
                Value<String> note = const Value.absent(),
                required int createdAt,
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                Value<int> revision = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ExchangeRatesCompanion.insert(
                id: id,
                baseCurrency: baseCurrency,
                quoteCurrency: quoteCurrency,
                numerator: numerator,
                denominator: denominator,
                quotedAt: quotedAt,
                source: source,
                sourceRef: sourceRef,
                note: note,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                revision: revision,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<ExchangeRates, ExchangeRate>(table),
                  BaseReferences<_$AppDatabase, ExchangeRates, ExchangeRate>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $ExchangeRatesProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      ExchangeRates,
      ExchangeRate,
      $ExchangeRatesFilterComposer,
      $ExchangeRatesOrderingComposer,
      $ExchangeRatesAnnotationComposer,
      $ExchangeRatesCreateCompanionBuilder,
      $ExchangeRatesUpdateCompanionBuilder,
      (
        ExchangeRate,
        BaseReferences<_$AppDatabase, ExchangeRates, ExchangeRate>,
      ),
      ExchangeRate,
      PrefetchHooks Function()
    >;
typedef $AppSettingsCreateCompanionBuilder = AppSettingsCompanion Function({
  required String id,
  required String settingKey,
  required String valueJson,
  Value<int> valueVersion,
  required int createdAt,
  required int updatedAt,
  Value<int?> deletedAt,
  Value<int> revision,
  Value<int> rowid,
});
typedef $AppSettingsUpdateCompanionBuilder = AppSettingsCompanion Function({
  Value<String> id,
  Value<String> settingKey,
  Value<String> valueJson,
  Value<int> valueVersion,
  Value<int> createdAt,
  Value<int> updatedAt,
  Value<int?> deletedAt,
  Value<int> revision,
  Value<int> rowid,
});

class $AppSettingsFilterComposer extends Composer<_$AppDatabase, AppSettings> {
  $AppSettingsFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get settingKey => $composableBuilder(
    column: $table.settingKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get valueJson => $composableBuilder(
    column: $table.valueJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get valueVersion => $composableBuilder(
    column: $table.valueVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get revision => $composableBuilder(
    column: $table.revision,
    builder: (column) => ColumnFilters(column),
  );
}

class $AppSettingsOrderingComposer
    extends Composer<_$AppDatabase, AppSettings> {
  $AppSettingsOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get settingKey => $composableBuilder(
    column: $table.settingKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get valueJson => $composableBuilder(
    column: $table.valueJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get valueVersion => $composableBuilder(
    column: $table.valueVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get revision => $composableBuilder(
    column: $table.revision,
    builder: (column) => ColumnOrderings(column),
  );
}

class $AppSettingsAnnotationComposer
    extends Composer<_$AppDatabase, AppSettings> {
  $AppSettingsAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get settingKey => $composableBuilder(
    column: $table.settingKey,
    builder: (column) => column,
  );

  GeneratedColumn<String> get valueJson =>
      $composableBuilder(column: $table.valueJson, builder: (column) => column);

  GeneratedColumn<int> get valueVersion => $composableBuilder(
    column: $table.valueVersion,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<int> get revision =>
      $composableBuilder(column: $table.revision, builder: (column) => column);
}

class $AppSettingsTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          AppSettings,
          AppSetting,
          $AppSettingsFilterComposer,
          $AppSettingsOrderingComposer,
          $AppSettingsAnnotationComposer,
          $AppSettingsCreateCompanionBuilder,
          $AppSettingsUpdateCompanionBuilder,
          (AppSetting, BaseReferences<_$AppDatabase, AppSettings, AppSetting>),
          AppSetting,
          PrefetchHooks Function()
        > {
  $AppSettingsTableManager(_$AppDatabase db, AppSettings table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $AppSettingsFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $AppSettingsOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $AppSettingsAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> settingKey = const Value.absent(),
                Value<String> valueJson = const Value.absent(),
                Value<int> valueVersion = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<int> revision = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AppSettingsCompanion(
                id: id,
                settingKey: settingKey,
                valueJson: valueJson,
                valueVersion: valueVersion,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                revision: revision,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String settingKey,
                required String valueJson,
                Value<int> valueVersion = const Value.absent(),
                required int createdAt,
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                Value<int> revision = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AppSettingsCompanion.insert(
                id: id,
                settingKey: settingKey,
                valueJson: valueJson,
                valueVersion: valueVersion,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                revision: revision,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<AppSettings, AppSetting>(table),
                  BaseReferences<_$AppDatabase, AppSettings, AppSetting>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $AppSettingsProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      AppSettings,
      AppSetting,
      $AppSettingsFilterComposer,
      $AppSettingsOrderingComposer,
      $AppSettingsAnnotationComposer,
      $AppSettingsCreateCompanionBuilder,
      $AppSettingsUpdateCompanionBuilder,
      (AppSetting, BaseReferences<_$AppDatabase, AppSettings, AppSetting>),
      AppSetting,
      PrefetchHooks Function()
    >;
typedef $TagsCreateCompanionBuilder = TagsCompanion Function({
  required String id,
  required String name,
  required String nameKey,
  Value<int> sortOrder,
  Value<int> isHidden,
  required int createdAt,
  required int updatedAt,
  Value<int?> deletedAt,
  Value<int> revision,
  Value<int> rowid,
});
typedef $TagsUpdateCompanionBuilder = TagsCompanion Function({
  Value<String> id,
  Value<String> name,
  Value<String> nameKey,
  Value<int> sortOrder,
  Value<int> isHidden,
  Value<int> createdAt,
  Value<int> updatedAt,
  Value<int?> deletedAt,
  Value<int> revision,
  Value<int> rowid,
});

final class $TagsReferences extends BaseReferences<_$AppDatabase, Tags, Tag> {
  $TagsReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<TransactionTags, List<TransactionTag>>
  _transactionTagsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.transactionTags,
    aliasName: 'tags__id__transaction_tags__tag_id',
  );

  $TransactionTagsProcessedTableManager get transactionTagsRefs {
    final manager = $TransactionTagsTableManager(
      $_db,
      $_db.transactionTags,
    ).filter((f) => f.tagId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _transactionTagsRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<TemplateTags, List<TemplateTag>>
  _templateTagsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.templateTags,
    aliasName: 'tags__id__template_tags__tag_id',
  );

  $TemplateTagsProcessedTableManager get templateTagsRefs {
    final manager = $TemplateTagsTableManager(
      $_db,
      $_db.templateTags,
    ).filter((f) => f.tagId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_templateTagsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $TagsFilterComposer extends Composer<_$AppDatabase, Tags> {
  $TagsFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get nameKey => $composableBuilder(
    column: $table.nameKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get isHidden => $composableBuilder(
    column: $table.isHidden,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get revision => $composableBuilder(
    column: $table.revision,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> transactionTagsRefs(
    Expression<bool> Function($TransactionTagsFilterComposer f) f,
  ) {
    final $TransactionTagsFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.transactionTags,
      getReferencedColumn: (t) => t.tagId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $TransactionTagsFilterComposer(
            $db: $db,
            $table: $db.transactionTags,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> templateTagsRefs(
    Expression<bool> Function($TemplateTagsFilterComposer f) f,
  ) {
    final $TemplateTagsFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.templateTags,
      getReferencedColumn: (t) => t.tagId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $TemplateTagsFilterComposer(
            $db: $db,
            $table: $db.templateTags,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $TagsOrderingComposer extends Composer<_$AppDatabase, Tags> {
  $TagsOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get nameKey => $composableBuilder(
    column: $table.nameKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get isHidden => $composableBuilder(
    column: $table.isHidden,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get revision => $composableBuilder(
    column: $table.revision,
    builder: (column) => ColumnOrderings(column),
  );
}

class $TagsAnnotationComposer extends Composer<_$AppDatabase, Tags> {
  $TagsAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get nameKey =>
      $composableBuilder(column: $table.nameKey, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<int> get isHidden =>
      $composableBuilder(column: $table.isHidden, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<int> get revision =>
      $composableBuilder(column: $table.revision, builder: (column) => column);

  Expression<T> transactionTagsRefs<T extends Object>(
    Expression<T> Function($TransactionTagsAnnotationComposer a) f,
  ) {
    final $TransactionTagsAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.transactionTags,
      getReferencedColumn: (t) => t.tagId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $TransactionTagsAnnotationComposer(
            $db: $db,
            $table: $db.transactionTags,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> templateTagsRefs<T extends Object>(
    Expression<T> Function($TemplateTagsAnnotationComposer a) f,
  ) {
    final $TemplateTagsAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.templateTags,
      getReferencedColumn: (t) => t.tagId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $TemplateTagsAnnotationComposer(
            $db: $db,
            $table: $db.templateTags,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $TagsTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          Tags,
          Tag,
          $TagsFilterComposer,
          $TagsOrderingComposer,
          $TagsAnnotationComposer,
          $TagsCreateCompanionBuilder,
          $TagsUpdateCompanionBuilder,
          (Tag, $TagsReferences),
          Tag,
          PrefetchHooks Function({
            bool transactionTagsRefs,
            bool templateTagsRefs,
          })
        > {
  $TagsTableManager(_$AppDatabase db, Tags table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $TagsFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $TagsOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $TagsAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> nameKey = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<int> isHidden = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<int> revision = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TagsCompanion(
                id: id,
                name: name,
                nameKey: nameKey,
                sortOrder: sortOrder,
                isHidden: isHidden,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                revision: revision,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                required String nameKey,
                Value<int> sortOrder = const Value.absent(),
                Value<int> isHidden = const Value.absent(),
                required int createdAt,
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                Value<int> revision = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TagsCompanion.insert(
                id: id,
                name: name,
                nameKey: nameKey,
                sortOrder: sortOrder,
                isHidden: isHidden,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                revision: revision,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<Tags, Tag>(table),
                  $TagsReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({transactionTagsRefs = false, templateTagsRefs = false}) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (transactionTagsRefs) db.transactionTags,
                    if (templateTagsRefs) db.templateTags,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (transactionTagsRefs)
                        await $_getPrefetchedDataByColumns<
                          Tag,
                          Tags,
                          TransactionTag,
                          TransactionTags
                        >(
                          currentTable: table,
                          referencedTable: $TagsReferences
                              ._transactionTagsRefsTable(db),
                          managerFromTypedResult: (p0) => $TagsReferences(
                            db,
                            table,
                            p0,
                          ).transactionTagsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'tag_id',
                          typedResults: items,
                        ),
                      if (templateTagsRefs)
                        await $_getPrefetchedDataByColumns<
                          Tag,
                          Tags,
                          TemplateTag,
                          TemplateTags
                        >(
                          currentTable: table,
                          referencedTable: $TagsReferences
                              ._templateTagsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $TagsReferences(db, table, p0).templateTagsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'tag_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $TagsProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      Tags,
      Tag,
      $TagsFilterComposer,
      $TagsOrderingComposer,
      $TagsAnnotationComposer,
      $TagsCreateCompanionBuilder,
      $TagsUpdateCompanionBuilder,
      (Tag, $TagsReferences),
      Tag,
      PrefetchHooks Function({bool transactionTagsRefs, bool templateTagsRefs})
    >;
typedef $TemplatesCreateCompanionBuilder = TemplatesCompanion Function({
  required String id,
  required String name,
  required String templateKind,
  required String transactionKind,
  required String accountId,
  required String currencyCode,
  required int amountMinor,
  Value<String?> counterAccountId,
  Value<String?> counterCurrencyCode,
  Value<int?> counterAmountMinor,
  required String categoryId,
  Value<String> note,
  Value<int> sortOrder,
  Value<int> isHidden,
  Value<int> scheduleEnabled,
  Value<String?> scheduleRuleJson,
  Value<String?> scheduleTimezone,
  Value<int?> startsAt,
  Value<int?> endsAt,
  Value<int> ruleVersion,
  Value<String?> scannedThroughLocalDate,
  required int createdAt,
  required int updatedAt,
  Value<int?> deletedAt,
  Value<int> revision,
  Value<int> rowid,
});
typedef $TemplatesUpdateCompanionBuilder = TemplatesCompanion Function({
  Value<String> id,
  Value<String> name,
  Value<String> templateKind,
  Value<String> transactionKind,
  Value<String> accountId,
  Value<String> currencyCode,
  Value<int> amountMinor,
  Value<String?> counterAccountId,
  Value<String?> counterCurrencyCode,
  Value<int?> counterAmountMinor,
  Value<String> categoryId,
  Value<String> note,
  Value<int> sortOrder,
  Value<int> isHidden,
  Value<int> scheduleEnabled,
  Value<String?> scheduleRuleJson,
  Value<String?> scheduleTimezone,
  Value<int?> startsAt,
  Value<int?> endsAt,
  Value<int> ruleVersion,
  Value<String?> scannedThroughLocalDate,
  Value<int> createdAt,
  Value<int> updatedAt,
  Value<int?> deletedAt,
  Value<int> revision,
  Value<int> rowid,
});

final class $TemplatesReferences
    extends BaseReferences<_$AppDatabase, Templates, Template> {
  $TemplatesReferences(super.$_db, super.$_table, super.$_typedResult);

  static TransactionCategories _categoryIdTable(_$AppDatabase db) => db
      .transactionCategories
      .createAlias('templates__category_id__transaction_categories__id');

  $TransactionCategoriesProcessedTableManager get categoryId {
    final $_column = $_itemColumn<String>('category_id')!;

    final manager = $TransactionCategoriesTableManager(
      $_db,
      $_db.transactionCategories,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_categoryIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<ScheduledOccurrences, List<ScheduledOccurrence>>
  _scheduledOccurrencesRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.scheduledOccurrences,
        aliasName: 'templates__id__scheduled_occurrences__template_id',
      );

  $ScheduledOccurrencesProcessedTableManager get scheduledOccurrencesRefs {
    final manager = $ScheduledOccurrencesTableManager(
      $_db,
      $_db.scheduledOccurrences,
    ).filter((f) => f.templateId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _scheduledOccurrencesRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<TemplateTags, List<TemplateTag>>
  _templateTagsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.templateTags,
    aliasName: 'templates__id__template_tags__template_id',
  );

  $TemplateTagsProcessedTableManager get templateTagsRefs {
    final manager = $TemplateTagsTableManager(
      $_db,
      $_db.templateTags,
    ).filter((f) => f.templateId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_templateTagsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $TemplatesFilterComposer extends Composer<_$AppDatabase, Templates> {
  $TemplatesFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get templateKind => $composableBuilder(
    column: $table.templateKind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get transactionKind => $composableBuilder(
    column: $table.transactionKind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get accountId => $composableBuilder(
    column: $table.accountId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get currencyCode => $composableBuilder(
    column: $table.currencyCode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get amountMinor => $composableBuilder(
    column: $table.amountMinor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get counterAccountId => $composableBuilder(
    column: $table.counterAccountId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get counterCurrencyCode => $composableBuilder(
    column: $table.counterCurrencyCode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get counterAmountMinor => $composableBuilder(
    column: $table.counterAmountMinor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get isHidden => $composableBuilder(
    column: $table.isHidden,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get scheduleEnabled => $composableBuilder(
    column: $table.scheduleEnabled,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get scheduleRuleJson => $composableBuilder(
    column: $table.scheduleRuleJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get scheduleTimezone => $composableBuilder(
    column: $table.scheduleTimezone,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get startsAt => $composableBuilder(
    column: $table.startsAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get endsAt => $composableBuilder(
    column: $table.endsAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get ruleVersion => $composableBuilder(
    column: $table.ruleVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get scannedThroughLocalDate => $composableBuilder(
    column: $table.scannedThroughLocalDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get revision => $composableBuilder(
    column: $table.revision,
    builder: (column) => ColumnFilters(column),
  );

  $TransactionCategoriesFilterComposer get categoryId {
    final $TransactionCategoriesFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.categoryId,
      referencedTable: $db.transactionCategories,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $TransactionCategoriesFilterComposer(
            $db: $db,
            $table: $db.transactionCategories,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> scheduledOccurrencesRefs(
    Expression<bool> Function($ScheduledOccurrencesFilterComposer f) f,
  ) {
    final $ScheduledOccurrencesFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.scheduledOccurrences,
      getReferencedColumn: (t) => t.templateId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $ScheduledOccurrencesFilterComposer(
            $db: $db,
            $table: $db.scheduledOccurrences,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> templateTagsRefs(
    Expression<bool> Function($TemplateTagsFilterComposer f) f,
  ) {
    final $TemplateTagsFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.templateTags,
      getReferencedColumn: (t) => t.templateId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $TemplateTagsFilterComposer(
            $db: $db,
            $table: $db.templateTags,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $TemplatesOrderingComposer extends Composer<_$AppDatabase, Templates> {
  $TemplatesOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get templateKind => $composableBuilder(
    column: $table.templateKind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get transactionKind => $composableBuilder(
    column: $table.transactionKind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get accountId => $composableBuilder(
    column: $table.accountId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get currencyCode => $composableBuilder(
    column: $table.currencyCode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get amountMinor => $composableBuilder(
    column: $table.amountMinor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get counterAccountId => $composableBuilder(
    column: $table.counterAccountId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get counterCurrencyCode => $composableBuilder(
    column: $table.counterCurrencyCode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get counterAmountMinor => $composableBuilder(
    column: $table.counterAmountMinor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get isHidden => $composableBuilder(
    column: $table.isHidden,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get scheduleEnabled => $composableBuilder(
    column: $table.scheduleEnabled,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get scheduleRuleJson => $composableBuilder(
    column: $table.scheduleRuleJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get scheduleTimezone => $composableBuilder(
    column: $table.scheduleTimezone,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get startsAt => $composableBuilder(
    column: $table.startsAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get endsAt => $composableBuilder(
    column: $table.endsAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get ruleVersion => $composableBuilder(
    column: $table.ruleVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get scannedThroughLocalDate => $composableBuilder(
    column: $table.scannedThroughLocalDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get revision => $composableBuilder(
    column: $table.revision,
    builder: (column) => ColumnOrderings(column),
  );

  $TransactionCategoriesOrderingComposer get categoryId {
    final $TransactionCategoriesOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.categoryId,
      referencedTable: $db.transactionCategories,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $TransactionCategoriesOrderingComposer(
            $db: $db,
            $table: $db.transactionCategories,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $TemplatesAnnotationComposer extends Composer<_$AppDatabase, Templates> {
  $TemplatesAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get templateKind => $composableBuilder(
    column: $table.templateKind,
    builder: (column) => column,
  );

  GeneratedColumn<String> get transactionKind => $composableBuilder(
    column: $table.transactionKind,
    builder: (column) => column,
  );

  GeneratedColumn<String> get accountId =>
      $composableBuilder(column: $table.accountId, builder: (column) => column);

  GeneratedColumn<String> get currencyCode => $composableBuilder(
    column: $table.currencyCode,
    builder: (column) => column,
  );

  GeneratedColumn<int> get amountMinor => $composableBuilder(
    column: $table.amountMinor,
    builder: (column) => column,
  );

  GeneratedColumn<String> get counterAccountId => $composableBuilder(
    column: $table.counterAccountId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get counterCurrencyCode => $composableBuilder(
    column: $table.counterCurrencyCode,
    builder: (column) => column,
  );

  GeneratedColumn<int> get counterAmountMinor => $composableBuilder(
    column: $table.counterAmountMinor,
    builder: (column) => column,
  );

  GeneratedColumn<String> get note =>
      $composableBuilder(column: $table.note, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<int> get isHidden =>
      $composableBuilder(column: $table.isHidden, builder: (column) => column);

  GeneratedColumn<int> get scheduleEnabled => $composableBuilder(
    column: $table.scheduleEnabled,
    builder: (column) => column,
  );

  GeneratedColumn<String> get scheduleRuleJson => $composableBuilder(
    column: $table.scheduleRuleJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get scheduleTimezone => $composableBuilder(
    column: $table.scheduleTimezone,
    builder: (column) => column,
  );

  GeneratedColumn<int> get startsAt =>
      $composableBuilder(column: $table.startsAt, builder: (column) => column);

  GeneratedColumn<int> get endsAt =>
      $composableBuilder(column: $table.endsAt, builder: (column) => column);

  GeneratedColumn<int> get ruleVersion => $composableBuilder(
    column: $table.ruleVersion,
    builder: (column) => column,
  );

  GeneratedColumn<String> get scannedThroughLocalDate => $composableBuilder(
    column: $table.scannedThroughLocalDate,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<int> get revision =>
      $composableBuilder(column: $table.revision, builder: (column) => column);

  $TransactionCategoriesAnnotationComposer get categoryId {
    final $TransactionCategoriesAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.categoryId,
      referencedTable: $db.transactionCategories,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $TransactionCategoriesAnnotationComposer(
            $db: $db,
            $table: $db.transactionCategories,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> scheduledOccurrencesRefs<T extends Object>(
    Expression<T> Function($ScheduledOccurrencesAnnotationComposer a) f,
  ) {
    final $ScheduledOccurrencesAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.scheduledOccurrences,
      getReferencedColumn: (t) => t.templateId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $ScheduledOccurrencesAnnotationComposer(
            $db: $db,
            $table: $db.scheduledOccurrences,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> templateTagsRefs<T extends Object>(
    Expression<T> Function($TemplateTagsAnnotationComposer a) f,
  ) {
    final $TemplateTagsAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.templateTags,
      getReferencedColumn: (t) => t.templateId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $TemplateTagsAnnotationComposer(
            $db: $db,
            $table: $db.templateTags,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $TemplatesTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          Templates,
          Template,
          $TemplatesFilterComposer,
          $TemplatesOrderingComposer,
          $TemplatesAnnotationComposer,
          $TemplatesCreateCompanionBuilder,
          $TemplatesUpdateCompanionBuilder,
          (Template, $TemplatesReferences),
          Template,
          PrefetchHooks Function({
            bool categoryId,
            bool scheduledOccurrencesRefs,
            bool templateTagsRefs,
          })
        > {
  $TemplatesTableManager(_$AppDatabase db, Templates table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $TemplatesFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $TemplatesOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $TemplatesAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> templateKind = const Value.absent(),
                Value<String> transactionKind = const Value.absent(),
                Value<String> accountId = const Value.absent(),
                Value<String> currencyCode = const Value.absent(),
                Value<int> amountMinor = const Value.absent(),
                Value<String?> counterAccountId = const Value.absent(),
                Value<String?> counterCurrencyCode = const Value.absent(),
                Value<int?> counterAmountMinor = const Value.absent(),
                Value<String> categoryId = const Value.absent(),
                Value<String> note = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<int> isHidden = const Value.absent(),
                Value<int> scheduleEnabled = const Value.absent(),
                Value<String?> scheduleRuleJson = const Value.absent(),
                Value<String?> scheduleTimezone = const Value.absent(),
                Value<int?> startsAt = const Value.absent(),
                Value<int?> endsAt = const Value.absent(),
                Value<int> ruleVersion = const Value.absent(),
                Value<String?> scannedThroughLocalDate = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<int> revision = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TemplatesCompanion(
                id: id,
                name: name,
                templateKind: templateKind,
                transactionKind: transactionKind,
                accountId: accountId,
                currencyCode: currencyCode,
                amountMinor: amountMinor,
                counterAccountId: counterAccountId,
                counterCurrencyCode: counterCurrencyCode,
                counterAmountMinor: counterAmountMinor,
                categoryId: categoryId,
                note: note,
                sortOrder: sortOrder,
                isHidden: isHidden,
                scheduleEnabled: scheduleEnabled,
                scheduleRuleJson: scheduleRuleJson,
                scheduleTimezone: scheduleTimezone,
                startsAt: startsAt,
                endsAt: endsAt,
                ruleVersion: ruleVersion,
                scannedThroughLocalDate: scannedThroughLocalDate,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                revision: revision,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                required String templateKind,
                required String transactionKind,
                required String accountId,
                required String currencyCode,
                required int amountMinor,
                Value<String?> counterAccountId = const Value.absent(),
                Value<String?> counterCurrencyCode = const Value.absent(),
                Value<int?> counterAmountMinor = const Value.absent(),
                required String categoryId,
                Value<String> note = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<int> isHidden = const Value.absent(),
                Value<int> scheduleEnabled = const Value.absent(),
                Value<String?> scheduleRuleJson = const Value.absent(),
                Value<String?> scheduleTimezone = const Value.absent(),
                Value<int?> startsAt = const Value.absent(),
                Value<int?> endsAt = const Value.absent(),
                Value<int> ruleVersion = const Value.absent(),
                Value<String?> scannedThroughLocalDate = const Value.absent(),
                required int createdAt,
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                Value<int> revision = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TemplatesCompanion.insert(
                id: id,
                name: name,
                templateKind: templateKind,
                transactionKind: transactionKind,
                accountId: accountId,
                currencyCode: currencyCode,
                amountMinor: amountMinor,
                counterAccountId: counterAccountId,
                counterCurrencyCode: counterCurrencyCode,
                counterAmountMinor: counterAmountMinor,
                categoryId: categoryId,
                note: note,
                sortOrder: sortOrder,
                isHidden: isHidden,
                scheduleEnabled: scheduleEnabled,
                scheduleRuleJson: scheduleRuleJson,
                scheduleTimezone: scheduleTimezone,
                startsAt: startsAt,
                endsAt: endsAt,
                ruleVersion: ruleVersion,
                scannedThroughLocalDate: scannedThroughLocalDate,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                revision: revision,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<Templates, Template>(table),
                  $TemplatesReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                categoryId = false,
                scheduledOccurrencesRefs = false,
                templateTagsRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (scheduledOccurrencesRefs) db.scheduledOccurrences,
                    if (templateTagsRefs) db.templateTags,
                  ],
                  addJoins:
                      <
                        T extends TableManagerState<
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic
                        >
                      >(state) {
                        if (categoryId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.categoryId,
                            referencedTable: $TemplatesReferences
                                ._categoryIdTable(db),
                            referencedColumn: $TemplatesReferences
                                ._categoryIdTable(db)
                                .id,
                          ) as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (scheduledOccurrencesRefs)
                        await $_getPrefetchedDataByColumns<
                          Template,
                          Templates,
                          ScheduledOccurrence,
                          ScheduledOccurrences
                        >(
                          currentTable: table,
                          referencedTable: $TemplatesReferences
                              ._scheduledOccurrencesRefsTable(db),
                          managerFromTypedResult: (p0) => $TemplatesReferences(
                            db,
                            table,
                            p0,
                          ).scheduledOccurrencesRefs,
                          currentColumn: 'id',
                          referencedColumn: 'template_id',
                          typedResults: items,
                        ),
                      if (templateTagsRefs)
                        await $_getPrefetchedDataByColumns<
                          Template,
                          Templates,
                          TemplateTag,
                          TemplateTags
                        >(
                          currentTable: table,
                          referencedTable: $TemplatesReferences
                              ._templateTagsRefsTable(db),
                          managerFromTypedResult: (p0) => $TemplatesReferences(
                            db,
                            table,
                            p0,
                          ).templateTagsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'template_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $TemplatesProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      Templates,
      Template,
      $TemplatesFilterComposer,
      $TemplatesOrderingComposer,
      $TemplatesAnnotationComposer,
      $TemplatesCreateCompanionBuilder,
      $TemplatesUpdateCompanionBuilder,
      (Template, $TemplatesReferences),
      Template,
      PrefetchHooks Function({
        bool categoryId,
        bool scheduledOccurrencesRefs,
        bool templateTagsRefs,
      })
    >;
typedef $ScheduledOccurrencesCreateCompanionBuilder =
    ScheduledOccurrencesCompanion Function({
      required String id,
      required String templateId,
      required String scheduledLocalDate,
      Value<String> slotKey,
      required int scheduledAt,
      required String timezoneName,
      required int ruleVersion,
      Value<String> status,
      Value<int> attemptCount,
      Value<String?> lastErrorCode,
      required int createdAt,
      required int updatedAt,
      Value<int?> deletedAt,
      Value<int> revision,
      Value<int> rowid,
    });
typedef $ScheduledOccurrencesUpdateCompanionBuilder =
    ScheduledOccurrencesCompanion Function({
      Value<String> id,
      Value<String> templateId,
      Value<String> scheduledLocalDate,
      Value<String> slotKey,
      Value<int> scheduledAt,
      Value<String> timezoneName,
      Value<int> ruleVersion,
      Value<String> status,
      Value<int> attemptCount,
      Value<String?> lastErrorCode,
      Value<int> createdAt,
      Value<int> updatedAt,
      Value<int?> deletedAt,
      Value<int> revision,
      Value<int> rowid,
    });

final class $ScheduledOccurrencesReferences
    extends
        BaseReferences<
          _$AppDatabase,
          ScheduledOccurrences,
          ScheduledOccurrence
        > {
  $ScheduledOccurrencesReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static Templates _templateIdTable(_$AppDatabase db) => db.templates
      .createAlias('scheduled_occurrences__template_id__templates__id');

  $TemplatesProcessedTableManager get templateId {
    final $_column = $_itemColumn<String>('template_id')!;

    final manager = $TemplatesTableManager(
      $_db,
      $_db.templates,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_templateIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<Transactions, List<Transaction>>
  _transactionsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.transactions,
    aliasName:
        'scheduled_occurrences__id__transactions__scheduled_occurrence_id',
  );

  $TransactionsProcessedTableManager get transactionsRefs {
    final manager = $TransactionsTableManager($_db, $_db.transactions).filter(
      (f) => f.scheduledOccurrenceId.id.sqlEquals($_itemColumn<String>('id')!),
    );

    final cache = $_typedResult.readTableOrNull(_transactionsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $ScheduledOccurrencesFilterComposer
    extends Composer<_$AppDatabase, ScheduledOccurrences> {
  $ScheduledOccurrencesFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get scheduledLocalDate => $composableBuilder(
    column: $table.scheduledLocalDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get slotKey => $composableBuilder(
    column: $table.slotKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get scheduledAt => $composableBuilder(
    column: $table.scheduledAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get timezoneName => $composableBuilder(
    column: $table.timezoneName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get ruleVersion => $composableBuilder(
    column: $table.ruleVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get attemptCount => $composableBuilder(
    column: $table.attemptCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastErrorCode => $composableBuilder(
    column: $table.lastErrorCode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get revision => $composableBuilder(
    column: $table.revision,
    builder: (column) => ColumnFilters(column),
  );

  $TemplatesFilterComposer get templateId {
    final $TemplatesFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.templateId,
      referencedTable: $db.templates,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $TemplatesFilterComposer(
            $db: $db,
            $table: $db.templates,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> transactionsRefs(
    Expression<bool> Function($TransactionsFilterComposer f) f,
  ) {
    final $TransactionsFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.transactions,
      getReferencedColumn: (t) => t.scheduledOccurrenceId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $TransactionsFilterComposer(
            $db: $db,
            $table: $db.transactions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $ScheduledOccurrencesOrderingComposer
    extends Composer<_$AppDatabase, ScheduledOccurrences> {
  $ScheduledOccurrencesOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get scheduledLocalDate => $composableBuilder(
    column: $table.scheduledLocalDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get slotKey => $composableBuilder(
    column: $table.slotKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get scheduledAt => $composableBuilder(
    column: $table.scheduledAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get timezoneName => $composableBuilder(
    column: $table.timezoneName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get ruleVersion => $composableBuilder(
    column: $table.ruleVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get attemptCount => $composableBuilder(
    column: $table.attemptCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastErrorCode => $composableBuilder(
    column: $table.lastErrorCode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get revision => $composableBuilder(
    column: $table.revision,
    builder: (column) => ColumnOrderings(column),
  );

  $TemplatesOrderingComposer get templateId {
    final $TemplatesOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.templateId,
      referencedTable: $db.templates,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $TemplatesOrderingComposer(
            $db: $db,
            $table: $db.templates,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $ScheduledOccurrencesAnnotationComposer
    extends Composer<_$AppDatabase, ScheduledOccurrences> {
  $ScheduledOccurrencesAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get scheduledLocalDate => $composableBuilder(
    column: $table.scheduledLocalDate,
    builder: (column) => column,
  );

  GeneratedColumn<String> get slotKey =>
      $composableBuilder(column: $table.slotKey, builder: (column) => column);

  GeneratedColumn<int> get scheduledAt => $composableBuilder(
    column: $table.scheduledAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get timezoneName => $composableBuilder(
    column: $table.timezoneName,
    builder: (column) => column,
  );

  GeneratedColumn<int> get ruleVersion => $composableBuilder(
    column: $table.ruleVersion,
    builder: (column) => column,
  );

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<int> get attemptCount => $composableBuilder(
    column: $table.attemptCount,
    builder: (column) => column,
  );

  GeneratedColumn<String> get lastErrorCode => $composableBuilder(
    column: $table.lastErrorCode,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<int> get revision =>
      $composableBuilder(column: $table.revision, builder: (column) => column);

  $TemplatesAnnotationComposer get templateId {
    final $TemplatesAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.templateId,
      referencedTable: $db.templates,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $TemplatesAnnotationComposer(
            $db: $db,
            $table: $db.templates,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> transactionsRefs<T extends Object>(
    Expression<T> Function($TransactionsAnnotationComposer a) f,
  ) {
    final $TransactionsAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.transactions,
      getReferencedColumn: (t) => t.scheduledOccurrenceId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $TransactionsAnnotationComposer(
            $db: $db,
            $table: $db.transactions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $ScheduledOccurrencesTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          ScheduledOccurrences,
          ScheduledOccurrence,
          $ScheduledOccurrencesFilterComposer,
          $ScheduledOccurrencesOrderingComposer,
          $ScheduledOccurrencesAnnotationComposer,
          $ScheduledOccurrencesCreateCompanionBuilder,
          $ScheduledOccurrencesUpdateCompanionBuilder,
          (ScheduledOccurrence, $ScheduledOccurrencesReferences),
          ScheduledOccurrence,
          PrefetchHooks Function({bool templateId, bool transactionsRefs})
        > {
  $ScheduledOccurrencesTableManager(
    _$AppDatabase db,
    ScheduledOccurrences table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $ScheduledOccurrencesFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $ScheduledOccurrencesOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $ScheduledOccurrencesAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> templateId = const Value.absent(),
                Value<String> scheduledLocalDate = const Value.absent(),
                Value<String> slotKey = const Value.absent(),
                Value<int> scheduledAt = const Value.absent(),
                Value<String> timezoneName = const Value.absent(),
                Value<int> ruleVersion = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<int> attemptCount = const Value.absent(),
                Value<String?> lastErrorCode = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<int> revision = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ScheduledOccurrencesCompanion(
                id: id,
                templateId: templateId,
                scheduledLocalDate: scheduledLocalDate,
                slotKey: slotKey,
                scheduledAt: scheduledAt,
                timezoneName: timezoneName,
                ruleVersion: ruleVersion,
                status: status,
                attemptCount: attemptCount,
                lastErrorCode: lastErrorCode,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                revision: revision,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String templateId,
                required String scheduledLocalDate,
                Value<String> slotKey = const Value.absent(),
                required int scheduledAt,
                required String timezoneName,
                required int ruleVersion,
                Value<String> status = const Value.absent(),
                Value<int> attemptCount = const Value.absent(),
                Value<String?> lastErrorCode = const Value.absent(),
                required int createdAt,
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                Value<int> revision = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ScheduledOccurrencesCompanion.insert(
                id: id,
                templateId: templateId,
                scheduledLocalDate: scheduledLocalDate,
                slotKey: slotKey,
                scheduledAt: scheduledAt,
                timezoneName: timezoneName,
                ruleVersion: ruleVersion,
                status: status,
                attemptCount: attemptCount,
                lastErrorCode: lastErrorCode,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                revision: revision,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<ScheduledOccurrences, ScheduledOccurrence>(table),
                  $ScheduledOccurrencesReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({templateId = false, transactionsRefs = false}) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (transactionsRefs) db.transactions,
                  ],
                  addJoins:
                      <
                        T extends TableManagerState<
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic
                        >
                      >(state) {
                        if (templateId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.templateId,
                            referencedTable: $ScheduledOccurrencesReferences
                                ._templateIdTable(db),
                            referencedColumn: $ScheduledOccurrencesReferences
                                ._templateIdTable(db)
                                .id,
                          ) as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (transactionsRefs)
                        await $_getPrefetchedDataByColumns<
                          ScheduledOccurrence,
                          ScheduledOccurrences,
                          Transaction,
                          Transactions
                        >(
                          currentTable: table,
                          referencedTable: $ScheduledOccurrencesReferences
                              ._transactionsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $ScheduledOccurrencesReferences(
                                db,
                                table,
                                p0,
                              ).transactionsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'scheduled_occurrence_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $ScheduledOccurrencesProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      ScheduledOccurrences,
      ScheduledOccurrence,
      $ScheduledOccurrencesFilterComposer,
      $ScheduledOccurrencesOrderingComposer,
      $ScheduledOccurrencesAnnotationComposer,
      $ScheduledOccurrencesCreateCompanionBuilder,
      $ScheduledOccurrencesUpdateCompanionBuilder,
      (ScheduledOccurrence, $ScheduledOccurrencesReferences),
      ScheduledOccurrence,
      PrefetchHooks Function({bool templateId, bool transactionsRefs})
    >;
typedef $TransactionsCreateCompanionBuilder = TransactionsCompanion Function({
  required String id,
  required String kind,
  required String accountId,
  required String currencyCode,
  required int amountMinor,
  Value<String?> counterAccountId,
  Value<String?> counterCurrencyCode,
  Value<int?> counterAmountMinor,
  Value<String?> categoryId,
  required int occurredAt,
  required int utcOffsetMinutes,
  Value<String> note,
  Value<int> hideAmount,
  Value<String?> scheduledOccurrenceId,
  required String creationHash,
  required int createdAt,
  required int updatedAt,
  Value<int?> deletedAt,
  Value<int> revision,
  Value<int> rowid,
});
typedef $TransactionsUpdateCompanionBuilder = TransactionsCompanion Function({
  Value<String> id,
  Value<String> kind,
  Value<String> accountId,
  Value<String> currencyCode,
  Value<int> amountMinor,
  Value<String?> counterAccountId,
  Value<String?> counterCurrencyCode,
  Value<int?> counterAmountMinor,
  Value<String?> categoryId,
  Value<int> occurredAt,
  Value<int> utcOffsetMinutes,
  Value<String> note,
  Value<int> hideAmount,
  Value<String?> scheduledOccurrenceId,
  Value<String> creationHash,
  Value<int> createdAt,
  Value<int> updatedAt,
  Value<int?> deletedAt,
  Value<int> revision,
  Value<int> rowid,
});

final class $TransactionsReferences
    extends BaseReferences<_$AppDatabase, Transactions, Transaction> {
  $TransactionsReferences(super.$_db, super.$_table, super.$_typedResult);

  static TransactionCategories _categoryIdTable(_$AppDatabase db) => db
      .transactionCategories
      .createAlias('transactions__category_id__transaction_categories__id');

  $TransactionCategoriesProcessedTableManager? get categoryId {
    final $_column = $_itemColumn<String>('category_id');
    if ($_column == null) return null;
    final manager = $TransactionCategoriesTableManager(
      $_db,
      $_db.transactionCategories,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_categoryIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static ScheduledOccurrences _scheduledOccurrenceIdTable(_$AppDatabase db) =>
      db.scheduledOccurrences.createAlias(
        'transactions__scheduled_occurrence_id__scheduled_occurrences__id',
      );

  $ScheduledOccurrencesProcessedTableManager? get scheduledOccurrenceId {
    final $_column = $_itemColumn<String>('scheduled_occurrence_id');
    if ($_column == null) return null;
    final manager = $ScheduledOccurrencesTableManager(
      $_db,
      $_db.scheduledOccurrences,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(
      _scheduledOccurrenceIdTable($_db),
    );
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<TransactionTags, List<TransactionTag>>
  _transactionTagsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.transactionTags,
    aliasName: 'transactions__id__transaction_tags__transaction_id',
  );

  $TransactionTagsProcessedTableManager get transactionTagsRefs {
    final manager = $TransactionTagsTableManager(
      $_db,
      $_db.transactionTags,
    ).filter((f) => f.transactionId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _transactionTagsRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $TransactionsFilterComposer
    extends Composer<_$AppDatabase, Transactions> {
  $TransactionsFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get accountId => $composableBuilder(
    column: $table.accountId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get currencyCode => $composableBuilder(
    column: $table.currencyCode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get amountMinor => $composableBuilder(
    column: $table.amountMinor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get counterAccountId => $composableBuilder(
    column: $table.counterAccountId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get counterCurrencyCode => $composableBuilder(
    column: $table.counterCurrencyCode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get counterAmountMinor => $composableBuilder(
    column: $table.counterAmountMinor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get occurredAt => $composableBuilder(
    column: $table.occurredAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get utcOffsetMinutes => $composableBuilder(
    column: $table.utcOffsetMinutes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get hideAmount => $composableBuilder(
    column: $table.hideAmount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get creationHash => $composableBuilder(
    column: $table.creationHash,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get revision => $composableBuilder(
    column: $table.revision,
    builder: (column) => ColumnFilters(column),
  );

  $TransactionCategoriesFilterComposer get categoryId {
    final $TransactionCategoriesFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.categoryId,
      referencedTable: $db.transactionCategories,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $TransactionCategoriesFilterComposer(
            $db: $db,
            $table: $db.transactionCategories,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $ScheduledOccurrencesFilterComposer get scheduledOccurrenceId {
    final $ScheduledOccurrencesFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.scheduledOccurrenceId,
      referencedTable: $db.scheduledOccurrences,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $ScheduledOccurrencesFilterComposer(
            $db: $db,
            $table: $db.scheduledOccurrences,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> transactionTagsRefs(
    Expression<bool> Function($TransactionTagsFilterComposer f) f,
  ) {
    final $TransactionTagsFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.transactionTags,
      getReferencedColumn: (t) => t.transactionId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $TransactionTagsFilterComposer(
            $db: $db,
            $table: $db.transactionTags,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $TransactionsOrderingComposer
    extends Composer<_$AppDatabase, Transactions> {
  $TransactionsOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get accountId => $composableBuilder(
    column: $table.accountId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get currencyCode => $composableBuilder(
    column: $table.currencyCode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get amountMinor => $composableBuilder(
    column: $table.amountMinor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get counterAccountId => $composableBuilder(
    column: $table.counterAccountId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get counterCurrencyCode => $composableBuilder(
    column: $table.counterCurrencyCode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get counterAmountMinor => $composableBuilder(
    column: $table.counterAmountMinor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get occurredAt => $composableBuilder(
    column: $table.occurredAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get utcOffsetMinutes => $composableBuilder(
    column: $table.utcOffsetMinutes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get hideAmount => $composableBuilder(
    column: $table.hideAmount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get creationHash => $composableBuilder(
    column: $table.creationHash,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get revision => $composableBuilder(
    column: $table.revision,
    builder: (column) => ColumnOrderings(column),
  );

  $TransactionCategoriesOrderingComposer get categoryId {
    final $TransactionCategoriesOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.categoryId,
      referencedTable: $db.transactionCategories,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $TransactionCategoriesOrderingComposer(
            $db: $db,
            $table: $db.transactionCategories,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $ScheduledOccurrencesOrderingComposer get scheduledOccurrenceId {
    final $ScheduledOccurrencesOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.scheduledOccurrenceId,
      referencedTable: $db.scheduledOccurrences,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $ScheduledOccurrencesOrderingComposer(
            $db: $db,
            $table: $db.scheduledOccurrences,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $TransactionsAnnotationComposer
    extends Composer<_$AppDatabase, Transactions> {
  $TransactionsAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get accountId =>
      $composableBuilder(column: $table.accountId, builder: (column) => column);

  GeneratedColumn<String> get currencyCode => $composableBuilder(
    column: $table.currencyCode,
    builder: (column) => column,
  );

  GeneratedColumn<int> get amountMinor => $composableBuilder(
    column: $table.amountMinor,
    builder: (column) => column,
  );

  GeneratedColumn<String> get counterAccountId => $composableBuilder(
    column: $table.counterAccountId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get counterCurrencyCode => $composableBuilder(
    column: $table.counterCurrencyCode,
    builder: (column) => column,
  );

  GeneratedColumn<int> get counterAmountMinor => $composableBuilder(
    column: $table.counterAmountMinor,
    builder: (column) => column,
  );

  GeneratedColumn<int> get occurredAt => $composableBuilder(
    column: $table.occurredAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get utcOffsetMinutes => $composableBuilder(
    column: $table.utcOffsetMinutes,
    builder: (column) => column,
  );

  GeneratedColumn<String> get note =>
      $composableBuilder(column: $table.note, builder: (column) => column);

  GeneratedColumn<int> get hideAmount => $composableBuilder(
    column: $table.hideAmount,
    builder: (column) => column,
  );

  GeneratedColumn<String> get creationHash => $composableBuilder(
    column: $table.creationHash,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<int> get revision =>
      $composableBuilder(column: $table.revision, builder: (column) => column);

  $TransactionCategoriesAnnotationComposer get categoryId {
    final $TransactionCategoriesAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.categoryId,
      referencedTable: $db.transactionCategories,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $TransactionCategoriesAnnotationComposer(
            $db: $db,
            $table: $db.transactionCategories,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $ScheduledOccurrencesAnnotationComposer get scheduledOccurrenceId {
    final $ScheduledOccurrencesAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.scheduledOccurrenceId,
      referencedTable: $db.scheduledOccurrences,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $ScheduledOccurrencesAnnotationComposer(
            $db: $db,
            $table: $db.scheduledOccurrences,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> transactionTagsRefs<T extends Object>(
    Expression<T> Function($TransactionTagsAnnotationComposer a) f,
  ) {
    final $TransactionTagsAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.transactionTags,
      getReferencedColumn: (t) => t.transactionId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $TransactionTagsAnnotationComposer(
            $db: $db,
            $table: $db.transactionTags,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $TransactionsTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          Transactions,
          Transaction,
          $TransactionsFilterComposer,
          $TransactionsOrderingComposer,
          $TransactionsAnnotationComposer,
          $TransactionsCreateCompanionBuilder,
          $TransactionsUpdateCompanionBuilder,
          (Transaction, $TransactionsReferences),
          Transaction,
          PrefetchHooks Function({
            bool categoryId,
            bool scheduledOccurrenceId,
            bool transactionTagsRefs,
          })
        > {
  $TransactionsTableManager(_$AppDatabase db, Transactions table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $TransactionsFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $TransactionsOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $TransactionsAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String> accountId = const Value.absent(),
                Value<String> currencyCode = const Value.absent(),
                Value<int> amountMinor = const Value.absent(),
                Value<String?> counterAccountId = const Value.absent(),
                Value<String?> counterCurrencyCode = const Value.absent(),
                Value<int?> counterAmountMinor = const Value.absent(),
                Value<String?> categoryId = const Value.absent(),
                Value<int> occurredAt = const Value.absent(),
                Value<int> utcOffsetMinutes = const Value.absent(),
                Value<String> note = const Value.absent(),
                Value<int> hideAmount = const Value.absent(),
                Value<String?> scheduledOccurrenceId = const Value.absent(),
                Value<String> creationHash = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<int> revision = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TransactionsCompanion(
                id: id,
                kind: kind,
                accountId: accountId,
                currencyCode: currencyCode,
                amountMinor: amountMinor,
                counterAccountId: counterAccountId,
                counterCurrencyCode: counterCurrencyCode,
                counterAmountMinor: counterAmountMinor,
                categoryId: categoryId,
                occurredAt: occurredAt,
                utcOffsetMinutes: utcOffsetMinutes,
                note: note,
                hideAmount: hideAmount,
                scheduledOccurrenceId: scheduledOccurrenceId,
                creationHash: creationHash,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                revision: revision,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String kind,
                required String accountId,
                required String currencyCode,
                required int amountMinor,
                Value<String?> counterAccountId = const Value.absent(),
                Value<String?> counterCurrencyCode = const Value.absent(),
                Value<int?> counterAmountMinor = const Value.absent(),
                Value<String?> categoryId = const Value.absent(),
                required int occurredAt,
                required int utcOffsetMinutes,
                Value<String> note = const Value.absent(),
                Value<int> hideAmount = const Value.absent(),
                Value<String?> scheduledOccurrenceId = const Value.absent(),
                required String creationHash,
                required int createdAt,
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                Value<int> revision = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TransactionsCompanion.insert(
                id: id,
                kind: kind,
                accountId: accountId,
                currencyCode: currencyCode,
                amountMinor: amountMinor,
                counterAccountId: counterAccountId,
                counterCurrencyCode: counterCurrencyCode,
                counterAmountMinor: counterAmountMinor,
                categoryId: categoryId,
                occurredAt: occurredAt,
                utcOffsetMinutes: utcOffsetMinutes,
                note: note,
                hideAmount: hideAmount,
                scheduledOccurrenceId: scheduledOccurrenceId,
                creationHash: creationHash,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                revision: revision,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<Transactions, Transaction>(table),
                  $TransactionsReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                categoryId = false,
                scheduledOccurrenceId = false,
                transactionTagsRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (transactionTagsRefs) db.transactionTags,
                  ],
                  addJoins:
                      <
                        T extends TableManagerState<
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic
                        >
                      >(state) {
                        if (categoryId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.categoryId,
                            referencedTable: $TransactionsReferences
                                ._categoryIdTable(db),
                            referencedColumn: $TransactionsReferences
                                ._categoryIdTable(db)
                                .id,
                          ) as T;
                        }
                        if (scheduledOccurrenceId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.scheduledOccurrenceId,
                            referencedTable: $TransactionsReferences
                                ._scheduledOccurrenceIdTable(db),
                            referencedColumn: $TransactionsReferences
                                ._scheduledOccurrenceIdTable(db)
                                .id,
                          ) as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (transactionTagsRefs)
                        await $_getPrefetchedDataByColumns<
                          Transaction,
                          Transactions,
                          TransactionTag,
                          TransactionTags
                        >(
                          currentTable: table,
                          referencedTable: $TransactionsReferences
                              ._transactionTagsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $TransactionsReferences(
                                db,
                                table,
                                p0,
                              ).transactionTagsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'transaction_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $TransactionsProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      Transactions,
      Transaction,
      $TransactionsFilterComposer,
      $TransactionsOrderingComposer,
      $TransactionsAnnotationComposer,
      $TransactionsCreateCompanionBuilder,
      $TransactionsUpdateCompanionBuilder,
      (Transaction, $TransactionsReferences),
      Transaction,
      PrefetchHooks Function({
        bool categoryId,
        bool scheduledOccurrenceId,
        bool transactionTagsRefs,
      })
    >;
typedef $TransactionTagsCreateCompanionBuilder =
    TransactionTagsCompanion Function({
      required String id,
      required String transactionId,
      required String tagId,
      required int createdAt,
      required int updatedAt,
      Value<int?> deletedAt,
      Value<int> revision,
      Value<int> rowid,
    });
typedef $TransactionTagsUpdateCompanionBuilder =
    TransactionTagsCompanion Function({
      Value<String> id,
      Value<String> transactionId,
      Value<String> tagId,
      Value<int> createdAt,
      Value<int> updatedAt,
      Value<int?> deletedAt,
      Value<int> revision,
      Value<int> rowid,
    });

final class $TransactionTagsReferences
    extends BaseReferences<_$AppDatabase, TransactionTags, TransactionTag> {
  $TransactionTagsReferences(super.$_db, super.$_table, super.$_typedResult);

  static Transactions _transactionIdTable(_$AppDatabase db) => db.transactions
      .createAlias('transaction_tags__transaction_id__transactions__id');

  $TransactionsProcessedTableManager get transactionId {
    final $_column = $_itemColumn<String>('transaction_id')!;

    final manager = $TransactionsTableManager(
      $_db,
      $_db.transactions,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_transactionIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static Tags _tagIdTable(_$AppDatabase db) =>
      db.tags.createAlias('transaction_tags__tag_id__tags__id');

  $TagsProcessedTableManager get tagId {
    final $_column = $_itemColumn<String>('tag_id')!;

    final manager = $TagsTableManager(
      $_db,
      $_db.tags,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_tagIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $TransactionTagsFilterComposer
    extends Composer<_$AppDatabase, TransactionTags> {
  $TransactionTagsFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get revision => $composableBuilder(
    column: $table.revision,
    builder: (column) => ColumnFilters(column),
  );

  $TransactionsFilterComposer get transactionId {
    final $TransactionsFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.transactionId,
      referencedTable: $db.transactions,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $TransactionsFilterComposer(
            $db: $db,
            $table: $db.transactions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $TagsFilterComposer get tagId {
    final $TagsFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.tagId,
      referencedTable: $db.tags,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $TagsFilterComposer(
            $db: $db,
            $table: $db.tags,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $TransactionTagsOrderingComposer
    extends Composer<_$AppDatabase, TransactionTags> {
  $TransactionTagsOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get revision => $composableBuilder(
    column: $table.revision,
    builder: (column) => ColumnOrderings(column),
  );

  $TransactionsOrderingComposer get transactionId {
    final $TransactionsOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.transactionId,
      referencedTable: $db.transactions,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $TransactionsOrderingComposer(
            $db: $db,
            $table: $db.transactions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $TagsOrderingComposer get tagId {
    final $TagsOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.tagId,
      referencedTable: $db.tags,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $TagsOrderingComposer(
            $db: $db,
            $table: $db.tags,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $TransactionTagsAnnotationComposer
    extends Composer<_$AppDatabase, TransactionTags> {
  $TransactionTagsAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<int> get revision =>
      $composableBuilder(column: $table.revision, builder: (column) => column);

  $TransactionsAnnotationComposer get transactionId {
    final $TransactionsAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.transactionId,
      referencedTable: $db.transactions,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $TransactionsAnnotationComposer(
            $db: $db,
            $table: $db.transactions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $TagsAnnotationComposer get tagId {
    final $TagsAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.tagId,
      referencedTable: $db.tags,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $TagsAnnotationComposer(
            $db: $db,
            $table: $db.tags,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $TransactionTagsTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          TransactionTags,
          TransactionTag,
          $TransactionTagsFilterComposer,
          $TransactionTagsOrderingComposer,
          $TransactionTagsAnnotationComposer,
          $TransactionTagsCreateCompanionBuilder,
          $TransactionTagsUpdateCompanionBuilder,
          (TransactionTag, $TransactionTagsReferences),
          TransactionTag,
          PrefetchHooks Function({bool transactionId, bool tagId})
        > {
  $TransactionTagsTableManager(_$AppDatabase db, TransactionTags table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $TransactionTagsFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $TransactionTagsOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $TransactionTagsAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> transactionId = const Value.absent(),
                Value<String> tagId = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<int> revision = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TransactionTagsCompanion(
                id: id,
                transactionId: transactionId,
                tagId: tagId,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                revision: revision,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String transactionId,
                required String tagId,
                required int createdAt,
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                Value<int> revision = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TransactionTagsCompanion.insert(
                id: id,
                transactionId: transactionId,
                tagId: tagId,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                revision: revision,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<TransactionTags, TransactionTag>(table),
                  $TransactionTagsReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({transactionId = false, tagId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (transactionId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.transactionId,
                        referencedTable: $TransactionTagsReferences
                            ._transactionIdTable(db),
                        referencedColumn: $TransactionTagsReferences
                            ._transactionIdTable(db)
                            .id,
                      ) as T;
                    }
                    if (tagId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.tagId,
                        referencedTable: $TransactionTagsReferences._tagIdTable(
                          db,
                        ),
                        referencedColumn: $TransactionTagsReferences
                            ._tagIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $TransactionTagsProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      TransactionTags,
      TransactionTag,
      $TransactionTagsFilterComposer,
      $TransactionTagsOrderingComposer,
      $TransactionTagsAnnotationComposer,
      $TransactionTagsCreateCompanionBuilder,
      $TransactionTagsUpdateCompanionBuilder,
      (TransactionTag, $TransactionTagsReferences),
      TransactionTag,
      PrefetchHooks Function({bool transactionId, bool tagId})
    >;
typedef $TemplateTagsCreateCompanionBuilder = TemplateTagsCompanion Function({
  required String id,
  required String templateId,
  required String tagId,
  required int createdAt,
  required int updatedAt,
  Value<int?> deletedAt,
  Value<int> revision,
  Value<int> rowid,
});
typedef $TemplateTagsUpdateCompanionBuilder = TemplateTagsCompanion Function({
  Value<String> id,
  Value<String> templateId,
  Value<String> tagId,
  Value<int> createdAt,
  Value<int> updatedAt,
  Value<int?> deletedAt,
  Value<int> revision,
  Value<int> rowid,
});

final class $TemplateTagsReferences
    extends BaseReferences<_$AppDatabase, TemplateTags, TemplateTag> {
  $TemplateTagsReferences(super.$_db, super.$_table, super.$_typedResult);

  static Templates _templateIdTable(_$AppDatabase db) =>
      db.templates.createAlias('template_tags__template_id__templates__id');

  $TemplatesProcessedTableManager get templateId {
    final $_column = $_itemColumn<String>('template_id')!;

    final manager = $TemplatesTableManager(
      $_db,
      $_db.templates,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_templateIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static Tags _tagIdTable(_$AppDatabase db) =>
      db.tags.createAlias('template_tags__tag_id__tags__id');

  $TagsProcessedTableManager get tagId {
    final $_column = $_itemColumn<String>('tag_id')!;

    final manager = $TagsTableManager(
      $_db,
      $_db.tags,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_tagIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $TemplateTagsFilterComposer
    extends Composer<_$AppDatabase, TemplateTags> {
  $TemplateTagsFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get revision => $composableBuilder(
    column: $table.revision,
    builder: (column) => ColumnFilters(column),
  );

  $TemplatesFilterComposer get templateId {
    final $TemplatesFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.templateId,
      referencedTable: $db.templates,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $TemplatesFilterComposer(
            $db: $db,
            $table: $db.templates,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $TagsFilterComposer get tagId {
    final $TagsFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.tagId,
      referencedTable: $db.tags,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $TagsFilterComposer(
            $db: $db,
            $table: $db.tags,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $TemplateTagsOrderingComposer
    extends Composer<_$AppDatabase, TemplateTags> {
  $TemplateTagsOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get revision => $composableBuilder(
    column: $table.revision,
    builder: (column) => ColumnOrderings(column),
  );

  $TemplatesOrderingComposer get templateId {
    final $TemplatesOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.templateId,
      referencedTable: $db.templates,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $TemplatesOrderingComposer(
            $db: $db,
            $table: $db.templates,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $TagsOrderingComposer get tagId {
    final $TagsOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.tagId,
      referencedTable: $db.tags,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $TagsOrderingComposer(
            $db: $db,
            $table: $db.tags,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $TemplateTagsAnnotationComposer
    extends Composer<_$AppDatabase, TemplateTags> {
  $TemplateTagsAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<int> get revision =>
      $composableBuilder(column: $table.revision, builder: (column) => column);

  $TemplatesAnnotationComposer get templateId {
    final $TemplatesAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.templateId,
      referencedTable: $db.templates,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $TemplatesAnnotationComposer(
            $db: $db,
            $table: $db.templates,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $TagsAnnotationComposer get tagId {
    final $TagsAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.tagId,
      referencedTable: $db.tags,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $TagsAnnotationComposer(
            $db: $db,
            $table: $db.tags,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $TemplateTagsTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          TemplateTags,
          TemplateTag,
          $TemplateTagsFilterComposer,
          $TemplateTagsOrderingComposer,
          $TemplateTagsAnnotationComposer,
          $TemplateTagsCreateCompanionBuilder,
          $TemplateTagsUpdateCompanionBuilder,
          (TemplateTag, $TemplateTagsReferences),
          TemplateTag,
          PrefetchHooks Function({bool templateId, bool tagId})
        > {
  $TemplateTagsTableManager(_$AppDatabase db, TemplateTags table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $TemplateTagsFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $TemplateTagsOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $TemplateTagsAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> templateId = const Value.absent(),
                Value<String> tagId = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<int> revision = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TemplateTagsCompanion(
                id: id,
                templateId: templateId,
                tagId: tagId,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                revision: revision,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String templateId,
                required String tagId,
                required int createdAt,
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                Value<int> revision = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TemplateTagsCompanion.insert(
                id: id,
                templateId: templateId,
                tagId: tagId,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                revision: revision,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<TemplateTags, TemplateTag>(table),
                  $TemplateTagsReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({templateId = false, tagId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (templateId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.templateId,
                        referencedTable: $TemplateTagsReferences
                            ._templateIdTable(db),
                        referencedColumn: $TemplateTagsReferences
                            ._templateIdTable(db)
                            .id,
                      ) as T;
                    }
                    if (tagId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.tagId,
                        referencedTable: $TemplateTagsReferences._tagIdTable(
                          db,
                        ),
                        referencedColumn: $TemplateTagsReferences
                            ._tagIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $TemplateTagsProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      TemplateTags,
      TemplateTag,
      $TemplateTagsFilterComposer,
      $TemplateTagsOrderingComposer,
      $TemplateTagsAnnotationComposer,
      $TemplateTagsCreateCompanionBuilder,
      $TemplateTagsUpdateCompanionBuilder,
      (TemplateTag, $TemplateTagsReferences),
      TemplateTag,
      PrefetchHooks Function({bool templateId, bool tagId})
    >;
typedef $AccountBalanceProjectionsCreateCompanionBuilder =
    AccountBalanceProjectionsCompanion Function({
      required String accountId,
      Value<int> balanceMinor,
      required int calculatedAt,
      Value<int> rowid,
    });
typedef $AccountBalanceProjectionsUpdateCompanionBuilder =
    AccountBalanceProjectionsCompanion Function({
      Value<String> accountId,
      Value<int> balanceMinor,
      Value<int> calculatedAt,
      Value<int> rowid,
    });

final class $AccountBalanceProjectionsReferences
    extends
        BaseReferences<
          _$AppDatabase,
          AccountBalanceProjections,
          AccountBalanceProjection
        > {
  $AccountBalanceProjectionsReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static Accounts _accountIdTable(_$AppDatabase db) => db.accounts.createAlias(
    'account_balance_projections__account_id__accounts__id',
  );

  $AccountsProcessedTableManager get accountId {
    final $_column = $_itemColumn<String>('account_id')!;

    final manager = $AccountsTableManager(
      $_db,
      $_db.accounts,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_accountIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $AccountBalanceProjectionsFilterComposer
    extends Composer<_$AppDatabase, AccountBalanceProjections> {
  $AccountBalanceProjectionsFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get balanceMinor => $composableBuilder(
    column: $table.balanceMinor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get calculatedAt => $composableBuilder(
    column: $table.calculatedAt,
    builder: (column) => ColumnFilters(column),
  );

  $AccountsFilterComposer get accountId {
    final $AccountsFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.accountId,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $AccountsFilterComposer(
            $db: $db,
            $table: $db.accounts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $AccountBalanceProjectionsOrderingComposer
    extends Composer<_$AppDatabase, AccountBalanceProjections> {
  $AccountBalanceProjectionsOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get balanceMinor => $composableBuilder(
    column: $table.balanceMinor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get calculatedAt => $composableBuilder(
    column: $table.calculatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  $AccountsOrderingComposer get accountId {
    final $AccountsOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.accountId,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $AccountsOrderingComposer(
            $db: $db,
            $table: $db.accounts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $AccountBalanceProjectionsAnnotationComposer
    extends Composer<_$AppDatabase, AccountBalanceProjections> {
  $AccountBalanceProjectionsAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get balanceMinor => $composableBuilder(
    column: $table.balanceMinor,
    builder: (column) => column,
  );

  GeneratedColumn<int> get calculatedAt => $composableBuilder(
    column: $table.calculatedAt,
    builder: (column) => column,
  );

  $AccountsAnnotationComposer get accountId {
    final $AccountsAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.accountId,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $AccountsAnnotationComposer(
            $db: $db,
            $table: $db.accounts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $AccountBalanceProjectionsTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          AccountBalanceProjections,
          AccountBalanceProjection,
          $AccountBalanceProjectionsFilterComposer,
          $AccountBalanceProjectionsOrderingComposer,
          $AccountBalanceProjectionsAnnotationComposer,
          $AccountBalanceProjectionsCreateCompanionBuilder,
          $AccountBalanceProjectionsUpdateCompanionBuilder,
          (AccountBalanceProjection, $AccountBalanceProjectionsReferences),
          AccountBalanceProjection,
          PrefetchHooks Function({bool accountId})
        > {
  $AccountBalanceProjectionsTableManager(
    _$AppDatabase db,
    AccountBalanceProjections table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $AccountBalanceProjectionsFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $AccountBalanceProjectionsOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $AccountBalanceProjectionsAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> accountId = const Value.absent(),
                Value<int> balanceMinor = const Value.absent(),
                Value<int> calculatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AccountBalanceProjectionsCompanion(
                accountId: accountId,
                balanceMinor: balanceMinor,
                calculatedAt: calculatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String accountId,
                Value<int> balanceMinor = const Value.absent(),
                required int calculatedAt,
                Value<int> rowid = const Value.absent(),
              }) => AccountBalanceProjectionsCompanion.insert(
                accountId: accountId,
                balanceMinor: balanceMinor,
                calculatedAt: calculatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    AccountBalanceProjections,
                    AccountBalanceProjection
                  >(table),
                  $AccountBalanceProjectionsReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({accountId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (accountId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.accountId,
                        referencedTable: $AccountBalanceProjectionsReferences
                            ._accountIdTable(db),
                        referencedColumn: $AccountBalanceProjectionsReferences
                            ._accountIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $AccountBalanceProjectionsProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      AccountBalanceProjections,
      AccountBalanceProjection,
      $AccountBalanceProjectionsFilterComposer,
      $AccountBalanceProjectionsOrderingComposer,
      $AccountBalanceProjectionsAnnotationComposer,
      $AccountBalanceProjectionsCreateCompanionBuilder,
      $AccountBalanceProjectionsUpdateCompanionBuilder,
      (AccountBalanceProjection, $AccountBalanceProjectionsReferences),
      AccountBalanceProjection,
      PrefetchHooks Function({bool accountId})
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $AccountsTableManager get accounts =>
      $AccountsTableManager(_db, _db.accounts);
  $TransactionCategoriesTableManager get transactionCategories =>
      $TransactionCategoriesTableManager(_db, _db.transactionCategories);
  $ExchangeRatesTableManager get exchangeRates =>
      $ExchangeRatesTableManager(_db, _db.exchangeRates);
  $AppSettingsTableManager get appSettings =>
      $AppSettingsTableManager(_db, _db.appSettings);
  $TagsTableManager get tags => $TagsTableManager(_db, _db.tags);
  $TemplatesTableManager get templates =>
      $TemplatesTableManager(_db, _db.templates);
  $ScheduledOccurrencesTableManager get scheduledOccurrences =>
      $ScheduledOccurrencesTableManager(_db, _db.scheduledOccurrences);
  $TransactionsTableManager get transactions =>
      $TransactionsTableManager(_db, _db.transactions);
  $TransactionTagsTableManager get transactionTags =>
      $TransactionTagsTableManager(_db, _db.transactionTags);
  $TemplateTagsTableManager get templateTags =>
      $TemplateTagsTableManager(_db, _db.templateTags);
  $AccountBalanceProjectionsTableManager get accountBalanceProjections =>
      $AccountBalanceProjectionsTableManager(
        _db,
        _db.accountBalanceProjections,
      );
}
