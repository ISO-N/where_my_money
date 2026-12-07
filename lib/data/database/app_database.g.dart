// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $CurrenciesTable extends Currencies
    with TableInfo<$CurrenciesTable, CurrencyRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CurrenciesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _codeMeta = const VerificationMeta('code');
  @override
  late final GeneratedColumn<String> code = GeneratedColumn<String>(
    'code',
    aliasedName,
    false,
    additionalChecks: GeneratedColumn.checkTextLength(
      minTextLength: 3,
      maxTextLength: 3,
    ),
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _minorDigitsMeta = const VerificationMeta(
    'minorDigits',
  );
  @override
  late final GeneratedColumn<int> minorDigits = GeneratedColumn<int>(
    'minor_digits',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [code, minorDigits];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'currencies';
  @override
  VerificationContext validateIntegrity(
    Insertable<CurrencyRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('code')) {
      context.handle(
        _codeMeta,
        code.isAcceptableOrUnknown(data['code']!, _codeMeta),
      );
    } else if (isInserting) {
      context.missing(_codeMeta);
    }
    if (data.containsKey('minor_digits')) {
      context.handle(
        _minorDigitsMeta,
        minorDigits.isAcceptableOrUnknown(
          data['minor_digits']!,
          _minorDigitsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_minorDigitsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {code};
  @override
  CurrencyRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CurrencyRow(
      code: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}code'],
      )!,
      minorDigits: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}minor_digits'],
      )!,
    );
  }

  @override
  $CurrenciesTable createAlias(String alias) {
    return $CurrenciesTable(attachedDatabase, alias);
  }
}

class CurrencyRow extends DataClass implements Insertable<CurrencyRow> {
  final String code;
  final int minorDigits;
  const CurrencyRow({required this.code, required this.minorDigits});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['code'] = Variable<String>(code);
    map['minor_digits'] = Variable<int>(minorDigits);
    return map;
  }

  CurrenciesCompanion toCompanion(bool nullToAbsent) {
    return CurrenciesCompanion(
      code: Value(code),
      minorDigits: Value(minorDigits),
    );
  }

  factory CurrencyRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CurrencyRow(
      code: serializer.fromJson<String>(json['code']),
      minorDigits: serializer.fromJson<int>(json['minorDigits']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'code': serializer.toJson<String>(code),
      'minorDigits': serializer.toJson<int>(minorDigits),
    };
  }

  CurrencyRow copyWith({String? code, int? minorDigits}) => CurrencyRow(
    code: code ?? this.code,
    minorDigits: minorDigits ?? this.minorDigits,
  );
  CurrencyRow copyWithCompanion(CurrenciesCompanion data) {
    return CurrencyRow(
      code: data.code.present ? data.code.value : this.code,
      minorDigits: data.minorDigits.present
          ? data.minorDigits.value
          : this.minorDigits,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CurrencyRow(')
          ..write('code: $code, ')
          ..write('minorDigits: $minorDigits')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(code, minorDigits);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CurrencyRow &&
          other.code == this.code &&
          other.minorDigits == this.minorDigits);
}

class CurrenciesCompanion extends UpdateCompanion<CurrencyRow> {
  final Value<String> code;
  final Value<int> minorDigits;
  final Value<int> rowid;
  const CurrenciesCompanion({
    this.code = const Value.absent(),
    this.minorDigits = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  CurrenciesCompanion.insert({
    required String code,
    required int minorDigits,
    this.rowid = const Value.absent(),
  }) : code = Value(code),
       minorDigits = Value(minorDigits);
  static Insertable<CurrencyRow> custom({
    Expression<String>? code,
    Expression<int>? minorDigits,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (code != null) 'code': code,
      if (minorDigits != null) 'minor_digits': minorDigits,
      if (rowid != null) 'rowid': rowid,
    });
  }

  CurrenciesCompanion copyWith({
    Value<String>? code,
    Value<int>? minorDigits,
    Value<int>? rowid,
  }) {
    return CurrenciesCompanion(
      code: code ?? this.code,
      minorDigits: minorDigits ?? this.minorDigits,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (code.present) {
      map['code'] = Variable<String>(code.value);
    }
    if (minorDigits.present) {
      map['minor_digits'] = Variable<int>(minorDigits.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CurrenciesCompanion(')
          ..write('code: $code, ')
          ..write('minorDigits: $minorDigits, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AccountTypesTable extends AccountTypes
    with TableInfo<$AccountTypesTable, AccountTypeRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AccountTypesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _codeMeta = const VerificationMeta('code');
  @override
  late final GeneratedColumn<String> code = GeneratedColumn<String>(
    'code',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [code, sortOrder];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'account_types';
  @override
  VerificationContext validateIntegrity(
    Insertable<AccountTypeRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('code')) {
      context.handle(
        _codeMeta,
        code.isAcceptableOrUnknown(data['code']!, _codeMeta),
      );
    } else if (isInserting) {
      context.missing(_codeMeta);
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    } else if (isInserting) {
      context.missing(_sortOrderMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {code};
  @override
  AccountTypeRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AccountTypeRow(
      code: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}code'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
    );
  }

  @override
  $AccountTypesTable createAlias(String alias) {
    return $AccountTypesTable(attachedDatabase, alias);
  }
}

class AccountTypeRow extends DataClass implements Insertable<AccountTypeRow> {
  final String code;
  final int sortOrder;
  const AccountTypeRow({required this.code, required this.sortOrder});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['code'] = Variable<String>(code);
    map['sort_order'] = Variable<int>(sortOrder);
    return map;
  }

  AccountTypesCompanion toCompanion(bool nullToAbsent) {
    return AccountTypesCompanion(
      code: Value(code),
      sortOrder: Value(sortOrder),
    );
  }

  factory AccountTypeRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AccountTypeRow(
      code: serializer.fromJson<String>(json['code']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'code': serializer.toJson<String>(code),
      'sortOrder': serializer.toJson<int>(sortOrder),
    };
  }

  AccountTypeRow copyWith({String? code, int? sortOrder}) => AccountTypeRow(
    code: code ?? this.code,
    sortOrder: sortOrder ?? this.sortOrder,
  );
  AccountTypeRow copyWithCompanion(AccountTypesCompanion data) {
    return AccountTypeRow(
      code: data.code.present ? data.code.value : this.code,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AccountTypeRow(')
          ..write('code: $code, ')
          ..write('sortOrder: $sortOrder')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(code, sortOrder);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AccountTypeRow &&
          other.code == this.code &&
          other.sortOrder == this.sortOrder);
}

class AccountTypesCompanion extends UpdateCompanion<AccountTypeRow> {
  final Value<String> code;
  final Value<int> sortOrder;
  final Value<int> rowid;
  const AccountTypesCompanion({
    this.code = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AccountTypesCompanion.insert({
    required String code,
    required int sortOrder,
    this.rowid = const Value.absent(),
  }) : code = Value(code),
       sortOrder = Value(sortOrder);
  static Insertable<AccountTypeRow> custom({
    Expression<String>? code,
    Expression<int>? sortOrder,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (code != null) 'code': code,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AccountTypesCompanion copyWith({
    Value<String>? code,
    Value<int>? sortOrder,
    Value<int>? rowid,
  }) {
    return AccountTypesCompanion(
      code: code ?? this.code,
      sortOrder: sortOrder ?? this.sortOrder,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (code.present) {
      map['code'] = Variable<String>(code.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AccountTypesCompanion(')
          ..write('code: $code, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $MediaFilesTable extends MediaFiles
    with TableInfo<$MediaFilesTable, MediaFileRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MediaFilesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _relativePathMeta = const VerificationMeta(
    'relativePath',
  );
  @override
  late final GeneratedColumn<String> relativePath = GeneratedColumn<String>(
    'relative_path',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _mimeTypeMeta = const VerificationMeta(
    'mimeType',
  );
  @override
  late final GeneratedColumn<String> mimeType = GeneratedColumn<String>(
    'mime_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _byteSizeMeta = const VerificationMeta(
    'byteSize',
  );
  @override
  late final GeneratedColumn<int> byteSize = GeneratedColumn<int>(
    'byte_size',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMsMeta = const VerificationMeta(
    'createdAtMs',
  );
  @override
  late final GeneratedColumn<int> createdAtMs = GeneratedColumn<int>(
    'created_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    relativePath,
    mimeType,
    byteSize,
    createdAtMs,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'media_files';
  @override
  VerificationContext validateIntegrity(
    Insertable<MediaFileRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('relative_path')) {
      context.handle(
        _relativePathMeta,
        relativePath.isAcceptableOrUnknown(
          data['relative_path']!,
          _relativePathMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_relativePathMeta);
    }
    if (data.containsKey('mime_type')) {
      context.handle(
        _mimeTypeMeta,
        mimeType.isAcceptableOrUnknown(data['mime_type']!, _mimeTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_mimeTypeMeta);
    }
    if (data.containsKey('byte_size')) {
      context.handle(
        _byteSizeMeta,
        byteSize.isAcceptableOrUnknown(data['byte_size']!, _byteSizeMeta),
      );
    } else if (isInserting) {
      context.missing(_byteSizeMeta);
    }
    if (data.containsKey('created_at_ms')) {
      context.handle(
        _createdAtMsMeta,
        createdAtMs.isAcceptableOrUnknown(
          data['created_at_ms']!,
          _createdAtMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_createdAtMsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  MediaFileRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MediaFileRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      relativePath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}relative_path'],
      )!,
      mimeType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}mime_type'],
      )!,
      byteSize: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}byte_size'],
      )!,
      createdAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at_ms'],
      )!,
    );
  }

  @override
  $MediaFilesTable createAlias(String alias) {
    return $MediaFilesTable(attachedDatabase, alias);
  }
}

class MediaFileRow extends DataClass implements Insertable<MediaFileRow> {
  final int id;

  /// Path relative to the media root, e.g. `receipt/2026/…png`.
  final String relativePath;
  final String mimeType;
  final int byteSize;
  final int createdAtMs;
  const MediaFileRow({
    required this.id,
    required this.relativePath,
    required this.mimeType,
    required this.byteSize,
    required this.createdAtMs,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['relative_path'] = Variable<String>(relativePath);
    map['mime_type'] = Variable<String>(mimeType);
    map['byte_size'] = Variable<int>(byteSize);
    map['created_at_ms'] = Variable<int>(createdAtMs);
    return map;
  }

  MediaFilesCompanion toCompanion(bool nullToAbsent) {
    return MediaFilesCompanion(
      id: Value(id),
      relativePath: Value(relativePath),
      mimeType: Value(mimeType),
      byteSize: Value(byteSize),
      createdAtMs: Value(createdAtMs),
    );
  }

  factory MediaFileRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MediaFileRow(
      id: serializer.fromJson<int>(json['id']),
      relativePath: serializer.fromJson<String>(json['relativePath']),
      mimeType: serializer.fromJson<String>(json['mimeType']),
      byteSize: serializer.fromJson<int>(json['byteSize']),
      createdAtMs: serializer.fromJson<int>(json['createdAtMs']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'relativePath': serializer.toJson<String>(relativePath),
      'mimeType': serializer.toJson<String>(mimeType),
      'byteSize': serializer.toJson<int>(byteSize),
      'createdAtMs': serializer.toJson<int>(createdAtMs),
    };
  }

  MediaFileRow copyWith({
    int? id,
    String? relativePath,
    String? mimeType,
    int? byteSize,
    int? createdAtMs,
  }) => MediaFileRow(
    id: id ?? this.id,
    relativePath: relativePath ?? this.relativePath,
    mimeType: mimeType ?? this.mimeType,
    byteSize: byteSize ?? this.byteSize,
    createdAtMs: createdAtMs ?? this.createdAtMs,
  );
  MediaFileRow copyWithCompanion(MediaFilesCompanion data) {
    return MediaFileRow(
      id: data.id.present ? data.id.value : this.id,
      relativePath: data.relativePath.present
          ? data.relativePath.value
          : this.relativePath,
      mimeType: data.mimeType.present ? data.mimeType.value : this.mimeType,
      byteSize: data.byteSize.present ? data.byteSize.value : this.byteSize,
      createdAtMs: data.createdAtMs.present
          ? data.createdAtMs.value
          : this.createdAtMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MediaFileRow(')
          ..write('id: $id, ')
          ..write('relativePath: $relativePath, ')
          ..write('mimeType: $mimeType, ')
          ..write('byteSize: $byteSize, ')
          ..write('createdAtMs: $createdAtMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, relativePath, mimeType, byteSize, createdAtMs);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MediaFileRow &&
          other.id == this.id &&
          other.relativePath == this.relativePath &&
          other.mimeType == this.mimeType &&
          other.byteSize == this.byteSize &&
          other.createdAtMs == this.createdAtMs);
}

class MediaFilesCompanion extends UpdateCompanion<MediaFileRow> {
  final Value<int> id;
  final Value<String> relativePath;
  final Value<String> mimeType;
  final Value<int> byteSize;
  final Value<int> createdAtMs;
  const MediaFilesCompanion({
    this.id = const Value.absent(),
    this.relativePath = const Value.absent(),
    this.mimeType = const Value.absent(),
    this.byteSize = const Value.absent(),
    this.createdAtMs = const Value.absent(),
  });
  MediaFilesCompanion.insert({
    this.id = const Value.absent(),
    required String relativePath,
    required String mimeType,
    required int byteSize,
    required int createdAtMs,
  }) : relativePath = Value(relativePath),
       mimeType = Value(mimeType),
       byteSize = Value(byteSize),
       createdAtMs = Value(createdAtMs);
  static Insertable<MediaFileRow> custom({
    Expression<int>? id,
    Expression<String>? relativePath,
    Expression<String>? mimeType,
    Expression<int>? byteSize,
    Expression<int>? createdAtMs,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (relativePath != null) 'relative_path': relativePath,
      if (mimeType != null) 'mime_type': mimeType,
      if (byteSize != null) 'byte_size': byteSize,
      if (createdAtMs != null) 'created_at_ms': createdAtMs,
    });
  }

  MediaFilesCompanion copyWith({
    Value<int>? id,
    Value<String>? relativePath,
    Value<String>? mimeType,
    Value<int>? byteSize,
    Value<int>? createdAtMs,
  }) {
    return MediaFilesCompanion(
      id: id ?? this.id,
      relativePath: relativePath ?? this.relativePath,
      mimeType: mimeType ?? this.mimeType,
      byteSize: byteSize ?? this.byteSize,
      createdAtMs: createdAtMs ?? this.createdAtMs,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (relativePath.present) {
      map['relative_path'] = Variable<String>(relativePath.value);
    }
    if (mimeType.present) {
      map['mime_type'] = Variable<String>(mimeType.value);
    }
    if (byteSize.present) {
      map['byte_size'] = Variable<int>(byteSize.value);
    }
    if (createdAtMs.present) {
      map['created_at_ms'] = Variable<int>(createdAtMs.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MediaFilesCompanion(')
          ..write('id: $id, ')
          ..write('relativePath: $relativePath, ')
          ..write('mimeType: $mimeType, ')
          ..write('byteSize: $byteSize, ')
          ..write('createdAtMs: $createdAtMs')
          ..write(')'))
        .toString();
  }
}

class $CustomIconsTable extends CustomIcons
    with TableInfo<$CustomIconsTable, CustomIconRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CustomIconsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _mediaFileIdMeta = const VerificationMeta(
    'mediaFileId',
  );
  @override
  late final GeneratedColumn<int> mediaFileId = GeneratedColumn<int>(
    'media_file_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES media_files (id) ON DELETE RESTRICT',
    ),
  );
  static const VerificationMeta _createdAtMsMeta = const VerificationMeta(
    'createdAtMs',
  );
  @override
  late final GeneratedColumn<int> createdAtMs = GeneratedColumn<int>(
    'created_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, name, mediaFileId, createdAtMs];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'custom_icons';
  @override
  VerificationContext validateIntegrity(
    Insertable<CustomIconRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('media_file_id')) {
      context.handle(
        _mediaFileIdMeta,
        mediaFileId.isAcceptableOrUnknown(
          data['media_file_id']!,
          _mediaFileIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_mediaFileIdMeta);
    }
    if (data.containsKey('created_at_ms')) {
      context.handle(
        _createdAtMsMeta,
        createdAtMs.isAcceptableOrUnknown(
          data['created_at_ms']!,
          _createdAtMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_createdAtMsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {mediaFileId},
  ];
  @override
  CustomIconRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CustomIconRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      mediaFileId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}media_file_id'],
      )!,
      createdAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at_ms'],
      )!,
    );
  }

  @override
  $CustomIconsTable createAlias(String alias) {
    return $CustomIconsTable(attachedDatabase, alias);
  }
}

class CustomIconRow extends DataClass implements Insertable<CustomIconRow> {
  final int id;
  final String name;
  final int mediaFileId;
  final int createdAtMs;
  const CustomIconRow({
    required this.id,
    required this.name,
    required this.mediaFileId,
    required this.createdAtMs,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['name'] = Variable<String>(name);
    map['media_file_id'] = Variable<int>(mediaFileId);
    map['created_at_ms'] = Variable<int>(createdAtMs);
    return map;
  }

  CustomIconsCompanion toCompanion(bool nullToAbsent) {
    return CustomIconsCompanion(
      id: Value(id),
      name: Value(name),
      mediaFileId: Value(mediaFileId),
      createdAtMs: Value(createdAtMs),
    );
  }

  factory CustomIconRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CustomIconRow(
      id: serializer.fromJson<int>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      mediaFileId: serializer.fromJson<int>(json['mediaFileId']),
      createdAtMs: serializer.fromJson<int>(json['createdAtMs']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'name': serializer.toJson<String>(name),
      'mediaFileId': serializer.toJson<int>(mediaFileId),
      'createdAtMs': serializer.toJson<int>(createdAtMs),
    };
  }

  CustomIconRow copyWith({
    int? id,
    String? name,
    int? mediaFileId,
    int? createdAtMs,
  }) => CustomIconRow(
    id: id ?? this.id,
    name: name ?? this.name,
    mediaFileId: mediaFileId ?? this.mediaFileId,
    createdAtMs: createdAtMs ?? this.createdAtMs,
  );
  CustomIconRow copyWithCompanion(CustomIconsCompanion data) {
    return CustomIconRow(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      mediaFileId: data.mediaFileId.present
          ? data.mediaFileId.value
          : this.mediaFileId,
      createdAtMs: data.createdAtMs.present
          ? data.createdAtMs.value
          : this.createdAtMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CustomIconRow(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('mediaFileId: $mediaFileId, ')
          ..write('createdAtMs: $createdAtMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, name, mediaFileId, createdAtMs);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CustomIconRow &&
          other.id == this.id &&
          other.name == this.name &&
          other.mediaFileId == this.mediaFileId &&
          other.createdAtMs == this.createdAtMs);
}

class CustomIconsCompanion extends UpdateCompanion<CustomIconRow> {
  final Value<int> id;
  final Value<String> name;
  final Value<int> mediaFileId;
  final Value<int> createdAtMs;
  const CustomIconsCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.mediaFileId = const Value.absent(),
    this.createdAtMs = const Value.absent(),
  });
  CustomIconsCompanion.insert({
    this.id = const Value.absent(),
    required String name,
    required int mediaFileId,
    required int createdAtMs,
  }) : name = Value(name),
       mediaFileId = Value(mediaFileId),
       createdAtMs = Value(createdAtMs);
  static Insertable<CustomIconRow> custom({
    Expression<int>? id,
    Expression<String>? name,
    Expression<int>? mediaFileId,
    Expression<int>? createdAtMs,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (mediaFileId != null) 'media_file_id': mediaFileId,
      if (createdAtMs != null) 'created_at_ms': createdAtMs,
    });
  }

  CustomIconsCompanion copyWith({
    Value<int>? id,
    Value<String>? name,
    Value<int>? mediaFileId,
    Value<int>? createdAtMs,
  }) {
    return CustomIconsCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      mediaFileId: mediaFileId ?? this.mediaFileId,
      createdAtMs: createdAtMs ?? this.createdAtMs,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (mediaFileId.present) {
      map['media_file_id'] = Variable<int>(mediaFileId.value);
    }
    if (createdAtMs.present) {
      map['created_at_ms'] = Variable<int>(createdAtMs.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CustomIconsCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('mediaFileId: $mediaFileId, ')
          ..write('createdAtMs: $createdAtMs')
          ..write(')'))
        .toString();
  }
}

class $AccountGroupsTable extends AccountGroups
    with TableInfo<$AccountGroupsTable, AccountGroupRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AccountGroupsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hiddenMeta = const VerificationMeta('hidden');
  @override
  late final GeneratedColumn<bool> hidden = GeneratedColumn<bool>(
    'hidden',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("hidden" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _builtinIconKeyMeta = const VerificationMeta(
    'builtinIconKey',
  );
  @override
  late final GeneratedColumn<String> builtinIconKey = GeneratedColumn<String>(
    'builtin_icon_key',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _customIconIdMeta = const VerificationMeta(
    'customIconId',
  );
  @override
  late final GeneratedColumn<int> customIconId = GeneratedColumn<int>(
    'custom_icon_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES custom_icons (id)',
    ),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    sortOrder,
    hidden,
    builtinIconKey,
    customIconId,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'account_groups';
  @override
  VerificationContext validateIntegrity(
    Insertable<AccountGroupRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    } else if (isInserting) {
      context.missing(_sortOrderMeta);
    }
    if (data.containsKey('hidden')) {
      context.handle(
        _hiddenMeta,
        hidden.isAcceptableOrUnknown(data['hidden']!, _hiddenMeta),
      );
    }
    if (data.containsKey('builtin_icon_key')) {
      context.handle(
        _builtinIconKeyMeta,
        builtinIconKey.isAcceptableOrUnknown(
          data['builtin_icon_key']!,
          _builtinIconKeyMeta,
        ),
      );
    }
    if (data.containsKey('custom_icon_id')) {
      context.handle(
        _customIconIdMeta,
        customIconId.isAcceptableOrUnknown(
          data['custom_icon_id']!,
          _customIconIdMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  AccountGroupRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AccountGroupRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      hidden: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}hidden'],
      )!,
      builtinIconKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}builtin_icon_key'],
      ),
      customIconId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}custom_icon_id'],
      ),
    );
  }

  @override
  $AccountGroupsTable createAlias(String alias) {
    return $AccountGroupsTable(attachedDatabase, alias);
  }
}

class AccountGroupRow extends DataClass implements Insertable<AccountGroupRow> {
  final int id;
  final String name;
  final int sortOrder;
  final bool hidden;
  final String? builtinIconKey;

  /// Shared custom icon of the local icon library; exactly one icon is set.
  final int? customIconId;
  const AccountGroupRow({
    required this.id,
    required this.name,
    required this.sortOrder,
    required this.hidden,
    this.builtinIconKey,
    this.customIconId,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['name'] = Variable<String>(name);
    map['sort_order'] = Variable<int>(sortOrder);
    map['hidden'] = Variable<bool>(hidden);
    if (!nullToAbsent || builtinIconKey != null) {
      map['builtin_icon_key'] = Variable<String>(builtinIconKey);
    }
    if (!nullToAbsent || customIconId != null) {
      map['custom_icon_id'] = Variable<int>(customIconId);
    }
    return map;
  }

  AccountGroupsCompanion toCompanion(bool nullToAbsent) {
    return AccountGroupsCompanion(
      id: Value(id),
      name: Value(name),
      sortOrder: Value(sortOrder),
      hidden: Value(hidden),
      builtinIconKey: builtinIconKey == null && nullToAbsent
          ? const Value.absent()
          : Value(builtinIconKey),
      customIconId: customIconId == null && nullToAbsent
          ? const Value.absent()
          : Value(customIconId),
    );
  }

  factory AccountGroupRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AccountGroupRow(
      id: serializer.fromJson<int>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      hidden: serializer.fromJson<bool>(json['hidden']),
      builtinIconKey: serializer.fromJson<String?>(json['builtinIconKey']),
      customIconId: serializer.fromJson<int?>(json['customIconId']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'name': serializer.toJson<String>(name),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'hidden': serializer.toJson<bool>(hidden),
      'builtinIconKey': serializer.toJson<String?>(builtinIconKey),
      'customIconId': serializer.toJson<int?>(customIconId),
    };
  }

  AccountGroupRow copyWith({
    int? id,
    String? name,
    int? sortOrder,
    bool? hidden,
    Value<String?> builtinIconKey = const Value.absent(),
    Value<int?> customIconId = const Value.absent(),
  }) => AccountGroupRow(
    id: id ?? this.id,
    name: name ?? this.name,
    sortOrder: sortOrder ?? this.sortOrder,
    hidden: hidden ?? this.hidden,
    builtinIconKey: builtinIconKey.present
        ? builtinIconKey.value
        : this.builtinIconKey,
    customIconId: customIconId.present ? customIconId.value : this.customIconId,
  );
  AccountGroupRow copyWithCompanion(AccountGroupsCompanion data) {
    return AccountGroupRow(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      hidden: data.hidden.present ? data.hidden.value : this.hidden,
      builtinIconKey: data.builtinIconKey.present
          ? data.builtinIconKey.value
          : this.builtinIconKey,
      customIconId: data.customIconId.present
          ? data.customIconId.value
          : this.customIconId,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AccountGroupRow(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('hidden: $hidden, ')
          ..write('builtinIconKey: $builtinIconKey, ')
          ..write('customIconId: $customIconId')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, name, sortOrder, hidden, builtinIconKey, customIconId);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AccountGroupRow &&
          other.id == this.id &&
          other.name == this.name &&
          other.sortOrder == this.sortOrder &&
          other.hidden == this.hidden &&
          other.builtinIconKey == this.builtinIconKey &&
          other.customIconId == this.customIconId);
}

class AccountGroupsCompanion extends UpdateCompanion<AccountGroupRow> {
  final Value<int> id;
  final Value<String> name;
  final Value<int> sortOrder;
  final Value<bool> hidden;
  final Value<String?> builtinIconKey;
  final Value<int?> customIconId;
  const AccountGroupsCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.hidden = const Value.absent(),
    this.builtinIconKey = const Value.absent(),
    this.customIconId = const Value.absent(),
  });
  AccountGroupsCompanion.insert({
    this.id = const Value.absent(),
    required String name,
    required int sortOrder,
    this.hidden = const Value.absent(),
    this.builtinIconKey = const Value.absent(),
    this.customIconId = const Value.absent(),
  }) : name = Value(name),
       sortOrder = Value(sortOrder);
  static Insertable<AccountGroupRow> custom({
    Expression<int>? id,
    Expression<String>? name,
    Expression<int>? sortOrder,
    Expression<bool>? hidden,
    Expression<String>? builtinIconKey,
    Expression<int>? customIconId,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (hidden != null) 'hidden': hidden,
      if (builtinIconKey != null) 'builtin_icon_key': builtinIconKey,
      if (customIconId != null) 'custom_icon_id': customIconId,
    });
  }

  AccountGroupsCompanion copyWith({
    Value<int>? id,
    Value<String>? name,
    Value<int>? sortOrder,
    Value<bool>? hidden,
    Value<String?>? builtinIconKey,
    Value<int?>? customIconId,
  }) {
    return AccountGroupsCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      sortOrder: sortOrder ?? this.sortOrder,
      hidden: hidden ?? this.hidden,
      builtinIconKey: builtinIconKey ?? this.builtinIconKey,
      customIconId: customIconId ?? this.customIconId,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (hidden.present) {
      map['hidden'] = Variable<bool>(hidden.value);
    }
    if (builtinIconKey.present) {
      map['builtin_icon_key'] = Variable<String>(builtinIconKey.value);
    }
    if (customIconId.present) {
      map['custom_icon_id'] = Variable<int>(customIconId.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AccountGroupsCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('hidden: $hidden, ')
          ..write('builtinIconKey: $builtinIconKey, ')
          ..write('customIconId: $customIconId')
          ..write(')'))
        .toString();
  }
}

class $AccountsTable extends Accounts
    with TableInfo<$AccountsTable, AccountRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AccountsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _groupIdMeta = const VerificationMeta(
    'groupId',
  );
  @override
  late final GeneratedColumn<int> groupId = GeneratedColumn<int>(
    'group_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES account_groups (id)',
    ),
  );
  static const VerificationMeta _typeCodeMeta = const VerificationMeta(
    'typeCode',
  );
  @override
  late final GeneratedColumn<String> typeCode = GeneratedColumn<String>(
    'type_code',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES account_types (code)',
    ),
  );
  static const VerificationMeta _currencyCodeMeta = const VerificationMeta(
    'currencyCode',
  );
  @override
  late final GeneratedColumn<String> currencyCode = GeneratedColumn<String>(
    'currency_code',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES currencies (code)',
    ),
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hiddenMeta = const VerificationMeta('hidden');
  @override
  late final GeneratedColumn<bool> hidden = GeneratedColumn<bool>(
    'hidden',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("hidden" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _builtinIconKeyMeta = const VerificationMeta(
    'builtinIconKey',
  );
  @override
  late final GeneratedColumn<String> builtinIconKey = GeneratedColumn<String>(
    'builtin_icon_key',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _customIconIdMeta = const VerificationMeta(
    'customIconId',
  );
  @override
  late final GeneratedColumn<int> customIconId = GeneratedColumn<int>(
    'custom_icon_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES custom_icons (id)',
    ),
  );
  static const VerificationMeta _creditLimitMinorMeta = const VerificationMeta(
    'creditLimitMinor',
  );
  @override
  late final GeneratedColumn<int> creditLimitMinor = GeneratedColumn<int>(
    'credit_limit_minor',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _statementDayMeta = const VerificationMeta(
    'statementDay',
  );
  @override
  late final GeneratedColumn<int> statementDay = GeneratedColumn<int>(
    'statement_day',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _ledgerRevisionMeta = const VerificationMeta(
    'ledgerRevision',
  );
  @override
  late final GeneratedColumn<int> ledgerRevision = GeneratedColumn<int>(
    'ledger_revision',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    groupId,
    typeCode,
    currencyCode,
    name,
    sortOrder,
    hidden,
    builtinIconKey,
    customIconId,
    creditLimitMinor,
    statementDay,
    ledgerRevision,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'accounts';
  @override
  VerificationContext validateIntegrity(
    Insertable<AccountRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('group_id')) {
      context.handle(
        _groupIdMeta,
        groupId.isAcceptableOrUnknown(data['group_id']!, _groupIdMeta),
      );
    }
    if (data.containsKey('type_code')) {
      context.handle(
        _typeCodeMeta,
        typeCode.isAcceptableOrUnknown(data['type_code']!, _typeCodeMeta),
      );
    } else if (isInserting) {
      context.missing(_typeCodeMeta);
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
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    } else if (isInserting) {
      context.missing(_sortOrderMeta);
    }
    if (data.containsKey('hidden')) {
      context.handle(
        _hiddenMeta,
        hidden.isAcceptableOrUnknown(data['hidden']!, _hiddenMeta),
      );
    }
    if (data.containsKey('builtin_icon_key')) {
      context.handle(
        _builtinIconKeyMeta,
        builtinIconKey.isAcceptableOrUnknown(
          data['builtin_icon_key']!,
          _builtinIconKeyMeta,
        ),
      );
    }
    if (data.containsKey('custom_icon_id')) {
      context.handle(
        _customIconIdMeta,
        customIconId.isAcceptableOrUnknown(
          data['custom_icon_id']!,
          _customIconIdMeta,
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
    if (data.containsKey('statement_day')) {
      context.handle(
        _statementDayMeta,
        statementDay.isAcceptableOrUnknown(
          data['statement_day']!,
          _statementDayMeta,
        ),
      );
    }
    if (data.containsKey('ledger_revision')) {
      context.handle(
        _ledgerRevisionMeta,
        ledgerRevision.isAcceptableOrUnknown(
          data['ledger_revision']!,
          _ledgerRevisionMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  AccountRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AccountRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      groupId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}group_id'],
      ),
      typeCode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}type_code'],
      )!,
      currencyCode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}currency_code'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      hidden: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}hidden'],
      )!,
      builtinIconKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}builtin_icon_key'],
      ),
      customIconId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}custom_icon_id'],
      ),
      creditLimitMinor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}credit_limit_minor'],
      ),
      statementDay: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}statement_day'],
      ),
      ledgerRevision: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}ledger_revision'],
      )!,
    );
  }

  @override
  $AccountsTable createAlias(String alias) {
    return $AccountsTable(attachedDatabase, alias);
  }
}

class AccountRow extends DataClass implements Insertable<AccountRow> {
  final int id;
  final int? groupId;
  final String typeCode;
  final String currencyCode;
  final String name;
  final int sortOrder;
  final bool hidden;
  final String? builtinIconKey;

  /// Shared custom icon of the local icon library; exactly one icon is set.
  final int? customIconId;

  /// Non negative credit limit in minor units, credit cards only.
  final int? creditLimitMinor;

  /// Billing day between 1 and 31, credit cards only.
  final int? statementDay;

  /// Incremented whenever a transaction changes this account.
  final int ledgerRevision;
  const AccountRow({
    required this.id,
    this.groupId,
    required this.typeCode,
    required this.currencyCode,
    required this.name,
    required this.sortOrder,
    required this.hidden,
    this.builtinIconKey,
    this.customIconId,
    this.creditLimitMinor,
    this.statementDay,
    required this.ledgerRevision,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    if (!nullToAbsent || groupId != null) {
      map['group_id'] = Variable<int>(groupId);
    }
    map['type_code'] = Variable<String>(typeCode);
    map['currency_code'] = Variable<String>(currencyCode);
    map['name'] = Variable<String>(name);
    map['sort_order'] = Variable<int>(sortOrder);
    map['hidden'] = Variable<bool>(hidden);
    if (!nullToAbsent || builtinIconKey != null) {
      map['builtin_icon_key'] = Variable<String>(builtinIconKey);
    }
    if (!nullToAbsent || customIconId != null) {
      map['custom_icon_id'] = Variable<int>(customIconId);
    }
    if (!nullToAbsent || creditLimitMinor != null) {
      map['credit_limit_minor'] = Variable<int>(creditLimitMinor);
    }
    if (!nullToAbsent || statementDay != null) {
      map['statement_day'] = Variable<int>(statementDay);
    }
    map['ledger_revision'] = Variable<int>(ledgerRevision);
    return map;
  }

  AccountsCompanion toCompanion(bool nullToAbsent) {
    return AccountsCompanion(
      id: Value(id),
      groupId: groupId == null && nullToAbsent
          ? const Value.absent()
          : Value(groupId),
      typeCode: Value(typeCode),
      currencyCode: Value(currencyCode),
      name: Value(name),
      sortOrder: Value(sortOrder),
      hidden: Value(hidden),
      builtinIconKey: builtinIconKey == null && nullToAbsent
          ? const Value.absent()
          : Value(builtinIconKey),
      customIconId: customIconId == null && nullToAbsent
          ? const Value.absent()
          : Value(customIconId),
      creditLimitMinor: creditLimitMinor == null && nullToAbsent
          ? const Value.absent()
          : Value(creditLimitMinor),
      statementDay: statementDay == null && nullToAbsent
          ? const Value.absent()
          : Value(statementDay),
      ledgerRevision: Value(ledgerRevision),
    );
  }

  factory AccountRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AccountRow(
      id: serializer.fromJson<int>(json['id']),
      groupId: serializer.fromJson<int?>(json['groupId']),
      typeCode: serializer.fromJson<String>(json['typeCode']),
      currencyCode: serializer.fromJson<String>(json['currencyCode']),
      name: serializer.fromJson<String>(json['name']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      hidden: serializer.fromJson<bool>(json['hidden']),
      builtinIconKey: serializer.fromJson<String?>(json['builtinIconKey']),
      customIconId: serializer.fromJson<int?>(json['customIconId']),
      creditLimitMinor: serializer.fromJson<int?>(json['creditLimitMinor']),
      statementDay: serializer.fromJson<int?>(json['statementDay']),
      ledgerRevision: serializer.fromJson<int>(json['ledgerRevision']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'groupId': serializer.toJson<int?>(groupId),
      'typeCode': serializer.toJson<String>(typeCode),
      'currencyCode': serializer.toJson<String>(currencyCode),
      'name': serializer.toJson<String>(name),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'hidden': serializer.toJson<bool>(hidden),
      'builtinIconKey': serializer.toJson<String?>(builtinIconKey),
      'customIconId': serializer.toJson<int?>(customIconId),
      'creditLimitMinor': serializer.toJson<int?>(creditLimitMinor),
      'statementDay': serializer.toJson<int?>(statementDay),
      'ledgerRevision': serializer.toJson<int>(ledgerRevision),
    };
  }

  AccountRow copyWith({
    int? id,
    Value<int?> groupId = const Value.absent(),
    String? typeCode,
    String? currencyCode,
    String? name,
    int? sortOrder,
    bool? hidden,
    Value<String?> builtinIconKey = const Value.absent(),
    Value<int?> customIconId = const Value.absent(),
    Value<int?> creditLimitMinor = const Value.absent(),
    Value<int?> statementDay = const Value.absent(),
    int? ledgerRevision,
  }) => AccountRow(
    id: id ?? this.id,
    groupId: groupId.present ? groupId.value : this.groupId,
    typeCode: typeCode ?? this.typeCode,
    currencyCode: currencyCode ?? this.currencyCode,
    name: name ?? this.name,
    sortOrder: sortOrder ?? this.sortOrder,
    hidden: hidden ?? this.hidden,
    builtinIconKey: builtinIconKey.present
        ? builtinIconKey.value
        : this.builtinIconKey,
    customIconId: customIconId.present ? customIconId.value : this.customIconId,
    creditLimitMinor: creditLimitMinor.present
        ? creditLimitMinor.value
        : this.creditLimitMinor,
    statementDay: statementDay.present ? statementDay.value : this.statementDay,
    ledgerRevision: ledgerRevision ?? this.ledgerRevision,
  );
  AccountRow copyWithCompanion(AccountsCompanion data) {
    return AccountRow(
      id: data.id.present ? data.id.value : this.id,
      groupId: data.groupId.present ? data.groupId.value : this.groupId,
      typeCode: data.typeCode.present ? data.typeCode.value : this.typeCode,
      currencyCode: data.currencyCode.present
          ? data.currencyCode.value
          : this.currencyCode,
      name: data.name.present ? data.name.value : this.name,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      hidden: data.hidden.present ? data.hidden.value : this.hidden,
      builtinIconKey: data.builtinIconKey.present
          ? data.builtinIconKey.value
          : this.builtinIconKey,
      customIconId: data.customIconId.present
          ? data.customIconId.value
          : this.customIconId,
      creditLimitMinor: data.creditLimitMinor.present
          ? data.creditLimitMinor.value
          : this.creditLimitMinor,
      statementDay: data.statementDay.present
          ? data.statementDay.value
          : this.statementDay,
      ledgerRevision: data.ledgerRevision.present
          ? data.ledgerRevision.value
          : this.ledgerRevision,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AccountRow(')
          ..write('id: $id, ')
          ..write('groupId: $groupId, ')
          ..write('typeCode: $typeCode, ')
          ..write('currencyCode: $currencyCode, ')
          ..write('name: $name, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('hidden: $hidden, ')
          ..write('builtinIconKey: $builtinIconKey, ')
          ..write('customIconId: $customIconId, ')
          ..write('creditLimitMinor: $creditLimitMinor, ')
          ..write('statementDay: $statementDay, ')
          ..write('ledgerRevision: $ledgerRevision')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    groupId,
    typeCode,
    currencyCode,
    name,
    sortOrder,
    hidden,
    builtinIconKey,
    customIconId,
    creditLimitMinor,
    statementDay,
    ledgerRevision,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AccountRow &&
          other.id == this.id &&
          other.groupId == this.groupId &&
          other.typeCode == this.typeCode &&
          other.currencyCode == this.currencyCode &&
          other.name == this.name &&
          other.sortOrder == this.sortOrder &&
          other.hidden == this.hidden &&
          other.builtinIconKey == this.builtinIconKey &&
          other.customIconId == this.customIconId &&
          other.creditLimitMinor == this.creditLimitMinor &&
          other.statementDay == this.statementDay &&
          other.ledgerRevision == this.ledgerRevision);
}

class AccountsCompanion extends UpdateCompanion<AccountRow> {
  final Value<int> id;
  final Value<int?> groupId;
  final Value<String> typeCode;
  final Value<String> currencyCode;
  final Value<String> name;
  final Value<int> sortOrder;
  final Value<bool> hidden;
  final Value<String?> builtinIconKey;
  final Value<int?> customIconId;
  final Value<int?> creditLimitMinor;
  final Value<int?> statementDay;
  final Value<int> ledgerRevision;
  const AccountsCompanion({
    this.id = const Value.absent(),
    this.groupId = const Value.absent(),
    this.typeCode = const Value.absent(),
    this.currencyCode = const Value.absent(),
    this.name = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.hidden = const Value.absent(),
    this.builtinIconKey = const Value.absent(),
    this.customIconId = const Value.absent(),
    this.creditLimitMinor = const Value.absent(),
    this.statementDay = const Value.absent(),
    this.ledgerRevision = const Value.absent(),
  });
  AccountsCompanion.insert({
    this.id = const Value.absent(),
    this.groupId = const Value.absent(),
    required String typeCode,
    required String currencyCode,
    required String name,
    required int sortOrder,
    this.hidden = const Value.absent(),
    this.builtinIconKey = const Value.absent(),
    this.customIconId = const Value.absent(),
    this.creditLimitMinor = const Value.absent(),
    this.statementDay = const Value.absent(),
    this.ledgerRevision = const Value.absent(),
  }) : typeCode = Value(typeCode),
       currencyCode = Value(currencyCode),
       name = Value(name),
       sortOrder = Value(sortOrder);
  static Insertable<AccountRow> custom({
    Expression<int>? id,
    Expression<int>? groupId,
    Expression<String>? typeCode,
    Expression<String>? currencyCode,
    Expression<String>? name,
    Expression<int>? sortOrder,
    Expression<bool>? hidden,
    Expression<String>? builtinIconKey,
    Expression<int>? customIconId,
    Expression<int>? creditLimitMinor,
    Expression<int>? statementDay,
    Expression<int>? ledgerRevision,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (groupId != null) 'group_id': groupId,
      if (typeCode != null) 'type_code': typeCode,
      if (currencyCode != null) 'currency_code': currencyCode,
      if (name != null) 'name': name,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (hidden != null) 'hidden': hidden,
      if (builtinIconKey != null) 'builtin_icon_key': builtinIconKey,
      if (customIconId != null) 'custom_icon_id': customIconId,
      if (creditLimitMinor != null) 'credit_limit_minor': creditLimitMinor,
      if (statementDay != null) 'statement_day': statementDay,
      if (ledgerRevision != null) 'ledger_revision': ledgerRevision,
    });
  }

  AccountsCompanion copyWith({
    Value<int>? id,
    Value<int?>? groupId,
    Value<String>? typeCode,
    Value<String>? currencyCode,
    Value<String>? name,
    Value<int>? sortOrder,
    Value<bool>? hidden,
    Value<String?>? builtinIconKey,
    Value<int?>? customIconId,
    Value<int?>? creditLimitMinor,
    Value<int?>? statementDay,
    Value<int>? ledgerRevision,
  }) {
    return AccountsCompanion(
      id: id ?? this.id,
      groupId: groupId ?? this.groupId,
      typeCode: typeCode ?? this.typeCode,
      currencyCode: currencyCode ?? this.currencyCode,
      name: name ?? this.name,
      sortOrder: sortOrder ?? this.sortOrder,
      hidden: hidden ?? this.hidden,
      builtinIconKey: builtinIconKey ?? this.builtinIconKey,
      customIconId: customIconId ?? this.customIconId,
      creditLimitMinor: creditLimitMinor ?? this.creditLimitMinor,
      statementDay: statementDay ?? this.statementDay,
      ledgerRevision: ledgerRevision ?? this.ledgerRevision,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (groupId.present) {
      map['group_id'] = Variable<int>(groupId.value);
    }
    if (typeCode.present) {
      map['type_code'] = Variable<String>(typeCode.value);
    }
    if (currencyCode.present) {
      map['currency_code'] = Variable<String>(currencyCode.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (hidden.present) {
      map['hidden'] = Variable<bool>(hidden.value);
    }
    if (builtinIconKey.present) {
      map['builtin_icon_key'] = Variable<String>(builtinIconKey.value);
    }
    if (customIconId.present) {
      map['custom_icon_id'] = Variable<int>(customIconId.value);
    }
    if (creditLimitMinor.present) {
      map['credit_limit_minor'] = Variable<int>(creditLimitMinor.value);
    }
    if (statementDay.present) {
      map['statement_day'] = Variable<int>(statementDay.value);
    }
    if (ledgerRevision.present) {
      map['ledger_revision'] = Variable<int>(ledgerRevision.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AccountsCompanion(')
          ..write('id: $id, ')
          ..write('groupId: $groupId, ')
          ..write('typeCode: $typeCode, ')
          ..write('currencyCode: $currencyCode, ')
          ..write('name: $name, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('hidden: $hidden, ')
          ..write('builtinIconKey: $builtinIconKey, ')
          ..write('customIconId: $customIconId, ')
          ..write('creditLimitMinor: $creditLimitMinor, ')
          ..write('statementDay: $statementDay, ')
          ..write('ledgerRevision: $ledgerRevision')
          ..write(')'))
        .toString();
  }
}

class $CategoriesTable extends Categories
    with TableInfo<$CategoriesTable, CategoryRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CategoriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _parentIdMeta = const VerificationMeta(
    'parentId',
  );
  @override
  late final GeneratedColumn<int> parentId = GeneratedColumn<int>(
    'parent_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES categories (id)',
    ),
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameKeyMeta = const VerificationMeta(
    'nameKey',
  );
  @override
  late final GeneratedColumn<String> nameKey = GeneratedColumn<String>(
    'name_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _colorRgbMeta = const VerificationMeta(
    'colorRgb',
  );
  @override
  late final GeneratedColumn<int> colorRgb = GeneratedColumn<int>(
    'color_rgb',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hiddenMeta = const VerificationMeta('hidden');
  @override
  late final GeneratedColumn<bool> hidden = GeneratedColumn<bool>(
    'hidden',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("hidden" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _builtinIconKeyMeta = const VerificationMeta(
    'builtinIconKey',
  );
  @override
  late final GeneratedColumn<String> builtinIconKey = GeneratedColumn<String>(
    'builtin_icon_key',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _customIconIdMeta = const VerificationMeta(
    'customIconId',
  );
  @override
  late final GeneratedColumn<int> customIconId = GeneratedColumn<int>(
    'custom_icon_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES custom_icons (id)',
    ),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    parentId,
    kind,
    name,
    nameKey,
    colorRgb,
    sortOrder,
    hidden,
    builtinIconKey,
    customIconId,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'categories';
  @override
  VerificationContext validateIntegrity(
    Insertable<CategoryRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('parent_id')) {
      context.handle(
        _parentIdMeta,
        parentId.isAcceptableOrUnknown(data['parent_id']!, _parentIdMeta),
      );
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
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
    if (data.containsKey('color_rgb')) {
      context.handle(
        _colorRgbMeta,
        colorRgb.isAcceptableOrUnknown(data['color_rgb']!, _colorRgbMeta),
      );
    } else if (isInserting) {
      context.missing(_colorRgbMeta);
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    } else if (isInserting) {
      context.missing(_sortOrderMeta);
    }
    if (data.containsKey('hidden')) {
      context.handle(
        _hiddenMeta,
        hidden.isAcceptableOrUnknown(data['hidden']!, _hiddenMeta),
      );
    }
    if (data.containsKey('builtin_icon_key')) {
      context.handle(
        _builtinIconKeyMeta,
        builtinIconKey.isAcceptableOrUnknown(
          data['builtin_icon_key']!,
          _builtinIconKeyMeta,
        ),
      );
    }
    if (data.containsKey('custom_icon_id')) {
      context.handle(
        _customIconIdMeta,
        customIconId.isAcceptableOrUnknown(
          data['custom_icon_id']!,
          _customIconIdMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  CategoryRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CategoryRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      parentId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}parent_id'],
      ),
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      nameKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name_key'],
      )!,
      colorRgb: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}color_rgb'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      hidden: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}hidden'],
      )!,
      builtinIconKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}builtin_icon_key'],
      ),
      customIconId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}custom_icon_id'],
      ),
    );
  }

  @override
  $CategoriesTable createAlias(String alias) {
    return $CategoriesTable(attachedDatabase, alias);
  }
}

class CategoryRow extends DataClass implements Insertable<CategoryRow> {
  final int id;
  final int? parentId;
  final String kind;
  final String name;

  /// Trimmed and NFC normalized name used for uniqueness.
  final String nameKey;
  final int colorRgb;
  final int sortOrder;
  final bool hidden;
  final String? builtinIconKey;

  /// Shared custom icon of the local icon library; exactly one icon is set.
  final int? customIconId;
  const CategoryRow({
    required this.id,
    this.parentId,
    required this.kind,
    required this.name,
    required this.nameKey,
    required this.colorRgb,
    required this.sortOrder,
    required this.hidden,
    this.builtinIconKey,
    this.customIconId,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    if (!nullToAbsent || parentId != null) {
      map['parent_id'] = Variable<int>(parentId);
    }
    map['kind'] = Variable<String>(kind);
    map['name'] = Variable<String>(name);
    map['name_key'] = Variable<String>(nameKey);
    map['color_rgb'] = Variable<int>(colorRgb);
    map['sort_order'] = Variable<int>(sortOrder);
    map['hidden'] = Variable<bool>(hidden);
    if (!nullToAbsent || builtinIconKey != null) {
      map['builtin_icon_key'] = Variable<String>(builtinIconKey);
    }
    if (!nullToAbsent || customIconId != null) {
      map['custom_icon_id'] = Variable<int>(customIconId);
    }
    return map;
  }

  CategoriesCompanion toCompanion(bool nullToAbsent) {
    return CategoriesCompanion(
      id: Value(id),
      parentId: parentId == null && nullToAbsent
          ? const Value.absent()
          : Value(parentId),
      kind: Value(kind),
      name: Value(name),
      nameKey: Value(nameKey),
      colorRgb: Value(colorRgb),
      sortOrder: Value(sortOrder),
      hidden: Value(hidden),
      builtinIconKey: builtinIconKey == null && nullToAbsent
          ? const Value.absent()
          : Value(builtinIconKey),
      customIconId: customIconId == null && nullToAbsent
          ? const Value.absent()
          : Value(customIconId),
    );
  }

  factory CategoryRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CategoryRow(
      id: serializer.fromJson<int>(json['id']),
      parentId: serializer.fromJson<int?>(json['parentId']),
      kind: serializer.fromJson<String>(json['kind']),
      name: serializer.fromJson<String>(json['name']),
      nameKey: serializer.fromJson<String>(json['nameKey']),
      colorRgb: serializer.fromJson<int>(json['colorRgb']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      hidden: serializer.fromJson<bool>(json['hidden']),
      builtinIconKey: serializer.fromJson<String?>(json['builtinIconKey']),
      customIconId: serializer.fromJson<int?>(json['customIconId']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'parentId': serializer.toJson<int?>(parentId),
      'kind': serializer.toJson<String>(kind),
      'name': serializer.toJson<String>(name),
      'nameKey': serializer.toJson<String>(nameKey),
      'colorRgb': serializer.toJson<int>(colorRgb),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'hidden': serializer.toJson<bool>(hidden),
      'builtinIconKey': serializer.toJson<String?>(builtinIconKey),
      'customIconId': serializer.toJson<int?>(customIconId),
    };
  }

  CategoryRow copyWith({
    int? id,
    Value<int?> parentId = const Value.absent(),
    String? kind,
    String? name,
    String? nameKey,
    int? colorRgb,
    int? sortOrder,
    bool? hidden,
    Value<String?> builtinIconKey = const Value.absent(),
    Value<int?> customIconId = const Value.absent(),
  }) => CategoryRow(
    id: id ?? this.id,
    parentId: parentId.present ? parentId.value : this.parentId,
    kind: kind ?? this.kind,
    name: name ?? this.name,
    nameKey: nameKey ?? this.nameKey,
    colorRgb: colorRgb ?? this.colorRgb,
    sortOrder: sortOrder ?? this.sortOrder,
    hidden: hidden ?? this.hidden,
    builtinIconKey: builtinIconKey.present
        ? builtinIconKey.value
        : this.builtinIconKey,
    customIconId: customIconId.present ? customIconId.value : this.customIconId,
  );
  CategoryRow copyWithCompanion(CategoriesCompanion data) {
    return CategoryRow(
      id: data.id.present ? data.id.value : this.id,
      parentId: data.parentId.present ? data.parentId.value : this.parentId,
      kind: data.kind.present ? data.kind.value : this.kind,
      name: data.name.present ? data.name.value : this.name,
      nameKey: data.nameKey.present ? data.nameKey.value : this.nameKey,
      colorRgb: data.colorRgb.present ? data.colorRgb.value : this.colorRgb,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      hidden: data.hidden.present ? data.hidden.value : this.hidden,
      builtinIconKey: data.builtinIconKey.present
          ? data.builtinIconKey.value
          : this.builtinIconKey,
      customIconId: data.customIconId.present
          ? data.customIconId.value
          : this.customIconId,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CategoryRow(')
          ..write('id: $id, ')
          ..write('parentId: $parentId, ')
          ..write('kind: $kind, ')
          ..write('name: $name, ')
          ..write('nameKey: $nameKey, ')
          ..write('colorRgb: $colorRgb, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('hidden: $hidden, ')
          ..write('builtinIconKey: $builtinIconKey, ')
          ..write('customIconId: $customIconId')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    parentId,
    kind,
    name,
    nameKey,
    colorRgb,
    sortOrder,
    hidden,
    builtinIconKey,
    customIconId,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CategoryRow &&
          other.id == this.id &&
          other.parentId == this.parentId &&
          other.kind == this.kind &&
          other.name == this.name &&
          other.nameKey == this.nameKey &&
          other.colorRgb == this.colorRgb &&
          other.sortOrder == this.sortOrder &&
          other.hidden == this.hidden &&
          other.builtinIconKey == this.builtinIconKey &&
          other.customIconId == this.customIconId);
}

class CategoriesCompanion extends UpdateCompanion<CategoryRow> {
  final Value<int> id;
  final Value<int?> parentId;
  final Value<String> kind;
  final Value<String> name;
  final Value<String> nameKey;
  final Value<int> colorRgb;
  final Value<int> sortOrder;
  final Value<bool> hidden;
  final Value<String?> builtinIconKey;
  final Value<int?> customIconId;
  const CategoriesCompanion({
    this.id = const Value.absent(),
    this.parentId = const Value.absent(),
    this.kind = const Value.absent(),
    this.name = const Value.absent(),
    this.nameKey = const Value.absent(),
    this.colorRgb = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.hidden = const Value.absent(),
    this.builtinIconKey = const Value.absent(),
    this.customIconId = const Value.absent(),
  });
  CategoriesCompanion.insert({
    this.id = const Value.absent(),
    this.parentId = const Value.absent(),
    required String kind,
    required String name,
    required String nameKey,
    required int colorRgb,
    required int sortOrder,
    this.hidden = const Value.absent(),
    this.builtinIconKey = const Value.absent(),
    this.customIconId = const Value.absent(),
  }) : kind = Value(kind),
       name = Value(name),
       nameKey = Value(nameKey),
       colorRgb = Value(colorRgb),
       sortOrder = Value(sortOrder);
  static Insertable<CategoryRow> custom({
    Expression<int>? id,
    Expression<int>? parentId,
    Expression<String>? kind,
    Expression<String>? name,
    Expression<String>? nameKey,
    Expression<int>? colorRgb,
    Expression<int>? sortOrder,
    Expression<bool>? hidden,
    Expression<String>? builtinIconKey,
    Expression<int>? customIconId,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (parentId != null) 'parent_id': parentId,
      if (kind != null) 'kind': kind,
      if (name != null) 'name': name,
      if (nameKey != null) 'name_key': nameKey,
      if (colorRgb != null) 'color_rgb': colorRgb,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (hidden != null) 'hidden': hidden,
      if (builtinIconKey != null) 'builtin_icon_key': builtinIconKey,
      if (customIconId != null) 'custom_icon_id': customIconId,
    });
  }

  CategoriesCompanion copyWith({
    Value<int>? id,
    Value<int?>? parentId,
    Value<String>? kind,
    Value<String>? name,
    Value<String>? nameKey,
    Value<int>? colorRgb,
    Value<int>? sortOrder,
    Value<bool>? hidden,
    Value<String?>? builtinIconKey,
    Value<int?>? customIconId,
  }) {
    return CategoriesCompanion(
      id: id ?? this.id,
      parentId: parentId ?? this.parentId,
      kind: kind ?? this.kind,
      name: name ?? this.name,
      nameKey: nameKey ?? this.nameKey,
      colorRgb: colorRgb ?? this.colorRgb,
      sortOrder: sortOrder ?? this.sortOrder,
      hidden: hidden ?? this.hidden,
      builtinIconKey: builtinIconKey ?? this.builtinIconKey,
      customIconId: customIconId ?? this.customIconId,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (parentId.present) {
      map['parent_id'] = Variable<int>(parentId.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (nameKey.present) {
      map['name_key'] = Variable<String>(nameKey.value);
    }
    if (colorRgb.present) {
      map['color_rgb'] = Variable<int>(colorRgb.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (hidden.present) {
      map['hidden'] = Variable<bool>(hidden.value);
    }
    if (builtinIconKey.present) {
      map['builtin_icon_key'] = Variable<String>(builtinIconKey.value);
    }
    if (customIconId.present) {
      map['custom_icon_id'] = Variable<int>(customIconId.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CategoriesCompanion(')
          ..write('id: $id, ')
          ..write('parentId: $parentId, ')
          ..write('kind: $kind, ')
          ..write('name: $name, ')
          ..write('nameKey: $nameKey, ')
          ..write('colorRgb: $colorRgb, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('hidden: $hidden, ')
          ..write('builtinIconKey: $builtinIconKey, ')
          ..write('customIconId: $customIconId')
          ..write(')'))
        .toString();
  }
}

class $TransactionTemplatesTable extends TransactionTemplates
    with TableInfo<$TransactionTemplatesTable, TransactionTemplateRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TransactionTemplatesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sourceAccountIdMeta = const VerificationMeta(
    'sourceAccountId',
  );
  @override
  late final GeneratedColumn<int> sourceAccountId = GeneratedColumn<int>(
    'source_account_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES accounts (id) ON DELETE RESTRICT',
    ),
  );
  static const VerificationMeta _amountMinorMeta = const VerificationMeta(
    'amountMinor',
  );
  @override
  late final GeneratedColumn<int> amountMinor = GeneratedColumn<int>(
    'amount_minor',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _destinationAccountIdMeta =
      const VerificationMeta('destinationAccountId');
  @override
  late final GeneratedColumn<int> destinationAccountId = GeneratedColumn<int>(
    'destination_account_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES accounts (id) ON DELETE RESTRICT',
    ),
  );
  static const VerificationMeta _destinationAmountMinorMeta =
      const VerificationMeta('destinationAmountMinor');
  @override
  late final GeneratedColumn<int> destinationAmountMinor = GeneratedColumn<int>(
    'destination_amount_minor',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _categoryIdMeta = const VerificationMeta(
    'categoryId',
  );
  @override
  late final GeneratedColumn<int> categoryId = GeneratedColumn<int>(
    'category_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES categories (id) ON DELETE RESTRICT',
    ),
  );
  static const VerificationMeta _noteMeta = const VerificationMeta('note');
  @override
  late final GeneratedColumn<String> note = GeneratedColumn<String>(
    'note',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _hiddenMeta = const VerificationMeta('hidden');
  @override
  late final GeneratedColumn<bool> hidden = GeneratedColumn<bool>(
    'hidden',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("hidden" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    kind,
    sourceAccountId,
    amountMinor,
    destinationAccountId,
    destinationAmountMinor,
    categoryId,
    note,
    hidden,
    sortOrder,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'transaction_templates';
  @override
  VerificationContext validateIntegrity(
    Insertable<TransactionTemplateRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('source_account_id')) {
      context.handle(
        _sourceAccountIdMeta,
        sourceAccountId.isAcceptableOrUnknown(
          data['source_account_id']!,
          _sourceAccountIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_sourceAccountIdMeta);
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
    if (data.containsKey('destination_account_id')) {
      context.handle(
        _destinationAccountIdMeta,
        destinationAccountId.isAcceptableOrUnknown(
          data['destination_account_id']!,
          _destinationAccountIdMeta,
        ),
      );
    }
    if (data.containsKey('destination_amount_minor')) {
      context.handle(
        _destinationAmountMinorMeta,
        destinationAmountMinor.isAcceptableOrUnknown(
          data['destination_amount_minor']!,
          _destinationAmountMinorMeta,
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
    if (data.containsKey('hidden')) {
      context.handle(
        _hiddenMeta,
        hidden.isAcceptableOrUnknown(data['hidden']!, _hiddenMeta),
      );
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    } else if (isInserting) {
      context.missing(_sortOrderMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  TransactionTemplateRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TransactionTemplateRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      sourceAccountId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}source_account_id'],
      )!,
      amountMinor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}amount_minor'],
      )!,
      destinationAccountId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}destination_account_id'],
      ),
      destinationAmountMinor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}destination_amount_minor'],
      ),
      categoryId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}category_id'],
      )!,
      note: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}note'],
      )!,
      hidden: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}hidden'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
    );
  }

  @override
  $TransactionTemplatesTable createAlias(String alias) {
    return $TransactionTemplatesTable(attachedDatabase, alias);
  }
}

class TransactionTemplateRow extends DataClass
    implements Insertable<TransactionTemplateRow> {
  final int id;
  final String name;
  final String kind;
  final int sourceAccountId;
  final int amountMinor;
  final int? destinationAccountId;
  final int? destinationAmountMinor;
  final int categoryId;
  final String note;
  final bool hidden;
  final int sortOrder;
  const TransactionTemplateRow({
    required this.id,
    required this.name,
    required this.kind,
    required this.sourceAccountId,
    required this.amountMinor,
    this.destinationAccountId,
    this.destinationAmountMinor,
    required this.categoryId,
    required this.note,
    required this.hidden,
    required this.sortOrder,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['name'] = Variable<String>(name);
    map['kind'] = Variable<String>(kind);
    map['source_account_id'] = Variable<int>(sourceAccountId);
    map['amount_minor'] = Variable<int>(amountMinor);
    if (!nullToAbsent || destinationAccountId != null) {
      map['destination_account_id'] = Variable<int>(destinationAccountId);
    }
    if (!nullToAbsent || destinationAmountMinor != null) {
      map['destination_amount_minor'] = Variable<int>(destinationAmountMinor);
    }
    map['category_id'] = Variable<int>(categoryId);
    map['note'] = Variable<String>(note);
    map['hidden'] = Variable<bool>(hidden);
    map['sort_order'] = Variable<int>(sortOrder);
    return map;
  }

  TransactionTemplatesCompanion toCompanion(bool nullToAbsent) {
    return TransactionTemplatesCompanion(
      id: Value(id),
      name: Value(name),
      kind: Value(kind),
      sourceAccountId: Value(sourceAccountId),
      amountMinor: Value(amountMinor),
      destinationAccountId: destinationAccountId == null && nullToAbsent
          ? const Value.absent()
          : Value(destinationAccountId),
      destinationAmountMinor: destinationAmountMinor == null && nullToAbsent
          ? const Value.absent()
          : Value(destinationAmountMinor),
      categoryId: Value(categoryId),
      note: Value(note),
      hidden: Value(hidden),
      sortOrder: Value(sortOrder),
    );
  }

  factory TransactionTemplateRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TransactionTemplateRow(
      id: serializer.fromJson<int>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      kind: serializer.fromJson<String>(json['kind']),
      sourceAccountId: serializer.fromJson<int>(json['sourceAccountId']),
      amountMinor: serializer.fromJson<int>(json['amountMinor']),
      destinationAccountId: serializer.fromJson<int?>(
        json['destinationAccountId'],
      ),
      destinationAmountMinor: serializer.fromJson<int?>(
        json['destinationAmountMinor'],
      ),
      categoryId: serializer.fromJson<int>(json['categoryId']),
      note: serializer.fromJson<String>(json['note']),
      hidden: serializer.fromJson<bool>(json['hidden']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'name': serializer.toJson<String>(name),
      'kind': serializer.toJson<String>(kind),
      'sourceAccountId': serializer.toJson<int>(sourceAccountId),
      'amountMinor': serializer.toJson<int>(amountMinor),
      'destinationAccountId': serializer.toJson<int?>(destinationAccountId),
      'destinationAmountMinor': serializer.toJson<int?>(destinationAmountMinor),
      'categoryId': serializer.toJson<int>(categoryId),
      'note': serializer.toJson<String>(note),
      'hidden': serializer.toJson<bool>(hidden),
      'sortOrder': serializer.toJson<int>(sortOrder),
    };
  }

  TransactionTemplateRow copyWith({
    int? id,
    String? name,
    String? kind,
    int? sourceAccountId,
    int? amountMinor,
    Value<int?> destinationAccountId = const Value.absent(),
    Value<int?> destinationAmountMinor = const Value.absent(),
    int? categoryId,
    String? note,
    bool? hidden,
    int? sortOrder,
  }) => TransactionTemplateRow(
    id: id ?? this.id,
    name: name ?? this.name,
    kind: kind ?? this.kind,
    sourceAccountId: sourceAccountId ?? this.sourceAccountId,
    amountMinor: amountMinor ?? this.amountMinor,
    destinationAccountId: destinationAccountId.present
        ? destinationAccountId.value
        : this.destinationAccountId,
    destinationAmountMinor: destinationAmountMinor.present
        ? destinationAmountMinor.value
        : this.destinationAmountMinor,
    categoryId: categoryId ?? this.categoryId,
    note: note ?? this.note,
    hidden: hidden ?? this.hidden,
    sortOrder: sortOrder ?? this.sortOrder,
  );
  TransactionTemplateRow copyWithCompanion(TransactionTemplatesCompanion data) {
    return TransactionTemplateRow(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      kind: data.kind.present ? data.kind.value : this.kind,
      sourceAccountId: data.sourceAccountId.present
          ? data.sourceAccountId.value
          : this.sourceAccountId,
      amountMinor: data.amountMinor.present
          ? data.amountMinor.value
          : this.amountMinor,
      destinationAccountId: data.destinationAccountId.present
          ? data.destinationAccountId.value
          : this.destinationAccountId,
      destinationAmountMinor: data.destinationAmountMinor.present
          ? data.destinationAmountMinor.value
          : this.destinationAmountMinor,
      categoryId: data.categoryId.present
          ? data.categoryId.value
          : this.categoryId,
      note: data.note.present ? data.note.value : this.note,
      hidden: data.hidden.present ? data.hidden.value : this.hidden,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TransactionTemplateRow(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('kind: $kind, ')
          ..write('sourceAccountId: $sourceAccountId, ')
          ..write('amountMinor: $amountMinor, ')
          ..write('destinationAccountId: $destinationAccountId, ')
          ..write('destinationAmountMinor: $destinationAmountMinor, ')
          ..write('categoryId: $categoryId, ')
          ..write('note: $note, ')
          ..write('hidden: $hidden, ')
          ..write('sortOrder: $sortOrder')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    kind,
    sourceAccountId,
    amountMinor,
    destinationAccountId,
    destinationAmountMinor,
    categoryId,
    note,
    hidden,
    sortOrder,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TransactionTemplateRow &&
          other.id == this.id &&
          other.name == this.name &&
          other.kind == this.kind &&
          other.sourceAccountId == this.sourceAccountId &&
          other.amountMinor == this.amountMinor &&
          other.destinationAccountId == this.destinationAccountId &&
          other.destinationAmountMinor == this.destinationAmountMinor &&
          other.categoryId == this.categoryId &&
          other.note == this.note &&
          other.hidden == this.hidden &&
          other.sortOrder == this.sortOrder);
}

class TransactionTemplatesCompanion
    extends UpdateCompanion<TransactionTemplateRow> {
  final Value<int> id;
  final Value<String> name;
  final Value<String> kind;
  final Value<int> sourceAccountId;
  final Value<int> amountMinor;
  final Value<int?> destinationAccountId;
  final Value<int?> destinationAmountMinor;
  final Value<int> categoryId;
  final Value<String> note;
  final Value<bool> hidden;
  final Value<int> sortOrder;
  const TransactionTemplatesCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.kind = const Value.absent(),
    this.sourceAccountId = const Value.absent(),
    this.amountMinor = const Value.absent(),
    this.destinationAccountId = const Value.absent(),
    this.destinationAmountMinor = const Value.absent(),
    this.categoryId = const Value.absent(),
    this.note = const Value.absent(),
    this.hidden = const Value.absent(),
    this.sortOrder = const Value.absent(),
  });
  TransactionTemplatesCompanion.insert({
    this.id = const Value.absent(),
    required String name,
    required String kind,
    required int sourceAccountId,
    required int amountMinor,
    this.destinationAccountId = const Value.absent(),
    this.destinationAmountMinor = const Value.absent(),
    required int categoryId,
    this.note = const Value.absent(),
    this.hidden = const Value.absent(),
    required int sortOrder,
  }) : name = Value(name),
       kind = Value(kind),
       sourceAccountId = Value(sourceAccountId),
       amountMinor = Value(amountMinor),
       categoryId = Value(categoryId),
       sortOrder = Value(sortOrder);
  static Insertable<TransactionTemplateRow> custom({
    Expression<int>? id,
    Expression<String>? name,
    Expression<String>? kind,
    Expression<int>? sourceAccountId,
    Expression<int>? amountMinor,
    Expression<int>? destinationAccountId,
    Expression<int>? destinationAmountMinor,
    Expression<int>? categoryId,
    Expression<String>? note,
    Expression<bool>? hidden,
    Expression<int>? sortOrder,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (kind != null) 'kind': kind,
      if (sourceAccountId != null) 'source_account_id': sourceAccountId,
      if (amountMinor != null) 'amount_minor': amountMinor,
      if (destinationAccountId != null)
        'destination_account_id': destinationAccountId,
      if (destinationAmountMinor != null)
        'destination_amount_minor': destinationAmountMinor,
      if (categoryId != null) 'category_id': categoryId,
      if (note != null) 'note': note,
      if (hidden != null) 'hidden': hidden,
      if (sortOrder != null) 'sort_order': sortOrder,
    });
  }

  TransactionTemplatesCompanion copyWith({
    Value<int>? id,
    Value<String>? name,
    Value<String>? kind,
    Value<int>? sourceAccountId,
    Value<int>? amountMinor,
    Value<int?>? destinationAccountId,
    Value<int?>? destinationAmountMinor,
    Value<int>? categoryId,
    Value<String>? note,
    Value<bool>? hidden,
    Value<int>? sortOrder,
  }) {
    return TransactionTemplatesCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      kind: kind ?? this.kind,
      sourceAccountId: sourceAccountId ?? this.sourceAccountId,
      amountMinor: amountMinor ?? this.amountMinor,
      destinationAccountId: destinationAccountId ?? this.destinationAccountId,
      destinationAmountMinor:
          destinationAmountMinor ?? this.destinationAmountMinor,
      categoryId: categoryId ?? this.categoryId,
      note: note ?? this.note,
      hidden: hidden ?? this.hidden,
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (sourceAccountId.present) {
      map['source_account_id'] = Variable<int>(sourceAccountId.value);
    }
    if (amountMinor.present) {
      map['amount_minor'] = Variable<int>(amountMinor.value);
    }
    if (destinationAccountId.present) {
      map['destination_account_id'] = Variable<int>(destinationAccountId.value);
    }
    if (destinationAmountMinor.present) {
      map['destination_amount_minor'] = Variable<int>(
        destinationAmountMinor.value,
      );
    }
    if (categoryId.present) {
      map['category_id'] = Variable<int>(categoryId.value);
    }
    if (note.present) {
      map['note'] = Variable<String>(note.value);
    }
    if (hidden.present) {
      map['hidden'] = Variable<bool>(hidden.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TransactionTemplatesCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('kind: $kind, ')
          ..write('sourceAccountId: $sourceAccountId, ')
          ..write('amountMinor: $amountMinor, ')
          ..write('destinationAccountId: $destinationAccountId, ')
          ..write('destinationAmountMinor: $destinationAmountMinor, ')
          ..write('categoryId: $categoryId, ')
          ..write('note: $note, ')
          ..write('hidden: $hidden, ')
          ..write('sortOrder: $sortOrder')
          ..write(')'))
        .toString();
  }
}

class $ScheduledPlansTable extends ScheduledPlans
    with TableInfo<$ScheduledPlansTable, ScheduledPlanRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ScheduledPlansTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _templateIdMeta = const VerificationMeta(
    'templateId',
  );
  @override
  late final GeneratedColumn<int> templateId = GeneratedColumn<int>(
    'template_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES transaction_templates (id) ON DELETE RESTRICT',
    ),
  );
  static const VerificationMeta _timezoneIdMeta = const VerificationMeta(
    'timezoneId',
  );
  @override
  late final GeneratedColumn<String> timezoneId = GeneratedColumn<String>(
    'timezone_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _startDateMeta = const VerificationMeta(
    'startDate',
  );
  @override
  late final GeneratedColumn<String> startDate = GeneratedColumn<String>(
    'start_date',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _endDateMeta = const VerificationMeta(
    'endDate',
  );
  @override
  late final GeneratedColumn<String> endDate = GeneratedColumn<String>(
    'end_date',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _localMinuteOfDayMeta = const VerificationMeta(
    'localMinuteOfDay',
  );
  @override
  late final GeneratedColumn<int> localMinuteOfDay = GeneratedColumn<int>(
    'local_minute_of_day',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _frequencyMeta = const VerificationMeta(
    'frequency',
  );
  @override
  late final GeneratedColumn<String> frequency = GeneratedColumn<String>(
    'frequency',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _intervalDaysMeta = const VerificationMeta(
    'intervalDays',
  );
  @override
  late final GeneratedColumn<int> intervalDays = GeneratedColumn<int>(
    'interval_days',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _pausedMeta = const VerificationMeta('paused');
  @override
  late final GeneratedColumn<bool> paused = GeneratedColumn<bool>(
    'paused',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("paused" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _nextScanFromMsMeta = const VerificationMeta(
    'nextScanFromMs',
  );
  @override
  late final GeneratedColumn<int> nextScanFromMs = GeneratedColumn<int>(
    'next_scan_from_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMsMeta = const VerificationMeta(
    'deletedAtMs',
  );
  @override
  late final GeneratedColumn<int> deletedAtMs = GeneratedColumn<int>(
    'deleted_at_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMsMeta = const VerificationMeta(
    'createdAtMs',
  );
  @override
  late final GeneratedColumn<int> createdAtMs = GeneratedColumn<int>(
    'created_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMsMeta = const VerificationMeta(
    'updatedAtMs',
  );
  @override
  late final GeneratedColumn<int> updatedAtMs = GeneratedColumn<int>(
    'updated_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    templateId,
    timezoneId,
    startDate,
    endDate,
    localMinuteOfDay,
    frequency,
    intervalDays,
    paused,
    nextScanFromMs,
    deletedAtMs,
    createdAtMs,
    updatedAtMs,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'scheduled_plans';
  @override
  VerificationContext validateIntegrity(
    Insertable<ScheduledPlanRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('template_id')) {
      context.handle(
        _templateIdMeta,
        templateId.isAcceptableOrUnknown(data['template_id']!, _templateIdMeta),
      );
    }
    if (data.containsKey('timezone_id')) {
      context.handle(
        _timezoneIdMeta,
        timezoneId.isAcceptableOrUnknown(data['timezone_id']!, _timezoneIdMeta),
      );
    } else if (isInserting) {
      context.missing(_timezoneIdMeta);
    }
    if (data.containsKey('start_date')) {
      context.handle(
        _startDateMeta,
        startDate.isAcceptableOrUnknown(data['start_date']!, _startDateMeta),
      );
    } else if (isInserting) {
      context.missing(_startDateMeta);
    }
    if (data.containsKey('end_date')) {
      context.handle(
        _endDateMeta,
        endDate.isAcceptableOrUnknown(data['end_date']!, _endDateMeta),
      );
    }
    if (data.containsKey('local_minute_of_day')) {
      context.handle(
        _localMinuteOfDayMeta,
        localMinuteOfDay.isAcceptableOrUnknown(
          data['local_minute_of_day']!,
          _localMinuteOfDayMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_localMinuteOfDayMeta);
    }
    if (data.containsKey('frequency')) {
      context.handle(
        _frequencyMeta,
        frequency.isAcceptableOrUnknown(data['frequency']!, _frequencyMeta),
      );
    } else if (isInserting) {
      context.missing(_frequencyMeta);
    }
    if (data.containsKey('interval_days')) {
      context.handle(
        _intervalDaysMeta,
        intervalDays.isAcceptableOrUnknown(
          data['interval_days']!,
          _intervalDaysMeta,
        ),
      );
    }
    if (data.containsKey('paused')) {
      context.handle(
        _pausedMeta,
        paused.isAcceptableOrUnknown(data['paused']!, _pausedMeta),
      );
    }
    if (data.containsKey('next_scan_from_ms')) {
      context.handle(
        _nextScanFromMsMeta,
        nextScanFromMs.isAcceptableOrUnknown(
          data['next_scan_from_ms']!,
          _nextScanFromMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_nextScanFromMsMeta);
    }
    if (data.containsKey('deleted_at_ms')) {
      context.handle(
        _deletedAtMsMeta,
        deletedAtMs.isAcceptableOrUnknown(
          data['deleted_at_ms']!,
          _deletedAtMsMeta,
        ),
      );
    }
    if (data.containsKey('created_at_ms')) {
      context.handle(
        _createdAtMsMeta,
        createdAtMs.isAcceptableOrUnknown(
          data['created_at_ms']!,
          _createdAtMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_createdAtMsMeta);
    }
    if (data.containsKey('updated_at_ms')) {
      context.handle(
        _updatedAtMsMeta,
        updatedAtMs.isAcceptableOrUnknown(
          data['updated_at_ms']!,
          _updatedAtMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {templateId},
  ];
  @override
  ScheduledPlanRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ScheduledPlanRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      templateId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}template_id'],
      ),
      timezoneId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}timezone_id'],
      )!,
      startDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}start_date'],
      )!,
      endDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}end_date'],
      ),
      localMinuteOfDay: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}local_minute_of_day'],
      )!,
      frequency: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}frequency'],
      )!,
      intervalDays: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}interval_days'],
      ),
      paused: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}paused'],
      )!,
      nextScanFromMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}next_scan_from_ms'],
      )!,
      deletedAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at_ms'],
      ),
      createdAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at_ms'],
      )!,
      updatedAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at_ms'],
      )!,
    );
  }

  @override
  $ScheduledPlansTable createAlias(String alias) {
    return $ScheduledPlansTable(attachedDatabase, alias);
  }
}

class ScheduledPlanRow extends DataClass
    implements Insertable<ScheduledPlanRow> {
  final int id;

  /// Ordinary template holding the transaction fields of this plan.
  ///
  /// Restricted so a template owned by a plan is never deleted by the ordinary
  /// template maintenance path; deleting the plan clears the relation first.
  final int? templateId;

  /// Offline IANA identifier the rule is evaluated in.
  final String timezoneId;

  /// Inclusive first nominal day, fixed width `YYYY-MM-DD`.
  final String startDate;

  /// Inclusive last nominal day, null when the plan never ends.
  final String? endDate;

  /// Wall clock time of day in [timezoneId], minutes from local midnight.
  final int localMinuteOfDay;

  /// Calendar rule kind: `daily`, `weekly`, `monthly`, `yearly`, `every_n_days`.
  final String frequency;

  /// Positive day interval of `every_n_days`, null for every other rule.
  final int? intervalDays;

  /// Whether the plan itself is paused. The global switch stays separate.
  final bool paused;

  /// Inclusive UTC boundary the next scan starts from.
  final int nextScanFromMs;

  /// Soft delete marker: history stays readable, nothing is generated after it.
  final int? deletedAtMs;
  final int createdAtMs;
  final int updatedAtMs;
  const ScheduledPlanRow({
    required this.id,
    this.templateId,
    required this.timezoneId,
    required this.startDate,
    this.endDate,
    required this.localMinuteOfDay,
    required this.frequency,
    this.intervalDays,
    required this.paused,
    required this.nextScanFromMs,
    this.deletedAtMs,
    required this.createdAtMs,
    required this.updatedAtMs,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    if (!nullToAbsent || templateId != null) {
      map['template_id'] = Variable<int>(templateId);
    }
    map['timezone_id'] = Variable<String>(timezoneId);
    map['start_date'] = Variable<String>(startDate);
    if (!nullToAbsent || endDate != null) {
      map['end_date'] = Variable<String>(endDate);
    }
    map['local_minute_of_day'] = Variable<int>(localMinuteOfDay);
    map['frequency'] = Variable<String>(frequency);
    if (!nullToAbsent || intervalDays != null) {
      map['interval_days'] = Variable<int>(intervalDays);
    }
    map['paused'] = Variable<bool>(paused);
    map['next_scan_from_ms'] = Variable<int>(nextScanFromMs);
    if (!nullToAbsent || deletedAtMs != null) {
      map['deleted_at_ms'] = Variable<int>(deletedAtMs);
    }
    map['created_at_ms'] = Variable<int>(createdAtMs);
    map['updated_at_ms'] = Variable<int>(updatedAtMs);
    return map;
  }

  ScheduledPlansCompanion toCompanion(bool nullToAbsent) {
    return ScheduledPlansCompanion(
      id: Value(id),
      templateId: templateId == null && nullToAbsent
          ? const Value.absent()
          : Value(templateId),
      timezoneId: Value(timezoneId),
      startDate: Value(startDate),
      endDate: endDate == null && nullToAbsent
          ? const Value.absent()
          : Value(endDate),
      localMinuteOfDay: Value(localMinuteOfDay),
      frequency: Value(frequency),
      intervalDays: intervalDays == null && nullToAbsent
          ? const Value.absent()
          : Value(intervalDays),
      paused: Value(paused),
      nextScanFromMs: Value(nextScanFromMs),
      deletedAtMs: deletedAtMs == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAtMs),
      createdAtMs: Value(createdAtMs),
      updatedAtMs: Value(updatedAtMs),
    );
  }

  factory ScheduledPlanRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ScheduledPlanRow(
      id: serializer.fromJson<int>(json['id']),
      templateId: serializer.fromJson<int?>(json['templateId']),
      timezoneId: serializer.fromJson<String>(json['timezoneId']),
      startDate: serializer.fromJson<String>(json['startDate']),
      endDate: serializer.fromJson<String?>(json['endDate']),
      localMinuteOfDay: serializer.fromJson<int>(json['localMinuteOfDay']),
      frequency: serializer.fromJson<String>(json['frequency']),
      intervalDays: serializer.fromJson<int?>(json['intervalDays']),
      paused: serializer.fromJson<bool>(json['paused']),
      nextScanFromMs: serializer.fromJson<int>(json['nextScanFromMs']),
      deletedAtMs: serializer.fromJson<int?>(json['deletedAtMs']),
      createdAtMs: serializer.fromJson<int>(json['createdAtMs']),
      updatedAtMs: serializer.fromJson<int>(json['updatedAtMs']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'templateId': serializer.toJson<int?>(templateId),
      'timezoneId': serializer.toJson<String>(timezoneId),
      'startDate': serializer.toJson<String>(startDate),
      'endDate': serializer.toJson<String?>(endDate),
      'localMinuteOfDay': serializer.toJson<int>(localMinuteOfDay),
      'frequency': serializer.toJson<String>(frequency),
      'intervalDays': serializer.toJson<int?>(intervalDays),
      'paused': serializer.toJson<bool>(paused),
      'nextScanFromMs': serializer.toJson<int>(nextScanFromMs),
      'deletedAtMs': serializer.toJson<int?>(deletedAtMs),
      'createdAtMs': serializer.toJson<int>(createdAtMs),
      'updatedAtMs': serializer.toJson<int>(updatedAtMs),
    };
  }

  ScheduledPlanRow copyWith({
    int? id,
    Value<int?> templateId = const Value.absent(),
    String? timezoneId,
    String? startDate,
    Value<String?> endDate = const Value.absent(),
    int? localMinuteOfDay,
    String? frequency,
    Value<int?> intervalDays = const Value.absent(),
    bool? paused,
    int? nextScanFromMs,
    Value<int?> deletedAtMs = const Value.absent(),
    int? createdAtMs,
    int? updatedAtMs,
  }) => ScheduledPlanRow(
    id: id ?? this.id,
    templateId: templateId.present ? templateId.value : this.templateId,
    timezoneId: timezoneId ?? this.timezoneId,
    startDate: startDate ?? this.startDate,
    endDate: endDate.present ? endDate.value : this.endDate,
    localMinuteOfDay: localMinuteOfDay ?? this.localMinuteOfDay,
    frequency: frequency ?? this.frequency,
    intervalDays: intervalDays.present ? intervalDays.value : this.intervalDays,
    paused: paused ?? this.paused,
    nextScanFromMs: nextScanFromMs ?? this.nextScanFromMs,
    deletedAtMs: deletedAtMs.present ? deletedAtMs.value : this.deletedAtMs,
    createdAtMs: createdAtMs ?? this.createdAtMs,
    updatedAtMs: updatedAtMs ?? this.updatedAtMs,
  );
  ScheduledPlanRow copyWithCompanion(ScheduledPlansCompanion data) {
    return ScheduledPlanRow(
      id: data.id.present ? data.id.value : this.id,
      templateId: data.templateId.present
          ? data.templateId.value
          : this.templateId,
      timezoneId: data.timezoneId.present
          ? data.timezoneId.value
          : this.timezoneId,
      startDate: data.startDate.present ? data.startDate.value : this.startDate,
      endDate: data.endDate.present ? data.endDate.value : this.endDate,
      localMinuteOfDay: data.localMinuteOfDay.present
          ? data.localMinuteOfDay.value
          : this.localMinuteOfDay,
      frequency: data.frequency.present ? data.frequency.value : this.frequency,
      intervalDays: data.intervalDays.present
          ? data.intervalDays.value
          : this.intervalDays,
      paused: data.paused.present ? data.paused.value : this.paused,
      nextScanFromMs: data.nextScanFromMs.present
          ? data.nextScanFromMs.value
          : this.nextScanFromMs,
      deletedAtMs: data.deletedAtMs.present
          ? data.deletedAtMs.value
          : this.deletedAtMs,
      createdAtMs: data.createdAtMs.present
          ? data.createdAtMs.value
          : this.createdAtMs,
      updatedAtMs: data.updatedAtMs.present
          ? data.updatedAtMs.value
          : this.updatedAtMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ScheduledPlanRow(')
          ..write('id: $id, ')
          ..write('templateId: $templateId, ')
          ..write('timezoneId: $timezoneId, ')
          ..write('startDate: $startDate, ')
          ..write('endDate: $endDate, ')
          ..write('localMinuteOfDay: $localMinuteOfDay, ')
          ..write('frequency: $frequency, ')
          ..write('intervalDays: $intervalDays, ')
          ..write('paused: $paused, ')
          ..write('nextScanFromMs: $nextScanFromMs, ')
          ..write('deletedAtMs: $deletedAtMs, ')
          ..write('createdAtMs: $createdAtMs, ')
          ..write('updatedAtMs: $updatedAtMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    templateId,
    timezoneId,
    startDate,
    endDate,
    localMinuteOfDay,
    frequency,
    intervalDays,
    paused,
    nextScanFromMs,
    deletedAtMs,
    createdAtMs,
    updatedAtMs,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ScheduledPlanRow &&
          other.id == this.id &&
          other.templateId == this.templateId &&
          other.timezoneId == this.timezoneId &&
          other.startDate == this.startDate &&
          other.endDate == this.endDate &&
          other.localMinuteOfDay == this.localMinuteOfDay &&
          other.frequency == this.frequency &&
          other.intervalDays == this.intervalDays &&
          other.paused == this.paused &&
          other.nextScanFromMs == this.nextScanFromMs &&
          other.deletedAtMs == this.deletedAtMs &&
          other.createdAtMs == this.createdAtMs &&
          other.updatedAtMs == this.updatedAtMs);
}

class ScheduledPlansCompanion extends UpdateCompanion<ScheduledPlanRow> {
  final Value<int> id;
  final Value<int?> templateId;
  final Value<String> timezoneId;
  final Value<String> startDate;
  final Value<String?> endDate;
  final Value<int> localMinuteOfDay;
  final Value<String> frequency;
  final Value<int?> intervalDays;
  final Value<bool> paused;
  final Value<int> nextScanFromMs;
  final Value<int?> deletedAtMs;
  final Value<int> createdAtMs;
  final Value<int> updatedAtMs;
  const ScheduledPlansCompanion({
    this.id = const Value.absent(),
    this.templateId = const Value.absent(),
    this.timezoneId = const Value.absent(),
    this.startDate = const Value.absent(),
    this.endDate = const Value.absent(),
    this.localMinuteOfDay = const Value.absent(),
    this.frequency = const Value.absent(),
    this.intervalDays = const Value.absent(),
    this.paused = const Value.absent(),
    this.nextScanFromMs = const Value.absent(),
    this.deletedAtMs = const Value.absent(),
    this.createdAtMs = const Value.absent(),
    this.updatedAtMs = const Value.absent(),
  });
  ScheduledPlansCompanion.insert({
    this.id = const Value.absent(),
    this.templateId = const Value.absent(),
    required String timezoneId,
    required String startDate,
    this.endDate = const Value.absent(),
    required int localMinuteOfDay,
    required String frequency,
    this.intervalDays = const Value.absent(),
    this.paused = const Value.absent(),
    required int nextScanFromMs,
    this.deletedAtMs = const Value.absent(),
    required int createdAtMs,
    required int updatedAtMs,
  }) : timezoneId = Value(timezoneId),
       startDate = Value(startDate),
       localMinuteOfDay = Value(localMinuteOfDay),
       frequency = Value(frequency),
       nextScanFromMs = Value(nextScanFromMs),
       createdAtMs = Value(createdAtMs),
       updatedAtMs = Value(updatedAtMs);
  static Insertable<ScheduledPlanRow> custom({
    Expression<int>? id,
    Expression<int>? templateId,
    Expression<String>? timezoneId,
    Expression<String>? startDate,
    Expression<String>? endDate,
    Expression<int>? localMinuteOfDay,
    Expression<String>? frequency,
    Expression<int>? intervalDays,
    Expression<bool>? paused,
    Expression<int>? nextScanFromMs,
    Expression<int>? deletedAtMs,
    Expression<int>? createdAtMs,
    Expression<int>? updatedAtMs,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (templateId != null) 'template_id': templateId,
      if (timezoneId != null) 'timezone_id': timezoneId,
      if (startDate != null) 'start_date': startDate,
      if (endDate != null) 'end_date': endDate,
      if (localMinuteOfDay != null) 'local_minute_of_day': localMinuteOfDay,
      if (frequency != null) 'frequency': frequency,
      if (intervalDays != null) 'interval_days': intervalDays,
      if (paused != null) 'paused': paused,
      if (nextScanFromMs != null) 'next_scan_from_ms': nextScanFromMs,
      if (deletedAtMs != null) 'deleted_at_ms': deletedAtMs,
      if (createdAtMs != null) 'created_at_ms': createdAtMs,
      if (updatedAtMs != null) 'updated_at_ms': updatedAtMs,
    });
  }

  ScheduledPlansCompanion copyWith({
    Value<int>? id,
    Value<int?>? templateId,
    Value<String>? timezoneId,
    Value<String>? startDate,
    Value<String?>? endDate,
    Value<int>? localMinuteOfDay,
    Value<String>? frequency,
    Value<int?>? intervalDays,
    Value<bool>? paused,
    Value<int>? nextScanFromMs,
    Value<int?>? deletedAtMs,
    Value<int>? createdAtMs,
    Value<int>? updatedAtMs,
  }) {
    return ScheduledPlansCompanion(
      id: id ?? this.id,
      templateId: templateId ?? this.templateId,
      timezoneId: timezoneId ?? this.timezoneId,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      localMinuteOfDay: localMinuteOfDay ?? this.localMinuteOfDay,
      frequency: frequency ?? this.frequency,
      intervalDays: intervalDays ?? this.intervalDays,
      paused: paused ?? this.paused,
      nextScanFromMs: nextScanFromMs ?? this.nextScanFromMs,
      deletedAtMs: deletedAtMs ?? this.deletedAtMs,
      createdAtMs: createdAtMs ?? this.createdAtMs,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (templateId.present) {
      map['template_id'] = Variable<int>(templateId.value);
    }
    if (timezoneId.present) {
      map['timezone_id'] = Variable<String>(timezoneId.value);
    }
    if (startDate.present) {
      map['start_date'] = Variable<String>(startDate.value);
    }
    if (endDate.present) {
      map['end_date'] = Variable<String>(endDate.value);
    }
    if (localMinuteOfDay.present) {
      map['local_minute_of_day'] = Variable<int>(localMinuteOfDay.value);
    }
    if (frequency.present) {
      map['frequency'] = Variable<String>(frequency.value);
    }
    if (intervalDays.present) {
      map['interval_days'] = Variable<int>(intervalDays.value);
    }
    if (paused.present) {
      map['paused'] = Variable<bool>(paused.value);
    }
    if (nextScanFromMs.present) {
      map['next_scan_from_ms'] = Variable<int>(nextScanFromMs.value);
    }
    if (deletedAtMs.present) {
      map['deleted_at_ms'] = Variable<int>(deletedAtMs.value);
    }
    if (createdAtMs.present) {
      map['created_at_ms'] = Variable<int>(createdAtMs.value);
    }
    if (updatedAtMs.present) {
      map['updated_at_ms'] = Variable<int>(updatedAtMs.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ScheduledPlansCompanion(')
          ..write('id: $id, ')
          ..write('templateId: $templateId, ')
          ..write('timezoneId: $timezoneId, ')
          ..write('startDate: $startDate, ')
          ..write('endDate: $endDate, ')
          ..write('localMinuteOfDay: $localMinuteOfDay, ')
          ..write('frequency: $frequency, ')
          ..write('intervalDays: $intervalDays, ')
          ..write('paused: $paused, ')
          ..write('nextScanFromMs: $nextScanFromMs, ')
          ..write('deletedAtMs: $deletedAtMs, ')
          ..write('createdAtMs: $createdAtMs, ')
          ..write('updatedAtMs: $updatedAtMs')
          ..write(')'))
        .toString();
  }
}

class $ScheduledOccurrencesTable extends ScheduledOccurrences
    with TableInfo<$ScheduledOccurrencesTable, ScheduledOccurrenceRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ScheduledOccurrencesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _planIdMeta = const VerificationMeta('planId');
  @override
  late final GeneratedColumn<int> planId = GeneratedColumn<int>(
    'plan_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES scheduled_plans (id) ON DELETE RESTRICT',
    ),
  );
  static const VerificationMeta _scheduledLocalDateMeta =
      const VerificationMeta('scheduledLocalDate');
  @override
  late final GeneratedColumn<String> scheduledLocalDate =
      GeneratedColumn<String>(
        'scheduled_local_date',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      );
  static const VerificationMeta _timezoneIdMeta = const VerificationMeta(
    'timezoneId',
  );
  @override
  late final GeneratedColumn<String> timezoneId = GeneratedColumn<String>(
    'timezone_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _actualOccurredAtMsMeta =
      const VerificationMeta('actualOccurredAtMs');
  @override
  late final GeneratedColumn<int> actualOccurredAtMs = GeneratedColumn<int>(
    'actual_occurred_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _actualLocalDateMeta = const VerificationMeta(
    'actualLocalDate',
  );
  @override
  late final GeneratedColumn<String> actualLocalDate = GeneratedColumn<String>(
    'actual_local_date',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _utcOffsetMinutesMeta = const VerificationMeta(
    'utcOffsetMinutes',
  );
  @override
  late final GeneratedColumn<int> utcOffsetMinutes = GeneratedColumn<int>(
    'utc_offset_minutes',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _skipReasonMeta = const VerificationMeta(
    'skipReason',
  );
  @override
  late final GeneratedColumn<String> skipReason = GeneratedColumn<String>(
    'skip_reason',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _planNameMeta = const VerificationMeta(
    'planName',
  );
  @override
  late final GeneratedColumn<String> planName = GeneratedColumn<String>(
    'plan_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sourceAccountIdMeta = const VerificationMeta(
    'sourceAccountId',
  );
  @override
  late final GeneratedColumn<int> sourceAccountId = GeneratedColumn<int>(
    'source_account_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _amountMinorMeta = const VerificationMeta(
    'amountMinor',
  );
  @override
  late final GeneratedColumn<int> amountMinor = GeneratedColumn<int>(
    'amount_minor',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _currencyCodeMeta = const VerificationMeta(
    'currencyCode',
  );
  @override
  late final GeneratedColumn<String> currencyCode = GeneratedColumn<String>(
    'currency_code',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _destinationAccountIdMeta =
      const VerificationMeta('destinationAccountId');
  @override
  late final GeneratedColumn<int> destinationAccountId = GeneratedColumn<int>(
    'destination_account_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _destinationAmountMinorMeta =
      const VerificationMeta('destinationAmountMinor');
  @override
  late final GeneratedColumn<int> destinationAmountMinor = GeneratedColumn<int>(
    'destination_amount_minor',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _destinationCurrencyCodeMeta =
      const VerificationMeta('destinationCurrencyCode');
  @override
  late final GeneratedColumn<String> destinationCurrencyCode =
      GeneratedColumn<String>(
        'destination_currency_code',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _categoryIdMeta = const VerificationMeta(
    'categoryId',
  );
  @override
  late final GeneratedColumn<int> categoryId = GeneratedColumn<int>(
    'category_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _noteMeta = const VerificationMeta('note');
  @override
  late final GeneratedColumn<String> note = GeneratedColumn<String>(
    'note',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _tagIdsJsonMeta = const VerificationMeta(
    'tagIdsJson',
  );
  @override
  late final GeneratedColumn<String> tagIdsJson = GeneratedColumn<String>(
    'tag_ids_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _failureCodeMeta = const VerificationMeta(
    'failureCode',
  );
  @override
  late final GeneratedColumn<String> failureCode = GeneratedColumn<String>(
    'failure_code',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _failureFieldMeta = const VerificationMeta(
    'failureField',
  );
  @override
  late final GeneratedColumn<String> failureField = GeneratedColumn<String>(
    'failure_field',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _failureMessageMeta = const VerificationMeta(
    'failureMessage',
  );
  @override
  late final GeneratedColumn<String> failureMessage = GeneratedColumn<String>(
    'failure_message',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMsMeta = const VerificationMeta(
    'createdAtMs',
  );
  @override
  late final GeneratedColumn<int> createdAtMs = GeneratedColumn<int>(
    'created_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMsMeta = const VerificationMeta(
    'updatedAtMs',
  );
  @override
  late final GeneratedColumn<int> updatedAtMs = GeneratedColumn<int>(
    'updated_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    planId,
    scheduledLocalDate,
    timezoneId,
    actualOccurredAtMs,
    actualLocalDate,
    utcOffsetMinutes,
    status,
    skipReason,
    planName,
    kind,
    sourceAccountId,
    amountMinor,
    currencyCode,
    destinationAccountId,
    destinationAmountMinor,
    destinationCurrencyCode,
    categoryId,
    note,
    tagIdsJson,
    failureCode,
    failureField,
    failureMessage,
    createdAtMs,
    updatedAtMs,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'scheduled_occurrences';
  @override
  VerificationContext validateIntegrity(
    Insertable<ScheduledOccurrenceRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('plan_id')) {
      context.handle(
        _planIdMeta,
        planId.isAcceptableOrUnknown(data['plan_id']!, _planIdMeta),
      );
    } else if (isInserting) {
      context.missing(_planIdMeta);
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
    if (data.containsKey('timezone_id')) {
      context.handle(
        _timezoneIdMeta,
        timezoneId.isAcceptableOrUnknown(data['timezone_id']!, _timezoneIdMeta),
      );
    } else if (isInserting) {
      context.missing(_timezoneIdMeta);
    }
    if (data.containsKey('actual_occurred_at_ms')) {
      context.handle(
        _actualOccurredAtMsMeta,
        actualOccurredAtMs.isAcceptableOrUnknown(
          data['actual_occurred_at_ms']!,
          _actualOccurredAtMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_actualOccurredAtMsMeta);
    }
    if (data.containsKey('actual_local_date')) {
      context.handle(
        _actualLocalDateMeta,
        actualLocalDate.isAcceptableOrUnknown(
          data['actual_local_date']!,
          _actualLocalDateMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_actualLocalDateMeta);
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
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    } else if (isInserting) {
      context.missing(_statusMeta);
    }
    if (data.containsKey('skip_reason')) {
      context.handle(
        _skipReasonMeta,
        skipReason.isAcceptableOrUnknown(data['skip_reason']!, _skipReasonMeta),
      );
    }
    if (data.containsKey('plan_name')) {
      context.handle(
        _planNameMeta,
        planName.isAcceptableOrUnknown(data['plan_name']!, _planNameMeta),
      );
    } else if (isInserting) {
      context.missing(_planNameMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('source_account_id')) {
      context.handle(
        _sourceAccountIdMeta,
        sourceAccountId.isAcceptableOrUnknown(
          data['source_account_id']!,
          _sourceAccountIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_sourceAccountIdMeta);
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
    if (data.containsKey('destination_account_id')) {
      context.handle(
        _destinationAccountIdMeta,
        destinationAccountId.isAcceptableOrUnknown(
          data['destination_account_id']!,
          _destinationAccountIdMeta,
        ),
      );
    }
    if (data.containsKey('destination_amount_minor')) {
      context.handle(
        _destinationAmountMinorMeta,
        destinationAmountMinor.isAcceptableOrUnknown(
          data['destination_amount_minor']!,
          _destinationAmountMinorMeta,
        ),
      );
    }
    if (data.containsKey('destination_currency_code')) {
      context.handle(
        _destinationCurrencyCodeMeta,
        destinationCurrencyCode.isAcceptableOrUnknown(
          data['destination_currency_code']!,
          _destinationCurrencyCodeMeta,
        ),
      );
    }
    if (data.containsKey('category_id')) {
      context.handle(
        _categoryIdMeta,
        categoryId.isAcceptableOrUnknown(data['category_id']!, _categoryIdMeta),
      );
    }
    if (data.containsKey('note')) {
      context.handle(
        _noteMeta,
        note.isAcceptableOrUnknown(data['note']!, _noteMeta),
      );
    }
    if (data.containsKey('tag_ids_json')) {
      context.handle(
        _tagIdsJsonMeta,
        tagIdsJson.isAcceptableOrUnknown(
          data['tag_ids_json']!,
          _tagIdsJsonMeta,
        ),
      );
    }
    if (data.containsKey('failure_code')) {
      context.handle(
        _failureCodeMeta,
        failureCode.isAcceptableOrUnknown(
          data['failure_code']!,
          _failureCodeMeta,
        ),
      );
    }
    if (data.containsKey('failure_field')) {
      context.handle(
        _failureFieldMeta,
        failureField.isAcceptableOrUnknown(
          data['failure_field']!,
          _failureFieldMeta,
        ),
      );
    }
    if (data.containsKey('failure_message')) {
      context.handle(
        _failureMessageMeta,
        failureMessage.isAcceptableOrUnknown(
          data['failure_message']!,
          _failureMessageMeta,
        ),
      );
    }
    if (data.containsKey('created_at_ms')) {
      context.handle(
        _createdAtMsMeta,
        createdAtMs.isAcceptableOrUnknown(
          data['created_at_ms']!,
          _createdAtMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_createdAtMsMeta);
    }
    if (data.containsKey('updated_at_ms')) {
      context.handle(
        _updatedAtMsMeta,
        updatedAtMs.isAcceptableOrUnknown(
          data['updated_at_ms']!,
          _updatedAtMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ScheduledOccurrenceRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ScheduledOccurrenceRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      planId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}plan_id'],
      )!,
      scheduledLocalDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}scheduled_local_date'],
      )!,
      timezoneId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}timezone_id'],
      )!,
      actualOccurredAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}actual_occurred_at_ms'],
      )!,
      actualLocalDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}actual_local_date'],
      )!,
      utcOffsetMinutes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}utc_offset_minutes'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      skipReason: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}skip_reason'],
      ),
      planName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}plan_name'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      sourceAccountId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}source_account_id'],
      )!,
      amountMinor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}amount_minor'],
      )!,
      currencyCode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}currency_code'],
      )!,
      destinationAccountId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}destination_account_id'],
      ),
      destinationAmountMinor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}destination_amount_minor'],
      ),
      destinationCurrencyCode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}destination_currency_code'],
      ),
      categoryId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}category_id'],
      ),
      note: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}note'],
      )!,
      tagIdsJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tag_ids_json'],
      )!,
      failureCode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}failure_code'],
      ),
      failureField: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}failure_field'],
      ),
      failureMessage: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}failure_message'],
      ),
      createdAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at_ms'],
      )!,
      updatedAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at_ms'],
      )!,
    );
  }

  @override
  $ScheduledOccurrencesTable createAlias(String alias) {
    return $ScheduledOccurrencesTable(attachedDatabase, alias);
  }
}

class ScheduledOccurrenceRow extends DataClass
    implements Insertable<ScheduledOccurrenceRow> {
  final int id;
  final int planId;

  /// Nominal day of the rule, `YYYY-MM-DD`; the de-duplication identity.
  final String scheduledLocalDate;

  /// Plan zone the nominal wall clock was resolved in.
  final String timezoneId;

  /// Resolved UTC instant actually recorded on the transaction.
  final int actualOccurredAtMs;

  /// Local calendar day of [actualOccurredAtMs] in [timezoneId].
  final String actualLocalDate;
  final int utcOffsetMinutes;

  /// `pending`, `posted`, `skipped` or `cancelled`.
  final String status;

  /// Why a `skipped` row was not posted: `plan_paused` or `auto_post_disabled`.
  final String? skipReason;
  final String planName;
  final String kind;
  final int sourceAccountId;
  final int amountMinor;

  /// Source side currency this amount was captured with.
  ///
  /// Posting compares it with the latest account currency, so an amount is never
  /// reinterpreted after the account gained or lost its currency lock.
  final String currencyCode;
  final int? destinationAccountId;
  final int? destinationAmountMinor;

  /// Destination side currency, present exactly when the target account is.
  final String? destinationCurrencyCode;
  final int? categoryId;
  final String note;

  /// Snapshot of the final tag set, as a JSON array of tag ids.
  final String tagIdsJson;

  /// Structured failure of the last posting attempt; null while clean.
  final String? failureCode;

  /// Field of the occurrence the failure points at, for the correction form.
  final String? failureField;
  final String? failureMessage;
  final int createdAtMs;
  final int updatedAtMs;
  const ScheduledOccurrenceRow({
    required this.id,
    required this.planId,
    required this.scheduledLocalDate,
    required this.timezoneId,
    required this.actualOccurredAtMs,
    required this.actualLocalDate,
    required this.utcOffsetMinutes,
    required this.status,
    this.skipReason,
    required this.planName,
    required this.kind,
    required this.sourceAccountId,
    required this.amountMinor,
    required this.currencyCode,
    this.destinationAccountId,
    this.destinationAmountMinor,
    this.destinationCurrencyCode,
    this.categoryId,
    required this.note,
    required this.tagIdsJson,
    this.failureCode,
    this.failureField,
    this.failureMessage,
    required this.createdAtMs,
    required this.updatedAtMs,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['plan_id'] = Variable<int>(planId);
    map['scheduled_local_date'] = Variable<String>(scheduledLocalDate);
    map['timezone_id'] = Variable<String>(timezoneId);
    map['actual_occurred_at_ms'] = Variable<int>(actualOccurredAtMs);
    map['actual_local_date'] = Variable<String>(actualLocalDate);
    map['utc_offset_minutes'] = Variable<int>(utcOffsetMinutes);
    map['status'] = Variable<String>(status);
    if (!nullToAbsent || skipReason != null) {
      map['skip_reason'] = Variable<String>(skipReason);
    }
    map['plan_name'] = Variable<String>(planName);
    map['kind'] = Variable<String>(kind);
    map['source_account_id'] = Variable<int>(sourceAccountId);
    map['amount_minor'] = Variable<int>(amountMinor);
    map['currency_code'] = Variable<String>(currencyCode);
    if (!nullToAbsent || destinationAccountId != null) {
      map['destination_account_id'] = Variable<int>(destinationAccountId);
    }
    if (!nullToAbsent || destinationAmountMinor != null) {
      map['destination_amount_minor'] = Variable<int>(destinationAmountMinor);
    }
    if (!nullToAbsent || destinationCurrencyCode != null) {
      map['destination_currency_code'] = Variable<String>(
        destinationCurrencyCode,
      );
    }
    if (!nullToAbsent || categoryId != null) {
      map['category_id'] = Variable<int>(categoryId);
    }
    map['note'] = Variable<String>(note);
    map['tag_ids_json'] = Variable<String>(tagIdsJson);
    if (!nullToAbsent || failureCode != null) {
      map['failure_code'] = Variable<String>(failureCode);
    }
    if (!nullToAbsent || failureField != null) {
      map['failure_field'] = Variable<String>(failureField);
    }
    if (!nullToAbsent || failureMessage != null) {
      map['failure_message'] = Variable<String>(failureMessage);
    }
    map['created_at_ms'] = Variable<int>(createdAtMs);
    map['updated_at_ms'] = Variable<int>(updatedAtMs);
    return map;
  }

  ScheduledOccurrencesCompanion toCompanion(bool nullToAbsent) {
    return ScheduledOccurrencesCompanion(
      id: Value(id),
      planId: Value(planId),
      scheduledLocalDate: Value(scheduledLocalDate),
      timezoneId: Value(timezoneId),
      actualOccurredAtMs: Value(actualOccurredAtMs),
      actualLocalDate: Value(actualLocalDate),
      utcOffsetMinutes: Value(utcOffsetMinutes),
      status: Value(status),
      skipReason: skipReason == null && nullToAbsent
          ? const Value.absent()
          : Value(skipReason),
      planName: Value(planName),
      kind: Value(kind),
      sourceAccountId: Value(sourceAccountId),
      amountMinor: Value(amountMinor),
      currencyCode: Value(currencyCode),
      destinationAccountId: destinationAccountId == null && nullToAbsent
          ? const Value.absent()
          : Value(destinationAccountId),
      destinationAmountMinor: destinationAmountMinor == null && nullToAbsent
          ? const Value.absent()
          : Value(destinationAmountMinor),
      destinationCurrencyCode: destinationCurrencyCode == null && nullToAbsent
          ? const Value.absent()
          : Value(destinationCurrencyCode),
      categoryId: categoryId == null && nullToAbsent
          ? const Value.absent()
          : Value(categoryId),
      note: Value(note),
      tagIdsJson: Value(tagIdsJson),
      failureCode: failureCode == null && nullToAbsent
          ? const Value.absent()
          : Value(failureCode),
      failureField: failureField == null && nullToAbsent
          ? const Value.absent()
          : Value(failureField),
      failureMessage: failureMessage == null && nullToAbsent
          ? const Value.absent()
          : Value(failureMessage),
      createdAtMs: Value(createdAtMs),
      updatedAtMs: Value(updatedAtMs),
    );
  }

  factory ScheduledOccurrenceRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ScheduledOccurrenceRow(
      id: serializer.fromJson<int>(json['id']),
      planId: serializer.fromJson<int>(json['planId']),
      scheduledLocalDate: serializer.fromJson<String>(
        json['scheduledLocalDate'],
      ),
      timezoneId: serializer.fromJson<String>(json['timezoneId']),
      actualOccurredAtMs: serializer.fromJson<int>(json['actualOccurredAtMs']),
      actualLocalDate: serializer.fromJson<String>(json['actualLocalDate']),
      utcOffsetMinutes: serializer.fromJson<int>(json['utcOffsetMinutes']),
      status: serializer.fromJson<String>(json['status']),
      skipReason: serializer.fromJson<String?>(json['skipReason']),
      planName: serializer.fromJson<String>(json['planName']),
      kind: serializer.fromJson<String>(json['kind']),
      sourceAccountId: serializer.fromJson<int>(json['sourceAccountId']),
      amountMinor: serializer.fromJson<int>(json['amountMinor']),
      currencyCode: serializer.fromJson<String>(json['currencyCode']),
      destinationAccountId: serializer.fromJson<int?>(
        json['destinationAccountId'],
      ),
      destinationAmountMinor: serializer.fromJson<int?>(
        json['destinationAmountMinor'],
      ),
      destinationCurrencyCode: serializer.fromJson<String?>(
        json['destinationCurrencyCode'],
      ),
      categoryId: serializer.fromJson<int?>(json['categoryId']),
      note: serializer.fromJson<String>(json['note']),
      tagIdsJson: serializer.fromJson<String>(json['tagIdsJson']),
      failureCode: serializer.fromJson<String?>(json['failureCode']),
      failureField: serializer.fromJson<String?>(json['failureField']),
      failureMessage: serializer.fromJson<String?>(json['failureMessage']),
      createdAtMs: serializer.fromJson<int>(json['createdAtMs']),
      updatedAtMs: serializer.fromJson<int>(json['updatedAtMs']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'planId': serializer.toJson<int>(planId),
      'scheduledLocalDate': serializer.toJson<String>(scheduledLocalDate),
      'timezoneId': serializer.toJson<String>(timezoneId),
      'actualOccurredAtMs': serializer.toJson<int>(actualOccurredAtMs),
      'actualLocalDate': serializer.toJson<String>(actualLocalDate),
      'utcOffsetMinutes': serializer.toJson<int>(utcOffsetMinutes),
      'status': serializer.toJson<String>(status),
      'skipReason': serializer.toJson<String?>(skipReason),
      'planName': serializer.toJson<String>(planName),
      'kind': serializer.toJson<String>(kind),
      'sourceAccountId': serializer.toJson<int>(sourceAccountId),
      'amountMinor': serializer.toJson<int>(amountMinor),
      'currencyCode': serializer.toJson<String>(currencyCode),
      'destinationAccountId': serializer.toJson<int?>(destinationAccountId),
      'destinationAmountMinor': serializer.toJson<int?>(destinationAmountMinor),
      'destinationCurrencyCode': serializer.toJson<String?>(
        destinationCurrencyCode,
      ),
      'categoryId': serializer.toJson<int?>(categoryId),
      'note': serializer.toJson<String>(note),
      'tagIdsJson': serializer.toJson<String>(tagIdsJson),
      'failureCode': serializer.toJson<String?>(failureCode),
      'failureField': serializer.toJson<String?>(failureField),
      'failureMessage': serializer.toJson<String?>(failureMessage),
      'createdAtMs': serializer.toJson<int>(createdAtMs),
      'updatedAtMs': serializer.toJson<int>(updatedAtMs),
    };
  }

  ScheduledOccurrenceRow copyWith({
    int? id,
    int? planId,
    String? scheduledLocalDate,
    String? timezoneId,
    int? actualOccurredAtMs,
    String? actualLocalDate,
    int? utcOffsetMinutes,
    String? status,
    Value<String?> skipReason = const Value.absent(),
    String? planName,
    String? kind,
    int? sourceAccountId,
    int? amountMinor,
    String? currencyCode,
    Value<int?> destinationAccountId = const Value.absent(),
    Value<int?> destinationAmountMinor = const Value.absent(),
    Value<String?> destinationCurrencyCode = const Value.absent(),
    Value<int?> categoryId = const Value.absent(),
    String? note,
    String? tagIdsJson,
    Value<String?> failureCode = const Value.absent(),
    Value<String?> failureField = const Value.absent(),
    Value<String?> failureMessage = const Value.absent(),
    int? createdAtMs,
    int? updatedAtMs,
  }) => ScheduledOccurrenceRow(
    id: id ?? this.id,
    planId: planId ?? this.planId,
    scheduledLocalDate: scheduledLocalDate ?? this.scheduledLocalDate,
    timezoneId: timezoneId ?? this.timezoneId,
    actualOccurredAtMs: actualOccurredAtMs ?? this.actualOccurredAtMs,
    actualLocalDate: actualLocalDate ?? this.actualLocalDate,
    utcOffsetMinutes: utcOffsetMinutes ?? this.utcOffsetMinutes,
    status: status ?? this.status,
    skipReason: skipReason.present ? skipReason.value : this.skipReason,
    planName: planName ?? this.planName,
    kind: kind ?? this.kind,
    sourceAccountId: sourceAccountId ?? this.sourceAccountId,
    amountMinor: amountMinor ?? this.amountMinor,
    currencyCode: currencyCode ?? this.currencyCode,
    destinationAccountId: destinationAccountId.present
        ? destinationAccountId.value
        : this.destinationAccountId,
    destinationAmountMinor: destinationAmountMinor.present
        ? destinationAmountMinor.value
        : this.destinationAmountMinor,
    destinationCurrencyCode: destinationCurrencyCode.present
        ? destinationCurrencyCode.value
        : this.destinationCurrencyCode,
    categoryId: categoryId.present ? categoryId.value : this.categoryId,
    note: note ?? this.note,
    tagIdsJson: tagIdsJson ?? this.tagIdsJson,
    failureCode: failureCode.present ? failureCode.value : this.failureCode,
    failureField: failureField.present ? failureField.value : this.failureField,
    failureMessage: failureMessage.present
        ? failureMessage.value
        : this.failureMessage,
    createdAtMs: createdAtMs ?? this.createdAtMs,
    updatedAtMs: updatedAtMs ?? this.updatedAtMs,
  );
  ScheduledOccurrenceRow copyWithCompanion(ScheduledOccurrencesCompanion data) {
    return ScheduledOccurrenceRow(
      id: data.id.present ? data.id.value : this.id,
      planId: data.planId.present ? data.planId.value : this.planId,
      scheduledLocalDate: data.scheduledLocalDate.present
          ? data.scheduledLocalDate.value
          : this.scheduledLocalDate,
      timezoneId: data.timezoneId.present
          ? data.timezoneId.value
          : this.timezoneId,
      actualOccurredAtMs: data.actualOccurredAtMs.present
          ? data.actualOccurredAtMs.value
          : this.actualOccurredAtMs,
      actualLocalDate: data.actualLocalDate.present
          ? data.actualLocalDate.value
          : this.actualLocalDate,
      utcOffsetMinutes: data.utcOffsetMinutes.present
          ? data.utcOffsetMinutes.value
          : this.utcOffsetMinutes,
      status: data.status.present ? data.status.value : this.status,
      skipReason: data.skipReason.present
          ? data.skipReason.value
          : this.skipReason,
      planName: data.planName.present ? data.planName.value : this.planName,
      kind: data.kind.present ? data.kind.value : this.kind,
      sourceAccountId: data.sourceAccountId.present
          ? data.sourceAccountId.value
          : this.sourceAccountId,
      amountMinor: data.amountMinor.present
          ? data.amountMinor.value
          : this.amountMinor,
      currencyCode: data.currencyCode.present
          ? data.currencyCode.value
          : this.currencyCode,
      destinationAccountId: data.destinationAccountId.present
          ? data.destinationAccountId.value
          : this.destinationAccountId,
      destinationAmountMinor: data.destinationAmountMinor.present
          ? data.destinationAmountMinor.value
          : this.destinationAmountMinor,
      destinationCurrencyCode: data.destinationCurrencyCode.present
          ? data.destinationCurrencyCode.value
          : this.destinationCurrencyCode,
      categoryId: data.categoryId.present
          ? data.categoryId.value
          : this.categoryId,
      note: data.note.present ? data.note.value : this.note,
      tagIdsJson: data.tagIdsJson.present
          ? data.tagIdsJson.value
          : this.tagIdsJson,
      failureCode: data.failureCode.present
          ? data.failureCode.value
          : this.failureCode,
      failureField: data.failureField.present
          ? data.failureField.value
          : this.failureField,
      failureMessage: data.failureMessage.present
          ? data.failureMessage.value
          : this.failureMessage,
      createdAtMs: data.createdAtMs.present
          ? data.createdAtMs.value
          : this.createdAtMs,
      updatedAtMs: data.updatedAtMs.present
          ? data.updatedAtMs.value
          : this.updatedAtMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ScheduledOccurrenceRow(')
          ..write('id: $id, ')
          ..write('planId: $planId, ')
          ..write('scheduledLocalDate: $scheduledLocalDate, ')
          ..write('timezoneId: $timezoneId, ')
          ..write('actualOccurredAtMs: $actualOccurredAtMs, ')
          ..write('actualLocalDate: $actualLocalDate, ')
          ..write('utcOffsetMinutes: $utcOffsetMinutes, ')
          ..write('status: $status, ')
          ..write('skipReason: $skipReason, ')
          ..write('planName: $planName, ')
          ..write('kind: $kind, ')
          ..write('sourceAccountId: $sourceAccountId, ')
          ..write('amountMinor: $amountMinor, ')
          ..write('currencyCode: $currencyCode, ')
          ..write('destinationAccountId: $destinationAccountId, ')
          ..write('destinationAmountMinor: $destinationAmountMinor, ')
          ..write('destinationCurrencyCode: $destinationCurrencyCode, ')
          ..write('categoryId: $categoryId, ')
          ..write('note: $note, ')
          ..write('tagIdsJson: $tagIdsJson, ')
          ..write('failureCode: $failureCode, ')
          ..write('failureField: $failureField, ')
          ..write('failureMessage: $failureMessage, ')
          ..write('createdAtMs: $createdAtMs, ')
          ..write('updatedAtMs: $updatedAtMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hashAll([
    id,
    planId,
    scheduledLocalDate,
    timezoneId,
    actualOccurredAtMs,
    actualLocalDate,
    utcOffsetMinutes,
    status,
    skipReason,
    planName,
    kind,
    sourceAccountId,
    amountMinor,
    currencyCode,
    destinationAccountId,
    destinationAmountMinor,
    destinationCurrencyCode,
    categoryId,
    note,
    tagIdsJson,
    failureCode,
    failureField,
    failureMessage,
    createdAtMs,
    updatedAtMs,
  ]);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ScheduledOccurrenceRow &&
          other.id == this.id &&
          other.planId == this.planId &&
          other.scheduledLocalDate == this.scheduledLocalDate &&
          other.timezoneId == this.timezoneId &&
          other.actualOccurredAtMs == this.actualOccurredAtMs &&
          other.actualLocalDate == this.actualLocalDate &&
          other.utcOffsetMinutes == this.utcOffsetMinutes &&
          other.status == this.status &&
          other.skipReason == this.skipReason &&
          other.planName == this.planName &&
          other.kind == this.kind &&
          other.sourceAccountId == this.sourceAccountId &&
          other.amountMinor == this.amountMinor &&
          other.currencyCode == this.currencyCode &&
          other.destinationAccountId == this.destinationAccountId &&
          other.destinationAmountMinor == this.destinationAmountMinor &&
          other.destinationCurrencyCode == this.destinationCurrencyCode &&
          other.categoryId == this.categoryId &&
          other.note == this.note &&
          other.tagIdsJson == this.tagIdsJson &&
          other.failureCode == this.failureCode &&
          other.failureField == this.failureField &&
          other.failureMessage == this.failureMessage &&
          other.createdAtMs == this.createdAtMs &&
          other.updatedAtMs == this.updatedAtMs);
}

class ScheduledOccurrencesCompanion
    extends UpdateCompanion<ScheduledOccurrenceRow> {
  final Value<int> id;
  final Value<int> planId;
  final Value<String> scheduledLocalDate;
  final Value<String> timezoneId;
  final Value<int> actualOccurredAtMs;
  final Value<String> actualLocalDate;
  final Value<int> utcOffsetMinutes;
  final Value<String> status;
  final Value<String?> skipReason;
  final Value<String> planName;
  final Value<String> kind;
  final Value<int> sourceAccountId;
  final Value<int> amountMinor;
  final Value<String> currencyCode;
  final Value<int?> destinationAccountId;
  final Value<int?> destinationAmountMinor;
  final Value<String?> destinationCurrencyCode;
  final Value<int?> categoryId;
  final Value<String> note;
  final Value<String> tagIdsJson;
  final Value<String?> failureCode;
  final Value<String?> failureField;
  final Value<String?> failureMessage;
  final Value<int> createdAtMs;
  final Value<int> updatedAtMs;
  const ScheduledOccurrencesCompanion({
    this.id = const Value.absent(),
    this.planId = const Value.absent(),
    this.scheduledLocalDate = const Value.absent(),
    this.timezoneId = const Value.absent(),
    this.actualOccurredAtMs = const Value.absent(),
    this.actualLocalDate = const Value.absent(),
    this.utcOffsetMinutes = const Value.absent(),
    this.status = const Value.absent(),
    this.skipReason = const Value.absent(),
    this.planName = const Value.absent(),
    this.kind = const Value.absent(),
    this.sourceAccountId = const Value.absent(),
    this.amountMinor = const Value.absent(),
    this.currencyCode = const Value.absent(),
    this.destinationAccountId = const Value.absent(),
    this.destinationAmountMinor = const Value.absent(),
    this.destinationCurrencyCode = const Value.absent(),
    this.categoryId = const Value.absent(),
    this.note = const Value.absent(),
    this.tagIdsJson = const Value.absent(),
    this.failureCode = const Value.absent(),
    this.failureField = const Value.absent(),
    this.failureMessage = const Value.absent(),
    this.createdAtMs = const Value.absent(),
    this.updatedAtMs = const Value.absent(),
  });
  ScheduledOccurrencesCompanion.insert({
    this.id = const Value.absent(),
    required int planId,
    required String scheduledLocalDate,
    required String timezoneId,
    required int actualOccurredAtMs,
    required String actualLocalDate,
    required int utcOffsetMinutes,
    required String status,
    this.skipReason = const Value.absent(),
    required String planName,
    required String kind,
    required int sourceAccountId,
    required int amountMinor,
    required String currencyCode,
    this.destinationAccountId = const Value.absent(),
    this.destinationAmountMinor = const Value.absent(),
    this.destinationCurrencyCode = const Value.absent(),
    this.categoryId = const Value.absent(),
    this.note = const Value.absent(),
    this.tagIdsJson = const Value.absent(),
    this.failureCode = const Value.absent(),
    this.failureField = const Value.absent(),
    this.failureMessage = const Value.absent(),
    required int createdAtMs,
    required int updatedAtMs,
  }) : planId = Value(planId),
       scheduledLocalDate = Value(scheduledLocalDate),
       timezoneId = Value(timezoneId),
       actualOccurredAtMs = Value(actualOccurredAtMs),
       actualLocalDate = Value(actualLocalDate),
       utcOffsetMinutes = Value(utcOffsetMinutes),
       status = Value(status),
       planName = Value(planName),
       kind = Value(kind),
       sourceAccountId = Value(sourceAccountId),
       amountMinor = Value(amountMinor),
       currencyCode = Value(currencyCode),
       createdAtMs = Value(createdAtMs),
       updatedAtMs = Value(updatedAtMs);
  static Insertable<ScheduledOccurrenceRow> custom({
    Expression<int>? id,
    Expression<int>? planId,
    Expression<String>? scheduledLocalDate,
    Expression<String>? timezoneId,
    Expression<int>? actualOccurredAtMs,
    Expression<String>? actualLocalDate,
    Expression<int>? utcOffsetMinutes,
    Expression<String>? status,
    Expression<String>? skipReason,
    Expression<String>? planName,
    Expression<String>? kind,
    Expression<int>? sourceAccountId,
    Expression<int>? amountMinor,
    Expression<String>? currencyCode,
    Expression<int>? destinationAccountId,
    Expression<int>? destinationAmountMinor,
    Expression<String>? destinationCurrencyCode,
    Expression<int>? categoryId,
    Expression<String>? note,
    Expression<String>? tagIdsJson,
    Expression<String>? failureCode,
    Expression<String>? failureField,
    Expression<String>? failureMessage,
    Expression<int>? createdAtMs,
    Expression<int>? updatedAtMs,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (planId != null) 'plan_id': planId,
      if (scheduledLocalDate != null)
        'scheduled_local_date': scheduledLocalDate,
      if (timezoneId != null) 'timezone_id': timezoneId,
      if (actualOccurredAtMs != null)
        'actual_occurred_at_ms': actualOccurredAtMs,
      if (actualLocalDate != null) 'actual_local_date': actualLocalDate,
      if (utcOffsetMinutes != null) 'utc_offset_minutes': utcOffsetMinutes,
      if (status != null) 'status': status,
      if (skipReason != null) 'skip_reason': skipReason,
      if (planName != null) 'plan_name': planName,
      if (kind != null) 'kind': kind,
      if (sourceAccountId != null) 'source_account_id': sourceAccountId,
      if (amountMinor != null) 'amount_minor': amountMinor,
      if (currencyCode != null) 'currency_code': currencyCode,
      if (destinationAccountId != null)
        'destination_account_id': destinationAccountId,
      if (destinationAmountMinor != null)
        'destination_amount_minor': destinationAmountMinor,
      if (destinationCurrencyCode != null)
        'destination_currency_code': destinationCurrencyCode,
      if (categoryId != null) 'category_id': categoryId,
      if (note != null) 'note': note,
      if (tagIdsJson != null) 'tag_ids_json': tagIdsJson,
      if (failureCode != null) 'failure_code': failureCode,
      if (failureField != null) 'failure_field': failureField,
      if (failureMessage != null) 'failure_message': failureMessage,
      if (createdAtMs != null) 'created_at_ms': createdAtMs,
      if (updatedAtMs != null) 'updated_at_ms': updatedAtMs,
    });
  }

  ScheduledOccurrencesCompanion copyWith({
    Value<int>? id,
    Value<int>? planId,
    Value<String>? scheduledLocalDate,
    Value<String>? timezoneId,
    Value<int>? actualOccurredAtMs,
    Value<String>? actualLocalDate,
    Value<int>? utcOffsetMinutes,
    Value<String>? status,
    Value<String?>? skipReason,
    Value<String>? planName,
    Value<String>? kind,
    Value<int>? sourceAccountId,
    Value<int>? amountMinor,
    Value<String>? currencyCode,
    Value<int?>? destinationAccountId,
    Value<int?>? destinationAmountMinor,
    Value<String?>? destinationCurrencyCode,
    Value<int?>? categoryId,
    Value<String>? note,
    Value<String>? tagIdsJson,
    Value<String?>? failureCode,
    Value<String?>? failureField,
    Value<String?>? failureMessage,
    Value<int>? createdAtMs,
    Value<int>? updatedAtMs,
  }) {
    return ScheduledOccurrencesCompanion(
      id: id ?? this.id,
      planId: planId ?? this.planId,
      scheduledLocalDate: scheduledLocalDate ?? this.scheduledLocalDate,
      timezoneId: timezoneId ?? this.timezoneId,
      actualOccurredAtMs: actualOccurredAtMs ?? this.actualOccurredAtMs,
      actualLocalDate: actualLocalDate ?? this.actualLocalDate,
      utcOffsetMinutes: utcOffsetMinutes ?? this.utcOffsetMinutes,
      status: status ?? this.status,
      skipReason: skipReason ?? this.skipReason,
      planName: planName ?? this.planName,
      kind: kind ?? this.kind,
      sourceAccountId: sourceAccountId ?? this.sourceAccountId,
      amountMinor: amountMinor ?? this.amountMinor,
      currencyCode: currencyCode ?? this.currencyCode,
      destinationAccountId: destinationAccountId ?? this.destinationAccountId,
      destinationAmountMinor:
          destinationAmountMinor ?? this.destinationAmountMinor,
      destinationCurrencyCode:
          destinationCurrencyCode ?? this.destinationCurrencyCode,
      categoryId: categoryId ?? this.categoryId,
      note: note ?? this.note,
      tagIdsJson: tagIdsJson ?? this.tagIdsJson,
      failureCode: failureCode ?? this.failureCode,
      failureField: failureField ?? this.failureField,
      failureMessage: failureMessage ?? this.failureMessage,
      createdAtMs: createdAtMs ?? this.createdAtMs,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (planId.present) {
      map['plan_id'] = Variable<int>(planId.value);
    }
    if (scheduledLocalDate.present) {
      map['scheduled_local_date'] = Variable<String>(scheduledLocalDate.value);
    }
    if (timezoneId.present) {
      map['timezone_id'] = Variable<String>(timezoneId.value);
    }
    if (actualOccurredAtMs.present) {
      map['actual_occurred_at_ms'] = Variable<int>(actualOccurredAtMs.value);
    }
    if (actualLocalDate.present) {
      map['actual_local_date'] = Variable<String>(actualLocalDate.value);
    }
    if (utcOffsetMinutes.present) {
      map['utc_offset_minutes'] = Variable<int>(utcOffsetMinutes.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (skipReason.present) {
      map['skip_reason'] = Variable<String>(skipReason.value);
    }
    if (planName.present) {
      map['plan_name'] = Variable<String>(planName.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (sourceAccountId.present) {
      map['source_account_id'] = Variable<int>(sourceAccountId.value);
    }
    if (amountMinor.present) {
      map['amount_minor'] = Variable<int>(amountMinor.value);
    }
    if (currencyCode.present) {
      map['currency_code'] = Variable<String>(currencyCode.value);
    }
    if (destinationAccountId.present) {
      map['destination_account_id'] = Variable<int>(destinationAccountId.value);
    }
    if (destinationAmountMinor.present) {
      map['destination_amount_minor'] = Variable<int>(
        destinationAmountMinor.value,
      );
    }
    if (destinationCurrencyCode.present) {
      map['destination_currency_code'] = Variable<String>(
        destinationCurrencyCode.value,
      );
    }
    if (categoryId.present) {
      map['category_id'] = Variable<int>(categoryId.value);
    }
    if (note.present) {
      map['note'] = Variable<String>(note.value);
    }
    if (tagIdsJson.present) {
      map['tag_ids_json'] = Variable<String>(tagIdsJson.value);
    }
    if (failureCode.present) {
      map['failure_code'] = Variable<String>(failureCode.value);
    }
    if (failureField.present) {
      map['failure_field'] = Variable<String>(failureField.value);
    }
    if (failureMessage.present) {
      map['failure_message'] = Variable<String>(failureMessage.value);
    }
    if (createdAtMs.present) {
      map['created_at_ms'] = Variable<int>(createdAtMs.value);
    }
    if (updatedAtMs.present) {
      map['updated_at_ms'] = Variable<int>(updatedAtMs.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ScheduledOccurrencesCompanion(')
          ..write('id: $id, ')
          ..write('planId: $planId, ')
          ..write('scheduledLocalDate: $scheduledLocalDate, ')
          ..write('timezoneId: $timezoneId, ')
          ..write('actualOccurredAtMs: $actualOccurredAtMs, ')
          ..write('actualLocalDate: $actualLocalDate, ')
          ..write('utcOffsetMinutes: $utcOffsetMinutes, ')
          ..write('status: $status, ')
          ..write('skipReason: $skipReason, ')
          ..write('planName: $planName, ')
          ..write('kind: $kind, ')
          ..write('sourceAccountId: $sourceAccountId, ')
          ..write('amountMinor: $amountMinor, ')
          ..write('currencyCode: $currencyCode, ')
          ..write('destinationAccountId: $destinationAccountId, ')
          ..write('destinationAmountMinor: $destinationAmountMinor, ')
          ..write('destinationCurrencyCode: $destinationCurrencyCode, ')
          ..write('categoryId: $categoryId, ')
          ..write('note: $note, ')
          ..write('tagIdsJson: $tagIdsJson, ')
          ..write('failureCode: $failureCode, ')
          ..write('failureField: $failureField, ')
          ..write('failureMessage: $failureMessage, ')
          ..write('createdAtMs: $createdAtMs, ')
          ..write('updatedAtMs: $updatedAtMs')
          ..write(')'))
        .toString();
  }
}

class $TransactionsTable extends Transactions
    with TableInfo<$TransactionsTable, TransactionRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TransactionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sourceAccountIdMeta = const VerificationMeta(
    'sourceAccountId',
  );
  @override
  late final GeneratedColumn<int> sourceAccountId = GeneratedColumn<int>(
    'source_account_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES accounts (id)',
    ),
  );
  static const VerificationMeta _currencyCodeMeta = const VerificationMeta(
    'currencyCode',
  );
  @override
  late final GeneratedColumn<String> currencyCode = GeneratedColumn<String>(
    'currency_code',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES currencies (code)',
    ),
  );
  static const VerificationMeta _amountMinorMeta = const VerificationMeta(
    'amountMinor',
  );
  @override
  late final GeneratedColumn<int> amountMinor = GeneratedColumn<int>(
    'amount_minor',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _destinationAccountIdMeta =
      const VerificationMeta('destinationAccountId');
  @override
  late final GeneratedColumn<int> destinationAccountId = GeneratedColumn<int>(
    'destination_account_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES accounts (id)',
    ),
  );
  static const VerificationMeta _destinationCurrencyCodeMeta =
      const VerificationMeta('destinationCurrencyCode');
  @override
  late final GeneratedColumn<String> destinationCurrencyCode =
      GeneratedColumn<String>(
        'destination_currency_code',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        defaultConstraints: GeneratedColumn.constraintIsAlways(
          'REFERENCES currencies (code)',
        ),
      );
  static const VerificationMeta _destinationAmountMinorMeta =
      const VerificationMeta('destinationAmountMinor');
  @override
  late final GeneratedColumn<int> destinationAmountMinor = GeneratedColumn<int>(
    'destination_amount_minor',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _categoryIdMeta = const VerificationMeta(
    'categoryId',
  );
  @override
  late final GeneratedColumn<int> categoryId = GeneratedColumn<int>(
    'category_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES categories (id)',
    ),
  );
  static const VerificationMeta _occurredAtMsMeta = const VerificationMeta(
    'occurredAtMs',
  );
  @override
  late final GeneratedColumn<int> occurredAtMs = GeneratedColumn<int>(
    'occurred_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _localDateMeta = const VerificationMeta(
    'localDate',
  );
  @override
  late final GeneratedColumn<String> localDate = GeneratedColumn<String>(
    'local_date',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _timezoneIdMeta = const VerificationMeta(
    'timezoneId',
  );
  @override
  late final GeneratedColumn<String> timezoneId = GeneratedColumn<String>(
    'timezone_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _utcOffsetMinutesMeta = const VerificationMeta(
    'utcOffsetMinutes',
  );
  @override
  late final GeneratedColumn<int> utcOffsetMinutes = GeneratedColumn<int>(
    'utc_offset_minutes',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _noteMeta = const VerificationMeta('note');
  @override
  late final GeneratedColumn<String> note = GeneratedColumn<String>(
    'note',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _isOpeningBalanceMeta = const VerificationMeta(
    'isOpeningBalance',
  );
  @override
  late final GeneratedColumn<bool> isOpeningBalance = GeneratedColumn<bool>(
    'is_opening_balance',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_opening_balance" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _createdAtMsMeta = const VerificationMeta(
    'createdAtMs',
  );
  @override
  late final GeneratedColumn<int> createdAtMs = GeneratedColumn<int>(
    'created_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMsMeta = const VerificationMeta(
    'updatedAtMs',
  );
  @override
  late final GeneratedColumn<int> updatedAtMs = GeneratedColumn<int>(
    'updated_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _scheduleOccurrenceIdMeta =
      const VerificationMeta('scheduleOccurrenceId');
  @override
  late final GeneratedColumn<int> scheduleOccurrenceId = GeneratedColumn<int>(
    'schedule_occurrence_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES scheduled_occurrences (id)',
    ),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    kind,
    sourceAccountId,
    currencyCode,
    amountMinor,
    destinationAccountId,
    destinationCurrencyCode,
    destinationAmountMinor,
    categoryId,
    occurredAtMs,
    localDate,
    timezoneId,
    utcOffsetMinutes,
    note,
    isOpeningBalance,
    createdAtMs,
    updatedAtMs,
    scheduleOccurrenceId,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'transactions';
  @override
  VerificationContext validateIntegrity(
    Insertable<TransactionRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('source_account_id')) {
      context.handle(
        _sourceAccountIdMeta,
        sourceAccountId.isAcceptableOrUnknown(
          data['source_account_id']!,
          _sourceAccountIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_sourceAccountIdMeta);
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
    if (data.containsKey('destination_account_id')) {
      context.handle(
        _destinationAccountIdMeta,
        destinationAccountId.isAcceptableOrUnknown(
          data['destination_account_id']!,
          _destinationAccountIdMeta,
        ),
      );
    }
    if (data.containsKey('destination_currency_code')) {
      context.handle(
        _destinationCurrencyCodeMeta,
        destinationCurrencyCode.isAcceptableOrUnknown(
          data['destination_currency_code']!,
          _destinationCurrencyCodeMeta,
        ),
      );
    }
    if (data.containsKey('destination_amount_minor')) {
      context.handle(
        _destinationAmountMinorMeta,
        destinationAmountMinor.isAcceptableOrUnknown(
          data['destination_amount_minor']!,
          _destinationAmountMinorMeta,
        ),
      );
    }
    if (data.containsKey('category_id')) {
      context.handle(
        _categoryIdMeta,
        categoryId.isAcceptableOrUnknown(data['category_id']!, _categoryIdMeta),
      );
    }
    if (data.containsKey('occurred_at_ms')) {
      context.handle(
        _occurredAtMsMeta,
        occurredAtMs.isAcceptableOrUnknown(
          data['occurred_at_ms']!,
          _occurredAtMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_occurredAtMsMeta);
    }
    if (data.containsKey('local_date')) {
      context.handle(
        _localDateMeta,
        localDate.isAcceptableOrUnknown(data['local_date']!, _localDateMeta),
      );
    } else if (isInserting) {
      context.missing(_localDateMeta);
    }
    if (data.containsKey('timezone_id')) {
      context.handle(
        _timezoneIdMeta,
        timezoneId.isAcceptableOrUnknown(data['timezone_id']!, _timezoneIdMeta),
      );
    } else if (isInserting) {
      context.missing(_timezoneIdMeta);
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
    if (data.containsKey('is_opening_balance')) {
      context.handle(
        _isOpeningBalanceMeta,
        isOpeningBalance.isAcceptableOrUnknown(
          data['is_opening_balance']!,
          _isOpeningBalanceMeta,
        ),
      );
    }
    if (data.containsKey('created_at_ms')) {
      context.handle(
        _createdAtMsMeta,
        createdAtMs.isAcceptableOrUnknown(
          data['created_at_ms']!,
          _createdAtMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_createdAtMsMeta);
    }
    if (data.containsKey('updated_at_ms')) {
      context.handle(
        _updatedAtMsMeta,
        updatedAtMs.isAcceptableOrUnknown(
          data['updated_at_ms']!,
          _updatedAtMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMsMeta);
    }
    if (data.containsKey('schedule_occurrence_id')) {
      context.handle(
        _scheduleOccurrenceIdMeta,
        scheduleOccurrenceId.isAcceptableOrUnknown(
          data['schedule_occurrence_id']!,
          _scheduleOccurrenceIdMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  TransactionRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TransactionRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      sourceAccountId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}source_account_id'],
      )!,
      currencyCode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}currency_code'],
      )!,
      amountMinor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}amount_minor'],
      )!,
      destinationAccountId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}destination_account_id'],
      ),
      destinationCurrencyCode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}destination_currency_code'],
      ),
      destinationAmountMinor: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}destination_amount_minor'],
      ),
      categoryId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}category_id'],
      ),
      occurredAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}occurred_at_ms'],
      )!,
      localDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}local_date'],
      )!,
      timezoneId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}timezone_id'],
      )!,
      utcOffsetMinutes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}utc_offset_minutes'],
      )!,
      note: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}note'],
      )!,
      isOpeningBalance: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_opening_balance'],
      )!,
      createdAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at_ms'],
      )!,
      updatedAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at_ms'],
      )!,
      scheduleOccurrenceId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}schedule_occurrence_id'],
      ),
    );
  }

  @override
  $TransactionsTable createAlias(String alias) {
    return $TransactionsTable(attachedDatabase, alias);
  }
}

class TransactionRow extends DataClass implements Insertable<TransactionRow> {
  final int id;
  final String kind;
  final int sourceAccountId;
  final String currencyCode;

  /// Positive source amount for ordinary kinds, signed difference for
  /// adjustments.
  final int amountMinor;
  final int? destinationAccountId;
  final String? destinationCurrencyCode;
  final int? destinationAmountMinor;
  final int? categoryId;

  /// UTC milliseconds of the recorded instant.
  final int occurredAtMs;

  /// Fixed width `YYYY-MM-DD` in the recorded zone.
  final String localDate;
  final String timezoneId;
  final int utcOffsetMinutes;
  final String note;
  final bool isOpeningBalance;
  final int createdAtMs;
  final int updatedAtMs;

  /// Occurrence that automatically produced this row, null for manual entries.
  ///
  /// A deleted transaction leaves its occurrence untouched, so the calendar can
  /// keep showing "posted" and the history of the schedule stays readable.
  final int? scheduleOccurrenceId;
  const TransactionRow({
    required this.id,
    required this.kind,
    required this.sourceAccountId,
    required this.currencyCode,
    required this.amountMinor,
    this.destinationAccountId,
    this.destinationCurrencyCode,
    this.destinationAmountMinor,
    this.categoryId,
    required this.occurredAtMs,
    required this.localDate,
    required this.timezoneId,
    required this.utcOffsetMinutes,
    required this.note,
    required this.isOpeningBalance,
    required this.createdAtMs,
    required this.updatedAtMs,
    this.scheduleOccurrenceId,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['kind'] = Variable<String>(kind);
    map['source_account_id'] = Variable<int>(sourceAccountId);
    map['currency_code'] = Variable<String>(currencyCode);
    map['amount_minor'] = Variable<int>(amountMinor);
    if (!nullToAbsent || destinationAccountId != null) {
      map['destination_account_id'] = Variable<int>(destinationAccountId);
    }
    if (!nullToAbsent || destinationCurrencyCode != null) {
      map['destination_currency_code'] = Variable<String>(
        destinationCurrencyCode,
      );
    }
    if (!nullToAbsent || destinationAmountMinor != null) {
      map['destination_amount_minor'] = Variable<int>(destinationAmountMinor);
    }
    if (!nullToAbsent || categoryId != null) {
      map['category_id'] = Variable<int>(categoryId);
    }
    map['occurred_at_ms'] = Variable<int>(occurredAtMs);
    map['local_date'] = Variable<String>(localDate);
    map['timezone_id'] = Variable<String>(timezoneId);
    map['utc_offset_minutes'] = Variable<int>(utcOffsetMinutes);
    map['note'] = Variable<String>(note);
    map['is_opening_balance'] = Variable<bool>(isOpeningBalance);
    map['created_at_ms'] = Variable<int>(createdAtMs);
    map['updated_at_ms'] = Variable<int>(updatedAtMs);
    if (!nullToAbsent || scheduleOccurrenceId != null) {
      map['schedule_occurrence_id'] = Variable<int>(scheduleOccurrenceId);
    }
    return map;
  }

  TransactionsCompanion toCompanion(bool nullToAbsent) {
    return TransactionsCompanion(
      id: Value(id),
      kind: Value(kind),
      sourceAccountId: Value(sourceAccountId),
      currencyCode: Value(currencyCode),
      amountMinor: Value(amountMinor),
      destinationAccountId: destinationAccountId == null && nullToAbsent
          ? const Value.absent()
          : Value(destinationAccountId),
      destinationCurrencyCode: destinationCurrencyCode == null && nullToAbsent
          ? const Value.absent()
          : Value(destinationCurrencyCode),
      destinationAmountMinor: destinationAmountMinor == null && nullToAbsent
          ? const Value.absent()
          : Value(destinationAmountMinor),
      categoryId: categoryId == null && nullToAbsent
          ? const Value.absent()
          : Value(categoryId),
      occurredAtMs: Value(occurredAtMs),
      localDate: Value(localDate),
      timezoneId: Value(timezoneId),
      utcOffsetMinutes: Value(utcOffsetMinutes),
      note: Value(note),
      isOpeningBalance: Value(isOpeningBalance),
      createdAtMs: Value(createdAtMs),
      updatedAtMs: Value(updatedAtMs),
      scheduleOccurrenceId: scheduleOccurrenceId == null && nullToAbsent
          ? const Value.absent()
          : Value(scheduleOccurrenceId),
    );
  }

  factory TransactionRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TransactionRow(
      id: serializer.fromJson<int>(json['id']),
      kind: serializer.fromJson<String>(json['kind']),
      sourceAccountId: serializer.fromJson<int>(json['sourceAccountId']),
      currencyCode: serializer.fromJson<String>(json['currencyCode']),
      amountMinor: serializer.fromJson<int>(json['amountMinor']),
      destinationAccountId: serializer.fromJson<int?>(
        json['destinationAccountId'],
      ),
      destinationCurrencyCode: serializer.fromJson<String?>(
        json['destinationCurrencyCode'],
      ),
      destinationAmountMinor: serializer.fromJson<int?>(
        json['destinationAmountMinor'],
      ),
      categoryId: serializer.fromJson<int?>(json['categoryId']),
      occurredAtMs: serializer.fromJson<int>(json['occurredAtMs']),
      localDate: serializer.fromJson<String>(json['localDate']),
      timezoneId: serializer.fromJson<String>(json['timezoneId']),
      utcOffsetMinutes: serializer.fromJson<int>(json['utcOffsetMinutes']),
      note: serializer.fromJson<String>(json['note']),
      isOpeningBalance: serializer.fromJson<bool>(json['isOpeningBalance']),
      createdAtMs: serializer.fromJson<int>(json['createdAtMs']),
      updatedAtMs: serializer.fromJson<int>(json['updatedAtMs']),
      scheduleOccurrenceId: serializer.fromJson<int?>(
        json['scheduleOccurrenceId'],
      ),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'kind': serializer.toJson<String>(kind),
      'sourceAccountId': serializer.toJson<int>(sourceAccountId),
      'currencyCode': serializer.toJson<String>(currencyCode),
      'amountMinor': serializer.toJson<int>(amountMinor),
      'destinationAccountId': serializer.toJson<int?>(destinationAccountId),
      'destinationCurrencyCode': serializer.toJson<String?>(
        destinationCurrencyCode,
      ),
      'destinationAmountMinor': serializer.toJson<int?>(destinationAmountMinor),
      'categoryId': serializer.toJson<int?>(categoryId),
      'occurredAtMs': serializer.toJson<int>(occurredAtMs),
      'localDate': serializer.toJson<String>(localDate),
      'timezoneId': serializer.toJson<String>(timezoneId),
      'utcOffsetMinutes': serializer.toJson<int>(utcOffsetMinutes),
      'note': serializer.toJson<String>(note),
      'isOpeningBalance': serializer.toJson<bool>(isOpeningBalance),
      'createdAtMs': serializer.toJson<int>(createdAtMs),
      'updatedAtMs': serializer.toJson<int>(updatedAtMs),
      'scheduleOccurrenceId': serializer.toJson<int?>(scheduleOccurrenceId),
    };
  }

  TransactionRow copyWith({
    int? id,
    String? kind,
    int? sourceAccountId,
    String? currencyCode,
    int? amountMinor,
    Value<int?> destinationAccountId = const Value.absent(),
    Value<String?> destinationCurrencyCode = const Value.absent(),
    Value<int?> destinationAmountMinor = const Value.absent(),
    Value<int?> categoryId = const Value.absent(),
    int? occurredAtMs,
    String? localDate,
    String? timezoneId,
    int? utcOffsetMinutes,
    String? note,
    bool? isOpeningBalance,
    int? createdAtMs,
    int? updatedAtMs,
    Value<int?> scheduleOccurrenceId = const Value.absent(),
  }) => TransactionRow(
    id: id ?? this.id,
    kind: kind ?? this.kind,
    sourceAccountId: sourceAccountId ?? this.sourceAccountId,
    currencyCode: currencyCode ?? this.currencyCode,
    amountMinor: amountMinor ?? this.amountMinor,
    destinationAccountId: destinationAccountId.present
        ? destinationAccountId.value
        : this.destinationAccountId,
    destinationCurrencyCode: destinationCurrencyCode.present
        ? destinationCurrencyCode.value
        : this.destinationCurrencyCode,
    destinationAmountMinor: destinationAmountMinor.present
        ? destinationAmountMinor.value
        : this.destinationAmountMinor,
    categoryId: categoryId.present ? categoryId.value : this.categoryId,
    occurredAtMs: occurredAtMs ?? this.occurredAtMs,
    localDate: localDate ?? this.localDate,
    timezoneId: timezoneId ?? this.timezoneId,
    utcOffsetMinutes: utcOffsetMinutes ?? this.utcOffsetMinutes,
    note: note ?? this.note,
    isOpeningBalance: isOpeningBalance ?? this.isOpeningBalance,
    createdAtMs: createdAtMs ?? this.createdAtMs,
    updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    scheduleOccurrenceId: scheduleOccurrenceId.present
        ? scheduleOccurrenceId.value
        : this.scheduleOccurrenceId,
  );
  TransactionRow copyWithCompanion(TransactionsCompanion data) {
    return TransactionRow(
      id: data.id.present ? data.id.value : this.id,
      kind: data.kind.present ? data.kind.value : this.kind,
      sourceAccountId: data.sourceAccountId.present
          ? data.sourceAccountId.value
          : this.sourceAccountId,
      currencyCode: data.currencyCode.present
          ? data.currencyCode.value
          : this.currencyCode,
      amountMinor: data.amountMinor.present
          ? data.amountMinor.value
          : this.amountMinor,
      destinationAccountId: data.destinationAccountId.present
          ? data.destinationAccountId.value
          : this.destinationAccountId,
      destinationCurrencyCode: data.destinationCurrencyCode.present
          ? data.destinationCurrencyCode.value
          : this.destinationCurrencyCode,
      destinationAmountMinor: data.destinationAmountMinor.present
          ? data.destinationAmountMinor.value
          : this.destinationAmountMinor,
      categoryId: data.categoryId.present
          ? data.categoryId.value
          : this.categoryId,
      occurredAtMs: data.occurredAtMs.present
          ? data.occurredAtMs.value
          : this.occurredAtMs,
      localDate: data.localDate.present ? data.localDate.value : this.localDate,
      timezoneId: data.timezoneId.present
          ? data.timezoneId.value
          : this.timezoneId,
      utcOffsetMinutes: data.utcOffsetMinutes.present
          ? data.utcOffsetMinutes.value
          : this.utcOffsetMinutes,
      note: data.note.present ? data.note.value : this.note,
      isOpeningBalance: data.isOpeningBalance.present
          ? data.isOpeningBalance.value
          : this.isOpeningBalance,
      createdAtMs: data.createdAtMs.present
          ? data.createdAtMs.value
          : this.createdAtMs,
      updatedAtMs: data.updatedAtMs.present
          ? data.updatedAtMs.value
          : this.updatedAtMs,
      scheduleOccurrenceId: data.scheduleOccurrenceId.present
          ? data.scheduleOccurrenceId.value
          : this.scheduleOccurrenceId,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TransactionRow(')
          ..write('id: $id, ')
          ..write('kind: $kind, ')
          ..write('sourceAccountId: $sourceAccountId, ')
          ..write('currencyCode: $currencyCode, ')
          ..write('amountMinor: $amountMinor, ')
          ..write('destinationAccountId: $destinationAccountId, ')
          ..write('destinationCurrencyCode: $destinationCurrencyCode, ')
          ..write('destinationAmountMinor: $destinationAmountMinor, ')
          ..write('categoryId: $categoryId, ')
          ..write('occurredAtMs: $occurredAtMs, ')
          ..write('localDate: $localDate, ')
          ..write('timezoneId: $timezoneId, ')
          ..write('utcOffsetMinutes: $utcOffsetMinutes, ')
          ..write('note: $note, ')
          ..write('isOpeningBalance: $isOpeningBalance, ')
          ..write('createdAtMs: $createdAtMs, ')
          ..write('updatedAtMs: $updatedAtMs, ')
          ..write('scheduleOccurrenceId: $scheduleOccurrenceId')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    kind,
    sourceAccountId,
    currencyCode,
    amountMinor,
    destinationAccountId,
    destinationCurrencyCode,
    destinationAmountMinor,
    categoryId,
    occurredAtMs,
    localDate,
    timezoneId,
    utcOffsetMinutes,
    note,
    isOpeningBalance,
    createdAtMs,
    updatedAtMs,
    scheduleOccurrenceId,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TransactionRow &&
          other.id == this.id &&
          other.kind == this.kind &&
          other.sourceAccountId == this.sourceAccountId &&
          other.currencyCode == this.currencyCode &&
          other.amountMinor == this.amountMinor &&
          other.destinationAccountId == this.destinationAccountId &&
          other.destinationCurrencyCode == this.destinationCurrencyCode &&
          other.destinationAmountMinor == this.destinationAmountMinor &&
          other.categoryId == this.categoryId &&
          other.occurredAtMs == this.occurredAtMs &&
          other.localDate == this.localDate &&
          other.timezoneId == this.timezoneId &&
          other.utcOffsetMinutes == this.utcOffsetMinutes &&
          other.note == this.note &&
          other.isOpeningBalance == this.isOpeningBalance &&
          other.createdAtMs == this.createdAtMs &&
          other.updatedAtMs == this.updatedAtMs &&
          other.scheduleOccurrenceId == this.scheduleOccurrenceId);
}

class TransactionsCompanion extends UpdateCompanion<TransactionRow> {
  final Value<int> id;
  final Value<String> kind;
  final Value<int> sourceAccountId;
  final Value<String> currencyCode;
  final Value<int> amountMinor;
  final Value<int?> destinationAccountId;
  final Value<String?> destinationCurrencyCode;
  final Value<int?> destinationAmountMinor;
  final Value<int?> categoryId;
  final Value<int> occurredAtMs;
  final Value<String> localDate;
  final Value<String> timezoneId;
  final Value<int> utcOffsetMinutes;
  final Value<String> note;
  final Value<bool> isOpeningBalance;
  final Value<int> createdAtMs;
  final Value<int> updatedAtMs;
  final Value<int?> scheduleOccurrenceId;
  const TransactionsCompanion({
    this.id = const Value.absent(),
    this.kind = const Value.absent(),
    this.sourceAccountId = const Value.absent(),
    this.currencyCode = const Value.absent(),
    this.amountMinor = const Value.absent(),
    this.destinationAccountId = const Value.absent(),
    this.destinationCurrencyCode = const Value.absent(),
    this.destinationAmountMinor = const Value.absent(),
    this.categoryId = const Value.absent(),
    this.occurredAtMs = const Value.absent(),
    this.localDate = const Value.absent(),
    this.timezoneId = const Value.absent(),
    this.utcOffsetMinutes = const Value.absent(),
    this.note = const Value.absent(),
    this.isOpeningBalance = const Value.absent(),
    this.createdAtMs = const Value.absent(),
    this.updatedAtMs = const Value.absent(),
    this.scheduleOccurrenceId = const Value.absent(),
  });
  TransactionsCompanion.insert({
    this.id = const Value.absent(),
    required String kind,
    required int sourceAccountId,
    required String currencyCode,
    required int amountMinor,
    this.destinationAccountId = const Value.absent(),
    this.destinationCurrencyCode = const Value.absent(),
    this.destinationAmountMinor = const Value.absent(),
    this.categoryId = const Value.absent(),
    required int occurredAtMs,
    required String localDate,
    required String timezoneId,
    required int utcOffsetMinutes,
    this.note = const Value.absent(),
    this.isOpeningBalance = const Value.absent(),
    required int createdAtMs,
    required int updatedAtMs,
    this.scheduleOccurrenceId = const Value.absent(),
  }) : kind = Value(kind),
       sourceAccountId = Value(sourceAccountId),
       currencyCode = Value(currencyCode),
       amountMinor = Value(amountMinor),
       occurredAtMs = Value(occurredAtMs),
       localDate = Value(localDate),
       timezoneId = Value(timezoneId),
       utcOffsetMinutes = Value(utcOffsetMinutes),
       createdAtMs = Value(createdAtMs),
       updatedAtMs = Value(updatedAtMs);
  static Insertable<TransactionRow> custom({
    Expression<int>? id,
    Expression<String>? kind,
    Expression<int>? sourceAccountId,
    Expression<String>? currencyCode,
    Expression<int>? amountMinor,
    Expression<int>? destinationAccountId,
    Expression<String>? destinationCurrencyCode,
    Expression<int>? destinationAmountMinor,
    Expression<int>? categoryId,
    Expression<int>? occurredAtMs,
    Expression<String>? localDate,
    Expression<String>? timezoneId,
    Expression<int>? utcOffsetMinutes,
    Expression<String>? note,
    Expression<bool>? isOpeningBalance,
    Expression<int>? createdAtMs,
    Expression<int>? updatedAtMs,
    Expression<int>? scheduleOccurrenceId,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (kind != null) 'kind': kind,
      if (sourceAccountId != null) 'source_account_id': sourceAccountId,
      if (currencyCode != null) 'currency_code': currencyCode,
      if (amountMinor != null) 'amount_minor': amountMinor,
      if (destinationAccountId != null)
        'destination_account_id': destinationAccountId,
      if (destinationCurrencyCode != null)
        'destination_currency_code': destinationCurrencyCode,
      if (destinationAmountMinor != null)
        'destination_amount_minor': destinationAmountMinor,
      if (categoryId != null) 'category_id': categoryId,
      if (occurredAtMs != null) 'occurred_at_ms': occurredAtMs,
      if (localDate != null) 'local_date': localDate,
      if (timezoneId != null) 'timezone_id': timezoneId,
      if (utcOffsetMinutes != null) 'utc_offset_minutes': utcOffsetMinutes,
      if (note != null) 'note': note,
      if (isOpeningBalance != null) 'is_opening_balance': isOpeningBalance,
      if (createdAtMs != null) 'created_at_ms': createdAtMs,
      if (updatedAtMs != null) 'updated_at_ms': updatedAtMs,
      if (scheduleOccurrenceId != null)
        'schedule_occurrence_id': scheduleOccurrenceId,
    });
  }

  TransactionsCompanion copyWith({
    Value<int>? id,
    Value<String>? kind,
    Value<int>? sourceAccountId,
    Value<String>? currencyCode,
    Value<int>? amountMinor,
    Value<int?>? destinationAccountId,
    Value<String?>? destinationCurrencyCode,
    Value<int?>? destinationAmountMinor,
    Value<int?>? categoryId,
    Value<int>? occurredAtMs,
    Value<String>? localDate,
    Value<String>? timezoneId,
    Value<int>? utcOffsetMinutes,
    Value<String>? note,
    Value<bool>? isOpeningBalance,
    Value<int>? createdAtMs,
    Value<int>? updatedAtMs,
    Value<int?>? scheduleOccurrenceId,
  }) {
    return TransactionsCompanion(
      id: id ?? this.id,
      kind: kind ?? this.kind,
      sourceAccountId: sourceAccountId ?? this.sourceAccountId,
      currencyCode: currencyCode ?? this.currencyCode,
      amountMinor: amountMinor ?? this.amountMinor,
      destinationAccountId: destinationAccountId ?? this.destinationAccountId,
      destinationCurrencyCode:
          destinationCurrencyCode ?? this.destinationCurrencyCode,
      destinationAmountMinor:
          destinationAmountMinor ?? this.destinationAmountMinor,
      categoryId: categoryId ?? this.categoryId,
      occurredAtMs: occurredAtMs ?? this.occurredAtMs,
      localDate: localDate ?? this.localDate,
      timezoneId: timezoneId ?? this.timezoneId,
      utcOffsetMinutes: utcOffsetMinutes ?? this.utcOffsetMinutes,
      note: note ?? this.note,
      isOpeningBalance: isOpeningBalance ?? this.isOpeningBalance,
      createdAtMs: createdAtMs ?? this.createdAtMs,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
      scheduleOccurrenceId: scheduleOccurrenceId ?? this.scheduleOccurrenceId,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (sourceAccountId.present) {
      map['source_account_id'] = Variable<int>(sourceAccountId.value);
    }
    if (currencyCode.present) {
      map['currency_code'] = Variable<String>(currencyCode.value);
    }
    if (amountMinor.present) {
      map['amount_minor'] = Variable<int>(amountMinor.value);
    }
    if (destinationAccountId.present) {
      map['destination_account_id'] = Variable<int>(destinationAccountId.value);
    }
    if (destinationCurrencyCode.present) {
      map['destination_currency_code'] = Variable<String>(
        destinationCurrencyCode.value,
      );
    }
    if (destinationAmountMinor.present) {
      map['destination_amount_minor'] = Variable<int>(
        destinationAmountMinor.value,
      );
    }
    if (categoryId.present) {
      map['category_id'] = Variable<int>(categoryId.value);
    }
    if (occurredAtMs.present) {
      map['occurred_at_ms'] = Variable<int>(occurredAtMs.value);
    }
    if (localDate.present) {
      map['local_date'] = Variable<String>(localDate.value);
    }
    if (timezoneId.present) {
      map['timezone_id'] = Variable<String>(timezoneId.value);
    }
    if (utcOffsetMinutes.present) {
      map['utc_offset_minutes'] = Variable<int>(utcOffsetMinutes.value);
    }
    if (note.present) {
      map['note'] = Variable<String>(note.value);
    }
    if (isOpeningBalance.present) {
      map['is_opening_balance'] = Variable<bool>(isOpeningBalance.value);
    }
    if (createdAtMs.present) {
      map['created_at_ms'] = Variable<int>(createdAtMs.value);
    }
    if (updatedAtMs.present) {
      map['updated_at_ms'] = Variable<int>(updatedAtMs.value);
    }
    if (scheduleOccurrenceId.present) {
      map['schedule_occurrence_id'] = Variable<int>(scheduleOccurrenceId.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TransactionsCompanion(')
          ..write('id: $id, ')
          ..write('kind: $kind, ')
          ..write('sourceAccountId: $sourceAccountId, ')
          ..write('currencyCode: $currencyCode, ')
          ..write('amountMinor: $amountMinor, ')
          ..write('destinationAccountId: $destinationAccountId, ')
          ..write('destinationCurrencyCode: $destinationCurrencyCode, ')
          ..write('destinationAmountMinor: $destinationAmountMinor, ')
          ..write('categoryId: $categoryId, ')
          ..write('occurredAtMs: $occurredAtMs, ')
          ..write('localDate: $localDate, ')
          ..write('timezoneId: $timezoneId, ')
          ..write('utcOffsetMinutes: $utcOffsetMinutes, ')
          ..write('note: $note, ')
          ..write('isOpeningBalance: $isOpeningBalance, ')
          ..write('createdAtMs: $createdAtMs, ')
          ..write('updatedAtMs: $updatedAtMs, ')
          ..write('scheduleOccurrenceId: $scheduleOccurrenceId')
          ..write(')'))
        .toString();
  }
}

class $TagGroupsTable extends TagGroups
    with TableInfo<$TagGroupsTable, TagGroupRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TagGroupsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameKeyMeta = const VerificationMeta(
    'nameKey',
  );
  @override
  late final GeneratedColumn<String> nameKey = GeneratedColumn<String>(
    'name_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, name, nameKey, sortOrder];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'tag_groups';
  @override
  VerificationContext validateIntegrity(
    Insertable<TagGroupRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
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
    } else if (isInserting) {
      context.missing(_sortOrderMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  TagGroupRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TagGroupRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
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
    );
  }

  @override
  $TagGroupsTable createAlias(String alias) {
    return $TagGroupsTable(attachedDatabase, alias);
  }
}

class TagGroupRow extends DataClass implements Insertable<TagGroupRow> {
  final int id;
  final String name;

  /// Trimmed and NFC normalized name used for uniqueness.
  final String nameKey;
  final int sortOrder;
  const TagGroupRow({
    required this.id,
    required this.name,
    required this.nameKey,
    required this.sortOrder,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['name'] = Variable<String>(name);
    map['name_key'] = Variable<String>(nameKey);
    map['sort_order'] = Variable<int>(sortOrder);
    return map;
  }

  TagGroupsCompanion toCompanion(bool nullToAbsent) {
    return TagGroupsCompanion(
      id: Value(id),
      name: Value(name),
      nameKey: Value(nameKey),
      sortOrder: Value(sortOrder),
    );
  }

  factory TagGroupRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TagGroupRow(
      id: serializer.fromJson<int>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      nameKey: serializer.fromJson<String>(json['nameKey']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'name': serializer.toJson<String>(name),
      'nameKey': serializer.toJson<String>(nameKey),
      'sortOrder': serializer.toJson<int>(sortOrder),
    };
  }

  TagGroupRow copyWith({
    int? id,
    String? name,
    String? nameKey,
    int? sortOrder,
  }) => TagGroupRow(
    id: id ?? this.id,
    name: name ?? this.name,
    nameKey: nameKey ?? this.nameKey,
    sortOrder: sortOrder ?? this.sortOrder,
  );
  TagGroupRow copyWithCompanion(TagGroupsCompanion data) {
    return TagGroupRow(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      nameKey: data.nameKey.present ? data.nameKey.value : this.nameKey,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TagGroupRow(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('nameKey: $nameKey, ')
          ..write('sortOrder: $sortOrder')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, name, nameKey, sortOrder);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TagGroupRow &&
          other.id == this.id &&
          other.name == this.name &&
          other.nameKey == this.nameKey &&
          other.sortOrder == this.sortOrder);
}

class TagGroupsCompanion extends UpdateCompanion<TagGroupRow> {
  final Value<int> id;
  final Value<String> name;
  final Value<String> nameKey;
  final Value<int> sortOrder;
  const TagGroupsCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.nameKey = const Value.absent(),
    this.sortOrder = const Value.absent(),
  });
  TagGroupsCompanion.insert({
    this.id = const Value.absent(),
    required String name,
    required String nameKey,
    required int sortOrder,
  }) : name = Value(name),
       nameKey = Value(nameKey),
       sortOrder = Value(sortOrder);
  static Insertable<TagGroupRow> custom({
    Expression<int>? id,
    Expression<String>? name,
    Expression<String>? nameKey,
    Expression<int>? sortOrder,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (nameKey != null) 'name_key': nameKey,
      if (sortOrder != null) 'sort_order': sortOrder,
    });
  }

  TagGroupsCompanion copyWith({
    Value<int>? id,
    Value<String>? name,
    Value<String>? nameKey,
    Value<int>? sortOrder,
  }) {
    return TagGroupsCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      nameKey: nameKey ?? this.nameKey,
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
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
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TagGroupsCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('nameKey: $nameKey, ')
          ..write('sortOrder: $sortOrder')
          ..write(')'))
        .toString();
  }
}

class $TagsTable extends Tags with TableInfo<$TagsTable, TagRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TagsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _groupIdMeta = const VerificationMeta(
    'groupId',
  );
  @override
  late final GeneratedColumn<int> groupId = GeneratedColumn<int>(
    'group_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES tag_groups (id) ON DELETE RESTRICT',
    ),
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameKeyMeta = const VerificationMeta(
    'nameKey',
  );
  @override
  late final GeneratedColumn<String> nameKey = GeneratedColumn<String>(
    'name_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hiddenMeta = const VerificationMeta('hidden');
  @override
  late final GeneratedColumn<bool> hidden = GeneratedColumn<bool>(
    'hidden',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("hidden" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    groupId,
    name,
    nameKey,
    sortOrder,
    hidden,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'tags';
  @override
  VerificationContext validateIntegrity(
    Insertable<TagRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('group_id')) {
      context.handle(
        _groupIdMeta,
        groupId.isAcceptableOrUnknown(data['group_id']!, _groupIdMeta),
      );
    } else if (isInserting) {
      context.missing(_groupIdMeta);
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
    } else if (isInserting) {
      context.missing(_sortOrderMeta);
    }
    if (data.containsKey('hidden')) {
      context.handle(
        _hiddenMeta,
        hidden.isAcceptableOrUnknown(data['hidden']!, _hiddenMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  TagRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TagRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      groupId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}group_id'],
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
      hidden: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}hidden'],
      )!,
    );
  }

  @override
  $TagsTable createAlias(String alias) {
    return $TagsTable(attachedDatabase, alias);
  }
}

class TagRow extends DataClass implements Insertable<TagRow> {
  final int id;
  final int groupId;
  final String name;

  /// Trimmed and NFC normalized name used for uniqueness.
  final String nameKey;
  final int sortOrder;

  /// Hidden tags stay on saved transactions and in history filters, but can no
  /// longer be selected for new references.
  final bool hidden;
  const TagRow({
    required this.id,
    required this.groupId,
    required this.name,
    required this.nameKey,
    required this.sortOrder,
    required this.hidden,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['group_id'] = Variable<int>(groupId);
    map['name'] = Variable<String>(name);
    map['name_key'] = Variable<String>(nameKey);
    map['sort_order'] = Variable<int>(sortOrder);
    map['hidden'] = Variable<bool>(hidden);
    return map;
  }

  TagsCompanion toCompanion(bool nullToAbsent) {
    return TagsCompanion(
      id: Value(id),
      groupId: Value(groupId),
      name: Value(name),
      nameKey: Value(nameKey),
      sortOrder: Value(sortOrder),
      hidden: Value(hidden),
    );
  }

  factory TagRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TagRow(
      id: serializer.fromJson<int>(json['id']),
      groupId: serializer.fromJson<int>(json['groupId']),
      name: serializer.fromJson<String>(json['name']),
      nameKey: serializer.fromJson<String>(json['nameKey']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      hidden: serializer.fromJson<bool>(json['hidden']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'groupId': serializer.toJson<int>(groupId),
      'name': serializer.toJson<String>(name),
      'nameKey': serializer.toJson<String>(nameKey),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'hidden': serializer.toJson<bool>(hidden),
    };
  }

  TagRow copyWith({
    int? id,
    int? groupId,
    String? name,
    String? nameKey,
    int? sortOrder,
    bool? hidden,
  }) => TagRow(
    id: id ?? this.id,
    groupId: groupId ?? this.groupId,
    name: name ?? this.name,
    nameKey: nameKey ?? this.nameKey,
    sortOrder: sortOrder ?? this.sortOrder,
    hidden: hidden ?? this.hidden,
  );
  TagRow copyWithCompanion(TagsCompanion data) {
    return TagRow(
      id: data.id.present ? data.id.value : this.id,
      groupId: data.groupId.present ? data.groupId.value : this.groupId,
      name: data.name.present ? data.name.value : this.name,
      nameKey: data.nameKey.present ? data.nameKey.value : this.nameKey,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      hidden: data.hidden.present ? data.hidden.value : this.hidden,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TagRow(')
          ..write('id: $id, ')
          ..write('groupId: $groupId, ')
          ..write('name: $name, ')
          ..write('nameKey: $nameKey, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('hidden: $hidden')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, groupId, name, nameKey, sortOrder, hidden);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TagRow &&
          other.id == this.id &&
          other.groupId == this.groupId &&
          other.name == this.name &&
          other.nameKey == this.nameKey &&
          other.sortOrder == this.sortOrder &&
          other.hidden == this.hidden);
}

class TagsCompanion extends UpdateCompanion<TagRow> {
  final Value<int> id;
  final Value<int> groupId;
  final Value<String> name;
  final Value<String> nameKey;
  final Value<int> sortOrder;
  final Value<bool> hidden;
  const TagsCompanion({
    this.id = const Value.absent(),
    this.groupId = const Value.absent(),
    this.name = const Value.absent(),
    this.nameKey = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.hidden = const Value.absent(),
  });
  TagsCompanion.insert({
    this.id = const Value.absent(),
    required int groupId,
    required String name,
    required String nameKey,
    required int sortOrder,
    this.hidden = const Value.absent(),
  }) : groupId = Value(groupId),
       name = Value(name),
       nameKey = Value(nameKey),
       sortOrder = Value(sortOrder);
  static Insertable<TagRow> custom({
    Expression<int>? id,
    Expression<int>? groupId,
    Expression<String>? name,
    Expression<String>? nameKey,
    Expression<int>? sortOrder,
    Expression<bool>? hidden,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (groupId != null) 'group_id': groupId,
      if (name != null) 'name': name,
      if (nameKey != null) 'name_key': nameKey,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (hidden != null) 'hidden': hidden,
    });
  }

  TagsCompanion copyWith({
    Value<int>? id,
    Value<int>? groupId,
    Value<String>? name,
    Value<String>? nameKey,
    Value<int>? sortOrder,
    Value<bool>? hidden,
  }) {
    return TagsCompanion(
      id: id ?? this.id,
      groupId: groupId ?? this.groupId,
      name: name ?? this.name,
      nameKey: nameKey ?? this.nameKey,
      sortOrder: sortOrder ?? this.sortOrder,
      hidden: hidden ?? this.hidden,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (groupId.present) {
      map['group_id'] = Variable<int>(groupId.value);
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
    if (hidden.present) {
      map['hidden'] = Variable<bool>(hidden.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TagsCompanion(')
          ..write('id: $id, ')
          ..write('groupId: $groupId, ')
          ..write('name: $name, ')
          ..write('nameKey: $nameKey, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('hidden: $hidden')
          ..write(')'))
        .toString();
  }
}

class $TransactionTagsTable extends TransactionTags
    with TableInfo<$TransactionTagsTable, TransactionTagRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TransactionTagsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _transactionIdMeta = const VerificationMeta(
    'transactionId',
  );
  @override
  late final GeneratedColumn<int> transactionId = GeneratedColumn<int>(
    'transaction_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES transactions (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _tagIdMeta = const VerificationMeta('tagId');
  @override
  late final GeneratedColumn<int> tagId = GeneratedColumn<int>(
    'tag_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES tags (id) ON DELETE RESTRICT',
    ),
  );
  @override
  List<GeneratedColumn> get $columns => [transactionId, tagId];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'transaction_tags';
  @override
  VerificationContext validateIntegrity(
    Insertable<TransactionTagRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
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
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {transactionId, tagId};
  @override
  TransactionTagRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TransactionTagRow(
      transactionId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}transaction_id'],
      )!,
      tagId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}tag_id'],
      )!,
    );
  }

  @override
  $TransactionTagsTable createAlias(String alias) {
    return $TransactionTagsTable(attachedDatabase, alias);
  }
}

class TransactionTagRow extends DataClass
    implements Insertable<TransactionTagRow> {
  final int transactionId;
  final int tagId;
  const TransactionTagRow({required this.transactionId, required this.tagId});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['transaction_id'] = Variable<int>(transactionId);
    map['tag_id'] = Variable<int>(tagId);
    return map;
  }

  TransactionTagsCompanion toCompanion(bool nullToAbsent) {
    return TransactionTagsCompanion(
      transactionId: Value(transactionId),
      tagId: Value(tagId),
    );
  }

  factory TransactionTagRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TransactionTagRow(
      transactionId: serializer.fromJson<int>(json['transactionId']),
      tagId: serializer.fromJson<int>(json['tagId']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'transactionId': serializer.toJson<int>(transactionId),
      'tagId': serializer.toJson<int>(tagId),
    };
  }

  TransactionTagRow copyWith({int? transactionId, int? tagId}) =>
      TransactionTagRow(
        transactionId: transactionId ?? this.transactionId,
        tagId: tagId ?? this.tagId,
      );
  TransactionTagRow copyWithCompanion(TransactionTagsCompanion data) {
    return TransactionTagRow(
      transactionId: data.transactionId.present
          ? data.transactionId.value
          : this.transactionId,
      tagId: data.tagId.present ? data.tagId.value : this.tagId,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TransactionTagRow(')
          ..write('transactionId: $transactionId, ')
          ..write('tagId: $tagId')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(transactionId, tagId);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TransactionTagRow &&
          other.transactionId == this.transactionId &&
          other.tagId == this.tagId);
}

class TransactionTagsCompanion extends UpdateCompanion<TransactionTagRow> {
  final Value<int> transactionId;
  final Value<int> tagId;
  final Value<int> rowid;
  const TransactionTagsCompanion({
    this.transactionId = const Value.absent(),
    this.tagId = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TransactionTagsCompanion.insert({
    required int transactionId,
    required int tagId,
    this.rowid = const Value.absent(),
  }) : transactionId = Value(transactionId),
       tagId = Value(tagId);
  static Insertable<TransactionTagRow> custom({
    Expression<int>? transactionId,
    Expression<int>? tagId,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (transactionId != null) 'transaction_id': transactionId,
      if (tagId != null) 'tag_id': tagId,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TransactionTagsCompanion copyWith({
    Value<int>? transactionId,
    Value<int>? tagId,
    Value<int>? rowid,
  }) {
    return TransactionTagsCompanion(
      transactionId: transactionId ?? this.transactionId,
      tagId: tagId ?? this.tagId,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (transactionId.present) {
      map['transaction_id'] = Variable<int>(transactionId.value);
    }
    if (tagId.present) {
      map['tag_id'] = Variable<int>(tagId.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TransactionTagsCompanion(')
          ..write('transactionId: $transactionId, ')
          ..write('tagId: $tagId, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AccountReconciliationsTable extends AccountReconciliations
    with TableInfo<$AccountReconciliationsTable, AccountReconciliationRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AccountReconciliationsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _accountIdMeta = const VerificationMeta(
    'accountId',
  );
  @override
  late final GeneratedColumn<int> accountId = GeneratedColumn<int>(
    'account_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES accounts (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _confirmedLocalDateMeta =
      const VerificationMeta('confirmedLocalDate');
  @override
  late final GeneratedColumn<String> confirmedLocalDate =
      GeneratedColumn<String>(
        'confirmed_local_date',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      );
  static const VerificationMeta _timezoneIdMeta = const VerificationMeta(
    'timezoneId',
  );
  @override
  late final GeneratedColumn<String> timezoneId = GeneratedColumn<String>(
    'timezone_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _cutoffAtMsMeta = const VerificationMeta(
    'cutoffAtMs',
  );
  @override
  late final GeneratedColumn<int> cutoffAtMs = GeneratedColumn<int>(
    'cutoff_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _confirmedAtMsMeta = const VerificationMeta(
    'confirmedAtMs',
  );
  @override
  late final GeneratedColumn<int> confirmedAtMs = GeneratedColumn<int>(
    'confirmed_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _reviewFromMsMeta = const VerificationMeta(
    'reviewFromMs',
  );
  @override
  late final GeneratedColumn<int> reviewFromMs = GeneratedColumn<int>(
    'review_from_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _stateRevisionMeta = const VerificationMeta(
    'stateRevision',
  );
  @override
  late final GeneratedColumn<int> stateRevision = GeneratedColumn<int>(
    'state_revision',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    accountId,
    confirmedLocalDate,
    timezoneId,
    cutoffAtMs,
    confirmedAtMs,
    reviewFromMs,
    stateRevision,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'account_reconciliations';
  @override
  VerificationContext validateIntegrity(
    Insertable<AccountReconciliationRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('account_id')) {
      context.handle(
        _accountIdMeta,
        accountId.isAcceptableOrUnknown(data['account_id']!, _accountIdMeta),
      );
    }
    if (data.containsKey('confirmed_local_date')) {
      context.handle(
        _confirmedLocalDateMeta,
        confirmedLocalDate.isAcceptableOrUnknown(
          data['confirmed_local_date']!,
          _confirmedLocalDateMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_confirmedLocalDateMeta);
    }
    if (data.containsKey('timezone_id')) {
      context.handle(
        _timezoneIdMeta,
        timezoneId.isAcceptableOrUnknown(data['timezone_id']!, _timezoneIdMeta),
      );
    } else if (isInserting) {
      context.missing(_timezoneIdMeta);
    }
    if (data.containsKey('cutoff_at_ms')) {
      context.handle(
        _cutoffAtMsMeta,
        cutoffAtMs.isAcceptableOrUnknown(
          data['cutoff_at_ms']!,
          _cutoffAtMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_cutoffAtMsMeta);
    }
    if (data.containsKey('confirmed_at_ms')) {
      context.handle(
        _confirmedAtMsMeta,
        confirmedAtMs.isAcceptableOrUnknown(
          data['confirmed_at_ms']!,
          _confirmedAtMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_confirmedAtMsMeta);
    }
    if (data.containsKey('review_from_ms')) {
      context.handle(
        _reviewFromMsMeta,
        reviewFromMs.isAcceptableOrUnknown(
          data['review_from_ms']!,
          _reviewFromMsMeta,
        ),
      );
    }
    if (data.containsKey('state_revision')) {
      context.handle(
        _stateRevisionMeta,
        stateRevision.isAcceptableOrUnknown(
          data['state_revision']!,
          _stateRevisionMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_stateRevisionMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {accountId};
  @override
  AccountReconciliationRow map(
    Map<String, dynamic> data, {
    String? tablePrefix,
  }) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AccountReconciliationRow(
      accountId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}account_id'],
      )!,
      confirmedLocalDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}confirmed_local_date'],
      )!,
      timezoneId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}timezone_id'],
      )!,
      cutoffAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}cutoff_at_ms'],
      )!,
      confirmedAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}confirmed_at_ms'],
      )!,
      reviewFromMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}review_from_ms'],
      ),
      stateRevision: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}state_revision'],
      )!,
    );
  }

  @override
  $AccountReconciliationsTable createAlias(String alias) {
    return $AccountReconciliationsTable(attachedDatabase, alias);
  }
}

class AccountReconciliationRow extends DataClass
    implements Insertable<AccountReconciliationRow> {
  final int accountId;

  /// Fixed width `YYYY-MM-DD` of the last confirmed cutoff day.
  final String confirmedLocalDate;

  /// Zone the user confirmed the cutoff in; offline IANA identifier.
  final String timezoneId;

  /// Exclusive cutoff instant: the first valid moment after the confirmed day.
  final int cutoffAtMs;

  /// When the confirmation was actually saved.
  final int confirmedAtMs;

  /// Earliest instant that invalidated this confirmation, null when clean.
  final int? reviewFromMs;

  /// Monotonic state version, 1 on the first confirmation.
  ///
  /// Comparing instants alone cannot detect a second confirmation within the
  /// same millisecond or a clock rollback, so previews carry this version.
  final int stateRevision;
  const AccountReconciliationRow({
    required this.accountId,
    required this.confirmedLocalDate,
    required this.timezoneId,
    required this.cutoffAtMs,
    required this.confirmedAtMs,
    this.reviewFromMs,
    required this.stateRevision,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['account_id'] = Variable<int>(accountId);
    map['confirmed_local_date'] = Variable<String>(confirmedLocalDate);
    map['timezone_id'] = Variable<String>(timezoneId);
    map['cutoff_at_ms'] = Variable<int>(cutoffAtMs);
    map['confirmed_at_ms'] = Variable<int>(confirmedAtMs);
    if (!nullToAbsent || reviewFromMs != null) {
      map['review_from_ms'] = Variable<int>(reviewFromMs);
    }
    map['state_revision'] = Variable<int>(stateRevision);
    return map;
  }

  AccountReconciliationsCompanion toCompanion(bool nullToAbsent) {
    return AccountReconciliationsCompanion(
      accountId: Value(accountId),
      confirmedLocalDate: Value(confirmedLocalDate),
      timezoneId: Value(timezoneId),
      cutoffAtMs: Value(cutoffAtMs),
      confirmedAtMs: Value(confirmedAtMs),
      reviewFromMs: reviewFromMs == null && nullToAbsent
          ? const Value.absent()
          : Value(reviewFromMs),
      stateRevision: Value(stateRevision),
    );
  }

  factory AccountReconciliationRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AccountReconciliationRow(
      accountId: serializer.fromJson<int>(json['accountId']),
      confirmedLocalDate: serializer.fromJson<String>(
        json['confirmedLocalDate'],
      ),
      timezoneId: serializer.fromJson<String>(json['timezoneId']),
      cutoffAtMs: serializer.fromJson<int>(json['cutoffAtMs']),
      confirmedAtMs: serializer.fromJson<int>(json['confirmedAtMs']),
      reviewFromMs: serializer.fromJson<int?>(json['reviewFromMs']),
      stateRevision: serializer.fromJson<int>(json['stateRevision']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'accountId': serializer.toJson<int>(accountId),
      'confirmedLocalDate': serializer.toJson<String>(confirmedLocalDate),
      'timezoneId': serializer.toJson<String>(timezoneId),
      'cutoffAtMs': serializer.toJson<int>(cutoffAtMs),
      'confirmedAtMs': serializer.toJson<int>(confirmedAtMs),
      'reviewFromMs': serializer.toJson<int?>(reviewFromMs),
      'stateRevision': serializer.toJson<int>(stateRevision),
    };
  }

  AccountReconciliationRow copyWith({
    int? accountId,
    String? confirmedLocalDate,
    String? timezoneId,
    int? cutoffAtMs,
    int? confirmedAtMs,
    Value<int?> reviewFromMs = const Value.absent(),
    int? stateRevision,
  }) => AccountReconciliationRow(
    accountId: accountId ?? this.accountId,
    confirmedLocalDate: confirmedLocalDate ?? this.confirmedLocalDate,
    timezoneId: timezoneId ?? this.timezoneId,
    cutoffAtMs: cutoffAtMs ?? this.cutoffAtMs,
    confirmedAtMs: confirmedAtMs ?? this.confirmedAtMs,
    reviewFromMs: reviewFromMs.present ? reviewFromMs.value : this.reviewFromMs,
    stateRevision: stateRevision ?? this.stateRevision,
  );
  AccountReconciliationRow copyWithCompanion(
    AccountReconciliationsCompanion data,
  ) {
    return AccountReconciliationRow(
      accountId: data.accountId.present ? data.accountId.value : this.accountId,
      confirmedLocalDate: data.confirmedLocalDate.present
          ? data.confirmedLocalDate.value
          : this.confirmedLocalDate,
      timezoneId: data.timezoneId.present
          ? data.timezoneId.value
          : this.timezoneId,
      cutoffAtMs: data.cutoffAtMs.present
          ? data.cutoffAtMs.value
          : this.cutoffAtMs,
      confirmedAtMs: data.confirmedAtMs.present
          ? data.confirmedAtMs.value
          : this.confirmedAtMs,
      reviewFromMs: data.reviewFromMs.present
          ? data.reviewFromMs.value
          : this.reviewFromMs,
      stateRevision: data.stateRevision.present
          ? data.stateRevision.value
          : this.stateRevision,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AccountReconciliationRow(')
          ..write('accountId: $accountId, ')
          ..write('confirmedLocalDate: $confirmedLocalDate, ')
          ..write('timezoneId: $timezoneId, ')
          ..write('cutoffAtMs: $cutoffAtMs, ')
          ..write('confirmedAtMs: $confirmedAtMs, ')
          ..write('reviewFromMs: $reviewFromMs, ')
          ..write('stateRevision: $stateRevision')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    accountId,
    confirmedLocalDate,
    timezoneId,
    cutoffAtMs,
    confirmedAtMs,
    reviewFromMs,
    stateRevision,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AccountReconciliationRow &&
          other.accountId == this.accountId &&
          other.confirmedLocalDate == this.confirmedLocalDate &&
          other.timezoneId == this.timezoneId &&
          other.cutoffAtMs == this.cutoffAtMs &&
          other.confirmedAtMs == this.confirmedAtMs &&
          other.reviewFromMs == this.reviewFromMs &&
          other.stateRevision == this.stateRevision);
}

class AccountReconciliationsCompanion
    extends UpdateCompanion<AccountReconciliationRow> {
  final Value<int> accountId;
  final Value<String> confirmedLocalDate;
  final Value<String> timezoneId;
  final Value<int> cutoffAtMs;
  final Value<int> confirmedAtMs;
  final Value<int?> reviewFromMs;
  final Value<int> stateRevision;
  const AccountReconciliationsCompanion({
    this.accountId = const Value.absent(),
    this.confirmedLocalDate = const Value.absent(),
    this.timezoneId = const Value.absent(),
    this.cutoffAtMs = const Value.absent(),
    this.confirmedAtMs = const Value.absent(),
    this.reviewFromMs = const Value.absent(),
    this.stateRevision = const Value.absent(),
  });
  AccountReconciliationsCompanion.insert({
    this.accountId = const Value.absent(),
    required String confirmedLocalDate,
    required String timezoneId,
    required int cutoffAtMs,
    required int confirmedAtMs,
    this.reviewFromMs = const Value.absent(),
    required int stateRevision,
  }) : confirmedLocalDate = Value(confirmedLocalDate),
       timezoneId = Value(timezoneId),
       cutoffAtMs = Value(cutoffAtMs),
       confirmedAtMs = Value(confirmedAtMs),
       stateRevision = Value(stateRevision);
  static Insertable<AccountReconciliationRow> custom({
    Expression<int>? accountId,
    Expression<String>? confirmedLocalDate,
    Expression<String>? timezoneId,
    Expression<int>? cutoffAtMs,
    Expression<int>? confirmedAtMs,
    Expression<int>? reviewFromMs,
    Expression<int>? stateRevision,
  }) {
    return RawValuesInsertable({
      if (accountId != null) 'account_id': accountId,
      if (confirmedLocalDate != null)
        'confirmed_local_date': confirmedLocalDate,
      if (timezoneId != null) 'timezone_id': timezoneId,
      if (cutoffAtMs != null) 'cutoff_at_ms': cutoffAtMs,
      if (confirmedAtMs != null) 'confirmed_at_ms': confirmedAtMs,
      if (reviewFromMs != null) 'review_from_ms': reviewFromMs,
      if (stateRevision != null) 'state_revision': stateRevision,
    });
  }

  AccountReconciliationsCompanion copyWith({
    Value<int>? accountId,
    Value<String>? confirmedLocalDate,
    Value<String>? timezoneId,
    Value<int>? cutoffAtMs,
    Value<int>? confirmedAtMs,
    Value<int?>? reviewFromMs,
    Value<int>? stateRevision,
  }) {
    return AccountReconciliationsCompanion(
      accountId: accountId ?? this.accountId,
      confirmedLocalDate: confirmedLocalDate ?? this.confirmedLocalDate,
      timezoneId: timezoneId ?? this.timezoneId,
      cutoffAtMs: cutoffAtMs ?? this.cutoffAtMs,
      confirmedAtMs: confirmedAtMs ?? this.confirmedAtMs,
      reviewFromMs: reviewFromMs ?? this.reviewFromMs,
      stateRevision: stateRevision ?? this.stateRevision,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (accountId.present) {
      map['account_id'] = Variable<int>(accountId.value);
    }
    if (confirmedLocalDate.present) {
      map['confirmed_local_date'] = Variable<String>(confirmedLocalDate.value);
    }
    if (timezoneId.present) {
      map['timezone_id'] = Variable<String>(timezoneId.value);
    }
    if (cutoffAtMs.present) {
      map['cutoff_at_ms'] = Variable<int>(cutoffAtMs.value);
    }
    if (confirmedAtMs.present) {
      map['confirmed_at_ms'] = Variable<int>(confirmedAtMs.value);
    }
    if (reviewFromMs.present) {
      map['review_from_ms'] = Variable<int>(reviewFromMs.value);
    }
    if (stateRevision.present) {
      map['state_revision'] = Variable<int>(stateRevision.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AccountReconciliationsCompanion(')
          ..write('accountId: $accountId, ')
          ..write('confirmedLocalDate: $confirmedLocalDate, ')
          ..write('timezoneId: $timezoneId, ')
          ..write('cutoffAtMs: $cutoffAtMs, ')
          ..write('confirmedAtMs: $confirmedAtMs, ')
          ..write('reviewFromMs: $reviewFromMs, ')
          ..write('stateRevision: $stateRevision')
          ..write(')'))
        .toString();
  }
}

class $AppSettingsTable extends AppSettings
    with TableInfo<$AppSettingsTable, AppSettingRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AppSettingsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _creditCardDisplayMeta = const VerificationMeta(
    'creditCardDisplay',
  );
  @override
  late final GeneratedColumn<String> creditCardDisplay =
      GeneratedColumn<String>(
        'credit_card_display',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        defaultValue: const Constant('debt'),
      );
  static const VerificationMeta _autoSaveDraftMeta = const VerificationMeta(
    'autoSaveDraft',
  );
  @override
  late final GeneratedColumn<bool> autoSaveDraft = GeneratedColumn<bool>(
    'auto_save_draft',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("auto_save_draft" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  static const VerificationMeta _autoPostScheduledTransactionsMeta =
      const VerificationMeta('autoPostScheduledTransactions');
  @override
  late final GeneratedColumn<bool> autoPostScheduledTransactions =
      GeneratedColumn<bool>(
        'auto_post_scheduled_transactions',
        aliasedName,
        false,
        type: DriftSqlType.bool,
        requiredDuringInsert: false,
        defaultConstraints: GeneratedColumn.constraintIsAlways(
          'CHECK ("auto_post_scheduled_transactions" IN (0, 1))',
        ),
        defaultValue: const Constant(true),
      );
  static const VerificationMeta _hideBalancesMeta = const VerificationMeta(
    'hideBalances',
  );
  @override
  late final GeneratedColumn<bool> hideBalances = GeneratedColumn<bool>(
    'hide_balances',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("hide_balances" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _overviewLayoutMeta = const VerificationMeta(
    'overviewLayout',
  );
  @override
  late final GeneratedColumn<String> overviewLayout = GeneratedColumn<String>(
    'overview_layout',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _statisticsPreferencesMeta =
      const VerificationMeta('statisticsPreferences');
  @override
  late final GeneratedColumn<String> statisticsPreferences =
      GeneratedColumn<String>(
        'statistics_preferences',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _exchangeRateSourceMeta =
      const VerificationMeta('exchangeRateSource');
  @override
  late final GeneratedColumn<String> exchangeRateSource =
      GeneratedColumn<String>(
        'exchange_rate_source',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        defaultValue: const Constant('euro_central_bank'),
      );
  static const VerificationMeta _exchangeRateCacheExpirationMeta =
      const VerificationMeta('exchangeRateCacheExpiration');
  @override
  late final GeneratedColumn<int> exchangeRateCacheExpiration =
      GeneratedColumn<int>(
        'exchange_rate_cache_expiration',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: false,
        defaultValue: const Constant(0),
      );
  static const VerificationMeta _autoUpdateExchangeRatesMeta =
      const VerificationMeta('autoUpdateExchangeRates');
  @override
  late final GeneratedColumn<bool> autoUpdateExchangeRates =
      GeneratedColumn<bool>(
        'auto_update_exchange_rates',
        aliasedName,
        false,
        type: DriftSqlType.bool,
        requiredDuringInsert: false,
        defaultConstraints: GeneratedColumn.constraintIsAlways(
          'CHECK ("auto_update_exchange_rates" IN (0, 1))',
        ),
        defaultValue: const Constant(false),
      );
  static const VerificationMeta _exchangeRateSortMeta = const VerificationMeta(
    'exchangeRateSort',
  );
  @override
  late final GeneratedColumn<String> exchangeRateSort = GeneratedColumn<String>(
    'exchange_rate_sort',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('code'),
  );
  static const VerificationMeta _exchangeRateProxyMeta = const VerificationMeta(
    'exchangeRateProxy',
  );
  @override
  late final GeneratedColumn<String> exchangeRateProxy =
      GeneratedColumn<String>(
        'exchange_rate_proxy',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        defaultValue: const Constant('system'),
      );
  static const VerificationMeta _exchangeRateSkipTlsVerifyMeta =
      const VerificationMeta('exchangeRateSkipTlsVerify');
  @override
  late final GeneratedColumn<bool> exchangeRateSkipTlsVerify =
      GeneratedColumn<bool>(
        'exchange_rate_skip_tls_verify',
        aliasedName,
        false,
        type: DriftSqlType.bool,
        requiredDuringInsert: false,
        defaultConstraints: GeneratedColumn.constraintIsAlways(
          'CHECK ("exchange_rate_skip_tls_verify" IN (0, 1))',
        ),
        defaultValue: const Constant(false),
      );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    creditCardDisplay,
    autoSaveDraft,
    autoPostScheduledTransactions,
    hideBalances,
    overviewLayout,
    statisticsPreferences,
    exchangeRateSource,
    exchangeRateCacheExpiration,
    autoUpdateExchangeRates,
    exchangeRateSort,
    exchangeRateProxy,
    exchangeRateSkipTlsVerify,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'app_settings';
  @override
  VerificationContext validateIntegrity(
    Insertable<AppSettingRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('credit_card_display')) {
      context.handle(
        _creditCardDisplayMeta,
        creditCardDisplay.isAcceptableOrUnknown(
          data['credit_card_display']!,
          _creditCardDisplayMeta,
        ),
      );
    }
    if (data.containsKey('auto_save_draft')) {
      context.handle(
        _autoSaveDraftMeta,
        autoSaveDraft.isAcceptableOrUnknown(
          data['auto_save_draft']!,
          _autoSaveDraftMeta,
        ),
      );
    }
    if (data.containsKey('auto_post_scheduled_transactions')) {
      context.handle(
        _autoPostScheduledTransactionsMeta,
        autoPostScheduledTransactions.isAcceptableOrUnknown(
          data['auto_post_scheduled_transactions']!,
          _autoPostScheduledTransactionsMeta,
        ),
      );
    }
    if (data.containsKey('hide_balances')) {
      context.handle(
        _hideBalancesMeta,
        hideBalances.isAcceptableOrUnknown(
          data['hide_balances']!,
          _hideBalancesMeta,
        ),
      );
    }
    if (data.containsKey('overview_layout')) {
      context.handle(
        _overviewLayoutMeta,
        overviewLayout.isAcceptableOrUnknown(
          data['overview_layout']!,
          _overviewLayoutMeta,
        ),
      );
    }
    if (data.containsKey('statistics_preferences')) {
      context.handle(
        _statisticsPreferencesMeta,
        statisticsPreferences.isAcceptableOrUnknown(
          data['statistics_preferences']!,
          _statisticsPreferencesMeta,
        ),
      );
    }
    if (data.containsKey('exchange_rate_source')) {
      context.handle(
        _exchangeRateSourceMeta,
        exchangeRateSource.isAcceptableOrUnknown(
          data['exchange_rate_source']!,
          _exchangeRateSourceMeta,
        ),
      );
    }
    if (data.containsKey('exchange_rate_cache_expiration')) {
      context.handle(
        _exchangeRateCacheExpirationMeta,
        exchangeRateCacheExpiration.isAcceptableOrUnknown(
          data['exchange_rate_cache_expiration']!,
          _exchangeRateCacheExpirationMeta,
        ),
      );
    }
    if (data.containsKey('auto_update_exchange_rates')) {
      context.handle(
        _autoUpdateExchangeRatesMeta,
        autoUpdateExchangeRates.isAcceptableOrUnknown(
          data['auto_update_exchange_rates']!,
          _autoUpdateExchangeRatesMeta,
        ),
      );
    }
    if (data.containsKey('exchange_rate_sort')) {
      context.handle(
        _exchangeRateSortMeta,
        exchangeRateSort.isAcceptableOrUnknown(
          data['exchange_rate_sort']!,
          _exchangeRateSortMeta,
        ),
      );
    }
    if (data.containsKey('exchange_rate_proxy')) {
      context.handle(
        _exchangeRateProxyMeta,
        exchangeRateProxy.isAcceptableOrUnknown(
          data['exchange_rate_proxy']!,
          _exchangeRateProxyMeta,
        ),
      );
    }
    if (data.containsKey('exchange_rate_skip_tls_verify')) {
      context.handle(
        _exchangeRateSkipTlsVerifyMeta,
        exchangeRateSkipTlsVerify.isAcceptableOrUnknown(
          data['exchange_rate_skip_tls_verify']!,
          _exchangeRateSkipTlsVerifyMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  AppSettingRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AppSettingRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      creditCardDisplay: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}credit_card_display'],
      )!,
      autoSaveDraft: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}auto_save_draft'],
      )!,
      autoPostScheduledTransactions: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}auto_post_scheduled_transactions'],
      )!,
      hideBalances: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}hide_balances'],
      )!,
      overviewLayout: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}overview_layout'],
      ),
      statisticsPreferences: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}statistics_preferences'],
      ),
      exchangeRateSource: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}exchange_rate_source'],
      )!,
      exchangeRateCacheExpiration: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}exchange_rate_cache_expiration'],
      )!,
      autoUpdateExchangeRates: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}auto_update_exchange_rates'],
      )!,
      exchangeRateSort: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}exchange_rate_sort'],
      )!,
      exchangeRateProxy: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}exchange_rate_proxy'],
      )!,
      exchangeRateSkipTlsVerify: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}exchange_rate_skip_tls_verify'],
      )!,
    );
  }

  @override
  $AppSettingsTable createAlias(String alias) {
    return $AppSettingsTable(attachedDatabase, alias);
  }
}

class AppSettingRow extends DataClass implements Insertable<AppSettingRow> {
  final int id;
  final String creditCardDisplay;

  /// Whether form input is snapshotted to `transaction_drafts` automatically.
  final bool autoSaveDraft;

  /// Whether due schedule occurrences are posted without asking.
  ///
  /// Enabled by default on a fresh ledger and when upgrading an older one; a
  /// plan level pause stays independent of this switch.
  final bool autoPostScheduledTransactions;

  /// Whether statistics and the overview mask every amount.
  ///
  /// A presentation only switch: counts, shares and chart shapes stay visible
  /// and no read or derived value is affected.
  final bool hideBalances;

  /// Saved overview component layout, null means the default layout.
  ///
  /// A versioned JSON document; `null` instead of a copy of the default keeps
  /// "this ledger was never customised" readable without comparing documents.
  final String? overviewLayout;

  /// Saved statistics view preferences, null means every default applies.
  ///
  /// A versioned JSON document holding the period, filter, metric, dimension,
  /// sort and chart type the view last used.
  final String? statisticsPreferences;

  /// Identifier of the exchange rate data source used by the next refresh.
  final String exchangeRateSource;

  /// Seconds a fetched rate stays usable before it is dropped.
  ///
  /// `0` means cached without expiry, any negative value disables the cache so
  /// every visit refreshes, matching the reference product.
  final int exchangeRateCacheExpiration;

  /// Whether opening the rates page refreshes once; default off.
  final bool autoUpdateExchangeRates;

  /// Sort order of the rates list: `code`, `name` or `rate`.
  final String exchangeRateSort;

  /// Proxy of the refresh requests: `system`, `none` or a proxy URL.
  final String exchangeRateProxy;

  /// Whether TLS certificates are accepted unchecked; default off.
  final bool exchangeRateSkipTlsVerify;
  const AppSettingRow({
    required this.id,
    required this.creditCardDisplay,
    required this.autoSaveDraft,
    required this.autoPostScheduledTransactions,
    required this.hideBalances,
    this.overviewLayout,
    this.statisticsPreferences,
    required this.exchangeRateSource,
    required this.exchangeRateCacheExpiration,
    required this.autoUpdateExchangeRates,
    required this.exchangeRateSort,
    required this.exchangeRateProxy,
    required this.exchangeRateSkipTlsVerify,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['credit_card_display'] = Variable<String>(creditCardDisplay);
    map['auto_save_draft'] = Variable<bool>(autoSaveDraft);
    map['auto_post_scheduled_transactions'] = Variable<bool>(
      autoPostScheduledTransactions,
    );
    map['hide_balances'] = Variable<bool>(hideBalances);
    if (!nullToAbsent || overviewLayout != null) {
      map['overview_layout'] = Variable<String>(overviewLayout);
    }
    if (!nullToAbsent || statisticsPreferences != null) {
      map['statistics_preferences'] = Variable<String>(statisticsPreferences);
    }
    map['exchange_rate_source'] = Variable<String>(exchangeRateSource);
    map['exchange_rate_cache_expiration'] = Variable<int>(
      exchangeRateCacheExpiration,
    );
    map['auto_update_exchange_rates'] = Variable<bool>(autoUpdateExchangeRates);
    map['exchange_rate_sort'] = Variable<String>(exchangeRateSort);
    map['exchange_rate_proxy'] = Variable<String>(exchangeRateProxy);
    map['exchange_rate_skip_tls_verify'] = Variable<bool>(
      exchangeRateSkipTlsVerify,
    );
    return map;
  }

  AppSettingsCompanion toCompanion(bool nullToAbsent) {
    return AppSettingsCompanion(
      id: Value(id),
      creditCardDisplay: Value(creditCardDisplay),
      autoSaveDraft: Value(autoSaveDraft),
      autoPostScheduledTransactions: Value(autoPostScheduledTransactions),
      hideBalances: Value(hideBalances),
      overviewLayout: overviewLayout == null && nullToAbsent
          ? const Value.absent()
          : Value(overviewLayout),
      statisticsPreferences: statisticsPreferences == null && nullToAbsent
          ? const Value.absent()
          : Value(statisticsPreferences),
      exchangeRateSource: Value(exchangeRateSource),
      exchangeRateCacheExpiration: Value(exchangeRateCacheExpiration),
      autoUpdateExchangeRates: Value(autoUpdateExchangeRates),
      exchangeRateSort: Value(exchangeRateSort),
      exchangeRateProxy: Value(exchangeRateProxy),
      exchangeRateSkipTlsVerify: Value(exchangeRateSkipTlsVerify),
    );
  }

  factory AppSettingRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AppSettingRow(
      id: serializer.fromJson<int>(json['id']),
      creditCardDisplay: serializer.fromJson<String>(json['creditCardDisplay']),
      autoSaveDraft: serializer.fromJson<bool>(json['autoSaveDraft']),
      autoPostScheduledTransactions: serializer.fromJson<bool>(
        json['autoPostScheduledTransactions'],
      ),
      hideBalances: serializer.fromJson<bool>(json['hideBalances']),
      overviewLayout: serializer.fromJson<String?>(json['overviewLayout']),
      statisticsPreferences: serializer.fromJson<String?>(
        json['statisticsPreferences'],
      ),
      exchangeRateSource: serializer.fromJson<String>(
        json['exchangeRateSource'],
      ),
      exchangeRateCacheExpiration: serializer.fromJson<int>(
        json['exchangeRateCacheExpiration'],
      ),
      autoUpdateExchangeRates: serializer.fromJson<bool>(
        json['autoUpdateExchangeRates'],
      ),
      exchangeRateSort: serializer.fromJson<String>(json['exchangeRateSort']),
      exchangeRateProxy: serializer.fromJson<String>(json['exchangeRateProxy']),
      exchangeRateSkipTlsVerify: serializer.fromJson<bool>(
        json['exchangeRateSkipTlsVerify'],
      ),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'creditCardDisplay': serializer.toJson<String>(creditCardDisplay),
      'autoSaveDraft': serializer.toJson<bool>(autoSaveDraft),
      'autoPostScheduledTransactions': serializer.toJson<bool>(
        autoPostScheduledTransactions,
      ),
      'hideBalances': serializer.toJson<bool>(hideBalances),
      'overviewLayout': serializer.toJson<String?>(overviewLayout),
      'statisticsPreferences': serializer.toJson<String?>(
        statisticsPreferences,
      ),
      'exchangeRateSource': serializer.toJson<String>(exchangeRateSource),
      'exchangeRateCacheExpiration': serializer.toJson<int>(
        exchangeRateCacheExpiration,
      ),
      'autoUpdateExchangeRates': serializer.toJson<bool>(
        autoUpdateExchangeRates,
      ),
      'exchangeRateSort': serializer.toJson<String>(exchangeRateSort),
      'exchangeRateProxy': serializer.toJson<String>(exchangeRateProxy),
      'exchangeRateSkipTlsVerify': serializer.toJson<bool>(
        exchangeRateSkipTlsVerify,
      ),
    };
  }

  AppSettingRow copyWith({
    int? id,
    String? creditCardDisplay,
    bool? autoSaveDraft,
    bool? autoPostScheduledTransactions,
    bool? hideBalances,
    Value<String?> overviewLayout = const Value.absent(),
    Value<String?> statisticsPreferences = const Value.absent(),
    String? exchangeRateSource,
    int? exchangeRateCacheExpiration,
    bool? autoUpdateExchangeRates,
    String? exchangeRateSort,
    String? exchangeRateProxy,
    bool? exchangeRateSkipTlsVerify,
  }) => AppSettingRow(
    id: id ?? this.id,
    creditCardDisplay: creditCardDisplay ?? this.creditCardDisplay,
    autoSaveDraft: autoSaveDraft ?? this.autoSaveDraft,
    autoPostScheduledTransactions:
        autoPostScheduledTransactions ?? this.autoPostScheduledTransactions,
    hideBalances: hideBalances ?? this.hideBalances,
    overviewLayout: overviewLayout.present
        ? overviewLayout.value
        : this.overviewLayout,
    statisticsPreferences: statisticsPreferences.present
        ? statisticsPreferences.value
        : this.statisticsPreferences,
    exchangeRateSource: exchangeRateSource ?? this.exchangeRateSource,
    exchangeRateCacheExpiration:
        exchangeRateCacheExpiration ?? this.exchangeRateCacheExpiration,
    autoUpdateExchangeRates:
        autoUpdateExchangeRates ?? this.autoUpdateExchangeRates,
    exchangeRateSort: exchangeRateSort ?? this.exchangeRateSort,
    exchangeRateProxy: exchangeRateProxy ?? this.exchangeRateProxy,
    exchangeRateSkipTlsVerify:
        exchangeRateSkipTlsVerify ?? this.exchangeRateSkipTlsVerify,
  );
  AppSettingRow copyWithCompanion(AppSettingsCompanion data) {
    return AppSettingRow(
      id: data.id.present ? data.id.value : this.id,
      creditCardDisplay: data.creditCardDisplay.present
          ? data.creditCardDisplay.value
          : this.creditCardDisplay,
      autoSaveDraft: data.autoSaveDraft.present
          ? data.autoSaveDraft.value
          : this.autoSaveDraft,
      autoPostScheduledTransactions: data.autoPostScheduledTransactions.present
          ? data.autoPostScheduledTransactions.value
          : this.autoPostScheduledTransactions,
      hideBalances: data.hideBalances.present
          ? data.hideBalances.value
          : this.hideBalances,
      overviewLayout: data.overviewLayout.present
          ? data.overviewLayout.value
          : this.overviewLayout,
      statisticsPreferences: data.statisticsPreferences.present
          ? data.statisticsPreferences.value
          : this.statisticsPreferences,
      exchangeRateSource: data.exchangeRateSource.present
          ? data.exchangeRateSource.value
          : this.exchangeRateSource,
      exchangeRateCacheExpiration: data.exchangeRateCacheExpiration.present
          ? data.exchangeRateCacheExpiration.value
          : this.exchangeRateCacheExpiration,
      autoUpdateExchangeRates: data.autoUpdateExchangeRates.present
          ? data.autoUpdateExchangeRates.value
          : this.autoUpdateExchangeRates,
      exchangeRateSort: data.exchangeRateSort.present
          ? data.exchangeRateSort.value
          : this.exchangeRateSort,
      exchangeRateProxy: data.exchangeRateProxy.present
          ? data.exchangeRateProxy.value
          : this.exchangeRateProxy,
      exchangeRateSkipTlsVerify: data.exchangeRateSkipTlsVerify.present
          ? data.exchangeRateSkipTlsVerify.value
          : this.exchangeRateSkipTlsVerify,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AppSettingRow(')
          ..write('id: $id, ')
          ..write('creditCardDisplay: $creditCardDisplay, ')
          ..write('autoSaveDraft: $autoSaveDraft, ')
          ..write(
            'autoPostScheduledTransactions: $autoPostScheduledTransactions, ',
          )
          ..write('hideBalances: $hideBalances, ')
          ..write('overviewLayout: $overviewLayout, ')
          ..write('statisticsPreferences: $statisticsPreferences, ')
          ..write('exchangeRateSource: $exchangeRateSource, ')
          ..write('exchangeRateCacheExpiration: $exchangeRateCacheExpiration, ')
          ..write('autoUpdateExchangeRates: $autoUpdateExchangeRates, ')
          ..write('exchangeRateSort: $exchangeRateSort, ')
          ..write('exchangeRateProxy: $exchangeRateProxy, ')
          ..write('exchangeRateSkipTlsVerify: $exchangeRateSkipTlsVerify')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    creditCardDisplay,
    autoSaveDraft,
    autoPostScheduledTransactions,
    hideBalances,
    overviewLayout,
    statisticsPreferences,
    exchangeRateSource,
    exchangeRateCacheExpiration,
    autoUpdateExchangeRates,
    exchangeRateSort,
    exchangeRateProxy,
    exchangeRateSkipTlsVerify,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AppSettingRow &&
          other.id == this.id &&
          other.creditCardDisplay == this.creditCardDisplay &&
          other.autoSaveDraft == this.autoSaveDraft &&
          other.autoPostScheduledTransactions ==
              this.autoPostScheduledTransactions &&
          other.hideBalances == this.hideBalances &&
          other.overviewLayout == this.overviewLayout &&
          other.statisticsPreferences == this.statisticsPreferences &&
          other.exchangeRateSource == this.exchangeRateSource &&
          other.exchangeRateCacheExpiration ==
              this.exchangeRateCacheExpiration &&
          other.autoUpdateExchangeRates == this.autoUpdateExchangeRates &&
          other.exchangeRateSort == this.exchangeRateSort &&
          other.exchangeRateProxy == this.exchangeRateProxy &&
          other.exchangeRateSkipTlsVerify == this.exchangeRateSkipTlsVerify);
}

class AppSettingsCompanion extends UpdateCompanion<AppSettingRow> {
  final Value<int> id;
  final Value<String> creditCardDisplay;
  final Value<bool> autoSaveDraft;
  final Value<bool> autoPostScheduledTransactions;
  final Value<bool> hideBalances;
  final Value<String?> overviewLayout;
  final Value<String?> statisticsPreferences;
  final Value<String> exchangeRateSource;
  final Value<int> exchangeRateCacheExpiration;
  final Value<bool> autoUpdateExchangeRates;
  final Value<String> exchangeRateSort;
  final Value<String> exchangeRateProxy;
  final Value<bool> exchangeRateSkipTlsVerify;
  const AppSettingsCompanion({
    this.id = const Value.absent(),
    this.creditCardDisplay = const Value.absent(),
    this.autoSaveDraft = const Value.absent(),
    this.autoPostScheduledTransactions = const Value.absent(),
    this.hideBalances = const Value.absent(),
    this.overviewLayout = const Value.absent(),
    this.statisticsPreferences = const Value.absent(),
    this.exchangeRateSource = const Value.absent(),
    this.exchangeRateCacheExpiration = const Value.absent(),
    this.autoUpdateExchangeRates = const Value.absent(),
    this.exchangeRateSort = const Value.absent(),
    this.exchangeRateProxy = const Value.absent(),
    this.exchangeRateSkipTlsVerify = const Value.absent(),
  });
  AppSettingsCompanion.insert({
    this.id = const Value.absent(),
    this.creditCardDisplay = const Value.absent(),
    this.autoSaveDraft = const Value.absent(),
    this.autoPostScheduledTransactions = const Value.absent(),
    this.hideBalances = const Value.absent(),
    this.overviewLayout = const Value.absent(),
    this.statisticsPreferences = const Value.absent(),
    this.exchangeRateSource = const Value.absent(),
    this.exchangeRateCacheExpiration = const Value.absent(),
    this.autoUpdateExchangeRates = const Value.absent(),
    this.exchangeRateSort = const Value.absent(),
    this.exchangeRateProxy = const Value.absent(),
    this.exchangeRateSkipTlsVerify = const Value.absent(),
  });
  static Insertable<AppSettingRow> custom({
    Expression<int>? id,
    Expression<String>? creditCardDisplay,
    Expression<bool>? autoSaveDraft,
    Expression<bool>? autoPostScheduledTransactions,
    Expression<bool>? hideBalances,
    Expression<String>? overviewLayout,
    Expression<String>? statisticsPreferences,
    Expression<String>? exchangeRateSource,
    Expression<int>? exchangeRateCacheExpiration,
    Expression<bool>? autoUpdateExchangeRates,
    Expression<String>? exchangeRateSort,
    Expression<String>? exchangeRateProxy,
    Expression<bool>? exchangeRateSkipTlsVerify,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (creditCardDisplay != null) 'credit_card_display': creditCardDisplay,
      if (autoSaveDraft != null) 'auto_save_draft': autoSaveDraft,
      if (autoPostScheduledTransactions != null)
        'auto_post_scheduled_transactions': autoPostScheduledTransactions,
      if (hideBalances != null) 'hide_balances': hideBalances,
      if (overviewLayout != null) 'overview_layout': overviewLayout,
      if (statisticsPreferences != null)
        'statistics_preferences': statisticsPreferences,
      if (exchangeRateSource != null)
        'exchange_rate_source': exchangeRateSource,
      if (exchangeRateCacheExpiration != null)
        'exchange_rate_cache_expiration': exchangeRateCacheExpiration,
      if (autoUpdateExchangeRates != null)
        'auto_update_exchange_rates': autoUpdateExchangeRates,
      if (exchangeRateSort != null) 'exchange_rate_sort': exchangeRateSort,
      if (exchangeRateProxy != null) 'exchange_rate_proxy': exchangeRateProxy,
      if (exchangeRateSkipTlsVerify != null)
        'exchange_rate_skip_tls_verify': exchangeRateSkipTlsVerify,
    });
  }

  AppSettingsCompanion copyWith({
    Value<int>? id,
    Value<String>? creditCardDisplay,
    Value<bool>? autoSaveDraft,
    Value<bool>? autoPostScheduledTransactions,
    Value<bool>? hideBalances,
    Value<String?>? overviewLayout,
    Value<String?>? statisticsPreferences,
    Value<String>? exchangeRateSource,
    Value<int>? exchangeRateCacheExpiration,
    Value<bool>? autoUpdateExchangeRates,
    Value<String>? exchangeRateSort,
    Value<String>? exchangeRateProxy,
    Value<bool>? exchangeRateSkipTlsVerify,
  }) {
    return AppSettingsCompanion(
      id: id ?? this.id,
      creditCardDisplay: creditCardDisplay ?? this.creditCardDisplay,
      autoSaveDraft: autoSaveDraft ?? this.autoSaveDraft,
      autoPostScheduledTransactions:
          autoPostScheduledTransactions ?? this.autoPostScheduledTransactions,
      hideBalances: hideBalances ?? this.hideBalances,
      overviewLayout: overviewLayout ?? this.overviewLayout,
      statisticsPreferences:
          statisticsPreferences ?? this.statisticsPreferences,
      exchangeRateSource: exchangeRateSource ?? this.exchangeRateSource,
      exchangeRateCacheExpiration:
          exchangeRateCacheExpiration ?? this.exchangeRateCacheExpiration,
      autoUpdateExchangeRates:
          autoUpdateExchangeRates ?? this.autoUpdateExchangeRates,
      exchangeRateSort: exchangeRateSort ?? this.exchangeRateSort,
      exchangeRateProxy: exchangeRateProxy ?? this.exchangeRateProxy,
      exchangeRateSkipTlsVerify:
          exchangeRateSkipTlsVerify ?? this.exchangeRateSkipTlsVerify,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (creditCardDisplay.present) {
      map['credit_card_display'] = Variable<String>(creditCardDisplay.value);
    }
    if (autoSaveDraft.present) {
      map['auto_save_draft'] = Variable<bool>(autoSaveDraft.value);
    }
    if (autoPostScheduledTransactions.present) {
      map['auto_post_scheduled_transactions'] = Variable<bool>(
        autoPostScheduledTransactions.value,
      );
    }
    if (hideBalances.present) {
      map['hide_balances'] = Variable<bool>(hideBalances.value);
    }
    if (overviewLayout.present) {
      map['overview_layout'] = Variable<String>(overviewLayout.value);
    }
    if (statisticsPreferences.present) {
      map['statistics_preferences'] = Variable<String>(
        statisticsPreferences.value,
      );
    }
    if (exchangeRateSource.present) {
      map['exchange_rate_source'] = Variable<String>(exchangeRateSource.value);
    }
    if (exchangeRateCacheExpiration.present) {
      map['exchange_rate_cache_expiration'] = Variable<int>(
        exchangeRateCacheExpiration.value,
      );
    }
    if (autoUpdateExchangeRates.present) {
      map['auto_update_exchange_rates'] = Variable<bool>(
        autoUpdateExchangeRates.value,
      );
    }
    if (exchangeRateSort.present) {
      map['exchange_rate_sort'] = Variable<String>(exchangeRateSort.value);
    }
    if (exchangeRateProxy.present) {
      map['exchange_rate_proxy'] = Variable<String>(exchangeRateProxy.value);
    }
    if (exchangeRateSkipTlsVerify.present) {
      map['exchange_rate_skip_tls_verify'] = Variable<bool>(
        exchangeRateSkipTlsVerify.value,
      );
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AppSettingsCompanion(')
          ..write('id: $id, ')
          ..write('creditCardDisplay: $creditCardDisplay, ')
          ..write('autoSaveDraft: $autoSaveDraft, ')
          ..write(
            'autoPostScheduledTransactions: $autoPostScheduledTransactions, ',
          )
          ..write('hideBalances: $hideBalances, ')
          ..write('overviewLayout: $overviewLayout, ')
          ..write('statisticsPreferences: $statisticsPreferences, ')
          ..write('exchangeRateSource: $exchangeRateSource, ')
          ..write('exchangeRateCacheExpiration: $exchangeRateCacheExpiration, ')
          ..write('autoUpdateExchangeRates: $autoUpdateExchangeRates, ')
          ..write('exchangeRateSort: $exchangeRateSort, ')
          ..write('exchangeRateProxy: $exchangeRateProxy, ')
          ..write('exchangeRateSkipTlsVerify: $exchangeRateSkipTlsVerify')
          ..write(')'))
        .toString();
  }
}

class $TransactionAttachmentsTable extends TransactionAttachments
    with TableInfo<$TransactionAttachmentsTable, TransactionAttachmentRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TransactionAttachmentsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _transactionIdMeta = const VerificationMeta(
    'transactionId',
  );
  @override
  late final GeneratedColumn<int> transactionId = GeneratedColumn<int>(
    'transaction_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES transactions (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _mediaFileIdMeta = const VerificationMeta(
    'mediaFileId',
  );
  @override
  late final GeneratedColumn<int> mediaFileId = GeneratedColumn<int>(
    'media_file_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES media_files (id) ON DELETE RESTRICT',
    ),
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [transactionId, mediaFileId, sortOrder];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'transaction_attachments';
  @override
  VerificationContext validateIntegrity(
    Insertable<TransactionAttachmentRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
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
    if (data.containsKey('media_file_id')) {
      context.handle(
        _mediaFileIdMeta,
        mediaFileId.isAcceptableOrUnknown(
          data['media_file_id']!,
          _mediaFileIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_mediaFileIdMeta);
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    } else if (isInserting) {
      context.missing(_sortOrderMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {transactionId, mediaFileId};
  @override
  TransactionAttachmentRow map(
    Map<String, dynamic> data, {
    String? tablePrefix,
  }) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TransactionAttachmentRow(
      transactionId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}transaction_id'],
      )!,
      mediaFileId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}media_file_id'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
    );
  }

  @override
  $TransactionAttachmentsTable createAlias(String alias) {
    return $TransactionAttachmentsTable(attachedDatabase, alias);
  }
}

class TransactionAttachmentRow extends DataClass
    implements Insertable<TransactionAttachmentRow> {
  final int transactionId;
  final int mediaFileId;
  final int sortOrder;
  const TransactionAttachmentRow({
    required this.transactionId,
    required this.mediaFileId,
    required this.sortOrder,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['transaction_id'] = Variable<int>(transactionId);
    map['media_file_id'] = Variable<int>(mediaFileId);
    map['sort_order'] = Variable<int>(sortOrder);
    return map;
  }

  TransactionAttachmentsCompanion toCompanion(bool nullToAbsent) {
    return TransactionAttachmentsCompanion(
      transactionId: Value(transactionId),
      mediaFileId: Value(mediaFileId),
      sortOrder: Value(sortOrder),
    );
  }

  factory TransactionAttachmentRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TransactionAttachmentRow(
      transactionId: serializer.fromJson<int>(json['transactionId']),
      mediaFileId: serializer.fromJson<int>(json['mediaFileId']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'transactionId': serializer.toJson<int>(transactionId),
      'mediaFileId': serializer.toJson<int>(mediaFileId),
      'sortOrder': serializer.toJson<int>(sortOrder),
    };
  }

  TransactionAttachmentRow copyWith({
    int? transactionId,
    int? mediaFileId,
    int? sortOrder,
  }) => TransactionAttachmentRow(
    transactionId: transactionId ?? this.transactionId,
    mediaFileId: mediaFileId ?? this.mediaFileId,
    sortOrder: sortOrder ?? this.sortOrder,
  );
  TransactionAttachmentRow copyWithCompanion(
    TransactionAttachmentsCompanion data,
  ) {
    return TransactionAttachmentRow(
      transactionId: data.transactionId.present
          ? data.transactionId.value
          : this.transactionId,
      mediaFileId: data.mediaFileId.present
          ? data.mediaFileId.value
          : this.mediaFileId,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TransactionAttachmentRow(')
          ..write('transactionId: $transactionId, ')
          ..write('mediaFileId: $mediaFileId, ')
          ..write('sortOrder: $sortOrder')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(transactionId, mediaFileId, sortOrder);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TransactionAttachmentRow &&
          other.transactionId == this.transactionId &&
          other.mediaFileId == this.mediaFileId &&
          other.sortOrder == this.sortOrder);
}

class TransactionAttachmentsCompanion
    extends UpdateCompanion<TransactionAttachmentRow> {
  final Value<int> transactionId;
  final Value<int> mediaFileId;
  final Value<int> sortOrder;
  final Value<int> rowid;
  const TransactionAttachmentsCompanion({
    this.transactionId = const Value.absent(),
    this.mediaFileId = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TransactionAttachmentsCompanion.insert({
    required int transactionId,
    required int mediaFileId,
    required int sortOrder,
    this.rowid = const Value.absent(),
  }) : transactionId = Value(transactionId),
       mediaFileId = Value(mediaFileId),
       sortOrder = Value(sortOrder);
  static Insertable<TransactionAttachmentRow> custom({
    Expression<int>? transactionId,
    Expression<int>? mediaFileId,
    Expression<int>? sortOrder,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (transactionId != null) 'transaction_id': transactionId,
      if (mediaFileId != null) 'media_file_id': mediaFileId,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TransactionAttachmentsCompanion copyWith({
    Value<int>? transactionId,
    Value<int>? mediaFileId,
    Value<int>? sortOrder,
    Value<int>? rowid,
  }) {
    return TransactionAttachmentsCompanion(
      transactionId: transactionId ?? this.transactionId,
      mediaFileId: mediaFileId ?? this.mediaFileId,
      sortOrder: sortOrder ?? this.sortOrder,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (transactionId.present) {
      map['transaction_id'] = Variable<int>(transactionId.value);
    }
    if (mediaFileId.present) {
      map['media_file_id'] = Variable<int>(mediaFileId.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TransactionAttachmentsCompanion(')
          ..write('transactionId: $transactionId, ')
          ..write('mediaFileId: $mediaFileId, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $TransactionDraftsTable extends TransactionDrafts
    with TableInfo<$TransactionDraftsTable, TransactionDraftRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TransactionDraftsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _slotKeyMeta = const VerificationMeta(
    'slotKey',
  );
  @override
  late final GeneratedColumn<String> slotKey = GeneratedColumn<String>(
    'slot_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _payloadVersionMeta = const VerificationMeta(
    'payloadVersion',
  );
  @override
  late final GeneratedColumn<int> payloadVersion = GeneratedColumn<int>(
    'payload_version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _payloadJsonMeta = const VerificationMeta(
    'payloadJson',
  );
  @override
  late final GeneratedColumn<String> payloadJson = GeneratedColumn<String>(
    'payload_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMsMeta = const VerificationMeta(
    'updatedAtMs',
  );
  @override
  late final GeneratedColumn<int> updatedAtMs = GeneratedColumn<int>(
    'updated_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    slotKey,
    payloadVersion,
    payloadJson,
    updatedAtMs,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'transaction_drafts';
  @override
  VerificationContext validateIntegrity(
    Insertable<TransactionDraftRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('slot_key')) {
      context.handle(
        _slotKeyMeta,
        slotKey.isAcceptableOrUnknown(data['slot_key']!, _slotKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_slotKeyMeta);
    }
    if (data.containsKey('payload_version')) {
      context.handle(
        _payloadVersionMeta,
        payloadVersion.isAcceptableOrUnknown(
          data['payload_version']!,
          _payloadVersionMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_payloadVersionMeta);
    }
    if (data.containsKey('payload_json')) {
      context.handle(
        _payloadJsonMeta,
        payloadJson.isAcceptableOrUnknown(
          data['payload_json']!,
          _payloadJsonMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_payloadJsonMeta);
    }
    if (data.containsKey('updated_at_ms')) {
      context.handle(
        _updatedAtMsMeta,
        updatedAtMs.isAcceptableOrUnknown(
          data['updated_at_ms']!,
          _updatedAtMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  TransactionDraftRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TransactionDraftRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      slotKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}slot_key'],
      )!,
      payloadVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}payload_version'],
      )!,
      payloadJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload_json'],
      )!,
      updatedAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at_ms'],
      )!,
    );
  }

  @override
  $TransactionDraftsTable createAlias(String alias) {
    return $TransactionDraftsTable(attachedDatabase, alias);
  }
}

class TransactionDraftRow extends DataClass
    implements Insertable<TransactionDraftRow> {
  final int id;
  final String slotKey;
  final int payloadVersion;
  final String payloadJson;
  final int updatedAtMs;
  const TransactionDraftRow({
    required this.id,
    required this.slotKey,
    required this.payloadVersion,
    required this.payloadJson,
    required this.updatedAtMs,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['slot_key'] = Variable<String>(slotKey);
    map['payload_version'] = Variable<int>(payloadVersion);
    map['payload_json'] = Variable<String>(payloadJson);
    map['updated_at_ms'] = Variable<int>(updatedAtMs);
    return map;
  }

  TransactionDraftsCompanion toCompanion(bool nullToAbsent) {
    return TransactionDraftsCompanion(
      id: Value(id),
      slotKey: Value(slotKey),
      payloadVersion: Value(payloadVersion),
      payloadJson: Value(payloadJson),
      updatedAtMs: Value(updatedAtMs),
    );
  }

  factory TransactionDraftRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TransactionDraftRow(
      id: serializer.fromJson<int>(json['id']),
      slotKey: serializer.fromJson<String>(json['slotKey']),
      payloadVersion: serializer.fromJson<int>(json['payloadVersion']),
      payloadJson: serializer.fromJson<String>(json['payloadJson']),
      updatedAtMs: serializer.fromJson<int>(json['updatedAtMs']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'slotKey': serializer.toJson<String>(slotKey),
      'payloadVersion': serializer.toJson<int>(payloadVersion),
      'payloadJson': serializer.toJson<String>(payloadJson),
      'updatedAtMs': serializer.toJson<int>(updatedAtMs),
    };
  }

  TransactionDraftRow copyWith({
    int? id,
    String? slotKey,
    int? payloadVersion,
    String? payloadJson,
    int? updatedAtMs,
  }) => TransactionDraftRow(
    id: id ?? this.id,
    slotKey: slotKey ?? this.slotKey,
    payloadVersion: payloadVersion ?? this.payloadVersion,
    payloadJson: payloadJson ?? this.payloadJson,
    updatedAtMs: updatedAtMs ?? this.updatedAtMs,
  );
  TransactionDraftRow copyWithCompanion(TransactionDraftsCompanion data) {
    return TransactionDraftRow(
      id: data.id.present ? data.id.value : this.id,
      slotKey: data.slotKey.present ? data.slotKey.value : this.slotKey,
      payloadVersion: data.payloadVersion.present
          ? data.payloadVersion.value
          : this.payloadVersion,
      payloadJson: data.payloadJson.present
          ? data.payloadJson.value
          : this.payloadJson,
      updatedAtMs: data.updatedAtMs.present
          ? data.updatedAtMs.value
          : this.updatedAtMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TransactionDraftRow(')
          ..write('id: $id, ')
          ..write('slotKey: $slotKey, ')
          ..write('payloadVersion: $payloadVersion, ')
          ..write('payloadJson: $payloadJson, ')
          ..write('updatedAtMs: $updatedAtMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, slotKey, payloadVersion, payloadJson, updatedAtMs);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TransactionDraftRow &&
          other.id == this.id &&
          other.slotKey == this.slotKey &&
          other.payloadVersion == this.payloadVersion &&
          other.payloadJson == this.payloadJson &&
          other.updatedAtMs == this.updatedAtMs);
}

class TransactionDraftsCompanion extends UpdateCompanion<TransactionDraftRow> {
  final Value<int> id;
  final Value<String> slotKey;
  final Value<int> payloadVersion;
  final Value<String> payloadJson;
  final Value<int> updatedAtMs;
  const TransactionDraftsCompanion({
    this.id = const Value.absent(),
    this.slotKey = const Value.absent(),
    this.payloadVersion = const Value.absent(),
    this.payloadJson = const Value.absent(),
    this.updatedAtMs = const Value.absent(),
  });
  TransactionDraftsCompanion.insert({
    this.id = const Value.absent(),
    required String slotKey,
    required int payloadVersion,
    required String payloadJson,
    required int updatedAtMs,
  }) : slotKey = Value(slotKey),
       payloadVersion = Value(payloadVersion),
       payloadJson = Value(payloadJson),
       updatedAtMs = Value(updatedAtMs);
  static Insertable<TransactionDraftRow> custom({
    Expression<int>? id,
    Expression<String>? slotKey,
    Expression<int>? payloadVersion,
    Expression<String>? payloadJson,
    Expression<int>? updatedAtMs,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (slotKey != null) 'slot_key': slotKey,
      if (payloadVersion != null) 'payload_version': payloadVersion,
      if (payloadJson != null) 'payload_json': payloadJson,
      if (updatedAtMs != null) 'updated_at_ms': updatedAtMs,
    });
  }

  TransactionDraftsCompanion copyWith({
    Value<int>? id,
    Value<String>? slotKey,
    Value<int>? payloadVersion,
    Value<String>? payloadJson,
    Value<int>? updatedAtMs,
  }) {
    return TransactionDraftsCompanion(
      id: id ?? this.id,
      slotKey: slotKey ?? this.slotKey,
      payloadVersion: payloadVersion ?? this.payloadVersion,
      payloadJson: payloadJson ?? this.payloadJson,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (slotKey.present) {
      map['slot_key'] = Variable<String>(slotKey.value);
    }
    if (payloadVersion.present) {
      map['payload_version'] = Variable<int>(payloadVersion.value);
    }
    if (payloadJson.present) {
      map['payload_json'] = Variable<String>(payloadJson.value);
    }
    if (updatedAtMs.present) {
      map['updated_at_ms'] = Variable<int>(updatedAtMs.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TransactionDraftsCompanion(')
          ..write('id: $id, ')
          ..write('slotKey: $slotKey, ')
          ..write('payloadVersion: $payloadVersion, ')
          ..write('payloadJson: $payloadJson, ')
          ..write('updatedAtMs: $updatedAtMs')
          ..write(')'))
        .toString();
  }
}

class $DraftAttachmentsTable extends DraftAttachments
    with TableInfo<$DraftAttachmentsTable, DraftAttachmentRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $DraftAttachmentsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _draftIdMeta = const VerificationMeta(
    'draftId',
  );
  @override
  late final GeneratedColumn<int> draftId = GeneratedColumn<int>(
    'draft_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES transaction_drafts (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _draftItemKeyMeta = const VerificationMeta(
    'draftItemKey',
  );
  @override
  late final GeneratedColumn<String> draftItemKey = GeneratedColumn<String>(
    'draft_item_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _mediaFileIdMeta = const VerificationMeta(
    'mediaFileId',
  );
  @override
  late final GeneratedColumn<int> mediaFileId = GeneratedColumn<int>(
    'media_file_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES media_files (id) ON DELETE RESTRICT',
    ),
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    draftId,
    draftItemKey,
    mediaFileId,
    sortOrder,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'draft_attachments';
  @override
  VerificationContext validateIntegrity(
    Insertable<DraftAttachmentRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('draft_id')) {
      context.handle(
        _draftIdMeta,
        draftId.isAcceptableOrUnknown(data['draft_id']!, _draftIdMeta),
      );
    } else if (isInserting) {
      context.missing(_draftIdMeta);
    }
    if (data.containsKey('draft_item_key')) {
      context.handle(
        _draftItemKeyMeta,
        draftItemKey.isAcceptableOrUnknown(
          data['draft_item_key']!,
          _draftItemKeyMeta,
        ),
      );
    }
    if (data.containsKey('media_file_id')) {
      context.handle(
        _mediaFileIdMeta,
        mediaFileId.isAcceptableOrUnknown(
          data['media_file_id']!,
          _mediaFileIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_mediaFileIdMeta);
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    } else if (isInserting) {
      context.missing(_sortOrderMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {draftId, draftItemKey, mediaFileId};
  @override
  DraftAttachmentRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return DraftAttachmentRow(
      draftId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}draft_id'],
      )!,
      draftItemKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}draft_item_key'],
      )!,
      mediaFileId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}media_file_id'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
    );
  }

  @override
  $DraftAttachmentsTable createAlias(String alias) {
    return $DraftAttachmentsTable(attachedDatabase, alias);
  }
}

class DraftAttachmentRow extends DataClass
    implements Insertable<DraftAttachmentRow> {
  final int draftId;
  final String draftItemKey;
  final int mediaFileId;
  final int sortOrder;
  const DraftAttachmentRow({
    required this.draftId,
    required this.draftItemKey,
    required this.mediaFileId,
    required this.sortOrder,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['draft_id'] = Variable<int>(draftId);
    map['draft_item_key'] = Variable<String>(draftItemKey);
    map['media_file_id'] = Variable<int>(mediaFileId);
    map['sort_order'] = Variable<int>(sortOrder);
    return map;
  }

  DraftAttachmentsCompanion toCompanion(bool nullToAbsent) {
    return DraftAttachmentsCompanion(
      draftId: Value(draftId),
      draftItemKey: Value(draftItemKey),
      mediaFileId: Value(mediaFileId),
      sortOrder: Value(sortOrder),
    );
  }

  factory DraftAttachmentRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return DraftAttachmentRow(
      draftId: serializer.fromJson<int>(json['draftId']),
      draftItemKey: serializer.fromJson<String>(json['draftItemKey']),
      mediaFileId: serializer.fromJson<int>(json['mediaFileId']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'draftId': serializer.toJson<int>(draftId),
      'draftItemKey': serializer.toJson<String>(draftItemKey),
      'mediaFileId': serializer.toJson<int>(mediaFileId),
      'sortOrder': serializer.toJson<int>(sortOrder),
    };
  }

  DraftAttachmentRow copyWith({
    int? draftId,
    String? draftItemKey,
    int? mediaFileId,
    int? sortOrder,
  }) => DraftAttachmentRow(
    draftId: draftId ?? this.draftId,
    draftItemKey: draftItemKey ?? this.draftItemKey,
    mediaFileId: mediaFileId ?? this.mediaFileId,
    sortOrder: sortOrder ?? this.sortOrder,
  );
  DraftAttachmentRow copyWithCompanion(DraftAttachmentsCompanion data) {
    return DraftAttachmentRow(
      draftId: data.draftId.present ? data.draftId.value : this.draftId,
      draftItemKey: data.draftItemKey.present
          ? data.draftItemKey.value
          : this.draftItemKey,
      mediaFileId: data.mediaFileId.present
          ? data.mediaFileId.value
          : this.mediaFileId,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
    );
  }

  @override
  String toString() {
    return (StringBuffer('DraftAttachmentRow(')
          ..write('draftId: $draftId, ')
          ..write('draftItemKey: $draftItemKey, ')
          ..write('mediaFileId: $mediaFileId, ')
          ..write('sortOrder: $sortOrder')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(draftId, draftItemKey, mediaFileId, sortOrder);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DraftAttachmentRow &&
          other.draftId == this.draftId &&
          other.draftItemKey == this.draftItemKey &&
          other.mediaFileId == this.mediaFileId &&
          other.sortOrder == this.sortOrder);
}

class DraftAttachmentsCompanion extends UpdateCompanion<DraftAttachmentRow> {
  final Value<int> draftId;
  final Value<String> draftItemKey;
  final Value<int> mediaFileId;
  final Value<int> sortOrder;
  final Value<int> rowid;
  const DraftAttachmentsCompanion({
    this.draftId = const Value.absent(),
    this.draftItemKey = const Value.absent(),
    this.mediaFileId = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  DraftAttachmentsCompanion.insert({
    required int draftId,
    this.draftItemKey = const Value.absent(),
    required int mediaFileId,
    required int sortOrder,
    this.rowid = const Value.absent(),
  }) : draftId = Value(draftId),
       mediaFileId = Value(mediaFileId),
       sortOrder = Value(sortOrder);
  static Insertable<DraftAttachmentRow> custom({
    Expression<int>? draftId,
    Expression<String>? draftItemKey,
    Expression<int>? mediaFileId,
    Expression<int>? sortOrder,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (draftId != null) 'draft_id': draftId,
      if (draftItemKey != null) 'draft_item_key': draftItemKey,
      if (mediaFileId != null) 'media_file_id': mediaFileId,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (rowid != null) 'rowid': rowid,
    });
  }

  DraftAttachmentsCompanion copyWith({
    Value<int>? draftId,
    Value<String>? draftItemKey,
    Value<int>? mediaFileId,
    Value<int>? sortOrder,
    Value<int>? rowid,
  }) {
    return DraftAttachmentsCompanion(
      draftId: draftId ?? this.draftId,
      draftItemKey: draftItemKey ?? this.draftItemKey,
      mediaFileId: mediaFileId ?? this.mediaFileId,
      sortOrder: sortOrder ?? this.sortOrder,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (draftId.present) {
      map['draft_id'] = Variable<int>(draftId.value);
    }
    if (draftItemKey.present) {
      map['draft_item_key'] = Variable<String>(draftItemKey.value);
    }
    if (mediaFileId.present) {
      map['media_file_id'] = Variable<int>(mediaFileId.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('DraftAttachmentsCompanion(')
          ..write('draftId: $draftId, ')
          ..write('draftItemKey: $draftItemKey, ')
          ..write('mediaFileId: $mediaFileId, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $TemplateTagsTable extends TemplateTags
    with TableInfo<$TemplateTagsTable, TemplateTagRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TemplateTagsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _templateIdMeta = const VerificationMeta(
    'templateId',
  );
  @override
  late final GeneratedColumn<int> templateId = GeneratedColumn<int>(
    'template_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES transaction_templates (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _tagIdMeta = const VerificationMeta('tagId');
  @override
  late final GeneratedColumn<int> tagId = GeneratedColumn<int>(
    'tag_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES tags (id) ON DELETE RESTRICT',
    ),
  );
  @override
  List<GeneratedColumn> get $columns => [templateId, tagId];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'template_tags';
  @override
  VerificationContext validateIntegrity(
    Insertable<TemplateTagRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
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
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {templateId, tagId};
  @override
  TemplateTagRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TemplateTagRow(
      templateId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}template_id'],
      )!,
      tagId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}tag_id'],
      )!,
    );
  }

  @override
  $TemplateTagsTable createAlias(String alias) {
    return $TemplateTagsTable(attachedDatabase, alias);
  }
}

class TemplateTagRow extends DataClass implements Insertable<TemplateTagRow> {
  final int templateId;
  final int tagId;
  const TemplateTagRow({required this.templateId, required this.tagId});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['template_id'] = Variable<int>(templateId);
    map['tag_id'] = Variable<int>(tagId);
    return map;
  }

  TemplateTagsCompanion toCompanion(bool nullToAbsent) {
    return TemplateTagsCompanion(
      templateId: Value(templateId),
      tagId: Value(tagId),
    );
  }

  factory TemplateTagRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TemplateTagRow(
      templateId: serializer.fromJson<int>(json['templateId']),
      tagId: serializer.fromJson<int>(json['tagId']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'templateId': serializer.toJson<int>(templateId),
      'tagId': serializer.toJson<int>(tagId),
    };
  }

  TemplateTagRow copyWith({int? templateId, int? tagId}) => TemplateTagRow(
    templateId: templateId ?? this.templateId,
    tagId: tagId ?? this.tagId,
  );
  TemplateTagRow copyWithCompanion(TemplateTagsCompanion data) {
    return TemplateTagRow(
      templateId: data.templateId.present
          ? data.templateId.value
          : this.templateId,
      tagId: data.tagId.present ? data.tagId.value : this.tagId,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TemplateTagRow(')
          ..write('templateId: $templateId, ')
          ..write('tagId: $tagId')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(templateId, tagId);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TemplateTagRow &&
          other.templateId == this.templateId &&
          other.tagId == this.tagId);
}

class TemplateTagsCompanion extends UpdateCompanion<TemplateTagRow> {
  final Value<int> templateId;
  final Value<int> tagId;
  final Value<int> rowid;
  const TemplateTagsCompanion({
    this.templateId = const Value.absent(),
    this.tagId = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TemplateTagsCompanion.insert({
    required int templateId,
    required int tagId,
    this.rowid = const Value.absent(),
  }) : templateId = Value(templateId),
       tagId = Value(tagId);
  static Insertable<TemplateTagRow> custom({
    Expression<int>? templateId,
    Expression<int>? tagId,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (templateId != null) 'template_id': templateId,
      if (tagId != null) 'tag_id': tagId,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TemplateTagsCompanion copyWith({
    Value<int>? templateId,
    Value<int>? tagId,
    Value<int>? rowid,
  }) {
    return TemplateTagsCompanion(
      templateId: templateId ?? this.templateId,
      tagId: tagId ?? this.tagId,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (templateId.present) {
      map['template_id'] = Variable<int>(templateId.value);
    }
    if (tagId.present) {
      map['tag_id'] = Variable<int>(tagId.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TemplateTagsCompanion(')
          ..write('templateId: $templateId, ')
          ..write('tagId: $tagId, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ScheduledPlanRuleValuesTable extends ScheduledPlanRuleValues
    with TableInfo<$ScheduledPlanRuleValuesTable, ScheduledPlanRuleValueRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ScheduledPlanRuleValuesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _planIdMeta = const VerificationMeta('planId');
  @override
  late final GeneratedColumn<int> planId = GeneratedColumn<int>(
    'plan_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES scheduled_plans (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<int> value = GeneratedColumn<int>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [planId, kind, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'scheduled_plan_rule_values';
  @override
  VerificationContext validateIntegrity(
    Insertable<ScheduledPlanRuleValueRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('plan_id')) {
      context.handle(
        _planIdMeta,
        planId.isAcceptableOrUnknown(data['plan_id']!, _planIdMeta),
      );
    } else if (isInserting) {
      context.missing(_planIdMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
        _valueMeta,
        value.isAcceptableOrUnknown(data['value']!, _valueMeta),
      );
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {planId, kind, value};
  @override
  ScheduledPlanRuleValueRow map(
    Map<String, dynamic> data, {
    String? tablePrefix,
  }) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ScheduledPlanRuleValueRow(
      planId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}plan_id'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}value'],
      )!,
    );
  }

  @override
  $ScheduledPlanRuleValuesTable createAlias(String alias) {
    return $ScheduledPlanRuleValuesTable(attachedDatabase, alias);
  }
}

class ScheduledPlanRuleValueRow extends DataClass
    implements Insertable<ScheduledPlanRuleValueRow> {
  final int planId;
  final String kind;
  final int value;
  const ScheduledPlanRuleValueRow({
    required this.planId,
    required this.kind,
    required this.value,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['plan_id'] = Variable<int>(planId);
    map['kind'] = Variable<String>(kind);
    map['value'] = Variable<int>(value);
    return map;
  }

  ScheduledPlanRuleValuesCompanion toCompanion(bool nullToAbsent) {
    return ScheduledPlanRuleValuesCompanion(
      planId: Value(planId),
      kind: Value(kind),
      value: Value(value),
    );
  }

  factory ScheduledPlanRuleValueRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ScheduledPlanRuleValueRow(
      planId: serializer.fromJson<int>(json['planId']),
      kind: serializer.fromJson<String>(json['kind']),
      value: serializer.fromJson<int>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'planId': serializer.toJson<int>(planId),
      'kind': serializer.toJson<String>(kind),
      'value': serializer.toJson<int>(value),
    };
  }

  ScheduledPlanRuleValueRow copyWith({int? planId, String? kind, int? value}) =>
      ScheduledPlanRuleValueRow(
        planId: planId ?? this.planId,
        kind: kind ?? this.kind,
        value: value ?? this.value,
      );
  ScheduledPlanRuleValueRow copyWithCompanion(
    ScheduledPlanRuleValuesCompanion data,
  ) {
    return ScheduledPlanRuleValueRow(
      planId: data.planId.present ? data.planId.value : this.planId,
      kind: data.kind.present ? data.kind.value : this.kind,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ScheduledPlanRuleValueRow(')
          ..write('planId: $planId, ')
          ..write('kind: $kind, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(planId, kind, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ScheduledPlanRuleValueRow &&
          other.planId == this.planId &&
          other.kind == this.kind &&
          other.value == this.value);
}

class ScheduledPlanRuleValuesCompanion
    extends UpdateCompanion<ScheduledPlanRuleValueRow> {
  final Value<int> planId;
  final Value<String> kind;
  final Value<int> value;
  final Value<int> rowid;
  const ScheduledPlanRuleValuesCompanion({
    this.planId = const Value.absent(),
    this.kind = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ScheduledPlanRuleValuesCompanion.insert({
    required int planId,
    required String kind,
    required int value,
    this.rowid = const Value.absent(),
  }) : planId = Value(planId),
       kind = Value(kind),
       value = Value(value);
  static Insertable<ScheduledPlanRuleValueRow> custom({
    Expression<int>? planId,
    Expression<String>? kind,
    Expression<int>? value,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (planId != null) 'plan_id': planId,
      if (kind != null) 'kind': kind,
      if (value != null) 'value': value,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ScheduledPlanRuleValuesCompanion copyWith({
    Value<int>? planId,
    Value<String>? kind,
    Value<int>? value,
    Value<int>? rowid,
  }) {
    return ScheduledPlanRuleValuesCompanion(
      planId: planId ?? this.planId,
      kind: kind ?? this.kind,
      value: value ?? this.value,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (planId.present) {
      map['plan_id'] = Variable<int>(planId.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (value.present) {
      map['value'] = Variable<int>(value.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ScheduledPlanRuleValuesCompanion(')
          ..write('planId: $planId, ')
          ..write('kind: $kind, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ExchangeRatesTable extends ExchangeRates
    with TableInfo<$ExchangeRatesTable, ExchangeRateRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ExchangeRatesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _currencyMeta = const VerificationMeta(
    'currency',
  );
  @override
  late final GeneratedColumn<String> currency = GeneratedColumn<String>(
    'currency',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES currencies (code)',
    ),
  );
  static const VerificationMeta _rateScaledMeta = const VerificationMeta(
    'rateScaled',
  );
  @override
  late final GeneratedColumn<int> rateScaled = GeneratedColumn<int>(
    'rate_scaled',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _sourceMeta = const VerificationMeta('source');
  @override
  late final GeneratedColumn<String> source = GeneratedColumn<String>(
    'source',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _fetchedAtMsMeta = const VerificationMeta(
    'fetchedAtMs',
  );
  @override
  late final GeneratedColumn<int> fetchedAtMs = GeneratedColumn<int>(
    'fetched_at_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    currency,
    rateScaled,
    source,
    fetchedAtMs,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'exchange_rates';
  @override
  VerificationContext validateIntegrity(
    Insertable<ExchangeRateRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('currency')) {
      context.handle(
        _currencyMeta,
        currency.isAcceptableOrUnknown(data['currency']!, _currencyMeta),
      );
    } else if (isInserting) {
      context.missing(_currencyMeta);
    }
    if (data.containsKey('rate_scaled')) {
      context.handle(
        _rateScaledMeta,
        rateScaled.isAcceptableOrUnknown(data['rate_scaled']!, _rateScaledMeta),
      );
    }
    if (data.containsKey('source')) {
      context.handle(
        _sourceMeta,
        source.isAcceptableOrUnknown(data['source']!, _sourceMeta),
      );
    }
    if (data.containsKey('fetched_at_ms')) {
      context.handle(
        _fetchedAtMsMeta,
        fetchedAtMs.isAcceptableOrUnknown(
          data['fetched_at_ms']!,
          _fetchedAtMsMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {currency};
  @override
  ExchangeRateRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ExchangeRateRow(
      currency: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}currency'],
      )!,
      rateScaled: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}rate_scaled'],
      ),
      source: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source'],
      ),
      fetchedAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}fetched_at_ms'],
      ),
    );
  }

  @override
  $ExchangeRatesTable createAlias(String alias) {
    return $ExchangeRatesTable(attachedDatabase, alias);
  }
}

class ExchangeRateRow extends DataClass implements Insertable<ExchangeRateRow> {
  final String currency;

  /// `1 base unit = rateScaled / 1e8` units of this currency; null when the
  /// selected data source did not publish it.
  final int? rateScaled;

  /// Identifier of the data source that produced [rateScaled].
  final String? source;

  /// When [rateScaled] was saved, UTC milliseconds.
  final int? fetchedAtMs;
  const ExchangeRateRow({
    required this.currency,
    this.rateScaled,
    this.source,
    this.fetchedAtMs,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['currency'] = Variable<String>(currency);
    if (!nullToAbsent || rateScaled != null) {
      map['rate_scaled'] = Variable<int>(rateScaled);
    }
    if (!nullToAbsent || source != null) {
      map['source'] = Variable<String>(source);
    }
    if (!nullToAbsent || fetchedAtMs != null) {
      map['fetched_at_ms'] = Variable<int>(fetchedAtMs);
    }
    return map;
  }

  ExchangeRatesCompanion toCompanion(bool nullToAbsent) {
    return ExchangeRatesCompanion(
      currency: Value(currency),
      rateScaled: rateScaled == null && nullToAbsent
          ? const Value.absent()
          : Value(rateScaled),
      source: source == null && nullToAbsent
          ? const Value.absent()
          : Value(source),
      fetchedAtMs: fetchedAtMs == null && nullToAbsent
          ? const Value.absent()
          : Value(fetchedAtMs),
    );
  }

  factory ExchangeRateRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ExchangeRateRow(
      currency: serializer.fromJson<String>(json['currency']),
      rateScaled: serializer.fromJson<int?>(json['rateScaled']),
      source: serializer.fromJson<String?>(json['source']),
      fetchedAtMs: serializer.fromJson<int?>(json['fetchedAtMs']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'currency': serializer.toJson<String>(currency),
      'rateScaled': serializer.toJson<int?>(rateScaled),
      'source': serializer.toJson<String?>(source),
      'fetchedAtMs': serializer.toJson<int?>(fetchedAtMs),
    };
  }

  ExchangeRateRow copyWith({
    String? currency,
    Value<int?> rateScaled = const Value.absent(),
    Value<String?> source = const Value.absent(),
    Value<int?> fetchedAtMs = const Value.absent(),
  }) => ExchangeRateRow(
    currency: currency ?? this.currency,
    rateScaled: rateScaled.present ? rateScaled.value : this.rateScaled,
    source: source.present ? source.value : this.source,
    fetchedAtMs: fetchedAtMs.present ? fetchedAtMs.value : this.fetchedAtMs,
  );
  ExchangeRateRow copyWithCompanion(ExchangeRatesCompanion data) {
    return ExchangeRateRow(
      currency: data.currency.present ? data.currency.value : this.currency,
      rateScaled: data.rateScaled.present
          ? data.rateScaled.value
          : this.rateScaled,
      source: data.source.present ? data.source.value : this.source,
      fetchedAtMs: data.fetchedAtMs.present
          ? data.fetchedAtMs.value
          : this.fetchedAtMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ExchangeRateRow(')
          ..write('currency: $currency, ')
          ..write('rateScaled: $rateScaled, ')
          ..write('source: $source, ')
          ..write('fetchedAtMs: $fetchedAtMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(currency, rateScaled, source, fetchedAtMs);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ExchangeRateRow &&
          other.currency == this.currency &&
          other.rateScaled == this.rateScaled &&
          other.source == this.source &&
          other.fetchedAtMs == this.fetchedAtMs);
}

class ExchangeRatesCompanion extends UpdateCompanion<ExchangeRateRow> {
  final Value<String> currency;
  final Value<int?> rateScaled;
  final Value<String?> source;
  final Value<int?> fetchedAtMs;
  final Value<int> rowid;
  const ExchangeRatesCompanion({
    this.currency = const Value.absent(),
    this.rateScaled = const Value.absent(),
    this.source = const Value.absent(),
    this.fetchedAtMs = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ExchangeRatesCompanion.insert({
    required String currency,
    this.rateScaled = const Value.absent(),
    this.source = const Value.absent(),
    this.fetchedAtMs = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : currency = Value(currency);
  static Insertable<ExchangeRateRow> custom({
    Expression<String>? currency,
    Expression<int>? rateScaled,
    Expression<String>? source,
    Expression<int>? fetchedAtMs,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (currency != null) 'currency': currency,
      if (rateScaled != null) 'rate_scaled': rateScaled,
      if (source != null) 'source': source,
      if (fetchedAtMs != null) 'fetched_at_ms': fetchedAtMs,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ExchangeRatesCompanion copyWith({
    Value<String>? currency,
    Value<int?>? rateScaled,
    Value<String?>? source,
    Value<int?>? fetchedAtMs,
    Value<int>? rowid,
  }) {
    return ExchangeRatesCompanion(
      currency: currency ?? this.currency,
      rateScaled: rateScaled ?? this.rateScaled,
      source: source ?? this.source,
      fetchedAtMs: fetchedAtMs ?? this.fetchedAtMs,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (currency.present) {
      map['currency'] = Variable<String>(currency.value);
    }
    if (rateScaled.present) {
      map['rate_scaled'] = Variable<int>(rateScaled.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(source.value);
    }
    if (fetchedAtMs.present) {
      map['fetched_at_ms'] = Variable<int>(fetchedAtMs.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ExchangeRatesCompanion(')
          ..write('currency: $currency, ')
          ..write('rateScaled: $rateScaled, ')
          ..write('source: $source, ')
          ..write('fetchedAtMs: $fetchedAtMs, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ExchangeRateOverridesTable extends ExchangeRateOverrides
    with TableInfo<$ExchangeRateOverridesTable, ExchangeRateOverrideRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ExchangeRateOverridesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _currencyMeta = const VerificationMeta(
    'currency',
  );
  @override
  late final GeneratedColumn<String> currency = GeneratedColumn<String>(
    'currency',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES currencies (code)',
    ),
  );
  static const VerificationMeta _deletedAtMsMeta = const VerificationMeta(
    'deletedAtMs',
  );
  @override
  late final GeneratedColumn<int> deletedAtMs = GeneratedColumn<int>(
    'deleted_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _rateScaledMeta = const VerificationMeta(
    'rateScaled',
  );
  @override
  late final GeneratedColumn<int> rateScaled = GeneratedColumn<int>(
    'rate_scaled',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMsMeta = const VerificationMeta(
    'createdAtMs',
  );
  @override
  late final GeneratedColumn<int> createdAtMs = GeneratedColumn<int>(
    'created_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMsMeta = const VerificationMeta(
    'updatedAtMs',
  );
  @override
  late final GeneratedColumn<int> updatedAtMs = GeneratedColumn<int>(
    'updated_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    currency,
    deletedAtMs,
    rateScaled,
    createdAtMs,
    updatedAtMs,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'exchange_rate_overrides';
  @override
  VerificationContext validateIntegrity(
    Insertable<ExchangeRateOverrideRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('currency')) {
      context.handle(
        _currencyMeta,
        currency.isAcceptableOrUnknown(data['currency']!, _currencyMeta),
      );
    } else if (isInserting) {
      context.missing(_currencyMeta);
    }
    if (data.containsKey('deleted_at_ms')) {
      context.handle(
        _deletedAtMsMeta,
        deletedAtMs.isAcceptableOrUnknown(
          data['deleted_at_ms']!,
          _deletedAtMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_deletedAtMsMeta);
    }
    if (data.containsKey('rate_scaled')) {
      context.handle(
        _rateScaledMeta,
        rateScaled.isAcceptableOrUnknown(data['rate_scaled']!, _rateScaledMeta),
      );
    } else if (isInserting) {
      context.missing(_rateScaledMeta);
    }
    if (data.containsKey('created_at_ms')) {
      context.handle(
        _createdAtMsMeta,
        createdAtMs.isAcceptableOrUnknown(
          data['created_at_ms']!,
          _createdAtMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_createdAtMsMeta);
    }
    if (data.containsKey('updated_at_ms')) {
      context.handle(
        _updatedAtMsMeta,
        updatedAtMs.isAcceptableOrUnknown(
          data['updated_at_ms']!,
          _updatedAtMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {currency, deletedAtMs};
  @override
  ExchangeRateOverrideRow map(
    Map<String, dynamic> data, {
    String? tablePrefix,
  }) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ExchangeRateOverrideRow(
      currency: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}currency'],
      )!,
      deletedAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at_ms'],
      )!,
      rateScaled: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}rate_scaled'],
      )!,
      createdAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at_ms'],
      )!,
      updatedAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at_ms'],
      )!,
    );
  }

  @override
  $ExchangeRateOverridesTable createAlias(String alias) {
    return $ExchangeRateOverridesTable(attachedDatabase, alias);
  }
}

class ExchangeRateOverrideRow extends DataClass
    implements Insertable<ExchangeRateOverrideRow> {
  final String currency;

  /// Zero for the current version, the stop time in milliseconds otherwise.
  final int deletedAtMs;
  final int rateScaled;
  final int createdAtMs;
  final int updatedAtMs;
  const ExchangeRateOverrideRow({
    required this.currency,
    required this.deletedAtMs,
    required this.rateScaled,
    required this.createdAtMs,
    required this.updatedAtMs,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['currency'] = Variable<String>(currency);
    map['deleted_at_ms'] = Variable<int>(deletedAtMs);
    map['rate_scaled'] = Variable<int>(rateScaled);
    map['created_at_ms'] = Variable<int>(createdAtMs);
    map['updated_at_ms'] = Variable<int>(updatedAtMs);
    return map;
  }

  ExchangeRateOverridesCompanion toCompanion(bool nullToAbsent) {
    return ExchangeRateOverridesCompanion(
      currency: Value(currency),
      deletedAtMs: Value(deletedAtMs),
      rateScaled: Value(rateScaled),
      createdAtMs: Value(createdAtMs),
      updatedAtMs: Value(updatedAtMs),
    );
  }

  factory ExchangeRateOverrideRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ExchangeRateOverrideRow(
      currency: serializer.fromJson<String>(json['currency']),
      deletedAtMs: serializer.fromJson<int>(json['deletedAtMs']),
      rateScaled: serializer.fromJson<int>(json['rateScaled']),
      createdAtMs: serializer.fromJson<int>(json['createdAtMs']),
      updatedAtMs: serializer.fromJson<int>(json['updatedAtMs']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'currency': serializer.toJson<String>(currency),
      'deletedAtMs': serializer.toJson<int>(deletedAtMs),
      'rateScaled': serializer.toJson<int>(rateScaled),
      'createdAtMs': serializer.toJson<int>(createdAtMs),
      'updatedAtMs': serializer.toJson<int>(updatedAtMs),
    };
  }

  ExchangeRateOverrideRow copyWith({
    String? currency,
    int? deletedAtMs,
    int? rateScaled,
    int? createdAtMs,
    int? updatedAtMs,
  }) => ExchangeRateOverrideRow(
    currency: currency ?? this.currency,
    deletedAtMs: deletedAtMs ?? this.deletedAtMs,
    rateScaled: rateScaled ?? this.rateScaled,
    createdAtMs: createdAtMs ?? this.createdAtMs,
    updatedAtMs: updatedAtMs ?? this.updatedAtMs,
  );
  ExchangeRateOverrideRow copyWithCompanion(
    ExchangeRateOverridesCompanion data,
  ) {
    return ExchangeRateOverrideRow(
      currency: data.currency.present ? data.currency.value : this.currency,
      deletedAtMs: data.deletedAtMs.present
          ? data.deletedAtMs.value
          : this.deletedAtMs,
      rateScaled: data.rateScaled.present
          ? data.rateScaled.value
          : this.rateScaled,
      createdAtMs: data.createdAtMs.present
          ? data.createdAtMs.value
          : this.createdAtMs,
      updatedAtMs: data.updatedAtMs.present
          ? data.updatedAtMs.value
          : this.updatedAtMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ExchangeRateOverrideRow(')
          ..write('currency: $currency, ')
          ..write('deletedAtMs: $deletedAtMs, ')
          ..write('rateScaled: $rateScaled, ')
          ..write('createdAtMs: $createdAtMs, ')
          ..write('updatedAtMs: $updatedAtMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(currency, deletedAtMs, rateScaled, createdAtMs, updatedAtMs);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ExchangeRateOverrideRow &&
          other.currency == this.currency &&
          other.deletedAtMs == this.deletedAtMs &&
          other.rateScaled == this.rateScaled &&
          other.createdAtMs == this.createdAtMs &&
          other.updatedAtMs == this.updatedAtMs);
}

class ExchangeRateOverridesCompanion
    extends UpdateCompanion<ExchangeRateOverrideRow> {
  final Value<String> currency;
  final Value<int> deletedAtMs;
  final Value<int> rateScaled;
  final Value<int> createdAtMs;
  final Value<int> updatedAtMs;
  final Value<int> rowid;
  const ExchangeRateOverridesCompanion({
    this.currency = const Value.absent(),
    this.deletedAtMs = const Value.absent(),
    this.rateScaled = const Value.absent(),
    this.createdAtMs = const Value.absent(),
    this.updatedAtMs = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ExchangeRateOverridesCompanion.insert({
    required String currency,
    required int deletedAtMs,
    required int rateScaled,
    required int createdAtMs,
    required int updatedAtMs,
    this.rowid = const Value.absent(),
  }) : currency = Value(currency),
       deletedAtMs = Value(deletedAtMs),
       rateScaled = Value(rateScaled),
       createdAtMs = Value(createdAtMs),
       updatedAtMs = Value(updatedAtMs);
  static Insertable<ExchangeRateOverrideRow> custom({
    Expression<String>? currency,
    Expression<int>? deletedAtMs,
    Expression<int>? rateScaled,
    Expression<int>? createdAtMs,
    Expression<int>? updatedAtMs,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (currency != null) 'currency': currency,
      if (deletedAtMs != null) 'deleted_at_ms': deletedAtMs,
      if (rateScaled != null) 'rate_scaled': rateScaled,
      if (createdAtMs != null) 'created_at_ms': createdAtMs,
      if (updatedAtMs != null) 'updated_at_ms': updatedAtMs,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ExchangeRateOverridesCompanion copyWith({
    Value<String>? currency,
    Value<int>? deletedAtMs,
    Value<int>? rateScaled,
    Value<int>? createdAtMs,
    Value<int>? updatedAtMs,
    Value<int>? rowid,
  }) {
    return ExchangeRateOverridesCompanion(
      currency: currency ?? this.currency,
      deletedAtMs: deletedAtMs ?? this.deletedAtMs,
      rateScaled: rateScaled ?? this.rateScaled,
      createdAtMs: createdAtMs ?? this.createdAtMs,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (currency.present) {
      map['currency'] = Variable<String>(currency.value);
    }
    if (deletedAtMs.present) {
      map['deleted_at_ms'] = Variable<int>(deletedAtMs.value);
    }
    if (rateScaled.present) {
      map['rate_scaled'] = Variable<int>(rateScaled.value);
    }
    if (createdAtMs.present) {
      map['created_at_ms'] = Variable<int>(createdAtMs.value);
    }
    if (updatedAtMs.present) {
      map['updated_at_ms'] = Variable<int>(updatedAtMs.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ExchangeRateOverridesCompanion(')
          ..write('currency: $currency, ')
          ..write('deletedAtMs: $deletedAtMs, ')
          ..write('rateScaled: $rateScaled, ')
          ..write('createdAtMs: $createdAtMs, ')
          ..write('updatedAtMs: $updatedAtMs, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $CurrenciesTable currencies = $CurrenciesTable(this);
  late final $AccountTypesTable accountTypes = $AccountTypesTable(this);
  late final $MediaFilesTable mediaFiles = $MediaFilesTable(this);
  late final $CustomIconsTable customIcons = $CustomIconsTable(this);
  late final $AccountGroupsTable accountGroups = $AccountGroupsTable(this);
  late final $AccountsTable accounts = $AccountsTable(this);
  late final $CategoriesTable categories = $CategoriesTable(this);
  late final $TransactionTemplatesTable transactionTemplates =
      $TransactionTemplatesTable(this);
  late final $ScheduledPlansTable scheduledPlans = $ScheduledPlansTable(this);
  late final $ScheduledOccurrencesTable scheduledOccurrences =
      $ScheduledOccurrencesTable(this);
  late final $TransactionsTable transactions = $TransactionsTable(this);
  late final $TagGroupsTable tagGroups = $TagGroupsTable(this);
  late final $TagsTable tags = $TagsTable(this);
  late final $TransactionTagsTable transactionTags = $TransactionTagsTable(
    this,
  );
  late final $AccountReconciliationsTable accountReconciliations =
      $AccountReconciliationsTable(this);
  late final $AppSettingsTable appSettings = $AppSettingsTable(this);
  late final $TransactionAttachmentsTable transactionAttachments =
      $TransactionAttachmentsTable(this);
  late final $TransactionDraftsTable transactionDrafts =
      $TransactionDraftsTable(this);
  late final $DraftAttachmentsTable draftAttachments = $DraftAttachmentsTable(
    this,
  );
  late final $TemplateTagsTable templateTags = $TemplateTagsTable(this);
  late final $ScheduledPlanRuleValuesTable scheduledPlanRuleValues =
      $ScheduledPlanRuleValuesTable(this);
  late final $ExchangeRatesTable exchangeRates = $ExchangeRatesTable(this);
  late final $ExchangeRateOverridesTable exchangeRateOverrides =
      $ExchangeRateOverridesTable(this);
  late final Index accountGroupsSort = Index(
    'account_groups_sort',
    'CREATE INDEX account_groups_sort ON account_groups (sort_order, id)',
  );
  late final Index accountsGroupSort = Index(
    'accounts_group_sort',
    'CREATE INDEX accounts_group_sort ON accounts (group_id, sort_order, id)',
  );
  late final Index accountsTypeSort = Index(
    'accounts_type_sort',
    'CREATE INDEX accounts_type_sort ON accounts (type_code, sort_order, id)',
  );
  late final Index categoriesParentSort = Index(
    'categories_parent_sort',
    'CREATE INDEX categories_parent_sort ON categories (parent_id, sort_order, id)',
  );
  late final Index categoriesKindParent = Index(
    'categories_kind_parent',
    'CREATE INDEX categories_kind_parent ON categories (kind, parent_id, sort_order)',
  );
  late final Index categoriesRootNameKey = Index(
    'categories_root_name_key',
    'CREATE UNIQUE INDEX categories_root_name_key ON categories (kind, name_key) WHERE parent_id IS NULL',
  );
  late final Index categoriesChildNameKey = Index(
    'categories_child_name_key',
    'CREATE UNIQUE INDEX categories_child_name_key ON categories (kind, parent_id, name_key) WHERE parent_id IS NOT NULL',
  );
  late final Index transactionsTimeId = Index(
    'transactions_time_id',
    'CREATE INDEX transactions_time_id ON transactions (occurred_at_ms DESC, id DESC)',
  );
  late final Index transactionsLocalDate = Index(
    'transactions_local_date',
    'CREATE INDEX transactions_local_date ON transactions (local_date)',
  );
  late final Index transactionsSourceTime = Index(
    'transactions_source_time',
    'CREATE INDEX transactions_source_time ON transactions (source_account_id, occurred_at_ms, id)',
  );
  late final Index transactionsDestinationTime = Index(
    'transactions_destination_time',
    'CREATE INDEX transactions_destination_time ON transactions (destination_account_id, occurred_at_ms, id) WHERE destination_account_id IS NOT NULL',
  );
  late final Index transactionsCategoryTime = Index(
    'transactions_category_time',
    'CREATE INDEX transactions_category_time ON transactions (category_id, occurred_at_ms, id)',
  );
  late final Index transactionsLocalDateKind = Index(
    'transactions_local_date_kind',
    'CREATE INDEX transactions_local_date_kind ON transactions (local_date, kind)',
  );
  late final Index transactionsSourceLocalDate = Index(
    'transactions_source_local_date',
    'CREATE INDEX transactions_source_local_date ON transactions (source_account_id, local_date)',
  );
  late final Index transactionsDestinationLocalDate = Index(
    'transactions_destination_local_date',
    'CREATE INDEX transactions_destination_local_date ON transactions (destination_account_id, local_date) WHERE destination_account_id IS NOT NULL',
  );
  late final Index transactionsScheduleOccurrence = Index(
    'transactions_schedule_occurrence',
    'CREATE UNIQUE INDEX transactions_schedule_occurrence ON transactions (schedule_occurrence_id) WHERE schedule_occurrence_id IS NOT NULL',
  );
  late final Index tagGroupsSort = Index(
    'tag_groups_sort',
    'CREATE INDEX tag_groups_sort ON tag_groups (sort_order, id)',
  );
  late final Index tagGroupsNameKey = Index(
    'tag_groups_name_key',
    'CREATE UNIQUE INDEX tag_groups_name_key ON tag_groups (name_key)',
  );
  late final Index tagsGroupSort = Index(
    'tags_group_sort',
    'CREATE INDEX tags_group_sort ON tags (group_id, sort_order, id)',
  );
  late final Index tagsNameKey = Index(
    'tags_name_key',
    'CREATE UNIQUE INDEX tags_name_key ON tags (name_key)',
  );
  late final Index transactionTagsTagTransaction = Index(
    'transaction_tags_tag_transaction',
    'CREATE INDEX transaction_tags_tag_transaction ON transaction_tags (tag_id, transaction_id)',
  );
  late final Index mediaFilesRelativePath = Index(
    'media_files_relative_path',
    'CREATE UNIQUE INDEX media_files_relative_path ON media_files (relative_path)',
  );
  late final Index transactionAttachmentsMedia = Index(
    'transaction_attachments_media',
    'CREATE INDEX transaction_attachments_media ON transaction_attachments (media_file_id)',
  );
  late final Index transactionDraftsSlotKey = Index(
    'transaction_drafts_slot_key',
    'CREATE UNIQUE INDEX transaction_drafts_slot_key ON transaction_drafts (slot_key)',
  );
  late final Index draftAttachmentsMedia = Index(
    'draft_attachments_media',
    'CREATE INDEX draft_attachments_media ON draft_attachments (media_file_id)',
  );
  late final Index transactionTemplatesSort = Index(
    'transaction_templates_sort',
    'CREATE INDEX transaction_templates_sort ON transaction_templates (sort_order, id)',
  );
  late final Index transactionTemplatesSource = Index(
    'transaction_templates_source',
    'CREATE INDEX transaction_templates_source ON transaction_templates (source_account_id)',
  );
  late final Index transactionTemplatesDestination = Index(
    'transaction_templates_destination',
    'CREATE INDEX transaction_templates_destination ON transaction_templates (destination_account_id) WHERE destination_account_id IS NOT NULL',
  );
  late final Index transactionTemplatesCategory = Index(
    'transaction_templates_category',
    'CREATE INDEX transaction_templates_category ON transaction_templates (category_id)',
  );
  late final Index templateTagsTagTemplate = Index(
    'template_tags_tag_template',
    'CREATE INDEX template_tags_tag_template ON template_tags (tag_id, template_id)',
  );
  late final Index scheduledPlansTemplate = Index(
    'scheduled_plans_template',
    'CREATE INDEX scheduled_plans_template ON scheduled_plans (template_id)',
  );
  late final Index scheduledPlansScan = Index(
    'scheduled_plans_scan',
    'CREATE INDEX scheduled_plans_scan ON scheduled_plans (deleted_at_ms, next_scan_from_ms)',
  );
  late final Index scheduledOccurrencesNominalDay = Index(
    'scheduled_occurrences_nominal_day',
    'CREATE UNIQUE INDEX scheduled_occurrences_nominal_day ON scheduled_occurrences (plan_id, scheduled_local_date)',
  );
  late final Index scheduledOccurrencesStatusTime = Index(
    'scheduled_occurrences_status_time',
    'CREATE INDEX scheduled_occurrences_status_time ON scheduled_occurrences (status, actual_occurred_at_ms)',
  );
  late final Index scheduledOccurrencesActualDate = Index(
    'scheduled_occurrences_actual_date',
    'CREATE INDEX scheduled_occurrences_actual_date ON scheduled_occurrences (actual_local_date)',
  );
  late final Index scheduledOccurrencesNominal = Index(
    'scheduled_occurrences_nominal',
    'CREATE INDEX scheduled_occurrences_nominal ON scheduled_occurrences (scheduled_local_date)',
  );
  late final Index exchangeRateOverridesCurrent = Index(
    'exchange_rate_overrides_current',
    'CREATE UNIQUE INDEX exchange_rate_overrides_current ON exchange_rate_overrides (currency) WHERE deleted_at_ms = 0',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    currencies,
    accountTypes,
    mediaFiles,
    customIcons,
    accountGroups,
    accounts,
    categories,
    transactionTemplates,
    scheduledPlans,
    scheduledOccurrences,
    transactions,
    tagGroups,
    tags,
    transactionTags,
    accountReconciliations,
    appSettings,
    transactionAttachments,
    transactionDrafts,
    draftAttachments,
    templateTags,
    scheduledPlanRuleValues,
    exchangeRates,
    exchangeRateOverrides,
    accountGroupsSort,
    accountsGroupSort,
    accountsTypeSort,
    categoriesParentSort,
    categoriesKindParent,
    categoriesRootNameKey,
    categoriesChildNameKey,
    transactionsTimeId,
    transactionsLocalDate,
    transactionsSourceTime,
    transactionsDestinationTime,
    transactionsCategoryTime,
    transactionsLocalDateKind,
    transactionsSourceLocalDate,
    transactionsDestinationLocalDate,
    transactionsScheduleOccurrence,
    tagGroupsSort,
    tagGroupsNameKey,
    tagsGroupSort,
    tagsNameKey,
    transactionTagsTagTransaction,
    mediaFilesRelativePath,
    transactionAttachmentsMedia,
    transactionDraftsSlotKey,
    draftAttachmentsMedia,
    transactionTemplatesSort,
    transactionTemplatesSource,
    transactionTemplatesDestination,
    transactionTemplatesCategory,
    templateTagsTagTemplate,
    scheduledPlansTemplate,
    scheduledPlansScan,
    scheduledOccurrencesNominalDay,
    scheduledOccurrencesStatusTime,
    scheduledOccurrencesActualDate,
    scheduledOccurrencesNominal,
    exchangeRateOverridesCurrent,
  ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules([
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'transactions',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('transaction_tags', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'accounts',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('account_reconciliations', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'transactions',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('transaction_attachments', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'transaction_drafts',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('draft_attachments', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'transaction_templates',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('template_tags', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'scheduled_plans',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [
        TableUpdate('scheduled_plan_rule_values', kind: UpdateKind.delete),
      ],
    ),
  ]);
}

typedef $$CurrenciesTableCreateCompanionBuilder = CurrenciesCompanion Function({
  required String code,
  required int minorDigits,
  Value<int> rowid,
});
typedef $$CurrenciesTableUpdateCompanionBuilder = CurrenciesCompanion Function({
  Value<String> code,
  Value<int> minorDigits,
  Value<int> rowid,
});

final class $$CurrenciesTableReferences
    extends BaseReferences<_$AppDatabase, $CurrenciesTable, CurrencyRow> {
  $$CurrenciesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$AccountsTable, List<AccountRow>>
  _accountsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.accounts,
    aliasName: 'currencies__code__accounts__currency_code',
  );

  $$AccountsTableProcessedTableManager get accountsRefs {
    final manager = $$AccountsTableTableManager($_db, $_db.accounts).filter(
      (f) => f.currencyCode.code.sqlEquals($_itemColumn<String>('code')!),
    );

    final cache = $_typedResult.readTableOrNull(_accountsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$TransactionsTable, List<TransactionRow>>
  _sourceTransactionsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.transactions,
    aliasName: 'currencies__code__transactions__currency_code',
  );

  $$TransactionsTableProcessedTableManager get sourceTransactions {
    final manager = $$TransactionsTableTableManager($_db, $_db.transactions)
        .filter(
          (f) => f.currencyCode.code.sqlEquals($_itemColumn<String>('code')!),
        );

    final cache = $_typedResult.readTableOrNull(_sourceTransactionsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$TransactionsTable, List<TransactionRow>>
  _destinationTransactionsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.transactions,
        aliasName: 'currencies__code__transactions__destination_currency_code',
      );

  $$TransactionsTableProcessedTableManager get destinationTransactions {
    final manager = $$TransactionsTableTableManager($_db, $_db.transactions)
        .filter(
          (f) => f.destinationCurrencyCode.code.sqlEquals(
            $_itemColumn<String>('code')!,
          ),
        );

    final cache = $_typedResult.readTableOrNull(
      _destinationTransactionsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$ExchangeRatesTable, List<ExchangeRateRow>>
  _exchangeRatesRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.exchangeRates,
    aliasName: 'currencies__code__exchange_rates__currency',
  );

  $$ExchangeRatesTableProcessedTableManager get exchangeRatesRefs {
    final manager = $$ExchangeRatesTableTableManager(
      $_db,
      $_db.exchangeRates,
    ).filter((f) => f.currency.code.sqlEquals($_itemColumn<String>('code')!));

    final cache = $_typedResult.readTableOrNull(_exchangeRatesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<
    $ExchangeRateOverridesTable,
    List<ExchangeRateOverrideRow>
  >
  _exchangeRateOverridesRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.exchangeRateOverrides,
        aliasName: 'currencies__code__exchange_rate_overrides__currency',
      );

  $$ExchangeRateOverridesTableProcessedTableManager
  get exchangeRateOverridesRefs {
    final manager = $$ExchangeRateOverridesTableTableManager(
      $_db,
      $_db.exchangeRateOverrides,
    ).filter((f) => f.currency.code.sqlEquals($_itemColumn<String>('code')!));

    final cache = $_typedResult.readTableOrNull(
      _exchangeRateOverridesRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$CurrenciesTableFilterComposer
    extends Composer<_$AppDatabase, $CurrenciesTable> {
  $$CurrenciesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get code => $composableBuilder(
    column: $table.code,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get minorDigits => $composableBuilder(
    column: $table.minorDigits,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> accountsRefs(
    Expression<bool> Function($$AccountsTableFilterComposer f) f,
  ) {
    final $$AccountsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.code,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.currencyCode,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableFilterComposer(
            $db: $db,
            $table: $db.accounts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> sourceTransactions(
    Expression<bool> Function($$TransactionsTableFilterComposer f) f,
  ) {
    final $$TransactionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.code,
      referencedTable: $db.transactions,
      getReferencedColumn: (t) => t.currencyCode,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TransactionsTableFilterComposer(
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

  Expression<bool> destinationTransactions(
    Expression<bool> Function($$TransactionsTableFilterComposer f) f,
  ) {
    final $$TransactionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.code,
      referencedTable: $db.transactions,
      getReferencedColumn: (t) => t.destinationCurrencyCode,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TransactionsTableFilterComposer(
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

  Expression<bool> exchangeRatesRefs(
    Expression<bool> Function($$ExchangeRatesTableFilterComposer f) f,
  ) {
    final $$ExchangeRatesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.code,
      referencedTable: $db.exchangeRates,
      getReferencedColumn: (t) => t.currency,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ExchangeRatesTableFilterComposer(
            $db: $db,
            $table: $db.exchangeRates,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> exchangeRateOverridesRefs(
    Expression<bool> Function($$ExchangeRateOverridesTableFilterComposer f) f,
  ) {
    final $$ExchangeRateOverridesTableFilterComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.code,
          referencedTable: $db.exchangeRateOverrides,
          getReferencedColumn: (t) => t.currency,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$ExchangeRateOverridesTableFilterComposer(
                $db: $db,
                $table: $db.exchangeRateOverrides,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }
}

class $$CurrenciesTableOrderingComposer
    extends Composer<_$AppDatabase, $CurrenciesTable> {
  $$CurrenciesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get code => $composableBuilder(
    column: $table.code,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get minorDigits => $composableBuilder(
    column: $table.minorDigits,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$CurrenciesTableAnnotationComposer
    extends Composer<_$AppDatabase, $CurrenciesTable> {
  $$CurrenciesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get code =>
      $composableBuilder(column: $table.code, builder: (column) => column);

  GeneratedColumn<int> get minorDigits => $composableBuilder(
    column: $table.minorDigits,
    builder: (column) => column,
  );

  Expression<T> accountsRefs<T extends Object>(
    Expression<T> Function($$AccountsTableAnnotationComposer a) f,
  ) {
    final $$AccountsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.code,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.currencyCode,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableAnnotationComposer(
            $db: $db,
            $table: $db.accounts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> sourceTransactions<T extends Object>(
    Expression<T> Function($$TransactionsTableAnnotationComposer a) f,
  ) {
    final $$TransactionsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.code,
      referencedTable: $db.transactions,
      getReferencedColumn: (t) => t.currencyCode,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TransactionsTableAnnotationComposer(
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

  Expression<T> destinationTransactions<T extends Object>(
    Expression<T> Function($$TransactionsTableAnnotationComposer a) f,
  ) {
    final $$TransactionsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.code,
      referencedTable: $db.transactions,
      getReferencedColumn: (t) => t.destinationCurrencyCode,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TransactionsTableAnnotationComposer(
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

  Expression<T> exchangeRatesRefs<T extends Object>(
    Expression<T> Function($$ExchangeRatesTableAnnotationComposer a) f,
  ) {
    final $$ExchangeRatesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.code,
      referencedTable: $db.exchangeRates,
      getReferencedColumn: (t) => t.currency,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ExchangeRatesTableAnnotationComposer(
            $db: $db,
            $table: $db.exchangeRates,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> exchangeRateOverridesRefs<T extends Object>(
    Expression<T> Function($$ExchangeRateOverridesTableAnnotationComposer a) f,
  ) {
    final $$ExchangeRateOverridesTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.code,
          referencedTable: $db.exchangeRateOverrides,
          getReferencedColumn: (t) => t.currency,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$ExchangeRateOverridesTableAnnotationComposer(
                $db: $db,
                $table: $db.exchangeRateOverrides,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }
}

class $$CurrenciesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $CurrenciesTable,
          CurrencyRow,
          $$CurrenciesTableFilterComposer,
          $$CurrenciesTableOrderingComposer,
          $$CurrenciesTableAnnotationComposer,
          $$CurrenciesTableCreateCompanionBuilder,
          $$CurrenciesTableUpdateCompanionBuilder,
          (CurrencyRow, $$CurrenciesTableReferences),
          CurrencyRow,
          PrefetchHooks Function({
            bool accountsRefs,
            bool sourceTransactions,
            bool destinationTransactions,
            bool exchangeRatesRefs,
            bool exchangeRateOverridesRefs,
          })
        > {
  $$CurrenciesTableTableManager(_$AppDatabase db, $CurrenciesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CurrenciesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CurrenciesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CurrenciesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> code = const Value.absent(),
                Value<int> minorDigits = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CurrenciesCompanion(
                code: code,
                minorDigits: minorDigits,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String code,
                required int minorDigits,
                Value<int> rowid = const Value.absent(),
              }) => CurrenciesCompanion.insert(
                code: code,
                minorDigits: minorDigits,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CurrenciesTable, CurrencyRow>(table),
                  $$CurrenciesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                accountsRefs = false,
                sourceTransactions = false,
                destinationTransactions = false,
                exchangeRatesRefs = false,
                exchangeRateOverridesRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (accountsRefs) db.accounts,
                    if (sourceTransactions) db.transactions,
                    if (destinationTransactions) db.transactions,
                    if (exchangeRatesRefs) db.exchangeRates,
                    if (exchangeRateOverridesRefs) db.exchangeRateOverrides,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (accountsRefs)
                        await $_getPrefetchedDataByColumns<
                          CurrencyRow,
                          $CurrenciesTable,
                          AccountRow,
                          $AccountsTable
                        >(
                          currentTable: table,
                          referencedTable: $$CurrenciesTableReferences
                              ._accountsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$CurrenciesTableReferences(
                                db,
                                table,
                                p0,
                              ).accountsRefs,
                          currentColumn: 'code',
                          referencedColumn: 'currency_code',
                          typedResults: items,
                        ),
                      if (sourceTransactions)
                        await $_getPrefetchedDataByColumns<
                          CurrencyRow,
                          $CurrenciesTable,
                          TransactionRow,
                          $TransactionsTable
                        >(
                          currentTable: table,
                          referencedTable: $$CurrenciesTableReferences
                              ._sourceTransactionsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$CurrenciesTableReferences(
                                db,
                                table,
                                p0,
                              ).sourceTransactions,
                          currentColumn: 'code',
                          referencedColumn: 'currency_code',
                          typedResults: items,
                        ),
                      if (destinationTransactions)
                        await $_getPrefetchedDataByColumns<
                          CurrencyRow,
                          $CurrenciesTable,
                          TransactionRow,
                          $TransactionsTable
                        >(
                          currentTable: table,
                          referencedTable: $$CurrenciesTableReferences
                              ._destinationTransactionsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$CurrenciesTableReferences(
                                db,
                                table,
                                p0,
                              ).destinationTransactions,
                          currentColumn: 'code',
                          referencedColumn: 'destination_currency_code',
                          typedResults: items,
                        ),
                      if (exchangeRatesRefs)
                        await $_getPrefetchedDataByColumns<
                          CurrencyRow,
                          $CurrenciesTable,
                          ExchangeRateRow,
                          $ExchangeRatesTable
                        >(
                          currentTable: table,
                          referencedTable: $$CurrenciesTableReferences
                              ._exchangeRatesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$CurrenciesTableReferences(
                                db,
                                table,
                                p0,
                              ).exchangeRatesRefs,
                          currentColumn: 'code',
                          referencedColumn: 'currency',
                          typedResults: items,
                        ),
                      if (exchangeRateOverridesRefs)
                        await $_getPrefetchedDataByColumns<
                          CurrencyRow,
                          $CurrenciesTable,
                          ExchangeRateOverrideRow,
                          $ExchangeRateOverridesTable
                        >(
                          currentTable: table,
                          referencedTable: $$CurrenciesTableReferences
                              ._exchangeRateOverridesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$CurrenciesTableReferences(
                                db,
                                table,
                                p0,
                              ).exchangeRateOverridesRefs,
                          currentColumn: 'code',
                          referencedColumn: 'currency',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$CurrenciesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $CurrenciesTable,
      CurrencyRow,
      $$CurrenciesTableFilterComposer,
      $$CurrenciesTableOrderingComposer,
      $$CurrenciesTableAnnotationComposer,
      $$CurrenciesTableCreateCompanionBuilder,
      $$CurrenciesTableUpdateCompanionBuilder,
      (CurrencyRow, $$CurrenciesTableReferences),
      CurrencyRow,
      PrefetchHooks Function({
        bool accountsRefs,
        bool sourceTransactions,
        bool destinationTransactions,
        bool exchangeRatesRefs,
        bool exchangeRateOverridesRefs,
      })
    >;
typedef $$AccountTypesTableCreateCompanionBuilder =
    AccountTypesCompanion Function({
      required String code,
      required int sortOrder,
      Value<int> rowid,
    });
typedef $$AccountTypesTableUpdateCompanionBuilder =
    AccountTypesCompanion Function({
      Value<String> code,
      Value<int> sortOrder,
      Value<int> rowid,
    });

final class $$AccountTypesTableReferences
    extends BaseReferences<_$AppDatabase, $AccountTypesTable, AccountTypeRow> {
  $$AccountTypesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$AccountsTable, List<AccountRow>>
  _accountsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.accounts,
    aliasName: 'account_types__code__accounts__type_code',
  );

  $$AccountsTableProcessedTableManager get accountsRefs {
    final manager = $$AccountsTableTableManager(
      $_db,
      $_db.accounts,
    ).filter((f) => f.typeCode.code.sqlEquals($_itemColumn<String>('code')!));

    final cache = $_typedResult.readTableOrNull(_accountsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$AccountTypesTableFilterComposer
    extends Composer<_$AppDatabase, $AccountTypesTable> {
  $$AccountTypesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get code => $composableBuilder(
    column: $table.code,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> accountsRefs(
    Expression<bool> Function($$AccountsTableFilterComposer f) f,
  ) {
    final $$AccountsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.code,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.typeCode,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableFilterComposer(
            $db: $db,
            $table: $db.accounts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$AccountTypesTableOrderingComposer
    extends Composer<_$AppDatabase, $AccountTypesTable> {
  $$AccountTypesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get code => $composableBuilder(
    column: $table.code,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AccountTypesTableAnnotationComposer
    extends Composer<_$AppDatabase, $AccountTypesTable> {
  $$AccountTypesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get code =>
      $composableBuilder(column: $table.code, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  Expression<T> accountsRefs<T extends Object>(
    Expression<T> Function($$AccountsTableAnnotationComposer a) f,
  ) {
    final $$AccountsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.code,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.typeCode,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableAnnotationComposer(
            $db: $db,
            $table: $db.accounts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$AccountTypesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AccountTypesTable,
          AccountTypeRow,
          $$AccountTypesTableFilterComposer,
          $$AccountTypesTableOrderingComposer,
          $$AccountTypesTableAnnotationComposer,
          $$AccountTypesTableCreateCompanionBuilder,
          $$AccountTypesTableUpdateCompanionBuilder,
          (AccountTypeRow, $$AccountTypesTableReferences),
          AccountTypeRow,
          PrefetchHooks Function({bool accountsRefs})
        > {
  $$AccountTypesTableTableManager(_$AppDatabase db, $AccountTypesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AccountTypesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AccountTypesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AccountTypesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> code = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AccountTypesCompanion(
                code: code,
                sortOrder: sortOrder,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String code,
                required int sortOrder,
                Value<int> rowid = const Value.absent(),
              }) => AccountTypesCompanion.insert(
                code: code,
                sortOrder: sortOrder,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AccountTypesTable, AccountTypeRow>(table),
                  $$AccountTypesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({accountsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [if (accountsRefs) db.accounts],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (accountsRefs)
                    await $_getPrefetchedDataByColumns<
                      AccountTypeRow,
                      $AccountTypesTable,
                      AccountRow,
                      $AccountsTable
                    >(
                      currentTable: table,
                      referencedTable: $$AccountTypesTableReferences
                          ._accountsRefsTable(db),
                      managerFromTypedResult: (p0) =>
                          $$AccountTypesTableReferences(
                            db,
                            table,
                            p0,
                          ).accountsRefs,
                      currentColumn: 'code',
                      referencedColumn: 'type_code',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$AccountTypesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AccountTypesTable,
      AccountTypeRow,
      $$AccountTypesTableFilterComposer,
      $$AccountTypesTableOrderingComposer,
      $$AccountTypesTableAnnotationComposer,
      $$AccountTypesTableCreateCompanionBuilder,
      $$AccountTypesTableUpdateCompanionBuilder,
      (AccountTypeRow, $$AccountTypesTableReferences),
      AccountTypeRow,
      PrefetchHooks Function({bool accountsRefs})
    >;
typedef $$MediaFilesTableCreateCompanionBuilder = MediaFilesCompanion Function({
  Value<int> id,
  required String relativePath,
  required String mimeType,
  required int byteSize,
  required int createdAtMs,
});
typedef $$MediaFilesTableUpdateCompanionBuilder = MediaFilesCompanion Function({
  Value<int> id,
  Value<String> relativePath,
  Value<String> mimeType,
  Value<int> byteSize,
  Value<int> createdAtMs,
});

final class $$MediaFilesTableReferences
    extends BaseReferences<_$AppDatabase, $MediaFilesTable, MediaFileRow> {
  $$MediaFilesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$CustomIconsTable, List<CustomIconRow>>
  _customIconsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.customIcons,
    aliasName: 'media_files__id__custom_icons__media_file_id',
  );

  $$CustomIconsTableProcessedTableManager get customIconsRefs {
    final manager = $$CustomIconsTableTableManager(
      $_db,
      $_db.customIcons,
    ).filter((f) => f.mediaFileId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_customIconsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<
    $TransactionAttachmentsTable,
    List<TransactionAttachmentRow>
  >
  _transactionAttachmentsRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.transactionAttachments,
        aliasName: 'media_files__id__transaction_attachments__media_file_id',
      );

  $$TransactionAttachmentsTableProcessedTableManager
  get transactionAttachmentsRefs {
    final manager = $$TransactionAttachmentsTableTableManager(
      $_db,
      $_db.transactionAttachments,
    ).filter((f) => f.mediaFileId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _transactionAttachmentsRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$DraftAttachmentsTable, List<DraftAttachmentRow>>
  _draftAttachmentsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.draftAttachments,
    aliasName: 'media_files__id__draft_attachments__media_file_id',
  );

  $$DraftAttachmentsTableProcessedTableManager get draftAttachmentsRefs {
    final manager = $$DraftAttachmentsTableTableManager(
      $_db,
      $_db.draftAttachments,
    ).filter((f) => f.mediaFileId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _draftAttachmentsRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$MediaFilesTableFilterComposer
    extends Composer<_$AppDatabase, $MediaFilesTable> {
  $$MediaFilesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get relativePath => $composableBuilder(
    column: $table.relativePath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mimeType => $composableBuilder(
    column: $table.mimeType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get byteSize => $composableBuilder(
    column: $table.byteSize,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAtMs => $composableBuilder(
    column: $table.createdAtMs,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> customIconsRefs(
    Expression<bool> Function($$CustomIconsTableFilterComposer f) f,
  ) {
    final $$CustomIconsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.customIcons,
      getReferencedColumn: (t) => t.mediaFileId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CustomIconsTableFilterComposer(
            $db: $db,
            $table: $db.customIcons,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> transactionAttachmentsRefs(
    Expression<bool> Function($$TransactionAttachmentsTableFilterComposer f) f,
  ) {
    final $$TransactionAttachmentsTableFilterComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.transactionAttachments,
          getReferencedColumn: (t) => t.mediaFileId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$TransactionAttachmentsTableFilterComposer(
                $db: $db,
                $table: $db.transactionAttachments,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }

  Expression<bool> draftAttachmentsRefs(
    Expression<bool> Function($$DraftAttachmentsTableFilterComposer f) f,
  ) {
    final $$DraftAttachmentsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.draftAttachments,
      getReferencedColumn: (t) => t.mediaFileId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$DraftAttachmentsTableFilterComposer(
            $db: $db,
            $table: $db.draftAttachments,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$MediaFilesTableOrderingComposer
    extends Composer<_$AppDatabase, $MediaFilesTable> {
  $$MediaFilesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get relativePath => $composableBuilder(
    column: $table.relativePath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mimeType => $composableBuilder(
    column: $table.mimeType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get byteSize => $composableBuilder(
    column: $table.byteSize,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAtMs => $composableBuilder(
    column: $table.createdAtMs,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$MediaFilesTableAnnotationComposer
    extends Composer<_$AppDatabase, $MediaFilesTable> {
  $$MediaFilesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get relativePath => $composableBuilder(
    column: $table.relativePath,
    builder: (column) => column,
  );

  GeneratedColumn<String> get mimeType =>
      $composableBuilder(column: $table.mimeType, builder: (column) => column);

  GeneratedColumn<int> get byteSize =>
      $composableBuilder(column: $table.byteSize, builder: (column) => column);

  GeneratedColumn<int> get createdAtMs => $composableBuilder(
    column: $table.createdAtMs,
    builder: (column) => column,
  );

  Expression<T> customIconsRefs<T extends Object>(
    Expression<T> Function($$CustomIconsTableAnnotationComposer a) f,
  ) {
    final $$CustomIconsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.customIcons,
      getReferencedColumn: (t) => t.mediaFileId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CustomIconsTableAnnotationComposer(
            $db: $db,
            $table: $db.customIcons,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> transactionAttachmentsRefs<T extends Object>(
    Expression<T> Function($$TransactionAttachmentsTableAnnotationComposer a) f,
  ) {
    final $$TransactionAttachmentsTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.transactionAttachments,
          getReferencedColumn: (t) => t.mediaFileId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$TransactionAttachmentsTableAnnotationComposer(
                $db: $db,
                $table: $db.transactionAttachments,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }

  Expression<T> draftAttachmentsRefs<T extends Object>(
    Expression<T> Function($$DraftAttachmentsTableAnnotationComposer a) f,
  ) {
    final $$DraftAttachmentsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.draftAttachments,
      getReferencedColumn: (t) => t.mediaFileId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$DraftAttachmentsTableAnnotationComposer(
            $db: $db,
            $table: $db.draftAttachments,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$MediaFilesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $MediaFilesTable,
          MediaFileRow,
          $$MediaFilesTableFilterComposer,
          $$MediaFilesTableOrderingComposer,
          $$MediaFilesTableAnnotationComposer,
          $$MediaFilesTableCreateCompanionBuilder,
          $$MediaFilesTableUpdateCompanionBuilder,
          (MediaFileRow, $$MediaFilesTableReferences),
          MediaFileRow,
          PrefetchHooks Function({
            bool customIconsRefs,
            bool transactionAttachmentsRefs,
            bool draftAttachmentsRefs,
          })
        > {
  $$MediaFilesTableTableManager(_$AppDatabase db, $MediaFilesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MediaFilesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MediaFilesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MediaFilesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> relativePath = const Value.absent(),
                Value<String> mimeType = const Value.absent(),
                Value<int> byteSize = const Value.absent(),
                Value<int> createdAtMs = const Value.absent(),
              }) => MediaFilesCompanion(
                id: id,
                relativePath: relativePath,
                mimeType: mimeType,
                byteSize: byteSize,
                createdAtMs: createdAtMs,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String relativePath,
                required String mimeType,
                required int byteSize,
                required int createdAtMs,
              }) => MediaFilesCompanion.insert(
                id: id,
                relativePath: relativePath,
                mimeType: mimeType,
                byteSize: byteSize,
                createdAtMs: createdAtMs,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$MediaFilesTable, MediaFileRow>(table),
                  $$MediaFilesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                customIconsRefs = false,
                transactionAttachmentsRefs = false,
                draftAttachmentsRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (customIconsRefs) db.customIcons,
                    if (transactionAttachmentsRefs) db.transactionAttachments,
                    if (draftAttachmentsRefs) db.draftAttachments,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (customIconsRefs)
                        await $_getPrefetchedDataByColumns<
                          MediaFileRow,
                          $MediaFilesTable,
                          CustomIconRow,
                          $CustomIconsTable
                        >(
                          currentTable: table,
                          referencedTable: $$MediaFilesTableReferences
                              ._customIconsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$MediaFilesTableReferences(
                                db,
                                table,
                                p0,
                              ).customIconsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'media_file_id',
                          typedResults: items,
                        ),
                      if (transactionAttachmentsRefs)
                        await $_getPrefetchedDataByColumns<
                          MediaFileRow,
                          $MediaFilesTable,
                          TransactionAttachmentRow,
                          $TransactionAttachmentsTable
                        >(
                          currentTable: table,
                          referencedTable: $$MediaFilesTableReferences
                              ._transactionAttachmentsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$MediaFilesTableReferences(
                                db,
                                table,
                                p0,
                              ).transactionAttachmentsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'media_file_id',
                          typedResults: items,
                        ),
                      if (draftAttachmentsRefs)
                        await $_getPrefetchedDataByColumns<
                          MediaFileRow,
                          $MediaFilesTable,
                          DraftAttachmentRow,
                          $DraftAttachmentsTable
                        >(
                          currentTable: table,
                          referencedTable: $$MediaFilesTableReferences
                              ._draftAttachmentsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$MediaFilesTableReferences(
                                db,
                                table,
                                p0,
                              ).draftAttachmentsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'media_file_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$MediaFilesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $MediaFilesTable,
      MediaFileRow,
      $$MediaFilesTableFilterComposer,
      $$MediaFilesTableOrderingComposer,
      $$MediaFilesTableAnnotationComposer,
      $$MediaFilesTableCreateCompanionBuilder,
      $$MediaFilesTableUpdateCompanionBuilder,
      (MediaFileRow, $$MediaFilesTableReferences),
      MediaFileRow,
      PrefetchHooks Function({
        bool customIconsRefs,
        bool transactionAttachmentsRefs,
        bool draftAttachmentsRefs,
      })
    >;
typedef $$CustomIconsTableCreateCompanionBuilder =
    CustomIconsCompanion Function({
      Value<int> id,
      required String name,
      required int mediaFileId,
      required int createdAtMs,
    });
typedef $$CustomIconsTableUpdateCompanionBuilder =
    CustomIconsCompanion Function({
      Value<int> id,
      Value<String> name,
      Value<int> mediaFileId,
      Value<int> createdAtMs,
    });

final class $$CustomIconsTableReferences
    extends BaseReferences<_$AppDatabase, $CustomIconsTable, CustomIconRow> {
  $$CustomIconsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $MediaFilesTable _mediaFileIdTable(_$AppDatabase db) =>
      db.mediaFiles.createAlias('custom_icons__media_file_id__media_files__id');

  $$MediaFilesTableProcessedTableManager get mediaFileId {
    final $_column = $_itemColumn<int>('media_file_id')!;

    final manager = $$MediaFilesTableTableManager(
      $_db,
      $_db.mediaFiles,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_mediaFileIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<$AccountGroupsTable, List<AccountGroupRow>>
  _accountGroupsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.accountGroups,
    aliasName: 'custom_icons__id__account_groups__custom_icon_id',
  );

  $$AccountGroupsTableProcessedTableManager get accountGroupsRefs {
    final manager = $$AccountGroupsTableTableManager(
      $_db,
      $_db.accountGroups,
    ).filter((f) => f.customIconId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_accountGroupsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$AccountsTable, List<AccountRow>>
  _accountsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.accounts,
    aliasName: 'custom_icons__id__accounts__custom_icon_id',
  );

  $$AccountsTableProcessedTableManager get accountsRefs {
    final manager = $$AccountsTableTableManager(
      $_db,
      $_db.accounts,
    ).filter((f) => f.customIconId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_accountsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$CategoriesTable, List<CategoryRow>>
  _categoriesRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.categories,
    aliasName: 'custom_icons__id__categories__custom_icon_id',
  );

  $$CategoriesTableProcessedTableManager get categoriesRefs {
    final manager = $$CategoriesTableTableManager(
      $_db,
      $_db.categories,
    ).filter((f) => f.customIconId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_categoriesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$CustomIconsTableFilterComposer
    extends Composer<_$AppDatabase, $CustomIconsTable> {
  $$CustomIconsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAtMs => $composableBuilder(
    column: $table.createdAtMs,
    builder: (column) => ColumnFilters(column),
  );

  $$MediaFilesTableFilterComposer get mediaFileId {
    final $$MediaFilesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.mediaFileId,
      referencedTable: $db.mediaFiles,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MediaFilesTableFilterComposer(
            $db: $db,
            $table: $db.mediaFiles,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> accountGroupsRefs(
    Expression<bool> Function($$AccountGroupsTableFilterComposer f) f,
  ) {
    final $$AccountGroupsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.accountGroups,
      getReferencedColumn: (t) => t.customIconId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountGroupsTableFilterComposer(
            $db: $db,
            $table: $db.accountGroups,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> accountsRefs(
    Expression<bool> Function($$AccountsTableFilterComposer f) f,
  ) {
    final $$AccountsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.customIconId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableFilterComposer(
            $db: $db,
            $table: $db.accounts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> categoriesRefs(
    Expression<bool> Function($$CategoriesTableFilterComposer f) f,
  ) {
    final $$CategoriesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.categories,
      getReferencedColumn: (t) => t.customIconId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CategoriesTableFilterComposer(
            $db: $db,
            $table: $db.categories,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$CustomIconsTableOrderingComposer
    extends Composer<_$AppDatabase, $CustomIconsTable> {
  $$CustomIconsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAtMs => $composableBuilder(
    column: $table.createdAtMs,
    builder: (column) => ColumnOrderings(column),
  );

  $$MediaFilesTableOrderingComposer get mediaFileId {
    final $$MediaFilesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.mediaFileId,
      referencedTable: $db.mediaFiles,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MediaFilesTableOrderingComposer(
            $db: $db,
            $table: $db.mediaFiles,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$CustomIconsTableAnnotationComposer
    extends Composer<_$AppDatabase, $CustomIconsTable> {
  $$CustomIconsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<int> get createdAtMs => $composableBuilder(
    column: $table.createdAtMs,
    builder: (column) => column,
  );

  $$MediaFilesTableAnnotationComposer get mediaFileId {
    final $$MediaFilesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.mediaFileId,
      referencedTable: $db.mediaFiles,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MediaFilesTableAnnotationComposer(
            $db: $db,
            $table: $db.mediaFiles,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> accountGroupsRefs<T extends Object>(
    Expression<T> Function($$AccountGroupsTableAnnotationComposer a) f,
  ) {
    final $$AccountGroupsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.accountGroups,
      getReferencedColumn: (t) => t.customIconId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountGroupsTableAnnotationComposer(
            $db: $db,
            $table: $db.accountGroups,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> accountsRefs<T extends Object>(
    Expression<T> Function($$AccountsTableAnnotationComposer a) f,
  ) {
    final $$AccountsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.customIconId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableAnnotationComposer(
            $db: $db,
            $table: $db.accounts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> categoriesRefs<T extends Object>(
    Expression<T> Function($$CategoriesTableAnnotationComposer a) f,
  ) {
    final $$CategoriesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.categories,
      getReferencedColumn: (t) => t.customIconId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CategoriesTableAnnotationComposer(
            $db: $db,
            $table: $db.categories,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$CustomIconsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $CustomIconsTable,
          CustomIconRow,
          $$CustomIconsTableFilterComposer,
          $$CustomIconsTableOrderingComposer,
          $$CustomIconsTableAnnotationComposer,
          $$CustomIconsTableCreateCompanionBuilder,
          $$CustomIconsTableUpdateCompanionBuilder,
          (CustomIconRow, $$CustomIconsTableReferences),
          CustomIconRow,
          PrefetchHooks Function({
            bool mediaFileId,
            bool accountGroupsRefs,
            bool accountsRefs,
            bool categoriesRefs,
          })
        > {
  $$CustomIconsTableTableManager(_$AppDatabase db, $CustomIconsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CustomIconsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CustomIconsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CustomIconsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<int> mediaFileId = const Value.absent(),
                Value<int> createdAtMs = const Value.absent(),
              }) => CustomIconsCompanion(
                id: id,
                name: name,
                mediaFileId: mediaFileId,
                createdAtMs: createdAtMs,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String name,
                required int mediaFileId,
                required int createdAtMs,
              }) => CustomIconsCompanion.insert(
                id: id,
                name: name,
                mediaFileId: mediaFileId,
                createdAtMs: createdAtMs,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CustomIconsTable, CustomIconRow>(table),
                  $$CustomIconsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                mediaFileId = false,
                accountGroupsRefs = false,
                accountsRefs = false,
                categoriesRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (accountGroupsRefs) db.accountGroups,
                    if (accountsRefs) db.accounts,
                    if (categoriesRefs) db.categories,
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
                        if (mediaFileId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.mediaFileId,
                            referencedTable: $$CustomIconsTableReferences
                                ._mediaFileIdTable(db),
                            referencedColumn: $$CustomIconsTableReferences
                                ._mediaFileIdTable(db)
                                .id,
                          ) as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (accountGroupsRefs)
                        await $_getPrefetchedDataByColumns<
                          CustomIconRow,
                          $CustomIconsTable,
                          AccountGroupRow,
                          $AccountGroupsTable
                        >(
                          currentTable: table,
                          referencedTable: $$CustomIconsTableReferences
                              ._accountGroupsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$CustomIconsTableReferences(
                                db,
                                table,
                                p0,
                              ).accountGroupsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'custom_icon_id',
                          typedResults: items,
                        ),
                      if (accountsRefs)
                        await $_getPrefetchedDataByColumns<
                          CustomIconRow,
                          $CustomIconsTable,
                          AccountRow,
                          $AccountsTable
                        >(
                          currentTable: table,
                          referencedTable: $$CustomIconsTableReferences
                              ._accountsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$CustomIconsTableReferences(
                                db,
                                table,
                                p0,
                              ).accountsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'custom_icon_id',
                          typedResults: items,
                        ),
                      if (categoriesRefs)
                        await $_getPrefetchedDataByColumns<
                          CustomIconRow,
                          $CustomIconsTable,
                          CategoryRow,
                          $CategoriesTable
                        >(
                          currentTable: table,
                          referencedTable: $$CustomIconsTableReferences
                              ._categoriesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$CustomIconsTableReferences(
                                db,
                                table,
                                p0,
                              ).categoriesRefs,
                          currentColumn: 'id',
                          referencedColumn: 'custom_icon_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$CustomIconsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $CustomIconsTable,
      CustomIconRow,
      $$CustomIconsTableFilterComposer,
      $$CustomIconsTableOrderingComposer,
      $$CustomIconsTableAnnotationComposer,
      $$CustomIconsTableCreateCompanionBuilder,
      $$CustomIconsTableUpdateCompanionBuilder,
      (CustomIconRow, $$CustomIconsTableReferences),
      CustomIconRow,
      PrefetchHooks Function({
        bool mediaFileId,
        bool accountGroupsRefs,
        bool accountsRefs,
        bool categoriesRefs,
      })
    >;
typedef $$AccountGroupsTableCreateCompanionBuilder =
    AccountGroupsCompanion Function({
      Value<int> id,
      required String name,
      required int sortOrder,
      Value<bool> hidden,
      Value<String?> builtinIconKey,
      Value<int?> customIconId,
    });
typedef $$AccountGroupsTableUpdateCompanionBuilder =
    AccountGroupsCompanion Function({
      Value<int> id,
      Value<String> name,
      Value<int> sortOrder,
      Value<bool> hidden,
      Value<String?> builtinIconKey,
      Value<int?> customIconId,
    });

final class $$AccountGroupsTableReferences
    extends
        BaseReferences<_$AppDatabase, $AccountGroupsTable, AccountGroupRow> {
  $$AccountGroupsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $CustomIconsTable _customIconIdTable(_$AppDatabase db) => db
      .customIcons
      .createAlias('account_groups__custom_icon_id__custom_icons__id');

  $$CustomIconsTableProcessedTableManager? get customIconId {
    final $_column = $_itemColumn<int>('custom_icon_id');
    if ($_column == null) return null;
    final manager = $$CustomIconsTableTableManager(
      $_db,
      $_db.customIcons,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_customIconIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<$AccountsTable, List<AccountRow>>
  _accountsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.accounts,
    aliasName: 'account_groups__id__accounts__group_id',
  );

  $$AccountsTableProcessedTableManager get accountsRefs {
    final manager = $$AccountsTableTableManager(
      $_db,
      $_db.accounts,
    ).filter((f) => f.groupId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_accountsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$AccountGroupsTableFilterComposer
    extends Composer<_$AppDatabase, $AccountGroupsTable> {
  $$AccountGroupsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get hidden => $composableBuilder(
    column: $table.hidden,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get builtinIconKey => $composableBuilder(
    column: $table.builtinIconKey,
    builder: (column) => ColumnFilters(column),
  );

  $$CustomIconsTableFilterComposer get customIconId {
    final $$CustomIconsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.customIconId,
      referencedTable: $db.customIcons,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CustomIconsTableFilterComposer(
            $db: $db,
            $table: $db.customIcons,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> accountsRefs(
    Expression<bool> Function($$AccountsTableFilterComposer f) f,
  ) {
    final $$AccountsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.groupId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableFilterComposer(
            $db: $db,
            $table: $db.accounts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$AccountGroupsTableOrderingComposer
    extends Composer<_$AppDatabase, $AccountGroupsTable> {
  $$AccountGroupsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get hidden => $composableBuilder(
    column: $table.hidden,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get builtinIconKey => $composableBuilder(
    column: $table.builtinIconKey,
    builder: (column) => ColumnOrderings(column),
  );

  $$CustomIconsTableOrderingComposer get customIconId {
    final $$CustomIconsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.customIconId,
      referencedTable: $db.customIcons,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CustomIconsTableOrderingComposer(
            $db: $db,
            $table: $db.customIcons,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AccountGroupsTableAnnotationComposer
    extends Composer<_$AppDatabase, $AccountGroupsTable> {
  $$AccountGroupsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<bool> get hidden =>
      $composableBuilder(column: $table.hidden, builder: (column) => column);

  GeneratedColumn<String> get builtinIconKey => $composableBuilder(
    column: $table.builtinIconKey,
    builder: (column) => column,
  );

  $$CustomIconsTableAnnotationComposer get customIconId {
    final $$CustomIconsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.customIconId,
      referencedTable: $db.customIcons,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CustomIconsTableAnnotationComposer(
            $db: $db,
            $table: $db.customIcons,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> accountsRefs<T extends Object>(
    Expression<T> Function($$AccountsTableAnnotationComposer a) f,
  ) {
    final $$AccountsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.groupId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableAnnotationComposer(
            $db: $db,
            $table: $db.accounts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$AccountGroupsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AccountGroupsTable,
          AccountGroupRow,
          $$AccountGroupsTableFilterComposer,
          $$AccountGroupsTableOrderingComposer,
          $$AccountGroupsTableAnnotationComposer,
          $$AccountGroupsTableCreateCompanionBuilder,
          $$AccountGroupsTableUpdateCompanionBuilder,
          (AccountGroupRow, $$AccountGroupsTableReferences),
          AccountGroupRow,
          PrefetchHooks Function({bool customIconId, bool accountsRefs})
        > {
  $$AccountGroupsTableTableManager(_$AppDatabase db, $AccountGroupsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AccountGroupsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AccountGroupsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AccountGroupsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<bool> hidden = const Value.absent(),
                Value<String?> builtinIconKey = const Value.absent(),
                Value<int?> customIconId = const Value.absent(),
              }) => AccountGroupsCompanion(
                id: id,
                name: name,
                sortOrder: sortOrder,
                hidden: hidden,
                builtinIconKey: builtinIconKey,
                customIconId: customIconId,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String name,
                required int sortOrder,
                Value<bool> hidden = const Value.absent(),
                Value<String?> builtinIconKey = const Value.absent(),
                Value<int?> customIconId = const Value.absent(),
              }) => AccountGroupsCompanion.insert(
                id: id,
                name: name,
                sortOrder: sortOrder,
                hidden: hidden,
                builtinIconKey: builtinIconKey,
                customIconId: customIconId,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AccountGroupsTable, AccountGroupRow>(table),
                  $$AccountGroupsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({customIconId = false, accountsRefs = false}) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [if (accountsRefs) db.accounts],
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
                        if (customIconId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.customIconId,
                            referencedTable: $$AccountGroupsTableReferences
                                ._customIconIdTable(db),
                            referencedColumn: $$AccountGroupsTableReferences
                                ._customIconIdTable(db)
                                .id,
                          ) as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (accountsRefs)
                        await $_getPrefetchedDataByColumns<
                          AccountGroupRow,
                          $AccountGroupsTable,
                          AccountRow,
                          $AccountsTable
                        >(
                          currentTable: table,
                          referencedTable: $$AccountGroupsTableReferences
                              ._accountsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$AccountGroupsTableReferences(
                                db,
                                table,
                                p0,
                              ).accountsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'group_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$AccountGroupsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AccountGroupsTable,
      AccountGroupRow,
      $$AccountGroupsTableFilterComposer,
      $$AccountGroupsTableOrderingComposer,
      $$AccountGroupsTableAnnotationComposer,
      $$AccountGroupsTableCreateCompanionBuilder,
      $$AccountGroupsTableUpdateCompanionBuilder,
      (AccountGroupRow, $$AccountGroupsTableReferences),
      AccountGroupRow,
      PrefetchHooks Function({bool customIconId, bool accountsRefs})
    >;
typedef $$AccountsTableCreateCompanionBuilder = AccountsCompanion Function({
  Value<int> id,
  Value<int?> groupId,
  required String typeCode,
  required String currencyCode,
  required String name,
  required int sortOrder,
  Value<bool> hidden,
  Value<String?> builtinIconKey,
  Value<int?> customIconId,
  Value<int?> creditLimitMinor,
  Value<int?> statementDay,
  Value<int> ledgerRevision,
});
typedef $$AccountsTableUpdateCompanionBuilder = AccountsCompanion Function({
  Value<int> id,
  Value<int?> groupId,
  Value<String> typeCode,
  Value<String> currencyCode,
  Value<String> name,
  Value<int> sortOrder,
  Value<bool> hidden,
  Value<String?> builtinIconKey,
  Value<int?> customIconId,
  Value<int?> creditLimitMinor,
  Value<int?> statementDay,
  Value<int> ledgerRevision,
});

final class $$AccountsTableReferences
    extends BaseReferences<_$AppDatabase, $AccountsTable, AccountRow> {
  $$AccountsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $AccountGroupsTable _groupIdTable(_$AppDatabase db) =>
      db.accountGroups.createAlias('accounts__group_id__account_groups__id');

  $$AccountGroupsTableProcessedTableManager? get groupId {
    final $_column = $_itemColumn<int>('group_id');
    if ($_column == null) return null;
    final manager = $$AccountGroupsTableTableManager(
      $_db,
      $_db.accountGroups,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_groupIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $AccountTypesTable _typeCodeTable(_$AppDatabase db) =>
      db.accountTypes.createAlias('accounts__type_code__account_types__code');

  $$AccountTypesTableProcessedTableManager get typeCode {
    final $_column = $_itemColumn<String>('type_code')!;

    final manager = $$AccountTypesTableTableManager(
      $_db,
      $_db.accountTypes,
    ).filter((f) => f.code.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_typeCodeTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $CurrenciesTable _currencyCodeTable(_$AppDatabase db) =>
      db.currencies.createAlias('accounts__currency_code__currencies__code');

  $$CurrenciesTableProcessedTableManager get currencyCode {
    final $_column = $_itemColumn<String>('currency_code')!;

    final manager = $$CurrenciesTableTableManager(
      $_db,
      $_db.currencies,
    ).filter((f) => f.code.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_currencyCodeTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $CustomIconsTable _customIconIdTable(_$AppDatabase db) =>
      db.customIcons.createAlias('accounts__custom_icon_id__custom_icons__id');

  $$CustomIconsTableProcessedTableManager? get customIconId {
    final $_column = $_itemColumn<int>('custom_icon_id');
    if ($_column == null) return null;
    final manager = $$CustomIconsTableTableManager(
      $_db,
      $_db.customIcons,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_customIconIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<
    $TransactionTemplatesTable,
    List<TransactionTemplateRow>
  >
  _sourceTemplatesTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.transactionTemplates,
    aliasName: 'accounts__id__transaction_templates__source_account_id',
  );

  $$TransactionTemplatesTableProcessedTableManager get sourceTemplates {
    final manager = $$TransactionTemplatesTableTableManager(
      $_db,
      $_db.transactionTemplates,
    ).filter((f) => f.sourceAccountId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_sourceTemplatesTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<
    $TransactionTemplatesTable,
    List<TransactionTemplateRow>
  >
  _destinationTemplatesTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.transactionTemplates,
    aliasName: 'accounts__id__transaction_templates__destination_account_id',
  );

  $$TransactionTemplatesTableProcessedTableManager get destinationTemplates {
    final manager =
        $$TransactionTemplatesTableTableManager(
          $_db,
          $_db.transactionTemplates,
        ).filter(
          (f) => f.destinationAccountId.id.sqlEquals($_itemColumn<int>('id')!),
        );

    final cache = $_typedResult.readTableOrNull(
      _destinationTemplatesTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$TransactionsTable, List<TransactionRow>>
  _sourceTransactionsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.transactions,
    aliasName: 'accounts__id__transactions__source_account_id',
  );

  $$TransactionsTableProcessedTableManager get sourceTransactions {
    final manager = $$TransactionsTableTableManager(
      $_db,
      $_db.transactions,
    ).filter((f) => f.sourceAccountId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_sourceTransactionsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$TransactionsTable, List<TransactionRow>>
  _destinationTransactionsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.transactions,
        aliasName: 'accounts__id__transactions__destination_account_id',
      );

  $$TransactionsTableProcessedTableManager get destinationTransactions {
    final manager = $$TransactionsTableTableManager($_db, $_db.transactions)
        .filter(
          (f) => f.destinationAccountId.id.sqlEquals($_itemColumn<int>('id')!),
        );

    final cache = $_typedResult.readTableOrNull(
      _destinationTransactionsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<
    $AccountReconciliationsTable,
    List<AccountReconciliationRow>
  >
  _accountReconciliationsRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.accountReconciliations,
        aliasName: 'accounts__id__account_reconciliations__account_id',
      );

  $$AccountReconciliationsTableProcessedTableManager
  get accountReconciliationsRefs {
    final manager = $$AccountReconciliationsTableTableManager(
      $_db,
      $_db.accountReconciliations,
    ).filter((f) => f.accountId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _accountReconciliationsRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$AccountsTableFilterComposer
    extends Composer<_$AppDatabase, $AccountsTable> {
  $$AccountsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get hidden => $composableBuilder(
    column: $table.hidden,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get builtinIconKey => $composableBuilder(
    column: $table.builtinIconKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get creditLimitMinor => $composableBuilder(
    column: $table.creditLimitMinor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get statementDay => $composableBuilder(
    column: $table.statementDay,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get ledgerRevision => $composableBuilder(
    column: $table.ledgerRevision,
    builder: (column) => ColumnFilters(column),
  );

  $$AccountGroupsTableFilterComposer get groupId {
    final $$AccountGroupsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.groupId,
      referencedTable: $db.accountGroups,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountGroupsTableFilterComposer(
            $db: $db,
            $table: $db.accountGroups,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$AccountTypesTableFilterComposer get typeCode {
    final $$AccountTypesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.typeCode,
      referencedTable: $db.accountTypes,
      getReferencedColumn: (t) => t.code,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountTypesTableFilterComposer(
            $db: $db,
            $table: $db.accountTypes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$CurrenciesTableFilterComposer get currencyCode {
    final $$CurrenciesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.currencyCode,
      referencedTable: $db.currencies,
      getReferencedColumn: (t) => t.code,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CurrenciesTableFilterComposer(
            $db: $db,
            $table: $db.currencies,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$CustomIconsTableFilterComposer get customIconId {
    final $$CustomIconsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.customIconId,
      referencedTable: $db.customIcons,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CustomIconsTableFilterComposer(
            $db: $db,
            $table: $db.customIcons,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> sourceTemplates(
    Expression<bool> Function($$TransactionTemplatesTableFilterComposer f) f,
  ) {
    final $$TransactionTemplatesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.transactionTemplates,
      getReferencedColumn: (t) => t.sourceAccountId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TransactionTemplatesTableFilterComposer(
            $db: $db,
            $table: $db.transactionTemplates,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> destinationTemplates(
    Expression<bool> Function($$TransactionTemplatesTableFilterComposer f) f,
  ) {
    final $$TransactionTemplatesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.transactionTemplates,
      getReferencedColumn: (t) => t.destinationAccountId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TransactionTemplatesTableFilterComposer(
            $db: $db,
            $table: $db.transactionTemplates,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> sourceTransactions(
    Expression<bool> Function($$TransactionsTableFilterComposer f) f,
  ) {
    final $$TransactionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.transactions,
      getReferencedColumn: (t) => t.sourceAccountId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TransactionsTableFilterComposer(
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

  Expression<bool> destinationTransactions(
    Expression<bool> Function($$TransactionsTableFilterComposer f) f,
  ) {
    final $$TransactionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.transactions,
      getReferencedColumn: (t) => t.destinationAccountId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TransactionsTableFilterComposer(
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

  Expression<bool> accountReconciliationsRefs(
    Expression<bool> Function($$AccountReconciliationsTableFilterComposer f) f,
  ) {
    final $$AccountReconciliationsTableFilterComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.accountReconciliations,
          getReferencedColumn: (t) => t.accountId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$AccountReconciliationsTableFilterComposer(
                $db: $db,
                $table: $db.accountReconciliations,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }
}

class $$AccountsTableOrderingComposer
    extends Composer<_$AppDatabase, $AccountsTable> {
  $$AccountsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get hidden => $composableBuilder(
    column: $table.hidden,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get builtinIconKey => $composableBuilder(
    column: $table.builtinIconKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get creditLimitMinor => $composableBuilder(
    column: $table.creditLimitMinor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get statementDay => $composableBuilder(
    column: $table.statementDay,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get ledgerRevision => $composableBuilder(
    column: $table.ledgerRevision,
    builder: (column) => ColumnOrderings(column),
  );

  $$AccountGroupsTableOrderingComposer get groupId {
    final $$AccountGroupsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.groupId,
      referencedTable: $db.accountGroups,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountGroupsTableOrderingComposer(
            $db: $db,
            $table: $db.accountGroups,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$AccountTypesTableOrderingComposer get typeCode {
    final $$AccountTypesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.typeCode,
      referencedTable: $db.accountTypes,
      getReferencedColumn: (t) => t.code,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountTypesTableOrderingComposer(
            $db: $db,
            $table: $db.accountTypes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$CurrenciesTableOrderingComposer get currencyCode {
    final $$CurrenciesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.currencyCode,
      referencedTable: $db.currencies,
      getReferencedColumn: (t) => t.code,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CurrenciesTableOrderingComposer(
            $db: $db,
            $table: $db.currencies,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$CustomIconsTableOrderingComposer get customIconId {
    final $$CustomIconsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.customIconId,
      referencedTable: $db.customIcons,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CustomIconsTableOrderingComposer(
            $db: $db,
            $table: $db.customIcons,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AccountsTableAnnotationComposer
    extends Composer<_$AppDatabase, $AccountsTable> {
  $$AccountsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<bool> get hidden =>
      $composableBuilder(column: $table.hidden, builder: (column) => column);

  GeneratedColumn<String> get builtinIconKey => $composableBuilder(
    column: $table.builtinIconKey,
    builder: (column) => column,
  );

  GeneratedColumn<int> get creditLimitMinor => $composableBuilder(
    column: $table.creditLimitMinor,
    builder: (column) => column,
  );

  GeneratedColumn<int> get statementDay => $composableBuilder(
    column: $table.statementDay,
    builder: (column) => column,
  );

  GeneratedColumn<int> get ledgerRevision => $composableBuilder(
    column: $table.ledgerRevision,
    builder: (column) => column,
  );

  $$AccountGroupsTableAnnotationComposer get groupId {
    final $$AccountGroupsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.groupId,
      referencedTable: $db.accountGroups,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountGroupsTableAnnotationComposer(
            $db: $db,
            $table: $db.accountGroups,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$AccountTypesTableAnnotationComposer get typeCode {
    final $$AccountTypesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.typeCode,
      referencedTable: $db.accountTypes,
      getReferencedColumn: (t) => t.code,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountTypesTableAnnotationComposer(
            $db: $db,
            $table: $db.accountTypes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$CurrenciesTableAnnotationComposer get currencyCode {
    final $$CurrenciesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.currencyCode,
      referencedTable: $db.currencies,
      getReferencedColumn: (t) => t.code,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CurrenciesTableAnnotationComposer(
            $db: $db,
            $table: $db.currencies,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$CustomIconsTableAnnotationComposer get customIconId {
    final $$CustomIconsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.customIconId,
      referencedTable: $db.customIcons,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CustomIconsTableAnnotationComposer(
            $db: $db,
            $table: $db.customIcons,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> sourceTemplates<T extends Object>(
    Expression<T> Function($$TransactionTemplatesTableAnnotationComposer a) f,
  ) {
    final $$TransactionTemplatesTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.transactionTemplates,
          getReferencedColumn: (t) => t.sourceAccountId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$TransactionTemplatesTableAnnotationComposer(
                $db: $db,
                $table: $db.transactionTemplates,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }

  Expression<T> destinationTemplates<T extends Object>(
    Expression<T> Function($$TransactionTemplatesTableAnnotationComposer a) f,
  ) {
    final $$TransactionTemplatesTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.transactionTemplates,
          getReferencedColumn: (t) => t.destinationAccountId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$TransactionTemplatesTableAnnotationComposer(
                $db: $db,
                $table: $db.transactionTemplates,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }

  Expression<T> sourceTransactions<T extends Object>(
    Expression<T> Function($$TransactionsTableAnnotationComposer a) f,
  ) {
    final $$TransactionsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.transactions,
      getReferencedColumn: (t) => t.sourceAccountId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TransactionsTableAnnotationComposer(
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

  Expression<T> destinationTransactions<T extends Object>(
    Expression<T> Function($$TransactionsTableAnnotationComposer a) f,
  ) {
    final $$TransactionsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.transactions,
      getReferencedColumn: (t) => t.destinationAccountId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TransactionsTableAnnotationComposer(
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

  Expression<T> accountReconciliationsRefs<T extends Object>(
    Expression<T> Function($$AccountReconciliationsTableAnnotationComposer a) f,
  ) {
    final $$AccountReconciliationsTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.accountReconciliations,
          getReferencedColumn: (t) => t.accountId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$AccountReconciliationsTableAnnotationComposer(
                $db: $db,
                $table: $db.accountReconciliations,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }
}

class $$AccountsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AccountsTable,
          AccountRow,
          $$AccountsTableFilterComposer,
          $$AccountsTableOrderingComposer,
          $$AccountsTableAnnotationComposer,
          $$AccountsTableCreateCompanionBuilder,
          $$AccountsTableUpdateCompanionBuilder,
          (AccountRow, $$AccountsTableReferences),
          AccountRow,
          PrefetchHooks Function({
            bool groupId,
            bool typeCode,
            bool currencyCode,
            bool customIconId,
            bool sourceTemplates,
            bool destinationTemplates,
            bool sourceTransactions,
            bool destinationTransactions,
            bool accountReconciliationsRefs,
          })
        > {
  $$AccountsTableTableManager(_$AppDatabase db, $AccountsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AccountsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AccountsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AccountsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int?> groupId = const Value.absent(),
                Value<String> typeCode = const Value.absent(),
                Value<String> currencyCode = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<bool> hidden = const Value.absent(),
                Value<String?> builtinIconKey = const Value.absent(),
                Value<int?> customIconId = const Value.absent(),
                Value<int?> creditLimitMinor = const Value.absent(),
                Value<int?> statementDay = const Value.absent(),
                Value<int> ledgerRevision = const Value.absent(),
              }) => AccountsCompanion(
                id: id,
                groupId: groupId,
                typeCode: typeCode,
                currencyCode: currencyCode,
                name: name,
                sortOrder: sortOrder,
                hidden: hidden,
                builtinIconKey: builtinIconKey,
                customIconId: customIconId,
                creditLimitMinor: creditLimitMinor,
                statementDay: statementDay,
                ledgerRevision: ledgerRevision,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int?> groupId = const Value.absent(),
                required String typeCode,
                required String currencyCode,
                required String name,
                required int sortOrder,
                Value<bool> hidden = const Value.absent(),
                Value<String?> builtinIconKey = const Value.absent(),
                Value<int?> customIconId = const Value.absent(),
                Value<int?> creditLimitMinor = const Value.absent(),
                Value<int?> statementDay = const Value.absent(),
                Value<int> ledgerRevision = const Value.absent(),
              }) => AccountsCompanion.insert(
                id: id,
                groupId: groupId,
                typeCode: typeCode,
                currencyCode: currencyCode,
                name: name,
                sortOrder: sortOrder,
                hidden: hidden,
                builtinIconKey: builtinIconKey,
                customIconId: customIconId,
                creditLimitMinor: creditLimitMinor,
                statementDay: statementDay,
                ledgerRevision: ledgerRevision,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AccountsTable, AccountRow>(table),
                  $$AccountsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                groupId = false,
                typeCode = false,
                currencyCode = false,
                customIconId = false,
                sourceTemplates = false,
                destinationTemplates = false,
                sourceTransactions = false,
                destinationTransactions = false,
                accountReconciliationsRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (sourceTemplates) db.transactionTemplates,
                    if (destinationTemplates) db.transactionTemplates,
                    if (sourceTransactions) db.transactions,
                    if (destinationTransactions) db.transactions,
                    if (accountReconciliationsRefs) db.accountReconciliations,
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
                        if (groupId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.groupId,
                            referencedTable: $$AccountsTableReferences
                                ._groupIdTable(db),
                            referencedColumn: $$AccountsTableReferences
                                ._groupIdTable(db)
                                .id,
                          ) as T;
                        }
                        if (typeCode) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.typeCode,
                            referencedTable: $$AccountsTableReferences
                                ._typeCodeTable(db),
                            referencedColumn: $$AccountsTableReferences
                                ._typeCodeTable(db)
                                .code,
                          ) as T;
                        }
                        if (currencyCode) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.currencyCode,
                            referencedTable: $$AccountsTableReferences
                                ._currencyCodeTable(db),
                            referencedColumn: $$AccountsTableReferences
                                ._currencyCodeTable(db)
                                .code,
                          ) as T;
                        }
                        if (customIconId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.customIconId,
                            referencedTable: $$AccountsTableReferences
                                ._customIconIdTable(db),
                            referencedColumn: $$AccountsTableReferences
                                ._customIconIdTable(db)
                                .id,
                          ) as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (sourceTemplates)
                        await $_getPrefetchedDataByColumns<
                          AccountRow,
                          $AccountsTable,
                          TransactionTemplateRow,
                          $TransactionTemplatesTable
                        >(
                          currentTable: table,
                          referencedTable: $$AccountsTableReferences
                              ._sourceTemplatesTable(db),
                          managerFromTypedResult: (p0) =>
                              $$AccountsTableReferences(
                                db,
                                table,
                                p0,
                              ).sourceTemplates,
                          currentColumn: 'id',
                          referencedColumn: 'source_account_id',
                          typedResults: items,
                        ),
                      if (destinationTemplates)
                        await $_getPrefetchedDataByColumns<
                          AccountRow,
                          $AccountsTable,
                          TransactionTemplateRow,
                          $TransactionTemplatesTable
                        >(
                          currentTable: table,
                          referencedTable: $$AccountsTableReferences
                              ._destinationTemplatesTable(db),
                          managerFromTypedResult: (p0) =>
                              $$AccountsTableReferences(
                                db,
                                table,
                                p0,
                              ).destinationTemplates,
                          currentColumn: 'id',
                          referencedColumn: 'destination_account_id',
                          typedResults: items,
                        ),
                      if (sourceTransactions)
                        await $_getPrefetchedDataByColumns<
                          AccountRow,
                          $AccountsTable,
                          TransactionRow,
                          $TransactionsTable
                        >(
                          currentTable: table,
                          referencedTable: $$AccountsTableReferences
                              ._sourceTransactionsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$AccountsTableReferences(
                                db,
                                table,
                                p0,
                              ).sourceTransactions,
                          currentColumn: 'id',
                          referencedColumn: 'source_account_id',
                          typedResults: items,
                        ),
                      if (destinationTransactions)
                        await $_getPrefetchedDataByColumns<
                          AccountRow,
                          $AccountsTable,
                          TransactionRow,
                          $TransactionsTable
                        >(
                          currentTable: table,
                          referencedTable: $$AccountsTableReferences
                              ._destinationTransactionsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$AccountsTableReferences(
                                db,
                                table,
                                p0,
                              ).destinationTransactions,
                          currentColumn: 'id',
                          referencedColumn: 'destination_account_id',
                          typedResults: items,
                        ),
                      if (accountReconciliationsRefs)
                        await $_getPrefetchedDataByColumns<
                          AccountRow,
                          $AccountsTable,
                          AccountReconciliationRow,
                          $AccountReconciliationsTable
                        >(
                          currentTable: table,
                          referencedTable: $$AccountsTableReferences
                              ._accountReconciliationsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$AccountsTableReferences(
                                db,
                                table,
                                p0,
                              ).accountReconciliationsRefs,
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

typedef $$AccountsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AccountsTable,
      AccountRow,
      $$AccountsTableFilterComposer,
      $$AccountsTableOrderingComposer,
      $$AccountsTableAnnotationComposer,
      $$AccountsTableCreateCompanionBuilder,
      $$AccountsTableUpdateCompanionBuilder,
      (AccountRow, $$AccountsTableReferences),
      AccountRow,
      PrefetchHooks Function({
        bool groupId,
        bool typeCode,
        bool currencyCode,
        bool customIconId,
        bool sourceTemplates,
        bool destinationTemplates,
        bool sourceTransactions,
        bool destinationTransactions,
        bool accountReconciliationsRefs,
      })
    >;
typedef $$CategoriesTableCreateCompanionBuilder = CategoriesCompanion Function({
  Value<int> id,
  Value<int?> parentId,
  required String kind,
  required String name,
  required String nameKey,
  required int colorRgb,
  required int sortOrder,
  Value<bool> hidden,
  Value<String?> builtinIconKey,
  Value<int?> customIconId,
});
typedef $$CategoriesTableUpdateCompanionBuilder = CategoriesCompanion Function({
  Value<int> id,
  Value<int?> parentId,
  Value<String> kind,
  Value<String> name,
  Value<String> nameKey,
  Value<int> colorRgb,
  Value<int> sortOrder,
  Value<bool> hidden,
  Value<String?> builtinIconKey,
  Value<int?> customIconId,
});

final class $$CategoriesTableReferences
    extends BaseReferences<_$AppDatabase, $CategoriesTable, CategoryRow> {
  $$CategoriesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $CategoriesTable _parentIdTable(_$AppDatabase db) =>
      db.categories.createAlias('categories__parent_id__categories__id');

  $$CategoriesTableProcessedTableManager? get parentId {
    final $_column = $_itemColumn<int>('parent_id');
    if ($_column == null) return null;
    final manager = $$CategoriesTableTableManager(
      $_db,
      $_db.categories,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_parentIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $CustomIconsTable _customIconIdTable(_$AppDatabase db) => db
      .customIcons
      .createAlias('categories__custom_icon_id__custom_icons__id');

  $$CustomIconsTableProcessedTableManager? get customIconId {
    final $_column = $_itemColumn<int>('custom_icon_id');
    if ($_column == null) return null;
    final manager = $$CustomIconsTableTableManager(
      $_db,
      $_db.customIcons,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_customIconIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<
    $TransactionTemplatesTable,
    List<TransactionTemplateRow>
  >
  _categoryTemplatesTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.transactionTemplates,
    aliasName: 'categories__id__transaction_templates__category_id',
  );

  $$TransactionTemplatesTableProcessedTableManager get categoryTemplates {
    final manager = $$TransactionTemplatesTableTableManager(
      $_db,
      $_db.transactionTemplates,
    ).filter((f) => f.categoryId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_categoryTemplatesTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$TransactionsTable, List<TransactionRow>>
  _transactionsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.transactions,
    aliasName: 'categories__id__transactions__category_id',
  );

  $$TransactionsTableProcessedTableManager get transactionsRefs {
    final manager = $$TransactionsTableTableManager(
      $_db,
      $_db.transactions,
    ).filter((f) => f.categoryId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_transactionsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$CategoriesTableFilterComposer
    extends Composer<_$AppDatabase, $CategoriesTable> {
  $$CategoriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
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

  ColumnFilters<int> get colorRgb => $composableBuilder(
    column: $table.colorRgb,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get hidden => $composableBuilder(
    column: $table.hidden,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get builtinIconKey => $composableBuilder(
    column: $table.builtinIconKey,
    builder: (column) => ColumnFilters(column),
  );

  $$CategoriesTableFilterComposer get parentId {
    final $$CategoriesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.parentId,
      referencedTable: $db.categories,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CategoriesTableFilterComposer(
            $db: $db,
            $table: $db.categories,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$CustomIconsTableFilterComposer get customIconId {
    final $$CustomIconsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.customIconId,
      referencedTable: $db.customIcons,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CustomIconsTableFilterComposer(
            $db: $db,
            $table: $db.customIcons,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> categoryTemplates(
    Expression<bool> Function($$TransactionTemplatesTableFilterComposer f) f,
  ) {
    final $$TransactionTemplatesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.transactionTemplates,
      getReferencedColumn: (t) => t.categoryId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TransactionTemplatesTableFilterComposer(
            $db: $db,
            $table: $db.transactionTemplates,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> transactionsRefs(
    Expression<bool> Function($$TransactionsTableFilterComposer f) f,
  ) {
    final $$TransactionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.transactions,
      getReferencedColumn: (t) => t.categoryId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TransactionsTableFilterComposer(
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

class $$CategoriesTableOrderingComposer
    extends Composer<_$AppDatabase, $CategoriesTable> {
  $$CategoriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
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

  ColumnOrderings<int> get colorRgb => $composableBuilder(
    column: $table.colorRgb,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get hidden => $composableBuilder(
    column: $table.hidden,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get builtinIconKey => $composableBuilder(
    column: $table.builtinIconKey,
    builder: (column) => ColumnOrderings(column),
  );

  $$CategoriesTableOrderingComposer get parentId {
    final $$CategoriesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.parentId,
      referencedTable: $db.categories,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CategoriesTableOrderingComposer(
            $db: $db,
            $table: $db.categories,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$CustomIconsTableOrderingComposer get customIconId {
    final $$CustomIconsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.customIconId,
      referencedTable: $db.customIcons,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CustomIconsTableOrderingComposer(
            $db: $db,
            $table: $db.customIcons,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$CategoriesTableAnnotationComposer
    extends Composer<_$AppDatabase, $CategoriesTable> {
  $$CategoriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get nameKey =>
      $composableBuilder(column: $table.nameKey, builder: (column) => column);

  GeneratedColumn<int> get colorRgb =>
      $composableBuilder(column: $table.colorRgb, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<bool> get hidden =>
      $composableBuilder(column: $table.hidden, builder: (column) => column);

  GeneratedColumn<String> get builtinIconKey => $composableBuilder(
    column: $table.builtinIconKey,
    builder: (column) => column,
  );

  $$CategoriesTableAnnotationComposer get parentId {
    final $$CategoriesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.parentId,
      referencedTable: $db.categories,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CategoriesTableAnnotationComposer(
            $db: $db,
            $table: $db.categories,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$CustomIconsTableAnnotationComposer get customIconId {
    final $$CustomIconsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.customIconId,
      referencedTable: $db.customIcons,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CustomIconsTableAnnotationComposer(
            $db: $db,
            $table: $db.customIcons,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> categoryTemplates<T extends Object>(
    Expression<T> Function($$TransactionTemplatesTableAnnotationComposer a) f,
  ) {
    final $$TransactionTemplatesTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.transactionTemplates,
          getReferencedColumn: (t) => t.categoryId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$TransactionTemplatesTableAnnotationComposer(
                $db: $db,
                $table: $db.transactionTemplates,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }

  Expression<T> transactionsRefs<T extends Object>(
    Expression<T> Function($$TransactionsTableAnnotationComposer a) f,
  ) {
    final $$TransactionsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.transactions,
      getReferencedColumn: (t) => t.categoryId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TransactionsTableAnnotationComposer(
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

class $$CategoriesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $CategoriesTable,
          CategoryRow,
          $$CategoriesTableFilterComposer,
          $$CategoriesTableOrderingComposer,
          $$CategoriesTableAnnotationComposer,
          $$CategoriesTableCreateCompanionBuilder,
          $$CategoriesTableUpdateCompanionBuilder,
          (CategoryRow, $$CategoriesTableReferences),
          CategoryRow,
          PrefetchHooks Function({
            bool parentId,
            bool customIconId,
            bool categoryTemplates,
            bool transactionsRefs,
          })
        > {
  $$CategoriesTableTableManager(_$AppDatabase db, $CategoriesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CategoriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CategoriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CategoriesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int?> parentId = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> nameKey = const Value.absent(),
                Value<int> colorRgb = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<bool> hidden = const Value.absent(),
                Value<String?> builtinIconKey = const Value.absent(),
                Value<int?> customIconId = const Value.absent(),
              }) => CategoriesCompanion(
                id: id,
                parentId: parentId,
                kind: kind,
                name: name,
                nameKey: nameKey,
                colorRgb: colorRgb,
                sortOrder: sortOrder,
                hidden: hidden,
                builtinIconKey: builtinIconKey,
                customIconId: customIconId,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int?> parentId = const Value.absent(),
                required String kind,
                required String name,
                required String nameKey,
                required int colorRgb,
                required int sortOrder,
                Value<bool> hidden = const Value.absent(),
                Value<String?> builtinIconKey = const Value.absent(),
                Value<int?> customIconId = const Value.absent(),
              }) => CategoriesCompanion.insert(
                id: id,
                parentId: parentId,
                kind: kind,
                name: name,
                nameKey: nameKey,
                colorRgb: colorRgb,
                sortOrder: sortOrder,
                hidden: hidden,
                builtinIconKey: builtinIconKey,
                customIconId: customIconId,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CategoriesTable, CategoryRow>(table),
                  $$CategoriesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                parentId = false,
                customIconId = false,
                categoryTemplates = false,
                transactionsRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (categoryTemplates) db.transactionTemplates,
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
                        if (parentId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.parentId,
                            referencedTable: $$CategoriesTableReferences
                                ._parentIdTable(db),
                            referencedColumn: $$CategoriesTableReferences
                                ._parentIdTable(db)
                                .id,
                          ) as T;
                        }
                        if (customIconId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.customIconId,
                            referencedTable: $$CategoriesTableReferences
                                ._customIconIdTable(db),
                            referencedColumn: $$CategoriesTableReferences
                                ._customIconIdTable(db)
                                .id,
                          ) as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (categoryTemplates)
                        await $_getPrefetchedDataByColumns<
                          CategoryRow,
                          $CategoriesTable,
                          TransactionTemplateRow,
                          $TransactionTemplatesTable
                        >(
                          currentTable: table,
                          referencedTable: $$CategoriesTableReferences
                              ._categoryTemplatesTable(db),
                          managerFromTypedResult: (p0) =>
                              $$CategoriesTableReferences(
                                db,
                                table,
                                p0,
                              ).categoryTemplates,
                          currentColumn: 'id',
                          referencedColumn: 'category_id',
                          typedResults: items,
                        ),
                      if (transactionsRefs)
                        await $_getPrefetchedDataByColumns<
                          CategoryRow,
                          $CategoriesTable,
                          TransactionRow,
                          $TransactionsTable
                        >(
                          currentTable: table,
                          referencedTable: $$CategoriesTableReferences
                              ._transactionsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$CategoriesTableReferences(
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

typedef $$CategoriesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $CategoriesTable,
      CategoryRow,
      $$CategoriesTableFilterComposer,
      $$CategoriesTableOrderingComposer,
      $$CategoriesTableAnnotationComposer,
      $$CategoriesTableCreateCompanionBuilder,
      $$CategoriesTableUpdateCompanionBuilder,
      (CategoryRow, $$CategoriesTableReferences),
      CategoryRow,
      PrefetchHooks Function({
        bool parentId,
        bool customIconId,
        bool categoryTemplates,
        bool transactionsRefs,
      })
    >;
typedef $$TransactionTemplatesTableCreateCompanionBuilder =
    TransactionTemplatesCompanion Function({
      Value<int> id,
      required String name,
      required String kind,
      required int sourceAccountId,
      required int amountMinor,
      Value<int?> destinationAccountId,
      Value<int?> destinationAmountMinor,
      required int categoryId,
      Value<String> note,
      Value<bool> hidden,
      required int sortOrder,
    });
typedef $$TransactionTemplatesTableUpdateCompanionBuilder =
    TransactionTemplatesCompanion Function({
      Value<int> id,
      Value<String> name,
      Value<String> kind,
      Value<int> sourceAccountId,
      Value<int> amountMinor,
      Value<int?> destinationAccountId,
      Value<int?> destinationAmountMinor,
      Value<int> categoryId,
      Value<String> note,
      Value<bool> hidden,
      Value<int> sortOrder,
    });

final class $$TransactionTemplatesTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $TransactionTemplatesTable,
          TransactionTemplateRow
        > {
  $$TransactionTemplatesTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $AccountsTable _sourceAccountIdTable(_$AppDatabase db) => db.accounts
      .createAlias('transaction_templates__source_account_id__accounts__id');

  $$AccountsTableProcessedTableManager get sourceAccountId {
    final $_column = $_itemColumn<int>('source_account_id')!;

    final manager = $$AccountsTableTableManager(
      $_db,
      $_db.accounts,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_sourceAccountIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $AccountsTable _destinationAccountIdTable(_$AppDatabase db) =>
      db.accounts.createAlias(
        'transaction_templates__destination_account_id__accounts__id',
      );

  $$AccountsTableProcessedTableManager? get destinationAccountId {
    final $_column = $_itemColumn<int>('destination_account_id');
    if ($_column == null) return null;
    final manager = $$AccountsTableTableManager(
      $_db,
      $_db.accounts,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(
      _destinationAccountIdTable($_db),
    );
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $CategoriesTable _categoryIdTable(_$AppDatabase db) => db.categories
      .createAlias('transaction_templates__category_id__categories__id');

  $$CategoriesTableProcessedTableManager get categoryId {
    final $_column = $_itemColumn<int>('category_id')!;

    final manager = $$CategoriesTableTableManager(
      $_db,
      $_db.categories,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_categoryIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<$ScheduledPlansTable, List<ScheduledPlanRow>>
  _scheduledPlansRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.scheduledPlans,
    aliasName: 'transaction_templates__id__scheduled_plans__template_id',
  );

  $$ScheduledPlansTableProcessedTableManager get scheduledPlansRefs {
    final manager = $$ScheduledPlansTableTableManager(
      $_db,
      $_db.scheduledPlans,
    ).filter((f) => f.templateId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_scheduledPlansRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$TemplateTagsTable, List<TemplateTagRow>>
  _templateTagsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.templateTags,
    aliasName: 'transaction_templates__id__template_tags__template_id',
  );

  $$TemplateTagsTableProcessedTableManager get templateTagsRefs {
    final manager = $$TemplateTagsTableTableManager(
      $_db,
      $_db.templateTags,
    ).filter((f) => f.templateId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_templateTagsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$TransactionTemplatesTableFilterComposer
    extends Composer<_$AppDatabase, $TransactionTemplatesTable> {
  $$TransactionTemplatesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get amountMinor => $composableBuilder(
    column: $table.amountMinor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get destinationAmountMinor => $composableBuilder(
    column: $table.destinationAmountMinor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get hidden => $composableBuilder(
    column: $table.hidden,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  $$AccountsTableFilterComposer get sourceAccountId {
    final $$AccountsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.sourceAccountId,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableFilterComposer(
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

  $$AccountsTableFilterComposer get destinationAccountId {
    final $$AccountsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.destinationAccountId,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableFilterComposer(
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

  $$CategoriesTableFilterComposer get categoryId {
    final $$CategoriesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.categoryId,
      referencedTable: $db.categories,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CategoriesTableFilterComposer(
            $db: $db,
            $table: $db.categories,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> scheduledPlansRefs(
    Expression<bool> Function($$ScheduledPlansTableFilterComposer f) f,
  ) {
    final $$ScheduledPlansTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.scheduledPlans,
      getReferencedColumn: (t) => t.templateId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ScheduledPlansTableFilterComposer(
            $db: $db,
            $table: $db.scheduledPlans,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> templateTagsRefs(
    Expression<bool> Function($$TemplateTagsTableFilterComposer f) f,
  ) {
    final $$TemplateTagsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.templateTags,
      getReferencedColumn: (t) => t.templateId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TemplateTagsTableFilterComposer(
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

class $$TransactionTemplatesTableOrderingComposer
    extends Composer<_$AppDatabase, $TransactionTemplatesTable> {
  $$TransactionTemplatesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get amountMinor => $composableBuilder(
    column: $table.amountMinor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get destinationAmountMinor => $composableBuilder(
    column: $table.destinationAmountMinor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get hidden => $composableBuilder(
    column: $table.hidden,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  $$AccountsTableOrderingComposer get sourceAccountId {
    final $$AccountsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.sourceAccountId,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableOrderingComposer(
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

  $$AccountsTableOrderingComposer get destinationAccountId {
    final $$AccountsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.destinationAccountId,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableOrderingComposer(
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

  $$CategoriesTableOrderingComposer get categoryId {
    final $$CategoriesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.categoryId,
      referencedTable: $db.categories,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CategoriesTableOrderingComposer(
            $db: $db,
            $table: $db.categories,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$TransactionTemplatesTableAnnotationComposer
    extends Composer<_$AppDatabase, $TransactionTemplatesTable> {
  $$TransactionTemplatesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<int> get amountMinor => $composableBuilder(
    column: $table.amountMinor,
    builder: (column) => column,
  );

  GeneratedColumn<int> get destinationAmountMinor => $composableBuilder(
    column: $table.destinationAmountMinor,
    builder: (column) => column,
  );

  GeneratedColumn<String> get note =>
      $composableBuilder(column: $table.note, builder: (column) => column);

  GeneratedColumn<bool> get hidden =>
      $composableBuilder(column: $table.hidden, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  $$AccountsTableAnnotationComposer get sourceAccountId {
    final $$AccountsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.sourceAccountId,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableAnnotationComposer(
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

  $$AccountsTableAnnotationComposer get destinationAccountId {
    final $$AccountsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.destinationAccountId,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableAnnotationComposer(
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

  $$CategoriesTableAnnotationComposer get categoryId {
    final $$CategoriesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.categoryId,
      referencedTable: $db.categories,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CategoriesTableAnnotationComposer(
            $db: $db,
            $table: $db.categories,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> scheduledPlansRefs<T extends Object>(
    Expression<T> Function($$ScheduledPlansTableAnnotationComposer a) f,
  ) {
    final $$ScheduledPlansTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.scheduledPlans,
      getReferencedColumn: (t) => t.templateId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ScheduledPlansTableAnnotationComposer(
            $db: $db,
            $table: $db.scheduledPlans,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> templateTagsRefs<T extends Object>(
    Expression<T> Function($$TemplateTagsTableAnnotationComposer a) f,
  ) {
    final $$TemplateTagsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.templateTags,
      getReferencedColumn: (t) => t.templateId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TemplateTagsTableAnnotationComposer(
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

class $$TransactionTemplatesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $TransactionTemplatesTable,
          TransactionTemplateRow,
          $$TransactionTemplatesTableFilterComposer,
          $$TransactionTemplatesTableOrderingComposer,
          $$TransactionTemplatesTableAnnotationComposer,
          $$TransactionTemplatesTableCreateCompanionBuilder,
          $$TransactionTemplatesTableUpdateCompanionBuilder,
          (TransactionTemplateRow, $$TransactionTemplatesTableReferences),
          TransactionTemplateRow,
          PrefetchHooks Function({
            bool sourceAccountId,
            bool destinationAccountId,
            bool categoryId,
            bool scheduledPlansRefs,
            bool templateTagsRefs,
          })
        > {
  $$TransactionTemplatesTableTableManager(
    _$AppDatabase db,
    $TransactionTemplatesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TransactionTemplatesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TransactionTemplatesTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$TransactionTemplatesTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<int> sourceAccountId = const Value.absent(),
                Value<int> amountMinor = const Value.absent(),
                Value<int?> destinationAccountId = const Value.absent(),
                Value<int?> destinationAmountMinor = const Value.absent(),
                Value<int> categoryId = const Value.absent(),
                Value<String> note = const Value.absent(),
                Value<bool> hidden = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
              }) => TransactionTemplatesCompanion(
                id: id,
                name: name,
                kind: kind,
                sourceAccountId: sourceAccountId,
                amountMinor: amountMinor,
                destinationAccountId: destinationAccountId,
                destinationAmountMinor: destinationAmountMinor,
                categoryId: categoryId,
                note: note,
                hidden: hidden,
                sortOrder: sortOrder,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String name,
                required String kind,
                required int sourceAccountId,
                required int amountMinor,
                Value<int?> destinationAccountId = const Value.absent(),
                Value<int?> destinationAmountMinor = const Value.absent(),
                required int categoryId,
                Value<String> note = const Value.absent(),
                Value<bool> hidden = const Value.absent(),
                required int sortOrder,
              }) => TransactionTemplatesCompanion.insert(
                id: id,
                name: name,
                kind: kind,
                sourceAccountId: sourceAccountId,
                amountMinor: amountMinor,
                destinationAccountId: destinationAccountId,
                destinationAmountMinor: destinationAmountMinor,
                categoryId: categoryId,
                note: note,
                hidden: hidden,
                sortOrder: sortOrder,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    $TransactionTemplatesTable,
                    TransactionTemplateRow
                  >(table),
                  $$TransactionTemplatesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                sourceAccountId = false,
                destinationAccountId = false,
                categoryId = false,
                scheduledPlansRefs = false,
                templateTagsRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (scheduledPlansRefs) db.scheduledPlans,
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
                        if (sourceAccountId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.sourceAccountId,
                            referencedTable:
                                $$TransactionTemplatesTableReferences
                                    ._sourceAccountIdTable(db),
                            referencedColumn:
                                $$TransactionTemplatesTableReferences
                                    ._sourceAccountIdTable(db)
                                    .id,
                          ) as T;
                        }
                        if (destinationAccountId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.destinationAccountId,
                            referencedTable:
                                $$TransactionTemplatesTableReferences
                                    ._destinationAccountIdTable(db),
                            referencedColumn:
                                $$TransactionTemplatesTableReferences
                                    ._destinationAccountIdTable(db)
                                    .id,
                          ) as T;
                        }
                        if (categoryId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.categoryId,
                            referencedTable:
                                $$TransactionTemplatesTableReferences
                                    ._categoryIdTable(db),
                            referencedColumn:
                                $$TransactionTemplatesTableReferences
                                    ._categoryIdTable(db)
                                    .id,
                          ) as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (scheduledPlansRefs)
                        await $_getPrefetchedDataByColumns<
                          TransactionTemplateRow,
                          $TransactionTemplatesTable,
                          ScheduledPlanRow,
                          $ScheduledPlansTable
                        >(
                          currentTable: table,
                          referencedTable: $$TransactionTemplatesTableReferences
                              ._scheduledPlansRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$TransactionTemplatesTableReferences(
                                db,
                                table,
                                p0,
                              ).scheduledPlansRefs,
                          currentColumn: 'id',
                          referencedColumn: 'template_id',
                          typedResults: items,
                        ),
                      if (templateTagsRefs)
                        await $_getPrefetchedDataByColumns<
                          TransactionTemplateRow,
                          $TransactionTemplatesTable,
                          TemplateTagRow,
                          $TemplateTagsTable
                        >(
                          currentTable: table,
                          referencedTable: $$TransactionTemplatesTableReferences
                              ._templateTagsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$TransactionTemplatesTableReferences(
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

typedef $$TransactionTemplatesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $TransactionTemplatesTable,
      TransactionTemplateRow,
      $$TransactionTemplatesTableFilterComposer,
      $$TransactionTemplatesTableOrderingComposer,
      $$TransactionTemplatesTableAnnotationComposer,
      $$TransactionTemplatesTableCreateCompanionBuilder,
      $$TransactionTemplatesTableUpdateCompanionBuilder,
      (TransactionTemplateRow, $$TransactionTemplatesTableReferences),
      TransactionTemplateRow,
      PrefetchHooks Function({
        bool sourceAccountId,
        bool destinationAccountId,
        bool categoryId,
        bool scheduledPlansRefs,
        bool templateTagsRefs,
      })
    >;
typedef $$ScheduledPlansTableCreateCompanionBuilder =
    ScheduledPlansCompanion Function({
      Value<int> id,
      Value<int?> templateId,
      required String timezoneId,
      required String startDate,
      Value<String?> endDate,
      required int localMinuteOfDay,
      required String frequency,
      Value<int?> intervalDays,
      Value<bool> paused,
      required int nextScanFromMs,
      Value<int?> deletedAtMs,
      required int createdAtMs,
      required int updatedAtMs,
    });
typedef $$ScheduledPlansTableUpdateCompanionBuilder =
    ScheduledPlansCompanion Function({
      Value<int> id,
      Value<int?> templateId,
      Value<String> timezoneId,
      Value<String> startDate,
      Value<String?> endDate,
      Value<int> localMinuteOfDay,
      Value<String> frequency,
      Value<int?> intervalDays,
      Value<bool> paused,
      Value<int> nextScanFromMs,
      Value<int?> deletedAtMs,
      Value<int> createdAtMs,
      Value<int> updatedAtMs,
    });

final class $$ScheduledPlansTableReferences
    extends
        BaseReferences<_$AppDatabase, $ScheduledPlansTable, ScheduledPlanRow> {
  $$ScheduledPlansTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $TransactionTemplatesTable _templateIdTable(_$AppDatabase db) => db
      .transactionTemplates
      .createAlias('scheduled_plans__template_id__transaction_templates__id');

  $$TransactionTemplatesTableProcessedTableManager? get templateId {
    final $_column = $_itemColumn<int>('template_id');
    if ($_column == null) return null;
    final manager = $$TransactionTemplatesTableTableManager(
      $_db,
      $_db.transactionTemplates,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_templateIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<
    $ScheduledOccurrencesTable,
    List<ScheduledOccurrenceRow>
  >
  _scheduledOccurrencesRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.scheduledOccurrences,
        aliasName: 'scheduled_plans__id__scheduled_occurrences__plan_id',
      );

  $$ScheduledOccurrencesTableProcessedTableManager
  get scheduledOccurrencesRefs {
    final manager = $$ScheduledOccurrencesTableTableManager(
      $_db,
      $_db.scheduledOccurrences,
    ).filter((f) => f.planId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _scheduledOccurrencesRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<
    $ScheduledPlanRuleValuesTable,
    List<ScheduledPlanRuleValueRow>
  >
  _scheduledPlanRuleValuesRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.scheduledPlanRuleValues,
        aliasName: 'scheduled_plans__id__scheduled_plan_rule_values__plan_id',
      );

  $$ScheduledPlanRuleValuesTableProcessedTableManager
  get scheduledPlanRuleValuesRefs {
    final manager = $$ScheduledPlanRuleValuesTableTableManager(
      $_db,
      $_db.scheduledPlanRuleValues,
    ).filter((f) => f.planId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _scheduledPlanRuleValuesRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$ScheduledPlansTableFilterComposer
    extends Composer<_$AppDatabase, $ScheduledPlansTable> {
  $$ScheduledPlansTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get timezoneId => $composableBuilder(
    column: $table.timezoneId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get startDate => $composableBuilder(
    column: $table.startDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get endDate => $composableBuilder(
    column: $table.endDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get localMinuteOfDay => $composableBuilder(
    column: $table.localMinuteOfDay,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get frequency => $composableBuilder(
    column: $table.frequency,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get intervalDays => $composableBuilder(
    column: $table.intervalDays,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get paused => $composableBuilder(
    column: $table.paused,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get nextScanFromMs => $composableBuilder(
    column: $table.nextScanFromMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAtMs => $composableBuilder(
    column: $table.deletedAtMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAtMs => $composableBuilder(
    column: $table.createdAtMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAtMs => $composableBuilder(
    column: $table.updatedAtMs,
    builder: (column) => ColumnFilters(column),
  );

  $$TransactionTemplatesTableFilterComposer get templateId {
    final $$TransactionTemplatesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.templateId,
      referencedTable: $db.transactionTemplates,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TransactionTemplatesTableFilterComposer(
            $db: $db,
            $table: $db.transactionTemplates,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> scheduledOccurrencesRefs(
    Expression<bool> Function($$ScheduledOccurrencesTableFilterComposer f) f,
  ) {
    final $$ScheduledOccurrencesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.scheduledOccurrences,
      getReferencedColumn: (t) => t.planId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ScheduledOccurrencesTableFilterComposer(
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

  Expression<bool> scheduledPlanRuleValuesRefs(
    Expression<bool> Function($$ScheduledPlanRuleValuesTableFilterComposer f) f,
  ) {
    final $$ScheduledPlanRuleValuesTableFilterComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.scheduledPlanRuleValues,
          getReferencedColumn: (t) => t.planId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$ScheduledPlanRuleValuesTableFilterComposer(
                $db: $db,
                $table: $db.scheduledPlanRuleValues,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }
}

class $$ScheduledPlansTableOrderingComposer
    extends Composer<_$AppDatabase, $ScheduledPlansTable> {
  $$ScheduledPlansTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get timezoneId => $composableBuilder(
    column: $table.timezoneId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get startDate => $composableBuilder(
    column: $table.startDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get endDate => $composableBuilder(
    column: $table.endDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get localMinuteOfDay => $composableBuilder(
    column: $table.localMinuteOfDay,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get frequency => $composableBuilder(
    column: $table.frequency,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get intervalDays => $composableBuilder(
    column: $table.intervalDays,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get paused => $composableBuilder(
    column: $table.paused,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get nextScanFromMs => $composableBuilder(
    column: $table.nextScanFromMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAtMs => $composableBuilder(
    column: $table.deletedAtMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAtMs => $composableBuilder(
    column: $table.createdAtMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAtMs => $composableBuilder(
    column: $table.updatedAtMs,
    builder: (column) => ColumnOrderings(column),
  );

  $$TransactionTemplatesTableOrderingComposer get templateId {
    final $$TransactionTemplatesTableOrderingComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.templateId,
          referencedTable: $db.transactionTemplates,
          getReferencedColumn: (t) => t.id,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$TransactionTemplatesTableOrderingComposer(
                $db: $db,
                $table: $db.transactionTemplates,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return composer;
  }
}

class $$ScheduledPlansTableAnnotationComposer
    extends Composer<_$AppDatabase, $ScheduledPlansTable> {
  $$ScheduledPlansTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get timezoneId => $composableBuilder(
    column: $table.timezoneId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get startDate =>
      $composableBuilder(column: $table.startDate, builder: (column) => column);

  GeneratedColumn<String> get endDate =>
      $composableBuilder(column: $table.endDate, builder: (column) => column);

  GeneratedColumn<int> get localMinuteOfDay => $composableBuilder(
    column: $table.localMinuteOfDay,
    builder: (column) => column,
  );

  GeneratedColumn<String> get frequency =>
      $composableBuilder(column: $table.frequency, builder: (column) => column);

  GeneratedColumn<int> get intervalDays => $composableBuilder(
    column: $table.intervalDays,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get paused =>
      $composableBuilder(column: $table.paused, builder: (column) => column);

  GeneratedColumn<int> get nextScanFromMs => $composableBuilder(
    column: $table.nextScanFromMs,
    builder: (column) => column,
  );

  GeneratedColumn<int> get deletedAtMs => $composableBuilder(
    column: $table.deletedAtMs,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAtMs => $composableBuilder(
    column: $table.createdAtMs,
    builder: (column) => column,
  );

  GeneratedColumn<int> get updatedAtMs => $composableBuilder(
    column: $table.updatedAtMs,
    builder: (column) => column,
  );

  $$TransactionTemplatesTableAnnotationComposer get templateId {
    final $$TransactionTemplatesTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.templateId,
          referencedTable: $db.transactionTemplates,
          getReferencedColumn: (t) => t.id,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$TransactionTemplatesTableAnnotationComposer(
                $db: $db,
                $table: $db.transactionTemplates,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return composer;
  }

  Expression<T> scheduledOccurrencesRefs<T extends Object>(
    Expression<T> Function($$ScheduledOccurrencesTableAnnotationComposer a) f,
  ) {
    final $$ScheduledOccurrencesTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.scheduledOccurrences,
          getReferencedColumn: (t) => t.planId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$ScheduledOccurrencesTableAnnotationComposer(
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

  Expression<T> scheduledPlanRuleValuesRefs<T extends Object>(
    Expression<T> Function($$ScheduledPlanRuleValuesTableAnnotationComposer a)
    f,
  ) {
    final $$ScheduledPlanRuleValuesTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.scheduledPlanRuleValues,
          getReferencedColumn: (t) => t.planId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$ScheduledPlanRuleValuesTableAnnotationComposer(
                $db: $db,
                $table: $db.scheduledPlanRuleValues,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }
}

class $$ScheduledPlansTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ScheduledPlansTable,
          ScheduledPlanRow,
          $$ScheduledPlansTableFilterComposer,
          $$ScheduledPlansTableOrderingComposer,
          $$ScheduledPlansTableAnnotationComposer,
          $$ScheduledPlansTableCreateCompanionBuilder,
          $$ScheduledPlansTableUpdateCompanionBuilder,
          (ScheduledPlanRow, $$ScheduledPlansTableReferences),
          ScheduledPlanRow,
          PrefetchHooks Function({
            bool templateId,
            bool scheduledOccurrencesRefs,
            bool scheduledPlanRuleValuesRefs,
          })
        > {
  $$ScheduledPlansTableTableManager(
    _$AppDatabase db,
    $ScheduledPlansTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ScheduledPlansTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ScheduledPlansTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ScheduledPlansTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int?> templateId = const Value.absent(),
                Value<String> timezoneId = const Value.absent(),
                Value<String> startDate = const Value.absent(),
                Value<String?> endDate = const Value.absent(),
                Value<int> localMinuteOfDay = const Value.absent(),
                Value<String> frequency = const Value.absent(),
                Value<int?> intervalDays = const Value.absent(),
                Value<bool> paused = const Value.absent(),
                Value<int> nextScanFromMs = const Value.absent(),
                Value<int?> deletedAtMs = const Value.absent(),
                Value<int> createdAtMs = const Value.absent(),
                Value<int> updatedAtMs = const Value.absent(),
              }) => ScheduledPlansCompanion(
                id: id,
                templateId: templateId,
                timezoneId: timezoneId,
                startDate: startDate,
                endDate: endDate,
                localMinuteOfDay: localMinuteOfDay,
                frequency: frequency,
                intervalDays: intervalDays,
                paused: paused,
                nextScanFromMs: nextScanFromMs,
                deletedAtMs: deletedAtMs,
                createdAtMs: createdAtMs,
                updatedAtMs: updatedAtMs,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int?> templateId = const Value.absent(),
                required String timezoneId,
                required String startDate,
                Value<String?> endDate = const Value.absent(),
                required int localMinuteOfDay,
                required String frequency,
                Value<int?> intervalDays = const Value.absent(),
                Value<bool> paused = const Value.absent(),
                required int nextScanFromMs,
                Value<int?> deletedAtMs = const Value.absent(),
                required int createdAtMs,
                required int updatedAtMs,
              }) => ScheduledPlansCompanion.insert(
                id: id,
                templateId: templateId,
                timezoneId: timezoneId,
                startDate: startDate,
                endDate: endDate,
                localMinuteOfDay: localMinuteOfDay,
                frequency: frequency,
                intervalDays: intervalDays,
                paused: paused,
                nextScanFromMs: nextScanFromMs,
                deletedAtMs: deletedAtMs,
                createdAtMs: createdAtMs,
                updatedAtMs: updatedAtMs,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ScheduledPlansTable, ScheduledPlanRow>(table),
                  $$ScheduledPlansTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                templateId = false,
                scheduledOccurrencesRefs = false,
                scheduledPlanRuleValuesRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (scheduledOccurrencesRefs) db.scheduledOccurrences,
                    if (scheduledPlanRuleValuesRefs) db.scheduledPlanRuleValues,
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
                            referencedTable: $$ScheduledPlansTableReferences
                                ._templateIdTable(db),
                            referencedColumn: $$ScheduledPlansTableReferences
                                ._templateIdTable(db)
                                .id,
                          ) as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (scheduledOccurrencesRefs)
                        await $_getPrefetchedDataByColumns<
                          ScheduledPlanRow,
                          $ScheduledPlansTable,
                          ScheduledOccurrenceRow,
                          $ScheduledOccurrencesTable
                        >(
                          currentTable: table,
                          referencedTable: $$ScheduledPlansTableReferences
                              ._scheduledOccurrencesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ScheduledPlansTableReferences(
                                db,
                                table,
                                p0,
                              ).scheduledOccurrencesRefs,
                          currentColumn: 'id',
                          referencedColumn: 'plan_id',
                          typedResults: items,
                        ),
                      if (scheduledPlanRuleValuesRefs)
                        await $_getPrefetchedDataByColumns<
                          ScheduledPlanRow,
                          $ScheduledPlansTable,
                          ScheduledPlanRuleValueRow,
                          $ScheduledPlanRuleValuesTable
                        >(
                          currentTable: table,
                          referencedTable: $$ScheduledPlansTableReferences
                              ._scheduledPlanRuleValuesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ScheduledPlansTableReferences(
                                db,
                                table,
                                p0,
                              ).scheduledPlanRuleValuesRefs,
                          currentColumn: 'id',
                          referencedColumn: 'plan_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$ScheduledPlansTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ScheduledPlansTable,
      ScheduledPlanRow,
      $$ScheduledPlansTableFilterComposer,
      $$ScheduledPlansTableOrderingComposer,
      $$ScheduledPlansTableAnnotationComposer,
      $$ScheduledPlansTableCreateCompanionBuilder,
      $$ScheduledPlansTableUpdateCompanionBuilder,
      (ScheduledPlanRow, $$ScheduledPlansTableReferences),
      ScheduledPlanRow,
      PrefetchHooks Function({
        bool templateId,
        bool scheduledOccurrencesRefs,
        bool scheduledPlanRuleValuesRefs,
      })
    >;
typedef $$ScheduledOccurrencesTableCreateCompanionBuilder =
    ScheduledOccurrencesCompanion Function({
      Value<int> id,
      required int planId,
      required String scheduledLocalDate,
      required String timezoneId,
      required int actualOccurredAtMs,
      required String actualLocalDate,
      required int utcOffsetMinutes,
      required String status,
      Value<String?> skipReason,
      required String planName,
      required String kind,
      required int sourceAccountId,
      required int amountMinor,
      required String currencyCode,
      Value<int?> destinationAccountId,
      Value<int?> destinationAmountMinor,
      Value<String?> destinationCurrencyCode,
      Value<int?> categoryId,
      Value<String> note,
      Value<String> tagIdsJson,
      Value<String?> failureCode,
      Value<String?> failureField,
      Value<String?> failureMessage,
      required int createdAtMs,
      required int updatedAtMs,
    });
typedef $$ScheduledOccurrencesTableUpdateCompanionBuilder =
    ScheduledOccurrencesCompanion Function({
      Value<int> id,
      Value<int> planId,
      Value<String> scheduledLocalDate,
      Value<String> timezoneId,
      Value<int> actualOccurredAtMs,
      Value<String> actualLocalDate,
      Value<int> utcOffsetMinutes,
      Value<String> status,
      Value<String?> skipReason,
      Value<String> planName,
      Value<String> kind,
      Value<int> sourceAccountId,
      Value<int> amountMinor,
      Value<String> currencyCode,
      Value<int?> destinationAccountId,
      Value<int?> destinationAmountMinor,
      Value<String?> destinationCurrencyCode,
      Value<int?> categoryId,
      Value<String> note,
      Value<String> tagIdsJson,
      Value<String?> failureCode,
      Value<String?> failureField,
      Value<String?> failureMessage,
      Value<int> createdAtMs,
      Value<int> updatedAtMs,
    });

final class $$ScheduledOccurrencesTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $ScheduledOccurrencesTable,
          ScheduledOccurrenceRow
        > {
  $$ScheduledOccurrencesTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $ScheduledPlansTable _planIdTable(_$AppDatabase db) => db
      .scheduledPlans
      .createAlias('scheduled_occurrences__plan_id__scheduled_plans__id');

  $$ScheduledPlansTableProcessedTableManager get planId {
    final $_column = $_itemColumn<int>('plan_id')!;

    final manager = $$ScheduledPlansTableTableManager(
      $_db,
      $_db.scheduledPlans,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_planIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<$TransactionsTable, List<TransactionRow>>
  _scheduledTransactionsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.transactions,
        aliasName:
            'scheduled_occurrences__id__transactions__schedule_occurrence_id',
      );

  $$TransactionsTableProcessedTableManager get scheduledTransactions {
    final manager = $$TransactionsTableTableManager($_db, $_db.transactions)
        .filter(
          (f) => f.scheduleOccurrenceId.id.sqlEquals($_itemColumn<int>('id')!),
        );

    final cache = $_typedResult.readTableOrNull(
      _scheduledTransactionsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$ScheduledOccurrencesTableFilterComposer
    extends Composer<_$AppDatabase, $ScheduledOccurrencesTable> {
  $$ScheduledOccurrencesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get scheduledLocalDate => $composableBuilder(
    column: $table.scheduledLocalDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get timezoneId => $composableBuilder(
    column: $table.timezoneId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get actualOccurredAtMs => $composableBuilder(
    column: $table.actualOccurredAtMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get actualLocalDate => $composableBuilder(
    column: $table.actualLocalDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get utcOffsetMinutes => $composableBuilder(
    column: $table.utcOffsetMinutes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get skipReason => $composableBuilder(
    column: $table.skipReason,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get planName => $composableBuilder(
    column: $table.planName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sourceAccountId => $composableBuilder(
    column: $table.sourceAccountId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get amountMinor => $composableBuilder(
    column: $table.amountMinor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get currencyCode => $composableBuilder(
    column: $table.currencyCode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get destinationAccountId => $composableBuilder(
    column: $table.destinationAccountId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get destinationAmountMinor => $composableBuilder(
    column: $table.destinationAmountMinor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get destinationCurrencyCode => $composableBuilder(
    column: $table.destinationCurrencyCode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get categoryId => $composableBuilder(
    column: $table.categoryId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get tagIdsJson => $composableBuilder(
    column: $table.tagIdsJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get failureCode => $composableBuilder(
    column: $table.failureCode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get failureField => $composableBuilder(
    column: $table.failureField,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get failureMessage => $composableBuilder(
    column: $table.failureMessage,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAtMs => $composableBuilder(
    column: $table.createdAtMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAtMs => $composableBuilder(
    column: $table.updatedAtMs,
    builder: (column) => ColumnFilters(column),
  );

  $$ScheduledPlansTableFilterComposer get planId {
    final $$ScheduledPlansTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.planId,
      referencedTable: $db.scheduledPlans,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ScheduledPlansTableFilterComposer(
            $db: $db,
            $table: $db.scheduledPlans,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> scheduledTransactions(
    Expression<bool> Function($$TransactionsTableFilterComposer f) f,
  ) {
    final $$TransactionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.transactions,
      getReferencedColumn: (t) => t.scheduleOccurrenceId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TransactionsTableFilterComposer(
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

class $$ScheduledOccurrencesTableOrderingComposer
    extends Composer<_$AppDatabase, $ScheduledOccurrencesTable> {
  $$ScheduledOccurrencesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get scheduledLocalDate => $composableBuilder(
    column: $table.scheduledLocalDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get timezoneId => $composableBuilder(
    column: $table.timezoneId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get actualOccurredAtMs => $composableBuilder(
    column: $table.actualOccurredAtMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get actualLocalDate => $composableBuilder(
    column: $table.actualLocalDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get utcOffsetMinutes => $composableBuilder(
    column: $table.utcOffsetMinutes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get skipReason => $composableBuilder(
    column: $table.skipReason,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get planName => $composableBuilder(
    column: $table.planName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sourceAccountId => $composableBuilder(
    column: $table.sourceAccountId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get amountMinor => $composableBuilder(
    column: $table.amountMinor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get currencyCode => $composableBuilder(
    column: $table.currencyCode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get destinationAccountId => $composableBuilder(
    column: $table.destinationAccountId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get destinationAmountMinor => $composableBuilder(
    column: $table.destinationAmountMinor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get destinationCurrencyCode => $composableBuilder(
    column: $table.destinationCurrencyCode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get categoryId => $composableBuilder(
    column: $table.categoryId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get tagIdsJson => $composableBuilder(
    column: $table.tagIdsJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get failureCode => $composableBuilder(
    column: $table.failureCode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get failureField => $composableBuilder(
    column: $table.failureField,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get failureMessage => $composableBuilder(
    column: $table.failureMessage,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAtMs => $composableBuilder(
    column: $table.createdAtMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAtMs => $composableBuilder(
    column: $table.updatedAtMs,
    builder: (column) => ColumnOrderings(column),
  );

  $$ScheduledPlansTableOrderingComposer get planId {
    final $$ScheduledPlansTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.planId,
      referencedTable: $db.scheduledPlans,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ScheduledPlansTableOrderingComposer(
            $db: $db,
            $table: $db.scheduledPlans,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ScheduledOccurrencesTableAnnotationComposer
    extends Composer<_$AppDatabase, $ScheduledOccurrencesTable> {
  $$ScheduledOccurrencesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get scheduledLocalDate => $composableBuilder(
    column: $table.scheduledLocalDate,
    builder: (column) => column,
  );

  GeneratedColumn<String> get timezoneId => $composableBuilder(
    column: $table.timezoneId,
    builder: (column) => column,
  );

  GeneratedColumn<int> get actualOccurredAtMs => $composableBuilder(
    column: $table.actualOccurredAtMs,
    builder: (column) => column,
  );

  GeneratedColumn<String> get actualLocalDate => $composableBuilder(
    column: $table.actualLocalDate,
    builder: (column) => column,
  );

  GeneratedColumn<int> get utcOffsetMinutes => $composableBuilder(
    column: $table.utcOffsetMinutes,
    builder: (column) => column,
  );

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<String> get skipReason => $composableBuilder(
    column: $table.skipReason,
    builder: (column) => column,
  );

  GeneratedColumn<String> get planName =>
      $composableBuilder(column: $table.planName, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<int> get sourceAccountId => $composableBuilder(
    column: $table.sourceAccountId,
    builder: (column) => column,
  );

  GeneratedColumn<int> get amountMinor => $composableBuilder(
    column: $table.amountMinor,
    builder: (column) => column,
  );

  GeneratedColumn<String> get currencyCode => $composableBuilder(
    column: $table.currencyCode,
    builder: (column) => column,
  );

  GeneratedColumn<int> get destinationAccountId => $composableBuilder(
    column: $table.destinationAccountId,
    builder: (column) => column,
  );

  GeneratedColumn<int> get destinationAmountMinor => $composableBuilder(
    column: $table.destinationAmountMinor,
    builder: (column) => column,
  );

  GeneratedColumn<String> get destinationCurrencyCode => $composableBuilder(
    column: $table.destinationCurrencyCode,
    builder: (column) => column,
  );

  GeneratedColumn<int> get categoryId => $composableBuilder(
    column: $table.categoryId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get note =>
      $composableBuilder(column: $table.note, builder: (column) => column);

  GeneratedColumn<String> get tagIdsJson => $composableBuilder(
    column: $table.tagIdsJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get failureCode => $composableBuilder(
    column: $table.failureCode,
    builder: (column) => column,
  );

  GeneratedColumn<String> get failureField => $composableBuilder(
    column: $table.failureField,
    builder: (column) => column,
  );

  GeneratedColumn<String> get failureMessage => $composableBuilder(
    column: $table.failureMessage,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAtMs => $composableBuilder(
    column: $table.createdAtMs,
    builder: (column) => column,
  );

  GeneratedColumn<int> get updatedAtMs => $composableBuilder(
    column: $table.updatedAtMs,
    builder: (column) => column,
  );

  $$ScheduledPlansTableAnnotationComposer get planId {
    final $$ScheduledPlansTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.planId,
      referencedTable: $db.scheduledPlans,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ScheduledPlansTableAnnotationComposer(
            $db: $db,
            $table: $db.scheduledPlans,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> scheduledTransactions<T extends Object>(
    Expression<T> Function($$TransactionsTableAnnotationComposer a) f,
  ) {
    final $$TransactionsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.transactions,
      getReferencedColumn: (t) => t.scheduleOccurrenceId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TransactionsTableAnnotationComposer(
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

class $$ScheduledOccurrencesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ScheduledOccurrencesTable,
          ScheduledOccurrenceRow,
          $$ScheduledOccurrencesTableFilterComposer,
          $$ScheduledOccurrencesTableOrderingComposer,
          $$ScheduledOccurrencesTableAnnotationComposer,
          $$ScheduledOccurrencesTableCreateCompanionBuilder,
          $$ScheduledOccurrencesTableUpdateCompanionBuilder,
          (ScheduledOccurrenceRow, $$ScheduledOccurrencesTableReferences),
          ScheduledOccurrenceRow,
          PrefetchHooks Function({bool planId, bool scheduledTransactions})
        > {
  $$ScheduledOccurrencesTableTableManager(
    _$AppDatabase db,
    $ScheduledOccurrencesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ScheduledOccurrencesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ScheduledOccurrencesTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$ScheduledOccurrencesTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> planId = const Value.absent(),
                Value<String> scheduledLocalDate = const Value.absent(),
                Value<String> timezoneId = const Value.absent(),
                Value<int> actualOccurredAtMs = const Value.absent(),
                Value<String> actualLocalDate = const Value.absent(),
                Value<int> utcOffsetMinutes = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<String?> skipReason = const Value.absent(),
                Value<String> planName = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<int> sourceAccountId = const Value.absent(),
                Value<int> amountMinor = const Value.absent(),
                Value<String> currencyCode = const Value.absent(),
                Value<int?> destinationAccountId = const Value.absent(),
                Value<int?> destinationAmountMinor = const Value.absent(),
                Value<String?> destinationCurrencyCode = const Value.absent(),
                Value<int?> categoryId = const Value.absent(),
                Value<String> note = const Value.absent(),
                Value<String> tagIdsJson = const Value.absent(),
                Value<String?> failureCode = const Value.absent(),
                Value<String?> failureField = const Value.absent(),
                Value<String?> failureMessage = const Value.absent(),
                Value<int> createdAtMs = const Value.absent(),
                Value<int> updatedAtMs = const Value.absent(),
              }) => ScheduledOccurrencesCompanion(
                id: id,
                planId: planId,
                scheduledLocalDate: scheduledLocalDate,
                timezoneId: timezoneId,
                actualOccurredAtMs: actualOccurredAtMs,
                actualLocalDate: actualLocalDate,
                utcOffsetMinutes: utcOffsetMinutes,
                status: status,
                skipReason: skipReason,
                planName: planName,
                kind: kind,
                sourceAccountId: sourceAccountId,
                amountMinor: amountMinor,
                currencyCode: currencyCode,
                destinationAccountId: destinationAccountId,
                destinationAmountMinor: destinationAmountMinor,
                destinationCurrencyCode: destinationCurrencyCode,
                categoryId: categoryId,
                note: note,
                tagIdsJson: tagIdsJson,
                failureCode: failureCode,
                failureField: failureField,
                failureMessage: failureMessage,
                createdAtMs: createdAtMs,
                updatedAtMs: updatedAtMs,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int planId,
                required String scheduledLocalDate,
                required String timezoneId,
                required int actualOccurredAtMs,
                required String actualLocalDate,
                required int utcOffsetMinutes,
                required String status,
                Value<String?> skipReason = const Value.absent(),
                required String planName,
                required String kind,
                required int sourceAccountId,
                required int amountMinor,
                required String currencyCode,
                Value<int?> destinationAccountId = const Value.absent(),
                Value<int?> destinationAmountMinor = const Value.absent(),
                Value<String?> destinationCurrencyCode = const Value.absent(),
                Value<int?> categoryId = const Value.absent(),
                Value<String> note = const Value.absent(),
                Value<String> tagIdsJson = const Value.absent(),
                Value<String?> failureCode = const Value.absent(),
                Value<String?> failureField = const Value.absent(),
                Value<String?> failureMessage = const Value.absent(),
                required int createdAtMs,
                required int updatedAtMs,
              }) => ScheduledOccurrencesCompanion.insert(
                id: id,
                planId: planId,
                scheduledLocalDate: scheduledLocalDate,
                timezoneId: timezoneId,
                actualOccurredAtMs: actualOccurredAtMs,
                actualLocalDate: actualLocalDate,
                utcOffsetMinutes: utcOffsetMinutes,
                status: status,
                skipReason: skipReason,
                planName: planName,
                kind: kind,
                sourceAccountId: sourceAccountId,
                amountMinor: amountMinor,
                currencyCode: currencyCode,
                destinationAccountId: destinationAccountId,
                destinationAmountMinor: destinationAmountMinor,
                destinationCurrencyCode: destinationCurrencyCode,
                categoryId: categoryId,
                note: note,
                tagIdsJson: tagIdsJson,
                failureCode: failureCode,
                failureField: failureField,
                failureMessage: failureMessage,
                createdAtMs: createdAtMs,
                updatedAtMs: updatedAtMs,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    $ScheduledOccurrencesTable,
                    ScheduledOccurrenceRow
                  >(table),
                  $$ScheduledOccurrencesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({planId = false, scheduledTransactions = false}) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (scheduledTransactions) db.transactions,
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
                        if (planId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.planId,
                            referencedTable:
                                $$ScheduledOccurrencesTableReferences
                                    ._planIdTable(db),
                            referencedColumn:
                                $$ScheduledOccurrencesTableReferences
                                    ._planIdTable(db)
                                    .id,
                          ) as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (scheduledTransactions)
                        await $_getPrefetchedDataByColumns<
                          ScheduledOccurrenceRow,
                          $ScheduledOccurrencesTable,
                          TransactionRow,
                          $TransactionsTable
                        >(
                          currentTable: table,
                          referencedTable: $$ScheduledOccurrencesTableReferences
                              ._scheduledTransactionsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ScheduledOccurrencesTableReferences(
                                db,
                                table,
                                p0,
                              ).scheduledTransactions,
                          currentColumn: 'id',
                          referencedColumn: 'schedule_occurrence_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$ScheduledOccurrencesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ScheduledOccurrencesTable,
      ScheduledOccurrenceRow,
      $$ScheduledOccurrencesTableFilterComposer,
      $$ScheduledOccurrencesTableOrderingComposer,
      $$ScheduledOccurrencesTableAnnotationComposer,
      $$ScheduledOccurrencesTableCreateCompanionBuilder,
      $$ScheduledOccurrencesTableUpdateCompanionBuilder,
      (ScheduledOccurrenceRow, $$ScheduledOccurrencesTableReferences),
      ScheduledOccurrenceRow,
      PrefetchHooks Function({bool planId, bool scheduledTransactions})
    >;
typedef $$TransactionsTableCreateCompanionBuilder =
    TransactionsCompanion Function({
      Value<int> id,
      required String kind,
      required int sourceAccountId,
      required String currencyCode,
      required int amountMinor,
      Value<int?> destinationAccountId,
      Value<String?> destinationCurrencyCode,
      Value<int?> destinationAmountMinor,
      Value<int?> categoryId,
      required int occurredAtMs,
      required String localDate,
      required String timezoneId,
      required int utcOffsetMinutes,
      Value<String> note,
      Value<bool> isOpeningBalance,
      required int createdAtMs,
      required int updatedAtMs,
      Value<int?> scheduleOccurrenceId,
    });
typedef $$TransactionsTableUpdateCompanionBuilder =
    TransactionsCompanion Function({
      Value<int> id,
      Value<String> kind,
      Value<int> sourceAccountId,
      Value<String> currencyCode,
      Value<int> amountMinor,
      Value<int?> destinationAccountId,
      Value<String?> destinationCurrencyCode,
      Value<int?> destinationAmountMinor,
      Value<int?> categoryId,
      Value<int> occurredAtMs,
      Value<String> localDate,
      Value<String> timezoneId,
      Value<int> utcOffsetMinutes,
      Value<String> note,
      Value<bool> isOpeningBalance,
      Value<int> createdAtMs,
      Value<int> updatedAtMs,
      Value<int?> scheduleOccurrenceId,
    });

final class $$TransactionsTableReferences
    extends BaseReferences<_$AppDatabase, $TransactionsTable, TransactionRow> {
  $$TransactionsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $AccountsTable _sourceAccountIdTable(_$AppDatabase db) =>
      db.accounts.createAlias('transactions__source_account_id__accounts__id');

  $$AccountsTableProcessedTableManager get sourceAccountId {
    final $_column = $_itemColumn<int>('source_account_id')!;

    final manager = $$AccountsTableTableManager(
      $_db,
      $_db.accounts,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_sourceAccountIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $CurrenciesTable _currencyCodeTable(_$AppDatabase db) => db.currencies
      .createAlias('transactions__currency_code__currencies__code');

  $$CurrenciesTableProcessedTableManager get currencyCode {
    final $_column = $_itemColumn<String>('currency_code')!;

    final manager = $$CurrenciesTableTableManager(
      $_db,
      $_db.currencies,
    ).filter((f) => f.code.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_currencyCodeTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $AccountsTable _destinationAccountIdTable(_$AppDatabase db) => db
      .accounts
      .createAlias('transactions__destination_account_id__accounts__id');

  $$AccountsTableProcessedTableManager? get destinationAccountId {
    final $_column = $_itemColumn<int>('destination_account_id');
    if ($_column == null) return null;
    final manager = $$AccountsTableTableManager(
      $_db,
      $_db.accounts,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(
      _destinationAccountIdTable($_db),
    );
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $CurrenciesTable _destinationCurrencyCodeTable(_$AppDatabase db) => db
      .currencies
      .createAlias('transactions__destination_currency_code__currencies__code');

  $$CurrenciesTableProcessedTableManager? get destinationCurrencyCode {
    final $_column = $_itemColumn<String>('destination_currency_code');
    if ($_column == null) return null;
    final manager = $$CurrenciesTableTableManager(
      $_db,
      $_db.currencies,
    ).filter((f) => f.code.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(
      _destinationCurrencyCodeTable($_db),
    );
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $CategoriesTable _categoryIdTable(_$AppDatabase db) =>
      db.categories.createAlias('transactions__category_id__categories__id');

  $$CategoriesTableProcessedTableManager? get categoryId {
    final $_column = $_itemColumn<int>('category_id');
    if ($_column == null) return null;
    final manager = $$CategoriesTableTableManager(
      $_db,
      $_db.categories,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_categoryIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $ScheduledOccurrencesTable _scheduleOccurrenceIdTable(
    _$AppDatabase db,
  ) => db.scheduledOccurrences.createAlias(
    'transactions__schedule_occurrence_id__scheduled_occurrences__id',
  );

  $$ScheduledOccurrencesTableProcessedTableManager? get scheduleOccurrenceId {
    final $_column = $_itemColumn<int>('schedule_occurrence_id');
    if ($_column == null) return null;
    final manager = $$ScheduledOccurrencesTableTableManager(
      $_db,
      $_db.scheduledOccurrences,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(
      _scheduleOccurrenceIdTable($_db),
    );
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<$TransactionTagsTable, List<TransactionTagRow>>
  _transactionTagsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.transactionTags,
    aliasName: 'transactions__id__transaction_tags__transaction_id',
  );

  $$TransactionTagsTableProcessedTableManager get transactionTagsRefs {
    final manager = $$TransactionTagsTableTableManager(
      $_db,
      $_db.transactionTags,
    ).filter((f) => f.transactionId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _transactionTagsRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<
    $TransactionAttachmentsTable,
    List<TransactionAttachmentRow>
  >
  _transactionAttachmentsRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.transactionAttachments,
        aliasName: 'transactions__id__transaction_attachments__transaction_id',
      );

  $$TransactionAttachmentsTableProcessedTableManager
  get transactionAttachmentsRefs {
    final manager = $$TransactionAttachmentsTableTableManager(
      $_db,
      $_db.transactionAttachments,
    ).filter((f) => f.transactionId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _transactionAttachmentsRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$TransactionsTableFilterComposer
    extends Composer<_$AppDatabase, $TransactionsTable> {
  $$TransactionsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get amountMinor => $composableBuilder(
    column: $table.amountMinor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get destinationAmountMinor => $composableBuilder(
    column: $table.destinationAmountMinor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get occurredAtMs => $composableBuilder(
    column: $table.occurredAtMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get localDate => $composableBuilder(
    column: $table.localDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get timezoneId => $composableBuilder(
    column: $table.timezoneId,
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

  ColumnFilters<bool> get isOpeningBalance => $composableBuilder(
    column: $table.isOpeningBalance,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAtMs => $composableBuilder(
    column: $table.createdAtMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAtMs => $composableBuilder(
    column: $table.updatedAtMs,
    builder: (column) => ColumnFilters(column),
  );

  $$AccountsTableFilterComposer get sourceAccountId {
    final $$AccountsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.sourceAccountId,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableFilterComposer(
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

  $$CurrenciesTableFilterComposer get currencyCode {
    final $$CurrenciesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.currencyCode,
      referencedTable: $db.currencies,
      getReferencedColumn: (t) => t.code,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CurrenciesTableFilterComposer(
            $db: $db,
            $table: $db.currencies,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$AccountsTableFilterComposer get destinationAccountId {
    final $$AccountsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.destinationAccountId,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableFilterComposer(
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

  $$CurrenciesTableFilterComposer get destinationCurrencyCode {
    final $$CurrenciesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.destinationCurrencyCode,
      referencedTable: $db.currencies,
      getReferencedColumn: (t) => t.code,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CurrenciesTableFilterComposer(
            $db: $db,
            $table: $db.currencies,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$CategoriesTableFilterComposer get categoryId {
    final $$CategoriesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.categoryId,
      referencedTable: $db.categories,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CategoriesTableFilterComposer(
            $db: $db,
            $table: $db.categories,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$ScheduledOccurrencesTableFilterComposer get scheduleOccurrenceId {
    final $$ScheduledOccurrencesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.scheduleOccurrenceId,
      referencedTable: $db.scheduledOccurrences,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ScheduledOccurrencesTableFilterComposer(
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
    Expression<bool> Function($$TransactionTagsTableFilterComposer f) f,
  ) {
    final $$TransactionTagsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.transactionTags,
      getReferencedColumn: (t) => t.transactionId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TransactionTagsTableFilterComposer(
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

  Expression<bool> transactionAttachmentsRefs(
    Expression<bool> Function($$TransactionAttachmentsTableFilterComposer f) f,
  ) {
    final $$TransactionAttachmentsTableFilterComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.transactionAttachments,
          getReferencedColumn: (t) => t.transactionId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$TransactionAttachmentsTableFilterComposer(
                $db: $db,
                $table: $db.transactionAttachments,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }
}

class $$TransactionsTableOrderingComposer
    extends Composer<_$AppDatabase, $TransactionsTable> {
  $$TransactionsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get amountMinor => $composableBuilder(
    column: $table.amountMinor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get destinationAmountMinor => $composableBuilder(
    column: $table.destinationAmountMinor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get occurredAtMs => $composableBuilder(
    column: $table.occurredAtMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get localDate => $composableBuilder(
    column: $table.localDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get timezoneId => $composableBuilder(
    column: $table.timezoneId,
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

  ColumnOrderings<bool> get isOpeningBalance => $composableBuilder(
    column: $table.isOpeningBalance,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAtMs => $composableBuilder(
    column: $table.createdAtMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAtMs => $composableBuilder(
    column: $table.updatedAtMs,
    builder: (column) => ColumnOrderings(column),
  );

  $$AccountsTableOrderingComposer get sourceAccountId {
    final $$AccountsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.sourceAccountId,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableOrderingComposer(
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

  $$CurrenciesTableOrderingComposer get currencyCode {
    final $$CurrenciesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.currencyCode,
      referencedTable: $db.currencies,
      getReferencedColumn: (t) => t.code,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CurrenciesTableOrderingComposer(
            $db: $db,
            $table: $db.currencies,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$AccountsTableOrderingComposer get destinationAccountId {
    final $$AccountsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.destinationAccountId,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableOrderingComposer(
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

  $$CurrenciesTableOrderingComposer get destinationCurrencyCode {
    final $$CurrenciesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.destinationCurrencyCode,
      referencedTable: $db.currencies,
      getReferencedColumn: (t) => t.code,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CurrenciesTableOrderingComposer(
            $db: $db,
            $table: $db.currencies,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$CategoriesTableOrderingComposer get categoryId {
    final $$CategoriesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.categoryId,
      referencedTable: $db.categories,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CategoriesTableOrderingComposer(
            $db: $db,
            $table: $db.categories,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$ScheduledOccurrencesTableOrderingComposer get scheduleOccurrenceId {
    final $$ScheduledOccurrencesTableOrderingComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.scheduleOccurrenceId,
          referencedTable: $db.scheduledOccurrences,
          getReferencedColumn: (t) => t.id,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$ScheduledOccurrencesTableOrderingComposer(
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

class $$TransactionsTableAnnotationComposer
    extends Composer<_$AppDatabase, $TransactionsTable> {
  $$TransactionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<int> get amountMinor => $composableBuilder(
    column: $table.amountMinor,
    builder: (column) => column,
  );

  GeneratedColumn<int> get destinationAmountMinor => $composableBuilder(
    column: $table.destinationAmountMinor,
    builder: (column) => column,
  );

  GeneratedColumn<int> get occurredAtMs => $composableBuilder(
    column: $table.occurredAtMs,
    builder: (column) => column,
  );

  GeneratedColumn<String> get localDate =>
      $composableBuilder(column: $table.localDate, builder: (column) => column);

  GeneratedColumn<String> get timezoneId => $composableBuilder(
    column: $table.timezoneId,
    builder: (column) => column,
  );

  GeneratedColumn<int> get utcOffsetMinutes => $composableBuilder(
    column: $table.utcOffsetMinutes,
    builder: (column) => column,
  );

  GeneratedColumn<String> get note =>
      $composableBuilder(column: $table.note, builder: (column) => column);

  GeneratedColumn<bool> get isOpeningBalance => $composableBuilder(
    column: $table.isOpeningBalance,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAtMs => $composableBuilder(
    column: $table.createdAtMs,
    builder: (column) => column,
  );

  GeneratedColumn<int> get updatedAtMs => $composableBuilder(
    column: $table.updatedAtMs,
    builder: (column) => column,
  );

  $$AccountsTableAnnotationComposer get sourceAccountId {
    final $$AccountsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.sourceAccountId,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableAnnotationComposer(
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

  $$CurrenciesTableAnnotationComposer get currencyCode {
    final $$CurrenciesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.currencyCode,
      referencedTable: $db.currencies,
      getReferencedColumn: (t) => t.code,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CurrenciesTableAnnotationComposer(
            $db: $db,
            $table: $db.currencies,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$AccountsTableAnnotationComposer get destinationAccountId {
    final $$AccountsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.destinationAccountId,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableAnnotationComposer(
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

  $$CurrenciesTableAnnotationComposer get destinationCurrencyCode {
    final $$CurrenciesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.destinationCurrencyCode,
      referencedTable: $db.currencies,
      getReferencedColumn: (t) => t.code,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CurrenciesTableAnnotationComposer(
            $db: $db,
            $table: $db.currencies,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$CategoriesTableAnnotationComposer get categoryId {
    final $$CategoriesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.categoryId,
      referencedTable: $db.categories,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CategoriesTableAnnotationComposer(
            $db: $db,
            $table: $db.categories,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$ScheduledOccurrencesTableAnnotationComposer get scheduleOccurrenceId {
    final $$ScheduledOccurrencesTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.scheduleOccurrenceId,
          referencedTable: $db.scheduledOccurrences,
          getReferencedColumn: (t) => t.id,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$ScheduledOccurrencesTableAnnotationComposer(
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
    Expression<T> Function($$TransactionTagsTableAnnotationComposer a) f,
  ) {
    final $$TransactionTagsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.transactionTags,
      getReferencedColumn: (t) => t.transactionId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TransactionTagsTableAnnotationComposer(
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

  Expression<T> transactionAttachmentsRefs<T extends Object>(
    Expression<T> Function($$TransactionAttachmentsTableAnnotationComposer a) f,
  ) {
    final $$TransactionAttachmentsTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.transactionAttachments,
          getReferencedColumn: (t) => t.transactionId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$TransactionAttachmentsTableAnnotationComposer(
                $db: $db,
                $table: $db.transactionAttachments,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }
}

class $$TransactionsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $TransactionsTable,
          TransactionRow,
          $$TransactionsTableFilterComposer,
          $$TransactionsTableOrderingComposer,
          $$TransactionsTableAnnotationComposer,
          $$TransactionsTableCreateCompanionBuilder,
          $$TransactionsTableUpdateCompanionBuilder,
          (TransactionRow, $$TransactionsTableReferences),
          TransactionRow,
          PrefetchHooks Function({
            bool sourceAccountId,
            bool currencyCode,
            bool destinationAccountId,
            bool destinationCurrencyCode,
            bool categoryId,
            bool scheduleOccurrenceId,
            bool transactionTagsRefs,
            bool transactionAttachmentsRefs,
          })
        > {
  $$TransactionsTableTableManager(_$AppDatabase db, $TransactionsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TransactionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TransactionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TransactionsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<int> sourceAccountId = const Value.absent(),
                Value<String> currencyCode = const Value.absent(),
                Value<int> amountMinor = const Value.absent(),
                Value<int?> destinationAccountId = const Value.absent(),
                Value<String?> destinationCurrencyCode = const Value.absent(),
                Value<int?> destinationAmountMinor = const Value.absent(),
                Value<int?> categoryId = const Value.absent(),
                Value<int> occurredAtMs = const Value.absent(),
                Value<String> localDate = const Value.absent(),
                Value<String> timezoneId = const Value.absent(),
                Value<int> utcOffsetMinutes = const Value.absent(),
                Value<String> note = const Value.absent(),
                Value<bool> isOpeningBalance = const Value.absent(),
                Value<int> createdAtMs = const Value.absent(),
                Value<int> updatedAtMs = const Value.absent(),
                Value<int?> scheduleOccurrenceId = const Value.absent(),
              }) => TransactionsCompanion(
                id: id,
                kind: kind,
                sourceAccountId: sourceAccountId,
                currencyCode: currencyCode,
                amountMinor: amountMinor,
                destinationAccountId: destinationAccountId,
                destinationCurrencyCode: destinationCurrencyCode,
                destinationAmountMinor: destinationAmountMinor,
                categoryId: categoryId,
                occurredAtMs: occurredAtMs,
                localDate: localDate,
                timezoneId: timezoneId,
                utcOffsetMinutes: utcOffsetMinutes,
                note: note,
                isOpeningBalance: isOpeningBalance,
                createdAtMs: createdAtMs,
                updatedAtMs: updatedAtMs,
                scheduleOccurrenceId: scheduleOccurrenceId,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String kind,
                required int sourceAccountId,
                required String currencyCode,
                required int amountMinor,
                Value<int?> destinationAccountId = const Value.absent(),
                Value<String?> destinationCurrencyCode = const Value.absent(),
                Value<int?> destinationAmountMinor = const Value.absent(),
                Value<int?> categoryId = const Value.absent(),
                required int occurredAtMs,
                required String localDate,
                required String timezoneId,
                required int utcOffsetMinutes,
                Value<String> note = const Value.absent(),
                Value<bool> isOpeningBalance = const Value.absent(),
                required int createdAtMs,
                required int updatedAtMs,
                Value<int?> scheduleOccurrenceId = const Value.absent(),
              }) => TransactionsCompanion.insert(
                id: id,
                kind: kind,
                sourceAccountId: sourceAccountId,
                currencyCode: currencyCode,
                amountMinor: amountMinor,
                destinationAccountId: destinationAccountId,
                destinationCurrencyCode: destinationCurrencyCode,
                destinationAmountMinor: destinationAmountMinor,
                categoryId: categoryId,
                occurredAtMs: occurredAtMs,
                localDate: localDate,
                timezoneId: timezoneId,
                utcOffsetMinutes: utcOffsetMinutes,
                note: note,
                isOpeningBalance: isOpeningBalance,
                createdAtMs: createdAtMs,
                updatedAtMs: updatedAtMs,
                scheduleOccurrenceId: scheduleOccurrenceId,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$TransactionsTable, TransactionRow>(table),
                  $$TransactionsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                sourceAccountId = false,
                currencyCode = false,
                destinationAccountId = false,
                destinationCurrencyCode = false,
                categoryId = false,
                scheduleOccurrenceId = false,
                transactionTagsRefs = false,
                transactionAttachmentsRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (transactionTagsRefs) db.transactionTags,
                    if (transactionAttachmentsRefs) db.transactionAttachments,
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
                        if (sourceAccountId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.sourceAccountId,
                            referencedTable: $$TransactionsTableReferences
                                ._sourceAccountIdTable(db),
                            referencedColumn: $$TransactionsTableReferences
                                ._sourceAccountIdTable(db)
                                .id,
                          ) as T;
                        }
                        if (currencyCode) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.currencyCode,
                            referencedTable: $$TransactionsTableReferences
                                ._currencyCodeTable(db),
                            referencedColumn: $$TransactionsTableReferences
                                ._currencyCodeTable(db)
                                .code,
                          ) as T;
                        }
                        if (destinationAccountId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.destinationAccountId,
                            referencedTable: $$TransactionsTableReferences
                                ._destinationAccountIdTable(db),
                            referencedColumn: $$TransactionsTableReferences
                                ._destinationAccountIdTable(db)
                                .id,
                          ) as T;
                        }
                        if (destinationCurrencyCode) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.destinationCurrencyCode,
                            referencedTable: $$TransactionsTableReferences
                                ._destinationCurrencyCodeTable(db),
                            referencedColumn: $$TransactionsTableReferences
                                ._destinationCurrencyCodeTable(db)
                                .code,
                          ) as T;
                        }
                        if (categoryId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.categoryId,
                            referencedTable: $$TransactionsTableReferences
                                ._categoryIdTable(db),
                            referencedColumn: $$TransactionsTableReferences
                                ._categoryIdTable(db)
                                .id,
                          ) as T;
                        }
                        if (scheduleOccurrenceId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.scheduleOccurrenceId,
                            referencedTable: $$TransactionsTableReferences
                                ._scheduleOccurrenceIdTable(db),
                            referencedColumn: $$TransactionsTableReferences
                                ._scheduleOccurrenceIdTable(db)
                                .id,
                          ) as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (transactionTagsRefs)
                        await $_getPrefetchedDataByColumns<
                          TransactionRow,
                          $TransactionsTable,
                          TransactionTagRow,
                          $TransactionTagsTable
                        >(
                          currentTable: table,
                          referencedTable: $$TransactionsTableReferences
                              ._transactionTagsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$TransactionsTableReferences(
                                db,
                                table,
                                p0,
                              ).transactionTagsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'transaction_id',
                          typedResults: items,
                        ),
                      if (transactionAttachmentsRefs)
                        await $_getPrefetchedDataByColumns<
                          TransactionRow,
                          $TransactionsTable,
                          TransactionAttachmentRow,
                          $TransactionAttachmentsTable
                        >(
                          currentTable: table,
                          referencedTable: $$TransactionsTableReferences
                              ._transactionAttachmentsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$TransactionsTableReferences(
                                db,
                                table,
                                p0,
                              ).transactionAttachmentsRefs,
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

typedef $$TransactionsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $TransactionsTable,
      TransactionRow,
      $$TransactionsTableFilterComposer,
      $$TransactionsTableOrderingComposer,
      $$TransactionsTableAnnotationComposer,
      $$TransactionsTableCreateCompanionBuilder,
      $$TransactionsTableUpdateCompanionBuilder,
      (TransactionRow, $$TransactionsTableReferences),
      TransactionRow,
      PrefetchHooks Function({
        bool sourceAccountId,
        bool currencyCode,
        bool destinationAccountId,
        bool destinationCurrencyCode,
        bool categoryId,
        bool scheduleOccurrenceId,
        bool transactionTagsRefs,
        bool transactionAttachmentsRefs,
      })
    >;
typedef $$TagGroupsTableCreateCompanionBuilder = TagGroupsCompanion Function({
  Value<int> id,
  required String name,
  required String nameKey,
  required int sortOrder,
});
typedef $$TagGroupsTableUpdateCompanionBuilder = TagGroupsCompanion Function({
  Value<int> id,
  Value<String> name,
  Value<String> nameKey,
  Value<int> sortOrder,
});

final class $$TagGroupsTableReferences
    extends BaseReferences<_$AppDatabase, $TagGroupsTable, TagGroupRow> {
  $$TagGroupsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$TagsTable, List<TagRow>> _tagsRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(
    db.tags,
    aliasName: 'tag_groups__id__tags__group_id',
  );

  $$TagsTableProcessedTableManager get tagsRefs {
    final manager = $$TagsTableTableManager(
      $_db,
      $_db.tags,
    ).filter((f) => f.groupId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_tagsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$TagGroupsTableFilterComposer
    extends Composer<_$AppDatabase, $TagGroupsTable> {
  $$TagGroupsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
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

  Expression<bool> tagsRefs(
    Expression<bool> Function($$TagsTableFilterComposer f) f,
  ) {
    final $$TagsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.tags,
      getReferencedColumn: (t) => t.groupId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TagsTableFilterComposer(
            $db: $db,
            $table: $db.tags,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$TagGroupsTableOrderingComposer
    extends Composer<_$AppDatabase, $TagGroupsTable> {
  $$TagGroupsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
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
}

class $$TagGroupsTableAnnotationComposer
    extends Composer<_$AppDatabase, $TagGroupsTable> {
  $$TagGroupsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get nameKey =>
      $composableBuilder(column: $table.nameKey, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  Expression<T> tagsRefs<T extends Object>(
    Expression<T> Function($$TagsTableAnnotationComposer a) f,
  ) {
    final $$TagsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.tags,
      getReferencedColumn: (t) => t.groupId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TagsTableAnnotationComposer(
            $db: $db,
            $table: $db.tags,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$TagGroupsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $TagGroupsTable,
          TagGroupRow,
          $$TagGroupsTableFilterComposer,
          $$TagGroupsTableOrderingComposer,
          $$TagGroupsTableAnnotationComposer,
          $$TagGroupsTableCreateCompanionBuilder,
          $$TagGroupsTableUpdateCompanionBuilder,
          (TagGroupRow, $$TagGroupsTableReferences),
          TagGroupRow,
          PrefetchHooks Function({bool tagsRefs})
        > {
  $$TagGroupsTableTableManager(_$AppDatabase db, $TagGroupsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TagGroupsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TagGroupsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TagGroupsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> nameKey = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
              }) => TagGroupsCompanion(
                id: id,
                name: name,
                nameKey: nameKey,
                sortOrder: sortOrder,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String name,
                required String nameKey,
                required int sortOrder,
              }) => TagGroupsCompanion.insert(
                id: id,
                name: name,
                nameKey: nameKey,
                sortOrder: sortOrder,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$TagGroupsTable, TagGroupRow>(table),
                  $$TagGroupsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({tagsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [if (tagsRefs) db.tags],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (tagsRefs)
                    await $_getPrefetchedDataByColumns<
                      TagGroupRow,
                      $TagGroupsTable,
                      TagRow,
                      $TagsTable
                    >(
                      currentTable: table,
                      referencedTable: $$TagGroupsTableReferences
                          ._tagsRefsTable(db),
                      managerFromTypedResult: (p0) =>
                          $$TagGroupsTableReferences(db, table, p0).tagsRefs,
                      currentColumn: 'id',
                      referencedColumn: 'group_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$TagGroupsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $TagGroupsTable,
      TagGroupRow,
      $$TagGroupsTableFilterComposer,
      $$TagGroupsTableOrderingComposer,
      $$TagGroupsTableAnnotationComposer,
      $$TagGroupsTableCreateCompanionBuilder,
      $$TagGroupsTableUpdateCompanionBuilder,
      (TagGroupRow, $$TagGroupsTableReferences),
      TagGroupRow,
      PrefetchHooks Function({bool tagsRefs})
    >;
typedef $$TagsTableCreateCompanionBuilder = TagsCompanion Function({
  Value<int> id,
  required int groupId,
  required String name,
  required String nameKey,
  required int sortOrder,
  Value<bool> hidden,
});
typedef $$TagsTableUpdateCompanionBuilder = TagsCompanion Function({
  Value<int> id,
  Value<int> groupId,
  Value<String> name,
  Value<String> nameKey,
  Value<int> sortOrder,
  Value<bool> hidden,
});

final class $$TagsTableReferences
    extends BaseReferences<_$AppDatabase, $TagsTable, TagRow> {
  $$TagsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $TagGroupsTable _groupIdTable(_$AppDatabase db) =>
      db.tagGroups.createAlias('tags__group_id__tag_groups__id');

  $$TagGroupsTableProcessedTableManager get groupId {
    final $_column = $_itemColumn<int>('group_id')!;

    final manager = $$TagGroupsTableTableManager(
      $_db,
      $_db.tagGroups,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_groupIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<$TransactionTagsTable, List<TransactionTagRow>>
  _transactionTagsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.transactionTags,
    aliasName: 'tags__id__transaction_tags__tag_id',
  );

  $$TransactionTagsTableProcessedTableManager get transactionTagsRefs {
    final manager = $$TransactionTagsTableTableManager(
      $_db,
      $_db.transactionTags,
    ).filter((f) => f.tagId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _transactionTagsRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$TemplateTagsTable, List<TemplateTagRow>>
  _templateTagsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.templateTags,
    aliasName: 'tags__id__template_tags__tag_id',
  );

  $$TemplateTagsTableProcessedTableManager get templateTagsRefs {
    final manager = $$TemplateTagsTableTableManager(
      $_db,
      $_db.templateTags,
    ).filter((f) => f.tagId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_templateTagsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$TagsTableFilterComposer extends Composer<_$AppDatabase, $TagsTable> {
  $$TagsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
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

  ColumnFilters<bool> get hidden => $composableBuilder(
    column: $table.hidden,
    builder: (column) => ColumnFilters(column),
  );

  $$TagGroupsTableFilterComposer get groupId {
    final $$TagGroupsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.groupId,
      referencedTable: $db.tagGroups,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TagGroupsTableFilterComposer(
            $db: $db,
            $table: $db.tagGroups,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> transactionTagsRefs(
    Expression<bool> Function($$TransactionTagsTableFilterComposer f) f,
  ) {
    final $$TransactionTagsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.transactionTags,
      getReferencedColumn: (t) => t.tagId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TransactionTagsTableFilterComposer(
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
    Expression<bool> Function($$TemplateTagsTableFilterComposer f) f,
  ) {
    final $$TemplateTagsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.templateTags,
      getReferencedColumn: (t) => t.tagId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TemplateTagsTableFilterComposer(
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

class $$TagsTableOrderingComposer extends Composer<_$AppDatabase, $TagsTable> {
  $$TagsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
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

  ColumnOrderings<bool> get hidden => $composableBuilder(
    column: $table.hidden,
    builder: (column) => ColumnOrderings(column),
  );

  $$TagGroupsTableOrderingComposer get groupId {
    final $$TagGroupsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.groupId,
      referencedTable: $db.tagGroups,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TagGroupsTableOrderingComposer(
            $db: $db,
            $table: $db.tagGroups,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$TagsTableAnnotationComposer
    extends Composer<_$AppDatabase, $TagsTable> {
  $$TagsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get nameKey =>
      $composableBuilder(column: $table.nameKey, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<bool> get hidden =>
      $composableBuilder(column: $table.hidden, builder: (column) => column);

  $$TagGroupsTableAnnotationComposer get groupId {
    final $$TagGroupsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.groupId,
      referencedTable: $db.tagGroups,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TagGroupsTableAnnotationComposer(
            $db: $db,
            $table: $db.tagGroups,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> transactionTagsRefs<T extends Object>(
    Expression<T> Function($$TransactionTagsTableAnnotationComposer a) f,
  ) {
    final $$TransactionTagsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.transactionTags,
      getReferencedColumn: (t) => t.tagId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TransactionTagsTableAnnotationComposer(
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
    Expression<T> Function($$TemplateTagsTableAnnotationComposer a) f,
  ) {
    final $$TemplateTagsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.templateTags,
      getReferencedColumn: (t) => t.tagId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TemplateTagsTableAnnotationComposer(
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

class $$TagsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $TagsTable,
          TagRow,
          $$TagsTableFilterComposer,
          $$TagsTableOrderingComposer,
          $$TagsTableAnnotationComposer,
          $$TagsTableCreateCompanionBuilder,
          $$TagsTableUpdateCompanionBuilder,
          (TagRow, $$TagsTableReferences),
          TagRow,
          PrefetchHooks Function({
            bool groupId,
            bool transactionTagsRefs,
            bool templateTagsRefs,
          })
        > {
  $$TagsTableTableManager(_$AppDatabase db, $TagsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TagsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TagsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TagsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> groupId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> nameKey = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<bool> hidden = const Value.absent(),
              }) => TagsCompanion(
                id: id,
                groupId: groupId,
                name: name,
                nameKey: nameKey,
                sortOrder: sortOrder,
                hidden: hidden,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int groupId,
                required String name,
                required String nameKey,
                required int sortOrder,
                Value<bool> hidden = const Value.absent(),
              }) => TagsCompanion.insert(
                id: id,
                groupId: groupId,
                name: name,
                nameKey: nameKey,
                sortOrder: sortOrder,
                hidden: hidden,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$TagsTable, TagRow>(table),
                  $$TagsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                groupId = false,
                transactionTagsRefs = false,
                templateTagsRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (transactionTagsRefs) db.transactionTags,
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
                        if (groupId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.groupId,
                            referencedTable: $$TagsTableReferences
                                ._groupIdTable(db),
                            referencedColumn: $$TagsTableReferences
                                ._groupIdTable(db)
                                .id,
                          ) as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (transactionTagsRefs)
                        await $_getPrefetchedDataByColumns<
                          TagRow,
                          $TagsTable,
                          TransactionTagRow,
                          $TransactionTagsTable
                        >(
                          currentTable: table,
                          referencedTable: $$TagsTableReferences
                              ._transactionTagsRefsTable(db),
                          managerFromTypedResult: (p0) => $$TagsTableReferences(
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
                          TagRow,
                          $TagsTable,
                          TemplateTagRow,
                          $TemplateTagsTable
                        >(
                          currentTable: table,
                          referencedTable: $$TagsTableReferences
                              ._templateTagsRefsTable(db),
                          managerFromTypedResult: (p0) => $$TagsTableReferences(
                            db,
                            table,
                            p0,
                          ).templateTagsRefs,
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

typedef $$TagsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $TagsTable,
      TagRow,
      $$TagsTableFilterComposer,
      $$TagsTableOrderingComposer,
      $$TagsTableAnnotationComposer,
      $$TagsTableCreateCompanionBuilder,
      $$TagsTableUpdateCompanionBuilder,
      (TagRow, $$TagsTableReferences),
      TagRow,
      PrefetchHooks Function({
        bool groupId,
        bool transactionTagsRefs,
        bool templateTagsRefs,
      })
    >;
typedef $$TransactionTagsTableCreateCompanionBuilder =
    TransactionTagsCompanion Function({
      required int transactionId,
      required int tagId,
      Value<int> rowid,
    });
typedef $$TransactionTagsTableUpdateCompanionBuilder =
    TransactionTagsCompanion Function({
      Value<int> transactionId,
      Value<int> tagId,
      Value<int> rowid,
    });

final class $$TransactionTagsTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $TransactionTagsTable,
          TransactionTagRow
        > {
  $$TransactionTagsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $TransactionsTable _transactionIdTable(_$AppDatabase db) => db
      .transactions
      .createAlias('transaction_tags__transaction_id__transactions__id');

  $$TransactionsTableProcessedTableManager get transactionId {
    final $_column = $_itemColumn<int>('transaction_id')!;

    final manager = $$TransactionsTableTableManager(
      $_db,
      $_db.transactions,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_transactionIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $TagsTable _tagIdTable(_$AppDatabase db) =>
      db.tags.createAlias('transaction_tags__tag_id__tags__id');

  $$TagsTableProcessedTableManager get tagId {
    final $_column = $_itemColumn<int>('tag_id')!;

    final manager = $$TagsTableTableManager(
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

class $$TransactionTagsTableFilterComposer
    extends Composer<_$AppDatabase, $TransactionTagsTable> {
  $$TransactionTagsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  $$TransactionsTableFilterComposer get transactionId {
    final $$TransactionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.transactionId,
      referencedTable: $db.transactions,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TransactionsTableFilterComposer(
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

  $$TagsTableFilterComposer get tagId {
    final $$TagsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.tagId,
      referencedTable: $db.tags,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TagsTableFilterComposer(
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

class $$TransactionTagsTableOrderingComposer
    extends Composer<_$AppDatabase, $TransactionTagsTable> {
  $$TransactionTagsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  $$TransactionsTableOrderingComposer get transactionId {
    final $$TransactionsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.transactionId,
      referencedTable: $db.transactions,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TransactionsTableOrderingComposer(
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

  $$TagsTableOrderingComposer get tagId {
    final $$TagsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.tagId,
      referencedTable: $db.tags,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TagsTableOrderingComposer(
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

class $$TransactionTagsTableAnnotationComposer
    extends Composer<_$AppDatabase, $TransactionTagsTable> {
  $$TransactionTagsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  $$TransactionsTableAnnotationComposer get transactionId {
    final $$TransactionsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.transactionId,
      referencedTable: $db.transactions,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TransactionsTableAnnotationComposer(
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

  $$TagsTableAnnotationComposer get tagId {
    final $$TagsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.tagId,
      referencedTable: $db.tags,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TagsTableAnnotationComposer(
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

class $$TransactionTagsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $TransactionTagsTable,
          TransactionTagRow,
          $$TransactionTagsTableFilterComposer,
          $$TransactionTagsTableOrderingComposer,
          $$TransactionTagsTableAnnotationComposer,
          $$TransactionTagsTableCreateCompanionBuilder,
          $$TransactionTagsTableUpdateCompanionBuilder,
          (TransactionTagRow, $$TransactionTagsTableReferences),
          TransactionTagRow,
          PrefetchHooks Function({bool transactionId, bool tagId})
        > {
  $$TransactionTagsTableTableManager(
    _$AppDatabase db,
    $TransactionTagsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TransactionTagsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TransactionTagsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TransactionTagsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> transactionId = const Value.absent(),
                Value<int> tagId = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TransactionTagsCompanion(
                transactionId: transactionId,
                tagId: tagId,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required int transactionId,
                required int tagId,
                Value<int> rowid = const Value.absent(),
              }) => TransactionTagsCompanion.insert(
                transactionId: transactionId,
                tagId: tagId,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$TransactionTagsTable, TransactionTagRow>(table),
                  $$TransactionTagsTableReferences(db, table, e),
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
                        referencedTable: $$TransactionTagsTableReferences
                            ._transactionIdTable(db),
                        referencedColumn: $$TransactionTagsTableReferences
                            ._transactionIdTable(db)
                            .id,
                      ) as T;
                    }
                    if (tagId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.tagId,
                        referencedTable: $$TransactionTagsTableReferences
                            ._tagIdTable(db),
                        referencedColumn: $$TransactionTagsTableReferences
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

typedef $$TransactionTagsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $TransactionTagsTable,
      TransactionTagRow,
      $$TransactionTagsTableFilterComposer,
      $$TransactionTagsTableOrderingComposer,
      $$TransactionTagsTableAnnotationComposer,
      $$TransactionTagsTableCreateCompanionBuilder,
      $$TransactionTagsTableUpdateCompanionBuilder,
      (TransactionTagRow, $$TransactionTagsTableReferences),
      TransactionTagRow,
      PrefetchHooks Function({bool transactionId, bool tagId})
    >;
typedef $$AccountReconciliationsTableCreateCompanionBuilder =
    AccountReconciliationsCompanion Function({
      Value<int> accountId,
      required String confirmedLocalDate,
      required String timezoneId,
      required int cutoffAtMs,
      required int confirmedAtMs,
      Value<int?> reviewFromMs,
      required int stateRevision,
    });
typedef $$AccountReconciliationsTableUpdateCompanionBuilder =
    AccountReconciliationsCompanion Function({
      Value<int> accountId,
      Value<String> confirmedLocalDate,
      Value<String> timezoneId,
      Value<int> cutoffAtMs,
      Value<int> confirmedAtMs,
      Value<int?> reviewFromMs,
      Value<int> stateRevision,
    });

final class $$AccountReconciliationsTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $AccountReconciliationsTable,
          AccountReconciliationRow
        > {
  $$AccountReconciliationsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $AccountsTable _accountIdTable(_$AppDatabase db) => db.accounts
      .createAlias('account_reconciliations__account_id__accounts__id');

  $$AccountsTableProcessedTableManager get accountId {
    final $_column = $_itemColumn<int>('account_id')!;

    final manager = $$AccountsTableTableManager(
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

class $$AccountReconciliationsTableFilterComposer
    extends Composer<_$AppDatabase, $AccountReconciliationsTable> {
  $$AccountReconciliationsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get confirmedLocalDate => $composableBuilder(
    column: $table.confirmedLocalDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get timezoneId => $composableBuilder(
    column: $table.timezoneId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get cutoffAtMs => $composableBuilder(
    column: $table.cutoffAtMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get confirmedAtMs => $composableBuilder(
    column: $table.confirmedAtMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get reviewFromMs => $composableBuilder(
    column: $table.reviewFromMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get stateRevision => $composableBuilder(
    column: $table.stateRevision,
    builder: (column) => ColumnFilters(column),
  );

  $$AccountsTableFilterComposer get accountId {
    final $$AccountsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.accountId,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableFilterComposer(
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

class $$AccountReconciliationsTableOrderingComposer
    extends Composer<_$AppDatabase, $AccountReconciliationsTable> {
  $$AccountReconciliationsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get confirmedLocalDate => $composableBuilder(
    column: $table.confirmedLocalDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get timezoneId => $composableBuilder(
    column: $table.timezoneId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get cutoffAtMs => $composableBuilder(
    column: $table.cutoffAtMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get confirmedAtMs => $composableBuilder(
    column: $table.confirmedAtMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get reviewFromMs => $composableBuilder(
    column: $table.reviewFromMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get stateRevision => $composableBuilder(
    column: $table.stateRevision,
    builder: (column) => ColumnOrderings(column),
  );

  $$AccountsTableOrderingComposer get accountId {
    final $$AccountsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.accountId,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableOrderingComposer(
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

class $$AccountReconciliationsTableAnnotationComposer
    extends Composer<_$AppDatabase, $AccountReconciliationsTable> {
  $$AccountReconciliationsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get confirmedLocalDate => $composableBuilder(
    column: $table.confirmedLocalDate,
    builder: (column) => column,
  );

  GeneratedColumn<String> get timezoneId => $composableBuilder(
    column: $table.timezoneId,
    builder: (column) => column,
  );

  GeneratedColumn<int> get cutoffAtMs => $composableBuilder(
    column: $table.cutoffAtMs,
    builder: (column) => column,
  );

  GeneratedColumn<int> get confirmedAtMs => $composableBuilder(
    column: $table.confirmedAtMs,
    builder: (column) => column,
  );

  GeneratedColumn<int> get reviewFromMs => $composableBuilder(
    column: $table.reviewFromMs,
    builder: (column) => column,
  );

  GeneratedColumn<int> get stateRevision => $composableBuilder(
    column: $table.stateRevision,
    builder: (column) => column,
  );

  $$AccountsTableAnnotationComposer get accountId {
    final $$AccountsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.accountId,
      referencedTable: $db.accounts,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AccountsTableAnnotationComposer(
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

class $$AccountReconciliationsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AccountReconciliationsTable,
          AccountReconciliationRow,
          $$AccountReconciliationsTableFilterComposer,
          $$AccountReconciliationsTableOrderingComposer,
          $$AccountReconciliationsTableAnnotationComposer,
          $$AccountReconciliationsTableCreateCompanionBuilder,
          $$AccountReconciliationsTableUpdateCompanionBuilder,
          (AccountReconciliationRow, $$AccountReconciliationsTableReferences),
          AccountReconciliationRow,
          PrefetchHooks Function({bool accountId})
        > {
  $$AccountReconciliationsTableTableManager(
    _$AppDatabase db,
    $AccountReconciliationsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AccountReconciliationsTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer: () =>
              $$AccountReconciliationsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$AccountReconciliationsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<int> accountId = const Value.absent(),
                Value<String> confirmedLocalDate = const Value.absent(),
                Value<String> timezoneId = const Value.absent(),
                Value<int> cutoffAtMs = const Value.absent(),
                Value<int> confirmedAtMs = const Value.absent(),
                Value<int?> reviewFromMs = const Value.absent(),
                Value<int> stateRevision = const Value.absent(),
              }) => AccountReconciliationsCompanion(
                accountId: accountId,
                confirmedLocalDate: confirmedLocalDate,
                timezoneId: timezoneId,
                cutoffAtMs: cutoffAtMs,
                confirmedAtMs: confirmedAtMs,
                reviewFromMs: reviewFromMs,
                stateRevision: stateRevision,
              ),
          createCompanionCallback:
              ({
                Value<int> accountId = const Value.absent(),
                required String confirmedLocalDate,
                required String timezoneId,
                required int cutoffAtMs,
                required int confirmedAtMs,
                Value<int?> reviewFromMs = const Value.absent(),
                required int stateRevision,
              }) => AccountReconciliationsCompanion.insert(
                accountId: accountId,
                confirmedLocalDate: confirmedLocalDate,
                timezoneId: timezoneId,
                cutoffAtMs: cutoffAtMs,
                confirmedAtMs: confirmedAtMs,
                reviewFromMs: reviewFromMs,
                stateRevision: stateRevision,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    $AccountReconciliationsTable,
                    AccountReconciliationRow
                  >(table),
                  $$AccountReconciliationsTableReferences(db, table, e),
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
                        referencedTable: $$AccountReconciliationsTableReferences
                            ._accountIdTable(db),
                        referencedColumn:
                            $$AccountReconciliationsTableReferences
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

typedef $$AccountReconciliationsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AccountReconciliationsTable,
      AccountReconciliationRow,
      $$AccountReconciliationsTableFilterComposer,
      $$AccountReconciliationsTableOrderingComposer,
      $$AccountReconciliationsTableAnnotationComposer,
      $$AccountReconciliationsTableCreateCompanionBuilder,
      $$AccountReconciliationsTableUpdateCompanionBuilder,
      (AccountReconciliationRow, $$AccountReconciliationsTableReferences),
      AccountReconciliationRow,
      PrefetchHooks Function({bool accountId})
    >;
typedef $$AppSettingsTableCreateCompanionBuilder =
    AppSettingsCompanion Function({
      Value<int> id,
      Value<String> creditCardDisplay,
      Value<bool> autoSaveDraft,
      Value<bool> autoPostScheduledTransactions,
      Value<bool> hideBalances,
      Value<String?> overviewLayout,
      Value<String?> statisticsPreferences,
      Value<String> exchangeRateSource,
      Value<int> exchangeRateCacheExpiration,
      Value<bool> autoUpdateExchangeRates,
      Value<String> exchangeRateSort,
      Value<String> exchangeRateProxy,
      Value<bool> exchangeRateSkipTlsVerify,
    });
typedef $$AppSettingsTableUpdateCompanionBuilder =
    AppSettingsCompanion Function({
      Value<int> id,
      Value<String> creditCardDisplay,
      Value<bool> autoSaveDraft,
      Value<bool> autoPostScheduledTransactions,
      Value<bool> hideBalances,
      Value<String?> overviewLayout,
      Value<String?> statisticsPreferences,
      Value<String> exchangeRateSource,
      Value<int> exchangeRateCacheExpiration,
      Value<bool> autoUpdateExchangeRates,
      Value<String> exchangeRateSort,
      Value<String> exchangeRateProxy,
      Value<bool> exchangeRateSkipTlsVerify,
    });

class $$AppSettingsTableFilterComposer
    extends Composer<_$AppDatabase, $AppSettingsTable> {
  $$AppSettingsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get creditCardDisplay => $composableBuilder(
    column: $table.creditCardDisplay,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get autoSaveDraft => $composableBuilder(
    column: $table.autoSaveDraft,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get autoPostScheduledTransactions => $composableBuilder(
    column: $table.autoPostScheduledTransactions,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get hideBalances => $composableBuilder(
    column: $table.hideBalances,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get overviewLayout => $composableBuilder(
    column: $table.overviewLayout,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get statisticsPreferences => $composableBuilder(
    column: $table.statisticsPreferences,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get exchangeRateSource => $composableBuilder(
    column: $table.exchangeRateSource,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get exchangeRateCacheExpiration => $composableBuilder(
    column: $table.exchangeRateCacheExpiration,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get autoUpdateExchangeRates => $composableBuilder(
    column: $table.autoUpdateExchangeRates,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get exchangeRateSort => $composableBuilder(
    column: $table.exchangeRateSort,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get exchangeRateProxy => $composableBuilder(
    column: $table.exchangeRateProxy,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get exchangeRateSkipTlsVerify => $composableBuilder(
    column: $table.exchangeRateSkipTlsVerify,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AppSettingsTableOrderingComposer
    extends Composer<_$AppDatabase, $AppSettingsTable> {
  $$AppSettingsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get creditCardDisplay => $composableBuilder(
    column: $table.creditCardDisplay,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get autoSaveDraft => $composableBuilder(
    column: $table.autoSaveDraft,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get autoPostScheduledTransactions => $composableBuilder(
    column: $table.autoPostScheduledTransactions,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get hideBalances => $composableBuilder(
    column: $table.hideBalances,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get overviewLayout => $composableBuilder(
    column: $table.overviewLayout,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get statisticsPreferences => $composableBuilder(
    column: $table.statisticsPreferences,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get exchangeRateSource => $composableBuilder(
    column: $table.exchangeRateSource,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get exchangeRateCacheExpiration => $composableBuilder(
    column: $table.exchangeRateCacheExpiration,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get autoUpdateExchangeRates => $composableBuilder(
    column: $table.autoUpdateExchangeRates,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get exchangeRateSort => $composableBuilder(
    column: $table.exchangeRateSort,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get exchangeRateProxy => $composableBuilder(
    column: $table.exchangeRateProxy,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get exchangeRateSkipTlsVerify => $composableBuilder(
    column: $table.exchangeRateSkipTlsVerify,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AppSettingsTableAnnotationComposer
    extends Composer<_$AppDatabase, $AppSettingsTable> {
  $$AppSettingsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get creditCardDisplay => $composableBuilder(
    column: $table.creditCardDisplay,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get autoSaveDraft => $composableBuilder(
    column: $table.autoSaveDraft,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get autoPostScheduledTransactions => $composableBuilder(
    column: $table.autoPostScheduledTransactions,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get hideBalances => $composableBuilder(
    column: $table.hideBalances,
    builder: (column) => column,
  );

  GeneratedColumn<String> get overviewLayout => $composableBuilder(
    column: $table.overviewLayout,
    builder: (column) => column,
  );

  GeneratedColumn<String> get statisticsPreferences => $composableBuilder(
    column: $table.statisticsPreferences,
    builder: (column) => column,
  );

  GeneratedColumn<String> get exchangeRateSource => $composableBuilder(
    column: $table.exchangeRateSource,
    builder: (column) => column,
  );

  GeneratedColumn<int> get exchangeRateCacheExpiration => $composableBuilder(
    column: $table.exchangeRateCacheExpiration,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get autoUpdateExchangeRates => $composableBuilder(
    column: $table.autoUpdateExchangeRates,
    builder: (column) => column,
  );

  GeneratedColumn<String> get exchangeRateSort => $composableBuilder(
    column: $table.exchangeRateSort,
    builder: (column) => column,
  );

  GeneratedColumn<String> get exchangeRateProxy => $composableBuilder(
    column: $table.exchangeRateProxy,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get exchangeRateSkipTlsVerify => $composableBuilder(
    column: $table.exchangeRateSkipTlsVerify,
    builder: (column) => column,
  );
}

class $$AppSettingsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AppSettingsTable,
          AppSettingRow,
          $$AppSettingsTableFilterComposer,
          $$AppSettingsTableOrderingComposer,
          $$AppSettingsTableAnnotationComposer,
          $$AppSettingsTableCreateCompanionBuilder,
          $$AppSettingsTableUpdateCompanionBuilder,
          (
            AppSettingRow,
            BaseReferences<_$AppDatabase, $AppSettingsTable, AppSettingRow>,
          ),
          AppSettingRow,
          PrefetchHooks Function()
        > {
  $$AppSettingsTableTableManager(_$AppDatabase db, $AppSettingsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AppSettingsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AppSettingsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AppSettingsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> creditCardDisplay = const Value.absent(),
                Value<bool> autoSaveDraft = const Value.absent(),
                Value<bool> autoPostScheduledTransactions =
                    const Value.absent(),
                Value<bool> hideBalances = const Value.absent(),
                Value<String?> overviewLayout = const Value.absent(),
                Value<String?> statisticsPreferences = const Value.absent(),
                Value<String> exchangeRateSource = const Value.absent(),
                Value<int> exchangeRateCacheExpiration = const Value.absent(),
                Value<bool> autoUpdateExchangeRates = const Value.absent(),
                Value<String> exchangeRateSort = const Value.absent(),
                Value<String> exchangeRateProxy = const Value.absent(),
                Value<bool> exchangeRateSkipTlsVerify = const Value.absent(),
              }) => AppSettingsCompanion(
                id: id,
                creditCardDisplay: creditCardDisplay,
                autoSaveDraft: autoSaveDraft,
                autoPostScheduledTransactions: autoPostScheduledTransactions,
                hideBalances: hideBalances,
                overviewLayout: overviewLayout,
                statisticsPreferences: statisticsPreferences,
                exchangeRateSource: exchangeRateSource,
                exchangeRateCacheExpiration: exchangeRateCacheExpiration,
                autoUpdateExchangeRates: autoUpdateExchangeRates,
                exchangeRateSort: exchangeRateSort,
                exchangeRateProxy: exchangeRateProxy,
                exchangeRateSkipTlsVerify: exchangeRateSkipTlsVerify,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> creditCardDisplay = const Value.absent(),
                Value<bool> autoSaveDraft = const Value.absent(),
                Value<bool> autoPostScheduledTransactions =
                    const Value.absent(),
                Value<bool> hideBalances = const Value.absent(),
                Value<String?> overviewLayout = const Value.absent(),
                Value<String?> statisticsPreferences = const Value.absent(),
                Value<String> exchangeRateSource = const Value.absent(),
                Value<int> exchangeRateCacheExpiration = const Value.absent(),
                Value<bool> autoUpdateExchangeRates = const Value.absent(),
                Value<String> exchangeRateSort = const Value.absent(),
                Value<String> exchangeRateProxy = const Value.absent(),
                Value<bool> exchangeRateSkipTlsVerify = const Value.absent(),
              }) => AppSettingsCompanion.insert(
                id: id,
                creditCardDisplay: creditCardDisplay,
                autoSaveDraft: autoSaveDraft,
                autoPostScheduledTransactions: autoPostScheduledTransactions,
                hideBalances: hideBalances,
                overviewLayout: overviewLayout,
                statisticsPreferences: statisticsPreferences,
                exchangeRateSource: exchangeRateSource,
                exchangeRateCacheExpiration: exchangeRateCacheExpiration,
                autoUpdateExchangeRates: autoUpdateExchangeRates,
                exchangeRateSort: exchangeRateSort,
                exchangeRateProxy: exchangeRateProxy,
                exchangeRateSkipTlsVerify: exchangeRateSkipTlsVerify,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AppSettingsTable, AppSettingRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $AppSettingsTable,
                    AppSettingRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AppSettingsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AppSettingsTable,
      AppSettingRow,
      $$AppSettingsTableFilterComposer,
      $$AppSettingsTableOrderingComposer,
      $$AppSettingsTableAnnotationComposer,
      $$AppSettingsTableCreateCompanionBuilder,
      $$AppSettingsTableUpdateCompanionBuilder,
      (
        AppSettingRow,
        BaseReferences<_$AppDatabase, $AppSettingsTable, AppSettingRow>,
      ),
      AppSettingRow,
      PrefetchHooks Function()
    >;
typedef $$TransactionAttachmentsTableCreateCompanionBuilder =
    TransactionAttachmentsCompanion Function({
      required int transactionId,
      required int mediaFileId,
      required int sortOrder,
      Value<int> rowid,
    });
typedef $$TransactionAttachmentsTableUpdateCompanionBuilder =
    TransactionAttachmentsCompanion Function({
      Value<int> transactionId,
      Value<int> mediaFileId,
      Value<int> sortOrder,
      Value<int> rowid,
    });

final class $$TransactionAttachmentsTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $TransactionAttachmentsTable,
          TransactionAttachmentRow
        > {
  $$TransactionAttachmentsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $TransactionsTable _transactionIdTable(_$AppDatabase db) => db
      .transactions
      .createAlias('transaction_attachments__transaction_id__transactions__id');

  $$TransactionsTableProcessedTableManager get transactionId {
    final $_column = $_itemColumn<int>('transaction_id')!;

    final manager = $$TransactionsTableTableManager(
      $_db,
      $_db.transactions,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_transactionIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $MediaFilesTable _mediaFileIdTable(_$AppDatabase db) => db.mediaFiles
      .createAlias('transaction_attachments__media_file_id__media_files__id');

  $$MediaFilesTableProcessedTableManager get mediaFileId {
    final $_column = $_itemColumn<int>('media_file_id')!;

    final manager = $$MediaFilesTableTableManager(
      $_db,
      $_db.mediaFiles,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_mediaFileIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$TransactionAttachmentsTableFilterComposer
    extends Composer<_$AppDatabase, $TransactionAttachmentsTable> {
  $$TransactionAttachmentsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  $$TransactionsTableFilterComposer get transactionId {
    final $$TransactionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.transactionId,
      referencedTable: $db.transactions,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TransactionsTableFilterComposer(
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

  $$MediaFilesTableFilterComposer get mediaFileId {
    final $$MediaFilesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.mediaFileId,
      referencedTable: $db.mediaFiles,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MediaFilesTableFilterComposer(
            $db: $db,
            $table: $db.mediaFiles,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$TransactionAttachmentsTableOrderingComposer
    extends Composer<_$AppDatabase, $TransactionAttachmentsTable> {
  $$TransactionAttachmentsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  $$TransactionsTableOrderingComposer get transactionId {
    final $$TransactionsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.transactionId,
      referencedTable: $db.transactions,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TransactionsTableOrderingComposer(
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

  $$MediaFilesTableOrderingComposer get mediaFileId {
    final $$MediaFilesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.mediaFileId,
      referencedTable: $db.mediaFiles,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MediaFilesTableOrderingComposer(
            $db: $db,
            $table: $db.mediaFiles,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$TransactionAttachmentsTableAnnotationComposer
    extends Composer<_$AppDatabase, $TransactionAttachmentsTable> {
  $$TransactionAttachmentsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  $$TransactionsTableAnnotationComposer get transactionId {
    final $$TransactionsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.transactionId,
      referencedTable: $db.transactions,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TransactionsTableAnnotationComposer(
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

  $$MediaFilesTableAnnotationComposer get mediaFileId {
    final $$MediaFilesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.mediaFileId,
      referencedTable: $db.mediaFiles,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MediaFilesTableAnnotationComposer(
            $db: $db,
            $table: $db.mediaFiles,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$TransactionAttachmentsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $TransactionAttachmentsTable,
          TransactionAttachmentRow,
          $$TransactionAttachmentsTableFilterComposer,
          $$TransactionAttachmentsTableOrderingComposer,
          $$TransactionAttachmentsTableAnnotationComposer,
          $$TransactionAttachmentsTableCreateCompanionBuilder,
          $$TransactionAttachmentsTableUpdateCompanionBuilder,
          (TransactionAttachmentRow, $$TransactionAttachmentsTableReferences),
          TransactionAttachmentRow,
          PrefetchHooks Function({bool transactionId, bool mediaFileId})
        > {
  $$TransactionAttachmentsTableTableManager(
    _$AppDatabase db,
    $TransactionAttachmentsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TransactionAttachmentsTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer: () =>
              $$TransactionAttachmentsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$TransactionAttachmentsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<int> transactionId = const Value.absent(),
                Value<int> mediaFileId = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TransactionAttachmentsCompanion(
                transactionId: transactionId,
                mediaFileId: mediaFileId,
                sortOrder: sortOrder,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required int transactionId,
                required int mediaFileId,
                required int sortOrder,
                Value<int> rowid = const Value.absent(),
              }) => TransactionAttachmentsCompanion.insert(
                transactionId: transactionId,
                mediaFileId: mediaFileId,
                sortOrder: sortOrder,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    $TransactionAttachmentsTable,
                    TransactionAttachmentRow
                  >(table),
                  $$TransactionAttachmentsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({transactionId = false, mediaFileId = false}) {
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
                            referencedTable:
                                $$TransactionAttachmentsTableReferences
                                    ._transactionIdTable(db),
                            referencedColumn:
                                $$TransactionAttachmentsTableReferences
                                    ._transactionIdTable(db)
                                    .id,
                          ) as T;
                        }
                        if (mediaFileId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.mediaFileId,
                            referencedTable:
                                $$TransactionAttachmentsTableReferences
                                    ._mediaFileIdTable(db),
                            referencedColumn:
                                $$TransactionAttachmentsTableReferences
                                    ._mediaFileIdTable(db)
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

typedef $$TransactionAttachmentsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $TransactionAttachmentsTable,
      TransactionAttachmentRow,
      $$TransactionAttachmentsTableFilterComposer,
      $$TransactionAttachmentsTableOrderingComposer,
      $$TransactionAttachmentsTableAnnotationComposer,
      $$TransactionAttachmentsTableCreateCompanionBuilder,
      $$TransactionAttachmentsTableUpdateCompanionBuilder,
      (TransactionAttachmentRow, $$TransactionAttachmentsTableReferences),
      TransactionAttachmentRow,
      PrefetchHooks Function({bool transactionId, bool mediaFileId})
    >;
typedef $$TransactionDraftsTableCreateCompanionBuilder =
    TransactionDraftsCompanion Function({
      Value<int> id,
      required String slotKey,
      required int payloadVersion,
      required String payloadJson,
      required int updatedAtMs,
    });
typedef $$TransactionDraftsTableUpdateCompanionBuilder =
    TransactionDraftsCompanion Function({
      Value<int> id,
      Value<String> slotKey,
      Value<int> payloadVersion,
      Value<String> payloadJson,
      Value<int> updatedAtMs,
    });

final class $$TransactionDraftsTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $TransactionDraftsTable,
          TransactionDraftRow
        > {
  $$TransactionDraftsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static MultiTypedResultKey<$DraftAttachmentsTable, List<DraftAttachmentRow>>
  _draftAttachmentsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.draftAttachments,
    aliasName: 'transaction_drafts__id__draft_attachments__draft_id',
  );

  $$DraftAttachmentsTableProcessedTableManager get draftAttachmentsRefs {
    final manager = $$DraftAttachmentsTableTableManager(
      $_db,
      $_db.draftAttachments,
    ).filter((f) => f.draftId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _draftAttachmentsRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$TransactionDraftsTableFilterComposer
    extends Composer<_$AppDatabase, $TransactionDraftsTable> {
  $$TransactionDraftsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get slotKey => $composableBuilder(
    column: $table.slotKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get payloadVersion => $composableBuilder(
    column: $table.payloadVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payloadJson => $composableBuilder(
    column: $table.payloadJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAtMs => $composableBuilder(
    column: $table.updatedAtMs,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> draftAttachmentsRefs(
    Expression<bool> Function($$DraftAttachmentsTableFilterComposer f) f,
  ) {
    final $$DraftAttachmentsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.draftAttachments,
      getReferencedColumn: (t) => t.draftId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$DraftAttachmentsTableFilterComposer(
            $db: $db,
            $table: $db.draftAttachments,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$TransactionDraftsTableOrderingComposer
    extends Composer<_$AppDatabase, $TransactionDraftsTable> {
  $$TransactionDraftsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get slotKey => $composableBuilder(
    column: $table.slotKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get payloadVersion => $composableBuilder(
    column: $table.payloadVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payloadJson => $composableBuilder(
    column: $table.payloadJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAtMs => $composableBuilder(
    column: $table.updatedAtMs,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$TransactionDraftsTableAnnotationComposer
    extends Composer<_$AppDatabase, $TransactionDraftsTable> {
  $$TransactionDraftsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get slotKey =>
      $composableBuilder(column: $table.slotKey, builder: (column) => column);

  GeneratedColumn<int> get payloadVersion => $composableBuilder(
    column: $table.payloadVersion,
    builder: (column) => column,
  );

  GeneratedColumn<String> get payloadJson => $composableBuilder(
    column: $table.payloadJson,
    builder: (column) => column,
  );

  GeneratedColumn<int> get updatedAtMs => $composableBuilder(
    column: $table.updatedAtMs,
    builder: (column) => column,
  );

  Expression<T> draftAttachmentsRefs<T extends Object>(
    Expression<T> Function($$DraftAttachmentsTableAnnotationComposer a) f,
  ) {
    final $$DraftAttachmentsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.draftAttachments,
      getReferencedColumn: (t) => t.draftId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$DraftAttachmentsTableAnnotationComposer(
            $db: $db,
            $table: $db.draftAttachments,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$TransactionDraftsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $TransactionDraftsTable,
          TransactionDraftRow,
          $$TransactionDraftsTableFilterComposer,
          $$TransactionDraftsTableOrderingComposer,
          $$TransactionDraftsTableAnnotationComposer,
          $$TransactionDraftsTableCreateCompanionBuilder,
          $$TransactionDraftsTableUpdateCompanionBuilder,
          (TransactionDraftRow, $$TransactionDraftsTableReferences),
          TransactionDraftRow,
          PrefetchHooks Function({bool draftAttachmentsRefs})
        > {
  $$TransactionDraftsTableTableManager(
    _$AppDatabase db,
    $TransactionDraftsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TransactionDraftsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TransactionDraftsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TransactionDraftsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> slotKey = const Value.absent(),
                Value<int> payloadVersion = const Value.absent(),
                Value<String> payloadJson = const Value.absent(),
                Value<int> updatedAtMs = const Value.absent(),
              }) => TransactionDraftsCompanion(
                id: id,
                slotKey: slotKey,
                payloadVersion: payloadVersion,
                payloadJson: payloadJson,
                updatedAtMs: updatedAtMs,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String slotKey,
                required int payloadVersion,
                required String payloadJson,
                required int updatedAtMs,
              }) => TransactionDraftsCompanion.insert(
                id: id,
                slotKey: slotKey,
                payloadVersion: payloadVersion,
                payloadJson: payloadJson,
                updatedAtMs: updatedAtMs,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$TransactionDraftsTable, TransactionDraftRow>(
                    table,
                  ),
                  $$TransactionDraftsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({draftAttachmentsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (draftAttachmentsRefs) db.draftAttachments,
              ],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (draftAttachmentsRefs)
                    await $_getPrefetchedDataByColumns<
                      TransactionDraftRow,
                      $TransactionDraftsTable,
                      DraftAttachmentRow,
                      $DraftAttachmentsTable
                    >(
                      currentTable: table,
                      referencedTable: $$TransactionDraftsTableReferences
                          ._draftAttachmentsRefsTable(db),
                      managerFromTypedResult: (p0) =>
                          $$TransactionDraftsTableReferences(
                            db,
                            table,
                            p0,
                          ).draftAttachmentsRefs,
                      currentColumn: 'id',
                      referencedColumn: 'draft_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$TransactionDraftsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $TransactionDraftsTable,
      TransactionDraftRow,
      $$TransactionDraftsTableFilterComposer,
      $$TransactionDraftsTableOrderingComposer,
      $$TransactionDraftsTableAnnotationComposer,
      $$TransactionDraftsTableCreateCompanionBuilder,
      $$TransactionDraftsTableUpdateCompanionBuilder,
      (TransactionDraftRow, $$TransactionDraftsTableReferences),
      TransactionDraftRow,
      PrefetchHooks Function({bool draftAttachmentsRefs})
    >;
typedef $$DraftAttachmentsTableCreateCompanionBuilder =
    DraftAttachmentsCompanion Function({
      required int draftId,
      Value<String> draftItemKey,
      required int mediaFileId,
      required int sortOrder,
      Value<int> rowid,
    });
typedef $$DraftAttachmentsTableUpdateCompanionBuilder =
    DraftAttachmentsCompanion Function({
      Value<int> draftId,
      Value<String> draftItemKey,
      Value<int> mediaFileId,
      Value<int> sortOrder,
      Value<int> rowid,
    });

final class $$DraftAttachmentsTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $DraftAttachmentsTable,
          DraftAttachmentRow
        > {
  $$DraftAttachmentsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $TransactionDraftsTable _draftIdTable(_$AppDatabase db) => db
      .transactionDrafts
      .createAlias('draft_attachments__draft_id__transaction_drafts__id');

  $$TransactionDraftsTableProcessedTableManager get draftId {
    final $_column = $_itemColumn<int>('draft_id')!;

    final manager = $$TransactionDraftsTableTableManager(
      $_db,
      $_db.transactionDrafts,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_draftIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $MediaFilesTable _mediaFileIdTable(_$AppDatabase db) => db.mediaFiles
      .createAlias('draft_attachments__media_file_id__media_files__id');

  $$MediaFilesTableProcessedTableManager get mediaFileId {
    final $_column = $_itemColumn<int>('media_file_id')!;

    final manager = $$MediaFilesTableTableManager(
      $_db,
      $_db.mediaFiles,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_mediaFileIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$DraftAttachmentsTableFilterComposer
    extends Composer<_$AppDatabase, $DraftAttachmentsTable> {
  $$DraftAttachmentsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get draftItemKey => $composableBuilder(
    column: $table.draftItemKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  $$TransactionDraftsTableFilterComposer get draftId {
    final $$TransactionDraftsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.draftId,
      referencedTable: $db.transactionDrafts,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TransactionDraftsTableFilterComposer(
            $db: $db,
            $table: $db.transactionDrafts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$MediaFilesTableFilterComposer get mediaFileId {
    final $$MediaFilesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.mediaFileId,
      referencedTable: $db.mediaFiles,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MediaFilesTableFilterComposer(
            $db: $db,
            $table: $db.mediaFiles,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$DraftAttachmentsTableOrderingComposer
    extends Composer<_$AppDatabase, $DraftAttachmentsTable> {
  $$DraftAttachmentsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get draftItemKey => $composableBuilder(
    column: $table.draftItemKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  $$TransactionDraftsTableOrderingComposer get draftId {
    final $$TransactionDraftsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.draftId,
      referencedTable: $db.transactionDrafts,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TransactionDraftsTableOrderingComposer(
            $db: $db,
            $table: $db.transactionDrafts,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$MediaFilesTableOrderingComposer get mediaFileId {
    final $$MediaFilesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.mediaFileId,
      referencedTable: $db.mediaFiles,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MediaFilesTableOrderingComposer(
            $db: $db,
            $table: $db.mediaFiles,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$DraftAttachmentsTableAnnotationComposer
    extends Composer<_$AppDatabase, $DraftAttachmentsTable> {
  $$DraftAttachmentsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get draftItemKey => $composableBuilder(
    column: $table.draftItemKey,
    builder: (column) => column,
  );

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  $$TransactionDraftsTableAnnotationComposer get draftId {
    final $$TransactionDraftsTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.draftId,
          referencedTable: $db.transactionDrafts,
          getReferencedColumn: (t) => t.id,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$TransactionDraftsTableAnnotationComposer(
                $db: $db,
                $table: $db.transactionDrafts,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return composer;
  }

  $$MediaFilesTableAnnotationComposer get mediaFileId {
    final $$MediaFilesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.mediaFileId,
      referencedTable: $db.mediaFiles,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MediaFilesTableAnnotationComposer(
            $db: $db,
            $table: $db.mediaFiles,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$DraftAttachmentsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $DraftAttachmentsTable,
          DraftAttachmentRow,
          $$DraftAttachmentsTableFilterComposer,
          $$DraftAttachmentsTableOrderingComposer,
          $$DraftAttachmentsTableAnnotationComposer,
          $$DraftAttachmentsTableCreateCompanionBuilder,
          $$DraftAttachmentsTableUpdateCompanionBuilder,
          (DraftAttachmentRow, $$DraftAttachmentsTableReferences),
          DraftAttachmentRow,
          PrefetchHooks Function({bool draftId, bool mediaFileId})
        > {
  $$DraftAttachmentsTableTableManager(
    _$AppDatabase db,
    $DraftAttachmentsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$DraftAttachmentsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$DraftAttachmentsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$DraftAttachmentsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> draftId = const Value.absent(),
                Value<String> draftItemKey = const Value.absent(),
                Value<int> mediaFileId = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => DraftAttachmentsCompanion(
                draftId: draftId,
                draftItemKey: draftItemKey,
                mediaFileId: mediaFileId,
                sortOrder: sortOrder,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required int draftId,
                Value<String> draftItemKey = const Value.absent(),
                required int mediaFileId,
                required int sortOrder,
                Value<int> rowid = const Value.absent(),
              }) => DraftAttachmentsCompanion.insert(
                draftId: draftId,
                draftItemKey: draftItemKey,
                mediaFileId: mediaFileId,
                sortOrder: sortOrder,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$DraftAttachmentsTable, DraftAttachmentRow>(
                    table,
                  ),
                  $$DraftAttachmentsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({draftId = false, mediaFileId = false}) {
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
                    if (draftId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.draftId,
                        referencedTable: $$DraftAttachmentsTableReferences
                            ._draftIdTable(db),
                        referencedColumn: $$DraftAttachmentsTableReferences
                            ._draftIdTable(db)
                            .id,
                      ) as T;
                    }
                    if (mediaFileId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.mediaFileId,
                        referencedTable: $$DraftAttachmentsTableReferences
                            ._mediaFileIdTable(db),
                        referencedColumn: $$DraftAttachmentsTableReferences
                            ._mediaFileIdTable(db)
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

typedef $$DraftAttachmentsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $DraftAttachmentsTable,
      DraftAttachmentRow,
      $$DraftAttachmentsTableFilterComposer,
      $$DraftAttachmentsTableOrderingComposer,
      $$DraftAttachmentsTableAnnotationComposer,
      $$DraftAttachmentsTableCreateCompanionBuilder,
      $$DraftAttachmentsTableUpdateCompanionBuilder,
      (DraftAttachmentRow, $$DraftAttachmentsTableReferences),
      DraftAttachmentRow,
      PrefetchHooks Function({bool draftId, bool mediaFileId})
    >;
typedef $$TemplateTagsTableCreateCompanionBuilder =
    TemplateTagsCompanion Function({
      required int templateId,
      required int tagId,
      Value<int> rowid,
    });
typedef $$TemplateTagsTableUpdateCompanionBuilder =
    TemplateTagsCompanion Function({
      Value<int> templateId,
      Value<int> tagId,
      Value<int> rowid,
    });

final class $$TemplateTagsTableReferences
    extends BaseReferences<_$AppDatabase, $TemplateTagsTable, TemplateTagRow> {
  $$TemplateTagsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $TransactionTemplatesTable _templateIdTable(_$AppDatabase db) => db
      .transactionTemplates
      .createAlias('template_tags__template_id__transaction_templates__id');

  $$TransactionTemplatesTableProcessedTableManager get templateId {
    final $_column = $_itemColumn<int>('template_id')!;

    final manager = $$TransactionTemplatesTableTableManager(
      $_db,
      $_db.transactionTemplates,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_templateIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $TagsTable _tagIdTable(_$AppDatabase db) =>
      db.tags.createAlias('template_tags__tag_id__tags__id');

  $$TagsTableProcessedTableManager get tagId {
    final $_column = $_itemColumn<int>('tag_id')!;

    final manager = $$TagsTableTableManager(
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

class $$TemplateTagsTableFilterComposer
    extends Composer<_$AppDatabase, $TemplateTagsTable> {
  $$TemplateTagsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  $$TransactionTemplatesTableFilterComposer get templateId {
    final $$TransactionTemplatesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.templateId,
      referencedTable: $db.transactionTemplates,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TransactionTemplatesTableFilterComposer(
            $db: $db,
            $table: $db.transactionTemplates,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$TagsTableFilterComposer get tagId {
    final $$TagsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.tagId,
      referencedTable: $db.tags,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TagsTableFilterComposer(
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

class $$TemplateTagsTableOrderingComposer
    extends Composer<_$AppDatabase, $TemplateTagsTable> {
  $$TemplateTagsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  $$TransactionTemplatesTableOrderingComposer get templateId {
    final $$TransactionTemplatesTableOrderingComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.templateId,
          referencedTable: $db.transactionTemplates,
          getReferencedColumn: (t) => t.id,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$TransactionTemplatesTableOrderingComposer(
                $db: $db,
                $table: $db.transactionTemplates,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return composer;
  }

  $$TagsTableOrderingComposer get tagId {
    final $$TagsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.tagId,
      referencedTable: $db.tags,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TagsTableOrderingComposer(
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

class $$TemplateTagsTableAnnotationComposer
    extends Composer<_$AppDatabase, $TemplateTagsTable> {
  $$TemplateTagsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  $$TransactionTemplatesTableAnnotationComposer get templateId {
    final $$TransactionTemplatesTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.templateId,
          referencedTable: $db.transactionTemplates,
          getReferencedColumn: (t) => t.id,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$TransactionTemplatesTableAnnotationComposer(
                $db: $db,
                $table: $db.transactionTemplates,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return composer;
  }

  $$TagsTableAnnotationComposer get tagId {
    final $$TagsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.tagId,
      referencedTable: $db.tags,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TagsTableAnnotationComposer(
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

class $$TemplateTagsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $TemplateTagsTable,
          TemplateTagRow,
          $$TemplateTagsTableFilterComposer,
          $$TemplateTagsTableOrderingComposer,
          $$TemplateTagsTableAnnotationComposer,
          $$TemplateTagsTableCreateCompanionBuilder,
          $$TemplateTagsTableUpdateCompanionBuilder,
          (TemplateTagRow, $$TemplateTagsTableReferences),
          TemplateTagRow,
          PrefetchHooks Function({bool templateId, bool tagId})
        > {
  $$TemplateTagsTableTableManager(_$AppDatabase db, $TemplateTagsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TemplateTagsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TemplateTagsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TemplateTagsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> templateId = const Value.absent(),
                Value<int> tagId = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TemplateTagsCompanion(
                templateId: templateId,
                tagId: tagId,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required int templateId,
                required int tagId,
                Value<int> rowid = const Value.absent(),
              }) => TemplateTagsCompanion.insert(
                templateId: templateId,
                tagId: tagId,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$TemplateTagsTable, TemplateTagRow>(table),
                  $$TemplateTagsTableReferences(db, table, e),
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
                        referencedTable: $$TemplateTagsTableReferences
                            ._templateIdTable(db),
                        referencedColumn: $$TemplateTagsTableReferences
                            ._templateIdTable(db)
                            .id,
                      ) as T;
                    }
                    if (tagId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.tagId,
                        referencedTable: $$TemplateTagsTableReferences
                            ._tagIdTable(db),
                        referencedColumn: $$TemplateTagsTableReferences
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

typedef $$TemplateTagsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $TemplateTagsTable,
      TemplateTagRow,
      $$TemplateTagsTableFilterComposer,
      $$TemplateTagsTableOrderingComposer,
      $$TemplateTagsTableAnnotationComposer,
      $$TemplateTagsTableCreateCompanionBuilder,
      $$TemplateTagsTableUpdateCompanionBuilder,
      (TemplateTagRow, $$TemplateTagsTableReferences),
      TemplateTagRow,
      PrefetchHooks Function({bool templateId, bool tagId})
    >;
typedef $$ScheduledPlanRuleValuesTableCreateCompanionBuilder =
    ScheduledPlanRuleValuesCompanion Function({
      required int planId,
      required String kind,
      required int value,
      Value<int> rowid,
    });
typedef $$ScheduledPlanRuleValuesTableUpdateCompanionBuilder =
    ScheduledPlanRuleValuesCompanion Function({
      Value<int> planId,
      Value<String> kind,
      Value<int> value,
      Value<int> rowid,
    });

final class $$ScheduledPlanRuleValuesTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $ScheduledPlanRuleValuesTable,
          ScheduledPlanRuleValueRow
        > {
  $$ScheduledPlanRuleValuesTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $ScheduledPlansTable _planIdTable(_$AppDatabase db) => db
      .scheduledPlans
      .createAlias('scheduled_plan_rule_values__plan_id__scheduled_plans__id');

  $$ScheduledPlansTableProcessedTableManager get planId {
    final $_column = $_itemColumn<int>('plan_id')!;

    final manager = $$ScheduledPlansTableTableManager(
      $_db,
      $_db.scheduledPlans,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_planIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$ScheduledPlanRuleValuesTableFilterComposer
    extends Composer<_$AppDatabase, $ScheduledPlanRuleValuesTable> {
  $$ScheduledPlanRuleValuesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnFilters(column),
  );

  $$ScheduledPlansTableFilterComposer get planId {
    final $$ScheduledPlansTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.planId,
      referencedTable: $db.scheduledPlans,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ScheduledPlansTableFilterComposer(
            $db: $db,
            $table: $db.scheduledPlans,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ScheduledPlanRuleValuesTableOrderingComposer
    extends Composer<_$AppDatabase, $ScheduledPlanRuleValuesTable> {
  $$ScheduledPlanRuleValuesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnOrderings(column),
  );

  $$ScheduledPlansTableOrderingComposer get planId {
    final $$ScheduledPlansTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.planId,
      referencedTable: $db.scheduledPlans,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ScheduledPlansTableOrderingComposer(
            $db: $db,
            $table: $db.scheduledPlans,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ScheduledPlanRuleValuesTableAnnotationComposer
    extends Composer<_$AppDatabase, $ScheduledPlanRuleValuesTable> {
  $$ScheduledPlanRuleValuesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<int> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);

  $$ScheduledPlansTableAnnotationComposer get planId {
    final $$ScheduledPlansTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.planId,
      referencedTable: $db.scheduledPlans,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ScheduledPlansTableAnnotationComposer(
            $db: $db,
            $table: $db.scheduledPlans,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ScheduledPlanRuleValuesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ScheduledPlanRuleValuesTable,
          ScheduledPlanRuleValueRow,
          $$ScheduledPlanRuleValuesTableFilterComposer,
          $$ScheduledPlanRuleValuesTableOrderingComposer,
          $$ScheduledPlanRuleValuesTableAnnotationComposer,
          $$ScheduledPlanRuleValuesTableCreateCompanionBuilder,
          $$ScheduledPlanRuleValuesTableUpdateCompanionBuilder,
          (ScheduledPlanRuleValueRow, $$ScheduledPlanRuleValuesTableReferences),
          ScheduledPlanRuleValueRow,
          PrefetchHooks Function({bool planId})
        > {
  $$ScheduledPlanRuleValuesTableTableManager(
    _$AppDatabase db,
    $ScheduledPlanRuleValuesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ScheduledPlanRuleValuesTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer: () =>
              $$ScheduledPlanRuleValuesTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$ScheduledPlanRuleValuesTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<int> planId = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<int> value = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ScheduledPlanRuleValuesCompanion(
                planId: planId,
                kind: kind,
                value: value,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required int planId,
                required String kind,
                required int value,
                Value<int> rowid = const Value.absent(),
              }) => ScheduledPlanRuleValuesCompanion.insert(
                planId: planId,
                kind: kind,
                value: value,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    $ScheduledPlanRuleValuesTable,
                    ScheduledPlanRuleValueRow
                  >(table),
                  $$ScheduledPlanRuleValuesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({planId = false}) {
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
                    if (planId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.planId,
                        referencedTable:
                            $$ScheduledPlanRuleValuesTableReferences
                                ._planIdTable(db),
                        referencedColumn:
                            $$ScheduledPlanRuleValuesTableReferences
                                ._planIdTable(db)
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

typedef $$ScheduledPlanRuleValuesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ScheduledPlanRuleValuesTable,
      ScheduledPlanRuleValueRow,
      $$ScheduledPlanRuleValuesTableFilterComposer,
      $$ScheduledPlanRuleValuesTableOrderingComposer,
      $$ScheduledPlanRuleValuesTableAnnotationComposer,
      $$ScheduledPlanRuleValuesTableCreateCompanionBuilder,
      $$ScheduledPlanRuleValuesTableUpdateCompanionBuilder,
      (ScheduledPlanRuleValueRow, $$ScheduledPlanRuleValuesTableReferences),
      ScheduledPlanRuleValueRow,
      PrefetchHooks Function({bool planId})
    >;
typedef $$ExchangeRatesTableCreateCompanionBuilder =
    ExchangeRatesCompanion Function({
      required String currency,
      Value<int?> rateScaled,
      Value<String?> source,
      Value<int?> fetchedAtMs,
      Value<int> rowid,
    });
typedef $$ExchangeRatesTableUpdateCompanionBuilder =
    ExchangeRatesCompanion Function({
      Value<String> currency,
      Value<int?> rateScaled,
      Value<String?> source,
      Value<int?> fetchedAtMs,
      Value<int> rowid,
    });

final class $$ExchangeRatesTableReferences
    extends
        BaseReferences<_$AppDatabase, $ExchangeRatesTable, ExchangeRateRow> {
  $$ExchangeRatesTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $CurrenciesTable _currencyTable(_$AppDatabase db) =>
      db.currencies.createAlias('exchange_rates__currency__currencies__code');

  $$CurrenciesTableProcessedTableManager get currency {
    final $_column = $_itemColumn<String>('currency')!;

    final manager = $$CurrenciesTableTableManager(
      $_db,
      $_db.currencies,
    ).filter((f) => f.code.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_currencyTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$ExchangeRatesTableFilterComposer
    extends Composer<_$AppDatabase, $ExchangeRatesTable> {
  $$ExchangeRatesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get rateScaled => $composableBuilder(
    column: $table.rateScaled,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get fetchedAtMs => $composableBuilder(
    column: $table.fetchedAtMs,
    builder: (column) => ColumnFilters(column),
  );

  $$CurrenciesTableFilterComposer get currency {
    final $$CurrenciesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.currency,
      referencedTable: $db.currencies,
      getReferencedColumn: (t) => t.code,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CurrenciesTableFilterComposer(
            $db: $db,
            $table: $db.currencies,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ExchangeRatesTableOrderingComposer
    extends Composer<_$AppDatabase, $ExchangeRatesTable> {
  $$ExchangeRatesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get rateScaled => $composableBuilder(
    column: $table.rateScaled,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get fetchedAtMs => $composableBuilder(
    column: $table.fetchedAtMs,
    builder: (column) => ColumnOrderings(column),
  );

  $$CurrenciesTableOrderingComposer get currency {
    final $$CurrenciesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.currency,
      referencedTable: $db.currencies,
      getReferencedColumn: (t) => t.code,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CurrenciesTableOrderingComposer(
            $db: $db,
            $table: $db.currencies,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ExchangeRatesTableAnnotationComposer
    extends Composer<_$AppDatabase, $ExchangeRatesTable> {
  $$ExchangeRatesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get rateScaled => $composableBuilder(
    column: $table.rateScaled,
    builder: (column) => column,
  );

  GeneratedColumn<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => column);

  GeneratedColumn<int> get fetchedAtMs => $composableBuilder(
    column: $table.fetchedAtMs,
    builder: (column) => column,
  );

  $$CurrenciesTableAnnotationComposer get currency {
    final $$CurrenciesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.currency,
      referencedTable: $db.currencies,
      getReferencedColumn: (t) => t.code,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CurrenciesTableAnnotationComposer(
            $db: $db,
            $table: $db.currencies,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ExchangeRatesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ExchangeRatesTable,
          ExchangeRateRow,
          $$ExchangeRatesTableFilterComposer,
          $$ExchangeRatesTableOrderingComposer,
          $$ExchangeRatesTableAnnotationComposer,
          $$ExchangeRatesTableCreateCompanionBuilder,
          $$ExchangeRatesTableUpdateCompanionBuilder,
          (ExchangeRateRow, $$ExchangeRatesTableReferences),
          ExchangeRateRow,
          PrefetchHooks Function({bool currency})
        > {
  $$ExchangeRatesTableTableManager(_$AppDatabase db, $ExchangeRatesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ExchangeRatesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ExchangeRatesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ExchangeRatesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> currency = const Value.absent(),
                Value<int?> rateScaled = const Value.absent(),
                Value<String?> source = const Value.absent(),
                Value<int?> fetchedAtMs = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ExchangeRatesCompanion(
                currency: currency,
                rateScaled: rateScaled,
                source: source,
                fetchedAtMs: fetchedAtMs,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String currency,
                Value<int?> rateScaled = const Value.absent(),
                Value<String?> source = const Value.absent(),
                Value<int?> fetchedAtMs = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ExchangeRatesCompanion.insert(
                currency: currency,
                rateScaled: rateScaled,
                source: source,
                fetchedAtMs: fetchedAtMs,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ExchangeRatesTable, ExchangeRateRow>(table),
                  $$ExchangeRatesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({currency = false}) {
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
                    if (currency) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.currency,
                        referencedTable: $$ExchangeRatesTableReferences
                            ._currencyTable(db),
                        referencedColumn: $$ExchangeRatesTableReferences
                            ._currencyTable(db)
                            .code,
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

typedef $$ExchangeRatesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ExchangeRatesTable,
      ExchangeRateRow,
      $$ExchangeRatesTableFilterComposer,
      $$ExchangeRatesTableOrderingComposer,
      $$ExchangeRatesTableAnnotationComposer,
      $$ExchangeRatesTableCreateCompanionBuilder,
      $$ExchangeRatesTableUpdateCompanionBuilder,
      (ExchangeRateRow, $$ExchangeRatesTableReferences),
      ExchangeRateRow,
      PrefetchHooks Function({bool currency})
    >;
typedef $$ExchangeRateOverridesTableCreateCompanionBuilder =
    ExchangeRateOverridesCompanion Function({
      required String currency,
      required int deletedAtMs,
      required int rateScaled,
      required int createdAtMs,
      required int updatedAtMs,
      Value<int> rowid,
    });
typedef $$ExchangeRateOverridesTableUpdateCompanionBuilder =
    ExchangeRateOverridesCompanion Function({
      Value<String> currency,
      Value<int> deletedAtMs,
      Value<int> rateScaled,
      Value<int> createdAtMs,
      Value<int> updatedAtMs,
      Value<int> rowid,
    });

final class $$ExchangeRateOverridesTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $ExchangeRateOverridesTable,
          ExchangeRateOverrideRow
        > {
  $$ExchangeRateOverridesTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $CurrenciesTable _currencyTable(_$AppDatabase db) => db.currencies
      .createAlias('exchange_rate_overrides__currency__currencies__code');

  $$CurrenciesTableProcessedTableManager get currency {
    final $_column = $_itemColumn<String>('currency')!;

    final manager = $$CurrenciesTableTableManager(
      $_db,
      $_db.currencies,
    ).filter((f) => f.code.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_currencyTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$ExchangeRateOverridesTableFilterComposer
    extends Composer<_$AppDatabase, $ExchangeRateOverridesTable> {
  $$ExchangeRateOverridesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get deletedAtMs => $composableBuilder(
    column: $table.deletedAtMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get rateScaled => $composableBuilder(
    column: $table.rateScaled,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAtMs => $composableBuilder(
    column: $table.createdAtMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAtMs => $composableBuilder(
    column: $table.updatedAtMs,
    builder: (column) => ColumnFilters(column),
  );

  $$CurrenciesTableFilterComposer get currency {
    final $$CurrenciesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.currency,
      referencedTable: $db.currencies,
      getReferencedColumn: (t) => t.code,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CurrenciesTableFilterComposer(
            $db: $db,
            $table: $db.currencies,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ExchangeRateOverridesTableOrderingComposer
    extends Composer<_$AppDatabase, $ExchangeRateOverridesTable> {
  $$ExchangeRateOverridesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get deletedAtMs => $composableBuilder(
    column: $table.deletedAtMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get rateScaled => $composableBuilder(
    column: $table.rateScaled,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAtMs => $composableBuilder(
    column: $table.createdAtMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAtMs => $composableBuilder(
    column: $table.updatedAtMs,
    builder: (column) => ColumnOrderings(column),
  );

  $$CurrenciesTableOrderingComposer get currency {
    final $$CurrenciesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.currency,
      referencedTable: $db.currencies,
      getReferencedColumn: (t) => t.code,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CurrenciesTableOrderingComposer(
            $db: $db,
            $table: $db.currencies,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ExchangeRateOverridesTableAnnotationComposer
    extends Composer<_$AppDatabase, $ExchangeRateOverridesTable> {
  $$ExchangeRateOverridesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get deletedAtMs => $composableBuilder(
    column: $table.deletedAtMs,
    builder: (column) => column,
  );

  GeneratedColumn<int> get rateScaled => $composableBuilder(
    column: $table.rateScaled,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAtMs => $composableBuilder(
    column: $table.createdAtMs,
    builder: (column) => column,
  );

  GeneratedColumn<int> get updatedAtMs => $composableBuilder(
    column: $table.updatedAtMs,
    builder: (column) => column,
  );

  $$CurrenciesTableAnnotationComposer get currency {
    final $$CurrenciesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.currency,
      referencedTable: $db.currencies,
      getReferencedColumn: (t) => t.code,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CurrenciesTableAnnotationComposer(
            $db: $db,
            $table: $db.currencies,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ExchangeRateOverridesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ExchangeRateOverridesTable,
          ExchangeRateOverrideRow,
          $$ExchangeRateOverridesTableFilterComposer,
          $$ExchangeRateOverridesTableOrderingComposer,
          $$ExchangeRateOverridesTableAnnotationComposer,
          $$ExchangeRateOverridesTableCreateCompanionBuilder,
          $$ExchangeRateOverridesTableUpdateCompanionBuilder,
          (ExchangeRateOverrideRow, $$ExchangeRateOverridesTableReferences),
          ExchangeRateOverrideRow,
          PrefetchHooks Function({bool currency})
        > {
  $$ExchangeRateOverridesTableTableManager(
    _$AppDatabase db,
    $ExchangeRateOverridesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ExchangeRateOverridesTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer: () =>
              $$ExchangeRateOverridesTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$ExchangeRateOverridesTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> currency = const Value.absent(),
                Value<int> deletedAtMs = const Value.absent(),
                Value<int> rateScaled = const Value.absent(),
                Value<int> createdAtMs = const Value.absent(),
                Value<int> updatedAtMs = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ExchangeRateOverridesCompanion(
                currency: currency,
                deletedAtMs: deletedAtMs,
                rateScaled: rateScaled,
                createdAtMs: createdAtMs,
                updatedAtMs: updatedAtMs,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String currency,
                required int deletedAtMs,
                required int rateScaled,
                required int createdAtMs,
                required int updatedAtMs,
                Value<int> rowid = const Value.absent(),
              }) => ExchangeRateOverridesCompanion.insert(
                currency: currency,
                deletedAtMs: deletedAtMs,
                rateScaled: rateScaled,
                createdAtMs: createdAtMs,
                updatedAtMs: updatedAtMs,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    $ExchangeRateOverridesTable,
                    ExchangeRateOverrideRow
                  >(table),
                  $$ExchangeRateOverridesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({currency = false}) {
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
                    if (currency) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.currency,
                        referencedTable: $$ExchangeRateOverridesTableReferences
                            ._currencyTable(db),
                        referencedColumn: $$ExchangeRateOverridesTableReferences
                            ._currencyTable(db)
                            .code,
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

typedef $$ExchangeRateOverridesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ExchangeRateOverridesTable,
      ExchangeRateOverrideRow,
      $$ExchangeRateOverridesTableFilterComposer,
      $$ExchangeRateOverridesTableOrderingComposer,
      $$ExchangeRateOverridesTableAnnotationComposer,
      $$ExchangeRateOverridesTableCreateCompanionBuilder,
      $$ExchangeRateOverridesTableUpdateCompanionBuilder,
      (ExchangeRateOverrideRow, $$ExchangeRateOverridesTableReferences),
      ExchangeRateOverrideRow,
      PrefetchHooks Function({bool currency})
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$CurrenciesTableTableManager get currencies =>
      $$CurrenciesTableTableManager(_db, _db.currencies);
  $$AccountTypesTableTableManager get accountTypes =>
      $$AccountTypesTableTableManager(_db, _db.accountTypes);
  $$MediaFilesTableTableManager get mediaFiles =>
      $$MediaFilesTableTableManager(_db, _db.mediaFiles);
  $$CustomIconsTableTableManager get customIcons =>
      $$CustomIconsTableTableManager(_db, _db.customIcons);
  $$AccountGroupsTableTableManager get accountGroups =>
      $$AccountGroupsTableTableManager(_db, _db.accountGroups);
  $$AccountsTableTableManager get accounts =>
      $$AccountsTableTableManager(_db, _db.accounts);
  $$CategoriesTableTableManager get categories =>
      $$CategoriesTableTableManager(_db, _db.categories);
  $$TransactionTemplatesTableTableManager get transactionTemplates =>
      $$TransactionTemplatesTableTableManager(_db, _db.transactionTemplates);
  $$ScheduledPlansTableTableManager get scheduledPlans =>
      $$ScheduledPlansTableTableManager(_db, _db.scheduledPlans);
  $$ScheduledOccurrencesTableTableManager get scheduledOccurrences =>
      $$ScheduledOccurrencesTableTableManager(_db, _db.scheduledOccurrences);
  $$TransactionsTableTableManager get transactions =>
      $$TransactionsTableTableManager(_db, _db.transactions);
  $$TagGroupsTableTableManager get tagGroups =>
      $$TagGroupsTableTableManager(_db, _db.tagGroups);
  $$TagsTableTableManager get tags => $$TagsTableTableManager(_db, _db.tags);
  $$TransactionTagsTableTableManager get transactionTags =>
      $$TransactionTagsTableTableManager(_db, _db.transactionTags);
  $$AccountReconciliationsTableTableManager get accountReconciliations =>
      $$AccountReconciliationsTableTableManager(
        _db,
        _db.accountReconciliations,
      );
  $$AppSettingsTableTableManager get appSettings =>
      $$AppSettingsTableTableManager(_db, _db.appSettings);
  $$TransactionAttachmentsTableTableManager get transactionAttachments =>
      $$TransactionAttachmentsTableTableManager(
        _db,
        _db.transactionAttachments,
      );
  $$TransactionDraftsTableTableManager get transactionDrafts =>
      $$TransactionDraftsTableTableManager(_db, _db.transactionDrafts);
  $$DraftAttachmentsTableTableManager get draftAttachments =>
      $$DraftAttachmentsTableTableManager(_db, _db.draftAttachments);
  $$TemplateTagsTableTableManager get templateTags =>
      $$TemplateTagsTableTableManager(_db, _db.templateTags);
  $$ScheduledPlanRuleValuesTableTableManager get scheduledPlanRuleValues =>
      $$ScheduledPlanRuleValuesTableTableManager(
        _db,
        _db.scheduledPlanRuleValues,
      );
  $$ExchangeRatesTableTableManager get exchangeRates =>
      $$ExchangeRatesTableTableManager(_db, _db.exchangeRates);
  $$ExchangeRateOverridesTableTableManager get exchangeRateOverrides =>
      $$ExchangeRateOverridesTableTableManager(_db, _db.exchangeRateOverrides);
}
