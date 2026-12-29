import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../../../design/design.dart';
import '../../tracking/presentation/today_opening.dart';

/// The parts of a conversation with the coach, in Lift's look (decision 0012):
/// the turns, the tags to press, the wheel, and the field to write in.
///
/// `mgk_ui` has the suite's own, which Run draws with. These are Lift's.

/// One thing said, by either side.
///
/// The lifter's words are a white block on the right, the corner by its foot
/// tucked in. The coach's are plain text on the ground, the full width of it:
/// they are what the screen is for, and the longer of the two.
class ConversationTurn extends StatelessWidget {
  const ConversationTurn({
    super.key,
    required this.text,
    required this.fromCoach,
  });

  final String text;
  final bool fromCoach;

  /// The share of the screen the lifter's block may take.
  static const double _share = 0.75;

  static const Radius _corner = Radius.circular(14);
  static const Radius _tucked = Radius.circular(4);

  @override
  Widget build(BuildContext context) {
    // Selectable on both sides: an answer is something people copy out.
    if (fromCoach) {
      return Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.xl),
        child: SelectableText(text, style: LiftType.text(17, height: 1.4)),
      );
    }
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * _share,
        ),
        margin: const EdgeInsets.only(bottom: AppSpacing.lg),
        padding: const EdgeInsets.fromLTRB(14, 11, 14, 12),
        decoration: const BoxDecoration(
          color: AppColors.textPrimary,
          borderRadius: BorderRadius.only(
            topLeft: _corner,
            topRight: _corner,
            bottomLeft: _corner,
            bottomRight: _tucked,
          ),
        ),
        child: SelectableText(
          text,
          style: LiftType.text(
            16,
            weight: LiftType.medium,
            color: AppColors.onPrimary,
            height: 1.35,
          ),
        ),
      ),
    );
  }
}

/// Things to say, each a tag to press, one to a row in the order they came.
///
/// The order is the coach's, likeliest first. Tags that wrapped side by side
/// would be put in the order they fit.
class ConversationTags extends StatelessWidget {
  const ConversationTags({
    super.key,
    required this.options,
    required this.onSelected,
  });

  final List<String> options;

  /// Given the exact words on the tag. The caller sends those.
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      for (final (i, option) in options.indexed) ...<Widget>[
        if (i > 0) const SizedBox(height: AppSpacing.sm),
        _Tag(text: option, onTap: () => onSelected(option)),
      ],
    ],
  );
}

class _Tag extends StatelessWidget {
  const _Tag({required this.text, required this.onTap});

  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: text,
    onTap: onTap,
    excludeSemantics: true,
    child: PressScale(
      onTap: onTap,
      focusRadius: CoachFrame.radius,
      child: Container(
        constraints: const BoxConstraints(minHeight: 46),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          border: Border.all(color: AppColors.choiceEdge),
          borderRadius: CoachFrame.radius,
        ),
        child: Text(
          text,
          style: LiftType.text(15, weight: LiftType.medium, height: 1.35),
        ),
      ),
    ),
  );
}

/// The coach is answering: its orb, and the word beside it.
class ConversationWait extends StatelessWidget {
  const ConversationWait({super.key, this.words = 'Thinking…'});

  /// What the coach is doing, where there is more to say than that.
  final String words;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        children: <Widget>[
          const CoachOrb(),
          const SizedBox(width: AppSpacing.md),
          Flexible(
            child: Text(
              words,
              style: LiftType.text(15, color: AppColors.textLabel, height: 1.4),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Why the last question got no answer, under the question.
class ConversationFailure extends StatelessWidget {
  const ConversationFailure({super.key, required this.message, this.onRetry});

  final String message;

  /// Sends the same question again. Null where that would change nothing, and
  /// where another way to ask again is already on screen.
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final retry = onRetry;
    if (retry == null) return _said();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _said(),
        // Under the words rather than the icon: the icon and the gap after
        // it, less the action's own padding.
        Padding(
          padding: const EdgeInsets.only(left: 20),
          child: QuietAction(label: 'Try again', onPressed: retry),
        ),
      ],
    );
  }

  Widget _said() => Semantics(
    liveRegion: true,
    child: Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(
              Icons.error_outline,
              size: 20,
              color: AppColors.textLabel,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              message,
              style: LiftType.text(
                15,
                weight: LiftType.medium,
                color: AppColors.textBody,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Nothing said yet: what the coach can see, and questions to start on.
///
/// Low on the screen, by the field, and scrolling when the keyboard or large
/// text leaves less room than it needs.
class ConversationOpening extends StatelessWidget {
  const ConversationOpening({
    super.key,
    required this.lead,
    required this.detail,
    required this.questions,
    required this.onQuestion,
    required this.footnote,
    required this.padding,
  });

  final String lead;
  final String detail;
  final List<String> questions;
  final ValueChanged<String> onQuestion;

  /// What somebody should know before the first message.
  final String footnote;

  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => SingleChildScrollView(
      padding: padding,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          // Never below zero: a first layout can report no height.
          minHeight: (box.maxHeight - padding.vertical).clamp(
            0.0,
            double.infinity,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Semantics(
              header: true,
              child: Text(
                lead,
                style: LiftType.text(
                  30,
                  weight: LiftType.heavy,
                  spacing: -0.8,
                  height: 1.05,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              detail,
              style: LiftType.text(17, color: AppColors.textBody, height: 1.4),
            ),
            const SizedBox(height: AppSpacing.xl),
            ConversationTags(options: questions, onSelected: onQuestion),
            const SizedBox(height: AppSpacing.xl),
            Text(
              footnote,
              style: LiftType.text(14, color: AppColors.textLabel, height: 1.4),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Where you write to the coach, and the square button that sends it.
///
/// Grows to [maxLines] and then scrolls.
class ConversationField extends StatelessWidget {
  const ConversationField({
    super.key,
    required this.controller,
    required this.enabled,
    required this.onSend,
    this.hint = 'Ask your coach',
    this.sendLabel = 'Send',
    this.maxLines = 4,
  });

  final TextEditingController controller;
  final String hint;

  /// What the button says to a screen reader, and when it is held.
  final String sendLabel;

  /// Fewer where a keyboard and large text leave little room above it.
  final int maxLines;

  /// Off while an answer is on its way: one question at a time.
  final bool enabled;

  final VoidCallback onSend;

  /// The field on one line, and the button.
  static const double _height = 52;
  static const BorderRadius _radius = BorderRadius.all(Radius.circular(14));

  static OutlineInputBorder _border(Color color) => OutlineInputBorder(
    borderRadius: _radius,
    borderSide: BorderSide(color: color),
    gapPadding: 0,
  );

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.screen,
      AppSpacing.sm,
      AppSpacing.screen,
      AppSpacing.md,
    ),
    child: Opacity(
      opacity: enabled ? 1 : AppOpacity.disabled,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          Expanded(
            child: TextField(
              controller: controller,
              enabled: enabled,
              minLines: 1,
              maxLines: maxLines,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => onSend(),
              cursorColor: AppColors.textPrimary,
              style: LiftType.text(16, height: 1.25),
              // Every border is named, or the theme's own would show.
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: LiftType.text(
                  16,
                  color: AppColors.textLabel,
                  height: 1.25,
                ),
                // Large text on a narrow phone needs the second line.
                hintMaxLines: 2,
                isDense: true,
                filled: false,
                constraints: const BoxConstraints(minHeight: _height),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: (_height - 20) / 2,
                ),
                border: _border(AppColors.choiceEdge),
                enabledBorder: _border(AppColors.choiceEdge),
                disabledBorder: _border(AppColors.choiceEdge),
                focusedBorder: _border(AppColors.textPrimary),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Tooltip(
            message: sendLabel,
            excludeFromSemantics: true,
            child: Semantics(
              button: true,
              enabled: enabled,
              label: sendLabel,
              onTap: enabled ? onSend : null,
              excludeSemantics: true,
              child: PressScale(
                enabled: enabled,
                onTap: onSend,
                focusRadius: _radius,
                child: Container(
                  width: _height,
                  height: _height,
                  decoration: const BoxDecoration(
                    color: AppColors.textPrimary,
                    borderRadius: _radius,
                  ),
                  child: const Icon(
                    Icons.arrow_upward,
                    size: 22,
                    color: AppColors.onPrimary,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// A number the coach asked for, chosen by spinning a drum, with the two ways
/// out under it: this one, or none.
class ConversationWheel extends StatefulWidget {
  const ConversationWheel({
    super.key,
    required this.label,
    required this.min,
    required this.max,
    required this.initial,
    required this.format,
    required this.onChanged,
    required this.onConfirm,
    required this.onSkip,
  });

  final String label;
  final int min;
  final int max;
  final int initial;

  /// How a row reads, with its unit.
  final String Function(int) format;

  final ValueChanged<int> onChanged;
  final VoidCallback onConfirm;

  /// Every one of these may be declined: they are facts about a body, and a
  /// plan can be built without them.
  final VoidCallback onSkip;

  @override
  State<ConversationWheel> createState() => _ConversationWheelState();
}

class _ConversationWheelState extends State<ConversationWheel> {
  static const double _row = 44;

  late final FixedExtentScrollController _drum = FixedExtentScrollController(
    initialItem: widget.initial - widget.min,
  );

  late int _value = widget.initial;

  @override
  void dispose() {
    _drum.dispose();
    super.dispose();
  }

  void _choose(int index) {
    setState(() => _value = widget.min + index);
    // The picker ticks by itself on iOS, and nowhere else.
    if (defaultTargetPlatform != TargetPlatform.iOS) {
      unawaited(HapticFeedback.selectionClick());
    }
    widget.onChanged(_value);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      CapLabel(widget.label),
      const SizedBox(height: AppSpacing.sm),
      Container(
        height: _row * 5,
        decoration: BoxDecoration(
          border: Border.all(color: AppColors.choiceEdge),
          borderRadius: CoachFrame.radius,
        ),
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            // The chosen row, ringed as the set in hand is.
            Container(
              height: _row,
              margin: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              decoration: BoxDecoration(
                border: Border.all(color: AppColors.textPrimary, width: 2),
                borderRadius: const BorderRadius.all(Radius.circular(8)),
              ),
            ),
            // The rows are a fixed height, so the figures stop growing at it.
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: CupertinoPicker.builder(
                scrollController: _drum,
                itemExtent: _row,
                squeeze: 1,
                // Flatter than the default, so the rows either side can be read.
                diameterRatio: 2,
                backgroundColor: Colors.transparent,
                selectionOverlay: const SizedBox.shrink(),
                onSelectedItemChanged: _choose,
                childCount: widget.max - widget.min + 1,
                itemBuilder: (context, i) {
                  final v = widget.min + i;
                  return Center(
                    child: Text(
                      widget.format(v),
                      style: v == _value
                          ? LiftType.text(
                              24,
                              weight: LiftType.heavy,
                              height: 1.1,
                            )
                          : LiftType.text(
                              19,
                              weight: LiftType.medium,
                              color: AppColors.textLabel,
                              height: 1.1,
                            ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      SlabButton(
        label: 'That is me',
        compact: true,
        onPressed: widget.onConfirm,
      ),
      const SizedBox(height: AppSpacing.xs),
      QuietAction(label: 'Prefer not to say', onPressed: widget.onSkip),
    ],
  );
}
