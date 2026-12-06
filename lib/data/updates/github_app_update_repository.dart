import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../../domain/models/app_update.dart';
import '../../domain/repositories/app_update_repository.dart';
import '../../domain/services/app_version.dart';
import '../platform/ledger_platform.dart';

/// Update repository backed by the public GitHub Releases of this project.
///
/// Checking reads `releases/latest`, which excludes drafts and prereleases by
/// definition; downloading streams the chosen asset into
/// `<filesDir>/updates/`; installing hands the file to the system installer
/// through the platform channel.
///
/// The download state lives entirely on disk: the stored file name carries the
/// version and the ABI, so a fresh instance derives the same state after the
/// process was killed, without a database table or migration.
class GithubAppUpdateRepository implements AppUpdateRepository {
  GithubAppUpdateRepository({
    required this.platform,
    http.Client? client,
    this.repository = defaultRepository,
    this.requestTimeout = const Duration(seconds: 15),
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null;

  /// Public repository whose releases are offered.
  static const String defaultRepository = 'ISO-N/where_my_money';

  /// Directory below the app files directory that holds downloaded APKs.
  static const String updatesDirectoryName = 'updates';

  /// Prefix of every stored APK, followed by `<version>-<abi>.apk`.
  static const String fileNamePrefix = 'wmm-';

  /// ABIs a release asset may be built for.
  static const List<String> knownAbis = <String>[
    'arm64-v8a',
    'armeabi-v7a',
    'x86_64',
    'x86',
  ];

  static const String _userAgent = 'where-my-money-android';
  static const Map<String, String> _apiHeaders = <String, String>{
    'Accept': 'application/vnd.github+json',
    'User-Agent': _userAgent,
    'X-GitHub-Api-Version': '2022-11-28',
  };

  /// Matches a stored APK and captures its version and ABI.
  static final RegExp _storedFileName = RegExp(
    '^${RegExp.escape(fileNamePrefix)}(\\d+\\.\\d+\\.\\d+)-(.+)\\.apk\$',
  );

  /// Native services behind the download directory and the installer.
  final AppUpdatePlatform platform;

  final http.Client _client;
  final bool _ownsClient;

  /// `owner/name` of the repository whose releases are read.
  final String repository;

  /// Upper bound of the release query and of a pause while downloading.
  final Duration requestTimeout;

  /// Set by [cancelDownload]; checked while the APK bytes arrive.
  bool _cancelRequested = false;

  @override
  Future<AppInstallInfo> installInfo() =>
      _guardedPlatform(() => platform.installInfo());

  @override
  Future<AppRelease> latestRelease() async {
    final uri = Uri.parse(
      'https://api.github.com/repos/$repository/releases/latest',
    );
    final http.Response response;
    try {
      response = await _client
          .get(uri, headers: _apiHeaders)
          .timeout(requestTimeout);
    } on TimeoutException catch (error) {
      throw AppUpdateFailure(
        AppUpdateFailureKind.offline,
        '连接发布服务超时，请检查网络后重试',
        cause: error,
      );
    } on http.ClientException catch (error) {
      throw AppUpdateFailure(
        AppUpdateFailureKind.offline,
        '网络不可用，无法获取发布信息',
        cause: error,
      );
    } on IOException catch (error) {
      throw AppUpdateFailure(
        AppUpdateFailureKind.offline,
        '网络不可用，无法获取发布信息',
        cause: error,
      );
    }

    switch (response.statusCode) {
      case 200:
        break;
      case 403 || 429:
        // The unauthenticated API allows 60 requests per hour per address.
        throw const AppUpdateFailure(
          AppUpdateFailureKind.service,
          '发布服务暂时不可用（可能已触发访问频率限制），请稍后再试',
        );
      case 404:
        throw const AppUpdateFailure(
          AppUpdateFailureKind.service,
          '发布仓库还没有正式发布',
        );
      default:
        throw AppUpdateFailure(
          AppUpdateFailureKind.service,
          '获取发布信息失败（HTTP ${response.statusCode}），请稍后再试',
        );
    }
    return _parseRelease(response.body);
  }

  @override
  Future<AppUpdateAsset?> deviceAsset(AppRelease release) async {
    final abi = await _primaryAbi();
    if (abi == null) {
      return null;
    }
    return release.assetFor(abi);
  }

  @override
  Future<DownloadedAppUpdate?> savedUpdate(AppRelease release) async {
    final abi = await _primaryAbi();
    if (abi == null) {
      return null;
    }
    DownloadedAppUpdate? best;
    for (final saved in await _savedUpdates()) {
      if (saved.abi != abi || saved.version < release.version) {
        continue;
      }
      if (best == null || saved.version > best.version) {
        best = saved;
      }
    }
    return best;
  }

  @override
  Future<DownloadedAppUpdate> download(
    AppRelease release,
    AppUpdateAsset asset, {
    void Function(AppDownloadProgress progress)? onProgress,
  }) async {
    final directory = await _updatesDirectory(create: true);
    // A cancel that arrived between two downloads is meant for the run it was
    // requested in, never for this one.
    _cancelRequested = false;
    final target = File(
      p.join(directory.path, _fileName(release.version, asset.abi)),
    );
    final temporary = File('${target.path}.part');
    // A partial file from a cancelled or killed download is never resumed.
    await _deleteQuietly(temporary);

    final request = http.Request('GET', Uri.parse(asset.downloadUrl))
      ..headers.addAll(<String, String>{
        'Accept': 'application/octet-stream',
        'User-Agent': _userAgent,
      });
    final http.StreamedResponse response;
    try {
      response = await _client.send(request).timeout(requestTimeout);
    } on TimeoutException catch (error) {
      throw AppUpdateFailure(
        AppUpdateFailureKind.offline,
        '连接下载地址超时，请检查网络后重试',
        cause: error,
      );
    } on http.ClientException catch (error) {
      throw AppUpdateFailure(
        AppUpdateFailureKind.offline,
        '网络不可用，无法下载安装包',
        cause: error,
      );
    } on IOException catch (error) {
      throw AppUpdateFailure(
        AppUpdateFailureKind.offline,
        '网络不可用，无法下载安装包',
        cause: error,
      );
    }

    if (response.statusCode != 200) {
      await _drainQuietly(response.stream);
      throw AppUpdateFailure(
        AppUpdateFailureKind.download,
        '下载失败（HTTP ${response.statusCode}），请稍后再试',
      );
    }

    // The asset size is authoritative: the response length can be compressed
    // or missing, while the release metadata reports the exact APK size.
    final expected = asset.byteSize > 0
        ? asset.byteSize
        : response.contentLength ?? 0;
    var received = 0;
    final sink = temporary.openWrite();
    try {
      await for (final chunk in response.stream.timeout(requestTimeout)) {
        if (_cancelRequested) {
          // Leaving the loop cancels the subscription, so no more bytes are
          // written after the partial file is removed below.
          throw const AppUpdateFailure(AppUpdateFailureKind.download, '下载已取消');
        }
        sink.add(chunk);
        received += chunk.length;
        onProgress?.call(
          AppDownloadProgress(
            receivedBytes: received,
            totalBytes: expected > 0 ? expected : received,
          ),
        );
      }
      await sink.flush();
      await sink.close();
    } on Object catch (error) {
      await _closeQuietly(sink);
      await _deleteQuietly(temporary);
      if (error is AppUpdateFailure) {
        rethrow;
      }
      throw AppUpdateFailure(
        AppUpdateFailureKind.download,
        '下载中断，请检查网络后重试',
        cause: error,
      );
    }

    if (expected > 0 && received != expected) {
      await _deleteQuietly(temporary);
      throw AppUpdateFailure(
        AppUpdateFailureKind.download,
        '下载内容不完整（$received/$expected 字节），请重新下载',
      );
    }

    try {
      if (target.existsSync()) {
        target.deleteSync();
      }
      temporary.renameSync(target.path);
    } on FileSystemException catch (error) {
      await _deleteQuietly(temporary);
      throw AppUpdateFailure(
        AppUpdateFailureKind.download,
        '保存安装包失败，请检查存储空间',
        cause: error,
      );
    }

    // The new file is safely in place, so older APKs are no longer needed.
    await discardSaved((AppVersion version) => version >= release.version);
    return DownloadedAppUpdate(
      version: release.version,
      abi: asset.abi,
      byteSize: received,
    );
  }

  @override
  Future<AppInstallResult> install(DownloadedAppUpdate update) async {
    final directory = await _updatesDirectory(create: false);
    final file = File(
      p.join(directory.path, _fileName(update.version, update.abi)),
    );
    if (!file.existsSync()) {
      throw const AppUpdateFailure(
        AppUpdateFailureKind.install,
        '安装包已不存在，请重新下载',
      );
    }
    return _guardedPlatform(() => platform.installApk(file.path));
  }

  @override
  void cancelDownload() {
    _cancelRequested = true;
  }

  @override
  Future<bool> openInstallPermissionSettings() {
    return platform.openInstallPermissionSettings();
  }

  @override
  Future<void> discardSaved(bool Function(AppVersion version) keep) async {
    final directory = await _updatesDirectory(create: false);
    if (!directory.existsSync()) {
      return;
    }
    final List<File> files;
    try {
      files = directory.listSync().whereType<File>().toList();
    } on FileSystemException {
      // An unreadable directory counts as "nothing downloaded"; the page then
      // offers a fresh download instead of failing.
      return;
    }
    for (final file in files) {
      final name = p.basename(file.path);
      final match = _storedFileName.firstMatch(name);
      final version = match == null
          ? null
          : AppVersion.tryParse(match.group(1));
      final obsolete = version == null || !keep(version);
      if (obsolete) {
        await _deleteQuietly(file);
      }
    }
  }

  @override
  void close() {
    if (_ownsClient) {
      _client.close();
    }
  }

  /// Version of the device's preferred ABI, the only one worth installing.
  Future<String?> _primaryAbi() async {
    final abis = await _guardedPlatform(() => platform.supportedAbis());
    return abis.isEmpty ? null : abis.first;
  }

  Future<Directory> _updatesDirectory({required bool create}) async {
    final files = await _guardedPlatform(() => platform.appFilesPath());
    final directory = Directory(p.join(files, updatesDirectoryName));
    if (create) {
      try {
        directory.createSync(recursive: true);
      } on FileSystemException catch (error) {
        throw AppUpdateFailure(
          AppUpdateFailureKind.download,
          '无法创建下载目录，请检查存储空间',
          cause: error,
        );
      }
    }
    return directory;
  }

  Future<List<DownloadedAppUpdate>> _savedUpdates() async {
    final directory = await _updatesDirectory(create: false);
    if (!directory.existsSync()) {
      return const <DownloadedAppUpdate>[];
    }
    final List<File> files;
    try {
      files = directory.listSync().whereType<File>().toList();
    } on FileSystemException {
      return const <DownloadedAppUpdate>[];
    }
    final saved = <DownloadedAppUpdate>[];
    for (final file in files) {
      final match = _storedFileName.firstMatch(p.basename(file.path));
      if (match == null) {
        continue;
      }
      final version = AppVersion.tryParse(match.group(1));
      final abi = match.group(2);
      if (version == null || abi == null || !knownAbis.contains(abi)) {
        continue;
      }
      try {
        saved.add(
          DownloadedAppUpdate(
            version: version,
            abi: abi,
            byteSize: file.lengthSync(),
          ),
        );
      } on FileSystemException {
        // The file disappeared between listing and stat; treat it as absent.
      }
    }
    return saved;
  }

  /// Parses the release payload, rejecting anything that is not a stable
  /// release with a readable version.
  AppRelease _parseRelease(String body) {
    final Object? decoded;
    try {
      decoded = jsonDecode(body);
    } on FormatException catch (error) {
      throw AppUpdateFailure(
        AppUpdateFailureKind.service,
        '发布信息格式无法识别，请稍后再试',
        cause: error,
      );
    }
    if (decoded is! Map<String, Object?>) {
      throw const AppUpdateFailure(
        AppUpdateFailureKind.service,
        '发布信息格式无法识别，请稍后再试',
      );
    }
    // `releases/latest` already skips them, but a wrong repository or a
    // changed endpoint must never turn a prerelease into an upgrade.
    if (decoded['draft'] == true || decoded['prerelease'] == true) {
      throw const AppUpdateFailure(AppUpdateFailureKind.service, '发布仓库还没有正式发布');
    }
    final tag = decoded['tag_name'];
    final version = AppVersion.tryParse(tag is String ? tag : null);
    if (version == null) {
      throw const AppUpdateFailure(
        AppUpdateFailureKind.service,
        '最新发布的版本号无法识别，请稍后再试',
      );
    }
    final assets = <AppUpdateAsset>[];
    final rawAssets = decoded['assets'];
    if (rawAssets is List<Object?>) {
      for (final raw in rawAssets) {
        if (raw is! Map<String, Object?>) {
          continue;
        }
        final name = raw['name'];
        final url = raw['browser_download_url'];
        if (name is! String || url is! String) {
          continue;
        }
        final abi = _abiOf(name);
        if (abi == null) {
          continue;
        }
        final size = raw['size'];
        assets.add(
          AppUpdateAsset(
            name: name,
            abi: abi,
            byteSize: size is num ? size.toInt() : 0,
            downloadUrl: url,
          ),
        );
      }
    }
    final notes = decoded['body'];
    return AppRelease(
      version: version,
      publishedAt:
          _parseTime(decoded['published_at']) ??
          _parseTime(decoded['created_at']),
      notes: notes is String ? notes : '',
      assets: assets,
    );
  }

  /// ABI encoded in an asset name, null for anything that is not an APK of a
  /// known ABI (for example `SHA256SUMS.txt`).
  static String? _abiOf(String fileName) {
    if (!fileName.endsWith('.apk')) {
      return null;
    }
    for (final abi in knownAbis) {
      if (fileName.endsWith('-$abi.apk')) {
        return abi;
      }
    }
    return null;
  }

  static DateTime? _parseTime(Object? raw) {
    if (raw is! String) {
      return null;
    }
    return DateTime.tryParse(raw)?.toUtc();
  }

  static String _fileName(AppVersion version, String abi) =>
      '$fileNamePrefix$version-$abi.apk';

  Future<T> _guardedPlatform<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on UpdatePlatformUnavailable {
      throw const AppUpdateFailure(
        AppUpdateFailureKind.unsupportedEnvironment,
        kUpdateUnsupportedMessage,
      );
    }
  }

  static Future<void> _deleteQuietly(File file) async {
    try {
      if (file.existsSync()) {
        await file.delete();
      }
    } on FileSystemException {
      // Best effort: a leftover file is ignored by the naming scheme.
    }
  }

  static Future<void> _closeQuietly(IOSink sink) async {
    try {
      await sink.close();
    } on Object {
      // The write already failed; the caller reports the failure.
    }
  }

  static Future<void> _drainQuietly(Stream<List<int>> stream) async {
    try {
      await stream.drain<void>();
    } on Object {
      // The status code is what the caller reports.
    }
  }
}
