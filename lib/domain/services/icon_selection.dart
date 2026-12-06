/// The single icon of an account group, account or category.
///
/// Exactly one of [builtinIconKey] and [customIconId] is set, matching the
/// database constraint. A bundled key renders from the application resources; a
/// custom icon renders from the shared local icon library.
class IconSelection {
  const IconSelection.builtin(String this.builtinIconKey) : customIconId = null;

  const IconSelection.custom(int this.customIconId) : builtinIconKey = null;

  final String? builtinIconKey;
  final int? customIconId;

  bool get isCustom => customIconId != null;
}

/// Resolves the icon a form submitted into its single stored representation.
///
/// A custom icon always wins and clears the bundled key, so a stale bundled
/// key cannot be stored next to one. Without either value the caller's
/// [fallbackBuiltinIconKey] is stored instead: the version 4 schema requires
/// exactly one icon, and the fallback is the icon the views already rendered
/// for a missing key, so nothing visible changes.
IconSelection resolveIconSelection({
  required String? builtinIconKey,
  int? customIconId,
  required String fallbackBuiltinIconKey,
}) {
  if (customIconId != null) {
    return IconSelection.custom(customIconId);
  }
  final key = builtinIconKey?.trim();
  if (key == null || key.isEmpty) {
    return IconSelection.builtin(fallbackBuiltinIconKey);
  }
  return IconSelection.builtin(key);
}
