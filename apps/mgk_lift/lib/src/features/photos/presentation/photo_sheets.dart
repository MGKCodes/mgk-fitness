import 'package:flutter/material.dart';

import '../../../design/design.dart';
import '../domain/progress_photo.dart';
import 'photo_words.dart';

/// The three small decisions progress photos ask for, out of the two screens
/// that ask them.
///
/// **Extracted so they can be photographed.** All three were private methods on
/// a `State`, which meant the preview harness could not address them and no
/// screenshot of this app had ever contained one — including the two that the
/// exit sweep in [docs/navigation.md] had already caught shipping without a
/// dismiss affordance. A screen the review tool cannot reach is a screen that
/// gets reviewed once, by hand, and then never again.
///
/// They are functions rather than widgets because that is what the call sites
/// want: each is a question with an answer, awaited inline.

/// Camera or gallery. Returns true for the camera, false for the gallery, null
/// if dismissed.
///
/// Asked every time rather than remembered: the gallery is how you backfill a
/// photo you already took, and the camera is how you do this week — both are
/// normal and neither is the default.
Future<bool?> showPhotoSourceSheet(BuildContext context) {
  return showLiftSheet<bool>(
    context: context,
    builder: (sheet) => MenuSheet(
      title: 'Add a photo',
      children: <Widget>[
        MenuRow(
          Icons.photo_camera_outlined,
          'Take a photo',
          onTap: () => Navigator.of(sheet).pop(true),
        ),
        MenuRow(
          Icons.photo_library_outlined,
          'Choose from photos',
          onTap: () => Navigator.of(sheet).pop(false),
        ),
      ],
    ),
  );
}

/// What to do with one photo. Returns `'exclude'`, `'delete'`, or null.
///
/// The grab bar is load-bearing here more than anywhere: the loudest control on
/// this sheet deletes a photo that cannot be retaken, and it opens on a tap.
/// Somebody who mistapped needs to see a way out.
Future<String?> showPhotoActionsSheet(
  BuildContext context,
  ProgressPhoto photo,
) {
  return showLiftSheet<String>(
    context: context,
    builder: (sheet) => MenuSheet(
      title: 'Week of ${longDay(photo.weekStart)}',
      children: <Widget>[
        MenuRow(
          photo.isExcluded
              ? Icons.visibility_outlined
              : Icons.visibility_off_outlined,
          photo.isExcluded ? 'Include in the sequence' : 'Skip in the sequence',
          detail: 'The photo is kept either way',
          onTap: () => Navigator.of(sheet).pop('exclude'),
        ),
        MenuRow(
          Icons.delete_outline,
          'Delete photo',
          danger: true,
          onTap: () => Navigator.of(sheet).pop('delete'),
        ),
      ],
    ),
  );
}

/// The last word before a photo is gone. True to delete.
///
/// Blunt on purpose: a photo of your own body from eight months ago cannot be
/// retaken.
///
/// [inAccount] is whether deleting it here deletes it from the account too.
/// It does for a subscriber who is signed in, whose photos are backed up. For
/// anybody else nothing leaves the phone, so the account is not mentioned.
Future<bool?> confirmPhotoDelete(
  BuildContext context, {
  bool inAccount = false,
}) {
  return showConfirmSheet<bool>(
    context: context,
    question: 'Delete this photo?',
    explanation: inAccount
        ? 'It goes from this phone and your account, and cannot be undone.'
        : 'It goes from this phone, and cannot be undone.',
    choices: <ConfirmChoice<bool>>[
      const ConfirmChoice<bool>('Keep it', false),
      ConfirmChoice<bool>.danger('Delete', true, said: 'Delete this photo'),
    ],
  );
}
