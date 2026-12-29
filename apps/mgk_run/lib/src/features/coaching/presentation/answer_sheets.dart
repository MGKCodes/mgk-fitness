/// One answer at a time, to put it right.
///
/// What is left of the form that used to follow the conversation (ADR-0056):
/// each of its fields, on its own, opened by the line that shows the answer.
/// Nothing leaves a sheet that its own checks refuse, and those are the checks
/// the conversation's answers pass ([answerProblem]).
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../../../core/date_sheet.dart';
import '../../auth/presentation/form_pieces.dart';
import '../../auth/presentation/photo_page.dart' show PageColumn;
import '../../settings/presentation/settings_pieces.dart' show SwitchLine;
import '../domain/intake_slots.dart';
import '../domain/plan_shape.dart';
import '../domain/shape_question.dart';
import 'onboarding_controller.dart';
import 'plan_answers.dart';
import 'plan_setup_pieces.dart';
import 'session_labels.dart';

/// Opens [answer] to be changed, and puts what comes back into [controller].
Future<void> fixAnswer(
  BuildContext context, {
  required OnboardingController controller,
  required PlanAnswer answer,
  required UnitSystem unit,
  required DateTime Function() now,
}) async {
  if (answer == PlanAnswer.race) {
    return _pickRace(context, controller: controller, now: now());
  }

  final IntakeSlots slots = controller.slots;
  final changed = await showModalBottomSheet<_Change>(
    context: context,
    isScrollControlled: true,
    // In large text it can be as tall as the phone, and stops at the clock.
    useSafeArea: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    constraints: const BoxConstraints(
      maxWidth: PageColumn.width + 2 * AppSpacing.screen,
    ),
    builder: (_) => switch (answer) {
      PlanAnswer.kind => _KindSheet(slots: slots),
      PlanAnswer.goal || PlanAnswer.weekly || PlanAnswer.longest => _FarSheet(
        answer: answer,
        slots: slots,
        unit: unit,
        now: now(),
      ),
      PlanAnswer.days => _DaysSheet(slots: slots, unit: unit, now: now()),
      PlanAnswer.recentRace => _RecentRaceSheet(
        slots: slots,
        unit: unit,
        now: now(),
      ),
      PlanAnswer.routine => _RoutineSheet(slots: slots, unit: unit, now: now()),
      PlanAnswer.injuries => _InjuriesSheet(slots: slots),
      PlanAnswer.race => throw StateError('the race is picked on a calendar'),
    },
  );
  if (changed != null) controller.correct(answer, changed);
}

/// What a sheet changes, asked of the slots as they are when it closes: a reply
/// may have arrived while it was open.
typedef _Change = IntakeSlots Function(IntakeSlots slots);

_Change _set(PlanAnswer answer, IntakeSlots value) =>
    (s) => withAnswer(s, answer, value);

/// Race day is a day on a calendar and nothing else, so the calendar opens
/// straight from its line. A day too close is refused there, under the date.
Future<void> _pickRace(
  BuildContext context, {
  required OnboardingController controller,
  required DateTime now,
}) async {
  final DateTime? picked = await pickRaceDay(
    context,
    slots: controller.slots,
    now: now,
  );
  if (picked != null) controller.setRace(picked);
}

/// The calendar a race day is picked on: from today, two years on, opening on
/// the day already given or twelve weeks out.
Future<DateTime?> pickRaceDay(
  BuildContext context, {
  required IntakeSlots slots,
  required DateTime now,
}) {
  final DateTime first = DateTime(now.year, now.month, now.day);
  return pickDate(
    context,
    title: PlanAnswer.race.label,
    // A date heard wrong can be one the calendar does not have.
    // Twelve weeks on by the calendar. Counted in hours, it is the day before
    // when the clocks go back in between.
    initial:
        slots.eventDate ?? DateTime(first.year, first.month, first.day + 84),
    first: first,
    last: first.add(const Duration(days: 365 * 2)),
    today: first,
  );
}

/// The frame of a fix: the handle, what is being changed, the way to change it,
/// and the buttons, which stay in view above the keyboard.
class _FixSheet extends StatelessWidget {
  const _FixSheet({
    required this.title,
    this.detail,
    required this.child,
    this.problem,
    this.problemIsNews = true,
    this.foot,
    this.footScrolls = false,
  });

  final String title;
  final String? detail;
  final Widget child;

  final String? problem;

  /// False for one that was there when the sheet opened.
  final bool problemIsNews;

  final Widget? foot;

  /// Lets the button go below the fold when the keyboard leaves little room,
  /// for a sheet with two fields: pinned, it covers the second.
  final bool footScrolls;

  @override
  Widget build(BuildContext context) {
    final double keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final double end = keyboard > 0 ? AppSpacing.md : screenFoot(context);
    final bool pinned =
        !footScrolls ||
        keyboard == 0 ||
        MediaQuery.sizeOf(context).height - keyboard > 540;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const Padding(
            padding: EdgeInsets.only(top: AppSpacing.md),
            child: SheetHandle(),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.screen,
                0,
                AppSpacing.screen,
                foot == null || !pinned ? end : AppSpacing.lg,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Semantics(
                    header: true,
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
                  if (detail case final String detail) ...<Widget>[
                    const SizedBox(height: AppSpacing.xs),
                    Text(detail, style: AppType.body),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  child,
                  if (problem case final String problem) ...<Widget>[
                    const SizedBox(height: AppSpacing.md),
                    ProblemLine(problem, news: problemIsNews),
                  ],
                  if (!pinned) ...<Widget>[
                    const SizedBox(height: AppSpacing.lg),
                    ?foot,
                  ],
                ],
              ),
            ),
          ),
          if (foot case final Widget foot when pinned)
            Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.screen,
                0,
                AppSpacing.screen,
                end,
              ),
              child: foot,
            ),
        ],
      ),
    );
  }
}

/// What a sheet that saves has in common: a value, whether it may be saved, and
/// what is wrong with it.
mixin _Saves<T extends StatefulWidget> on State<T> {
  PlanAnswer get answer;
  IntakeSlots get slots;
  DateTime get now;
  UnitSystem get unit;

  /// What is in the sheet, as slots.
  IntakeSlots get value;

  /// Why it cannot be saved yet when nothing in it is wrong, or null.
  String? get unfinished => null;

  bool _touched = false;

  void touch(VoidCallback change) => setState(() {
    _touched = true;
    change();
  });

  /// Judged as it would be built from, with everything else as it stands.
  String? get problem => answerProblem(
    answer,
    asBuilt(withAnswer(slots, answer, value)),
    now,
    unit: unit,
  );

  /// Whether this answer can be left empty, for this runner.
  bool get optional => !slots.requiredSlots.contains(answer.slot);

  bool get _empty => answerValue(answer, value) == null;

  bool get mayIt =>
      problem == null && unfinished == null && (optional || !_empty);

  void save() {
    if (!mayIt) return;
    Navigator.of(context).pop(_set(answer, value));
  }

  Widget frame({
    required String title,
    String? detail,
    required Widget child,
    bool footScrolls = false,
  }) {
    return _FixSheet(
      footScrolls: footScrolls,
      title: title,
      detail: detail,
      problem: problem ?? (_touched ? unfinished : null),
      problemIsNews: _touched,
      foot: PillButton(label: 'Save', onPressed: mayIt ? save : null),
      child: child,
    );
  }
}

/// What kind of plan it is, in the words it was first asked in.
class _KindSheet extends StatelessWidget {
  const _KindSheet({required this.slots});

  final IntakeSlots slots;

  @override
  Widget build(BuildContext context) {
    final PlanShape now = shapeAsAnswered(slots);
    return _FixSheet(
      title: 'What are you after?',
      detail: 'Changing this can change what else is needed.',
      child: RuledTable(
        rows: <RuledRow>[
          for (final ShapeOption option in shapeOptions)
            if (option.shape case final PlanShape shape)
              RuledRow(
                height: 60,
                // Asked for again it is still an answer: it drops a date that
                // was heard along with a routine.
                onTap: () => Navigator.of(
                  context,
                ).pop<_Change>((s) => asShape(s, shape)),
                semanticsLabel:
                    '${option.label}. ${option.detail}.'
                    '${shape == now ? ' Chosen.' : ''}',
                cells: <RuledCell>[
                  RuledCell(ShapeOptionWords(option)),
                  if (shape == now)
                    const RuledCell.fit(
                      Icon(Icons.check, size: 22, color: AppColors.textPrimary),
                    ),
                ],
              ),
        ],
      ),
    );
  }
}

final List<TextInputFormatter> _decimal = <TextInputFormatter>[
  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
];

/// A distance in a field, in the runner's own unit.
///
/// Left as it was found, it gives back exactly what it was given: 40 km read as
/// 24.9 miles and saved again is not 40.07 km.
class _FarEntry {
  _FarEntry(this._was, this.unit)
    : text = TextEditingController(
        text: _was == null ? '' : figureOf(_was, unit),
      );

  final double? _was;
  final UnitSystem unit;
  final TextEditingController text;

  double? get meters {
    final double? was = _was;
    final String typed = text.text.trim();
    if (was != null && typed == figureOf(was, unit)) return was;
    final double? figure = double.tryParse(typed);
    if (figure == null) return null;
    return unit.isMetric ? figure * 1000 : Distance.miles(figure).meters;
  }

  bool get unreadable => text.text.trim().isNotEmpty && meters == null;

  void dispose() => text.dispose();
}

/// The unit, inside the end of a field.
class _Unit extends StatelessWidget {
  const _Unit(this.unit);

  final UnitSystem unit;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Text(
      unit.distanceSuffix,
      style: AppType.text(16, color: AppColors.textLabel),
    ),
  );
}

String _inUnit(String name, UnitSystem unit) =>
    '$name, in ${unit.isMetric ? 'kilometres' : 'miles'}';

/// The goal, a week's distance and the longest run: one figure each.
class _FarSheet extends StatefulWidget {
  const _FarSheet({
    required this.answer,
    required this.slots,
    required this.unit,
    required this.now,
  });

  final PlanAnswer answer;
  final IntakeSlots slots;
  final UnitSystem unit;
  final DateTime now;

  @override
  State<_FarSheet> createState() => _FarSheetState();
}

class _FarSheetState extends State<_FarSheet> with _Saves<_FarSheet> {
  @override
  PlanAnswer get answer => widget.answer;
  @override
  IntakeSlots get slots => widget.slots;
  @override
  DateTime get now => widget.now;
  @override
  UnitSystem get unit => widget.unit;

  bool get _isGoal => answer == PlanAnswer.goal;

  late final _FarEntry _far = _FarEntry(switch (answer) {
    PlanAnswer.goal => slots.goalDistanceMeters,
    PlanAnswer.weekly => slots.currentWeeklyMeters,
    _ => slots.longestRecentMeters,
  }, widget.unit);

  @override
  IntakeSlots get value {
    final double? far = _far.meters;
    return switch (answer) {
      PlanAnswer.goal => IntakeSlots(goalDistanceMeters: far),
      PlanAnswer.weekly => IntakeSlots(currentWeeklyMeters: far),
      _ => IntakeSlots(longestRecentMeters: far),
    };
  }

  @override
  String? get unfinished => _far.unreadable
      ? 'That is not a distance. Type a number, like 12.5.'
      : null;

  @override
  void dispose() {
    _far.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final int chosen = raceDistances.indexWhere(
      (r) => figureOf(r.meters, widget.unit) == _far.text.text.trim(),
    );
    return frame(
      title: answer.label,
      detail: switch (answer) {
        PlanAnswer.goal => 'The distance you are training for.',
        PlanAnswer.weekly => 'What you run in an ordinary week at the moment.',
        _ => 'The furthest you have run in the last few weeks.',
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (_isGoal) ...<Widget>[
            // Two by two: four across, "Marathon" breaks on a small phone.
            PillGrid(
              across: 2,
              labels: <String>[for (final r in raceDistances) r.label],
              chosen: <int>{if (chosen >= 0) chosen},
              onTap: (i) => touch(
                () => _far.text.text = figureOf(
                  raceDistances[i].meters,
                  widget.unit,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
          ],
          PillField(
            controller: _far.text,
            label: _isGoal ? 'Or another distance' : null,
            semanticsLabel: _inUnit(
              _isGoal ? 'Another distance' : answer.label,
              widget.unit,
            ),
            autofocus: !_isGoal,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            formatters: _decimal,
            action: TextInputAction.done,
            trailing: _Unit(widget.unit),
            onChanged: (_) => touch(() {}),
            onSubmitted: save,
          ),
        ],
      ),
    );
  }
}

/// How many days, and which. One sheet, because it is one question and the two
/// halves are checked against each other.
class _DaysSheet extends StatefulWidget {
  const _DaysSheet({
    required this.slots,
    required this.unit,
    required this.now,
  });

  final IntakeSlots slots;
  final UnitSystem unit;
  final DateTime now;

  @override
  State<_DaysSheet> createState() => _DaysSheetState();
}

class _DaysSheetState extends State<_DaysSheet> with _Saves<_DaysSheet> {
  @override
  PlanAnswer get answer => PlanAnswer.days;
  @override
  IntakeSlots get slots => widget.slots;
  @override
  DateTime get now => widget.now;
  @override
  UnitSystem get unit => widget.unit;

  late int? _count = slots.daysPerWeek;
  late final Set<int> _on = <int>{...?slots.availableWeekdays};

  @override
  IntakeSlots get value => IntakeSlots(
    daysPerWeek: _count,
    availableWeekdays: _on.isEmpty ? null : <int>{..._on},
  );

  @override
  String? get unfinished => _count == null && !optional
      ? 'Say how many days a week you want to run.'
      : null;

  @override
  Widget build(BuildContext context) => frame(
    title: answer.label,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const _FieldName('Days a week'),
        PillGrid(
          labels: <String>[for (int d = 1; d <= 7; d++) '$d'],
          sayAs: <String>[
            for (int d = 1; d <= 7; d++) d == 1 ? '1 day' : '$d days',
          ],
          chosen: <int>{if (_count case final int n) n - 1},
          onTap: (i) => touch(() => _count = i + 1),
        ),
        const SizedBox(height: AppSpacing.xl),
        const _FieldName('Which days'),
        PillGrid(
          many: true,
          labels: <String>[for (int d = 1; d <= 7; d++) weekdayName(d)],
          sayAs: <String>[for (int d = 1; d <= 7; d++) weekdayLongName(d)],
          chosen: <int>{for (final int d in _on) d - 1},
          onTap: (i) => touch(() => _on.remove(i + 1) || _on.add(i + 1)),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Leave blank if any day works.',
          style: AppType.text(14, color: AppColors.textLabel, line: 20),
        ),
      ],
    ),
  );
}

class _FieldName extends StatelessWidget {
  const _FieldName(this.words);

  final String words;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: Text(
      words,
      style: AppType.text(16, weight: FontWeight.w500, line: 22),
    ),
  );
}

/// A recent race or time trial: how far, and how long it took.
class _RecentRaceSheet extends StatefulWidget {
  const _RecentRaceSheet({
    required this.slots,
    required this.unit,
    required this.now,
  });

  final IntakeSlots slots;
  final UnitSystem unit;
  final DateTime now;

  @override
  State<_RecentRaceSheet> createState() => _RecentRaceSheetState();
}

class _RecentRaceSheetState extends State<_RecentRaceSheet>
    with _Saves<_RecentRaceSheet> {
  @override
  PlanAnswer get answer => PlanAnswer.recentRace;
  @override
  IntakeSlots get slots => widget.slots;
  @override
  DateTime get now => widget.now;
  @override
  UnitSystem get unit => widget.unit;

  late final _FarEntry _far = _FarEntry(
    slots.timeTrialDistanceMeters,
    widget.unit,
  );
  late final TextEditingController _time = TextEditingController(
    text: slots.timeTrialDuration == null
        ? ''
        : timeSaid(slots.timeTrialDuration!),
  );

  /// "22:00" or "1:45:00". A bare number is not a time: it could be either.
  static Duration? _timeOf(String text) {
    final List<int?> parts = text.trim().split(':').map(int.tryParse).toList();
    if (parts.contains(null)) return null;
    return switch (parts) {
      [final int m, final int s] => Duration(minutes: m, seconds: s),
      [final int h, final int m, final int s] => Duration(
        hours: h,
        minutes: m,
        seconds: s,
      ),
      _ => null,
    };
  }

  @override
  IntakeSlots get value => IntakeSlots(
    timeTrialDistanceMeters: _far.meters,
    timeTrialDuration: _timeOf(_time.text),
  );

  @override
  String? get unfinished {
    final bool noFar = _far.text.text.trim().isEmpty;
    final bool noTime = _time.text.trim().isEmpty;
    if (noFar && noTime) {
      return optional ? null : 'Give the distance and your time.';
    }
    if (_far.unreadable) {
      return 'That is not a distance. Type a number, like 12.5.';
    }
    if (noFar) return 'Give the distance as well.';
    if (noTime) return 'Give your time as well.';
    return _timeOf(_time.text) == null
        ? 'Write the time as minutes and seconds, like 22:30.'
        : null;
  }

  @override
  void dispose() {
    _far.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => frame(
    title: answer.label,
    detail: optional
        ? 'It sets your paces. Leave both empty if you do not have one.'
        : 'It sets your paces. A hard run you timed will do.',
    footScrolls: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        PillField(
          controller: _far.text,
          label: 'Distance',
          semanticsLabel: 'in ${widget.unit.isMetric ? 'kilometres' : 'miles'}',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          formatters: _decimal,
          action: TextInputAction.next,
          trailing: _Unit(widget.unit),
          onChanged: (_) => touch(() {}),
          onSubmitted: () => FocusScope.of(context).nextFocus(),
        ),
        const SizedBox(height: AppSpacing.lg),
        PillField(
          controller: _time,
          label: 'Time',
          hint: 'mm:ss',
          autofocus: false,
          keyboardType: TextInputType.datetime,
          formatters: <TextInputFormatter>[
            FilteringTextInputFormatter.allow(RegExp(r'[0-9:]')),
          ],
          action: TextInputAction.done,
          onChanged: (_) => touch(() {}),
          onSubmitted: save,
        ),
      ],
    ),
  );
}

/// Anything the runner told the coach to train around, in their words.
class _InjuriesSheet extends StatefulWidget {
  const _InjuriesSheet({required this.slots});

  final IntakeSlots slots;

  @override
  State<_InjuriesSheet> createState() => _InjuriesSheetState();
}

class _InjuriesSheetState extends State<_InjuriesSheet> {
  late final TextEditingController _text = TextEditingController(
    text: widget.slots.injuryNotes ?? '',
  );

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _save() {
    final String said = _text.text.trim();
    Navigator.of(context).pop(
      _set(
        PlanAnswer.injuries,
        IntakeSlots(injuryNotes: said.isEmpty ? null : said),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => _FixSheet(
    title: PlanAnswer.injuries.label,
    detail: 'Leave it empty if there is nothing.',
    foot: PillButton(label: 'Save', onPressed: _save),
    child: Semantics(
      label: PlanAnswer.injuries.label,
      child: TextField(
        controller: _text,
        autofocus: true,
        minLines: 3,
        maxLines: 5,
        textCapitalization: TextCapitalization.sentences,
        cursorColor: AppColors.textPrimary,
        style: AppType.text(17, line: 24),
        decoration: pillDecoration(hint: 'Anything I should train around'),
      ),
    ),
  );
}

/// What the runner does every week: the list, and one of them opened.
class _RoutineSheet extends StatefulWidget {
  const _RoutineSheet({
    required this.slots,
    required this.unit,
    required this.now,
  });

  final IntakeSlots slots;
  final UnitSystem unit;
  final DateTime now;

  @override
  State<_RoutineSheet> createState() => _RoutineSheetState();
}

class _RoutineSheetState extends State<_RoutineSheet>
    with _Saves<_RoutineSheet> {
  @override
  PlanAnswer get answer => PlanAnswer.routine;
  @override
  IntakeSlots get slots => widget.slots;
  @override
  DateTime get now => widget.now;
  @override
  UnitSystem get unit => widget.unit;

  late final List<PlanCommitment> _all = <PlanCommitment>[
    ...?slots.commitments,
  ];

  /// Which is open, or null for the list. One past the end is a new one.
  int? _open;

  @override
  IntakeSlots get value =>
      IntakeSlots(commitments: List<PlanCommitment>.of(_all));

  /// The days are asked for on their own, and are enough without any of these.
  @override
  bool get optional => true;

  @override
  Widget build(BuildContext context) {
    final int? open = _open;
    if (open != null) {
      return _RoutineRun(
        key: ValueKey<int>(open),
        was: open < _all.length ? _all[open] : null,
        unit: widget.unit,
        slots: slots,
        now: now,
        onDone: (run) => touch(() {
          open < _all.length ? _all[open] = run : _all.add(run);
          _open = null;
        }),
        onRemove: () => touch(() {
          if (open < _all.length) _all.removeAt(open);
          _open = null;
        }),
      );
    }
    return frame(
      title: answer.label,
      detail: 'The runs you already do and want the plan to keep.',
      child: RuledTable(
        rows: <RuledRow>[
          for (final (int i, PlanCommitment run) in _all.indexed)
            RuledRow(
              height: 52,
              onTap: () => setState(() => _open = i),
              semanticsLabel: '${commitmentSaid(run, widget.unit)}. Change.',
              cells: <RuledCell>[
                RuledCell(_RowWords(commitmentSaid(run, widget.unit))),
                const RuledCell.fit(
                  Icon(
                    Icons.edit_outlined,
                    size: 18,
                    color: AppColors.textLabel,
                  ),
                ),
              ],
            ),
          RuledRow(
            height: 52,
            onTap: () => setState(() => _open = _all.length),
            cells: <RuledCell>[
              RuledCell(_RowWords(_all.isEmpty ? 'Add a run' : 'Add another')),
              const RuledCell.fit(
                Icon(Icons.add, size: 20, color: AppColors.textLabel),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RowWords extends StatelessWidget {
  const _RowWords(this.words);

  final String words;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(0, 13, AppSpacing.md, 13),
    child: Text(
      words,
      style: AppType.text(16, weight: FontWeight.w500, line: 22),
    ),
  );
}

/// One weekly run: what it is called, its day, and how far when they said.
class _RoutineRun extends StatefulWidget {
  const _RoutineRun({
    super.key,
    required this.was,
    required this.unit,
    required this.slots,
    required this.now,
    required this.onDone,
    required this.onRemove,
  });

  /// Null for a new one.
  final PlanCommitment? was;
  final UnitSystem unit;
  final IntakeSlots slots;
  final DateTime now;
  final ValueChanged<PlanCommitment> onDone;
  final VoidCallback onRemove;

  @override
  State<_RoutineRun> createState() => _RoutineRunState();
}

class _RoutineRunState extends State<_RoutineRun> {
  late final TextEditingController _name = TextEditingController(
    text: widget.was?.label ?? '',
  );
  late final _FarEntry _far = _FarEntry(
    widget.was?.distanceMeters,
    widget.unit,
  );
  late int? _day = switch (widget.was?.weekday) {
    final int d when d >= 1 && d <= 7 => d,
    _ => null,
  };
  late bool _timed = widget.was?.timed ?? false;

  @override
  void dispose() {
    _name.dispose();
    _far.dispose();
    super.dispose();
  }

  PlanCommitment? get _run => _day == null || _far.unreadable
      ? null
      : PlanCommitment(
          weekday: _day!,
          label: _name.text.trim().isEmpty ? null : _name.text.trim(),
          distanceMeters: _far.meters,
          timed: _timed,
        );

  String? get _problem => switch (_run) {
    final PlanCommitment run => answerProblem(
      PlanAnswer.routine,
      withAnswer(
        widget.slots,
        PlanAnswer.routine,
        IntakeSlots(commitments: <PlanCommitment>[run]),
      ),
      widget.now,
      unit: widget.unit,
    ),
    null when _far.unreadable =>
      'That is not a distance. Type a number, like 12.5.',
    null => null,
  };

  void _done() {
    final PlanCommitment? run = _run;
    if (run != null && _problem == null) widget.onDone(run);
  }

  @override
  Widget build(BuildContext context) {
    final Widget done = PillButton(
      label: 'Done',
      onPressed: _run == null || _problem != null ? null : _done,
    );
    final Widget remove = PillButton(
      label: widget.was == null ? 'Do not add it' : 'Remove it',
      kind: PillButtonKind.quietOnPhoto,
      onPressed: widget.onRemove,
    );
    return _FixSheet(
      title: widget.was == null ? 'A run you do every week' : 'This run',
      problem: _problem,
      foot: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(child: remove),
          const SizedBox(width: 10),
          Expanded(child: done),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          PillField(
            controller: _name,
            label: 'What you call it',
            hint: 'parkrun',
            autofocus: false,
            action: TextInputAction.done,
            onChanged: (_) => setState(() {}),
            onSubmitted: () => FocusScope.of(context).unfocus(),
          ),
          const SizedBox(height: AppSpacing.lg),
          const _FieldName('Day'),
          PillGrid(
            labels: <String>[for (int d = 1; d <= 7; d++) weekdayName(d)],
            sayAs: <String>[for (int d = 1; d <= 7; d++) weekdayLongName(d)],
            chosen: <int>{if (_day case final int d) d - 1},
            onTap: (i) => setState(() => _day = i + 1),
          ),
          const SizedBox(height: AppSpacing.lg),
          PillField(
            controller: _far.text,
            label: 'Distance, if it has one',
            semanticsLabel:
                'in ${widget.unit.isMetric ? 'kilometres' : 'miles'}',
            autofocus: false,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            formatters: _decimal,
            action: TextInputAction.done,
            trailing: _Unit(widget.unit),
            onChanged: (_) => setState(() {}),
            onSubmitted: () => FocusScope.of(context).unfocus(),
          ),
          const SizedBox(height: AppSpacing.md),
          SwitchLine(
            label: 'I time it',
            value: _timed,
            onChanged: (on) => setState(() => _timed = on),
          ),
        ],
      ),
    );
  }
}
