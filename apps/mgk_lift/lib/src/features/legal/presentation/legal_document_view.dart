import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../../design/design.dart';
import '../domain/legal_document.dart';

/// Renders a [LegalDocument]: its heading at the top of what scrolls, the lead
/// in white, a heading in capitals over each section, and the rest in the
/// colour long text is read in. No colour besides: a legal notice signals
/// nothing (ADR-0009).
class LegalDocumentView extends StatelessWidget {
  const LegalDocumentView({
    super.key,
    required this.document,
    this.heading,
    this.note,
    this.padding = const EdgeInsets.fromLTRB(
      AppSpacing.screen,
      0,
      AppSpacing.screen,
      AppSpacing.xxl,
    ),
    this.controller,
  });

  final LegalDocument document;

  /// What the page is headed, where that is not the document's own title.
  final String? heading;

  /// Why it is being shown, under the heading.
  final String? note;

  final EdgeInsetsGeometry padding;

  /// Lets a caller observe scrolling — a gate that wants the reader to reach
  /// the bottom before a button enables, if one is ever added.
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    final body = LiftType.text(16, color: AppColors.textBody, height: 1.5);

    return ListView(
      controller: controller,
      padding: padding,
      children: <Widget>[
        Semantics(
          header: true,
          child: Text(
            heading ?? document.title,
            style: LiftType.text(
              30,
              weight: LiftType.heavy,
              spacing: -0.8,
              height: 1.05,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        if (note case final String note) ...<Widget>[
          Text(
            note,
            style: LiftType.text(15, color: AppColors.textLabel, height: 1.4),
          ),
          const SizedBox(height: AppSpacing.lg),
        ],
        if (document.lead != null) ...<Widget>[
          Text(
            document.lead!,
            style: LiftType.text(17, weight: LiftType.semi, height: 1.45),
          ),
          const SizedBox(height: AppSpacing.xl),
        ],
        for (final section in document.sections) ...<Widget>[
          if (section.heading != null) ...<Widget>[
            CapLabel(section.heading!),
            const SizedBox(height: AppSpacing.sm),
          ],
          for (final paragraph in section.paragraphs) ...<Widget>[
            Text(paragraph, style: body),
            const SizedBox(height: AppSpacing.md),
          ],
          for (final bullet in section.bullets) _Bullet(text: bullet),
          const SizedBox(height: AppSpacing.lg),
        ],
        if (document.footnote != null) ...<Widget>[
          const Divider(color: AppColors.hairline, height: AppSpacing.xxl),
          Text(
            document.footnote!,
            style: LiftType.text(14, color: AppColors.textLabel, height: 1.5),
          ),
        ],
      ],
    );
  }
}

class _Bullet extends StatelessWidget {
  const _Bullet({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            margin: const EdgeInsets.only(
              top: AppSpacing.sm + 2,
              right: AppSpacing.md,
            ),
            width: AppSpacing.xs,
            height: AppSpacing.xs,
            decoration: const BoxDecoration(
              color: AppColors.textLabel,
              shape: BoxShape.circle,
            ),
          ),
          Expanded(
            child: Text(
              text,
              style: LiftType.text(16, color: AppColors.textBody, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }
}
