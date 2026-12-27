import 'package:flutter/material.dart';

import '../../../design/design.dart';

/// What somebody chose when they tried to start a workout with another open.
enum OpenSessionChoice { resume, discardAndStart }

/// The rule the saved-workout preview used to carry, moved to the Start
/// buttons it guarded (the design review's finding 7): **one session at a
/// time.** A second Start with one already open asks, rather than silently
/// resuming or silently throwing the first away.
///
/// It names both workouts, because "a session is already open" leaves the
/// lifter to remember which, and the answer depends on it. Null is Cancel:
/// nothing changes.
Future<OpenSessionChoice?> askResumeOrDiscard(
  BuildContext context, {
  required String openName,
  required String wantedName,
}) {
  return showConfirmSheet<OpenSessionChoice>(
    context: context,
    question: '$openName is still open',
    explanation:
        'Resume it, or discard it and start $wantedName? Discarding drops '
        "every set you have logged in $openName, and it can't be undone.",
    choices: <ConfirmChoice<OpenSessionChoice>>[
      ConfirmChoice<OpenSessionChoice>.main(
        // A long name would shrink the word that matters. The question has it
        // in full.
        openName.length > 14 ? 'Resume it' : 'Resume $openName',
        OpenSessionChoice.resume,
      ),
      ConfirmChoice<OpenSessionChoice>.danger(
        'Discard it',
        OpenSessionChoice.discardAndStart,
        said: 'Discard it and start $wantedName',
      ),
      const ConfirmChoice<OpenSessionChoice>('Cancel', null),
    ],
  );
}
