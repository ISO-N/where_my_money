import 'dart:convert';
import 'dart:io';

import 'package:where_my_money/domain/app_update.dart';

const releaseAbis = updateAbiOffsets;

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
      package.group(1) != updatePackageName ||
      int.parse(package.group(2)!) != updateVersionCode(version, abi) ||
      package.group(3) != version.name ||
      native != "'$abi'") {
    throw FormatException('$abi APK 的包名、版本号、构建号或架构与发布信息不一致');
  }
}

String normalizeCertificateSha256(String value) {
  final normalized = value
      .trim()
      .replaceFirst(RegExp(r'^sha256:', caseSensitive: false), '')
      .replaceAll(':', '')
      .replaceAll(RegExp(r'\s+'), '')
      .toLowerCase();
  if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(normalized)) {
    throw const FormatException('签名证书 SHA-256 指纹格式无效');
  }
  return normalized;
}

String validateApkSigning(String apksignerOutput, String expectedFingerprint) {
  final expected = normalizeCertificateSha256(expectedFingerprint);
  if (!RegExp(r'^Verifies\s*$', multiLine: true).hasMatch(apksignerOutput)) {
    throw const FormatException('APK 签名验证未通过');
  }
  final signerCount = RegExp(
    r'^Number of signers:\s*(\d+)\s*$',
    multiLine: true,
  ).firstMatch(apksignerOutput)?.group(1);
  if (signerCount != '1') {
    throw const FormatException('APK 必须且只能包含一个签名者');
  }
  final fingerprints = {
    for (final match in RegExp(
      r'^(?:Signer(?: #\d+)?|V[1-3](?:\.\d+)? Signer(?: #\d+)?):?'
      r'(?: \([^\r\n]*\))? certificate SHA-256 digest:\s*([0-9a-fA-F:]+)\s*$',
      multiLine: true,
    ).allMatches(apksignerOutput))
      normalizeCertificateSha256(match.group(1)!),
  };
  if (fingerprints.isEmpty) {
    throw const FormatException('无法从 apksigner 输出读取 APK 签名证书 SHA-256 指纹');
  }
  if (fingerprints.length != 1 || fingerprints.single != expected) {
    throw FormatException(
      'APK 签名证书与已固定的发布证书不一致'
      '（预期：$expected；实际：${fingerprints.join('、')}）',
    );
  }
  return fingerprints.single;
}

Future<void> main(List<String> args) async {
  try {
    if (args.isEmpty || args.length.isEven) {
      throw const FormatException(
        '用法：dart run tool/verify_release.dart TAG [--previous-file JSON] '
        '[--apk-dir DIR --aapt PATH --apksigner PATH --expected-cert-sha256 FINGERPRINT]',
      );
    }
    final options = <String, String>{};
    for (var i = 1; i < args.length; i += 2) {
      if (!{
        '--previous-file',
        '--apk-dir',
        '--aapt',
        '--apksigner',
        '--expected-cert-sha256',
      }.contains(args[i])) {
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
      final apksigner = options['--apksigner'];
      if (apksigner == null) {
        throw const FormatException('校验 APK 时必须提供 --apksigner');
      }
      final expectedFingerprint = options['--expected-cert-sha256'];
      if (expectedFingerprint == null) {
        throw const FormatException('校验 APK 时必须提供 --expected-cert-sha256');
      }
      normalizeCertificateSha256(expectedFingerprint);
      for (final abi in releaseAbis.keys) {
        final path = '$directory/${updateAssetName(abi)}';
        if (!await File(path).exists()) throw FormatException('缺少发布安装包 $path');
        final badging = await Process.run(aapt, ['dump', 'badging', path]);
        if (badging.exitCode != 0) throw FormatException('无法读取 APK $path');
        validateApkBadging(badging.stdout as String, version, abi);
        final signing = await Process.run(apksigner, [
          'verify',
          '--verbose',
          '--print-certs',
          path,
        ]);
        if (signing.exitCode != 0) {
          throw FormatException('APK 签名验证失败 $path：${signing.stderr}');
        }
        validateApkSigning(
          '${signing.stdout}${signing.stderr}',
          expectedFingerprint,
        );
      }
    }
    stdout.writeln('Release ${version.tag} 校验通过');
  } on Object catch (error) {
    stderr.writeln('Release 校验失败：$error');
    exitCode = 1;
  }
}
