import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../../design/design.dart';
import '../domain/session.dart';

/// "How did it feel?" and its four answers (decision 0014).
///
/// One can be chosen. Pressing it again takes it back, and none is ever asked
/// for twice.
class FeelChoice extends StatelessWidget {
  const FeelChoice({super.key, required this.chosen, required this.onChoose});

  final SessionFeel? chosen;

  /// The answer as it now is: null when the chosen one was pressed again.
  final ValueChanged<SessionFeel?> onChoose;

  static const double _gap = 8;

  @override
  Widget build(BuildContext context) {
    // Large text takes two rows of two. Read off the screen and not laid out
    // for, because the page measures this before it places it.
    final wide = MediaQuery.textScalerOf(context).scale(10) <= 13;
    const all = SessionFeel.values;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Semantics(
          header: true,
          child: const CapLabel(
            'How did it feel?',
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: _gap),
        if (wide)
          _row(all)
        else ...<Widget>[
          _row(all.sublist(0, 2)),
          const SizedBox(height: _gap),
          _row(all.sublist(2)),
        ],
      ],
    );
  }

  Widget _row(List<SessionFeel> feels) => Row(
    children: <Widget>[
      for (final (i, feel) in feels.indexed) ...<Widget>[
        if (i > 0) const SizedBox(width: _gap),
        Expanded(child: _answer(feel)),
      ],
    ],
  );

  Widget _answer(SessionFeel feel) {
    final on = feel == chosen;
    void press() => onChoose(on ? null : feel);
    return Semantics(
      button: true,
      selected: on,
      label: feel.label,
      onTap: press,
      excludeSemantics: true,
      child: PressScale(
        onTap: press,
        focusRadius: _radius,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          decoration: BoxDecoration(
            color: on ? AppColors.textPrimary : null,
            // Kept when filled, so choosing one moves nothing.
            border: Border.all(
              color: on ? AppColors.textPrimary : AppColors.choiceEdge,
            ),
            borderRadius: _radius,
          ),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                feel.label.toUpperCase(),
                maxLines: 1,
                style: LiftType.text(
                  13,
                  weight: LiftType.heavy,
                  color: on ? AppColors.onPrimary : AppColors.textPrimary,
                  spacing: 0.8,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static const BorderRadius _radius = BorderRadius.all(Radius.circular(11));
}
