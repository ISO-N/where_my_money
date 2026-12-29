import 'package:material_ui/material_ui.dart';

import '../../domain/presets.dart';

import 'choice_sheet.dart';

Future<String?> pickCurrency(BuildContext context, String selected) =>
    showChoices(
      context,
      title: '选择币种',
      selected: selected,
      searchHint: '搜索币种或代码',
      options: [
        for (final code in {
          selected,
          'CNY',
          'USD',
          'HKD',
          'JPY',
          'EUR',
          ...currencies.keys,
        })
          SheetOption(code, currencies[code]!.label, detail: code),
      ],
    );
