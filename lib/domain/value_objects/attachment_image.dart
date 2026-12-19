import '../../core/errors/app_failure.dart';

final class AttachmentImageInfo {
  const AttachmentImageInfo({
    required this.mediaType,
    required this.widthPx,
    required this.heightPx,
  });

  final String mediaType;
  final int widthPx;
  final int heightPx;
}

const pngMediaType = 'image/png';
const jpegMediaType = 'image/jpeg';
const webpMediaType = 'image/webp';

AttachmentImageInfo parseAttachmentImage(List<int> bytes) {
  if (_matches(bytes, _pngSignature)) return _parsePng(bytes);
  if (bytes.length >= 2 && bytes[0] == 0xff && bytes[1] == 0xd8) {
    return _parseJpeg(bytes);
  }
  if (bytes.length >= 12 &&
      _ascii(bytes, 0, 4) == 'RIFF' &&
      _ascii(bytes, 8, 12) == 'WEBP') {
    return _parseWebp(bytes);
  }
  throw const ValidationFailure(
    'Unsupported or unrecognized image format.',
    field: 'attachment',
  );
}

void validateAttachmentNameForImage(
  String originalName,
  AttachmentImageInfo image,
) => validateAttachmentNameForMediaType(originalName, image.mediaType);

void validateAttachmentNameForMediaType(String originalName, String mediaType) {
  if (originalName.isEmpty ||
      originalName.trim().isEmpty ||
      originalName.runes.length > 255 ||
      originalName.contains(String.fromCharCode(0)) ||
      originalName.contains('/') ||
      originalName.contains(r'\')) {
    throw const ValidationFailure(
      'Attachment name must be a non-empty basename of at most 255 characters.',
      field: 'original_name',
    );
  }
  final dot = originalName.lastIndexOf('.');
  if (dot <= 0 || dot == originalName.length - 1) {
    throw const ValidationFailure(
      'Attachment must have a supported image extension.',
      field: 'original_name',
    );
  }
  final extension = originalName.substring(dot + 1).toLowerCase();
  final allowed = switch (mediaType) {
    pngMediaType => const {'png'},
    jpegMediaType => const {'jpg', 'jpeg'},
    webpMediaType => const {'webp'},
    _ => const <String>{},
  };
  if (!allowed.contains(extension)) {
    throw const ValidationFailure(
      'Attachment extension does not match its image content.',
      field: 'original_name',
    );
  }
}

void validateAttachmentMetadataForImage({
  required String originalName,
  required String mediaType,
  required int widthPx,
  required int heightPx,
  required AttachmentImageInfo image,
}) {
  validateAttachmentNameForImage(originalName, image);
  if (mediaType != image.mediaType ||
      widthPx != image.widthPx ||
      heightPx != image.heightPx) {
    throw const ValidationFailure(
      'Attachment metadata does not match its image header.',
      field: 'attachment',
    );
  }
}

const _pngSignature = <int>[0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];

AttachmentImageInfo _parsePng(List<int> bytes) {
  if (bytes.length < 33) {
    _invalidImage('PNG is truncated before IHDR.');
  }
  var offset = 8;
  var sawIhdr = false;
  var sawIdat = false;
  int? width;
  int? height;
  while (offset < bytes.length) {
    if (offset + 12 > bytes.length) {
      _invalidImage('PNG chunk header is truncated.');
    }
    final length = _u32be(bytes, offset);
    if (length > 0x7fffffff) {
      _invalidImage('PNG chunk length is out of range.');
    }
    final end = offset + 12 + length;
    if (end > bytes.length) {
      _invalidImage('PNG chunk exceeds the file boundary.');
    }
    final typeBytes = bytes.sublist(offset + 4, offset + 8);
    if (!typeBytes.every(_isAsciiLetter)) {
      _invalidImage('PNG chunk type is not ASCII letters.');
    }
    final expectedCrc = _u32be(bytes, offset + 8 + length);
    if (_crc32(bytes, offset + 4, offset + 8 + length) != expectedCrc) {
      _invalidImage('PNG chunk CRC does not match.');
    }
    final type = _ascii(bytes, offset + 4, offset + 8);
    if (!sawIhdr) {
      if (type != 'IHDR' || length != 13) {
        _invalidImage('PNG must begin with a 13-byte IHDR.');
      }
      width = _u32be(bytes, offset + 8);
      height = _u32be(bytes, offset + 12);
      final bitDepth = bytes[offset + 16];
      final colorType = bytes[offset + 17];
      final compression = bytes[offset + 18];
      final filter = bytes[offset + 19];
      final interlace = bytes[offset + 20];
      if (width < 1 ||
          width > 0x7fffffff ||
          height < 1 ||
          height > 0x7fffffff ||
          !_validPngDepth(colorType, bitDepth) ||
          compression != 0 ||
          filter != 0 ||
          interlace > 1) {
        _invalidImage('PNG IHDR has invalid parameters.');
      }
      sawIhdr = true;
    } else if (type == 'IHDR') {
      _invalidImage('PNG contains duplicate IHDR chunks.');
    }
    if (type == 'IDAT') sawIdat = true;
    offset = end;
    if (type == 'IEND') {
      if (length != 0 || !sawIdat || offset != bytes.length) {
        _invalidImage('PNG IEND is malformed or has trailing data.');
      }
      return AttachmentImageInfo(
        mediaType: pngMediaType,
        widthPx: width!,
        heightPx: height!,
      );
    }
  }
  _invalidImage('PNG is missing IEND.');
}

bool _validPngDepth(int colorType, int bitDepth) => switch (colorType) {
  0 => const {1, 2, 4, 8, 16}.contains(bitDepth),
  2 || 4 || 6 => const {8, 16}.contains(bitDepth),
  3 => const {1, 2, 4, 8}.contains(bitDepth),
  _ => false,
};

AttachmentImageInfo _parseJpeg(List<int> bytes) {
  if (bytes.length < 4) {
    _invalidImage('JPEG is truncated.');
  }
  var offset = 2;
  var inScan = false;
  var sawSos = false;
  int? width;
  int? height;

  void readSegment(int code) {
    if (offset + 2 > bytes.length) {
      _invalidImage('JPEG segment length is truncated.');
    }
    final length = _u16be(bytes, offset);
    if (length < 2 || offset + length > bytes.length) {
      _invalidImage('JPEG segment exceeds the file boundary.');
    }
    final payload = offset + 2;
    final end = offset + length;
    if (_isJpegSof(code)) {
      if (width != null || length < 8) {
        _invalidImage('JPEG SOF segment is duplicate or truncated.');
      }
      final precision = bytes[payload];
      final candidateHeight = _u16be(bytes, payload + 1);
      final candidateWidth = _u16be(bytes, payload + 3);
      final components = bytes[payload + 5];
      if (precision < 1 ||
          precision > 16 ||
          candidateWidth < 1 ||
          candidateHeight < 1 ||
          components < 1 ||
          length < 8 + components * 3) {
        _invalidImage('JPEG SOF segment has invalid dimensions.');
      }
      width = candidateWidth;
      height = candidateHeight;
    } else if (code == 0xda) {
      if (width == null || height == null || length < 6) {
        _invalidImage('JPEG SOS appears without valid SOF.');
      }
      final components = bytes[payload];
      if (components < 1 || length < 6 + components * 2) {
        _invalidImage('JPEG SOS segment is malformed.');
      }
      sawSos = true;
      inScan = true;
    }
    offset = end;
  }

  while (offset < bytes.length) {
    if (inScan) {
      while (true) {
        while (offset < bytes.length && bytes[offset] != 0xff) {
          offset++;
        }
        if (offset >= bytes.length) {
          _invalidImage('JPEG scan data is truncated.');
        }
        while (offset < bytes.length && bytes[offset] == 0xff) {
          offset++;
        }
        if (offset >= bytes.length) {
          _invalidImage('JPEG marker is truncated.');
        }
        final code = bytes[offset++];
        if (code == 0x00 || (code >= 0xd0 && code <= 0xd7)) continue;
        if (code == 0xd9) {
          if (width == null ||
              height == null ||
              !sawSos ||
              offset != bytes.length) {
            _invalidImage('JPEG EOI is misplaced or has trailing data.');
          }
          return AttachmentImageInfo(
            mediaType: jpegMediaType,
            widthPx: width!,
            heightPx: height!,
          );
        }
        if (code == 0x01) {
          inScan = false;
          break;
        }
        inScan = false;
        readSegment(code);
        break;
      }
      continue;
    }

    if (bytes[offset++] != 0xff) {
      _invalidImage('JPEG marker prefix is missing.');
    }
    while (offset < bytes.length && bytes[offset] == 0xff) {
      offset++;
    }
    if (offset >= bytes.length) {
      _invalidImage('JPEG marker code is truncated.');
    }
    final code = bytes[offset++];
    if (code == 0x00 || code == 0xd8) {
      _invalidImage('JPEG has an unexpected marker.');
    }
    if (code == 0xd9) {
      _invalidImage('JPEG ended before scan data.');
    }
    if (code == 0x01 || (code >= 0xd0 && code <= 0xd7)) continue;
    readSegment(code);
  }
  _invalidImage('JPEG is missing EOI.');
}

bool _isJpegSof(int marker) => const {
  0xc0,
  0xc1,
  0xc2,
  0xc3,
  0xc5,
  0xc6,
  0xc7,
  0xc9,
  0xca,
  0xcb,
  0xcd,
  0xce,
  0xcf,
}.contains(marker);

AttachmentImageInfo _parseWebp(List<int> bytes) {
  final riffSize = _u32le(bytes, 4);
  if (riffSize < 4 || riffSize + 8 != bytes.length) {
    _invalidImage('WebP RIFF size does not match the file length.');
  }
  var offset = 12;
  AttachmentImageInfo? extended;
  AttachmentImageInfo? simple;
  var sawAnimationFrame = false;
  var chunkIndex = 0;
  var extendedFlag = false;
  while (offset < bytes.length) {
    if (offset + 8 > bytes.length) {
      _invalidImage('WebP chunk header is truncated.');
    }
    final fourcc = _ascii(bytes, offset, offset + 4);
    if (!fourcc.codeUnits.every((unit) => unit >= 0x20 && unit <= 0x7e)) {
      _invalidImage('WebP chunk type is not printable ASCII.');
    }
    final size = _u32le(bytes, offset + 4);
    final payload = offset + 8;
    final end = payload + size;
    final paddedEnd = end + (size.isOdd ? 1 : 0);
    if (end > bytes.length || paddedEnd > bytes.length) {
      _invalidImage('WebP chunk exceeds the file boundary.');
    }
    switch (fourcc) {
      case 'VP8X':
        if (chunkIndex != 0 || size != 10 || extended != null) {
          _invalidImage('WebP VP8X must be the first and only header chunk.');
        }
        extendedFlag = (bytes[payload] & 0x02) != 0;
        final width = 1 + _u24le(bytes, payload + 4);
        final height = 1 + _u24le(bytes, payload + 7);
        if (width < 1 || height < 1) {
          _invalidImage('WebP VP8X dimensions are zero.');
        }
        extended = AttachmentImageInfo(
          mediaType: webpMediaType,
          widthPx: width,
          heightPx: height,
        );
      case 'VP8 ':
        if (simple != null || size < 10) {
          _invalidImage('WebP VP8 frame is duplicate or truncated.');
        }
        if (bytes[payload] & 0x01 != 0) {
          _invalidImage('WebP VP8 first frame is not a keyframe.');
        }
        if (bytes[payload + 3] != 0x9d ||
            bytes[payload + 4] != 0x01 ||
            bytes[payload + 5] != 0x2a) {
          _invalidImage('WebP VP8 keyframe signature is invalid.');
        }
        final width = _u16le(bytes, payload + 6) & 0x3fff;
        final height = _u16le(bytes, payload + 8) & 0x3fff;
        if (width < 1 || height < 1) {
          _invalidImage('WebP VP8 dimensions are zero.');
        }
        simple = AttachmentImageInfo(
          mediaType: webpMediaType,
          widthPx: width,
          heightPx: height,
        );
      case 'VP8L':
        if (simple != null || size < 5 || bytes[payload] != 0x2f) {
          _invalidImage('WebP VP8L frame is duplicate or malformed.');
        }
        final bits = _u32le(bytes, payload + 1);
        if ((bits >> 29) != 0) {
          _invalidImage('WebP VP8L version is unsupported.');
        }
        simple = AttachmentImageInfo(
          mediaType: webpMediaType,
          widthPx: (bits & 0x3fff) + 1,
          heightPx: ((bits >> 14) & 0x3fff) + 1,
        );
      case 'ANMF':
        if (size < 16) {
          _invalidImage('WebP animation frame is truncated.');
        }
        sawAnimationFrame = true;
    }
    offset = paddedEnd;
    chunkIndex++;
  }
  if (extended != null) {
    if (extendedFlag && !sawAnimationFrame) {
      _invalidImage('Animated WebP has no animation frame.');
    }
    if (!extendedFlag && simple == null) {
      _invalidImage('Extended WebP has no image payload.');
    }
    return extended;
  }
  if (simple == null) {
    _invalidImage('WebP has no image payload.');
  }
  return simple;
}

bool _matches(List<int> bytes, List<int> signature) {
  if (bytes.length < signature.length) return false;
  for (var index = 0; index < signature.length; index++) {
    if (bytes[index] != signature[index]) return false;
  }
  return true;
}

bool _isAsciiLetter(int value) =>
    (value >= 0x41 && value <= 0x5a) || (value >= 0x61 && value <= 0x7a);

String _ascii(List<int> bytes, int start, int end) =>
    String.fromCharCodes(bytes, start, end);

Never _invalidImage(String message) =>
    throw ValidationFailure(message, field: 'attachment');

int _u16be(List<int> bytes, int offset) =>
    (bytes[offset] << 8) | bytes[offset + 1];

int _u16le(List<int> bytes, int offset) =>
    bytes[offset] | (bytes[offset + 1] << 8);

int _u24le(List<int> bytes, int offset) =>
    bytes[offset] | (bytes[offset + 1] << 8) | (bytes[offset + 2] << 16);

int _u32be(List<int> bytes, int offset) =>
    (bytes[offset] << 24) |
    (bytes[offset + 1] << 16) |
    (bytes[offset + 2] << 8) |
    bytes[offset + 3];

int _u32le(List<int> bytes, int offset) =>
    bytes[offset] |
    (bytes[offset + 1] << 8) |
    (bytes[offset + 2] << 16) |
    (bytes[offset + 3] << 24);

int _crc32(List<int> bytes, int start, int end) {
  var crc = 0xffffffff;
  for (var index = start; index < end; index++) {
    crc ^= bytes[index];
    for (var bit = 0; bit < 8; bit++) {
      crc = (crc & 1) != 0 ? 0xedb88320 ^ (crc >>> 1) : crc >>> 1;
    }
  }
  return (crc ^ 0xffffffff) & 0xffffffff;
}
