import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';
import 'package:mgk_run/src/features/history/domain/run_draft.dart';
import 'package:mgk_run/src/features/history/domain/run_writer.dart';
import 'package:mgk_run/src/features/history/presentation/run_form_screen.dart';
import 'package:mgk_run/src/features/recording/domain/run_race.dart';

import '../plates/plate.dart' show kSmallPhone, loadInter;

/// Add a run by hand (screen board S6). It opened with "How far did you go?"
/// and "How long did it take?" in red under two fields nobody had touched yet,
/// and with Kind on Treadmill, so a run added after the phone was left at home
/// was a treadmill run unless the runner noticed.
void main() {
  final now = DateTime(2026, 9, 30, 18, 5);

  Future<_Writer> pump(
    WidgetTester tester, {
    RunDraft? initial,
    UnitSystem unit = UnitSystem.metric,
    // An add can open with a draft too: Home's treadmill shortcut does.
    bool edit = true,
    void Function(String? result)? onPopped,
  }) async {
    final writer = _Writer();
    await tester.binding.setSurfaceSize(const Size(420, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        // A fresh navigator each time: a test that pumps twice would otherwise
        // find the first form still on top of the button that opens the next.
        key: UniqueKey(),
        theme: AppTheme.dark,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async {
                  final result = await Navigator.of(context).push<String>(
                    MaterialPageRoute<String>(
                      builder: (_) => RunFormScreen(
                        editor: writer,
                        runId: initial == null || !edit ? null : 'run-1',
                        initial: initial,
                        unit: unit,
                        now: () => now,
                      ),
                    ),
                  );
                  onPopped?.call(result);
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return writer;
  }

  /// The kind of run that is chosen, of the three. Exactly one can be.
  String? kind(WidgetTester tester) {
    final ChoicePills pills = tester.widget<ChoicePills>(
      find.ancestor(
        of: find.text('Treadmill'),
        matching: find.byType(ChoicePills),
      ),
    );
    final int? chosen = pills.selectedIndex;
    return chosen == null ? null : pills.labels[chosen];
  }

  final distance = find.byType(TextField).at(0);
  final time = find.byType(TextField).at(1);

  testWidgets('an untouched form shows no problems', (tester) async {
    await pump(tester);

    expect(find.text('How far did you go?'), findsNothing);
    expect(find.text('How long did it take?'), findsNothing);
    // The button still says what is missing.
    expect(find.text('Fill in the details above'), findsOneWidget);
    expect(
      tester.widget<PillButton>(find.byType(PillButton)).onPressed,
      isNull,
    );
    // Nothing to delete yet.
    expect(find.byTooltip('Delete this run'), findsNothing);
  });

  // The unit was suffix text, which Material draws only once a field is
  // focused or filled: an empty Distance gave no sign of km or miles.
  testWidgets('an empty Distance says its unit before anything is typed', (
    tester,
  ) async {
    // Present is not enough: Material keeps suffix text in the tree at zero
    // opacity until the field is focused or filled. Shown means no fade above
    // it is at zero.
    void expectShown(String unit) {
      final label = find.descendant(of: distance, matching: find.text(unit));
      expect(label, findsOneWidget);
      final fades = <double>[
        for (final w in tester.widgetList<AnimatedOpacity>(
          find.ancestor(of: label, matching: find.byType(AnimatedOpacity)),
        ))
          w.opacity,
        for (final w in tester.widgetList<Opacity>(
          find.ancestor(of: label, matching: find.byType(Opacity)),
        ))
          w.opacity,
      ];
      expect(fades.where((o) => o == 0), isEmpty, reason: '$unit is hidden');
    }

    await pump(tester);
    expectShown('km');

    await pump(tester, unit: UnitSystem.imperial);
    expectShown('mi');
  });

  testWidgets('Kind starts outdoors', (tester) async {
    await pump(tester);

    expect(kind(tester), 'Outdoor');
  });

  testWidgets('and a run added without changing it is saved as outdoor', (
    tester,
  ) async {
    final writer = await pump(tester);
    await tester.enterText(distance, '5');
    await tester.enterText(time, '28:30');
    await tester.pump();
    await tester.tap(find.text('Add run'));
    await tester.pumpAndSettle();

    expect(writer.added.single.type, kTypeOutdoor);
  });

  testWidgets('a field says what is wrong once it has been typed in', (
    tester,
  ) async {
    await pump(tester);
    await tester.enterText(distance, '5');
    await tester.pump();
    await tester.enterText(distance, '');
    await tester.pump();

    expect(find.text('How far did you go?'), findsOneWidget);
    // The one not yet reached stays quiet.
    expect(find.text('How long did it take?'), findsNothing);
  });

  testWidgets('or once the runner has been into it and left', (tester) async {
    await pump(tester);
    await tester.tap(time);
    await tester.pump();
    expect(find.text('How long did it take?'), findsNothing);

    await tester.tap(distance);
    await tester.pump();
    expect(find.text('How long did it take?'), findsOneWidget);
  });

  testWidgets('an edit shows a stored value that is wrong straight away', (
    tester,
  ) async {
    await pump(
      tester,
      initial: RunDraft(
        startedAt: DateTime(2026, 9, 28, 7),
        duration: const Duration(minutes: 30),
        distanceMeters: 5000,
        type: kTypeTreadmill,
        avgHr: 400,
      ),
    );

    expect(find.text('Heart rate looks wrong.'), findsOneWidget);
    // And an edit keeps the kind it was stored with.
    expect(kind(tester), 'Treadmill');
  });

  // Home's "Add a treadmill run" opens the same form already saying so.
  testWidgets('an add can open on Treadmill, and still be an add', (
    tester,
  ) async {
    final writer = await pump(
      tester,
      initial: const RunDraft(type: kTypeTreadmill),
      edit: false,
    );

    expect(find.text('Add a run'), findsOneWidget);
    expect(kind(tester), 'Treadmill');
    expect(find.byTooltip('Delete this run'), findsNothing);

    await tester.enterText(distance, '5');
    await tester.enterText(time, '28:00');
    await tester.pump();
    await tester.tap(find.text('Add run'));
    await tester.pumpAndSettle();

    expect(writer.added.single.type, kTypeTreadmill);
  });

  /// The word chosen for how it felt.
  String? felt(WidgetTester tester) {
    final ChoicePills pills = tester.widget<ChoicePills>(
      find.ancestor(of: find.text('Hard'), matching: find.byType(ChoicePills)),
    );
    final int? chosen = pills.selectedIndex;
    return chosen == null ? null : pills.labels[chosen];
  }

  testWidgets('How it felt takes one answer of the four, and gives it back', (
    tester,
  ) async {
    final writer = await pump(tester);
    await tester.enterText(distance, '5');
    await tester.enterText(time, '28:30');
    await tester.pump();
    expect(find.text('How did it feel? (optional)'), findsOneWidget);
    expect(felt(tester), isNull);

    await tester.tap(find.text('Easy'));
    await tester.pump();
    expect(felt(tester), 'Easy');

    await tester.tap(find.text('All out'));
    await tester.pump();
    expect(felt(tester), 'All out');

    await tester.tap(find.text('All out'));
    await tester.pump();
    expect(felt(tester), isNull, reason: 'tapped again, it clears');

    await tester.tap(find.text('Hard'));
    await tester.pump();
    await tester.tap(find.text('Add run'));
    await tester.pumpAndSettle();
    expect(writer.added.single.rpe, 8);
  });

  testWidgets(
    'an effort the four would not give is kept until one is pressed',
    (tester) async {
      final stored = RunDraft(
        startedAt: DateTime(2026, 9, 30, 8),
        duration: const Duration(minutes: 28),
        distanceMeters: 5000,
        type: kTypeOutdoor,
        rpe: 6,
      );
      var writer = await pump(tester, initial: stored);
      expect(felt(tester), 'Fine');
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(writer.edited.single.rpe, 6);

      writer = await pump(tester, initial: stored);
      await tester.tap(find.text('Easy'));
      await tester.pump();
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(writer.edited.single.rpe, 3);
    },
  );

  testWidgets('a run that would not save says so, and keeps the form', (
    tester,
  ) async {
    final writer = await pump(tester);
    writer.full = true;
    await tester.enterText(distance, '5');
    await tester.enterText(time, '30:00');
    await tester.pumpAndSettle();
    expect(find.text('Could not save that run.'), findsNothing);

    await tester.tap(find.text('Add run'));
    await tester.pumpAndSettle();

    expect(find.text('Could not save that run.'), findsOneWidget);
    expect(writer.added, isEmpty);
    // Nothing typed is lost, and it can be tried again.
    expect(find.text('30:00'), findsOneWidget);
    writer.full = false;
    await tester.tap(find.text('Add run'));
    await tester.pumpAndSettle();
    expect(writer.added, hasLength(1));
  });

  group('deleting', () {
    final stored = RunDraft(
      startedAt: DateTime(2026, 9, 28, 7),
      duration: const Duration(minutes: 30),
      distanceMeters: 5000,
      type: kTypeOutdoor,
    );

    // On a phone, not the tall surface the other tests use: it was first put
    // under Notes, which is below the fold, and nothing here noticed.
    testWidgets('the way to it is on screen without scrolling', (tester) async {
      await pump(tester, initial: stored);
      await tester.binding.setSurfaceSize(const Size(393, 760));
      await tester.pumpAndSettle();

      expect(find.byTooltip('Delete this run').hitTestable(), findsOneWidget);
    });

    testWidgets('asks first, and "Keep it" deletes nothing', (tester) async {
      final writer = await pump(tester, initial: stored);

      await tester.tap(find.byTooltip('Delete this run'));
      await tester.pumpAndSettle();

      expect(find.text('Delete this run?'), findsOneWidget);
      expect(find.textContaining('cannot be undone'), findsOneWidget);

      await tester.tap(find.text('Keep it'));
      await tester.pumpAndSettle();

      expect(writer.deleted, isEmpty);
      expect(find.text('Edit run'), findsOneWidget, reason: 'still here');
    });

    testWidgets('both answers are on screen on a small phone with large text', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pump(tester, initial: stored);
      await tester.binding.setSurfaceSize(const Size(320, 568));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Delete this run'));
      await tester.pumpAndSettle();

      expect(find.text('Delete').hitTestable(), findsOneWidget);
      expect(find.text('Keep it').hitTestable(), findsOneWidget);
    });

    /// Opens the question as a real 320 by 568 phone shows it, in real Inter.
    Future<void> askOnASmallPhone(WidgetTester tester, double scale) async {
      await loadInter();
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = kSmallPhone;
      tester.view.padding = const FakeViewPadding(top: 20);
      addTearDown(tester.view.reset);
      await pump(tester, initial: stored);
      await tester.binding.setSurfaceSize(kSmallPhone);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Delete this run'));
      await tester.pumpAndSettle();
    }

    ScrollPosition words(WidgetTester tester) => tester
        .state<ScrollableState>(
          find.descendant(
            of: find.byType(Dialog),
            matching: find.byType(Scrollable),
          ),
        )
        .position;

    for (final double scale in <double>[1, 1.3, 1.6, 2]) {
      testWidgets('the whole question is read without scrolling at ${scale}x '
          'on a small phone', (tester) async {
        await askOnASmallPhone(tester, scale);

        expect(words(tester).maxScrollExtent, 0);
        expect(find.text('Delete').hitTestable(), findsOneWidget);
        expect(find.text('Keep it').hitTestable(), findsOneWidget);
      });
    }

    testWidgets('text too large to fit shows there is more below', (
      tester,
    ) async {
      await askOnASmallPhone(tester, 3);

      expect(words(tester).extentAfter, greaterThan(0));
      expect(
        tester
            .widget<AnimatedOpacity>(
              find.descendant(
                of: find.descendant(
                  of: find.byType(Dialog),
                  matching: find.byType(ScrollEdgeFade),
                ),
                matching: find.byType(AnimatedOpacity),
              ),
            )
            .opacity,
        1,
      );
      // And a bar that stays, since a fade alone can pass for the end.
      expect(
        tester
            .widget<Scrollbar>(
              find.descendant(
                of: find.byType(Dialog),
                matching: find.byType(Scrollbar),
              ),
            )
            .thumbVisibility,
        isTrue,
      );
      expect(find.text('Delete').hitTestable(), findsOneWidget);
      expect(find.text('Keep it').hitTestable(), findsOneWidget);
    });

    testWidgets('confirmed, it deletes the run and says so to the caller', (
      tester,
    ) async {
      String? popped;
      final writer = await pump(
        tester,
        initial: stored,
        onPopped: (r) => popped = r,
      );

      await tester.tap(find.byTooltip('Delete this run'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(writer.deleted, <String>['run-1']);
      expect(popped, RunFormScreen.deleted);
      expect(find.text('Edit run'), findsNothing);
    });

    testWidgets('with no signal it stays, and says what to do', (tester) async {
      final writer = await pump(tester, initial: stored);
      writer.offline = true;

      await tester.tap(find.byTooltip('Delete this run'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          "Couldn't delete that run. Check your connection and try again.",
        ),
        findsOneWidget,
      );
      expect(find.text('Edit run'), findsOneWidget);
      expect(writer.deleted, isEmpty);
    });
  });
}

class _Writer implements RunWriter {
  final List<RunDraft> added = <RunDraft>[];
  final List<RunDraft> edited = <RunDraft>[];

  /// Set to refuse a save, standing in for a phone with no room left.
  bool full = false;

  @override
  Future<String> add(RunDraft draft) async {
    if (full) throw StateError('no room');
    added.add(draft);
    return 'run-${added.length}';
  }

  @override
  Future<void> edit(String runId, RunDraft draft) async => edited.add(draft);

  @override
  Future<RunDraft?> draftOf(String runId) async => null;

  @override
  Future<int> backfill() async => 0;

  final List<String> deleted = <String>[];

  /// Set to refuse, standing in for a phone with no signal.
  bool offline = false;

  @override
  Future<void> delete(String runId) async {
    if (offline) throw const RunDeleteFailed();
    deleted.add(runId);
  }

  @override
  Future<void> markRace(String runId, RunRace? race) async {}
}
