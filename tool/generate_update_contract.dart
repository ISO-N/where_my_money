import 'dart:convert';
import 'dart:io';

const _contractPath = 'tool/update_contract.json';
const _dartOutputPath = 'lib/domain/update_contract.g.dart';
const _kotlinOutputPath =
    'android/app/src/main/kotlin/wmm/kariscode/top/UpdateContract.kt';

Future<void> main(List<String> args) async {
  final check = args.contains('--check');
  if (args.any((argument) => argument != '--check')) {
    stderr.writeln('用法：dart run tool/generate_update_contract.dart [--check]');
    exitCode = 64;
    return;
  }
  final root = File.fromUri(Platform.script).parent.parent;
  final contract = jsonDecode(
    await File('${root.path}/$_contractPath').readAsString(),
  ) as Map<String, dynamic>;
  final outputs = {
    '${root.path}/$_dartOutputPath': _dartSource(contract),
    '${root.path}/$_kotlinOutputPath': _kotlinSource(contract),
  };
  if (check) {
    for (final entry in outputs.entries) {
      final file = File(entry.key);
      if (!file.existsSync() || await file.readAsString() != entry.value) {
        stderr.writeln('更新契约生成文件已过期：${entry.key}');
        exitCode = 1;
      }
    }
    if (exitCode == 0) stdout.writeln('更新契约与生成文件一致');
    return;
  }
  for (final entry in outputs.entries) {
    await File(entry.key).writeAsString(entry.value);
    stdout.writeln('已生成 ${entry.key}');
  }
}

String _dartSource(Map<String, dynamic> contract) {
  final offsets = (contract['abiOffsets'] as Map<String, dynamic>).entries;
  return '''// GENERATED CODE - DO NOT MODIFY BY HAND.
// Run: dart run tool/generate_update_contract.dart

const updateRepository = '${contract['repository']}';
const updatePackageName = '${contract['packageName']}';
const updateMinBuild = ${contract['minBuild']};
const updateMaxBuild = ${contract['maxBuild']};
const updateAssetPattern = '${contract['assetPattern']}';
const updateTagPattern = '${contract['tagPattern']}';
const updateAbiOffsets = <String, int>{
${offsets.map((entry) => "  '${entry.key}': ${entry.value},").join('\n')}
};
''';
}

String _kotlinSource(Map<String, dynamic> contract) {
  final offsets = (contract['abiOffsets'] as Map<String, dynamic>).entries;
  return '''// GENERATED CODE - DO NOT MODIFY BY HAND.
// Run: dart run tool/generate_update_contract.dart
package wmm.kariscode.top

internal object UpdateContract {
    const val repository = "${contract['repository']}"
    const val packageName = "${contract['packageName']}"
    const val minBuild = ${contract['minBuild']}L
    const val maxBuild = ${contract['maxBuild']}L
    const val assetPattern = "${contract['assetPattern']}"
    const val tagPattern = "${contract['tagPattern']}"
    val abiOffsets = mapOf(
${offsets.map((entry) => "        \"${entry.key}\" to ${entry.value}L,").join('\n')}
    )
}
''';
}
