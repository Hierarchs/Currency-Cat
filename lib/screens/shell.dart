import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_state.dart';
import '../logic/conversion.dart';
import '../theme.dart';
import '../widgets/calculator.dart';
import '../widgets/cat.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';
import '../widgets/photo.dart';
import '../widgets/tool.dart';
import 'backup_screen.dart';
import 'baking_screen.dart';
import 'currency_screen.dart';
import 'folders_screen.dart';
import 'groups_screen.dart';
import 'home_screen.dart';
import 'metals_screen.dart';
import 'photo_translate_screen.dart';
import 'split_screen.dart';
import 'translate_screen.dart';
import 'unit_screen.dart';

/// Lets any screen switch to another one.
class ShellScope extends InheritedWidget {
  const ShellScope({
    super.key,
    required this.open,
    required this.openTool,
    required this.openFolder,
    required this.startOver,
    required this.amountFields,
    required super.child,
  });

  /// Opens the right converter, filled in.
  final ValueChanged<Conversion> open;

  final ValueChanged<Tool> openTool;

  /// Opens a folder by id.
  final ValueChanged<int> openFolder;

  /// Forgets what was typed on every other screen, after everything saved has
  /// changed.
  final VoidCallback startOver;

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
  const Shell({super.key, required this.widgetTaps});

  /// Conversions to open, tapped on the phone's home screen widget.
  final Stream<Conversion> widgetTaps;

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

  /// The same for groups.
  final _group = ValueNotifier<int?>(null);

  final _split = GlobalKey<SplitScreenState>();

  late final StreamSubscription<Conversion> _taps;

  @override
  void initState() {
    super.initState();
    _taps = widget.widgetTaps.listen((c) {
      if (mounted && c.usableWith(AppScope.read(context).rates)) {
        _openConversion(c);
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _findLostPhoto());
  }

  /// Phones low on memory close the app while the camera is open. This picks
  /// up where it was.
  Future<void> _findLostPhoto() async {
    final app = AppScope.read(context);
    final use = PhotoUse.values.asNameMap()[app.photoUse];
    if (use == null) return;
    app.photoUse = null;
    final path = await app.photos.lost();
    if (path == null || !mounted) return;
    switch (use) {
      case PhotoUse.translate:
        _open(Tool.translate);
        await PhotoTranslateScreen.open(context, path);
      case PhotoUse.receipt:
        _open(Tool.split);
        await WidgetsBinding.instance.endOfFrame;
        await _split.currentState?.scanned(path);
    }
  }

  @override
  void dispose() {
    _taps.cancel();
    _calculator.dispose();
    _folder.dispose();
    _group.dispose();
    super.dispose();
  }

  void _back() {
    if (_drop != _Drop.none) {
      setState(() => _drop = _Drop.none);
    } else if (_current == Tool.folders && _folder.value != null) {
      _folder.value = null;
    } else if (_current == Tool.groups && _group.value != null) {
      _group.value = null;
    } else {
      _show(null);
    }
  }

  void _toggle(_Drop drop) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _drop = _drop == drop ? _Drop.none : drop);
  }

  void _startOver() {
    if (!mounted) return;
    _folder.value = _group.value = null;
    setState(() => _visited.removeWhere((tool, _) => tool != _current));
  }

  void _openFolder(int id) {
    _open(Tool.folders);
    _folder.value = id;
  }

  void _openConversion(Conversion c) {
    final app = AppScope.read(context);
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
    _folder.value = _group.value = null;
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
          Tool.translate => const TranslateScreen(),
          Tool.split => SplitScreen(key: _split),
          Tool.groups => GroupsScreen(openId: _group),
          Tool.folders => FoldersScreen(openId: _folder),
          Tool.backup => const BackupScreen(),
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
        openTool: _open,
        openFolder: _openFolder,
        startOver: _startOver,
        amountFields: _amountFields,
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarBrightness: cs.brightness,
            statusBarIconBrightness: icons,
            systemNavigationBarColor: cs.surface,
            systemNavigationBarIconBrightness: icons,
          ),
          // The section's color washes in behind everything.
          child: AnimatedContainer(
            duration: motion,
            curve: easeOut,
            color: switch (_current) {
              null => cs.surface,
              final tool => tintFor(context, tool.color),
            },
            child: Scaffold(
              backgroundColor: Colors.transparent,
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
      ),
    );
  }

  Widget _bar(ColorScheme cs) {
    final open = _drop == _Drop.menu;
    return SafeArea(
      bottom: false,
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 592),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: Row(
              children: [
                Pressable(
                  depth: .92,
                  child: IconButton(
                    tooltip: open ? 'Close menu' : 'Menu',
                    onPressed: () => _toggle(_Drop.menu),
                    style: IconButton.styleFrom(
                      fixedSize: const Size.square(52),
                      backgroundColor: cs.surfaceContainer,
                      foregroundColor: cs.onSurface,
                    ),
                    icon: TweenAnimationBuilder(
                      tween: Tween(end: open ? 1.0 : 0.0),
                      duration: const Duration(milliseconds: 260),
                      curve: easeOut,
                      builder: (_, t, _) => AnimatedIcon(
                        icon: AnimatedIcons.menu_close,
                        progress: AlwaysStoppedAnimation(t),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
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
    );
  }

  Widget _content(BuildContext context) {
    final pages = _visited.keys.toList();
    return Stack(
      children: [
        ExcludeSemantics(
          excluding: _drop != _Drop.none,
          child: Entrance(
            trigger: (_current, _visited[_current]?.key),
            child: IndexedStack(
              index: _current == null ? 0 : pages.indexOf(_current!) + 1,
              sizing: StackFit.expand,
              children: [const HomeScreen(), ..._visited.values],
            ),
          ),
        ),
        Positioned.fill(
          child: AnimatedSwitcher(
            duration: quick,
            child: _drop == _Drop.none
                ? null
                : ModalBarrier(
                    color: Colors.black45,
                    semanticsLabel: 'Close',
                    onDismiss: () => setState(() => _drop = _Drop.none),
                  ),
          ),
        ),
        Positioned.fill(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 280),
            reverseDuration: const Duration(milliseconds: 110),
            switchInCurve: easeOut,
            switchOutCurve: Curves.easeIn,
            layoutBuilder: (child, old) => Stack(
              alignment: Alignment.topCenter,
              children: [...old, ?child],
            ),
            // Unfolds from the button that opened it.
            // Solid almost at once, so nothing shows through the text.
            transitionBuilder: (child, a) => FadeTransition(
              opacity: a.drive(CurveTween(curve: const Interval(0, .4))),
              child: ScaleTransition(
                scale: a.drive(Tween(begin: .92, end: 1)),
                alignment: child.key == const ValueKey(_Drop.menu)
                    ? const Alignment(-.86, -1)
                    : const Alignment(.4, -1),
                child: child,
              ),
            ),
            child: switch (_drop) {
              _Drop.none => null,
              _Drop.menu => _DropCard(
                key: const ValueKey(_Drop.menu),
                child: _MenuPanel(
                  current: _current,
                  onPick: (tool) => tool == null ? _show(null) : _open(tool),
                ),
              ),
              _Drop.calculator => _DropCard(
                key: const ValueKey(_Drop.calculator),
                child: CalculatorPanel(
                  _calculator,
                  useLabel: _amountField == null ? null : _current?.title,
                  onUse: (text) {
                    _amountField?.fill(text);
                    setState(() => _drop = _Drop.none);
                  },
                ),
              ),
            },
          ),
        ),
      ],
    );
  }
}

/// The floating card that the menu and calculator open in.
class _DropCard extends StatelessWidget {
  const _DropCard({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 592),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Material(
          color: Theme.of(context).brightness == Brightness.light
              ? Theme.of(context).colorScheme.surface
              : const Color(0xFF1D1C1A),
          elevation: 12,
          shadowColor: Colors.black38,
          borderRadius: BorderRadius.circular(32),
          clipBehavior: Clip.antiAlias,
          child: child,
        ),
      ),
    ),
  );
}

/// Lists every screen.
class _MenuPanel extends StatelessWidget {
  const _MenuPanel({required this.current, required this.onPick});
  final Tool? current;

  /// Called with null for the home screen.
  final ValueChanged<Tool?> onPick;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, tool) in [null, ...Tool.values].indexed)
            Cascade(
              index: i,
              child: Material(
                color: tool == current
                    ? cs.surfaceContainer
                    : Colors.transparent,
                shape: const StadiumBorder(),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  contentPadding: const EdgeInsets.fromLTRB(8, 2, 20, 2),
                  leading: tool == null
                      ? const FaceIcon(Outfit.plain, Color(0xFFFFD9B8))
                      : FaceIcon(tool.outfit, tool.color),
                  title: Text(
                    tool?.title ?? 'Home',
                    style: const TextStyle(fontSize: 17),
                  ),
                  trailing: tool == current
                      ? const CircleAvatar(radius: 4, backgroundColor: peach)
                      : null,
                  onTap: () => onPick(tool),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
