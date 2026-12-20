import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:where_my_money/data/media/android_platform_media_adapter.dart';
import 'package:where_my_money/domain/ports/platform_media_adapter.dart';
import 'package:where_my_money/domain/value_objects/attachment_limits.dart';

import '../support/p1_5a_fixtures.dart';
import '../support/p1_6_fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channelName = 'wmm_p1_6_test_media';
  const channel = MethodChannel(channelName);
  late Directory root;
  late AndroidPlatformMediaAdapter adapter;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('wmm_media_adapter_');
    adapter = AndroidPlatformMediaAdapter(
      channel: channel,
      createTempDirectory: () => root.createTemp('wmm-media-'),
    );
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('pickImages passes limits and MIME types, reads copied files and cleans the temp directory', () async {
    final png = decodablePngBytes(width: 12, height: 8, red: 1);
    final jpeg = jpegImageBytes(width: 9, height: 7);
    late Map<Object?, Object?> arguments;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          expect(call.method, 'pickImages');
          arguments = call.arguments as Map<Object?, Object?>;
          final directory = Directory(arguments['tempDirPath']! as String);
          final first = File(p.join(directory.path, 'image-0.part'))
            ..writeAsBytesSync(png);
          final second = File(p.join(directory.path, 'image-1.part'))
            ..writeAsBytesSync(jpeg);
          return {
            'status': 'completed',
            'files': [
              {'path': first.path, 'displayName': 'photo'},
              {'path': second.path, 'displayName': 'receipt.jpg'},
            ],
          };
        });
    final result = await adapter.pickImages(
      maxBytes: maxAttachmentBytes,
      maxCount: 3,
    );
    expect(arguments['maxBytes'], maxAttachmentBytes);
    expect(arguments['maxCount'], 3);
    expect(arguments['mimeTypes'], ['image/png', 'image/jpeg', 'image/webp']);
    expect(result, hasLength(2));
    expect(result[0].displayName, 'photo.png');
    expect(result[0].bytes, png);
    expect(result[1].displayName, 'receipt.jpg');
    expect(result[1].bytes, jpeg);
    expect(await root.list().toList(), isEmpty);
  });

  test('pickImages maps cancellation, size rejection and platform permission errors and always cleans temp files', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          return {'status': 'cancelled'};
        });
    expect(await adapter.pickImages(maxBytes: 100, maxCount: 2), isEmpty);
    expect(await root.list().toList(), isEmpty);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          final arguments = call.arguments as Map<Object?, Object?>;
          final directory = Directory(arguments['tempDirPath']! as String);
          final file = File(p.join(directory.path, 'too-large.part'))
            ..writeAsBytesSync(List<int>.filled(11, 1));
          return {
            'status': 'completed',
            'files': [
              {'path': file.path, 'displayName': 'too-large.png'},
            ],
          };
        });
    await expectLater(
      adapter.pickImages(maxBytes: 10, maxCount: 2),
      throwsA(
        isA<PlatformMediaFailure>().having(
          (error) => error.kind,
          'kind',
          PlatformMediaFailureKind.tooLarge,
        ),
      ),
    );
    expect(await root.list().toList(), isEmpty);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          throw PlatformException(code: 'permission_denied', message: 'denied');
        });
    await expectLater(
      adapter.pickImages(maxBytes: 10, maxCount: 2),
      throwsA(
        isA<PlatformMediaFailure>().having(
          (error) => error.kind,
          'kind',
          PlatformMediaFailureKind.permissionDenied,
        ),
      ),
    );
    expect(await root.list().toList(), isEmpty);
  });

  test('captureImage writes through a private target, maps cancel and cleans temporary files', () async {
    final png = decodablePngBytes(width: 10, height: 7, red: 88);
    late String requestedTarget;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          expect(call.method, 'captureImage');
          final arguments = call.arguments as Map<Object?, Object?>;
          requestedTarget = arguments['targetPath']! as String;
          final target = File(requestedTarget)..writeAsBytesSync(png);
          return {
            'status': 'completed',
            'path': target.path,
            'displayName': 'camera.png',
          };
        });
    final captured = await adapter.captureImage(maxBytes: maxAttachmentBytes);
    expect(requestedTarget, endsWith('camera.jpg'));
    expect(captured, isNotNull);
    expect(captured!.displayName, 'camera.png');
    expect(captured.bytes, png);
    expect(await root.list().toList(), isEmpty);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          return {'status': 'cancelled'};
        });
    expect(await adapter.captureImage(maxBytes: 10), isNull);
    expect(await root.list().toList(), isEmpty);
  });
}
