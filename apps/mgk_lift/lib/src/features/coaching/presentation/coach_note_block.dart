import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../domain/coach_note.dart';

/// A [CoachNote] on a card: the coach's mark, what it noticed, the sets behind
/// it, and the question it leads to.
///
/// **Set on the page, not said and withdrawn.** The mark's bubble
/// (`CoachReveal`) types a line and closes on it, which suits a new best said
/// in passing. A note carries a weight to load and a count of sets, and
/// somebody reads those twice: once when the screen opens and again with the
/// bar in front of them. So it stays where it was put.
///
/// It draws no surface of its own. The caller puts it inside the card it
/// belongs to (Track's Today) or gives it one (the summary), so a note about
/// today's session reads as part of today's session.
class CoachNoteBlock extends StatelessWidget {
  const CoachNoteBlock({super.key, required this.note, this.onAsk});

  final CoachNote note;

  /// Sends [CoachNote.ask] to the coach. Null, or a note with nothing to ask,
  /// leaves the block as a statement with no button under it.
  final ValueChanged<String>? onAsk;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ask = note.ask;
    final send = onAsk;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const CoachAvatar(),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    note.headline,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    note.detail,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.textSecondary,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (ask != null && send != null) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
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

  /// Outlined, like Track's second button: a control, without arguing with
  /// the one that starts the session.
  static final ShapeBorder _outline = RoundedRectangleBorder(
    borderRadius: AppRadius.cardAll,
    side: const BorderSide(color: AppColors.elevated),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: 'Ask your coach: $question',
      excludeSemantics: true,
      // The same acknowledgement every other control gives.
      child: PressScale(
        child: Material(
          color: Colors.transparent,
          shape: _outline,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'Ask your coach',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: AppColors.textTertiary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          question,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  const Icon(
                    Icons.arrow_forward,
                    size: 18,
                    color: AppColors.textSecondary,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
