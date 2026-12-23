import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/app_radius.dart';
import 'app_haptics.dart';
import 'app_motion.dart';
import 'keyboard_press.dart';

/// Shrinks its child a little while it is held down.
///
/// The cheapest possible thing that makes an interface feel built rather than
/// rendered: a control that acknowledges the finger before the action happens.
/// Material's ink ripple is the platform's answer and it is the wrong one here
/// — a spreading grey circle on a greyscale surface reads as a smudge, and the
/// suite's language is a thing settling rather than a thing splashing.
///
/// Wraps anything tappable, including widgets with their own gesture handling:
/// this only listens, it never consumes.
///
/// With an [onTap] it is also a stop for the keyboard ([KeyboardPress]).
/// Without one it is not, because the child handles its own tap and takes its
/// own focus.
class PressScale extends StatefulWidget {
  const PressScale({
    super.key,
    required this.child,
    this.onTap,
    this.scale = 0.97,
    this.enabled = true,
    this.haptic = true,
    this.focusRadius = AppRadius.controlAll,
    this.focusInset = EdgeInsets.zero,
  });

  final Widget child;

  /// Optional. Leave null when the child already handles its own tap and this
  /// is only here for the feel.
  final VoidCallback? onTap;

  /// Whether pressing also ticks.
  ///
  /// On by default, because this widget already exists to make a control
  /// acknowledge the finger and the tick is the other half of that. Turn it off
  /// where a press is not really a press — a row that scrolls as often as it is
  /// tapped, or a surface holding many of these at once, where every drag would
  /// stutter its way across the screen.
  final bool haptic;

  /// How far it shrinks. Small on purpose — felt, not watched.
  final double scale;

  final bool enabled;

  /// The corners of the ring shown when a keyboard is on this: those of what
  /// is drawn.
  final BorderRadius focusRadius;

  /// How far in from the child's edges that ring is. See [KeyboardPress.inset].
  final EdgeInsets focusInset;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _down = false;

  void _set(bool down) {
    if (!widget.enabled || _down == down) return;
    setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    return Listener(
      // Listener rather than GestureDetector for the press states, so a child
      // that wants the tap still gets it — the two do not fight over the arena.
      onPointerDown: (_) {
        _set(true);
        // On the way down, not on the tap: the tick is the control saying it
        // felt you, which has to happen before whatever the tap does. Dropped
        // rather than awaited — a haptic must never hold a frame.
        if (widget.haptic && widget.enabled) unawaited(AppHaptics.tap());
      },
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: GestureDetector(
        onTap: widget.enabled ? widget.onTap : null,
        behavior: HitTestBehavior.deferToChild,
        // Down with the finger, quickly; back up on a spring, so the control
        // lands rather than stops — the settle is what reads as physical.
        child: AnimatedScale(
          scale: _down && !reduceMotion ? widget.scale : 1,
          duration: _down ? AppMotion.fast : AppMotion.base,
          curve: _down ? AppMotion.standard : AppMotion.snappy,
          child: KeyboardPress(
            onPressed: widget.enabled ? widget.onTap : null,
            radius: widget.focusRadius,
            inset: widget.focusInset,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
