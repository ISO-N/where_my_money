import 'package:material_ui/material_ui.dart';

import '../../domain/models/currency.dart';
import '../../domain/time/ledger_time_service.dart';
import 'builtin_icons.dart';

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

/// Opens the bundled icon grid and returns the selected key.
Future<String?> pickBuiltinIcon(BuildContext context, {String? currentKey}) {
  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (BuildContext context) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('选择内置图标', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 12),
              Flexible(
                child: GridView.builder(
                  shrinkWrap: true,
                  itemCount: kBuiltinIconKeys.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 6,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                  ),
                  itemBuilder: (BuildContext context, int index) {
                    final key = kBuiltinIconKeys[index];
                    final selected = key == currentKey;
                    return InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => Navigator.of(context).pop(key),
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          color: selected
                              ? Theme.of(context).colorScheme.secondaryContainer
                              : null,
                          border: Border.all(
                            color: Theme.of(context).colorScheme.outlineVariant,
                          ),
                        ),
                        child: Icon(iconForKey(key), size: 22),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Opens the color palette and returns the selected RGB value.
Future<int?> pickCategoryColor(BuildContext context, {int? currentColor}) {
  return showDialog<int>(
    context: context,
    builder: (BuildContext context) {
      return AlertDialog(
        title: const Text('选择颜色'),
        content: Wrap(
          spacing: 12,
          runSpacing: 12,
          children: <Widget>[
            for (final color in kCategoryColors)
              InkWell(
                borderRadius: BorderRadius.circular(24),
                onTap: () => Navigator.of(context).pop(color),
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: Color(0xFF000000 | color),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: color == currentColor
                          ? Theme.of(context).colorScheme.onSurface
                          : Colors.transparent,
                      width: 3,
                    ),
                  ),
                ),
              ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
        ],
      );
    },
  );
}

/// Searchable currency selection page.
class CurrencyPickerPage extends StatefulWidget {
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
  State<CurrencyPickerPage> createState() => _CurrencyPickerPageState();
}

class _CurrencyPickerPageState extends State<CurrencyPickerPage> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final items = widget.currencies.where((Currency currency) {
      if (query.isEmpty) {
        return true;
      }
      return currency.code.toLowerCase().contains(query) ||
          currency.name.contains(query) ||
          currency.symbol.toLowerCase().contains(query);
    }).toList();
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: '搜索币种代码或名称',
              ),
              onChanged: (String value) => setState(() => _query = value),
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: items.length,
              itemBuilder: (BuildContext context, int index) {
                final currency = items[index];
                return ListTile(
                  title: Text('${currency.code} ${currency.name}'),
                  subtitle: Text('小数位 ${currency.minorDigits}'),
                  trailing: currency.code == widget.selectedCode
                      ? const Icon(Icons.check)
                      : null,
                  onTap: () => Navigator.of(context).pop(currency),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Searchable IANA time zone selection page.
class TimeZonePickerPage extends StatefulWidget {
  const TimeZonePickerPage({
    super.key,
    required this.timeService,
    this.selectedZoneId,
  });

  final LedgerTimeService timeService;
  final String? selectedZoneId;

  @override
  State<TimeZonePickerPage> createState() => _TimeZonePickerPageState();
}

class _TimeZonePickerPageState extends State<TimeZonePickerPage> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final zones = widget.timeService.availableTimeZoneIds
        .where((zone) => query.isEmpty || zone.toLowerCase().contains(query))
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('选择时区')),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: '搜索时区，例如 Shanghai',
              ),
              onChanged: (String value) => setState(() => _query = value),
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: zones.length,
              itemBuilder: (BuildContext context, int index) {
                final zone = zones[index];
                return ListTile(
                  title: Text(zone),
                  trailing: zone == widget.selectedZoneId
                      ? const Icon(Icons.check)
                      : null,
                  onTap: () => Navigator.of(context).pop(zone),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
