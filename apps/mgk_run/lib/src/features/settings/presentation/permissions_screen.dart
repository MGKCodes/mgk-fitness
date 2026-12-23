import 'package:flutter/material.dart';

import '../../health/domain/workout_source.dart';
import 'permissions_section.dart';
import 'settings_pieces.dart';

/// Location and Health, one tap off the settings index.
///
/// The section inside used to sit on the index itself, which cost four rows
/// and a five-line paragraph about iOS Settings paths — text nobody reads
/// until the one day they need it, on a screen everybody opens. That is the
/// textbook case for pushing a level down: the index now says what the
/// permissions are *set to*, and this screen says what to do about it.
class PermissionsScreen extends StatelessWidget {
  const PermissionsScreen({super.key, this.health});

  /// Injected for tests; the real reader otherwise.
  final WorkoutSource? health;

  @override
  Widget build(BuildContext context) => SettingsPage(
    title: 'Permissions',
    children: <Widget>[PermissionsSection(health: health)],
  );
}
