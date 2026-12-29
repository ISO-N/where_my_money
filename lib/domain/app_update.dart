const updateRepository = 'ISO-N/where_my_money';
final updateProjectUri = Uri.https('github.com', '/$updateRepository');
final updateReleasesUri = Uri.https(
  'github.com',
  '/$updateRepository/releases',
);

/// Build metadata is deliberately ordered: Android builds of the same display
/// version can be released independently. This is not SemVer precedence.
class AppVersion implements Comparable<AppVersion> {
  const AppVersion(this.major, this.minor, this.patch, this.build);

  factory AppVersion.parse(String value) {
    final match = RegExp(
      r'^v?(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\+([1-9][0-9]*)$',
    ).firstMatch(value);
    if (match == null) throw const FormatException('版本格式无效');
    final parts = [for (var i = 1; i <= 4; i++) int.tryParse(match.group(i)!)];
    if (parts.any((part) => part == null) || parts[3]! > 2147479647) {
      throw const FormatException('版本数字超出范围');
    }
    return AppVersion(parts[0]!, parts[1]!, parts[2]!, parts[3]!);
  }

  final int major, minor, patch, build;
  String get name => '$major.$minor.$patch';
  String get label => '$name（构建 $build）';
  String get tag => 'v$this';

  @override
  int compareTo(AppVersion other) {
    final left = [major, minor, patch, build];
    final right = [other.major, other.minor, other.patch, other.build];
    for (var i = 0; i < left.length; i++) {
      final order = left[i].compareTo(right[i]);
      if (order != 0) return order;
    }
    return 0;
  }

  @override
  String toString() => '$name+$build';
}

class UpdateAsset {
  const UpdateAsset({
    required this.id,
    required this.name,
    required this.size,
    required this.url,
    this.digest,
  });

  factory UpdateAsset.fromJson(Map<String, dynamic> json) {
    final url = Uri.parse(json['browser_download_url'] as String);
    if (url.scheme != 'https' ||
        url.host != 'github.com' ||
        !url.path.startsWith('/$updateRepository/releases/download/') ||
        url.userInfo.isNotEmpty ||
        json['id'] is! int ||
        (json['size'] as int) <= 0) {
      throw const FormatException('安装包信息无效');
    }
    final digest = json['digest'] as String?;
    if (digest != null &&
        !RegExp(r'^sha256:[0-9a-fA-F]{64}$').hasMatch(digest)) {
      throw const FormatException('安装包校验信息无效');
    }
    return UpdateAsset(
      id: json['id'] as int,
      name: json['name'] as String,
      size: json['size'] as int,
      url: url,
      digest: digest?.toLowerCase(),
    );
  }

  final int id, size;
  final String name;
  final Uri url;
  final String? digest;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'size': size,
    'browser_download_url': url.toString(),
    'digest': digest,
  };
}

class AppRelease {
  AppRelease({
    required this.version,
    required this.notes,
    required this.publishedAt,
    required this.page,
    required List<UpdateAsset> assets,
  }) : assets = List.unmodifiable(assets);

  factory AppRelease.fromJson(Map<String, dynamic> json) {
    if (json['draft'] != false || json['prerelease'] != false) {
      throw const FormatException('该版本不是正式发布版本');
    }
    final page = Uri.parse(json['html_url'] as String);
    if (page.scheme != 'https' ||
        page.host != 'github.com' ||
        !page.path.startsWith('/$updateRepository/releases/') ||
        page.userInfo.isNotEmpty) {
      throw const FormatException('版本页面地址无效');
    }
    return AppRelease(
      version: AppVersion.parse(json['tag_name'] as String),
      notes: (json['body'] as String?)?.trim() ?? '',
      publishedAt: DateTime.parse(json['published_at'] as String),
      page: page,
      assets: [
        for (final value in json['assets'] as List)
          if ((value as Map<String, dynamic>)['name'] case final String name
              when name.endsWith('.apk'))
            UpdateAsset.fromJson(value),
      ],
    );
  }

  final AppVersion version;
  final String notes;
  final DateTime publishedAt;
  final Uri page;
  final List<UpdateAsset> assets;

  UpdateAsset? assetFor(List<String> supportedAbis) {
    if (supportedAbis.isEmpty) return null;
    final name = 'app-${supportedAbis.first}-release.apk';
    final matches = assets.where((asset) => asset.name == name).toList();
    return matches.length == 1 ? matches.single : null;
  }

  Map<String, dynamic> toJson() => {
    'tag_name': version.tag,
    'body': notes,
    'published_at': publishedAt.toIso8601String(),
    'html_url': page.toString(),
    'draft': false,
    'prerelease': false,
    'assets': [for (final asset in assets) asset.toJson()],
  };
}

class InstalledApp {
  const InstalledApp({
    required this.version,
    required this.canInstall,
    required this.android,
    this.abis = const [],
    this.debug = false,
  });

  final AppVersion version;
  final bool canInstall, android, debug;
  final List<String> abis;
}

enum UpdateDownloadStatus {
  queued,
  running,
  waiting,
  complete,
  verifying,
  ready,
  failed,
}

class UpdateDownload {
  const UpdateDownload({
    required this.id,
    required this.version,
    required this.status,
    required this.received,
    required this.total,
    this.reason,
  });

  factory UpdateDownload.fromJson(Map<String, dynamic> json) => UpdateDownload(
    id: json['id'] as int,
    version: AppVersion.parse(json['tag'] as String),
    status: UpdateDownloadStatus.values.byName(json['status'] as String),
    received: json['received'] as int? ?? 0,
    total: json['total'] as int? ?? 0,
    reason: json['reason'] as String?,
  );

  final int id, received, total;
  final AppVersion version;
  final UpdateDownloadStatus status;
  final String? reason;
  bool get active => switch (status) {
    UpdateDownloadStatus.queued ||
    UpdateDownloadStatus.running ||
    UpdateDownloadStatus.waiting ||
    UpdateDownloadStatus.complete ||
    UpdateDownloadStatus.verifying => true,
    _ => false,
  };
  double? get progress => total > 0 ? (received / total).clamp(0, 1) : null;
}

class AppUpdateException implements Exception {
  const AppUpdateException(this.message);
  final String message;
  @override
  String toString() => message;
}
