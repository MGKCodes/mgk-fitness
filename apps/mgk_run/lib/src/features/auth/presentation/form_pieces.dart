/// What the arrival, the paywall and the account are built from that `mgk_ui`
/// has no direction F form of yet. Each says which older widget it stands in
/// for, so the shared one can replace it.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mgk_ui/mgk_ui.dart';

/// A full pill with a mark before its words: `Continue with Apple`,
/// `Delete account`.
///
/// `PillButton` with a mark. Stands in for `ProviderSignInButton`, whose
/// corners and height are fixed, for `AppOutlinedButton` with an icon, and for
/// `DestructiveButton`.
class MarkPill extends StatelessWidget {
  const MarkPill({
    super.key,
    required this.label,
    required this.mark,
    required this.onPressed,
    this.fill = AppColors.elevated,
    this.ink = AppColors.textPrimary,
    this.busy = false,
  });

  /// Apple's white style, and Google's neutral one. Both marks belong to their
  /// owners, who say how they are drawn: Apple's in black on white for a dark
  /// screen, Google's in its own colours on `#F2F2F2`.
  factory MarkPill.provider(
    SignInProvider provider, {
    Key? key,
    required VoidCallback? onPressed,
    bool busy = false,
  }) => switch (provider) {
    SignInProvider.apple => MarkPill(
      key: key,
      label: 'Continue with Apple',
      mark: const AppleLogo(size: 18),
      fill: Colors.white,
      ink: Colors.black,
      busy: busy,
      onPressed: onPressed,
    ),
    SignInProvider.google => MarkPill(
      key: key,
      label: 'Continue with Google',
      mark: const GoogleLogo(size: 18),
      fill: const Color(0xFFF2F2F2),
      ink: const Color(0xFF1F1F1F),
      busy: busy,
      onPressed: onPressed,
    ),
  };

  /// Something that cannot be undone, offered and not encouraged.
  ///
  /// The red is on the mark. Red words on these greys come to 4 to 1 at best,
  /// under the 4.5 that text needs.
  factory MarkPill.destructive({
    Key? key,
    required String label,
    required VoidCallback? onPressed,
    bool busy = false,
  }) => MarkPill(
    key: key,
    label: label,
    mark: const Icon(Icons.delete_outline, size: 20, color: AppColors.danger),
    fill: AppColors.surface,
    busy: busy,
    onPressed: onPressed,
  );

  final String label;

  /// 20 square at most.
  final Widget mark;

  /// Null draws it disabled.
  final VoidCallback? onPressed;

  final Color fill;
  final Color ink;

  /// Swaps the mark for a spinner and ignores presses. The words stay: with
  /// three ways in on one screen, they say which one is running.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final bool enabled = !busy && onPressed != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      value: busy ? 'Working' : null,
      liveRegion: busy,
      onTap: enabled ? onPressed : null,
      excludeSemantics: true,
      child: PressScale(
        enabled: enabled,
        onTap: onPressed,
        focusRadius: AppRadius.pillAll,
        child: Opacity(
          opacity: enabled || busy ? 1 : AppOpacity.disabled,
          child: Container(
            constraints: BoxConstraints(
              minHeight: PillButtonSize.standard.height,
            ),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xl,
              vertical: AppSpacing.sm,
            ),
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                SizedBox.square(
                  dimension: 20,
                  child: Center(
                    child: busy
                        ? SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: ink,
                            ),
                          )
                        : mark,
                  ),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: AppType.text(
                      17,
                      weight: FontWeight.w600,
                      color: ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Words that do something, with no fill: `Not now`, `Forgot your password?`.
///
/// Stands in for `AppTextButton`, which takes the theme's greys and shows
/// nothing while it works.
class QuietButton extends StatelessWidget {
  const QuietButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.padding = const EdgeInsets.symmetric(horizontal: AppSpacing.md),
  });

  final String label;
  final VoidCallback? onPressed;

  /// Puts a spinner before the words and ignores presses.
  final bool busy;

  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => PressScale(
    enabled: !busy && onPressed != null,
    scale: 0.98,
    child: TextButton(
      onPressed: busy ? null : onPressed,
      style: TextButton.styleFrom(
        foregroundColor: AppColors.textPrimary,
        // Still a grey that can be read: `Send a new code in 0:31` is one of
        // these, and it is there to be read.
        disabledForegroundColor: AppColors.textLabel,
        textStyle: AppType.text(15, weight: FontWeight.w600),
        padding: padding,
        minimumSize: const Size(44, 44),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: busy
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const SizedBox.square(
                  dimension: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.textLabel,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Flexible(child: Text(label)),
              ],
            )
          : Text(label, textAlign: TextAlign.center),
    ),
  );
}

/// The look of a pill you type in, the message composer's at a form's height.
/// Every border is named, or the theme's own would show through.
InputDecoration pillDecoration({String? hint, double trailing = 0}) {
  OutlineInputBorder border(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(PillField.height / 2),
    borderSide: BorderSide(color: color),
    gapPadding: 0,
  );
  return InputDecoration(
    hintText: hint,
    hintStyle: AppType.text(16, color: AppColors.textLabel, line: 22),
    hintMaxLines: 1,
    counterText: '',
    isDense: true,
    filled: true,
    fillColor: AppColors.fieldVeil,
    constraints: const BoxConstraints(minHeight: PillField.height),
    contentPadding: EdgeInsets.fromLTRB(
      AppSpacing.xl,
      (PillField.height - 22) / 2,
      AppSpacing.xl + trailing,
      (PillField.height - 22) / 2,
    ),
    border: border(AppColors.textTertiary),
    enabledBorder: border(AppColors.textTertiary),
    disabledBorder: border(AppColors.elevated),
    focusedBorder: border(AppColors.textPrimary),
  );
}

/// A field on a line of its own, with its name above it.
///
/// Stands in for a `TextField` in the theme's decoration.
class PillField extends StatelessWidget {
  const PillField({
    super.key,
    this.fieldKey,
    required this.controller,
    this.label,
    this.hint,
    this.semanticsLabel,
    this.autofocus = true,
    this.capitals = TextCapitalization.none,
    this.enabled = true,
    this.obscure = false,
    this.suggestions = true,
    this.keyboardType,
    this.action = TextInputAction.go,
    this.autofill,
    this.formatters,
    this.maxLength,
    this.textAlign = TextAlign.start,
    this.style,
    this.trailing,
    this.onChanged,
    required this.onSubmitted,
  });

  /// On the `TextField` itself, for a test or a board to find it by.
  final Key? fieldKey;
  final TextEditingController controller;

  /// Over the field, and what a screen reader calls it.
  final String? label;

  /// In the field while it is empty.
  final String? hint;

  /// Whether the keyboard comes up with the page, for a page that is this
  /// question and nothing else.
  final bool autofocus;

  final TextCapitalization capitals;

  /// What a screen reader calls a field with no [label] over it.
  final String? semanticsLabel;

  final bool enabled;
  final bool obscure;

  /// Whether the keyboard offers words, which a word that has to be typed out
  /// must not be given.
  final bool suggestions;

  final TextInputType? keyboardType;
  final TextInputAction action;
  final String? autofill;
  final List<TextInputFormatter>? formatters;
  final int? maxLength;
  final TextAlign textAlign;
  final TextStyle? style;

  /// A control inside the end of the pill, 48 square.
  final Widget? trailing;

  final ValueChanged<String>? onChanged;
  final VoidCallback onSubmitted;

  static const double height = 56;
  static const double _line = 22;

  static double _drawnHeight(BuildContext context) =>
      height - _line + MediaQuery.textScalerOf(context).scale(17) / 17 * _line;

  @override
  Widget build(BuildContext context) => Stack(
    children: <Widget>[
      // The name and the field are one thing to a screen reader. The control
      // at the end is another, so it stands outside.
      MergeSemantics(
        child: Semantics(
          label: semanticsLabel,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (label case final String label) ...<Widget>[
                Text(
                  label,
                  style: AppType.text(16, weight: FontWeight.w500, line: 22),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
              TextField(
                key: fieldKey,
                controller: controller,
                enabled: enabled,
                autofocus: autofocus,
                textCapitalization: capitals,
                obscureText: obscure,
                autocorrect: false,
                enableSuggestions: suggestions,
                keyboardType: keyboardType,
                textInputAction: action,
                autofillHints: autofill == null ? null : <String>[autofill!],
                inputFormatters: formatters,
                maxLength: maxLength,
                textAlign: textAlign,
                cursorColor: AppColors.textPrimary,
                // Brought clear of the keyboard with its button under it, not
                // on its own.
                scrollPadding: const EdgeInsets.fromLTRB(20, 20, 20, 100),
                style:
                    style ??
                    AppType.text(
                      17,
                      line: 22,
                      color: enabled
                          ? AppColors.textPrimary
                          : AppColors.textLabel,
                    ),
                decoration: pillDecoration(
                  hint: hint,
                  trailing: trailing == null ? 0 : 36,
                ),
                onChanged: onChanged,
                onSubmitted: (_) => onSubmitted(),
              ),
            ],
          ),
        ),
      ),
      if (trailing case final Widget trailing)
        Positioned(
          right: 6,
          bottom: 0,
          child: SizedBox(
            width: height,
            // As tall as the field, which grows with the text in it.
            height: _drawnHeight(context),
            child: Center(child: trailing),
          ),
        ),
    ],
  );
}

/// Something wrong, in words that can be read. The red is on the mark, for the
/// reason [MarkPill.destructive] gives.
class ProblemLine extends StatefulWidget {
  const ProblemLine(this.message, {super.key, this.news = true});

  final String message;

  /// Whether it has just happened, so it is scrolled to and said aloud. False
  /// for something that was already so when the page opened.
  final bool news;

  @override
  State<ProblemLine> createState() => _ProblemLineState();
}

class _ProblemLineState extends State<ProblemLine> {
  @override
  void initState() {
    super.initState();
    if (widget.news) _show();
  }

  @override
  void didUpdateWidget(ProblemLine old) {
    super.didUpdateWidget(old);
    if (widget.news && old.message != widget.message) _show();
  }

  /// Brings the whole of it above the keyboard, which is up when a password is
  /// refused and covers what comes after the button.
  void _show() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted || Scrollable.maybeOf(context) == null) return;
    unawaited(
      Scrollable.ensureVisible(
        context,
        duration: AppMotion.base,
        curve: AppMotion.entrance,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      ),
    );
  });

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: widget.news,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const Padding(
          padding: EdgeInsets.only(top: 1),
          child: Icon(Icons.error_outline, size: 20, color: AppColors.danger),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(widget.message, style: AppType.text(15, line: 22)),
        ),
      ],
    ),
  );
}

/// The next thing to do, or what has just happened. Nothing is wrong. Said
/// aloud as it appears, as [ProblemLine] is.
class NoticeLine extends StatelessWidget {
  const NoticeLine(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Text(
      message,
      style: AppType.text(15, color: AppColors.textBody, line: 22),
    ),
  );
}

/// The small print of a screen.
TextStyle get smallPrint =>
    AppType.text(13, color: AppColors.textLabel, line: 19);

/// The title of a statement, as the Coach tab's door sets its own.
TextStyle get statementTitle =>
    AppType.text(26, weight: FontWeight.w600, tracking: -0.5, line: 32);
