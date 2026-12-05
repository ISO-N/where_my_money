import 'dart:io';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/media/media_file_store.dart';

/// Renders one complete private media copy.
///
/// The file path is resolved once per widget state, so rebuilding a list does
/// not create a new future for every thumbnail. A copy that was removed or
/// damaged outside the application shows a quiet placeholder and never throws:
/// the transaction itself stays editable.
class StoredMediaImage extends StatefulWidget {
  const StoredMediaImage({
    super.key,
    required this.store,
    required this.relativePath,
    required this.mimeType,
    this.fit = BoxFit.cover,
    this.thumbnailWidth,
  });

  final MediaFileStore store;
  final String relativePath;
  final String mimeType;
  final BoxFit fit;

  /// When set, raster images are decoded at this width and SVG is scaled.
  final double? thumbnailWidth;

  @override
  State<StoredMediaImage> createState() => _StoredMediaImageState();
}

class _StoredMediaImageState extends State<StoredMediaImage> {
  late Future<File?> _file;

  @override
  void initState() {
    super.initState();
    _file = _resolve();
  }

  @override
  void didUpdateWidget(StoredMediaImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.relativePath != widget.relativePath ||
        !identical(oldWidget.store, widget.store)) {
      _file = _resolve();
    }
  }

  Future<File?> _resolve() async {
    try {
      final file = await widget.store.fileFor(widget.relativePath);
      return await file.exists() ? file : null;
    } on Object {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<File?>(
      future: _file,
      builder: (BuildContext context, AsyncSnapshot<File?> snapshot) {
        final file = snapshot.data;
        if (snapshot.connectionState != ConnectionState.done) {
          return const ColoredBox(
            color: Color(0x11000000),
            child: SizedBox.expand(),
          );
        }
        if (file == null) {
          return _unavailable(context);
        }
        if (widget.mimeType == 'image/svg+xml') {
          return SvgPicture.file(
            file,
            fit: widget.fit,
            width: widget.thumbnailWidth,
            height: widget.thumbnailWidth,
            placeholderBuilder: (BuildContext context) => _unavailable(context),
            errorBuilder: (BuildContext context, Object error, StackTrace? st) =>
                _unavailable(context),
          );
        }
        final devicePixelRatio = MediaQuery.devicePixelRatioOf(context);
        final cacheWidth = widget.thumbnailWidth == null
            ? null
            : (widget.thumbnailWidth! * devicePixelRatio).round();
        return Image.file(
          file,
          fit: widget.fit,
          cacheWidth: cacheWidth,
          errorBuilder:
              (BuildContext context, Object error, StackTrace? stackTrace) =>
                  _unavailable(context),
        );
      },
    );
  }

  Widget _unavailable(BuildContext context) {
    return ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Center(
        child: Icon(
          Icons.broken_image_outlined,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          size: (widget.thumbnailWidth ?? 96) * 0.4,
        ),
      ),
    );
  }
}

/// Rounded thumbnail of one stored image with a tap target.
class MediaThumbnailTile extends StatelessWidget {
  const MediaThumbnailTile({
    super.key,
    required this.store,
    required this.relativePath,
    required this.mimeType,
    this.size = 72,
    this.onTap,
    this.overlay,
  });

  final MediaFileStore store;
  final String relativePath;
  final String mimeType;
  final double size;
  final VoidCallback? onTap;
  final Widget? overlay;

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(10);
    return InkWell(
      onTap: onTap,
      borderRadius: borderRadius,
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            ClipRRect(
              borderRadius: borderRadius,
              child: StoredMediaImage(
                store: store,
                relativePath: relativePath,
                mimeType: mimeType,
                thumbnailWidth: size,
              ),
            ),
            ?overlay,
          ],
        ),
      ),
    );
  }
}
