import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../../design/design.dart';
import '../../coaching/presentation/coach_conversation.dart';

/// The shell every "ask the coach to change something" sheet shares.
///
/// **Not `CoachSheet` in `coaching/presentation`, which is the coach itself.** Both were called
/// `CoachSheet` and nothing imported both, so the collision never failed a
/// build — it just made every doc reference ambiguous, including two that
/// already pointed the wrong way. This one is the frame around a request; the
/// other is the conversation.
///
/// **Written because the two that existed had already drifted after a day.**
/// Swapping a movement and changing the week are the same interaction — say
/// what you want, read what is proposed, take it or leave it — and they had
/// arrived at two max heights, two label conventions, and one supporting line
/// between them. That is principle 2 in [docs/design.md] applied to
/// composition: if two things occupy the same role, they are one component
/// with two states or they are wrong.
///
/// What it does NOT unify is the body. Picking one replacement and ticking
/// several changes are genuinely different selection models, and forcing them
/// into one widget would be coherence for its own sake.
///
/// Open it with [show], which puts it on Lift's plain sheet, clear of the
/// keyboard.
class AskCoachSheet extends StatefulWidget {
  const AskCoachSheet({
    super.key,
    required this.title,
    required this.hint,
    required this.onAsk,
    required this.children,
    this.subtitle,
    this.footer,
    this.busy = false,
  });

  /// What this sheet is about. **Name its subject where there is one** —
  /// "Instead of Barbell Bench Press" tells you what you are changing; "Change
  /// this week" makes you remember.
  final String title;

  /// One line under the title, for a sheet whose subject is not self-evident.
  final String? subtitle;

  /// The placeholder in the ask field. Written as an example of a real request
  /// rather than an instruction, because it is the only guidance on an empty
  /// sheet.
  final String hint;

  final ValueChanged<String> onAsk;

  /// The proposal, however this sheet shows one. They scroll together.
  final List<Widget> children;

  /// The confirm action, for a sheet that has one. Sheets where tapping an
  /// option IS the confirmation pass null.
  final Widget? footer;

  final bool busy;

  /// How tall a coach sheet may get.
  ///
  /// A ceiling, never a height — see principle 1. Pinned at a fraction, two
  /// suggestions left several hundred pixels of nothing above the input, and
  /// swapping the fixed height for a maxHeight changes nothing on its own
  /// while an `Expanded` inside still fills whatever it is given.
  static const double _maxHeightFraction = 0.75;

  static Future<T?> show<T>(
    BuildContext context, {
    required WidgetBuilder builder,
  }) => showLiftSheet<T>(
    context: context,
    maxHeightFactor: _maxHeightFraction,
    builder: builder,
  );

  @override
  State<AskCoachSheet> createState() => _AskCoachSheetState();
}

class _AskCoachSheetState extends State<AskCoachSheet> {
  final TextEditingController _input = TextEditingController();

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  /// Sent as it stands, empty or not: asking again with no reason given is a
  /// way of asking for something else.
  void _send() {
    widget.onAsk(_input.text);
    _input.clear();
  }

  @override
  Widget build(BuildContext context) {
    final footer = widget.footer;
    return LayoutBuilder(
      builder: (context, box) {
        // The title stays put where there is height for it. Over a keyboard on
        // a small phone, or at the largest text, it goes up with the rest.
        final roomy =
            box.maxHeight >= MediaQuery.textScalerOf(context).scale(300);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Padding(
              padding: EdgeInsets.only(top: AppSpacing.md),
              child: SheetHandle(),
            ),
            if (roomy)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.screen,
                ),
                child: _title(),
              ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.screen,
                  0,
                  AppSpacing.screen,
                  AppSpacing.sm,
                ),
                children: <Widget>[if (!roomy) _title(), ...widget.children],
              ),
            ),
            if (footer != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.screen,
                  AppSpacing.sm,
                  AppSpacing.screen,
                  0,
                ),
                child: footer,
              ),
            ConversationField(
              key: const ValueKey<String>('field'),
              controller: _input,
              enabled: !widget.busy,
              hint: widget.hint,
              sendLabel: 'Ask',
              maxLines: roomy ? 3 : 2,
              onSend: _send,
            ),
          ],
        );
      },
    );
  }

  Widget _title() => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.md),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          header: true,
          child: CapLabel(widget.title, color: AppColors.textPrimary),
        ),
        if (widget.subtitle case final subtitle?)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Text(
              subtitle,
              style: LiftType.text(15, color: AppColors.textBody, height: 1.4),
            ),
          ),
      ],
    ),
  );
}
