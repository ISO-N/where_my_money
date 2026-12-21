import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;

import 'p1_5a_fixtures.dart';

List<int> decodablePngBytes({
  int width = 8,
  int height = 6,
  int red = 0x33,
  int green = 0x88,
  int blue = 0xdd,
  int alpha = 0xff,
}) {
  final raw = <int>[];
  for (var y = 0; y < height; y++) {
    raw.add(0);
    for (var x = 0; x < width; x++) {
      final tint = (x + y) % 4;
      raw
        ..add((red + tint * 20) & 0xff)
        ..add((green + tint * 15) & 0xff)
        ..add((blue + tint * 10) & 0xff)
        ..add(alpha);
    }
  }
  final compressed = ZLibCodec(level: 6).encode(raw);
  final out = <int>[0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];
  appendPngChunk(out, 'IHDR', [
    (width >> 24) & 0xff,
    (width >> 16) & 0xff,
    (width >> 8) & 0xff,
    width & 0xff,
    (height >> 24) & 0xff,
    (height >> 16) & 0xff,
    (height >> 8) & 0xff,
    height & 0xff,
    8,
    6,
    0,
    0,
    0,
  ]);
  appendPngChunk(out, 'IDAT', compressed);
  appendPngChunk(out, 'IEND', const []);
  return out;
}

String sha256Hex(List<int> bytes) => crypto.sha256.convert(bytes).toString();
