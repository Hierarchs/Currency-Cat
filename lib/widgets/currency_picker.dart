import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../data/currencies.dart';
import 'common.dart';

Future<String?> pickCurrency(BuildContext context, String selected) =>
    showSheet<String>(context, (_) => _CurrencyPicker(selected));

class _CurrencyPicker extends StatefulWidget {
  const _CurrencyPicker(this.selected);
  final String selected;
  @override
  State<_CurrencyPicker> createState() => _CurrencyPickerState();
}

class _CurrencyPickerState extends State<_CurrencyPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final pinned = app.pinned;
    final codes = [
      ...pinned,
      ...app.currencies.where((c) => !pinned.contains(c)),
    ].where((c) => currencyMatches(c, _query)).toList();
    final pill = UnderlineInputBorder(
      borderSide: BorderSide.none,
      borderRadius: BorderRadius.circular(40),
    );
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              onChanged: (q) => setState(() => _query = q),
              decoration: InputDecoration(
                hintText: 'Search by country, name or code',
                prefixIcon: const Padding(
                  padding: EdgeInsets.only(left: 18, right: 10),
                  child: Icon(Icons.search_rounded),
                ),
                fillColor: Theme.of(context).colorScheme.surfaceContainer,
                contentPadding: const EdgeInsets.symmetric(vertical: 16),
                border: pill,
                enabledBorder: pill,
                focusedBorder: pill,
              ),
            ),
          ),
          Expanded(
            child: codes.isEmpty
                ? Center(child: Text('No currency matches "$_query"'))
                : ListView.builder(
                    itemCount: codes.length,
                    itemBuilder: (context, i) {
                      final c = codes[i], isPinned = pinned.contains(c);
                      return ListTile(
                        contentPadding: const EdgeInsets.fromLTRB(20, 0, 12, 0),
                        selected: c == widget.selected,
                        leading: Text(
                          currencyFlag(c),
                          style: const TextStyle(fontSize: 24),
                        ),
                        title: Text(currencyNames[c]!),
                        subtitle: Text(c),
                        trailing: IconButton(
                          tooltip: isPinned ? 'Unpin $c' : 'Pin $c',
                          icon: Icon(
                            isPinned
                                ? Icons.star_rounded
                                : Icons.star_border_rounded,
                          ),
                          onPressed: () => app.togglePin(c),
                        ),
                        onTap: () => Navigator.pop(context, c),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
