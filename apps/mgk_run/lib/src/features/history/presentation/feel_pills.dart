import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../domain/run_feel.dart';

/// The four answers to "How did it feel?", on a run just finished and on the
/// run form.
///
/// One row of four, or two rows of two where a word would not fit its pill.
class FeelPills extends StatelessWidget {
  const FeelPills({super.key, required this.chosen, required this.onPressed});

  static const String question = 'How did it feel?';

  final RunFeel? chosen;

  /// The pill that was pressed, the chosen one included: the answer is
  /// optional, so pressing it again takes it back.
  final ValueChanged<RunFeel> onPressed;

  @override
  Widget build(BuildContext context) {
    // "All out", the widest of the four, is under three and a half times the
    // size it is drawn at.
    final double word = MediaQuery.textScalerOf(context).scale(14) * 3.5;
    return LayoutBuilder(
      builder: (context, box) {
        final double pill = (box.maxWidth - 3 * AppSpacing.sm) / 4;
        final int across = word > pill - 2 * AppSpacing.xs ? 2 : 4;
        return Column(
          children: <Widget>[
            for (int from = 0; from < 4; from += across) ...<Widget>[
              if (from > 0) const SizedBox(height: AppSpacing.sm),
              _row(RunFeel.values.sublist(from, from + across)),
            ],
          ],
        );
      },
    );
  }

  Widget _row(List<RunFeel> feels) {
    final int at = chosen == null ? -1 : feels.indexOf(chosen!);
    return ChoicePills(
      labels: <String>[for (final RunFeel feel in feels) feel.word],
      selectedIndex: at < 0 ? null : at,
      onSelected: (i) => onPressed(feels[i]),
    );
  }
}
