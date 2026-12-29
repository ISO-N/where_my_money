import 'dart:io';

import 'package:integration_test/integration_test_driver.dart';

Future<void> main() => integrationDriver(
  writeResponseOnFailure: true,
  responseDataCallback: (data) async {
    final result = Map<String, dynamic>.from(data ?? const {});
    final screenshots = result.remove('screenshots') as List<dynamic>? ?? [];
    final directory = Directory('build/integration_screenshots');
    if (screenshots.isNotEmpty) await directory.create(recursive: true);
    final paths = <String>[];
    for (final screenshot in screenshots.cast<Map<String, dynamic>>()) {
      final name = screenshot['screenshotName'] as String;
      final file = File('${directory.path}/$name.png');
      await file.writeAsBytes(
        (screenshot['bytes'] as List<dynamic>).cast<int>(),
      );
      paths.add(file.path);
    }
    if (paths.isNotEmpty) result['screenshots'] = paths;
    await writeResponseData(result);
  },
);
