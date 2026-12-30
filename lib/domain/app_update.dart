import 'update_contract.g.dart';

export 'update_contract.g.dart';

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
    final source = RegExp.escape(updateTagPattern)
        .replaceAll(RegExp.escape('{major}'), r'(0|[1-9][0-9]*)')
        .replaceAll(RegExp.escape('{minor}'), r'(0|[1-9][0-9]*)')
        .replaceAll(RegExp.escape('{patch}'), r'(0|[1-9][0-9]*)')
        .replaceAll(RegExp.escape('{build}'), r'([1-9][0-9]*)');
    final match = RegExp(
      source.startsWith('v') ? '^v?${source.substring(1)}\$' : '^$source\$',
    ).firstMatch(value);
    if (match == null) throw const FormatException('版本格式无效');
    final parts = [for (var i = 1; i <= 4; i++) int.tryParse(match.group(i)!)];
    if (parts.any((part) => part == null) ||
        parts[3]! < updateMinBuild ||
        parts[3]! > updateMaxBuild) {
      throw const FormatException('版本数字超出范围');
    }
    return AppVersion(parts[0]!, parts[1]!, parts[2]!, parts[3]!);
  }

  final int major, minor, patch, build;
  String get name => '$major.$minor.$patch';
  String get label => '$name（构建 $build）';
  String get tag => updateTagPattern
      .replaceAll('{major}', '$major')
      .replaceAll('{minor}', '$minor')
      .replaceAll('{patch}', '$patch')
      .replaceAll('{build}', '$build');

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

String updateAssetName(String abi) {
  if (!updateAbiOffsets.containsKey(abi)) {
    throw FormatException('不支持的设备架构 $abi');
  }
  return updateAssetPattern.replaceAll('{abi}', abi);
}

int updateVersionCode(AppVersion version, String abi) {
  if (version.build < updateMinBuild || version.build > updateMaxBuild) {
    throw const FormatException('安装包构建号超出范围');
  }
  final offset = updateAbiOffsets[abi];
  if (offset == null) throw FormatException('不支持的设备架构 $abi');
  final code = version.build + offset;
  if (code > 0x7fffffff) throw const FormatException('安装包构建号超出范围');
  return code;
}

final Set<String> updateAssetNames = {
  for (final abi in updateAbiOffsets.keys)
    updateAssetPattern.replaceAll('{abi}', abi),
};

class UpdateAsset {
  const UpdateAsset({
    required this.id,
    required this.name,
    required this.size,
    required this.url,
    this.digest,
  });

  factory UpdateAsset.fromJson(Map<String, dynamic> json) {
    final urlValue = json['browser_download_url'];
    final name = json['name'];
    final id = json['id'];
    final size = json['size'];
    if (urlValue is! String || name is! String || id is! int || size is! int) {
      throw const FormatException('安装包信息无效');
    }
    final url = Uri.parse(urlValue);
    if (url.scheme != 'https' ||
        url.host != 'github.com' ||
        !url.path.startsWith('/$updateRepository/releases/download/') ||
        url.userInfo.isNotEmpty ||
        !updateAssetNames.contains(name) ||
        id <= 0 ||
        size <= 0) {
      throw const FormatException('安装包信息无效');
    }
    final digest = json['digest'] as String?;
    if (digest != null &&
        !RegExp(r'^sha256:[0-9a-fA-F]{64}$').hasMatch(digest)) {
      throw const FormatException('安装包校验信息无效');
    }
    return UpdateAsset(
      id: id,
      name: name,
      size: size,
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
    final pageValue = json['html_url'];
    final tagValue = json['tag_name'];
    final publishedValue = json['published_at'];
    final assetsValue = json['assets'];
    if (pageValue is! String ||
        tagValue is! String ||
        publishedValue is! String ||
        assetsValue is! List) {
      throw const FormatException('版本信息无效');
    }
    final page = Uri.parse(pageValue);
    if (page.scheme != 'https' ||
        page.host != 'github.com' ||
        !page.path.startsWith('/$updateRepository/releases/') ||
        page.userInfo.isNotEmpty) {
      throw const FormatException('版本页面地址无效');
    }
    final version = AppVersion.parse(tagValue);
    final assets = <UpdateAsset>[];
    for (final value in assetsValue) {
      if (value is! Map) {
        throw const FormatException('安装包信息无效');
      }
      final asset = Map<String, dynamic>.from(value);
      if (asset['id'] is! int ||
          asset['name'] is! String ||
          asset['size'] is! int ||
          asset['browser_download_url'] is! String) {
        throw const FormatException('安装包信息无效');
      }
      final name = asset['name'] as String;
      if (updateAssetNames.contains(name)) {
        assets.add(UpdateAsset.fromJson(asset));
      }
    }
    return AppRelease(
      version: version,
      notes: (json['body'] as String?)?.trim() ?? '',
      publishedAt: DateTime.parse(publishedValue),
      page: page,
      assets: assets,
    );
  }

  final AppVersion version;
  final String notes;
  final DateTime publishedAt;
  final Uri page;
  final List<UpdateAsset> assets;

  UpdateAsset? assetFor(List<String> supportedAbis) {
    if (supportedAbis.isEmpty) return null;
    final abi = supportedAbis.first;
    if (!updateAbiOffsets.containsKey(abi)) return null;
    final name = updateAssetName(abi);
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

  factory UpdateDownload.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final tag = json['tag'];
    final status = json['status'];
    if (id is! int || tag is! String || status is! String) {
      throw const FormatException('下载任务信息无效');
    }
    return UpdateDownload(
      id: id,
      version: AppVersion.parse(tag),
      status: status == UpdateDownloadStatus.complete.name
          ? UpdateDownloadStatus.verifying
          : UpdateDownloadStatus.values.byName(status),
      received: json['received'] as int? ?? 0,
      total: json['total'] as int? ?? 0,
      reason: json['reason'] as String?,
    );
  }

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
