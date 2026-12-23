import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../auth/presentation/form_pieces.dart' show QuietButton;
import '../domain/walkthrough_script.dart';

/// Run's tour over the real app (ADR-0050): the steps in [TourStep], one at a
/// time, ending on the button that starts a run.
///
/// **Over the app, not in front of it.** The shell is running underneath, on
/// its real tabs, and [WalkthroughOverlay] (in `mgk_ui`) veils it with a hole
/// cut round one control, the coach's line beside it. This class is the
/// sequence: which tab to show, which control to light, and when a step is
/// not there to be shown. Lift's is the same shape with a practice set on the
/// end; Run's has none (see the script).
///
/// **One overlay entry, in the root overlay.** The shell is never rebuilt to
/// make room for it.
///
/// **Nothing behind the veil can be pressed.** Every step is a statement, so
/// no hole lets a tap through: the start button is lit at the end and cannot
/// start a run.
class RunTour {
  RunTour({
    required this.overlay,
    required this.targets,
    required this.goTo,
    required this.isSignedIn,
    required this.onEnded,
    this.from = TourStep.today,
  });

  /// Where the veil goes: the root overlay, above every route.
  final OverlayState overlay;

  /// The controls the steps name, registered by the shell's screens.
  final WalkthroughTargets targets;

  /// Shows a tab. The shell's, since it owns which tab is showing.
  final void Function(TourPlace place) goTo;

  /// Whether somebody is signed in: the one line with a variant.
  final bool Function() isSignedIn;

  /// Called once, when it ends: by *Done*, *Skip* or back.
  final VoidCallback onEnded;

  /// Where it starts. The top, always, in the app; a later step for the
  /// plates, which photograph one step each.
  final TourStep from;

  final ValueNotifier<WalkthroughFrame?> _frame =
      ValueNotifier<WalkthroughFrame?>(null);

  OverlayEntry? _entry;
  TourStep? _step;

  /// Which call to [_show] is current. A step looked for over several frames
  /// is abandoned the moment another is asked for, or the tour ends.
  int _run = 0;
  bool _ended = false;

  /// Whether it is still going.
  bool get isRunning => !_ended;

  /// The step on screen, or the one being looked for.
  TourStep? get step => _step;

  /// Frames a step's control is looked for before the step is passed over.
  /// A control that is there is there on the first frame after its tab is;
  /// this is headroom, not a wait.
  static const int _lookFor = 6;

  void start() {
    if (_entry != null || _ended) return;
    final entry = OverlayEntry(
      builder: (_) => WalkthroughOverlay(
        targets: targets,
        frame: _frame,
        onNext: next,
        onSkip: skip,
        card: (_, frame) => _TourCard(frame: frame, onNext: next, onSkip: skip),
      ),
    );
    _entry = entry;
    overlay.insert(entry);
    unawaited(_show(from.index));
  }

  /// The card's button: the next step, or on the last one, the end.
  void next() {
    final current = _step;
    if (_ended || current == null || _frame.value == null) return;
    if (current == TourStep.values.last) return _end();
    unawaited(_show(current.index + 1));
  }

  /// *Skip*, or back: ends it from wherever it is, exactly as *Done* does.
  void skip() => _end();

  /// Takes the tour down without a word: the shell going away under it.
  /// Calls nothing back.
  void dispose() {
    if (_ended) return;
    _ended = true;
    _run++;
    _entry?.remove();
    _entry = null;
    _disposeFrameLater();
  }

  bool _live(int run) => !_ended && run == _run;

  Future<void> _show(int index) async {
    final run = ++_run;
    _frame.value = null;
    if (index >= TourStep.values.length) return _end();
    final step = TourStep.values[index];
    _step = step;

    final place = step.place;
    if (place != null) goTo(place);

    final last = step == TourStep.values.last;
    TourSpot spot = step.spot;
    final String lit = step.lineFor(signedIn: isSignedIn());
    bool found = await _lookForSpot(spot);
    if (!_live(run)) return;
    if (found && spot == TourSpot.today && !_fits(spot, lit)) {
      spot = TourSpot.todayLead;
      found = targets.rectOf(spot) != null;
    }
    // The way out is said even with nothing to light; any other step that
    // has nothing to point at is passed over.
    if (!found && !last) return _show(index + 1);
    if (found) {
      await _reveal(spot, lit);
      if (!_live(run)) return;
      found = targets.rectOf(spot) != null;
    }

    _frame.value = WalkthroughFrame(
      line: step.lineFor(signedIn: isSignedIn(), lit: found),
      target: found ? spot : null,
      next: last ? kTourDone : kTourNext,
      skip: last ? null : kTourSkip,
    );
  }

  /// Looks for [spot] on screen, a frame at a time.
  Future<bool> _lookForSpot(Object spot) async {
    final int run = _run;
    for (var frame = 0; frame < _lookFor; frame++) {
      await WidgetsBinding.instance.endOfFrame;
      if (!_live(run)) return false;
      if (targets.rectOf(spot) != null) return true;
    }
    return false;
  }

  /// Between a control and the card beside it: the hole's padding and the gap,
  /// as `WalkthroughOverlay` draws them.
  static const double _between = 6 + AppSpacing.md;

  /// How much of the screen the card saying [line] takes, with its gap.
  ///
  /// Worked out the way [_TourCard] is laid out, since the overlay does not
  /// say. Being a few points out costs a scroll, not an overlap: the plates and
  /// `walkthrough_test.dart` hold the result.
  double _cardRoom(BuildContext context, String line) {
    final double width = math.min(
      MediaQuery.sizeOf(context).width - 2 * AppSpacing.lg,
      420,
    );
    final TextScaler scaler = MediaQuery.textScalerOf(context);
    final TextPainter words = TextPainter(
      text: TextSpan(
        text: line,
        style: DefaultTextStyle.of(context).style.merge(_TourCard.words),
      ),
      textDirection: Directionality.of(context),
      textScaler: scaler,
    )..layout(maxWidth: width - _TourCard.beside);
    final double height = words.height;
    words.dispose();
    const double around = AppSpacing.lg + 2 * AppSpacing.md;
    return _between +
        around +
        height +
        math.max(PillButtonSize.compact.height, scaler.scale(17) * 1.3 + 16);
  }

  /// Where the card may stand, as the overlay keeps it to.
  static (double top, double bottom) _cardBounds(BuildContext context) {
    final EdgeInsets safe = MediaQuery.paddingOf(
      Navigator.of(context, rootNavigator: true).context,
    );
    return (
      safe.top + AppSpacing.lg,
      MediaQuery.sizeOf(context).height - safe.bottom - AppSpacing.lg,
    );
  }

  /// Whether [spot] and the card can be on screen together, wherever the page
  /// is scrolled to.
  bool _fits(Object spot, String line) {
    final BuildContext? context = targets.contextOf(spot);
    final Rect? rect = targets.rectOf(spot);
    if (context == null || rect == null) return false;
    final (double top, double bottom) = _cardBounds(context);
    return rect.height + _cardRoom(context, line) <= bottom - top;
  }

  /// Scrolls [spot] into the part of the screen nothing floats over, with room
  /// beside it for the card saying [line], when it is not already so. A control
  /// in no scroll view is left as it is.
  Future<void> _reveal(Object spot, String line) async {
    final context = targets.contextOf(spot);
    final rect = targets.rectOf(spot);
    if (context == null || rect == null || !context.mounted) return;
    final ScrollPosition? page = Scrollable.maybeOf(context)?.position;
    if (page == null) return;
    // The tab bar floats over the end of every page, and says nothing of
    // itself to the page's padding, so its own top is where the clear part
    // stops. Without this the week was lit behind the bar on a small phone.
    final double bar =
        targets.rectOf(TourSpot.planTab)?.top ??
        MediaQuery.sizeOf(context).height;
    final double card = _cardRoom(context, line);
    final (double top, double bottom) = _cardBounds(context);
    // Up and down only: a tab still sliding in is off to one side for a few
    // frames, and scrolling its page would not bring it in any sooner.
    final bool clear = rect.top >= top - AppSpacing.lg && rect.bottom <= bar;
    final bool room = rect.top - card >= top || rect.bottom + card <= bottom;
    if (clear && room) return;

    // Under the control, with the control near the top third if there is room
    // for that and higher if there is not.
    final double third = top + (bar - top - rect.height) * 0.3;
    final double to = math.max(
      top,
      math.min(third, bottom - card - rect.height),
    );
    final double offset = (page.pixels + rect.top - to).clamp(
      page.minScrollExtent,
      page.maxScrollExtent,
    );
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      page.jumpTo(offset);
    } else {
      await page.animateTo(
        offset,
        duration: AppMotion.base,
        curve: AppMotion.standard,
      );
    }
  }

  void _end() {
    if (_ended) return;
    _ended = true;
    _run++;
    _frame.value = null;
    _entry?.remove();
    _entry = null;
    goTo(TourPlace.home);
    _disposeFrameLater();
    onEnded();
  }

  /// After the overlay has let go of it, which it does in the frame after
  /// its entry is removed.
  void _disposeFrameLater() {
    SchedulerBinding.instance.addPostFrameCallback((_) => _frame.dispose());
    SchedulerBinding.instance.scheduleFrame();
  }
}

/// The coach's card, as the tour draws it: the badge, the line, and the step's
/// buttons.
class _TourCard extends StatelessWidget {
  const _TourCard({
    required this.frame,
    required this.onNext,
    required this.onSkip,
  });

  final WalkthroughFrame frame;
  final VoidCallback onNext;
  final VoidCallback onSkip;

  static final TextStyle words = AppType.text(15, line: 22);

  static const double _badge = 26;

  /// What is either side of the words, across the card.
  static const double beside = AppSpacing.lg + _badge + 2 * AppSpacing.md;

  @override
  Widget build(BuildContext context) {
    final String? skip = frame.skip;
    // Room for the word in larger text, and for the other button beside it.
    final double text = MediaQuery.textScalerOf(context).scale(1).clamp(1, 1.3);
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: const BorderSide(color: AppColors.elevated),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.md,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // Scrolls rather than overflows: at the largest text sizes a line
            // can be taller than the room the step leaves it.
            Flexible(
              child: SingleChildScrollView(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const CoachBadge(size: _badge),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(child: Text(frame.line, style: words)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: <Widget>[
                Expanded(
                  child: skip == null
                      ? const SizedBox.shrink()
                      : Align(
                          alignment: Alignment.centerLeft,
                          child: QuietButton(
                            label: skip,
                            // Its word starts under the badge.
                            padding: const EdgeInsets.only(
                              right: AppSpacing.md,
                            ),
                            onPressed: onSkip,
                          ),
                        ),
                ),
                SizedBox(
                  width: 124 * text,
                  child: PillButton(
                    label: frame.next,
                    size: PillButtonSize.compact,
                    onPressed: onNext,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
