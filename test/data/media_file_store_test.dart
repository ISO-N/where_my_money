import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:where_my_money/data/media/media_file_store.dart';
import 'package:where_my_money/domain/models/media_file.dart';
import 'package:where_my_money/domain/services/media_rules.dart';

import '../support/media_fixtures.dart';

PickedMediaFile picked(
  TempLedgerPlatform platform,
  String name,
  Uint8List bytes,
) => pickedMedia(platform, name, bytes);

Set<String> filesIn(TempLedgerPlatform platform, String subdirectory) =>
    mediaFilesIn(platform, subdirectory);

void main() {
  late TempLedgerPlatform platform;
  late MediaFileStore store;

  setUp(() {
    platform = TempLedgerPlatform();
    store = MediaFileStore(platform: platform);
  });

  tearDown(() => platform.dispose());

  group('format detection', () {
    test('recognises the supported image formats from their bytes', () {
      expect(detectMediaFormat(pngBytes()), MediaFormat.png);
      expect(detectMediaFormat(jpegBytes()), MediaFormat.jpeg);
      expect(detectMediaFormat(webpBytes()), MediaFormat.webp);
      expect(detectMediaFormat(svgBytes(validSvg)), MediaFormat.svg);
      expect(
        detectMediaFormat(svgBytes('<?xml version="1.0"?>$validSvg')),
        MediaFormat.svg,
      );
    });

    test('rejects unknown and truncated content', () {
      expect(detectMediaFormat(Uint8List.fromList('GIF89a'.codeUnits)), isNull);
      expect(detectMediaFormat(Uint8List(0)), isNull);
      expect(detectMediaFormat(Uint8List.fromList(<int>[0x89, 0x50])), isNull);
      expect(
        detectMediaFormat(Uint8List.fromList('not an image'.codeUnits)),
        isNull,
      );
    });

    test('size limits depend on the media kind', () {
      expect(maxBytesFor(MediaKind.receipt), kMaxReceiptImageBytes);
      expect(maxBytesFor(MediaKind.icon), kMaxIconFileBytes);
      expect(
        validateCopiedFile(
          kind: MediaKind.receipt,
          format: MediaFormat.svg,
          size: 100,
        ),
        isNotNull,
      );
      expect(
        validateCopiedFile(
          kind: MediaKind.receipt,
          format: MediaFormat.png,
          size: kMaxReceiptImageBytes + 1,
        ),
        '文件过大，请选择更小的文件',
      );
      expect(
        validateCopiedFile(
          kind: MediaKind.icon,
          format: MediaFormat.svg,
          size: kMaxSvgFileBytes + 1,
        ),
        isNotNull,
      );
      expect(
        validateCopiedFile(
          kind: MediaKind.icon,
          format: MediaFormat.png,
          size: 0,
        ),
        '文件为空',
      );
    });
  });

  group('SVG content rules', () {
    test('accepts a self contained icon', () {
      expect(validateSelfContainedSvg(validSvg), isNull);
      expect(
        validateSelfContainedSvg(
          '<svg xmlns="http://www.w3.org/2000/svg">'
          '<defs><linearGradient id="g"/></defs>'
          '<rect fill="url(#g)"/></svg>',
        ),
        isNull,
      );
    });

    test('rejects external references and active content', () {
      final invalid = <String, String>{
        'external image':
            '<svg><image href="https://example.com/a.png"/></svg>',
        'external link': '<svg><use href="other.svg#icon"/></svg>',
        'script': '<svg><script>alert(1)</script></svg>',
        'embedded bitmap': '<svg><image data="a.png"/></svg>',
        'foreign object': '<svg><foreignObject/></svg>',
        'entity': '<!DOCTYPE svg [<!ENTITY x SYSTEM "file:///etc/passwd">]>',
        'javascript uri': '<svg><a href="javascript:alert(1)"/></svg>',
        'external style': '<svg><style>.a{fill:url(https://x/y)}</style></svg>',
        'not svg at all': '<html><body/></html>',
      };
      invalid.forEach((String name, String content) {
        expect(validateSelfContainedSvg(content), isNotNull, reason: name);
      });
    });
  });

  group('staging and publishing', () {
    test('publishes a PNG receipt into its immutable path', () async {
      final source = picked(platform, 'receipt.PNG', pngBytes());
      final prepared = await store.stage(source, kind: MediaKind.receipt);

      expect(prepared.mimeType, 'image/png');
      expect(prepared.relativePath, startsWith('receipt/'));
      expect(prepared.relativePath, endsWith('.png'));
      expect(filesIn(platform, 'tmp'), hasLength(1));
      expect(filesIn(platform, 'receipt'), isEmpty);

      final published = await store.publish(prepared);
      expect(published.relativePath, prepared.relativePath);
      expect(filesIn(platform, 'tmp'), isEmpty);
      expect(filesIn(platform, 'receipt'), <String>{
        p.basename(published.relativePath),
      });
      final file = await store.fileFor(published.relativePath);
      expect(file.readAsBytesSync(), pngBytes());
      expect(await store.exists(published.relativePath), isTrue);

      // The original selection can disappear: the copy stays readable.
      File(source.path).deleteSync();
      expect(
        await (await store.fileFor(published.relativePath)).exists(),
        isTrue,
      );
    });

    test('publishes JPEG and WebP receipts with the right extension', () async {
      for (final (String name, Uint8List bytes, String extension)
          in <(String, Uint8List, String)>[
            ('photo.jpg', jpegBytes(), '.jpg'),
            ('scan.webp', webpBytes(), '.webp'),
          ]) {
        final prepared = await store.stage(
          picked(platform, name, bytes),
          kind: MediaKind.receipt,
        );
        expect(prepared.relativePath, endsWith(extension));
        expect(prepared.format.name, isNotEmpty);
      }
    });

    test('accepts PNG and self contained SVG icons', () async {
      final png = await store.stage(
        picked(platform, 'icon.png', pngBytes()),
        kind: MediaKind.icon,
      );
      expect(png.relativePath, startsWith('icon/'));
      expect(png.mimeType, 'image/png');

      final svg = await store.stage(
        picked(platform, 'icon.svg', svgBytes(validSvg)),
        kind: MediaKind.icon,
      );
      expect(svg.relativePath, startsWith('icon/'));
      expect(svg.relativePath, endsWith('.svg'));
      expect(svg.mimeType, 'image/svg+xml');
      final published = await store.publish(svg);
      final file = await store.fileFor(published.relativePath);
      expect(file.readAsStringSync(), validSvg);
    });

    test('rejects corrupt, unsupported and over limit inputs', () async {
      final cases = <String, PickedMediaFile>{
        'gif': picked(
          platform,
          'a.gif',
          Uint8List.fromList('GIF89a'.codeUnits),
        ),
        'corrupt': picked(
          platform,
          'a.png',
          Uint8List.fromList(<int>[0, 1, 2]),
        ),
        'empty': picked(platform, 'empty.png', Uint8List(0)),
        'external svg': picked(
          platform,
          'bad.svg',
          svgBytes('<svg><image href="https://x/y.png"/></svg>'),
        ),
        'oversize icon': picked(
          platform,
          'huge.png',
          Uint8List.fromList(<int>[
            ...pngBytes(),
            ...List<int>.filled(kMaxIconFileBytes, 0),
          ]),
        ),
      };
      for (final entry in cases.entries) {
        await expectLater(
          store.stage(entry.value, kind: MediaKind.icon),
          throwsA(isA<MediaFailure>()),
          reason: entry.key,
        );
      }
      // No staging or published file survives a rejected input.
      expect(filesIn(platform, 'tmp'), isEmpty);
      expect(filesIn(platform, 'icon'), isEmpty);
    });

    test('reports the selected file name with the failure', () async {
      final source = picked(platform, 'my-receipt.gif', Uint8List(4));
      try {
        await store.stage(source, kind: MediaKind.receipt);
        fail('expected a media failure');
      } on MediaFailure catch (failure) {
        expect(failure.fileName, 'my-receipt.gif');
        expect(failure.message, isNotEmpty);
      }
    });

    test('an unreadable source reports a file level failure', () async {
      final source = PickedMediaFile(
        path: p.join(platform.root.path, 'missing.png'),
        name: 'missing.png',
        byteSize: 0,
      );
      await expectLater(
        store.stage(source, kind: MediaKind.receipt),
        throwsA(
          isA<MediaFailure>().having(
            (MediaFailure failure) => failure.fileName,
            'file name',
            'missing.png',
          ),
        ),
      );
      expect(filesIn(platform, 'tmp'), isEmpty);
    });
  });

  group('interrupted protocol', () {
    test('a disk write failure removes the partial staging file', () async {
      final failing = MediaFileStore(
        platform: platform,
        hooks: <MediaIoStep, MediaIoHook>{
          MediaIoStep.beforeCopy: (MediaIoStep step, String path) {
            throw const FileSystemException('磁盘已满');
          },
        },
      );
      await expectLater(
        failing.stage(
          picked(platform, 'a.png', pngBytes()),
          kind: MediaKind.receipt,
        ),
        throwsA(isA<MediaFailure>()),
      );
      expect(filesIn(platform, 'tmp'), isEmpty);
      expect(filesIn(platform, 'receipt'), isEmpty);
    });

    test(
      'an interruption after the copy leaves a purgeable staging file',
      () async {
        final failing = MediaFileStore(
          platform: platform,
          hooks: <MediaIoStep, MediaIoHook>{
            MediaIoStep.copied: (MediaIoStep step, String path) {
              throw const FileSystemException('进程终止');
            },
          },
        );
        await expectLater(
          failing.stage(
            picked(platform, 'a.png', pngBytes()),
            kind: MediaKind.receipt,
          ),
          throwsA(isA<MediaFailure>()),
        );
        expect(filesIn(platform, 'tmp'), hasLength(1));
        expect(filesIn(platform, 'receipt'), isEmpty);

        // The next start removes the abandoned staging file.
        expect(await store.purgeTemporaryFiles(), 1);
        expect(filesIn(platform, 'tmp'), isEmpty);
      },
    );

    test('publishing after an interruption keeps the earlier file', () async {
      final first = await store.publish(
        await store.stage(
          picked(platform, 'first.png', pngBytes()),
          kind: MediaKind.receipt,
        ),
      );
      final second = await store.stage(
        picked(platform, 'second.png', pngBytes(padding: 32)),
        kind: MediaKind.receipt,
      );
      // The staging file disappears before the rename, as if the copy was
      // removed between the two phases.
      File(second.temporaryPath).deleteSync();

      await expectLater(store.publish(second), throwsA(isA<MediaFailure>()));
      expect(await store.exists(first.relativePath), isTrue);
      expect(filesIn(platform, 'receipt'), <String>{
        p.basename(first.relativePath),
      });
    });

    test('a crash after the rename leaves a complete published file', () async {
      final crashing = MediaFileStore(
        platform: platform,
        hooks: <MediaIoStep, MediaIoHook>{
          MediaIoStep.renamed: (MediaIoStep step, String path) {
            throw const FileSystemException('进程终止');
          },
        },
      );
      final prepared = await crashing.stage(
        picked(platform, 'a.png', pngBytes()),
        kind: MediaKind.receipt,
      );
      await expectLater(
        crashing.publish(prepared),
        throwsA(isA<MediaFailure>()),
      );
      // A file published before the database commit is a safe orphan for the
      // next cleanup pass, never a dangling reference.
      expect(filesIn(platform, 'receipt'), hasLength(1));
      expect(filesIn(platform, 'tmp'), isEmpty);
    });

    test('listing distinguishes staging from published files', () async {
      await store.publish(
        await store.stage(
          picked(platform, 'a.png', pngBytes()),
          kind: MediaKind.receipt,
        ),
      );
      final staged = await store.stage(
        picked(platform, 'b.png', pngBytes()),
        kind: MediaKind.icon,
      );
      final files = await store.listFiles();
      expect(files, hasLength(2));
      expect(
        files.where((StoredMediaFile file) => file.isTemporary),
        hasLength(1),
      );
      expect(
        files
            .where((StoredMediaFile file) => !file.isTemporary)
            .single
            .relativePath,
        startsWith('receipt/'),
      );
      expect(staged.relativePath, startsWith('icon/'));
    });

    test('a deleted published file is not reported as existing', () async {
      final published = await store.publish(
        await store.stage(
          picked(platform, 'a.png', pngBytes()),
          kind: MediaKind.receipt,
        ),
      );
      await store.deletePublished(published.relativePath);
      expect(await store.exists(published.relativePath), isFalse);
      // Deleting twice stays a no-op.
      await store.deletePublished(published.relativePath);
    });

    test(
      'a corrupt private copy is detectable without deleting the ledger',
      () async {
        final published = await store.publish(
          await store.stage(
            picked(platform, 'a.png', pngBytes()),
            kind: MediaKind.receipt,
          ),
        );
        final file = await store.fileFor(published.relativePath);
        file.writeAsBytesSync(<int>[1, 2, 3]);
        expect(await store.exists(published.relativePath), isTrue);
        expect(detectMediaFormat(file.readAsBytesSync()), isNull);
      },
    );
  });
}
