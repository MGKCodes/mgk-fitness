/// What Settings, the account and the legal screens are built from that
/// `mgk_ui` has no direction F form of yet. Each says which older widget it
/// stands in for, so a shared one can replace both.
library;

import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../auth/presentation/photo_page.dart';

/// The margin at each side of everything on these pages.
const EdgeInsets settingsSide = EdgeInsets.symmetric(
  horizontal: AppSpacing.screen,
);

/// A page Settings opens: the way back and the page's name, then one column
/// that scrolls under them. Stands in for a `Scaffold` with an `AppBar`.
///
/// The name is where the You tab has its own, so opening Settings from it moves
/// nothing.
class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.title,
    required this.children,
    this.leading,
    this.canLeave = true,
    this.foot,
    this.last,
  });

  final String title;

  /// Top to bottom, built as they are scrolled to. Each keeps its own margin
  /// ([settingsSide]).
  final List<Widget> children;

  /// In the place of the way back, for a page left by an answer.
  final Widget? leading;

  /// False takes the way back away, while something is happening that leaving
  /// would hide.
  final bool canLeave;

  /// Stays at the bottom of the screen while the rest scrolls.
  final Widget? foot;

  /// Under everything: at the bottom of the screen when the rest is shorter
  /// than it, and after the rest when it is not, so it never covers a row.
  final Widget? last;

  @override
  Widget build(BuildContext context) {
    final bool pushed = ModalRoute.of(context)?.impliesAppBarDismissal ?? false;
    final Widget? start =
        leading ??
        (canLeave && pushed
            ? const BackButton(color: AppColors.textPrimary)
            : null);

    return Scaffold(
      backgroundColor: AppColors.ground,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          PageBar(
            child: Padding(
              padding: EdgeInsets.only(
                left: start == null ? AppSpacing.screen : 4,
                right: AppSpacing.screen,
              ),
              child: Row(
                children: <Widget>[
                  ?start,
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        title,
                        style: AppType.text(18, weight: FontWeight.w600),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: FadeUnderBar(
              // The column is padding inside the list, not a box round it, so
              // a phone on its side still scrolls from its edges.
              child: LayoutBuilder(
                builder: (context, box) {
                  final EdgeInsets column = _column(context, box.maxWidth);
                  final double foot = this.foot == null
                      ? screenFoot(context) + AppSpacing.md
                      : AppSpacing.xl;
                  return CustomScrollView(
                    slivers: <Widget>[
                      SliverPadding(
                        padding: column.copyWith(
                          top: FadeUnderBar.extent,
                          bottom: last == null ? foot : AppSpacing.xl,
                        ),
                        sliver: SliverList.list(children: children),
                      ),
                      if (last case final Widget last)
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: Padding(
                            padding: column.copyWith(bottom: foot),
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: last,
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
          if (foot case final Widget foot)
            PageColumn(
              child: Padding(
                padding: EdgeInsets.only(bottom: screenFoot(context)),
                child: foot,
              ),
            ),
        ],
      ),
    );
  }

  /// The margins that make [PageColumn]'s column.
  static EdgeInsets _column(BuildContext context, double width) {
    final EdgeInsets safe = MediaQuery.paddingOf(context);
    final double room = width - safe.left - safe.right;
    final double spare = math.max(
      0,
      (room - PageColumn.width - 2 * AppSpacing.screen) / 2,
    );
    return EdgeInsets.only(left: safe.left + spare, right: safe.right + spare);
  }
}

/// A title, then ruled rows. Stands in for `SettingsGroup`.
class SettingsSection extends StatelessWidget {
  const SettingsSection({super.key, required this.title, required this.rows});

  final String title;
  final List<RuledRow> rows;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      SectionTitle(title),
      const SizedBox(height: AppSpacing.md),
      RuledTable(inset: AppSpacing.screen, rows: rows),
    ],
  );
}

/// The title of a part of a page, and a heading to a screen reader.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.words, {super.key});

  final String words;

  @override
  Widget build(BuildContext context) => Padding(
    padding: settingsSide,
    child: Semantics(
      header: true,
      child: Text(
        words,
        style: AppType.text(19, weight: FontWeight.w600, line: 24),
      ),
    ),
  );
}

/// A line of explanation under the thing it explains.
class Aside extends StatelessWidget {
  const Aside(this.words, {super.key});

  final String words;

  @override
  Widget build(BuildContext context) => Padding(
    padding: settingsSide,
    child: Text(
      words,
      style: AppType.text(14, color: AppColors.textLabel, line: 20),
    ),
  );
}

/// What a page has to say, where the words are the point of it.
class Statement extends StatelessWidget {
  const Statement(this.words, {super.key});

  final String words;

  @override
  Widget build(BuildContext context) => Padding(
    padding: settingsSide,
    child: Text(words, style: AppType.body),
  );
}

/// One row: what it is, and what it is set to. With no room for both on a
/// line, as an address has none at large text, the value goes under its name.
/// Stands in for `SettingsRow`, and with a [note] for the older tile that had a
/// sentence under its title.
///
/// [leaves] is for a row that opens something outside the app, whose mark says
/// so.
RuledRow settingsRow(
  String label, {
  String? value,
  String? note,
  Widget? icon,
  VoidCallback? onTap,
  bool bad = false,
  bool leaves = false,
  bool mark = true,
}) => RuledRow(
  height: note == null ? 48 : 64,
  onTap: onTap,
  semanticsLabel: <String>[
    if (value == null) label else '$label, $value',
    ?note,
  ].join('. '),
  cells: <RuledCell>[
    if (icon != null) ...<RuledCell>[
      RuledCell.fit(icon),
      const RuledCell.fit(SizedBox(width: AppSpacing.lg)),
    ],
    RuledCell.drawing(
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.lg,
              runSpacing: 2,
              children: <Widget>[
                Text(
                  label,
                  style: note == null
                      ? AppType.text(16, color: AppColors.textBody, line: 24)
                      : AppType.text(16, weight: FontWeight.w500, line: 22),
                ),
                if (value != null)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (bad) ...<Widget>[
                        // The red is on the mark: red words on this ground come
                        // to 4 to 1, under the 4.5 that text needs.
                        const Icon(
                          Icons.error_outline,
                          size: 18,
                          color: AppColors.danger,
                        ),
                        const SizedBox(width: 6),
                      ],
                      Flexible(
                        child: Text(
                          value,
                          style: AppType.text(
                            16,
                            weight: FontWeight.w600,
                            line: 24,
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
            if (note != null)
              Text(
                note,
                style: AppType.text(14, color: AppColors.textLabel, line: 20),
              ),
          ],
        ),
      ),
    ),
    if (onTap != null && mark)
      RuledCell.fit(
        Padding(
          padding: const EdgeInsets.only(left: AppSpacing.xs),
          child: Icon(
            leaves ? Icons.open_in_new : Icons.chevron_right,
            size: leaves ? 18 : 22,
            color: AppColors.textLabel,
          ),
        ),
      ),
  ],
);

/// The mark before a [settingsRow]'s words.
Widget settingsIcon(IconData icon, {Color color = AppColors.textBody}) =>
    Icon(icon, size: 22, color: color);

/// Something that is on or off, as one thing to a screen reader. Keeps no
/// margin.
class SwitchLine extends StatelessWidget {
  const SwitchLine({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;

  /// Null while something is in flight.
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Row(
      children: <Widget>[
        Expanded(
          child: Text(
            label,
            style: AppType.text(16, weight: FontWeight.w500, line: 22),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Switch(value: value, onChanged: onChanged),
      ],
    ),
  );
}

/// A question that has to be answered before anything else: its title, what it
/// means, and the answers under each other. Stands in for `AlertDialog`.
///
/// A dialog and not a sheet, because two of these must not be waved away and a
/// sheet's handle says that it can be.
class StatementDialog extends StatelessWidget {
  const StatementDialog({
    super.key,
    required this.title,
    required this.body,
    required this.actions,
  });

  final String title;
  final List<Widget> body;

  /// Top to bottom, the one to press first.
  final List<Widget> actions;

  /// What a dialog says first.
  static final TextStyle words = AppType.text(
    16,
    color: AppColors.textBody,
    line: 24,
  );

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: AppColors.surface,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    insetPadding: const EdgeInsets.all(AppSpacing.xl),
    constraints: const BoxConstraints(maxWidth: PageColumn.width),
    child: Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Semantics(
              container: true,
              header: true,
              namesRoute: defaultTargetPlatform != TargetPlatform.iOS,
              child: Text(
                title,
                style: AppType.text(
                  22,
                  weight: FontWeight.w600,
                  tracking: -0.3,
                  line: 28,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            ...body,
            const SizedBox(height: AppSpacing.xl),
            for (int i = 0; i < actions.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(height: 10),
              actions[i],
            ],
          ],
        ),
      ),
    ),
  );
}
