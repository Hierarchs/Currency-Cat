import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../logic/conversion.dart';
import '../widgets/calculator.dart';
import '../widgets/cat.dart';
import '../widgets/common.dart';
import '../widgets/tool.dart';
import 'baking_screen.dart';
import 'currency_screen.dart';
import 'folders_screen.dart';
import 'home_screen.dart';
import 'metals_screen.dart';
import 'split_screen.dart';
import 'unit_screen.dart';

/// Lets any screen switch to another one.
class ShellScope extends InheritedWidget {
  const ShellScope({
    super.key,
    required this.open,
    required this.openFolder,
    required this.amountFields,
    required super.child,
  });

  /// Opens the right converter, filled in.
  final ValueChanged<Conversion> open;

  /// Opens a folder by id.
  final ValueChanged<int> openFolder;

  /// Every amount box in the app, so the calculator can fill in the one that's
  /// showing. The boxes add and remove themselves.
  final Set<AmountFieldState> amountFields;

  static ShellScope of(BuildContext context) => maybeOf(context)!;
  static ShellScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ShellScope>();

  @override
  bool updateShouldNotify(ShellScope oldWidget) => false;
}

/// Holds the current screen, with the menu and calculator along the top.
class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

/// What has dropped down from the top bar.
enum _Drop { none, menu, calculator }

class _ShellState extends State<Shell> {
  /// Null is the home screen.
  Tool? _current;
  _Drop _drop = _Drop.none;
  final _calculator = CalculatorModel();
  final _amountFields = <AmountFieldState>{};

  /// Screens stay alive once visited, so typed amounts aren't lost.
  final _visited = <Tool, Widget>{};
  int _opened = 0;

  /// The folder being looked at, or null for the list of folders.
  final _folder = ValueNotifier<int?>(null);

  @override
  void dispose() {
    _calculator.dispose();
    _folder.dispose();
    super.dispose();
  }

  void _back() {
    if (_drop != _Drop.none) {
      setState(() => _drop = _Drop.none);
    } else if (_current == Tool.folders && _folder.value != null) {
      _folder.value = null;
    } else {
      _show(null);
    }
  }

  void _toggle(_Drop drop) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _drop = _drop == drop ? _Drop.none : drop);
  }

  void _openFolder(int id) {
    _open(Tool.folders);
    _folder.value = id;
  }

  void _openConversion(Conversion c) {
    final app = AppScope.of(context);
    switch (c.kind) {
      case Kind.currency:
        app.choose('from', c.from);
        app.choose('to', c.to);
      case Kind.metals:
        app.choose('metal_currency', c.toMoney ? c.to : c.from);
      case Kind.baking:
        app.choose('baking_system', c.system);
      case Kind.oven:
        break;
      case Kind.weight || Kind.distance || Kind.volume:
        app.choose('${c.kind.name}_from', c.from);
        app.choose('${c.kind.name}_to', c.to);
        if (c.kind == Kind.volume) app.choose('volume_system', c.system);
    }
    _open(c.kind.tool, c);
  }

  void _open(Tool tool, [Conversion? preset]) {
    _folder.value = null;
    if (preset != null || !_visited.containsKey(tool)) {
      // A new key makes the screen start fresh with the preset.
      _visited[tool] = KeyedSubtree(
        key: ValueKey(++_opened),
        child: switch (tool) {
          Tool.currency => CurrencyScreen(preset: preset),
          Tool.metals => MetalsScreen(preset: preset),
          Tool.baking => BakingScreen(preset: preset),
          Tool.weight => UnitScreen(Kind.weight, preset: preset),
          Tool.distance => UnitScreen(Kind.distance, preset: preset),
          Tool.volume => UnitScreen(Kind.volume, preset: preset),
          Tool.split => const SplitScreen(),
          Tool.folders => FoldersScreen(openId: _folder),
        },
      );
    }
    _show(tool);
  }

  void _show(Tool? tool) {
    FocusManager.instance.primaryFocus?.unfocus();
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    setState(() {
      _current = tool;
      _drop = _Drop.none;
    });
  }

  AmountFieldState? get _amountField =>
      _amountFields.where((f) => f.isShowing).firstOrNull;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final icons = cs.brightness == Brightness.light
        ? Brightness.dark
        : Brightness.light;
    return PopScope(
      canPop: _current == null && _drop == _Drop.none,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _back();
      },
      child: ShellScope(
        open: _openConversion,
        openFolder: _openFolder,
        amountFields: _amountFields,
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarBrightness: cs.brightness,
            statusBarIconBrightness: icons,
            systemNavigationBarColor: cs.surface,
            systemNavigationBarIconBrightness: icons,
          ),
          child: Scaffold(
            body: Column(
              children: [
                _bar(cs),
                Expanded(
                  child: MediaQuery.removePadding(
                    context: context,
                    removeTop: true,
                    child: _content(context),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _bar(ColorScheme cs) => Material(
    color: cs.surfaceContainer,
    child: SafeArea(
      bottom: false,
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
            child: Row(
              children: [
                IconButton(
                  tooltip: _drop == _Drop.menu ? 'Close menu' : 'Menu',
                  onPressed: () => _toggle(_Drop.menu),
                  iconSize: 30,
                  icon: Icon(
                    _drop == _Drop.menu
                        ? Icons.close_rounded
                        : Icons.menu_rounded,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: CalculatorBar(
                    _calculator,
                    open: _drop == _Drop.calculator,
                    onTap: () => _toggle(_Drop.calculator),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _content(BuildContext context) {
    final pages = _visited.keys.toList();
    final still = MediaQuery.disableAnimationsOf(context);
    return Stack(
      children: [
        ExcludeSemantics(
          excluding: _drop != _Drop.none,
          child: IndexedStack(
            index: _current == null ? 0 : pages.indexOf(_current!) + 1,
            sizing: StackFit.expand,
            children: [const HomeScreen(), ..._visited.values],
          ),
        ),
        if (_drop != _Drop.none)
          Positioned.fill(
            child: ModalBarrier(
              color: Colors.black54,
              semanticsLabel: 'Close',
              onDismiss: () => setState(() => _drop = _Drop.none),
            ),
          ),
        Positioned.fill(
          child: ClipRect(
            child: AnimatedSwitcher(
              duration: Duration(milliseconds: still ? 0 : 200),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              layoutBuilder: (child, old) => Stack(
                alignment: Alignment.topCenter,
                children: [...old, ?child],
              ),
              transitionBuilder: (child, a) => SlideTransition(
                position: a.drive(
                  Tween(begin: const Offset(0, -1), end: Offset.zero),
                ),
                child: child,
              ),
              child: switch (_drop) {
                _Drop.none => null,
                _Drop.menu => _MenuPanel(
                  current: _current,
                  onPick: (tool) => tool == null ? _show(null) : _open(tool),
                ),
                _Drop.calculator => CalculatorPanel(
                  _calculator,
                  useLabel: _amountField == null ? null : _current?.title,
                  onUse: (text) {
                    _amountField?.fill(text);
                    setState(() => _drop = _Drop.none);
                  },
                ),
              },
            ),
          ),
        ),
      ],
    );
  }
}

/// Drops down from the top bar and lists every screen.
class _MenuPanel extends StatelessWidget {
  const _MenuPanel({required this.current, required this.onPick});
  final Tool? current;

  /// Called with null for the home screen.
  final ValueChanged<Tool?> onPick;

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surfaceContainer,
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final tool in [null, ...Tool.values]) ...[
            if (tool != null) const Divider(),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 20,
                vertical: 4,
              ),
              leading: tool == null
                  ? const FaceIcon(Outfit.plain, Color(0xFFFFE3BF))
                  : FaceIcon(tool.outfit, tool.color),
              title: Text(
                tool?.title ?? 'Home',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              selected: tool == current,
              onTap: () => onPick(tool),
            ),
          ],
        ],
      ),
    ),
  );
}
