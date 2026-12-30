import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../domain/app_update.dart';

/// The platform boundary is injectable so local tests never install an APK.
class AppUpdatePlatform {
  static const channel = MethodChannel('wmm.kariscode.top/app_update');
  bool get android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<InstalledApp> installed() async {
    if (android) {
      final info = (await channel.invokeMapMethod<String, dynamic>('info'))!;
      return InstalledApp(
        version: AppVersion.parse('${info['version']}+${info['build']}'),
        canInstall: info['canInstall'] == true,
        android: true,
        debug: info['debug'] == true,
        abis: List<String>.from(info['abis'] as List),
      );
    }
    final info = await PackageInfo.fromPlatform();
    return InstalledApp(
      version: AppVersion.parse('${info.version}+${info.buildNumber}'),
      canInstall: false,
      android: false,
      debug: !kReleaseMode,
    );
  }

  Future<String?> readCache() async =>
      android ? channel.invokeMethod<String>('readCache') : null;

  Future<void> writeCache(String value) async {
    if (android) await channel.invokeMethod<void>('writeCache', value);
  }

  /// Returns the persisted task state. Completed downloads are moved through
  /// `verifying` to `ready` or `failed` by the Android adapter, so callers
  /// never need to invoke verification or re-read the task.
  Future<UpdateDownload?> task() async {
    if (!android) return null;
    final value = await channel.invokeMapMethod<String, dynamic>('task');
    return value == null ? null : UpdateDownload.fromJson(value);
  }

  Future<void> download(AppRelease release, UpdateAsset asset, String abi) =>
      channel.invokeMethod<void>('download', {
        'tag': release.version.tag,
        'version': release.version.name,
        'build': release.version.build,
        'abi': abi,
        'assetId': asset.id,
        'url': asset.url.toString(),
        'name': asset.name,
        'size': asset.size,
        'digest': asset.digest,
      });

  Future<void> cancel() => channel.invokeMethod<void>('cancel');
  Future<bool> install() async =>
      await channel.invokeMethod<bool>('install') ?? false;
  Future<void> openInstallSettings() =>
      channel.invokeMethod<void>('openInstallSettings');
}
