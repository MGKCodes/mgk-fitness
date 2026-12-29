/// Answers to tap, for the question the coach just asked.
///
/// The setup conversation is typed, and stays so. But a race distance is one of
/// four things, race day is a day on a calendar, and the days of a week are
/// seven: typed, each is slower, and the days are the answer most often read
/// wrong. So where the coach says which of those it asked for
/// ([OnboardingController.asking]), the ways to answer it stand over the field.
///
/// A tap is an answer in the conversation, in words, as if it had been typed.
/// What goes into the plan is what was tapped and not what the coach made of
/// those words ([OnboardingController.pick]).
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../domain/intake_slots.dart';
import 'answer_sheets.dart' show pickRaceDay;
import 'onboarding_controller.dart';
import 'plan_answers.dart';
import 'plan_setup_pieces.dart';
import 'session_labels.dart';

/// Whether there are answers to tap for [asking]. A week's distance and the
/// longest run are figures, quicker typed than picked, and a recent race is two
/// of them.
bool hasReadyAnswers(PlanAnswer? asking) =>
    asking == PlanAnswer.goal ||
    asking == PlanAnswer.race ||
    asking == PlanAnswer.days;

/// The days in [on] as a runner would say them: "Tuesday, Thursday and
/// Sunday".
String daysSaid(Set<int> on) {
  final List<int> days = on.where((d) => d >= 1 && d <= 7).toList()..sort();
  if (days.length == 7) return 'Every day';
  final List<String> names = days.map(weekdayLongName).toList();
  if (names.length < 2) return names.join();
  return '${names.take(names.length - 1).join(', ')} and ${names.last}';
}

/// The answers to tap for [asking], which [hasReadyAnswers].
class ReadyAnswers extends StatefulWidget {
  const ReadyAnswers({
    super.key,
    required this.controller,
    required this.asking,
    required this.now,
  });

  final OnboardingController controller;
  final PlanAnswer asking;
  final DateTime Function() now;

  @override
  State<ReadyAnswers> createState() => _ReadyAnswersState();
}

class _ReadyAnswersState extends State<ReadyAnswers> {
  /// The days tapped so far. Sent together: a week is one answer.
  final Set<int> _days = <int>{};

  OnboardingController get _c => widget.controller;

  void _answer(PlanAnswer answer, String said, IntakeSlots value) =>
      unawaited(_c.pick(answer, said, (s) => withAnswer(s, answer, value)));

  Future<void> _race() async {
    final DateTime? day = await pickRaceDay(
      context,
      slots: _c.slots,
      now: widget.now(),
    );
    if (day == null) return;
    _answer(
      PlanAnswer.race,
      '${dayAndLongDate(day)} ${day.year}',
      IntakeSlots(eventDate: day),
    );
  }

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: 'Answers to tap',
    child: switch (widget.asking) {
      PlanAnswer.goal => PillGrid(
        // Two by two: four across, "Marathon" breaks on a small phone.
        across: 2,
        labels: <String>[for (final r in raceDistances) r.label],
        sayAs: <String>[for (final r in raceDistances) r.said],
        chosen: const <int>{},
        onTap: (i) => _answer(
          PlanAnswer.goal,
          raceDistances[i].said,
          IntakeSlots(goalDistanceMeters: raceDistances[i].meters),
        ),
      ),
      PlanAnswer.race => PillButton(
        label: 'Pick the date',
        icon: Icons.calendar_today_outlined,
        size: PillButtonSize.compact,
        kind: PillButtonKind.quietOnPhoto,
        onPressed: () => unawaited(_race()),
      ),
      PlanAnswer.days => _week(),
      _ => const SizedBox.shrink(),
    },
  );

  Widget _week() => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      LayoutBuilder(
        builder: (context, box) => PillGrid(
          many: true,
          // One row on a phone on its side, where two would leave the
          // question no room: seven days are still 44 points each there.
          across:
              MediaQuery.sizeOf(context).height < 480 &&
                  box.maxWidth >= 7 * PillGrid.height + 6 * AppSpacing.sm &&
                  MediaQuery.textScalerOf(context).scale(15) <= 17
              ? 7
              : 4,
          labels: <String>[for (int d = 1; d <= 7; d++) weekdayName(d)],
          sayAs: <String>[for (int d = 1; d <= 7; d++) weekdayLongName(d)],
          chosen: <int>{for (final int d in _days) d - 1},
          onTap: (i) => setState(() => _days.remove(i + 1) || _days.add(i + 1)),
        ),
      ),
      const SizedBox(height: 10),
      PillButton(
        label: switch (_days.length) {
          0 => 'Tap the days you want to run',
          1 => 'Use this day',
          final int n => 'Use these $n days',
        },
        size: PillButtonSize.compact,
        onPressed: _days.isEmpty
            ? null
            : () => _answer(
                PlanAnswer.days,
                daysSaid(_days),
                IntakeSlots(
                  daysPerWeek: _days.length,
                  availableWeekdays: <int>{..._days},
                ),
              ),
      ),
    ],
  );
}
