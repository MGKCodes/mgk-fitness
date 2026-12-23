import 'package:flutter/material.dart';

import 'package:mgk_ui/mgk_ui.dart';
import '../../auth/presentation/form_pieces.dart' show statementTitle;
import '../domain/shape_question.dart';
import 'plan_setup_pieces.dart';

/// "What are you after?": the first question of the plan flow.
///
/// Scripted, not a model turn, for the same reason the intro is: five choices
/// cannot be answered wrong, so there is nothing here for a model to
/// understand. What it buys is that the intake opens already knowing the shape,
/// and spends its turns on the questions that need language (ADR-0011,
/// ADR-0018). It is asked here because the answer only matters to a runner who
/// is getting a plan (ADR-0019).
///
/// Drawn as the Coach tab's opening questions are, on the page the conversation
/// then goes on: the answer given here is the first line of it.
class ShapeQuestionScreen extends StatelessWidget {
  const ShapeQuestionScreen({
    super.key,
    required this.onChosen,
    this.name,
    this.onBack,
  });

  /// Called with the choice. **A null shape is a real answer**, "I'm not sure
  /// yet", and is passed through rather than defaulted, so the coach settles it
  /// on its first turn instead of the screen guessing.
  final void Function(ShapeOption option) onChosen;

  /// What the coach calls them, from the intro. Null is fine; the question just
  /// loses the name.
  final String? name;

  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) => PlanSetupPage(
    leading: onBack == null
        ? null
        : BackButton(color: AppColors.textPrimary, onPressed: onBack),
    body: (context, margins) => ConversationView(
      // Settled at the foot: a question and five answers do not fill a phone,
      // and the answers belong where the thumb is.
      anchor: ConversationAnchor.bottom,
      padding: margins.copyWith(bottom: screenFoot(context)),
      children: <Widget>[
        Entrance(
          child: Semantics(
            header: true,
            child: Text(shapeQuestion(name: name), style: statementTitle),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Entrance(
          index: 1,
          child: RuledTable(
            rows: <RuledRow>[
              for (final ShapeOption option in shapeOptions)
                RuledRow(
                  height: 64,
                  onTap: () => onChosen(option),
                  cells: <RuledCell>[
                    RuledCell(ShapeOptionWords(option)),
                    const RuledCell.fit(
                      Padding(
                        padding: EdgeInsets.only(left: AppSpacing.md),
                        child: Icon(
                          Icons.arrow_forward,
                          size: 18,
                          color: AppColors.textLabel,
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ],
    ),
  );
}
