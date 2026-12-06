import '../models/app_update.dart';
import '../services/app_version.dart';

/// Bytes received so far by an in flight download.
class AppDownloadProgress {
  const AppDownloadProgress({
    required this.receivedBytes,
    required this.totalBytes,
  });

  final int receivedBytes;

  /// Expected size from the response or the release asset, 0 when unknown.
  final int totalBytes;

  /// Completion ratio between 0 and 1, null when [totalBytes] is unknown.
  double? get fraction {
    if (totalBytes <= 0) {
      return null;
    }
    final value = receivedBytes / totalBytes;
    if (value < 0) {
      return 0;
    }
    return value > 1 ? 1 : value;
  }
}

/// Checks the latest release of this app and manages its downloaded APK.
///
/// No method touches HTTP or the file system from the caller's point of view:
/// the page only ever sees versions, sizes and outcomes, which keeps it
/// runnable in a widget test without a network or a device.
abstract interface class AppUpdateRepository {
  /// Identity and version of the running install.
  Future<AppInstallInfo> installInfo();

  /// Latest published, non prerelease release.
  ///
  /// Throws [AppUpdateFailure] with [AppUpdateFailureKind.offline] or
  /// [AppUpdateFailureKind.service] when the release information is not
  /// available; drafts and prereleases are never returned.
  Future<AppRelease> latestRelease();

  /// The asset of [release] built for this device's preferred ABI.
  ///
  /// Returns null when the release has no APK for that ABI.
  Future<AppUpdateAsset?> deviceAsset(AppRelease release);

  /// The APK already saved for this device, when it is not older than
  /// [release]; null otherwise.
  ///
  /// The answer comes from the files on disk, so it survives a process restart
  /// without any stored database state.
  Future<DownloadedAppUpdate?> savedUpdate(AppRelease release);

  /// Downloads [asset] and stores it under the version and ABI it belongs to.
  ///
  /// [onProgress] is called while bytes arrive. Throws [AppUpdateFailure] with
  /// [AppUpdateFailureKind.download] when the transfer fails or the stored size
  /// differs from the asset; a partial file is removed before throwing.
  Future<DownloadedAppUpdate> download(
    AppRelease release,
    AppUpdateAsset asset, {
    void Function(AppDownloadProgress progress)? onProgress,
  });

  /// Hands the stored APK of [update] to the system installer.
  ///
  /// A missing "install unknown apps" grant is reported as
  /// [AppInstallOutcome.needsPermission] rather than as a failure, and the APK
  /// stays on disk so the user can retry after granting it.
  Future<AppInstallResult> install(DownloadedAppUpdate update);

  /// Opens the per app "install unknown apps" settings screen.
  ///
  /// Returns false when the platform has no such screen.
  Future<bool> openInstallPermissionSettings();

  /// Stops the running [download] and deletes its partial file.
  ///
  /// Does nothing when no download is running; the pending [download] future
  /// then completes with an [AppUpdateFailure] of kind
  /// [AppUpdateFailureKind.download].
  void cancelDownload();

  /// Deletes saved APKs of this device for which [keep] is false.
  ///
  /// Called after a newer APK was stored, and when the page finds the running
  /// install already up to date, so at most one APK stays on disk.
  Future<void> discardSaved(bool Function(AppVersion version) keep);

  /// Releases the HTTP connection pool.
  void close();
}
