import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

/// The bar over a screen the Plan tab pushes: the way back, the screen's name
/// and what can be done to it, on the page's own ground.
AppBar planPageBar(String title, {List<Widget> actions = const <Widget>[]}) =>
    AppBar(
      backgroundColor: AppColors.ground,
      titleSpacing: 0,
      title: Text(title, style: AppType.text(18, weight: FontWeight.w600)),
      actions: actions.isEmpty
          ? null
          : <Widget>[...actions, const SizedBox(width: AppSpacing.md)],
    );
