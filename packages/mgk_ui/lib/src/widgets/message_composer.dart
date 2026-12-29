import 'package:flutter/material.dart';

import '../motion/press_scale.dart';
import '../theme/app_colors.dart';
import '../theme/app_radius.dart';
import '../theme/app_type.dart';

/// Where you write to the coach, and the round button that sends it.
///
/// The field grows to four lines and then scrolls. What an empty message does
/// is the caller's decision, as it is with each app's current composer. Needs
/// a `Material` above it, which any `Scaffold` provides.
class MessageComposer extends StatelessWidget {
  const MessageComposer({
    super.key,
    required this.controller,
    required this.onSend,
    this.hintText = 'Ask your coach',
    this.enabled = true,
    this.needsText = false,
    this.focusNode,
  });

  final TextEditingController controller;
  final VoidCallback onSend;
  final String hintText;

  /// Off while an answer is on its way.
  final bool enabled;

  /// Whether the button looks off while the field is empty, for a caller that
  /// sends nothing then. How it looks and reads only: a press still reaches
  /// [onSend], as the keyboard's send does.
  final bool needsText;
  final FocusNode? focusNode;

  /// The field on one line, and the button.
  static const double height = 52;

  static const double _line = 20;
  static const double _sidePadding = 19;

  /// With one [_line], this makes the field [height].
  static const double _verticalPadding = (height - _line) / 2;
  static const double _gap = 10;

  static OutlineInputBorder _border(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(height / 2),
    borderSide: BorderSide(color: color),
    // Room for a floating label, which this field never has.
    gapPadding: 0,
  );

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : AppOpacity.disabled,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              enabled: enabled,
              minLines: 1,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => onSend(),
              cursorColor: AppColors.textPrimary,
              style: AppType.text(16, line: _line),
              // Every border is named, or the theme's own would show through.
              decoration: InputDecoration(
                hintText: hintText,
                hintStyle: AppType.text(
                  16,
                  color: AppColors.textLabel,
                  line: _line,
                ),
                hintMaxLines: 1,
                isDense: true,
                filled: true,
                fillColor: AppColors.fieldVeil,
                constraints: const BoxConstraints(minHeight: height),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: _sidePadding,
                  vertical: _verticalPadding,
                ),
                border: _border(AppColors.textTertiary),
                enabledBorder: _border(AppColors.textTertiary),
                disabledBorder: _border(AppColors.textTertiary),
                focusedBorder: _border(AppColors.textPrimary),
              ),
            ),
          ),
          const SizedBox(width: _gap),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (context, value, child) {
              final ready = !needsText || value.text.trim().isNotEmpty;
              return Semantics(
                button: true,
                enabled: enabled && ready,
                label: 'Send',
                onTap: enabled && ready ? onSend : null,
                excludeSemantics: true,
                // Not on top of the whole composer's own dimming.
                child: Opacity(
                  opacity: enabled && !ready ? AppOpacity.disabled : 1,
                  child: child,
                ),
              );
            },
            child: PressScale(
              enabled: enabled,
              onTap: onSend,
              focusRadius: AppRadius.pillAll,
              child: Container(
                width: height,
                height: height,
                decoration: const BoxDecoration(
                  color: AppColors.textPrimary,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.arrow_upward,
                  size: 22,
                  color: AppColors.onPrimary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
