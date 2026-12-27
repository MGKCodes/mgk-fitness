import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../../design/design.dart';

/// What a "More" button opens: the name of the thing, and what can be done to
/// it, a row to each.
class MenuSheet extends StatelessWidget {
  const MenuSheet({
    super.key,
    required this.title,
    required this.children,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final List<Widget> children;

  // As tall as its rows and scrollable below that: a cap overflowed it on a
  // short screen.
  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screen,
        AppSpacing.md,
        AppSpacing.screen,
        AppSpacing.md,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const SheetHandle(),
          Semantics(
            header: true,
            child: Text(
              title,
              style: LiftType.text(20, weight: LiftType.heavy, height: 1.2),
            ),
          ),
          if (subtitle != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                subtitle!,
                style: LiftType.text(15, color: AppColors.textQuiet),
              ),
            ),
          const SizedBox(height: AppSpacing.md),
          ...children,
        ],
      ),
    ),
  );
}

/// One thing that can be done. Null [onTap] draws it out of reach.
class MenuRow extends StatelessWidget {
  const MenuRow(
    this.icon,
    this.label, {
    super.key,
    required this.onTap,
    this.detail,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final String? detail;
  final VoidCallback? onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final color = danger ? AppColors.danger : AppColors.textPrimary;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      minTileHeight: 50,
      enabled: onTap != null,
      leading: Icon(icon, color: onTap == null ? null : color, size: 22),
      title: Text(
        label,
        style: LiftType.text(
          16,
          weight: LiftType.medium,
          color: onTap == null ? AppColors.textLabel : color,
        ),
      ),
      subtitle: detail == null
          ? null
          : Text(detail!, style: LiftType.text(14, color: AppColors.textLabel)),
      onTap: onTap,
    );
  }
}
