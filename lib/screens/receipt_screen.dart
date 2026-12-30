import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../data/currencies.dart';
import '../data/photos.dart';
import '../logic/numbers.dart';
import '../logic/receipt.dart';
import '../logic/split.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/currency_picker.dart';
import '../widgets/people_card.dart';
import '../widgets/photo.dart';
import '../widgets/tool.dart';

/// Reads a receipt, lets the user check it and say who had what, and gives
/// back a bill to split.
class ReceiptScreen extends StatefulWidget {
  const ReceiptScreen(
    this.path, {
    super.key,
    required this.names,
    this.fixed = false,
  });
  final String path;

  /// Everyone who's splitting so far.
  final List<String> names;

  /// Whether it's always between exactly these people.
  final bool fixed;

  static Future<BillSplit?> open(
    BuildContext context,
    String path,
    List<String> names, {
    bool fixed = false,
  }) => Navigator.of(context).push(
    MaterialPageRoute<BillSplit>(
      builder: (_) => ReceiptScreen(path, names: names, fixed: fixed),
    ),
  );

  @override
  State<ReceiptScreen> createState() => _ReceiptScreenState();
}

class _Item {
  _Item(this.name, this.amount);
  String name;
  double amount;

  /// Who had it, by place in the list. Nobody means everyone.
  final who = <int>{};
}

class _ReceiptScreenState extends State<ReceiptScreen> {
  late final AppState _app = AppScope.read(context);
  late String _path = widget.path;
  late String _currency = _app.currencyChoice(
    'split_currency',
    _app.currencyChoice('from', 'USD'),
  );
  late int _count = widget.names.length;

  final _title = TextEditingController();
  final _tax = TextEditingController();
  final _tip = TextEditingController();
  List<_Item> _items = [];

  ui.Image? _image;
  Receipt? _receipt;
  bool _failed = false, _byItem = false;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _read();
  }

  @override
  void dispose() {
    for (final c in [_title, _tax, _tip]) {
      c.dispose();
    }
    _image?.dispose();
    super.dispose();
  }

  Future<void> _read() async {
    final request = ++_request;
    try {
      final image = await loadPhoto(_path);
      if (!mounted || request != _request) return image.dispose();
      setState(() => _image = image);
      final text = await readAnyScript(
        _app.photos,
        _path,
        Size(image.width + .0, image.height + .0),
      );
      if (!mounted || request != _request) return;
      final r = readReceipt(text, usual: _currency);
      setState(() {
        _receipt = r;
        if (r.currency case final c? when _app.currencies.contains(c)) {
          _currency = c;
        }
        _title.text = r.title;
        _tax.text = r.tax == 0 ? '' : _typed(r.tax);
        _tip.text = r.tip == 0 ? '' : _typed(r.tip);
        _items = [for (final i in r.items) _Item(i.name, i.amount)];
      });
    } catch (e) {
      debugPrint('Could not read the receipt: $e');
      if (mounted && request == _request) setState(() => _failed = true);
    }
  }

  Future<void> _another() async {
    final path = await choosePhoto(context, PhotoUse.receipt);
    if (path == null || !mounted) return;
    setState(() {
      _image?.dispose();
      _image = null;
      _receipt = null;
      _failed = false;
      _items = [];
      _path = path;
    });
    await _read();
  }

  double get _scale => cashScale(_currency);
  int _cents(double v) => (v * _scale).round();

  /// As it would be typed: 6.50, without thousands separators.
  String _typed(double v) => v.toStringAsFixed(currencyDecimals(_currency));
  String _money(double v) => '${formatCash(v, _currency)} $_currency';

  int get _bill => _items.fold(0, (sum, i) => sum + _cents(i.amount));
  int get _taxCents => _cents(parseAmount(_tax.text) ?? 0);
  int get _tipCents => _cents(parseAmount(_tip.text) ?? 0);

  /// How much more the receipt says than what's here.
  double get _off => switch (_receipt?.total) {
    null => 0,
    final total => (_cents(total) - _bill - _taxCents - _tipCents) / _scale,
  };

  String _name(int i) =>
      i < widget.names.length ? widget.names[i] : defaultPersonName(i);

  void _use() {
    final had = _byItem
        ? receiptShares(
            [for (final i in _items) i.amount],
            [for (final i in _items) i.who],
            _count,
            _scale,
          )
        : null;
    Navigator.pop(
      context,
      BillSplit(
        id: 0,
        title: _title.text.trim(),
        date: DateTime.now(),
        currency: _currency,
        bill: _bill / _scale,
        taxPercent: percentFor(_taxCents, _bill),
        tipPercent: percentFor(_tipCents, _bill),
        mode: had == null ? SplitMode.equal : SplitMode.amounts,
        people: [
          for (var i = 0; i < _count; i++) SplitPerson(_name(i), had?[i] ?? 0),
        ],
      ),
    );
  }

  Future<void> _edit([_Item? item]) async {
    final edited = await showSheet<(String, double)?>(
      context,
      (_) => _ItemSheet(
        name: item?.name ?? '',
        amount: item == null ? '' : _typed(item.amount.abs()),
        discount: (item?.amount ?? 0) < 0,
        isNew: item == null,
      ),
    );
    if (edited == null || !mounted) return;
    final (name, amount) = edited;
    setState(() {
      if (item == null) {
        _items.add(_Item(name, amount));
      } else if (amount == 0) {
        _items.remove(item);
      } else {
        item
          ..name = name
          ..amount = amount;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final image = _image, receipt = _receipt;
    return SubPage(
      title: 'Receipt',
      tool: widget.fixed ? Tool.groups : Tool.split,
      children: [
        if (image != null) ...[
          PhotoCard(image, label: 'Your receipt. Opens full screen.'),
          const SizedBox(height: 10),
        ],
        if (_failed)
          const Panel(
            child: Text("Couldn't read that photo", style: cardTitleStyle),
          )
        else if (receipt == null)
          const Reading()
        else if (receipt.isEmpty)
          const Panel(
            child: Text(
              'No prices found. Lay the receipt flat, in good light, and get '
              'all of it in the photo.',
              style: TextStyle(fontSize: 16, height: 1.4),
            ),
          )
        else
          ..._check(context),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: _another,
          icon: const Icon(Icons.photo_camera_outlined),
          label: const Text('Scan again'),
        ),
        const Hint(
          'Receipts are read on your phone, and the photo never leaves it. '
          'Faded or crumpled ones are easy to misread, so check the numbers.',
        ),
      ],
    );
  }

  List<Widget> _check(BuildContext context) {
    final total = (_bill + _taxCents + _tipCents) / _scale, off = _off;
    void refresh([Object? _]) => setState(() {});
    return [
      Panel(
        strong: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Total', style: TextStyle(fontSize: 15)),
            ResultText(_money(total)),
            if (_receipt!.total != null)
              Row(
                children: [
                  Icon(
                    off == 0
                        ? Icons.check_circle_rounded
                        : Icons.error_outline_rounded,
                    color: peach,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      off == 0
                          ? 'Matches the receipt'
                          : 'The receipt says ${_money(_receipt!.total!)}',
                      style: const TextStyle(fontSize: 16),
                    ),
                  ),
                ],
              ),
            if (off != 0) ...[
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => setState(
                  () => _items.add(
                    _Item(off > 0 ? 'Something else' : 'Discount', off),
                  ),
                ),
                child: Text(
                  off > 0
                      ? 'Add the missing ${formatCash(off, _currency)}'
                      : 'Take off ${formatCash(-off, _currency)}',
                ),
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 10),
      Panel(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _title,
              textCapitalization: TextCapitalization.sentences,
              inputFormatters: [LengthLimitingTextInputFormatter(60)],
              decoration: const InputDecoration(
                labelText: 'What was it for?',
                hintText: 'Dinner',
                floatingLabelBehavior: FloatingLabelBehavior.always,
              ),
            ),
            PickButton(
              label:
                  '${currencyFlag(_currency)}  $_currency · '
                  '${currencyNames[_currency]}',
              onTap: () async {
                final c = await pickCurrency(context, _currency);
                if (c != null && mounted) setState(() => _currency = c);
              },
            ),
          ],
        ),
      ),
      const SectionTitle('Who pays'),
      ChoiceRow(
        options: const [(false, 'Split it equally'), (true, 'By what we had')],
        selected: _byItem,
        onChanged: (b) => setState(() => _byItem = b),
      ),
      const SizedBox(height: 10),
      if (!widget.fixed)
        PeopleCard(count: _count, onChanged: (n) => setState(() => _count = n)),
      SectionTitle('Items', count: _items.length),
      if (_byItem)
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 0, 4, 12),
          child: Text(
            'Tap who had each thing. Anything left alone is shared by '
            'everyone.',
            style: TextStyle(height: 1.45),
          ),
        ),
      if (_items.isNotEmpty) RowsCard([for (final i in _items) _row(i)]),
      const SizedBox(height: 10),
      OutlinedButton.icon(
        onPressed: _edit,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add an item'),
      ),
      const SectionTitle('Added on top'),
      Panel(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            for (final (field, label) in [(_tax, 'Tax'), (_tip, 'Tip')]) ...[
              if (field == _tip) const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: field,
                  onChanged: refresh,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: amountFormatters,
                  decoration: InputDecoration(
                    labelText: label,
                    hintText: '0',
                    floatingLabelBehavior: FloatingLabelBehavior.always,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 14),
      FilledButton(
        onPressed: _bill > 0 ? _use : null,
        child: Text(widget.fixed ? 'Use in group' : 'Use in bill split'),
      ),
    ];
  }

  Widget _row(_Item item) => InkWell(
    onTap: () => _edit(item),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SideBySide(
            label: Text(item.name, style: const TextStyle(fontSize: 16)),
            value: Text(
              formatCash(item.amount, _currency),
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
            ),
          ),
          if (_byItem)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Wrap(
                spacing: 6,
                children: [
                  for (var p = 0; p < _count; p++)
                    FilterChip(
                      label: Text(_name(p)),
                      showCheckmark: false,
                      color: WidgetStateProperty.resolveWith((s) {
                        final cs = Theme.of(context).colorScheme;
                        return s.contains(WidgetState.selected)
                            ? cs.primary
                            : cs.surfaceContainerHighest;
                      }),
                      selected: item.who.contains(p),
                      onSelected: (on) => setState(
                        () => on ? item.who.add(p) : item.who.remove(p),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}

/// Changes one item, or adds one. Gives back zero to delete it.
class _ItemSheet extends StatefulWidget {
  const _ItemSheet({
    required this.name,
    required this.amount,
    required this.discount,
    required this.isNew,
  });
  final String name, amount;
  final bool discount, isNew;

  @override
  State<_ItemSheet> createState() => _ItemSheetState();
}

class _ItemSheetState extends State<_ItemSheet> {
  late final _name = TextEditingController(text: widget.name);
  late final _amount = TextEditingController(text: widget.amount);
  late bool _discount = widget.discount;

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  void _done(double amount) {
    final name = _name.text.trim();
    Navigator.pop(context, (
      name.isEmpty ? (_discount ? 'Discount' : 'Item') : name,
      _discount ? -amount : amount,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final amount = parseTypedAmount(_amount);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.isNew ? 'Add an item' : 'Change item',
            style: sheetTitleStyle,
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.sentences,
            inputFormatters: [LengthLimitingTextInputFormatter(60)],
            decoration: const InputDecoration(
              labelText: 'What was it?',
              floatingLabelBehavior: FloatingLabelBehavior.always,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _amount,
            autofocus: widget.isNew,
            onChanged: (_) => setState(() {}),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: amountFormatters,
            decoration: const InputDecoration(
              labelText: 'Price',
              hintText: '0',
              floatingLabelBehavior: FloatingLabelBehavior.always,
            ),
          ),
          SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            title: const Text("It's a discount"),
            value: _discount,
            onChanged: (d) => setState(() => _discount = d),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: amount == null ? null : () => _done(amount),
            child: Text(widget.isNew ? 'Add' : 'Save'),
          ),
          if (!widget.isNew)
            TextButton(
              onPressed: () => _done(0),
              child: const Text('Delete item'),
            ),
        ],
      ),
    );
  }
}
