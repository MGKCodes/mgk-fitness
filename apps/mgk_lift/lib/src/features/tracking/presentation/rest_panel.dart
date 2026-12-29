import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:mgk_health/mgk_health.dart' show LiveHeart;
import 'package:mgk_ui/mgk_ui.dart';

import '../../../design/design.dart';
import '../../health/presentation/heart_mark.dart';
import '../../onboarding/domain/walkthrough_spot.dart';
import '../domain/rest_timer.dart';
import 'set_foot.dart';

/// The rest since the last set, where the dials stand between sets.
///
/// **Rest is still not a mode.** The sheet above it is pressed as at any other
/// time, and doing so puts the dials back with the rest still counting in the
/// header. This is only what is worth reading while standing at a bar and not
/// lifting it: how long is left, and what is next.
class RestPanel extends StatelessWidget {
  const RestPanel({
    super.key,
    required this.rest,
    required this.clock,
    required this.next,
    required this.onAdjust,
    required this.onSwap,
    required this.onMenu,
    this.best,
    this.short = false,
    this.heart,
  });

  final RestTimer rest;

  /// The screen's one-second clock, which the figure repaints from. See
  /// [RestTimer] for why it only decides when to repaint.
  final ValueListenable<DateTime> clock;

  /// `Next: set 3, 62.5 kg for 8.`
  final String next;

  final void Function(Duration by) onAdjust;

  /// What can be done to the lift that is next, as over the dials.
  final VoidCallback onSwap;
  final VoidCallback onMenu;

  /// A new best the rest follows.
  final Widget? best;

  /// A short phone, where the figure stands smaller.
  final bool short;

  /// The heart beside the time, where something is measuring it.
  final ValueListenable<LiveHeart>? heart;

  static const Duration _step = Duration(seconds: 30);

  @override
  Widget build(BuildContext context) {
    // Lit by the walkthrough's practice set, the moment a rest starts.
    return WalkthroughTarget(
      id: WalkthroughSpot.rest,
      child: ValueListenableBuilder<DateTime>(
        valueListenable: clock,
        builder: (context, now, _) {
          final over = rest.isDoneAt(now);
          // Past zero it counts up: how long the lifter has actually rested,
          // not a timer frozen at 0:00. See [RestTimer.overtimeAt].
          final time = RestTimer.format(
            over ? rest.overtimeAt(now) : rest.remainingAt(now),
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (best != null)
                Padding(padding: const EdgeInsets.only(bottom: 4), child: best),
              InHandHeading(
                label: over ? 'Rest over' : 'Rest',
                onSwap: onSwap,
                onMenu: onMenu,
              ),
              // Not made taller still by the phone's text size: it is read
              // from across a rack as it is.
              MediaQuery.withNoTextScaling(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    Expanded(
                      child: HeroFigure(
                        over ? '+$time' : time,
                        size: short ? 68 : 108,
                        semanticsLabel: over ? '$time over' : '$time left',
                      ),
                    ),
                    if (heart case final heart?)
                      Padding(
                        // On the figure's own foot.
                        padding: EdgeInsets.only(bottom: short ? 6 : 12),
                        child: RestHeart(heart: heart),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Text(
                next,
                style: LiftType.text(
                  16,
                  weight: LiftType.semi,
                  color: AppColors.textSoft,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 12),
              // Gone once rest is over: adding thirty seconds to a finished
              // timer is not what anyone means by it.
              if (!over)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: SlabButton(
                          label: '−30 s',
                          filled: false,
                          compact: true,
                          onPressed: () => onAdjust(-_step),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: SlabButton(
                          label: '+30 s',
                          filled: false,
                          compact: true,
                          onPressed: () => onAdjust(_step),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
