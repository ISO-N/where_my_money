import 'package:flutter/foundation.dart';

import '../../../../app/ledger_store.dart';
import '../../../../domain/models/app_update.dart';
import '../../../../domain/repositories/app_update_repository.dart';

/// Stage of the update page. Exactly one stage renders at a time, so the
/// buttons of a stage can never appear next to the ones of another.
enum AppUpdateStage {
  /// Asking the release service for the latest version.
  checking,

  /// The running install is already the latest release.
  upToDate,

  /// A newer release exists and its APK can be downloaded.
  updateAvailable,

  /// APK bytes are arriving.
  downloading,

  /// The APK is stored and the system installer can be opened.
  downloaded,

  /// The system installer is being opened.
  installing,

  /// The last action failed; [AppUpdateViewModel.errorMessage] explains why.
  failed,
}

/// State machine of the update page.
///
/// The page checks once when it opens and only on an explicit retry or check
/// afterwards: no polling, no background download, no startup check. All work
/// goes through [LedgerStore.updates], so the widget tests replace the network
/// and the installer with a double.
class AppUpdateViewModel extends ChangeNotifier {
  AppUpdateViewModel({required this.store});

  final LedgerStore store;

  AppUpdateStage _stage = AppUpdateStage.checking;
  AppInstallInfo? _install;
  AppRelease? _release;
  AppUpdateAsset? _asset;
  DownloadedAppUpdate? _saved;
  AppDownloadProgress? _progress;
  String? _errorMessage;
  String? _installMessage;
  bool _needsInstallPermission = false;
  bool _disposed = false;

  /// Bumped by every download and cancel, so a cancelled transfer cannot write
  /// its result into the page.
  int _downloadGeneration = 0;

  /// Whether a check, download or install is still running.
  bool _busy = false;

  AppUpdateStage get stage => _stage;

  /// Identity of the running install, null until the first check answered.
  AppInstallInfo? get installInfo => _install;

  /// Latest release, null while checking or after a failed check.
  AppRelease? get release => _release;

  /// APK of this device's ABI; null when the release has none.
  AppUpdateAsset? get asset => _asset;

  /// APK already on disk for this release.
  DownloadedAppUpdate? get saved => _saved;

  /// Progress of the running download, null in every other stage.
  AppDownloadProgress? get progress => _progress;

  /// Why the last check or download failed.
  String? get errorMessage => _errorMessage;

  /// Feedback of the last install attempt.
  String? get installMessage => _installMessage;

  /// Whether the installer needs the "install unknown apps" grant.
  bool get needsInstallPermission => _needsInstallPermission;

  /// Whether the page may start a check right now.
  ///
  /// Every write on this page is driven by a stage, so a single busy flag is
  /// enough to keep a second check or download from starting mid-flight.
  bool get canCheck => !_busy;

  /// Whether the page may start a download right now.
  bool get canDownload =>
      _stage == AppUpdateStage.updateAvailable && _asset != null;

  /// Whether the page may open the system installer right now.
  bool get canInstall => _stage == AppUpdateStage.downloaded && _saved != null;

  /// Whether this install is a debug or profile build.
  ///
  /// Such a build has its own application id, so installing a release APK
  /// creates a second app instead of upgrading this one.
  bool get isDebugBuild => _install?.isDebugIdentity ?? !kReleaseMode;

  /// `X.Y.Z` of the running install, or the raw name when it has another
  /// shape.
  String? get currentVersionText => _install?.versionName;

  /// `X.Y.Z` of the latest release, null until it is known.
  String? get latestVersionText => _release?.version.toString();

  /// Release date as `YYYY-MM-DD` in UTC; null when the release has none.
  String? get publishedAtText {
    final publishedAt = _release?.publishedAt;
    if (publishedAt == null) {
      return null;
    }
    final utc = publishedAt.toUtc();
    final month = utc.month.toString().padLeft(2, '0');
    final day = utc.day.toString().padLeft(2, '0');
    return '${utc.year}-$month-$day';
  }

  /// Checks the latest release and every local fact the page shows.
  Future<void> check() async {
    if (_busy) {
      return;
    }
    _busy = true;
    _stage = AppUpdateStage.checking;
    _errorMessage = null;
    _installMessage = null;
    _needsInstallPermission = false;
    _progress = null;
    notifyListeners();

    final updates = store.updates;
    try {
      final install = _install ?? await updates.installInfo();
      _install = install;
      final release = await updates.latestRelease();
      _release = release;
      final current = install.version;
      if (current == null) {
        _fail('当前安装的版本号无法识别，无法比较更新');
        return;
      }
      _asset = await updates.deviceAsset(release);
      if (release.version > current) {
        _saved = await updates.savedUpdate(release);
        _stage = _saved == null
            ? AppUpdateStage.updateAvailable
            : AppUpdateStage.downloaded;
      } else {
        // Nothing to install: drop leftovers so an outdated APK cannot be
        // offered again after the next release.
        await updates.discardSaved((_) => false);
        _saved = null;
        _stage = AppUpdateStage.upToDate;
      }
    } on AppUpdateFailure catch (failure) {
      _fail(failure.message);
    } on Object {
      _fail('检查更新失败，请稍后重试');
    } finally {
      _busy = false;
    }
    _notify();
  }

  /// Downloads the APK of the current release.
  Future<void> download() async {
    final release = _release;
    final asset = _asset;
    if (!canDownload || release == null || asset == null) {
      return;
    }
    final generation = ++_downloadGeneration;
    _busy = true;
    _stage = AppUpdateStage.downloading;
    _errorMessage = null;
    _installMessage = null;
    _progress = AppDownloadProgress(
      receivedBytes: 0,
      totalBytes: asset.byteSize,
    );
    notifyListeners();

    try {
      final saved = await store.updates.download(
        release,
        asset,
        onProgress: (AppDownloadProgress progress) {
          if (generation != _downloadGeneration || _disposed) {
            return;
          }
          _progress = progress;
          notifyListeners();
        },
      );
      if (generation != _downloadGeneration) {
        return;
      }
      _saved = saved;
      _progress = null;
      _stage = AppUpdateStage.downloaded;
    } on AppUpdateFailure catch (failure) {
      if (generation != _downloadGeneration) {
        return;
      }
      _progress = null;
      _fail(failure.message);
    } on Object {
      if (generation != _downloadGeneration) {
        return;
      }
      _progress = null;
      _fail('下载失败，请稍后重试');
    } finally {
      if (generation == _downloadGeneration) {
        _busy = false;
      }
    }
    _notify();
  }

  /// Stops the running download and returns to the download offer.
  void cancelDownload() {
    if (_stage != AppUpdateStage.downloading) {
      return;
    }
    // The repository deletes the partial file once its transfer stops; the
    // bumped generation keeps that cleanup away from this page.
    _downloadGeneration++;
    // The transfer is abandoned, so the page accepts a check or a new download
    // while the repository still cleans up the partial file.
    _busy = false;
    store.updates.cancelDownload();
    _progress = null;
    _stage = AppUpdateStage.updateAvailable;
    notifyListeners();
  }

  /// Hands the downloaded APK to the system installer.
  Future<void> install() async {
    final saved = _saved;
    if (!canInstall || saved == null) {
      return;
    }
    _busy = true;
    _stage = AppUpdateStage.installing;
    _installMessage = null;
    _needsInstallPermission = false;
    notifyListeners();

    try {
      final result = await store.updates.install(saved);
      if (_disposed) {
        return;
      }
      switch (result.outcome) {
        case AppInstallOutcome.started:
          _installMessage = '已打开系统安装器，请在系统界面确认安装。';
        case AppInstallOutcome.needsPermission:
          _needsInstallPermission = true;
        case AppInstallOutcome.failed:
          _installMessage = result.reason ?? '系统安装器拒绝安装，安装包已保留，可重试。';
      }
    } on AppUpdateFailure catch (failure) {
      if (_disposed) {
        return;
      }
      _installMessage = '${failure.message} 安装包已保留，可重试。';
    } finally {
      _busy = false;
    }
    _stage = AppUpdateStage.downloaded;
    _notify();
  }

  /// Opens the per app "install unknown apps" settings screen.
  Future<void> openInstallPermissionSettings() async {
    final opened = await store.updates.openInstallPermissionSettings();
    if (_disposed) {
      return;
    }
    _installMessage = opened
        ? '已打开系统授权页，请允许安装未知应用后返回重试。'
        : '请在系统设置中允许本应用安装未知应用后返回重试。';
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    // Leaving the page cancels the transfer; a stored APK is unaffected.
    if (_stage == AppUpdateStage.downloading) {
      _downloadGeneration++;
      store.updates.cancelDownload();
    }
    super.dispose();
  }

  void _fail(String message) {
    _errorMessage = message;
    _stage = AppUpdateStage.failed;
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }
}
