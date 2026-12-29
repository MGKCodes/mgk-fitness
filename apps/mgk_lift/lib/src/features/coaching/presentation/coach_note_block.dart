import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../../design/design.dart';
import '../domain/coach_note.dart';

/// A [CoachNote] at the end of a session: the coach's mark, what it noticed in
/// the black cut, the sets behind it, and the question it leads to.
///
/// **Set on the page, not said and withdrawn.** A note carries a weight to load
/// and a count of sets, and somebody reads those twice. So it stays where it
/// was put.
///
/// It draws no surface of its own. Today says its note in a `CoachFrame`
/// instead (decision 0012).
class CoachNoteBlock extends StatelessWidget {
  const CoachNoteBlock({super.key, required this.note, this.onAsk});

  final CoachNote note;

  /// Sends [CoachNote.ask] to the coach. Null, or a note with nothing to ask,
  /// leaves the block as a statement with no button under it.
  final ValueChanged<String>? onAsk;

  @override
  Widget build(BuildContext context) {
    final ask = note.ask;
    final send = onAsk;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Semantics(
          container: true,
          // An answer to how the session felt can change it while it is on
          // screen.
          liveRegion: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  const CoachBadge(),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Text(
                      note.headline,
                      style: LiftType.text(
                        17,
                        weight: LiftType.heavy,
                        height: 1.2,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                note.detail,
                style: LiftType.text(
                  14,
                  color: AppColors.textBody,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
        if (ask != null && send != null) ...<Widget>[
          const SizedBox(height: 10),
          // The question in full, because tapping it sends exactly this: a
          // button that said "Ask" would send words nobody had read.
          _AskButton(question: ask, onTap: () => send(ask)),
        ],
      ],
    );
  }
}

/// The question, as the thing to tap.
class _AskButton extends StatelessWidget {
  const _AskButton({required this.question, required this.onTap});

  final String question;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Ask your coach: $question',
      onTap: onTap,
      excludeSemantics: true,
      child: PressScale(
        onTap: onTap,
        focusRadius: CoachFrame.radius,
        child: Container(
          constraints: const BoxConstraints(minHeight: 50),
          padding: const EdgeInsets.fromLTRB(12, 9, 10, 9),
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.choiceEdge),
            borderRadius: CoachFrame.radius,
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Ask your coach',
                      style: LiftType.text(13, color: AppColors.textLabel),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      question,
                      style: LiftType.text(
                        15,
                        weight: LiftType.medium,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              const Icon(
                Icons.chevron_right,
                size: 20,
                color: AppColors.textLabel,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
