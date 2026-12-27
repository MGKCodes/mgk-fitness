import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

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
  return showDialog<OpenSessionChoice>(
    context: context,
    builder: (context) => AlertDialog(
      // At a large text size the question and its answers are taller than a
      // small phone.
      scrollable: true,
      title: Text('$openName is still open'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'Resume it, or discard it and start $wantedName? Discarding drops '
            "every set you have logged in $openName, and it can't be undone.",
          ),
          const SizedBox(height: AppSpacing.xl),
          SlabButton(
            // A long name would shrink the word that matters. The title has
            // it in full.
            label: openName.length > 14 ? 'Resume it' : 'Resume $openName',
            onPressed: () =>
                Navigator.of(context).pop(OpenSessionChoice.resume),
          ),
          const SizedBox(height: AppSpacing.sm),
          AppTextButton(
            label: 'Discard it',
            onPressed: () =>
                Navigator.of(context).pop(OpenSessionChoice.discardAndStart),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
          ),
          AppTextButton(
            label: 'Cancel',
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    ),
  );
}
