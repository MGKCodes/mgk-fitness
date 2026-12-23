import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../history/domain/run_feel.dart';
import '../../history/presentation/feel_pills.dart';
import 'finished_pieces.dart';

/// How a run felt, while its screen is open: what is shown, and saving it.
///
/// Not the screen's own state, because the run's edit form can change it from
/// over the top ([reload]), and because a save outlives the screen when the
/// runner presses Done straight after answering.
class RunFeelAnswer extends ChangeNotifier {
  RunFeelAnswer({int? effort, this.save}) : _shown = effort, _saved = effort;

  /// Writes an effort, or clears it with null, and answers whether it was
  /// written. Null when the run cannot be saved to, and then it is not asked.
  final Future<bool> Function(int? effort)? save;

  int? _shown;
  int? _saved;

  /// Counts the answers, so that a slow save cannot undo a later one.
  int _latest = 0;
  int _written = 0;
  bool _latestFailed = false;

  RunFeel? get feel => RunFeel.of(_shown);

  /// Chooses [pressed], or takes it back when it is the one chosen.
  ///
  /// Shown at once. False when it could not be saved, and what is shown is then
  /// what was saved before it.
  Future<bool> press(RunFeel pressed) async {
    final save = this.save;
    if (save == null) return true;
    final int? effort = feel == pressed ? null : pressed.effort;
    final int answer = ++_latest;
    _latestFailed = false;
    _shown = effort;
    notifyListeners();

    bool ok;
    try {
      ok = await save(effort);
    } catch (_) {
      ok = false;
    }
    if (ok && answer > _written) {
      _written = answer;
      _saved = effort;
    }
    final bool latest = answer == _latest;
    if (latest) _latestFailed = !ok;
    if (_latestFailed && _shown != _saved) {
      _shown = _saved;
      notifyListeners();
    }
    // An answer already replaced is not worth a word about.
    return ok || !latest;
  }

  /// Takes what is stored now, after the run was changed somewhere else.
  void reload(int? effort) {
    _written = ++_latest;
    _latestFailed = false;
    _shown = _saved = effort;
    notifyListeners();
  }
}

/// "How did it feel?", on a run just finished. Saved as it is pressed.
class FinishedFeel extends StatelessWidget {
  const FinishedFeel(this.answer, {super.key});

  final RunFeelAnswer answer;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    header: true,
    label: FeelPills.question,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const ExcludeSemantics(child: FinishedHeading(FeelPills.question)),
        ListenableBuilder(
          listenable: answer,
          builder: (context, _) => FeelPills(
            chosen: answer.feel,
            onPressed: (feel) async {
              final bool ok = await answer.press(feel);
              if (ok || !context.mounted) return;
              AppToast.show(
                context,
                'How it felt could not be saved. Try again.',
              );
            },
          ),
        ),
      ],
    ),
  );
}
