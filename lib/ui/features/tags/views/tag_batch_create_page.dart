import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../domain/repositories/tag_repository.dart';
import '../../../../domain/models/ledger_failure.dart';
import '../../../core/layout.dart';
import '../../../core/motion.dart';
import '../../../core/tokens.dart';

/// Creates several tags in one group from one name per row.
///
/// Every row is validated before anything is written; row specific failures use
/// `names[<index>]` field keys so the form can mark each offending row.
class TagBatchCreatePage extends StatefulWidget {
  const TagBatchCreatePage({
    super.key,
    required this.tags,
    required this.groupId,
    required this.groupName,
  });

  final TagRepository tags;
  final int groupId;
  final String groupName;

  @override
  State<TagBatchCreatePage> createState() => _TagBatchCreatePageState();
}

class _TagBatchCreatePageState extends State<TagBatchCreatePage> {
  /// Cap of the row column once the window is wider than a phone.
  static const double _maxContentWidth = 640;

  final List<TextEditingController> _controllers = <TextEditingController>[];
  final List<FocusNode> _focusNodes = <FocusNode>[];
  final ScrollController _scrollController = ScrollController();

  Map<String, String> _fieldErrors = const <String, String>{};
  String? _formError;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    for (var index = 0; index < 3; index++) {
      _controllers.add(_newRowController());
      _focusNodes.add(FocusNode());
    }
  }

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller.dispose();
    }
    for (final node in _focusNodes) {
      node.dispose();
    }
    _scrollController.dispose();
    super.dispose();
  }

  TextEditingController _newRowController() {
    // The submit bar reports how many rows would actually be saved.
    return TextEditingController()..addListener(_onRowChanged);
  }

  void _onRowChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  /// Rows that hold a non empty, still unique name.
  int get _validRowCount {
    final seen = <String>{};
    var count = 0;
    for (final controller in _controllers) {
      final name = controller.text.trim();
      if (name.isEmpty || !seen.add(name)) {
        continue;
      }
      count++;
    }
    return count;
  }

  /// Appends one row, scrolls it into view and puts the cursor in it.
  void _addRow() {
    setState(() {
      _controllers.add(_newRowController());
      _focusNodes.add(FocusNode());
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      _focusNodes.last.requestFocus();
      if (!_scrollController.hasClients) {
        return;
      }
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: motionDuration(context, kMotionExpand),
        curve: kMotionEmphasizedDecelerate,
      );
    });
  }

  void _removeRow(int index) {
    setState(() {
      _controllers.removeAt(index).dispose();
      _focusNodes.removeAt(index).dispose();
      final next = <String, String>{};
      for (final entry in _fieldErrors.entries) {
        final match = RegExp(r'^names\[(\d+)\]$').firstMatch(entry.key);
        if (match == null) {
          next[entry.key] = entry.value;
          continue;
        }
        final row = int.parse(match.group(1)!);
        if (row == index) {
          continue;
        }
        next['names[${row > index ? row - 1 : row}]'] = entry.value;
      }
      _fieldErrors = next;
    });
  }

  Future<void> _save() async {
    if (_submitting) {
      return;
    }
    setState(() {
      _submitting = true;
      _formError = null;
      _fieldErrors = const <String, String>{};
    });
    try {
      await widget.tags.createTags(widget.groupId, <String>[
        for (final controller in _controllers) controller.text,
      ]);
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } on LedgerFailure catch (failure) {
      setState(() {
        _submitting = false;
        _formError = failure.message;
        _fieldErrors = failure.fieldErrors;
      });
    } on Object {
      setState(() {
        _submitting = false;
        _formError = '保存失败，请重试';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return FormScaffold(
      title: '批量创建标签 · ${widget.groupName}',
      submitKey: const Key('tagBatchSave'),
      submitLabel: '保存全部标签',
      hint: '有效 $_validRowCount 行 / 共 ${_controllers.length} 行',
      onSubmit: _save,
      submitting: _submitting,
      formError: _formError,
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          // Compact keeps the full width; a wider window centres one 640dp
          // column instead of stretching every row across the screen.
          constraints: const BoxConstraints(maxWidth: _maxContentWidth),
          child: ListView(
            controller: _scrollController,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            children: <Widget>[
              Text(
                '每行一个标签名。全部有效后一次性保存并追加到该组末尾。',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              for (var index = 0; index < _controllers.length; index++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _row(context, index),
                ),
              _addRowButton(context),
            ],
          ),
        ),
      ),
    );
  }

  /// One row: ordinal, the name field and a 48dp delete target.
  Widget _row(BuildContext context, int index) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SizedBox(
          width: 24,
          height: kMinTouchTarget,
          child: Center(
            child: Text(
              '${index + 1}',
              maxLines: 1,
              style: withTabularFigures(
                theme.textTheme.labelMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: TextField(
            key: Key('tagBatchName$index'),
            controller: _controllers[index],
            focusNode: _focusNodes[index],
            enabled: !_submitting,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: '标签名称',
              hintText: '第 ${index + 1} 行',
              errorText: _fieldErrors['names[$index]'],
            ),
          ),
        ),
        const SizedBox(width: 4),
        SizedBox(
          width: kMinTouchTarget,
          height: kMinTouchTarget,
          child: IconButton(
            key: Key('tagBatchRemove$index'),
            tooltip: '删除此行',
            constraints: const BoxConstraints.tightFor(
              width: kMinTouchTarget,
              height: kMinTouchTarget,
            ),
            onPressed: _submitting || _controllers.length == 1
                ? null
                : () => _removeRow(index),
            icon: const Icon(Icons.close),
          ),
        ),
      ],
    );
  }

  /// Dashed add row at the end of the list.
  Widget _addRowButton(BuildContext context) {
    return CustomPaint(
      painter: _DashedOutlinePainter(
        color: Theme.of(context).colorScheme.outline,
      ),
      child: SizedBox(
        height: kMinTouchTarget,
        width: double.infinity,
        child: TextButton.icon(
          key: const Key('tagBatchAddRow'),
          onPressed: _submitting ? null : _addRow,
          icon: const Icon(Icons.add),
          label: const Text('添加一行'),
        ),
      ),
    );
  }
}

/// Dashed rounded outline of the trailing add row.
class _DashedOutlinePainter extends CustomPainter {
  const _DashedOutlinePainter({required this.color});

  final Color color;

  static const double _dash = 5;
  static const double _gap = 4;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          const Radius.circular(kRadiusControl),
        ),
      );
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final end = math.min(distance + _dash, metric.length);
        canvas.drawPath(metric.extractPath(distance, end), paint);
        distance = end + _gap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedOutlinePainter oldDelegate) {
    return oldDelegate.color != color;
  }
}
