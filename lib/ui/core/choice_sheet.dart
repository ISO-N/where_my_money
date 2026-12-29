import 'package:material_ui/material_ui.dart';

import 'motion.dart';
import 'receipt_view.dart';
import 'theme.dart';

class SheetOption<T> {
  const SheetOption(
    this.value,
    this.label, {
    this.icon,
    this.color = green,
    this.group,
    this.detail,
    this.trailingIcon,
  });

  final T value;
  final String label;
  final IconData? icon;
  final Color color;
  final String? group;
  final String? detail;
  final IconData? trailingIcon;
}

Future<T?> showChoices<T>(
  BuildContext context, {
  required String title,
  required List<SheetOption<T>> options,
  T? selected,
  String? searchHint,
}) {
  return showMoneySheet<T>(
    context: context,
    builder: (_) => _ChoiceList(
      title: title,
      options: options,
      selected: selected,
      searchHint: searchHint,
    ),
  );
}

class _ChoiceList<T> extends StatefulWidget {
  const _ChoiceList({
    required this.title,
    required this.options,
    this.selected,
    this.searchHint,
  });
  final String title;
  final List<SheetOption<T>> options;
  final T? selected;
  final String? searchHint;

  @override
  State<_ChoiceList<T>> createState() => _ChoiceListState<T>();
}

class _ChoiceListState<T> extends State<_ChoiceList<T>> {
  final search = TextEditingController();

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = search.text.trim().toLowerCase();
    final visible = query.isEmpty
        ? widget.options
        : widget.options
              .where(
                (option) => [
                  option.label,
                  option.detail,
                  option.group,
                ].any((s) => s?.toLowerCase().contains(query) ?? false),
              )
              .toList();
    final size = MediaQuery.sizeOf(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(14, 0, 14, 12 + keyboard),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: size.height * .78),
          child: LayoutBuilder(
            builder: (context, bounds) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (bounds.maxHeight > 194 || widget.searchHint == null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 0, 0, 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(
                              widget.title,
                              style: sheetTitle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        const CloseButton(),
                      ],
                    ),
                  ),
                if (widget.searchHint != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: TextField(
                      controller: search,
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: widget.searchHint,
                        filled: true,
                        fillColor: paperBackground,
                        isDense: true,
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: search.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: '清除搜索',
                                icon: const Icon(
                                  Icons.cancel_outlined,
                                  size: 20,
                                ),
                                onPressed: () => setState(search.clear),
                              ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                Flexible(
                  child: visible.isEmpty
                      ? const SingleChildScrollView(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Center(child: Text('未找到匹配项')),
                          ),
                        )
                      : ListView.builder(
                          key: ValueKey(query),
                          shrinkWrap: true,
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          itemCount: visible.length,
                          itemBuilder: (context, i) {
                            final option = visible[i];
                            final active = option.value == widget.selected;
                            final group = option.group;
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (group != null &&
                                    (i == 0 || group != visible[i - 1].group))
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      12,
                                      14,
                                      12,
                                      4,
                                    ),
                                    child: Semantics(
                                      header: true,
                                      child: Text(
                                        group,
                                        style: const TextStyle(
                                          color: muted,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ),
                                ListTile(
                                  selected: active,
                                  selectedColor: green,
                                  selectedTileColor: mint,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 2,
                                  ),
                                  leading: option.icon == null
                                      ? null
                                      : IconTile(option.icon, option.color),
                                  title: Text(
                                    option.label,
                                    style: TextStyle(
                                      fontWeight: active
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                    ),
                                  ),
                                  subtitle: option.detail == null
                                      ? null
                                      : Text(option.detail!),
                                  trailing: active
                                      ? const Icon(
                                          Icons.check_rounded,
                                          color: green,
                                        )
                                      : option.trailingIcon == null
                                      ? null
                                      : Icon(option.trailingIcon, color: muted),
                                  onTap: () =>
                                      Navigator.pop(context, option.value),
                                ),
                              ],
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class ChoiceField extends StatelessWidget {
  const ChoiceField({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
    this.icon,
    this.color = green,
  });
  final String label, value;
  final IconData? icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: const BorderSide(color: Color(0xffc0cfc7)),
    ),
    clipBehavior: Clip.antiAlias,
    child: Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(
            spacing: 12,
            children: [
              if (icon != null) Icon(icon, color: color, size: 24),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(color: muted, fontSize: 13),
                    ),
                    Text(
                      value,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.keyboard_arrow_down_rounded,
                color: muted,
                size: 22,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
