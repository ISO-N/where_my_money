import 'package:material_ui/material_ui.dart';

import '../../../domain/value_objects/app_lock_policy.dart';

class PinDots extends StatelessWidget {
  const PinDots({super.key, required this.filled});

  final int filled;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final count = AppLockSecurityPolicy.pinLength;
    return Semantics(
      label: 'PIN 码已输入 $filled 位，共 $count 位',
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var index = 0; index < count; index++)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: index < filled
                        ? colors.primary
                        : colors.surfaceContainerHighest,
                    border: Border.all(
                      color: index < filled
                          ? colors.primary
                          : colors.outlineVariant,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class PinKeypad extends StatelessWidget {
  const PinKeypad({
    super.key,
    required this.onDigit,
    required this.onBackspace,
    required this.onClear,
    this.enabled = true,
  });

  final ValueChanged<String> onDigit;
  final VoidCallback onBackspace;
  final VoidCallback onClear;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 380),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _row(context, const ['1', '2', '3']),
          _row(context, const ['4', '5', '6']),
          _row(context, const ['7', '8', '9']),
          _row(context, const ['clear', '0', 'backspace']),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, List<String> keys) => Row(
    children: [
      for (final key in keys)
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: _button(context, key),
          ),
        ),
    ],
  );

  Widget _button(BuildContext context, String key) {
    final theme = Theme.of(context);
    final isDigit = key.length == 1;
    final child = switch (key) {
      'clear' => const Text('清空', maxLines: 1, softWrap: false),
      'backspace' => const Icon(Icons.backspace_outlined, semanticLabel: '退格'),
      _ => Text(key, maxLines: 1),
    };
    final onPressed = !enabled
        ? null
        : isDigit
        ? () => onDigit(key)
        : key == 'clear'
        ? onClear
        : onBackspace;
    return OutlinedButton(
      key: Key(
        isDigit
            ? 'app-lock-digit-$key'
            : key == 'clear'
            ? 'app-lock-clear'
            : 'app-lock-backspace',
      ),
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 54),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
        textStyle: isDigit
            ? theme.textTheme.titleLarge
            : theme.textTheme.labelLarge,
      ),
      child: Center(child: child),
    );
  }
}
