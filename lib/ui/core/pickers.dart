import 'package:material_ui/material_ui.dart';

import '../../domain/models/currency.dart';
import '../../domain/time/ledger_time_service.dart';
import 'selectors.dart';

/// Palette offered when creating or editing categories.
const List<int> kCategoryColors = <int>[
  0xFF6B22,
  0xFF9500,
  0xFFCC00,
  0x4CD964,
  0x009688,
  0x2196F3,
  0x673AB7,
  0x9C27B0,
  0xFF2D55,
  0xFF3B30,
  0x8E8E93,
  0x000000,
];

/// Searchable currency selection page.
///
/// Shares the common picker frame, so a query without a match explains itself
/// and can be cleared instead of leaving a blank list.
class CurrencyPickerPage extends StatelessWidget {
  const CurrencyPickerPage({
    super.key,
    required this.currencies,
    this.selectedCode,
    this.title = '选择币种',
  });

  final List<Currency> currencies;
  final String? selectedCode;
  final String title;

  @override
  Widget build(BuildContext context) {
    return SearchablePickerScaffold<Currency>(
      title: title,
      items: currencies,
      searchKey: const Key('currencyPickerSearch'),
      hintText: '搜索币种代码或名称',
      emptyTitle: '没有匹配的币种',
      emptyMessage: '换一个关键词，或清除搜索后查看全部币种。',
      matches: (Currency currency, String query) {
        return currency.code.toLowerCase().contains(query) ||
            currency.name.contains(query) ||
            currency.symbol.toLowerCase().contains(query);
      },
      itemBuilder: (BuildContext context, Currency currency) {
        return ListTile(
          title: Text('${currency.code} ${currency.name}'),
          subtitle: Text('小数位 ${currency.minorDigits}'),
          trailing: currency.code == selectedCode
              ? const Icon(Icons.check)
              : null,
          onTap: () => Navigator.of(context).pop(currency),
        );
      },
    );
  }
}

/// Searchable IANA time zone selection page.
///
/// The transaction form, the plan form and the reconciliation page all use this
/// page, so there is exactly one way to choose a zone.
class TimeZonePickerPage extends StatelessWidget {
  const TimeZonePickerPage({
    super.key,
    required this.timeService,
    this.selectedZoneId,
  });

  final LedgerTimeService timeService;
  final String? selectedZoneId;

  @override
  Widget build(BuildContext context) {
    return SearchablePickerScaffold<String>(
      title: '选择时区',
      items: timeService.availableTimeZoneIds,
      searchKey: const Key('timezonePickerSearch'),
      hintText: '搜索时区，例如 Shanghai',
      emptyTitle: '没有匹配的时区',
      emptyMessage: '换一个关键词，或清除搜索后查看全部时区。',
      matches: (String zone, String query) =>
          zone.toLowerCase().contains(query),
      itemBuilder: (BuildContext context, String zone) {
        return ListTile(
          title: Text(zone),
          trailing: zone == selectedZoneId ? const Icon(Icons.check) : null,
          onTap: () => Navigator.of(context).pop(zone),
        );
      },
    );
  }
}
