import 'dart:io';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/media/media_file_store.dart';
import '../../data/platform/media_picker.dart';
import '../../domain/models/ledger_failure.dart';
import '../../domain/models/media_file.dart';
import '../../domain/repositories/custom_icon_repository.dart';
import '../../domain/services/icon_selection.dart';
import '../../domain/services/media_rules.dart';
import 'async_part.dart';
import 'builtin_icons.dart';
import 'media_widgets.dart';
import 'tokens.dart';
import 'widgets.dart';
import './motion.dart';

/// Renders the single icon of a group, account or category.
///
/// A builtin key renders its bundled glyph; a custom icon renders the private
/// copy of the shared library, so every object shows the same library item.
class IconSelectionView extends StatefulWidget {
  const IconSelectionView({
    super.key,
    required this.icons,
    required this.mediaFiles,
    this.builtinIconKey,
    this.customIconId,
    this.size = 22,
    this.fallback = Icons.label_outline,
  });

  final CustomIconRepository icons;
  final MediaFileStore mediaFiles;
  final String? builtinIconKey;
  final int? customIconId;
  final double size;
  final IconData fallback;

  @override
  State<IconSelectionView> createState() => _IconSelectionViewState();
}

class _IconSelectionViewState extends State<IconSelectionView> {
  late Future<CustomIcon?> _icon;

  @override
  void initState() {
    super.initState();
    _icon = _load();
  }

  @override
  void didUpdateWidget(IconSelectionView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.customIconId != widget.customIconId ||
        !identical(oldWidget.icons, widget.icons)) {
      _icon = _load();
    }
  }

  Future<CustomIcon?> _load() {
    final id = widget.customIconId;
    if (id == null) {
      return Future<CustomIcon?>.value();
    }
    return widget.icons.find(id);
  }

  @override
  Widget build(BuildContext context) {
    final builtin = Icon(
      iconForKey(widget.builtinIconKey, fallback: widget.fallback),
      size: widget.size,
    );
    if (widget.customIconId == null) {
      return builtin;
    }
    return FutureBuilder<CustomIcon?>(
      future: _icon,
      builder: (BuildContext context, AsyncSnapshot<CustomIcon?> snapshot) {
        final icon = snapshot.data;
        if (snapshot.connectionState != ConnectionState.done) {
          return SizedBox(width: widget.size, height: widget.size);
        }
        if (icon == null) {
          return builtin;
        }
        return SizedBox(
          width: widget.size,
          height: widget.size,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: StoredMediaImage(
              store: widget.mediaFiles,
              relativePath: icon.relativePath,
              mimeType: icon.mimeType,
              fit: BoxFit.contain,
              thumbnailWidth: widget.size * 2,
            ),
          ),
        );
      },
    );
  }
}

/// The shared icon library: bundled glyphs plus the imported custom icons.
///
/// Returns the chosen [IconSelection]; the caller stores exactly one icon. The
/// library never changes an object itself, so a failed import keeps the form
/// input and the previous icon.
class IconLibraryPage extends StatefulWidget {
  const IconLibraryPage({
    super.key,
    required this.icons,
    required this.mediaFiles,
    required this.picker,
    this.selected,
    this.fallbackBuiltinIconKey,
  });

  final CustomIconRepository icons;
  final MediaFileStore mediaFiles;
  final MediaPicker picker;

  /// Current selection of the editing object, if any.
  final IconSelection? selected;

  /// Icon shown when nothing was chosen yet.
  final String? fallbackBuiltinIconKey;

  @override
  State<IconLibraryPage> createState() => _IconLibraryPageState();
}

class _IconLibraryPageState extends State<IconLibraryPage> {
  /// Custom icon management: shows a row per icon with a full size delete
  /// action instead of a badge on top of the icon.
  bool _manageMode = false;

  AsyncPart<List<CustomIcon>> _part =
      const AsyncPart<List<CustomIcon>>.loading();
  bool _busy = false;

  /// Last action failure, shown above the grid without hiding it.
  String? _error;

  List<CustomIcon> get _icons => _part.value ?? const <CustomIcon>[];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _part = _part.withLoading(keepValue: false));
    try {
      final icons = await widget.icons.loadIcons();
      if (!mounted) {
        return;
      }
      setState(() => _part = AsyncPart<List<CustomIcon>>.ready(icons));
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _part = _part.withFailure(error, keepValue: false));
    }
  }

  /// Picks the file first and names it afterwards, so the name can be checked
  /// against a preview of the file that was actually selected.
  Future<void> _import() async {
    final picked = await widget.picker.pickFile(
      extensions: kIconFileExtensions,
      source: MediaPickSource.files,
    );
    if (!mounted) {
      return;
    }
    if (picked.error != null) {
      setState(() => _error = picked.error);
      return;
    }
    final file = picked.files.firstOrNull;
    if (file == null) {
      return;
    }
    final name = await showDialog<String>(
      context: context,
      builder: (BuildContext context) => _IconNameDialog(file: file),
    );
    if (name == null || !mounted) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final icon = await widget.icons.importIcon(name: name, file: file);
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _part = AsyncPart<List<CustomIcon>>.ready(<CustomIcon>[
          ..._icons,
          icon,
        ]);
      });
      if (mounted) {
        Navigator.of(context).pop(IconSelection.custom(icon.id));
      }
    } on MediaFailure catch (failure) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _error = failure.fileName == null
            ? failure.message
            : '${failure.fileName}：${failure.message}';
      });
    } on LedgerFailure catch (failure) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _error = failure.message;
      });
    } on Object {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _error = '无法导入图标';
      });
    }
  }

  Future<void> _delete(CustomIcon icon) async {
    final confirmed = await confirmDestructive(
      context,
      title: '删除自定义图标',
      message: '确定删除「${icon.name}」吗？',
      confirmLabel: '删除',
    );
    if (!confirmed || !mounted) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.icons.deleteIcon(icon.id);
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _part = AsyncPart<List<CustomIcon>>.ready(<CustomIcon>[
          for (final item in _icons)
            if (item.id != icon.id) item,
        ]);
      });
    } on LedgerFailure catch (failure) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _error = failure.message;
      });
    } on Object {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _error = '无法删除图标';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    return Scaffold(
      appBar: AppBar(
        title: const Text('选择图标'),
        actions: <Widget>[
          IconButton(
            key: const Key('iconLibraryManage'),
            tooltip: _manageMode ? '完成管理' : '管理自定义图标',
            onPressed: () => setState(() => _manageMode = !_manageMode),
            icon: Icon(_manageMode ? Icons.done : Icons.tune),
          ),
          TextButton(
            key: const Key('iconLibraryImport'),
            onPressed: _busy ? null : _import,
            child: const Text('导入'),
          ),
        ],
      ),
      body: AsyncSection<List<CustomIcon>>(
        part: _part,
        isEmpty: false,
        onRetry: _load,
        fallbackMessage: '图标加载失败',
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            if (_error != null) ...<Widget>[
              Card(
                key: const Key('iconLibraryError'),
                color: Theme.of(context).colorScheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onErrorContainer,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (_busy) const LinearProgressIndicator(),
            Text('内置图标', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            _IconGrid(
              itemCount: kBuiltinIconKeys.length,
              itemBuilder: (BuildContext context, int index) {
                final key = kBuiltinIconKeys[index];
                final isSelected =
                    !(selected?.isCustom ?? false) &&
                    selected?.builtinIconKey == key;
                return _IconTile(
                  key: Key('iconLibraryBuiltin_$key'),
                  selected: isSelected,
                  onTap: () =>
                      Navigator.of(context).pop(IconSelection.builtin(key)),
                  child: Icon(iconForKey(key), size: 22),
                );
              },
            ),
            const SizedBox(height: 16),
            Text('自定义图标', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            if (_icons.isEmpty)
              Text(
                '还没有自定义图标，点右上角「导入」添加 PNG 或 SVG',
                style: Theme.of(context).textTheme.bodySmall,
              )
            else if (_manageMode)
              Column(
                children: <Widget>[
                  for (final icon in _icons)
                    ListTile(
                      key: Key('iconLibraryManageRow_${icon.id}'),
                      contentPadding: EdgeInsets.zero,
                      leading: IconSelectionView(
                        icons: widget.icons,
                        mediaFiles: widget.mediaFiles,
                        customIconId: icon.id,
                        size: 28,
                      ),
                      title: Text(
                        icon.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: IconButton(
                        key: Key('iconLibraryDelete_${icon.id}'),
                        tooltip: '删除「${icon.name}」',
                        onPressed: _busy ? null : () => _delete(icon),
                        icon: const Icon(Icons.delete_outline),
                      ),
                    ),
                ],
              )
            else
              _IconGrid(
                itemCount: _icons.length,
                itemBuilder: (BuildContext context, int index) {
                  final icon = _icons[index];
                  return _IconTile(
                    key: Key('iconLibraryCustom_${icon.id}'),
                    selected: selected?.customIconId == icon.id,
                    onTap: () =>
                        Navigator.of(context)
                            .pop(IconSelection.custom(icon.id)),
                    onLongPress: _busy ? null : () => _delete(icon),
                    child: IconSelectionView(
                      icons: widget.icons,
                      mediaFiles: widget.mediaFiles,
                      customIconId: icon.id,
                      size: 22,
                    ),
                  );
                },
              ),
            const SizedBox(height: 24),
            Text(
              '图标来自本地图标库，可离线显示；删除仍被使用的图标会被拒绝。',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

/// Icon grid whose column count follows a 64dp minimum tile width.
///
/// A phone shows four or five columns and a tablet seven or eight, so a tile
/// never shrinks below the size of a comfortable touch target and a wide window
/// never spreads a handful of glyphs across the whole width.
class _IconGrid extends StatelessWidget {
  const _IconGrid({required this.itemCount, required this.itemBuilder});

  final int itemCount;
  final Widget Function(BuildContext context, int index) itemBuilder;

  /// Smallest width one tile may take.
  static const double kMinTileWidth = 64;

  /// Space between two neighbouring tiles.
  static const double _gap = 8;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          itemCount: itemCount,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columnsForWidth(constraints.maxWidth),
            mainAxisSpacing: _gap,
            crossAxisSpacing: _gap,
            mainAxisExtent: kMinTileWidth,
          ),
          itemBuilder: itemBuilder,
        );
      },
    );
  }

  /// Column count of an available [width] with a 64dp minimum tile.
  static int columnsForWidth(double width) {
    final count = ((width + _gap) / (kMinTileWidth + _gap)).floor();
    if (count < 4) {
      return 4;
    }
    return count > 8 ? 8 : count;
  }
}

class _IconTile extends StatelessWidget {
  const _IconTile({
    super.key,
    required this.selected,
    required this.onTap,
    required this.child,
    this.onLongPress,
  });

  final bool selected;
  final VoidCallback onTap;
  final Widget child;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: selected
              ? Theme.of(context).colorScheme.secondaryContainer
              : null,
          border: Border.all(
            color: selected
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
        child: Center(child: child),
      ),
    );
  }
}

/// Asks for the display name of the picked icon file.
///
/// The file is already chosen when this opens, so the name can be checked
/// against a 64dp preview instead of naming something the app cannot show yet.
class _IconNameDialog extends StatefulWidget {
  const _IconNameDialog({required this.file});

  final PickedMediaFile file;

  @override
  State<_IconNameDialog> createState() => _IconNameDialogState();
}

class _IconNameDialogState extends State<_IconNameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: _stem(widget.file.name),
  );

  /// File name without its extension, used as the initial name.
  static String _stem(String name) {
    final dot = name.lastIndexOf('.');
    return dot <= 0 ? name : name.substring(0, dot);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    Navigator.of(context).pop(_controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('导入图标'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              _IconPreview(file: widget.file),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  widget.file.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            key: const Key('iconImportName'),
            controller: _controller,
            autofocus: true,
            textInputAction: TextInputAction.done,
            decoration: const InputDecoration(labelText: '图标名称'),
            onSubmitted: (String value) => _submit(),
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          key: const Key('iconImportCancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const Key('iconImportConfirm'),
          onPressed: _submit,
          child: const Text('保存'),
        ),
      ],
    );
  }
}

/// 64dp preview of the picked icon file, before it enters the library.
class _IconPreview extends StatelessWidget {
  const _IconPreview({required this.file});

  final PickedMediaFile file;

  static const double _size = 64;

  @override
  Widget build(BuildContext context) {
    final isSvg = file.name.toLowerCase().endsWith('.svg');
    final image = isSvg
        ? SvgPicture.file(
            File(file.path),
            fit: BoxFit.contain,
            placeholderBuilder: (BuildContext context) => _placeholder(context),
            errorBuilder: (
              BuildContext context,
              Object error,
              StackTrace? stack,
            ) => _placeholder(context),
          )
        : Image.file(
            File(file.path),
            fit: BoxFit.contain,
            cacheWidth: (_size * MediaQuery.devicePixelRatioOf(context))
                .round(),
            errorBuilder: (
              BuildContext context,
              Object error,
              StackTrace? stack,
            ) => _placeholder(context),
          );
    return ClipRRect(
      borderRadius: BorderRadius.circular(kRadiusMedia),
      child: SizedBox(
        width: _size,
        height: _size,
        child: ColoredBox(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          child: image,
        ),
      ),
    );
  }

  Widget _placeholder(BuildContext context) {
    return Icon(
      Icons.image_outlined,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
  }
}

/// Opens the shared icon library and returns the chosen selection.
Future<IconSelection?> pickIconSelection(
  BuildContext context, {
  required CustomIconRepository icons,
  required MediaFileStore mediaFiles,
  required MediaPicker picker,
  IconSelection? selected,
  String? fallbackBuiltinIconKey,
}) {
  return Navigator.of(context).push<IconSelection>(
    ledgerPageRoute<IconSelection>(
      builder: (BuildContext context) => IconLibraryPage(
        icons: icons,
        mediaFiles: mediaFiles,
        picker: picker,
        selected: selected,
        fallbackBuiltinIconKey: fallbackBuiltinIconKey,
      ),
    ),
  );
}
