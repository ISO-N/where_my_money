import 'dart:convert';
import 'dart:io';

import 'package:where_my_money/domain/app_update.dart';

const releaseAbis = {'armeabi-v7a': 1000, 'arm64-v8a': 2000, 'x86_64': 4000};

AppVersion validateReleaseVersion(
  String tag,
  String pubspec,
  List<dynamic> previous,
) {
  final versionText = RegExp(
    r'^version:\s*(\S+)\s*$',
    multiLine: true,
  ).firstMatch(pubspec)?.group(1);
  if (versionText == null) throw const FormatException('pubspec.yaml 缺少版本号');
  final version = AppVersion.parse(versionText);
  if (tag != version.tag) {
    throw FormatException('发布标签必须为 ${version.tag}，实际为 $tag');
  }
  final releases = previous.expand((value) => value is List ? value : [value]);
  for (final value in releases) {
    final release = value as Map<String, dynamic>;
    if (release['draft'] == true ||
        release['prerelease'] == true ||
        release['tag_name'] == tag) {
      continue;
    }
    final older = AppVersion.parse(release['tag_name'] as String);
    if (version.compareTo(older) <= 0 || version.build <= older.build) {
      throw FormatException('版本和构建号必须高于已有正式版 ${older.tag}');
    }
  }
  return version;
}

void validateApkBadging(String badging, AppVersion version, String abi) {
  final package = RegExp(
    "^package: name='([^']+)' versionCode='([0-9]+)' versionName='([^']+)'",
    multiLine: true,
  ).firstMatch(badging);
  final native = RegExp(
    r"^native-code:\s*(.*)$",
    multiLine: true,
  ).firstMatch(badging)?.group(1)?.trim();
  if (package == null ||
      package.group(1) != 'wmm.kariscode.top' ||
      int.parse(package.group(2)!) != version.build + releaseAbis[abi]! ||
      package.group(3) != version.name ||
      native != "'$abi'") {
    throw FormatException('$abi APK 的包名、版本号、构建号或架构与发布信息不一致');
  }
}

Future<void> main(List<String> args) async {
  try {
    if (args.isEmpty || args.length.isEven) {
      throw const FormatException(
        '用法：dart run tool/verify_release.dart TAG [--previous-file JSON] [--apk-dir DIR --aapt PATH]',
      );
    }
    final options = <String, String>{};
    for (var i = 1; i < args.length; i += 2) {
      if (!{'--previous-file', '--apk-dir', '--aapt'}.contains(args[i])) {
        throw FormatException('未知参数 ${args[i]}');
      }
      options[args[i]] = args[i + 1];
    }
    final previous = options['--previous-file'] == null
        ? <dynamic>[]
        : jsonDecode(await File(options['--previous-file']!).readAsString())
              as List<dynamic>;
    final version = validateReleaseVersion(
      args.first,
      await File('pubspec.yaml').readAsString(),
      previous,
    );
    if (options['--apk-dir'] case final directory?) {
      final aapt = options['--aapt'];
      if (aapt == null) throw const FormatException('校验 APK 时必须提供 --aapt');
      for (final abi in releaseAbis.keys) {
        final path = '$directory/app-$abi-release.apk';
        if (!await File(path).exists()) throw FormatException('缺少发布安装包 $path');
        final result = await Process.run(aapt, ['dump', 'badging', path]);
        if (result.exitCode != 0) throw FormatException('无法读取 APK $path');
        validateApkBadging(result.stdout as String, version, abi);
      }
    }
    stdout.writeln('Release ${version.tag} 校验通过');
  } on Object catch (error) {
    stderr.writeln('Release 校验失败：$error');
    exitCode = 1;
  }
}
