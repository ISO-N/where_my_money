enum RestoreMode { replace, merge }

enum RestoreChoice { local, backup }

class BackupSettings {
  const BackupSettings({this.enabled = true, this.retention = 7});
  final bool enabled;
  final int retention;
  static const retentionOptions = [7, 14, 30];

  Map<String, Object?> toJson() => {'enabled': enabled, 'retention': retention};

  factory BackupSettings.fromJson(Map<String, dynamic> json) => BackupSettings(
    enabled: json['enabled'] is bool ? json['enabled'] as bool : true,
    retention: retentionOptions.contains(json['retention'])
        ? json['retention'] as int
        : 7,
  );
}

class BackupSummary {
  const BackupSummary({
    required this.path,
    required this.created,
    required this.ownerId,
    required this.transactions,
    required this.photos,
    required this.bytes,
    this.encrypted = false,
    this.automatic = false,
    this.safety = false,
  });
  final String path, ownerId;
  final DateTime created;
  final int transactions, photos, bytes;
  final bool encrypted, automatic, safety;

  Map<String, Object?> toJson() => {
    'created': created.toUtc().toIso8601String(),
    'owner': ownerId,
    'transactions': transactions,
    'photos': photos,
    'bytes': bytes,
    'encrypted': encrypted,
    'automatic': automatic,
    'safety': safety,
  };

  factory BackupSummary.fromJson(String path, Map<String, dynamic> json) =>
      BackupSummary(
        path: path,
        created: DateTime.parse(json['created'] as String),
        ownerId: json['owner'] as String,
        transactions: json['transactions'] as int,
        photos: json['photos'] as int,
        bytes: json['bytes'] as int,
        encrypted: json['encrypted'] == true,
        automatic: json['automatic'] == true,
        safety: json['safety'] == true,
      );
}

class BackupStatus {
  const BackupStatus(this.settings, this.copies, {this.error});
  final BackupSettings settings;
  final List<BackupSummary> copies;
  final String? error;
}

class RestoreConflict {
  const RestoreConflict(this.id, this.title, this.local, this.backup);
  final String id, title, local, backup;
}

class RestoreChanges {
  const RestoreChanges({
    this.added = 0,
    this.replaced = 0,
    this.deleted = 0,
    this.skipped = 0,
  });
  final int added, replaced, deleted, skipped;
}
