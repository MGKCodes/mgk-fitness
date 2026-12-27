import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import 'lift_sheet.dart';
import 'lift_type.dart';
import 'slab_button.dart';

/// One answer to a [showConfirmSheet].
class ConfirmChoice<T> {
  /// The answer that changes nothing: an outline.
  const ConfirmChoice(this.label, this.value)
    : filled = false,
      danger = false,
      said = null;

  /// The answer most people want, filled. Most questions have none.
  const ConfirmChoice.main(this.label, this.value)
    : filled = true,
      danger = false,
      said = null;

  /// The answer that takes something away, in red.
  const ConfirmChoice.danger(
    this.label,
    this.value, {
    required String this.said,
  }) : filled = false,
       danger = true;

  /// Written in ordinary case, drawn in capitals.
  final String label;

  /// What the question comes back with. Null is the same as dismissing it.
  final T? value;

  final bool filled;
  final bool danger;

  /// What a screen reader says, naming what goes: `Delete Push`.
  final String? said;
}

/// Asks before something that cannot be taken back, or not for long.
///
/// Gives back the value of the answer pressed, or null when it is dismissed:
/// by the ground above it, by the back gesture, or by pulling it down. A
/// caller must read null as "change nothing".
Future<T?> showConfirmSheet<T>({
  required BuildContext context,
  required String question,
  required String explanation,
  required List<ConfirmChoice<T>> choices,
}) => showLiftSheet<T>(
  context: context,
  builder: (_) => _ConfirmPage<T>(
    question: question,
    explanation: explanation,
    choices: choices,
  ),
);

class _ConfirmPage<T> extends StatefulWidget {
  const _ConfirmPage({
    required this.question,
    required this.explanation,
    required this.choices,
  });

  final String question;
  final String explanation;
  final List<ConfirmChoice<T>> choices;

  @override
  State<_ConfirmPage<T>> createState() => _ConfirmPageState<T>();
}

class _ConfirmPageState<T> extends State<_ConfirmPage<T>> {
  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The answers stand under what scrolls, so every one of them can always be
    // pressed. A phone on its side, or the moment a keyboard takes to go, is
    // too short for that, and there they scroll with the rest.
    final room =
        MediaQuery.sizeOf(context).height -
        MediaQuery.viewInsetsOf(context).bottom;
    final pinned = room >= 480;
    final answers = Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screen,
        AppSpacing.sm,
        AppSpacing.screen,
        AppSpacing.md,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpacing.sm,
        children: <Widget>[
          for (final choice in widget.choices)
            SlabButton(
              label: choice.label,
              semanticsLabel: choice.said,
              filled: choice.filled,
              danger: choice.danger,
              onPressed: () => Navigator.of(context).pop(choice.value),
            ),
        ],
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const Padding(
          padding: EdgeInsets.only(top: AppSpacing.md),
          child: SheetHandle(),
        ),
        Flexible(
          // Drawn whenever there is more than fits, and only then: what is cut
          // can be the line that says it cannot be undone.
          child: Scrollbar(
            controller: _scroll,
            thumbVisibility: true,
            child: SingleChildScrollView(
              controller: _scroll,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.screen,
                      AppSpacing.xs,
                      AppSpacing.screen,
                      AppSpacing.lg,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Semantics(
                          header: true,
                          child: Text(
                            widget.question,
                            style: LiftType.text(
                              // At twice this, a word is wider than a small
                              // phone.
                              isLargeText(context) ? 20 : 24,
                              weight: LiftType.heavy,
                              height: 1.15,
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          widget.explanation,
                          style: LiftType.text(
                            16,
                            color: AppColors.textSoft,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!pinned) answers,
                ],
              ),
            ),
          ),
        ),
        if (pinned) answers,
      ],
    );
  }
}
