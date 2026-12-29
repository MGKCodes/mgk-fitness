import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../../../design/design.dart';
import '../domain/session.dart';

/// Which of a set's two numbers a field edits.
enum SetField { weight, reps }

/// Reps, as the field holds them. Empty is zero — "not entered".
int repsFromText(String text) => int.tryParse(text.trim()) ?? 0;

/// Kilograms, from what the field holds in [unit].
///
/// The field cannot hold more than the limit **in its own unit**, but 2,204.6 lb
/// converts to a hair over 1,000 kg in floating point; that hair is rounding,
/// not a heavier bar, so it is settled back onto the limit here rather than
/// refused downstream.
double weightFromText(String text, MassUnit unit) {
  final typed = double.tryParse(text.trim().replaceAll(',', '.')) ?? 0;
  final kg = Mass.inUnit(typed, unit).kilograms;
  return kg > SessionLimits.maxWeightKg && kg < SessionLimits.maxWeightKg + 0.01
      ? SessionLimits.maxWeightKg
      : kg;
}

/// One of the two numbers of the set in hand, as the heavy figure of its dial,
/// typed into by pressing it.
///
/// ## Saving is leaving
///
/// The value goes to storage when the field **loses focus** (a tap elsewhere,
/// the keyboard bar, *Log set*, the app going to the background) and not on
/// every keystroke. Typing `102.5` used to be five writes; it is now one.
///
/// ## One field, whichever set is in hand
///
/// The same field stays on the screen as the lifter goes from set to set, so
/// the keyboard stays up between them. [setId] is what tells it that the
/// number under it is now another set's: anything typed and not yet handed
/// over goes to the set it was typed for.
///
/// ## What it refuses
///
/// Reps take digits only, up to [SessionLimits.maxReps]. Weight takes one
/// decimal separator (a comma is read as a point), two decimal places, and
/// up to [SessionLimits.maxWeightKg] in the lifter's unit. A refused keystroke
/// leaves the field as it was and tells [onRejected] why; nothing is clamped.
class SetNumberField extends StatefulWidget {
  const SetNumberField({
    super.key,
    required this.setId,
    required this.value,
    required this.field,
    required this.massUnit,
    required this.onCommit,
    this.size = 54,
    this.unit,
    this.focusNode,
    this.onRejected,
  });

  /// The set the number belongs to.
  final String setId;

  /// What storage holds, formatted. The field shows it whenever it is not
  /// being typed into.
  final String value;

  final SetField field;
  final MassUnit massUnit;

  /// The text, on the way out of the field, only when it changed.
  final ValueChanged<String> onCommit;

  /// How tall the figure is set. Longer numbers are set smaller to fit.
  final double size;

  /// Written small after the figure: `kg`.
  final String? unit;

  /// Owned by the screen when it needs to move focus between fields.
  final FocusNode? focusNode;

  final ValueChanged<String>? onRejected;

  @override
  State<SetNumberField> createState() => _SetNumberFieldState();
}

class _SetNumberFieldState extends State<SetNumberField> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.value,
  );
  FocusNode? _own;

  FocusNode get _focus => widget.focusNode ?? (_own ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocusChange);
  }

  @override
  void didUpdateWidget(SetNumberField old) {
    super.didUpdateWidget(old);
    final oldNode = old.focusNode ?? _own;
    if (oldNode != _focus) {
      oldNode?.removeListener(_onFocusChange);
      _focus.addListener(_onFocusChange);
    }
    if (old.setId != widget.setId) {
      if (_focus.hasFocus) _handOver(old);
      if (_controller.text != widget.value) _controller.text = widget.value;
      if (_focus.hasFocus) _selectAll();
      return;
    }
    // Only when the value changed underneath us and the field is not being
    // typed into, or the text would jump mid-entry.
    if (!_focus.hasFocus && widget.value != _controller.text) {
      _controller.text = widget.value;
    }
  }

  void _selectAll() => _controller.selection = TextSelection(
    baseOffset: 0,
    extentOffset: _controller.text.length,
  );

  void _onFocusChange() {
    if (!mounted) return;
    if (_focus.hasFocus) {
      // Selected on arrival, so the common edit, a new number, is typing over
      // the old one rather than deleting it first.
      _selectAll();
    } else {
      _handOver(widget);
    }
    // The pointer gate follows focus.
    setState(() {});
  }

  /// Hands the text over if it changed, to the set [to] was drawn for.
  ///
  /// Straight away when the framework is between frames, which is almost
  /// always; deferred by a microtask when it happens *during* a frame (a
  /// focused field being unmounted, or given another set), because the
  /// screen's response is a `setState`, and the tree is locked mid-frame.
  void _handOver(SetNumberField to) {
    final text = _controller.text;
    if (text == to.value) return;
    final commit = to.onCommit;
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.idle ||
        phase == SchedulerPhase.postFrameCallbacks) {
      commit(text);
    } else {
      scheduleMicrotask(() => commit(text));
    }
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocusChange);
    // Taken off the screen while being typed into: the number still counts.
    if (_focus.hasFocus) _handOver(widget);
    _own?.dispose();
    _controller.dispose();
    super.dispose();
  }

  static double _wide(String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  static final TextStyle _small = LiftType.text(
    15,
    weight: LiftType.bold,
    color: AppColors.textLabel,
  );

  /// [text] at the size it fits [room] at, and how wide it is drawn.
  (TextStyle, double) _fit(String text, double room) {
    // The room the caret needs after the last figure.
    const caret = 6.0;
    var style = _style(widget.size);
    var width = _wide(text, style) + caret;
    if (width > room && room > caret) {
      style = _style(widget.size * (room - caret) / (width - caret));
      width = room;
    }
    return (style, width);
  }

  static TextStyle _style(double size) => LiftType.hero(
    size < LiftType.floor ? LiftType.floor : size,
  ).copyWith(height: 1);

  @override
  Widget build(BuildContext context) {
    final focused = _focus.hasFocus;
    final reps = widget.field == SetField.reps;
    final unit = widget.unit;
    final said = reps ? 'Reps' : 'Weight in ${widget.massUnit.suffix}';
    return MergeSemantics(
      child: Semantics(
        label: said,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: focused ? null : _focus.requestFocus,
          child: IgnorePointer(
            ignoring: !focused,
            // The figure is as tall as it is because it is read from the
            // floor. It is not made taller still by the phone's text size:
            // there are two of them across the narrowest phone.
            child: MediaQuery.withNoTextScaling(
              child: SizedBox(
                height: widget.size * 1.04,
                child: LayoutBuilder(
                  builder: (context, box) => ListenableBuilder(
                    listenable: _controller,
                    builder: (context, _) {
                      final text = _controller.text;
                      final (style, width) = _fit(
                        text.isEmpty ? '–' : text,
                        box.maxWidth -
                            (unit == null ? 0 : _wide(unit, _small) + 1),
                      );
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: <Widget>[
                          SizedBox(
                            width: width,
                            child: _input(style, reps: reps),
                          ),
                          if (unit != null)
                            ExcludeSemantics(
                              child: Text(unit, maxLines: 1, style: _small),
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _input(TextStyle style, {required bool reps}) => TextField(
    controller: _controller,
    focusNode: _focus,
    keyboardType: reps
        ? TextInputType.number
        : const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: <TextInputFormatter>[
      if (reps)
        RepsInputFormatter(onRejected: widget.onRejected)
      else
        WeightInputFormatter(widget.massUnit, onRejected: widget.onRejected),
    ],
    // Tapping anywhere else puts the field, and so the keyboard, away.
    // Flutter does not do this on a phone by default, and the iOS number pad
    // has no key to do it either, so without this the only way to close the
    // keyboard was to leave the screen.
    onTapOutside: (_) => _focus.unfocus(),
    style: style,
    decoration: InputDecoration(
      isCollapsed: true,
      filled: false,
      hintText: '–',
      hintStyle: style.copyWith(color: AppColors.textTertiary),
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
    ),
  );
}

/// Digits only, three at most, and never past [SessionLimits.maxReps].
///
/// The field used to allow `.` — a decimal keyboard, and a formatter letting
/// digits and points through — so `8.5` was typeable and saved as 0 reps.
class RepsInputFormatter extends TextInputFormatter {
  const RepsInputFormatter({this.onRejected});

  final ValueChanged<String>? onRejected;

  static final RegExp _digits = RegExp(r'^\d{0,3}$');

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text;
    if (!_digits.hasMatch(text)) return oldValue;
    if (text.isNotEmpty && int.parse(text) > SessionLimits.maxReps) {
      onRejected?.call('Reps stop at ${SessionLimits.maxReps}.');
      return oldValue;
    }
    return newValue;
  }
}

/// One decimal separator, two places, and never past the weight limit in the
/// lifter's own unit.
///
/// **A comma is a decimal point.** A European keyboard types `102,5`; the old
/// filter let digits and points through and silently dropped the comma, which
/// saved 1,025 kg. And a second point (`10..5`) used to parse as nothing and
/// save 0 kg. Both are now either read correctly or refused.
class WeightInputFormatter extends TextInputFormatter {
  WeightInputFormatter(this.unit, {this.onRejected});

  final MassUnit unit;
  final ValueChanged<String>? onRejected;

  static final RegExp _shape = RegExp(r'^\d{0,4}(\.\d{0,2})?$');

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    // Same length either way, so the caret stays where the lifter put it.
    final text = newValue.text.replaceAll(',', '.');
    if (!_shape.hasMatch(text)) return oldValue;
    final value = double.tryParse(text) ?? 0;
    final max = Mass.kilograms(SessionLimits.maxWeightKg).inDisplayUnit(unit);
    if (value > max + 1e-9) {
      onRejected?.call(
        'Weights stop at ${Mass.kilograms(SessionLimits.maxWeightKg).label(unit)}.',
      );
      return oldValue;
    }
    return newValue.copyWith(text: text);
  }
}
