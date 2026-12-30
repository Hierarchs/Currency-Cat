import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../data/currencies.dart';
import 'common.dart';

Future<String?> pickCurrency(BuildContext context, String selected) =>
    showSheet<String>(context, (_) => _CurrencyPicker(selected));

/// The same list, but tapping a currency pins it.
Future<void> editPins(BuildContext context) =>
    showSheet<void>(context, (_) => const _CurrencyPicker(null));

/// Shown where the pinned currencies would be.
class NoPins extends StatelessWidget {
  const NoPins({super.key});

  @override
  Widget build(BuildContext context) => Panel(
    onTap: () => editPins(context),
    child: const Row(
      children: [
        Icon(Icons.push_pin_outlined),
        SizedBox(width: 14),
        Expanded(
          child: Text(
            'Pin the currencies you use most to see them here.',
            style: TextStyle(fontSize: 16, height: 1.35),
          ),
        ),
      ],
    ),
  );
}

class _CurrencyPicker extends StatefulWidget {
  const _CurrencyPicker(this.selected);

  /// Null when this is for pinning.
  final String? selected;
  @override
  State<_CurrencyPicker> createState() => _CurrencyPickerState();
}

class _CurrencyPickerState extends State<_CurrencyPicker> {
  String _query = '';

  /// Pinned ones first. Fixed while this is open, so that a currency doesn't
  /// jump away when it's pinned.
  late final List<String> _order = () {
    final app = AppScope.read(context);
    return {...app.pinned, ...app.currencies}.toList();
  }();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final pinned = app.pinned;
    final picking = widget.selected != null;
    final codes = _order.where((c) => currencyMatches(c, _query)).toList();
    final pill = UnderlineInputBorder(
      borderSide: BorderSide.none,
      borderRadius: BorderRadius.circular(40),
    );
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        children: [
          if (!picking)
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 14),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('Pinned currencies', style: sheetTitleStyle),
              ),
            ),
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
                                ? Icons.push_pin_rounded
                                : Icons.push_pin_outlined,
                          ),
                          onPressed: () => app.togglePin(c),
                        ),
                        onTap: () => picking
                            ? Navigator.pop(context, c)
                            : app.togglePin(c),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
