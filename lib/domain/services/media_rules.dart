import 'dart:convert';
import 'dart:typed_data';

/// What a stored file is used for.
enum MediaKind {
  /// A receipt image attached to a transaction or a draft.
  receipt('receipt'),

  /// An imported custom icon shared by groups, accounts and categories.
  icon('icon');

  const MediaKind(this.directory);

  /// Sub directory of the media root that holds published files.
  final String directory;
}

/// File formats the application accepts.
enum MediaFormat {
  png('png', 'image/png'),
  jpeg('jpg', 'image/jpeg'),
  webp('webp', 'image/webp'),
  svg('svg', 'image/svg+xml');

  const MediaFormat(this.extension, this.mimeType);

  final String extension;
  final String mimeType;

  bool get isImage => this != MediaFormat.svg;
}

/// Accepted extensions per media kind, used by the platform pickers.
const List<String> kReceiptImageExtensions = <String>[
  'png',
  'jpg',
  'jpeg',
  'webp',
];

/// Accepted icon extensions: raster PNG and self-contained SVG.
const List<String> kIconFileExtensions = <String>['png', 'svg'];

/// Receipt images larger than this are rejected instead of copied.
const int kMaxReceiptImageBytes = 20 * 1024 * 1024;

/// Icons are small by nature; a large file is most likely not an icon.
const int kMaxIconFileBytes = 2 * 1024 * 1024;

/// SVG files are fully decoded to check that they are self contained.
const int kMaxSvgFileBytes = 1024 * 1024;

/// Bytes read from the start of a copied file for format detection.
const int kMediaHeaderLength = 512;

/// Size limit of [kind].
int maxBytesFor(MediaKind kind) => switch (kind) {
  MediaKind.receipt => kMaxReceiptImageBytes,
  MediaKind.icon => kMaxIconFileBytes,
};

/// Formats accepted for [kind].
Set<MediaFormat> formatsFor(MediaKind kind) => switch (kind) {
  MediaKind.receipt => <MediaFormat>{
    MediaFormat.png,
    MediaFormat.jpeg,
    MediaFormat.webp,
  },
  MediaKind.icon => <MediaFormat>{MediaFormat.png, MediaFormat.svg},
};

/// Actual format of the first bytes of a file, or null when unsupported.
///
/// The stored format is always derived from the content: a `.png` name on a
/// GIF file is rejected, and a valid JPEG with an unknown extension is still
/// recognised by its magic bytes.
MediaFormat? detectMediaFormat(Uint8List header) {
  if (header.length >= 8 &&
      header[0] == 0x89 &&
      header[1] == 0x50 &&
      header[2] == 0x4E &&
      header[3] == 0x47 &&
      header[4] == 0x0D &&
      header[5] == 0x0A &&
      header[6] == 0x1A &&
      header[7] == 0x0A) {
    return MediaFormat.png;
  }
  if (header.length >= 3 &&
      header[0] == 0xFF &&
      header[1] == 0xD8 &&
      header[2] == 0xFF) {
    return MediaFormat.jpeg;
  }
  if (header.length >= 12 &&
      _asciiAt(header, 0, 4) == 'RIFF' &&
      _asciiAt(header, 8, 4) == 'WEBP') {
    return MediaFormat.webp;
  }
  final text = _decodeHeaderText(header);
  final lowered = text.toLowerCase();
  if (lowered.contains('<svg') || lowered.contains('<?xml')) {
    return MediaFormat.svg;
  }
  return null;
}

String _asciiAt(Uint8List bytes, int start, int length) {
  if (start + length > bytes.length) {
    return '';
  }
  return String.fromCharCodes(bytes.sublist(start, start + length));
}

String _decodeHeaderText(Uint8List bytes) {
  // A UTF-8 BOM may precede the XML declaration.
  var start = 0;
  if (bytes.length >= 3 &&
      bytes[0] == 0xEF &&
      bytes[1] == 0xBB &&
      bytes[2] == 0xBF) {
    start = 3;
  }
  return latin1.decode(bytes.sublist(start), allowInvalid: true);
}

/// Checks that an SVG is self contained and free of active content.
///
/// Returns a user facing reason when the file must be rejected, null when it is
/// safe to render from the private copy. External references (links, scripts,
/// embedded images, entities and CSS imports) are rejected so an imported icon
/// can never load anything besides its own markup.
String? validateSelfContainedSvg(String content) {
  final lowered = content.toLowerCase();
  if (!lowered.contains('<svg')) {
    return '文件内容不是 SVG 图标';
  }
  for (final forbidden in <String>[
    '<script',
    '<foreignobject',
    '<!entity',
    'javascript:',
  ]) {
    if (lowered.contains(forbidden)) {
      return 'SVG 含有不受支持的活动内容';
    }
  }
  // Any href must stay inside the document (`#id`), never load another file.
  for (final match in RegExp(
    r'((?:xlink:)?href\s*=\s*)(["\u0027])(.*?)\2',
    caseSensitive: false,
    dotAll: true,
  ).allMatches(content)) {
    final target = match.group(3)?.trim() ?? '';
    if (!target.startsWith('#')) {
      return 'SVG 引用了外部资源，请使用内容自包含的图标';
    }
  }
  if (lowered.contains('<image')) {
    return 'SVG 内嵌了位图，请使用单独的 PNG 图标';
  }
  // `url(...)` may only point at an element of the same document.
  for (final match in RegExp(
    r'url\(\s*(["\u0027]?)([^)"\u0027]*)',
    caseSensitive: false,
  ).allMatches(content)) {
    final target = match.group(2)?.trim() ?? '';
    if (target.isNotEmpty && !target.startsWith('#')) {
      return 'SVG 引用了外部样式资源';
    }
  }
  return null;
}

/// Reason a picked file cannot be used, or null when it is acceptable.
///
/// [size] is the copied byte count and [format] its detected content format.
String? validateCopiedFile({
  required MediaKind kind,
  required MediaFormat format,
  required int size,
}) {
  if (!formatsFor(kind).contains(format)) {
    return switch (kind) {
      MediaKind.receipt => '仅支持 PNG、JPEG 或 WebP 图片',
      MediaKind.icon => '仅支持 PNG 或内容自包含的 SVG 图标',
    };
  }
  if (size <= 0) {
    return '文件为空';
  }
  if (size > maxBytesFor(kind)) {
    return '文件过大，请选择更小的文件';
  }
  if (format == MediaFormat.svg && size > kMaxSvgFileBytes) {
    return 'SVG 文件过大，请精简后再导入';
  }
  return null;
}
