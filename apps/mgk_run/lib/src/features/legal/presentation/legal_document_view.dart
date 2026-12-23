import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../settings/presentation/settings_pieces.dart';
import '../domain/legal_document.dart';

/// A [LegalDocument] as the blocks of a page, top to bottom, for the list of a
/// `SettingsPage`. A list of blocks and not one widget, because the policy is
/// long and the list builds only what is near the screen.
///
/// The words are the document's, untouched. No colour: a legal notice signals
/// nothing. A section's name is a heading to a screen reader, which is how
/// somebody finds their way through ten screens of it by ear.
List<Widget> legalDocument(LegalDocument document) {
  final TextStyle body = AppType.text(16, color: AppColors.textBody, line: 25);

  Widget block(Widget child, {required double after}) => Padding(
    padding: settingsSide.copyWith(bottom: after),
    child: child,
  );

  return <Widget>[
    if (document.lead case final String lead)
      block(Text(lead, style: AppType.text(17, line: 26)), after: 24),
    for (final LegalSection section in document.sections) ...<Widget>[
      if (section.heading case final String heading)
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 10),
          child: SectionTitle(heading),
        ),
      for (final String paragraph in section.paragraphs)
        block(Text(paragraph, style: body), after: 14),
      for (final String bullet in section.bullets)
        block(_Bullet(bullet, style: body), after: 12),
      const SizedBox(height: 12),
    ],
    if (document.footnote case final String footnote)
      Padding(
        padding: settingsSide,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: AppColors.hairline)),
          ),
          child: Padding(
            padding: const EdgeInsets.only(top: AppSpacing.lg),
            child: Text(
              footnote,
              style: AppType.text(15, color: AppColors.textLabel, line: 23),
            ),
          ),
        ),
      ),
  ];
}

class _Bullet extends StatelessWidget {
  const _Bullet(this.words, {required this.style});

  final String words;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      // Level with the first line, however large the text is.
      SizedBox(
        width: 16,
        height: MediaQuery.textScalerOf(context).scale(16) / 16 * 25,
        child: const Align(
          alignment: Alignment.centerLeft,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: AppColors.textLabel,
              shape: BoxShape.circle,
            ),
            child: SizedBox.square(dimension: 5),
          ),
        ),
      ),
      Expanded(child: Text(words, style: style)),
    ],
  );
}
