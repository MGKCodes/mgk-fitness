import 'package:flutter/widgets.dart';

/// Says whether the keyboard is up, to whatever stands inside a `Scaffold`.
///
/// A `Scaffold` shrinks its body to clear the keyboard and hides the inset
/// from it, so nothing inside can tell. The shell needs to: its tabs would
/// otherwise ride up and sit on the keyboard, under the composer.
///
/// Put it above the `Scaffold`. It rebuilds on every frame of the keyboard's
/// slide and its [child] does not: only what asked [isUp] is rebuilt, and only
/// when the answer changes.
class KeyboardWatch extends StatelessWidget {
  const KeyboardWatch({super.key, required this.child});

  final Widget child;

  /// False with no [KeyboardWatch] above, which is a widget tested on its own.
  static bool isUp(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_KeyboardUp>()?.up ?? false;

  @override
  Widget build(BuildContext context) => _KeyboardUp(
    up: MediaQuery.viewInsetsOf(context).bottom > 0,
    child: child,
  );
}

class _KeyboardUp extends InheritedWidget {
  const _KeyboardUp({required this.up, required super.child});

  final bool up;

  @override
  bool updateShouldNotify(_KeyboardUp oldWidget) => up != oldWidget.up;
}
