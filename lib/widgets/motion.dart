import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Plays a page's entrance whenever [trigger] changes. The pieces below pick
/// the timing up from here, so everything on a page moves together. Phones set
/// to reduce motion skip through it.
class Entrance extends StatefulWidget {
  const Entrance({super.key, required this.trigger, required this.child});
  final Object? trigger;
  final Widget child;

  static Animation<double> of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_EntranceScope>()?.animation ??
      kAlwaysCompleteAnimation;

  @override
  State<Entrance> createState() => _EntranceState();
}

class _EntranceState extends State<Entrance>
    with SingleTickerProviderStateMixin {
  late final _play = AnimationController(vsync: this, duration: motion)
    ..forward();
  Animation<double>? _outer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final outer = Entrance.of(context);
    if (outer == _outer) return;
    _outer?.removeStatusListener(_withOuter);
    _outer = outer..addStatusListener(_withOuter);
  }

  /// Coming back to this page counts as an entrance too.
  void _withOuter(AnimationStatus s) {
    if (s == AnimationStatus.forward) _play.forward(from: 0);
  }

  @override
  void didUpdateWidget(Entrance old) {
    super.didUpdateWidget(old);
    if (old.trigger != widget.trigger) _play.forward(from: 0);
  }

  @override
  void dispose() {
    _outer?.removeStatusListener(_withOuter);
    _play.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _EntranceScope(animation: _play, child: widget.child);
}

class _EntranceScope extends InheritedWidget {
  const _EntranceScope({required this.animation, required super.child});
  final Animation<double> animation;
  @override
  bool updateShouldNotify(_EntranceScope old) => animation != old.animation;
}

/// Fades and glides in from [from], during [start] to [end] of the entrance.
class Enter extends StatelessWidget {
  const Enter({
    super.key,
    required this.child,
    this.from = const Offset(0, 24),
    this.start = 0,
    this.end = 1,
    this.fade = true,
    this.curve = easeOut,
  });
  final Widget child;
  final Offset from;
  final double start, end;
  final bool fade;
  final Curve curve;

  @override
  Widget build(BuildContext context) {
    final play = Entrance.of(context);
    return AnimatedBuilder(
      animation: play,
      child: child,
      builder: (_, child) {
        final t = ((play.value - start) / (end - start)).clamp(0.0, 1.0);
        final moved = Transform.translate(
          offset: from * (1 - curve.transform(t)),
          child: child,
        );
        return fade
            ? Opacity(opacity: easeOut.transform(t), child: moved)
            : moved;
      },
    );
  }
}

/// One row of a list that cascades in when it first appears.
class Cascade extends StatelessWidget {
  const Cascade({super.key, required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Rows past the first screenful don't wait their turn.
    final wait = min(index, 8) * 28;
    final total = 260 + wait;
    return TweenAnimationBuilder(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: Duration(milliseconds: total),
      curve: Interval(wait / total, 1, curve: easeOut),
      child: child,
      builder: (_, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, 14 * (1 - t)),
          child: child,
        ),
      ),
    );
  }
}

/// Sinks slightly under the finger. Taps still go to whatever is inside.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.depth = .97});
  final Widget child;
  final double depth;
  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;
  void _set(bool down) {
    // The finger can still be down after a card has been dragged elsewhere.
    if (mounted) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _set(true),
    onPointerUp: (_) => _set(false),
    onPointerCancel: (_) => _set(false),
    child: AnimatedScale(
      scale: _down ? widget.depth : 1,
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
      child: widget.child,
    ),
  );
}

/// Swaps one text for the next with a small upward roll.
class RollingText extends StatelessWidget {
  const RollingText(this.text, {super.key, this.style, this.semanticsLabel});
  final String text;
  final TextStyle? style;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: quick,
    reverseDuration: const Duration(milliseconds: 60),
    switchInCurve: easeOut,
    // The old text is gone before the new one shows.
    transitionBuilder: (child, a) => FadeTransition(
      opacity: a.drive(CurveTween(curve: const Interval(.45, 1))),
      child: SlideTransition(
        position: a.drive(Tween(begin: const Offset(0, .28), end: Offset.zero)),
        child: child,
      ),
    ),
    layoutBuilder: (current, old) => Stack(
      alignment: Alignment.centerLeft,
      children: [
        for (final o in old) Positioned.fill(child: o),
        ?current,
      ],
    ),
    child: FittedBox(
      key: ValueKey(text),
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(text, style: style, semanticsLabel: semanticsLabel),
    ),
  );
}

/// Calls [builder] with 0 to 1 and back every few seconds, for blinking.
class Blink extends StatefulWidget {
  const Blink({super.key, required this.builder});
  final Widget Function(double closed) builder;
  @override
  State<Blink> createState() => _BlinkState();
}

class _BlinkState extends State<Blink> with SingleTickerProviderStateMixin {
  static final _random = Random();
  late final _lid = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 90),
  );
  Timer? _next;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _next?.cancel();
    // Off for hidden pages and for anyone who has asked for less motion.
    if (TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context)) {
      _wait();
    }
  }

  void _wait() => _next = Timer(
    Duration(milliseconds: 2600 + _random.nextInt(3600)),
    () async {
      try {
        await _lid.forward().orCancel;
        await _lid.reverse().orCancel;
      } on TickerCanceled {
        return;
      }
      if (mounted && (_next?.isActive ?? true) == false) _wait();
    },
  );

  @override
  void dispose() {
    _next?.cancel();
    _lid.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _lid,
    builder: (_, _) => widget.builder(_lid.value),
  );
}
