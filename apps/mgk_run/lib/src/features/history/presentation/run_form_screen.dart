import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../../../core/date_sheet.dart';
import '../domain/run_writer.dart';
import '../domain/run_draft.dart';

/// Adding a run by hand, and correcting one that already exists.
///
/// One screen for both, because they are the same form over the same validator
/// and the only difference is whether there is already a row. Two screens would
/// be two places for the rules to drift apart.
///
/// It edits in the runner's own units and stores metric (CLAUDE.md rule 4). It
/// never touches a trace: for a recorded run this changes the summary and
/// leaves what the device saw exactly as it was — see
/// `AppDatabase.updateRunDetails`.
class RunFormScreen extends StatefulWidget {
  const RunFormScreen({
    super.key,
    required this.editor,
    this.runId,
    this.initial,
    this.unit = UnitSystem.metric,
    this.onSaved,
    this.now = DateTime.now,
  });

  final RunWriter editor;

  /// The run being corrected, or null to add a new one.
  final String? runId;

  /// What to open with. For an edit this is the stored run; for an add it is
  /// usually null, and the form starts at "now, outdoors".
  final RunDraft? initial;

  final UnitSystem unit;

  /// Called after a successful write, with the run's id.
  final void Function(String runId)? onSaved;

  final DateTime Function() now;

  /// What the route pops with when the run was deleted rather than saved.
  ///
  /// A save pops with the run's id. Not an id any run can have, so a caller
  /// holding a screen about this run knows to close it.
  static const String deleted = 'run-deleted';

  bool get isEdit => runId != null;

  @override
  State<RunFormScreen> createState() => _RunFormScreenState();
}

class _RunFormScreenState extends State<RunFormScreen> {
  late final TextEditingController _distance;
  late final TextEditingController _duration;
  late final TextEditingController _hr;
  late final TextEditingController _notes;

  late DateTime _startedAt;
  late String _type;
  int? _rpe;
  bool _saving = false;
  bool _deleting = false;
  String? _failure;

  /// The fields whose problems are shown.
  ///
  /// **A problem is shown once the runner has had a chance to cause it.** The
  /// form opened with "How far did you go?" and "How long did it take?" in red
  /// under two empty fields, before anything had been typed (board S6): an
  /// empty form reading as a wrong one. A field joins this set when it is typed
  /// in or left, and one that opens with a value in it (every field of an
  /// edit) starts here. The button still says what is missing either way.
  final Set<String> _touched = <String>{'started_at', 'type'};

  @override
  void initState() {
    super.initState();
    final d = widget.initial;
    // A new run defaults to now rather than to nothing: a runner adding a run
    // has almost always just done it, and a wrong date is easier to spot than
    // an empty one is to remember.
    _startedAt = d?.startedAt ?? widget.now();
    // Outdoors, because that is what a running app's runs mostly are. It
    // started on Treadmill, the kind this form was first written for, which
    // made every run added after a phone died or was left at home a
    // treadmill run unless somebody noticed (board S6). RunDraft keeps its own
    // default for the coach's log_run, which is a different guess.
    _type = d?.type ?? kTypeOutdoor;
    _rpe = d?.rpe;
    _distance = TextEditingController(
      text: d?.distanceMeters == null
          ? ''
          : _distanceText(d!.distanceMeters!, widget.unit),
    );
    _duration = TextEditingController(text: _hms(d?.duration));
    _hr = TextEditingController(text: d?.avgHr?.toString() ?? '');
    _notes = TextEditingController(text: d?.notes ?? '');
    for (final (field, c) in <(String, TextEditingController)>[
      ('distance', _distance),
      ('duration', _duration),
      ('avg_hr', _hr),
    ]) {
      if (c.text.isNotEmpty) _touched.add(field);
    }
    if (_rpe != null) _touched.add('rpe');
  }

  void _touch(String field) {
    if (_touched.contains(field)) return;
    setState(() => _touched.add(field));
  }

  @override
  void dispose() {
    for (final c in <TextEditingController>[
      _distance,
      _duration,
      _hr,
      _notes,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  /// The form as a draft — the single thing the validator reads, so what is
  /// checked and what is written can never be different objects.
  RunDraft get _draft => RunDraft(
    startedAt: _startedAt,
    duration: _parseHms(_duration.text),
    distanceMeters: _parseDistance(_distance.text, widget.unit),
    type: _type,
    avgHr: int.tryParse(_hr.text.trim()),
    rpe: _rpe,
    notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
  );

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _failure = null;
    });
    try {
      final id = widget.isEdit
          ? await _editExisting()
          : await widget.editor.add(_draft);
      if (!mounted) return;
      widget.onSaved?.call(id);
      Navigator.of(context).pop(id);
    } on RunDraftInvalid catch (e) {
      // Belt and braces: the button is disabled while invalid, so reaching
      // here means the two disagreed. Show it rather than swallow it.
      if (mounted) {
        setState(() => _failure = e.issues.first.message);
      }
    } catch (e) {
      if (mounted) setState(() => _failure = 'Could not save that run.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Deletes the run, once the runner has said so twice.
  ///
  /// **There was no way to remove a run at all.** A recording started by
  /// accident, a run saved twice, a watch import that doubled up: each stayed
  /// in the log and in every total drawn from it. The engine has existed since
  /// a discarded recording first needed it; nothing a runner could reach
  /// called it.
  ///
  /// On the edit screen rather than on the run itself, where the only other
  /// destructive thing a runner can do to a run already is. Asked twice
  /// because it cannot be taken back: the route goes with it.
  ///
  /// **In the bar, not at the foot of the form.** It was drawn first as a red
  /// line under Notes, and on a phone that put it below the fold: a runner
  /// who opened Edit to delete a run saw seven fields and a Save button. A
  /// failure is a toast for the same reason. The form's own failure line is
  /// under Notes too.
  Future<void> _confirmDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => const _DeleteQuestion(),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _deleting = true);
    String? failure;
    try {
      await widget.editor.delete(widget.runId!);
      if (!mounted) return;
      Navigator.of(context).pop(RunFormScreen.deleted);
      return;
    } on RunDeleteFailed {
      failure =
          "Couldn't delete that run. Check your connection and try again.";
    } catch (_) {
      failure = 'Could not delete that run.';
    }
    if (!mounted) return;
    setState(() => _deleting = false);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(failure)));
  }

  Future<String> _editExisting() async {
    final id = widget.runId!;
    await widget.editor.edit(id, _draft);
    return id;
  }

  Future<void> _pickWhen() async {
    final now = widget.now();
    final date = await pickDate(
      context,
      title: 'The day you ran',
      initial: _startedAt,
      first: now.subtract(const Duration(days: 365 * 5)),
      last: now,
      today: now,
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_startedAt),
    );
    if (!mounted) return;
    setState(() {
      _startedAt = DateTime(
        date.year,
        date.month,
        date.day,
        time?.hour ?? _startedAt.hour,
        time?.minute ?? _startedAt.minute,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final issues = _draft.issues(widget.now());
    final valid = issues.isEmpty;
    final unitLabel = widget.unit == UnitSystem.metric ? 'km' : 'mi';
    final bool keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;

    return Scaffold(
      backgroundColor: AppColors.ground,
      appBar: AppBar(
        backgroundColor: AppColors.ground,
        titleSpacing: 0,
        title: Text(
          widget.isEdit ? 'Edit run' : 'Add a run',
          style: AppType.text(18, weight: FontWeight.w600),
        ),
        actions: <Widget>[
          if (widget.isEdit)
            AppIconButton(
              icon: Icons.delete_outline,
              tooltip: 'Delete this run',
              onPressed: _saving || _deleting ? null : _confirmDelete,
            ),
          const SizedBox(width: AppSpacing.md),
        ],
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: <Widget>[
            Expanded(
              child: ScrollEdgeFade(
                color: AppColors.ground,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.screen,
                    AppSpacing.sm,
                    AppSpacing.screen,
                    AppSpacing.sm,
                  ),
                  children: <Widget>[
                    if (widget.isEdit)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.xl),
                        child: Text(
                          'Changing the numbers here does not change the '
                          'route. What was recorded stays as it was recorded.',
                          style: AppType.body,
                        ),
                      ),
                    _FieldRow(
                      label: 'When',
                      issue: _issue('started_at', issues),
                      field: _whenField(),
                    ),
                    _FieldRow(
                      label: 'Distance',
                      issue: _issue('distance', issues),
                      field: _numberField(_distance, 'distance', unitLabel),
                    ),
                    _FieldRow(
                      label: 'Time',
                      issue: _issue('duration', issues),
                      field: _timeField(),
                    ),
                    _FieldRow(
                      label: 'Kind',
                      issue: _issue('type', issues),
                      wide: true,
                      field: _typeField(),
                    ),
                    _FieldRow(
                      label: 'Effort',
                      optional: true,
                      issue: _issue('rpe', issues),
                      wide: true,
                      field: _rpeField(),
                    ),
                    _FieldRow(
                      label: 'Average heart rate',
                      optional: true,
                      issue: _issue('avg_hr', issues),
                      field: _numberField(_hr, 'avg_hr', 'bpm', decimal: false),
                    ),
                    _FieldRow(
                      label: 'Notes',
                      optional: true,
                      wide: true,
                      last: true,
                      field: TextField(
                        controller: _notes,
                        onChanged: (_) => setState(() {}),
                        minLines: 1,
                        maxLines: 3,
                        cursorColor: AppColors.textPrimary,
                        scrollPadding: _clear,
                        style: _entry,
                        decoration: _decoration(hint: 'How did it feel?'),
                      ),
                    ),
                    if (_failure case final String failure)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.md),
                        child: _Problem(failure),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.screen,
                AppSpacing.sm,
                AppSpacing.screen,
                keyboard ? AppSpacing.sm : screenFoot(context),
              ),
              child: PillButton(
                label: _saving
                    ? 'Saving…'
                    : (valid
                          ? (widget.isEdit ? 'Save changes' : 'Add run')
                          : 'Fill in the details above'),
                onPressed: valid && !_saving && !_deleting ? _save : null,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---- fields --------------------------------------------------------------

  /// What is wrong with [field], once the runner has had a chance to cause it.
  String? _issue(String field, List<RunIssue> issues) =>
      _touched.contains(field)
      ? issues.where((i) => i.field == field).firstOrNull?.message
      : null;

  static final TextStyle _entry = AppType.text(16, line: 20, tabular: true);

  /// Keeps the field being typed in out of the fade at the foot of the list.
  static const EdgeInsets _clear = EdgeInsets.fromLTRB(20, 20, 20, 48);

  static OutlineInputBorder _border(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(_FieldRow.height / 2),
    borderSide: BorderSide(color: color),
    gapPadding: 0,
  );

  /// The composer's field, at this form's height. Every border is named, or the
  /// theme's own would show through.
  static InputDecoration _decoration({String? hint, String? unit}) =>
      InputDecoration(
        hintText: hint,
        hintStyle: AppType.text(15, color: AppColors.textLabel, line: 20),
        hintMaxLines: 2,
        isDense: true,
        filled: true,
        fillColor: AppColors.fieldVeil,
        constraints: const BoxConstraints(minHeight: _FieldRow.height),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: (_FieldRow.height - 20) / 2,
        ),
        border: _border(AppColors.textTertiary),
        enabledBorder: _border(AppColors.textTertiary),
        focusedBorder: _border(AppColors.textPrimary),
        // The unit as a suffix *icon*, not suffix text: Material draws suffix
        // text only once a field is focused or filled, so an empty Distance
        // gave no sign whether it wanted km or miles until the runner had
        // already started typing.
        suffixIcon: unit == null
            ? null
            : Padding(
                padding: const EdgeInsets.only(right: AppSpacing.lg),
                child: Text(
                  unit,
                  style: AppType.text(16, color: AppColors.textLabel, line: 20),
                ),
              ),
        suffixIconConstraints: const BoxConstraints(),
      );

  Widget _whenField() => Semantics(
    button: true,
    child: PressScale(
      onTap: _pickWhen,
      focusRadius: BorderRadius.circular(_FieldRow.height / 2),
      child: Container(
        constraints: const BoxConstraints(minHeight: _FieldRow.height),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        decoration: BoxDecoration(
          color: AppColors.fieldVeil,
          border: Border.all(color: AppColors.textTertiary),
          borderRadius: BorderRadius.circular(_FieldRow.height / 2),
        ),
        child: Align(
          alignment: Alignment.centerRight,
          heightFactor: 1,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(_whenLabel(_startedAt), style: _entry),
          ),
        ),
      ),
    ),
  );

  Widget _numberField(
    TextEditingController c,
    String field,
    String unit, {
    bool decimal = true,
  }) => _TouchOnLeave(
    onLeave: () => _touch(field),
    child: TextField(
      controller: c,
      onChanged: (_) => setState(() => _touched.add(field)),
      keyboardType: TextInputType.numberWithOptions(decimal: decimal),
      inputFormatters: <TextInputFormatter>[
        FilteringTextInputFormatter.allow(
          decimal ? RegExp(r'[0-9.]') : RegExp(r'[0-9]'),
        ),
      ],
      textAlign: TextAlign.end,
      cursorColor: AppColors.textPrimary,
      scrollPadding: _clear,
      style: _entry,
      decoration: _decoration(unit: unit),
    ),
  );

  Widget _timeField() => _TouchOnLeave(
    onLeave: () => _touch('duration'),
    child: TextField(
      controller: _duration,
      onChanged: (_) => setState(() => _touched.add('duration')),
      keyboardType: TextInputType.datetime,
      inputFormatters: <TextInputFormatter>[
        FilteringTextInputFormatter.allow(RegExp(r'[0-9:]')),
      ],
      textAlign: TextAlign.end,
      cursorColor: AppColors.textPrimary,
      scrollPadding: _clear,
      style: _entry,
      decoration: _decoration(hint: 'mm:ss or h:mm:ss'),
    ),
  );

  Widget _typeField() => ChoicePills(
    labels: kRunTypes.map(_typeLabel).toList(),
    selectedIndex: kRunTypes.contains(_type) ? kRunTypes.indexOf(_type) : null,
    onSelected: (i) => setState(() => _type = kRunTypes[i]),
  );

  /// One to ten, in two rows of five. Ten across is 27 points each on a small
  /// phone, which is a target nobody hits.
  Widget _rpeField() => Column(
    children: <Widget>[
      for (final int from in const <int>[1, 6]) ...<Widget>[
        if (from > 1) const SizedBox(height: AppSpacing.sm),
        ChoicePills(
          labels: <String>[for (int e = from; e < from + 5; e++) '$e'],
          selectedIndex: switch (_rpe) {
            final int e when e >= from && e < from + 5 => e - from,
            _ => null,
          },
          // Tapping the chosen effort again clears it, because it is optional
          // and there would otherwise be no way back to "I would rather not
          // say".
          onSelected: (i) => setState(() {
            _rpe = _rpe == from + i ? null : from + i;
            _touched.add('rpe');
          }),
        ),
      ],
    ],
  );

  // ---- display <-> stored --------------------------------------------------

  static String _typeLabel(String type) => switch (type) {
    kTypeTreadmill => 'Treadmill',
    kTypeOutdoor => 'Outdoor',
    _ => 'Other',
  };

  /// Stored metres as the number the runner edits in. Two decimals, because
  /// one would round a 5.05 km treadmill session to 5.1 and then store the
  /// rounded value back on the next save.
  static String _distanceText(double meters, UnitSystem unit) =>
      (meters / _perUnit(unit)).toStringAsFixed(2);

  static double? _parseDistance(String text, UnitSystem unit) {
    final v = double.tryParse(text.trim());
    return v == null ? null : v * _perUnit(unit);
  }

  static double _perUnit(UnitSystem unit) =>
      unit == UnitSystem.metric ? metersPerKilometer : metersPerMile;

  /// `mm:ss` or `h:mm:ss`. Deliberately tolerant of a single number, which a
  /// runner typing "45" almost certainly means as minutes.
  static Duration? _parseHms(String text) {
    final t = text.trim();
    if (t.isEmpty) return null;
    final parts = t.split(':');
    if (parts.any((p) => p.isEmpty)) return null;
    final nums = parts.map(int.tryParse).toList();
    if (nums.any((n) => n == null)) return null;
    return switch (nums.length) {
      1 => Duration(minutes: nums[0]!),
      2 => Duration(minutes: nums[0]!, seconds: nums[1]!),
      3 => Duration(hours: nums[0]!, minutes: nums[1]!, seconds: nums[2]!),
      _ => null,
    };
  }

  static String _hms(Duration? d) {
    if (d == null) return '';
    final h = d.inHours;
    final m = d.inMinutes % 60;
    final s = d.inSeconds % 60;
    final ss = s.toString().padLeft(2, '0');
    return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$ss' : '$m:$ss';
  }

  static String _whenLabel(DateTime d) {
    const months = <String>[
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final hh = d.hour.toString().padLeft(2, '0');
    final mm = d.minute.toString().padLeft(2, '0');
    return '${d.day} ${months[d.month - 1]} ${d.year}, $hh:$mm';
  }
}

/// One line of the form: what is asked for, and where it goes. Ruled off from
/// the one above, as a table is.
class _FieldRow extends StatelessWidget {
  const _FieldRow({
    required this.label,
    required this.field,
    this.issue,
    this.optional = false,
    this.wide = false,
    this.last = false,
  });

  final String label;
  final Widget field;

  /// What is wrong with it, or null.
  final String? issue;

  final bool optional;

  /// Puts the field under its label, at the full width.
  final bool wide;

  final bool last;

  /// A field on one line.
  static const double height = 44;

  static const double _fieldWidth = 180;

  @override
  Widget build(BuildContext context) {
    const BorderSide rule = BorderSide(color: AppColors.hairline);
    // Large text leaves no room for the two side by side.
    final bool stacked =
        wide || MediaQuery.textScalerOf(context).scale(16) > 16 * 1.3;
    final Widget name = Text.rich(
      TextSpan(
        text: label,
        style: AppType.text(16, weight: FontWeight.w500),
        children: <InlineSpan>[
          if (optional)
            TextSpan(
              text: ' (optional)',
              style: AppType.text(14, color: AppColors.textLabel),
            ),
        ],
      ),
    );

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: Border(top: rule, bottom: last ? rule : BorderSide.none),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (stacked) ...<Widget>[
            name,
            const SizedBox(height: AppSpacing.sm),
            field,
          ] else
            Row(
              children: <Widget>[
                Expanded(child: name),
                const SizedBox(width: AppSpacing.md),
                SizedBox(width: _fieldWidth, child: field),
              ],
            ),
          if (issue case final String issue)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: _Problem(issue),
            ),
        ],
      ),
    );
  }
}

/// Something wrong, in words that can be read.
///
/// The red is on the mark. Red words on this ground come to 4 to 1, under the
/// 4.5 that text needs.
class _Problem extends StatelessWidget {
  const _Problem(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => Row(
    children: <Widget>[
      const Icon(Icons.error_outline, size: 18, color: AppColors.danger),
      const SizedBox(width: AppSpacing.sm),
      Expanded(child: Text(message, style: AppType.text(14, line: 20))),
    ],
  );
}

/// Asks before a run is deleted. Pops true for yes.
class _DeleteQuestion extends StatefulWidget {
  const _DeleteQuestion();

  @override
  State<_DeleteQuestion> createState() => _DeleteQuestionState();
}

class _DeleteQuestionState extends State<_DeleteQuestion> {
  final ScrollController _words = ScrollController();

  @override
  void dispose() {
    _words.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final TextScaler text = MediaQuery.textScalerOf(context);
    // Large text gets the margins' room, so that a small phone shows the whole
    // question. "This cannot be undone" is its last line, and has to be read
    // before Delete is pressed.
    final bool large = text.scale(16) > 16 * 1.3;
    return Dialog(
      insetPadding: large
          ? const EdgeInsets.symmetric(horizontal: 8, vertical: 4)
          : null,
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.sheet),
      ),
      child: Padding(
        padding: large
            ? const EdgeInsets.symmetric(horizontal: 16, vertical: 12)
            : const EdgeInsets.all(AppSpacing.screen),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // Where the words still do not fit, they scroll and the answers
            // stay. A bar stays beside them and the fade covers most of a line,
            // so the last one showing cannot pass for the end.
            Flexible(
              child: Scrollbar(
                controller: _words,
                thumbVisibility: true,
                child: ScrollEdgeFade(
                  extent: math.max(36, text.scale(22)),
                  child: SingleChildScrollView(
                    controller: _words,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Semantics(
                          header: true,
                          child: Text(
                            'Delete this run?',
                            style: AppType.text(
                              22,
                              weight: FontWeight.w600,
                              tracking: -0.4,
                              line: 28,
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          'It is removed from this phone and from your backup, '
                          'along with its route. This cannot be undone.',
                          style: AppType.body,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(height: large ? AppSpacing.sm : AppSpacing.xl),
            AppFilledButton(
              label: 'Delete',
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.danger,
                foregroundColor: AppColors.textPrimary,
                shape: const StadiumBorder(),
                textStyle: AppType.text(17, weight: FontWeight.w600),
              ),
              onPressed: () => Navigator.of(context).pop(true),
            ),
            SizedBox(height: large ? AppSpacing.sm : 10),
            PillButton(
              label: 'Keep it',
              kind: PillButtonKind.quietOnPhoto,
              size: PillButtonSize.compact,
              onPressed: () => Navigator.of(context).pop(false),
            ),
          ],
        ),
      ),
    );
  }
}

/// Calls [onLeave] when focus leaves [child]: the moment a field the runner
/// went into and came out of empty is theirs to be told about.
class _TouchOnLeave extends StatelessWidget {
  const _TouchOnLeave({required this.onLeave, required this.child});

  final VoidCallback onLeave;
  final Widget child;

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    onFocusChange: (focused) {
      if (!focused) onLeave();
    },
    child: child,
  );
}
