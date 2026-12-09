import 'package:material_ui/material_ui.dart';

/// Default first year of a ledger date field.
const int kLedgerFirstDateYear = 1900;

/// Default last year of a ledger date field.
const int kLedgerLastDateYear = 2200;

/// Opens the shared date picker with the ledger's default bounds.
///
/// Callers that need a narrower calendar (reconciliation) pass explicit bounds;
/// everyone else gets the same range and the same chrome.
Future<DateTime?> showLedgerDatePicker(
  BuildContext context, {
  required DateTime initialDate,
  DateTime? firstDate,
  DateTime? lastDate,
}) {
  return showDatePicker(
    context: context,
    initialDate: initialDate,
    firstDate: firstDate ?? DateTime(kLedgerFirstDateYear),
    lastDate: lastDate ?? DateTime(kLedgerLastDateYear),
  );
}

/// Label, calendar icon and displayed value of one date field.
///
/// The field owns the shared chrome only; the page keeps its own state,
/// controller and picker flow. A key placed on this widget stays on the
/// tappable field so tests keep locating the same control.
class LedgerDateField extends StatelessWidget {
  const LedgerDateField({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
    this.errorText,
    this.enabled = true,
    this.placeholder = '选择日期',
    this.suffixIcon,
  });

  final String label;
  final String value;
  final VoidCallback onTap;
  final String? errorText;
  final bool enabled;
  final String placeholder;

  /// Overrides the default calendar icon, e.g. to add a clear button.
  final Widget? suffixIcon;

  @override
  Widget build(BuildContext context) {
    final text = value.trim();
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(8),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: suffixIcon ?? const Icon(Icons.event),
          errorText: errorText,
        ),
        child: Text(text.isEmpty ? placeholder : text),
      ),
    );
  }
}
