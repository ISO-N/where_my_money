import 'package:material_ui/material_ui.dart';

import 'appearance_catalog.dart';

class AppearanceIconPicker extends StatelessWidget {
  const AppearanceIconPicker({
    super.key,
    required this.options,
    required this.selectedKey,
    required this.onSelected,
    required this.keyPrefix,
    this.enabled = true,
  });

  final List<AppearanceIconOption> options;
  final String selectedKey;
  final ValueChanged<String> onSelected;
  final String keyPrefix;
  final bool enabled;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final option in options)
        ChoiceChip(
          key: ValueKey('$keyPrefix-${option.key}'),
          avatar: Icon(option.icon, size: 20),
          label: Text(option.label),
          selected: selectedKey == option.key,
          onSelected: enabled
              ? (selected) {
                  if (selected) onSelected(option.key);
                }
              : null,
        ),
    ],
  );
}

class AppearanceColorPicker extends StatelessWidget {
  const AppearanceColorPicker({
    super.key,
    required this.selectedArgb,
    required this.onSelected,
    required this.keyPrefix,
    this.enabled = true,
  });

  final int selectedArgb;
  final ValueChanged<int> onSelected;
  final String keyPrefix;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final option in builtInAppearanceColors)
          ChoiceChip(
            key: ValueKey('$keyPrefix-${option.argb}'),
            avatar: Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: adaptiveAppearanceColor(option.argb, brightness),
                shape: BoxShape.circle,
              ),
            ),
            label: Text(option.label),
            selected: selectedArgb == option.argb,
            onSelected: enabled
                ? (selected) {
                    if (selected) onSelected(option.argb);
                  }
                : null,
          ),
      ],
    );
  }
}
