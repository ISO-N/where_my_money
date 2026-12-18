import 'package:material_ui/material_ui.dart';

import '../../core/time/ledger_calendar.dart';
import 'formatting.dart';

Future<LocalDate?> showLedgerDatePicker(
  BuildContext context, {
  required LocalDate initialDate,
  String? helpText,
}) async {
  final earliest = LocalDate(1970, 1, 1);
  final latest = LocalDate(2100, 12, 31);
  final initial = initialDate.compareTo(earliest) < 0
      ? earliest
      : initialDate.compareTo(latest) > 0
      ? latest
      : initialDate;
  final picked = await showDatePicker(
    context: context,
    initialDate: DateTime(initial.year, initial.month, initial.day),
    firstDate: DateTime(earliest.year, earliest.month, earliest.day),
    lastDate: DateTime(latest.year, latest.month, latest.day),
    initialEntryMode: DatePickerEntryMode.calendarOnly,
    helpText: helpText,
    builder: (context, child) =>
        MediaQuery.withClampedTextScaling(maxScaleFactor: 2.0, child: child!),
  );
  return picked == null
      ? null
      : LocalDate(picked.year, picked.month, picked.day);
}

class LedgerDatePickerField extends StatelessWidget {
  const LedgerDatePickerField({
    super.key,
    required this.label,
    required this.date,
    required this.dateFormat,
    required this.onPick,
    required this.onClear,
    required this.clearKey,
    this.enabled = true,
    this.emptyLabel = '未选择',
    this.helperText,
  });

  final String label;
  final LocalDate? date;
  final String dateFormat;
  final VoidCallback onPick;
  final VoidCallback onClear;
  final Key clearKey;
  final bool enabled;
  final String emptyLabel;
  final String? helperText;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final displayed = date == null
        ? emptyLabel
        : formatDate(date!, pattern: dateFormat);
    return InkWell(
      onTap: enabled ? onPick : null,
      borderRadius: BorderRadius.circular(4),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          helperText: helperText,
          helperMaxLines: 3,
        ),
        child: Row(
          children: [
            const Icon(Icons.calendar_month_outlined),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                displayed,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: date == null ? theme.hintColor : null,
                ),
              ),
            ),
            if (date != null)
              TextButton(
                key: clearKey,
                onPressed: enabled ? onClear : null,
                child: const Text('清空'),
              ),
          ],
        ),
      ),
    );
  }
}
