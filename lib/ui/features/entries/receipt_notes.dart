import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../../data/services/receipt_photo_service.dart';
import '../../core/choice_sheet.dart';
import '../../core/motion.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

const _photoBackdrop = Color(0xff101714);
const _onPhoto = Color(0xffffffff);

class ReceiptNotes extends StatefulWidget {
  const ReceiptNotes({
    super.key,
    required this.note,
    required this.photos,
    this.onNoteChanged,
    this.onPhotosChanged,
    this.photoService = const ReceiptPhotoService(),
  });

  final String note;
  final List<String> photos;
  final ValueChanged<String>? onNoteChanged;
  final ValueChanged<List<String>>? onPhotosChanged;
  final ReceiptPhotoService photoService;

  @override
  State<ReceiptNotes> createState() => _ReceiptNotesState();
}

class _ReceiptNotesState extends State<ReceiptNotes> {
  bool picking = false;

  Future<void> addPhoto() async {
    final source = await showChoices(
      context,
      title: '添加图片',
      options: const [
        SheetOption(
          PhotoSource.camera,
          '拍照',
          icon: Icons.photo_camera_outlined,
        ),
        SheetOption(
          PhotoSource.gallery,
          '从相册选择',
          icon: Icons.photo_library_outlined,
        ),
      ],
    );
    if (source == null || !mounted) return;
    setState(() => picking = true);
    try {
      final path = await widget.photoService.pick(source);
      if (mounted && path != null) {
        widget.onPhotosChanged?.call([...widget.photos, path]);
      }
    } on Exception {
      if (mounted) {
        message(context, '无法添加图片，请重试或从相册选择');
      }
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  void preview(String path) {
    showMoneyDialog<void>(
      context: context,
      builder: (context) => Dialog.fullscreen(
        child: Scaffold(
          backgroundColor: _photoBackdrop,
          appBar: AppBar(
            backgroundColor: _photoBackdrop,
            foregroundColor: _onPhoto,
            leading: const CloseButton(),
            title: const Text('图片附件', style: TextStyle(color: _onPhoto)),
          ),
          body: Center(
            child: InteractiveViewer(
              maxScale: 6,
              child: Image.file(
                File(path),
                semanticLabel: '小票原图',
                errorBuilder: (_, _, _) =>
                    const Text('无法读取这张图片', style: TextStyle(color: _onPhoto)),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.onNoteChanged != null;
    if (!editing && widget.photos.isEmpty && widget.note.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 14, editing ? 4 : 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Divider(),
          if (editing)
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    initialValue: widget.note,
                    onChanged: widget.onNoteChanged,
                    maxLines: null,
                    decoration: const InputDecoration(
                      hintText: '备注',
                      prefixIcon: Icon(Icons.notes_rounded, size: 21),
                      prefixIconConstraints: BoxConstraints(minWidth: 36),
                      contentPadding: EdgeInsets.symmetric(vertical: 14),
                      border: InputBorder.none,
                    ),
                  ),
                ),
                if (widget.onPhotosChanged != null)
                  IconButton(
                    tooltip: '添加图片',
                    onPressed: picking ? null : addPhoto,
                    icon: picking
                        ? const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            Icons.add_photo_alternate_outlined,
                            color: context.green,
                          ),
                  ),
              ],
            )
          else if (widget.note.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  Icon(
                    Icons.notes_rounded,
                    color: context.muted,
                    size: 20,
                    semanticLabel: '备注',
                  ),
                  Expanded(
                    child: Text(widget.note, style: context.captionStyle),
                  ),
                ],
              ),
            ),
          if (widget.photos.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final (index, path) in widget.photos.indexed)
                    Stack(
                      key: ValueKey((path, index)),
                      children: [
                        InkWell(
                          onTap: () => preview(path),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.file(
                              File(path),
                              width: 88,
                              height: 88,
                              fit: BoxFit.cover,
                              cacheWidth: 240,
                              semanticLabel: '查看图片 ${index + 1}',
                              errorBuilder: (_, _, _) => const SizedBox.square(
                                dimension: 88,
                                child: Icon(
                                  Icons.broken_image_outlined,
                                  semanticLabel: '图片无法读取',
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (widget.onPhotosChanged != null)
                          Positioned(
                            top: 0,
                            right: 0,
                            child: IconButton(
                              tooltip: '移除图片',
                              style: IconButton.styleFrom(
                                backgroundColor: context.money.surface,
                              ),
                              iconSize: 18,
                              onPressed: () => widget.onPhotosChanged!(
                                [...widget.photos]..removeAt(index),
                              ),
                              icon: const Icon(Icons.close),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
