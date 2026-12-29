import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../domain/app_update.dart';
import '../services/app_update_platform.dart';
import '../services/github_release_service.dart';

class AppUpdateRepository extends ChangeNotifier {
  AppUpdateRepository({
    AppUpdatePlatform? platform,
    GitHubReleaseService? releases,
    DateTime Function()? now,
  }) : _platform = platform ?? AppUpdatePlatform(),
       _releases = releases ?? GitHubReleaseService(),
       _now = now ?? DateTime.now;

  final AppUpdatePlatform _platform;
  final GitHubReleaseService _releases;
  final DateTime Function() _now;
  Future<void>? _opening;
  bool _disposed = false, _refreshing = false;
  bool loading = true, checking = false, working = false;
  InstalledApp? installed;
  AppRelease? release;
  DateTime? checkedAt;
  UpdateDownload? download;
  String? loadError, checkError, taskError;

  bool get hasUpdate =>
      installed != null &&
      release != null &&
      release!.version.compareTo(installed!.version) > 0;
  UpdateAsset? get asset => release?.assetFor(installed?.abis ?? const []);
  bool get canDownload =>
      hasUpdate &&
      installed!.canInstall &&
      asset != null &&
      !working &&
      (download == null || download!.status == UpdateDownloadStatus.failed);

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  Future<void> initialize() => _opening ??= _initialize();

  Future<void> _initialize() async {
    loading = true;
    loadError = null;
    _changed();
    try {
      installed = await _platform.installed();
      final cache = await _platform.readCache();
      if (cache != null) {
        try {
          final value = jsonDecode(cache) as Map<String, dynamic>;
          final cachedRelease = value['release'];
          final cachedTime = DateTime.parse(value['checkedAt'] as String);
          final parsed = cachedRelease == null
              ? null
              : AppRelease.fromJson(cachedRelease as Map<String, dynamic>);
          release = parsed;
          checkedAt = cachedTime;
        } on Object {
          loadError = '本机更新缓存无法读取，请重新检查更新';
        }
      }
      await _readTask();
    } on Object catch (error) {
      loadError = _message(error, '无法读取应用更新信息，请重试');
    } finally {
      loading = false;
      _changed();
    }
  }

  Future<void> retryInitialization() async {
    if (loading) return;
    _opening = null;
    await initialize();
  }

  Future<void> check() async {
    await initialize();
    if (checking || installed == null) return;
    checking = true;
    checkError = null;
    _changed();
    try {
      final latest = await _releases.latest();
      release = latest;
      checkedAt = _now();
      loadError = null;
      await _platform.writeCache(
        jsonEncode({
          'checkedAt': checkedAt!.toIso8601String(),
          'release': release?.toJson(),
        }),
      );
    } on Object catch (error) {
      checkError = _message(error, '检查更新失败，请检查网络后重试');
    } finally {
      checking = false;
      _changed();
    }
  }

  Future<void> refreshDownload() async {
    await initialize();
    if (_refreshing || working) return;
    _refreshing = true;
    try {
      await _readTask();
    } on Object catch (error) {
      taskError = _message(error, '无法读取下载任务，请重试');
    } finally {
      _refreshing = false;
      _changed();
    }
  }

  Future<void> _readTask() async {
    download = await _platform.task();
    final current = download;
    if (current == null) return;
    if (installed != null &&
        current.version.compareTo(installed!.version) <= 0) {
      await _platform.cancel();
      download = null;
      return;
    }
    if (current.status == UpdateDownloadStatus.complete) {
      download = UpdateDownload(
        id: current.id,
        version: current.version,
        status: UpdateDownloadStatus.verifying,
        received: current.received,
        total: current.total,
      );
      _changed();
      try {
        await _platform.verify();
      } on Object catch (error) {
        taskError = _message(error, '安装包校验失败，请重新下载');
      }
      download = await _platform.task();
    }
  }

  Future<void> startDownload() async {
    if (!canDownload) return;
    await _work(() async {
      if (download != null) await _platform.cancel();
      await _platform.download(release!, asset!, installed!.abis.first);
      await _readTask();
    }, '无法开始下载，请稍后重试');
  }

  Future<void> cancelDownload() async {
    if (working) return;
    await _work(() async {
      await _platform.cancel();
      download = null;
    }, '取消下载失败，请重试');
  }

  /// False means that the user must grant the install-source permission.
  /// A successful launch does not imply a successful installation.
  Future<bool?> install() async {
    if (working || download?.status != UpdateDownloadStatus.ready) return null;
    bool? launched;
    await _work(() async {
      try {
        launched = await _platform.install();
      } finally {
        download = await _platform.task();
      }
    }, '无法打开系统安装器，请重试');
    return launched;
  }

  Future<void> openInstallSettings() =>
      _work(_platform.openInstallSettings, '无法打开安装授权设置，请在系统设置中允许安装应用');

  Future<void> _work(Future<void> Function() action, String fallback) async {
    if (working) return;
    working = true;
    taskError = null;
    _changed();
    try {
      await action();
    } on Object catch (error) {
      taskError = _message(error, fallback);
    } finally {
      working = false;
      _changed();
    }
  }

  String _message(Object error, String fallback) => switch (error) {
    AppUpdateException() => error.message,
    PlatformException(message: final String message) => message,
    _ => fallback,
  };

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
