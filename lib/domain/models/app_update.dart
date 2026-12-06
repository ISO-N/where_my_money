import '../services/app_version.dart';

/// Outcomes of handing a downloaded APK to the system installer.
enum AppInstallOutcome {
  /// The installer UI opened; the user still confirms the installation.
  started,

  /// The "install unknown apps" grant is missing, so nothing was opened.
  needsPermission,

  /// The installer refused or could not be started; [AppInstallResult.reason]
  /// carries the platform message.
  failed,
}

/// What happened when an APK was passed to the system installer.
class AppInstallResult {
  const AppInstallResult(this.outcome, {this.reason});

  final AppInstallOutcome outcome;

  /// System provided text, only set for [AppInstallOutcome.failed].
  final String? reason;

  bool get isStarted => outcome == AppInstallOutcome.started;
}

/// Identity and version of the running install.
class AppInstallInfo {
  const AppInstallInfo({
    required this.packageName,
    required this.versionName,
    required this.versionCode,
  });

  final String packageName;

  /// Raw `versionName` as Android reports it, e.g. `1.4.2`.
  final String versionName;

  /// Monotonic build number; split per ABI builds offset it, so it is never
  /// compared across releases.
  final int versionCode;

  /// Parsed [versionName], null when it is not a `X.Y.Z` version.
  AppVersion? get version => AppVersion.tryParse(versionName);

  /// Whether this install is a debug or profile build.
  ///
  /// Those builds share the `.debug` application id suffix, which is why they
  /// are a separate app on the device rather than an upgradable install.
  bool get isDebugIdentity => packageName.endsWith('.debug');
}

/// One downloadable APK of a release.
class AppUpdateAsset {
  const AppUpdateAsset({
    required this.name,
    required this.abi,
    required this.byteSize,
    required this.downloadUrl,
  });

  /// Asset file name, e.g. `where-my-money-1.4.2-arm64-v8a.apk`.
  final String name;

  /// ABI the asset is built for, e.g. `arm64-v8a`; empty when the name carries
  /// no recognizable ABI.
  final String abi;

  final int byteSize;

  /// HTTPS address of the asset; the download layer uses it as is.
  final String downloadUrl;
}

/// A published, non prerelease release of this app.
class AppRelease {
  const AppRelease({
    required this.version,
    this.publishedAt,
    required this.notes,
    required this.assets,
  });

  final AppVersion version;

  /// Publication time in UTC, null when the release does not report one.
  final DateTime? publishedAt;

  /// Release body as written by the publisher; may be empty.
  final String notes;

  final List<AppUpdateAsset> assets;

  /// The asset built for [abi], null when the release has none.
  AppUpdateAsset? assetFor(String abi) {
    for (final asset in assets) {
      if (asset.abi == abi) {
        return asset;
      }
    }
    return null;
  }
}

/// An APK of this machine's ABI that is already saved on the device.
class DownloadedAppUpdate {
  const DownloadedAppUpdate({
    required this.version,
    required this.abi,
    required this.byteSize,
  });

  final AppVersion version;
  final String abi;
  final int byteSize;
}

/// Why an update operation could not complete.
///
/// The kinds exist so the page can tell "the device is offline" apart from
/// "the release service is unhappy", which the specification requires.
enum AppUpdateFailureKind {
  /// No usable network: DNS, connect timeout or a dropped connection.
  offline,

  /// Reachable but unusable: rate limit, server error or unparsable payload.
  service,

  /// The latest release has no APK for this device's ABI.
  unsupportedAbi,

  /// The transfer failed or produced a file of the wrong size.
  download,

  /// The system installer refused or the file is gone.
  install,

  /// This build cannot check or install updates at all.
  unsupportedEnvironment,
}

/// Failure of a check, download or install.
class AppUpdateFailure implements Exception {
  const AppUpdateFailure(this.kind, this.message, {this.cause});

  final AppUpdateFailureKind kind;

  /// User facing Chinese sentence describing the failure.
  final String message;

  /// Underlying error, kept for debugging only; never shown to the user.
  final Object? cause;

  @override
  String toString() => 'AppUpdateFailure(${kind.name}): $message';
}
