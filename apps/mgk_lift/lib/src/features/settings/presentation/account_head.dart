import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../../design/design.dart';

/// Whose account this is: a circle with their initials, a name, and what is
/// under it. At the top of Settings, where it opens the account, and at the
/// top of the account itself.
class AccountHead extends StatelessWidget {
  const AccountHead({
    super.key,
    required this.initials,
    required this.title,
    this.lines = const <String>[],
    this.onTap,
  });

  /// Null draws the generic mark, for nobody signed in.
  final String? initials;

  /// The name where there is one, the address where there is not.
  final String title;

  /// The address under a name, what is paid for, or what is on this phone
  /// only.
  final List<String> lines;

  /// Null draws it with no arrow.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tap = onTap;
    // The circle does not grow with the text, so its letters do not either.
    final face = MediaQuery.withNoTextScaling(
      child: InitialsAvatar(initials: initials, size: 56),
    );
    final large = isLargeText(context);
    final body = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 64),
      child: Row(
        children: <Widget>[
          if (!large) ...<Widget>[face, const SizedBox(width: AppSpacing.lg)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                // Over the name rather than beside it, where it would leave
                // large text half a line.
                if (large) ...<Widget>[
                  face,
                  const SizedBox(height: AppSpacing.md),
                ],
                Text(
                  title,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: LiftType.text(
                    // An address is longer than a name, and is read a letter
                    // at a time.
                    title.contains('@') ? 18 : 24,
                    weight: LiftType.heavy,
                    spacing: -0.4,
                    height: 1.1,
                  ),
                ),
                for (final line in lines) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    line,
                    style: LiftType.text(
                      14,
                      color: AppColors.textLabel,
                      height: 1.3,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (tap != null) ...<Widget>[
            const SizedBox(width: AppSpacing.xs),
            const Icon(
              Icons.chevron_right,
              size: 20,
              color: AppColors.textLabel,
            ),
          ],
        ],
      ),
    );
    return Semantics(
      container: true,
      button: tap != null,
      label: <String>[title, ...lines].join(', '),
      onTap: tap,
      excludeSemantics: true,
      child: tap == null
          ? body
          : PressScale(
              onTap: tap,
              child: ColoredBox(color: Colors.transparent, child: body),
            ),
    );
  }
}
