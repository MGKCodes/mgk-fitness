import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../../design/design.dart';
import '../domain/rest_timer.dart';
import '../domain/session.dart';
import 'today_words.dart';

/// The top of the session: back, its name and the clock, and what is done to
/// the whole of it.
class SessionHeader extends StatelessWidget {
  const SessionHeader({
    super.key,
    required this.session,
    required this.editing,
    required this.clock,
    required this.onBack,
    required this.onMenu,
    required this.onAdd,
    required this.onOpenCoach,
    required this.onFinish,
    this.rest,
    this.onShowRest,
    this.saving = false,
  });

  final Session session;

  /// Done instead of Finish, and the date where the clock was.
  final bool editing;

  /// Read by the clock alone, so a second passing redraws nothing else.
  final ValueListenable<DateTime> clock;

  /// Leaves the session running and goes back. Every change is already
  /// written and the session stays open, which is why this asks nothing.
  final VoidCallback onBack;

  /// Pressing the session's name.
  final VoidCallback onMenu;

  /// Adds lifts. Null when the session is full.
  final VoidCallback? onAdd;

  /// Opens the coach. Null draws no mark.
  final VoidCallback? onOpenCoach;

  /// Null with nothing logged: finishing would put an empty session in the
  /// log.
  final VoidCallback? onFinish;

  /// A rest counting while the dials are up, shown small beside the clock.
  final RestTimer? rest;
  final VoidCallback? onShowRest;

  /// The session is being finished, which can wait a few seconds on Health.
  final bool saving;

  @override
  Widget build(BuildContext context) {
    final small = LiftType.text(15, color: AppColors.textQuiet);
    final rest = this.rest;
    // Large text stops growing here before it does below, as it does in a
    // phone's own bars: at twice the size, Finish took the session's name off
    // a narrow screen.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
        child: Row(
          children: <Widget>[
            AppIconButton(
              onPressed: onBack,
              icon: backIcon(context),
              color: AppColors.textLabel,
              tooltip: editing
                  ? 'Back, your changes are saved'
                  : 'Back, the session stays open',
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  _Name(name: session.name, onPressed: onMenu),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: editing
                        ? Text(
                            'Editing, ${shortDate(session.startedAt)}',
                            style: small,
                          )
                        : ValueListenableBuilder<DateTime>(
                            valueListenable: clock,
                            builder: (context, now, _) => Row(
                              children: <Widget>[
                                Text(
                                  _clockText(
                                    now.difference(session.startedAt).abs(),
                                  ),
                                  style: small,
                                ),
                                if (rest != null)
                                  _SmallRest(
                                    rest: rest,
                                    now: now,
                                    style: LiftType.text(
                                      15,
                                      weight: LiftType.bold,
                                    ),
                                    onPressed: onShowRest,
                                  ),
                              ],
                            ),
                          ),
                  ),
                ],
              ),
            ),
            AppIconButton(
              icon: Icons.add,
              tooltip: 'Add a lift',
              onPressed: onAdd,
              color: AppColors.textPrimary,
            ),
            if (onOpenCoach != null) CoachMark(onPressed: onOpenCoach!),
            AppTextButton(
              label: saving
                  ? 'Saving'
                  : editing
                  ? 'Done'
                  : 'Finish',
              onPressed: onFinish,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.textPrimary,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                minimumSize: const Size(48, 48),
                textStyle: LiftType.text(15, weight: LiftType.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The session's name, pressed for what it adds up to and to discard it.
class _Name extends StatelessWidget {
  const _Name({required this.name, required this.onPressed});

  final String name;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: name,
    hint: 'What it adds up to so far',
    onTap: onPressed,
    excludeSemantics: true,
    child: PressScale(
      onTap: onPressed,
      child: ColoredBox(
        color: Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Flexible(
                child: Text(
                  name.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: LiftType.cap(color: AppColors.textPrimary),
                ),
              ),
              const Icon(
                Icons.expand_more,
                size: 18,
                color: AppColors.textLabel,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _SmallRest extends StatelessWidget {
  const _SmallRest({
    required this.rest,
    required this.now,
    required this.style,
    required this.onPressed,
  });

  final RestTimer rest;
  final DateTime now;
  final TextStyle style;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final left = RestTimer.format(rest.remainingAt(now));
    return Semantics(
      button: true,
      label: 'Rest, $left left',
      onTap: onPressed,
      excludeSemantics: true,
      child: PressScale(
        onTap: onPressed,
        child: ColoredBox(
          color: Colors.transparent,
          child: Padding(
            // No taller than the clock beside it: the sheet must not move
            // under the finger that put the dials back. The button by Log
            // set is the large way to it.
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text('Rest $left', style: style),
          ),
        ),
      ),
    );
  }
}

/// The coach at the head of a screen that covers the tabs.
class CoachMark extends StatelessWidget {
  const CoachMark({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'Ask the coach',
    excludeFromSemantics: true,
    child: Semantics(
      button: true,
      label: 'Ask the coach',
      onTap: onPressed,
      excludeSemantics: true,
      child: PressScale(
        onTap: onPressed,
        child: const SizedBox(
          width: 44,
          height: 48,
          child: Center(child: CoachBadge()),
        ),
      ),
    ),
  );
}

String _clockText(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final sec = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$sec' : '$m:$sec';
}
