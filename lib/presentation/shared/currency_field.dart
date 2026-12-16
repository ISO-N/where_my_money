import 'package:material_ui/material_ui.dart';

import '../../domain/value_objects/currency.dart';

class CurrencyField extends StatelessWidget {
  const CurrencyField({
    super.key,
    required this.value,
    required this.onChanged,
    this.label = '币种',
  });
  final String value;
  final ValueChanged<String>? onChanged;
  final String label;
  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String>(
    initialValue: value,
    isExpanded: true,
    decoration: InputDecoration(labelText: label),
    items: [
      for (final code in Currency.supportedCodes)
        DropdownMenuItem(value: code, child: Text(code)),
    ],
    onChanged: onChanged == null ? null : (value) => onChanged!(value!),
  );
}
