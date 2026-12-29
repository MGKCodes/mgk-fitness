import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/features/tracking/domain/session.dart';
import 'package:mgk_lift/src/features/tracking/presentation/track_surface.dart';
import 'package:mgk_lift/main.dart';
import 'package:mgk_lift/src/features/home/presentation/lift_shell.dart';
import 'package:mgk_lift/src/features/auth/data/fake_auth.dart';
import 'package:mgk_lift/src/features/auth/presentation/sign_in_screen.dart';
import 'package:mgk_lift/src/features/auth/domain/account.dart';
import 'package:mgk_lift/src/features/coaching/data/supabase_coach.dart';
import 'package:mgk_lift/src/features/coaching/presentation/coach_screen.dart';
import 'package:mgk_lift/src/features/entitlement/domain/entitlement.dart';
import 'package:mgk_lift/src/features/purchases/domain/purchases.dart';
import 'package:mgk_lift/src/features/purchases/presentation/sales_screen.dart';
import 'package:mgk_ui/mgk_ui.dart';

import 'support/shell_tabs.dart';

void main() {
  trackContentTests();
  testWidgets('the shell opens on Today and takes its theme from mgk_ui', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MgkLiftApp());

    // The date is over the photograph, since the black word under it says what
    // today is for. Small labels and the day's name are drawn in capitals.
    expect(find.text('LIFT'), findsOneWidget);
    expect(
      find.textContaining(
        RegExp(r'^(MON|TUE|WED|THU|FRI|SAT|SUN) \d{1,2} [A-Z]{3}$'),
      ),
      findsOneWidget,
    );
    expect(find.text('Ready when you are.'), findsOneWidget);

    // The font is the trap worth guarding: mgk_ui ships Inter as a package
    // font, so the family is `packages/mgk_ui/Inter`. Writing the bare string
    // 'Inter' resolves to nothing and falls back to the platform default —
    // wrong in a way only visible by eye, never by a crash.
    final BuildContext context = tester.element(
      find.text('Ready when you are.'),
    );
    expect(
      Theme.of(context).textTheme.bodyMedium?.fontFamily,
      AppTheme.fontFamily,
    );
    expect(AppTheme.fontFamily, 'packages/mgk_ui/Inter');
  });

  testWidgets('the three surfaces are reachable from the bar', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MgkLiftApp());

    await tester.tap(find.text('Plan'));
    await tester.pumpAndSettle();
    expect(find.text('TRAIN WITH A COACH'), findsOneWidget);

    await tester.tap(find.text('You'));
    await tester.pumpAndSettle();
    // With no log, You holds its figures open and says what will build
    // there, as Run's does, rather than showing blocks reading zero.
    expect(
      find.textContaining('Log your first session and your totals'),
      findsOneWidget,
    );

    await tester.tap(find.text('Today'));
    await tester.pumpAndSettle();
    expect(find.text('Ready when you are.'), findsOneWidget);
  });

  testWidgets('the Coach tab is absent until a coach exists', (
    WidgetTester tester,
  ) async {
    // The rule Run established: absent rather than inert. A tab that cannot
    // open anything is worse than no tab, so this is asserted rather than left
    // to reviewer memory.
    await tester.pumpWidget(const MaterialApp(home: LiftShell()));
    expect(shellTab('Coach'), findsNothing);

    await tester.pumpWidget(MaterialApp(home: LiftShell(coach: FakeCoach())));
    await tester.pumpAndSettle();
    expect(shellTab('Coach'), findsOneWidget);
  });

  testWidgets('the bar floats and shares its component with Run', (
    WidgetTester tester,
  ) async {
    // Both apps hand-wrote the same `NavigationBar` until 2026-09-08 and
    // neither knew the other had drifted. It floats (ADR-0033), so it does not
    // reserve its own height and the shell reserves for it instead — which is
    // why the Scaffold slot being empty is worth asserting.
    await tester.pumpWidget(const MaterialApp(home: LiftShell()));
    await tester.pumpAndSettle();

    expect(find.byType(IconTabBar), findsOneWidget);
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold).first).bottomNavigationBar,
      isNull,
    );
  });

  testWidgets('no mark floats over any tab', (WidgetTester tester) async {
    // It covered the last row of whatever was under it. The coach is a tab,
    // one tap from each of the others (decision 0013).
    await tester.pumpWidget(MaterialApp(home: LiftShell(coach: FakeCoach())));
    await tester.pumpAndSettle();

    for (final String tab in <String>['Plan', 'Coach', 'You', 'Today']) {
      await openTab(tester, tab);
      expect(find.byType(CoachButton), findsNothing, reason: 'on $tab');
      expect(shellTab('Coach'), findsOneWidget, reason: 'on $tab');
    }
  });

  testWidgets('the tab is the conversation when the account can use it', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: LiftShell(
          coach: FakeCoach(),
          auth: FakeAuth(
            account: const Account(id: 'u', email: 'a@b.com'),
          ),
          isEntitled: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await askForTheCoach(tester);
    expect(find.byType(CoachScreen), findsOneWidget);
  });

  testWidgets('signed out, the door asks for an account before a message', (
    WidgetTester tester,
  ) async {
    // Sending first and being refused afterwards means the lifter typed
    // something for nothing, and the refusal lands on a screen with no route
    // to the thing that would fix it.
    await tester.pumpWidget(
      MaterialApp(
        home: LiftShell(coach: FakeCoach(), auth: FakeAuth()),
      ),
    );
    await tester.pumpAndSettle();

    await askForTheCoach(tester);

    expect(find.byType(CoachScreen), findsNothing);
    expect(find.byType(SignInScreen), findsOneWidget);
  });

  for (final signedIn in <bool>[false, true]) {
    testWidgets(
      'unsubscribed and ${signedIn ? 'signed in' : 'signed out'}, the door '
      'opens the sales screen (R6)',
      (WidgetTester tester) async {
        // Nothing on the coach is free. One screen sells, from every door.
        await tester.pumpWidget(
          MaterialApp(
            home: LiftShell(
              coach: FakeCoach(),
              auth: FakeAuth(
                account: signedIn
                    ? const Account(id: 'u', email: 'a@b.com')
                    : null,
              ),
              entitlements: EntitlementGate(
                source: FakeEntitlements(Entitlement.none),
              ),
              purchases: FakePurchases(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await askForTheCoach(tester);

        expect(find.byType(SalesScreen), findsOneWidget);
        expect(find.byType(CoachScreen), findsNothing);
        expect(find.byType(SignInScreen), findsNothing);
      },
    );
  }

  testWidgets('on the free tier the door goes to the offer, not a refusal', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: LiftShell(
          coach: FakeCoach(),
          auth: FakeAuth(
            account: const Account(id: 'u', email: 'a@b.com'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await askForTheCoach(tester);

    expect(find.byType(CoachScreen), findsNothing);
    expect(find.text('TRAIN WITH A COACH'), findsOneWidget);
  });
}

/// Item 5: Track used to tell a lifter nothing they did not already know.
void trackContentTests() {
  Session finished(String name, DateTime at, {int sets = 3}) => Session(
    id: 'x$name${at.day}',
    name: name,
    startedAt: at,
    endedAt: at.add(const Duration(hours: 1)),
    exercises: <SessionExercise>[
      SessionExercise(
        id: 'e$name',
        name: 'Barbell Bench Press',
        orderIndex: 0,
        sets: <SessionSet>[
          for (var i = 0; i < sets; i++)
            SessionSet(
              id: 's$name$i',
              setNumber: i + 1,
              reps: 5,
              weightKg: 80,
              isCompleted: true,
            ),
        ],
      ),
    ],
  );

  testWidgets('an interrupted session says what it was, not just that it is', (
    WidgetTester tester,
  ) async {
    // A different button label was not enough. This is the one state where the
    // lifter has genuinely lost their place.
    final now = DateTime(2026, 8, 12, 18);
    await tester.pumpWidget(
      MaterialApp(
        home: TrackSurface(
          today: now,
          openSession: Session(
            id: 'open',
            name: 'Push',
            startedAt: now.subtract(const Duration(days: 1)),
            exercises: <SessionExercise>[
              SessionExercise(
                id: 'e',
                name: 'Barbell Bench Press',
                orderIndex: 0,
                sets: <SessionSet>[
                  SessionSet(id: 's1', setNumber: 1, isCompleted: true),
                  SessionSet(id: 's2', setNumber: 2),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The headline is the session's own name, and the line under it says
    // how far in and since when.
    expect(find.text('PUSH'), findsOneWidget);
    expect(find.textContaining('1 set in'), findsOneWidget);
    expect(find.textContaining('Left open yesterday'), findsOneWidget);
    expect(find.text('RESUME SESSION'), findsOneWidget);
  });

  testWidgets('it reports recent training rather than nothing', (
    WidgetTester tester,
  ) async {
    final now = DateTime(2026, 8, 12);
    await tester.pumpWidget(
      MaterialApp(
        home: TrackSurface(
          today: now,
          log: <Session>[
            finished('Push', DateTime(2026, 8, 10)),
            finished('Pull', DateTime(2026, 8, 11)),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The week as sessions and time in the gym (TR4), and the last session
    // under it. Streak, volume and the rest are Profile's.
    expect(find.text('THIS WEEK'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('2h 00m'), findsOneWidget);
    expect(find.text('LAST SESSION'), findsOneWidget);
    expect(find.text('WEEK STREAK'), findsNothing);
  });

  testWidgets('an empty log says None rather than zeroes', (
    WidgetTester tester,
  ) async {
    // Noughts on day one are worse than nothing: they read as a scoreboard
    // somebody is already losing. The week is still drawn, as Run draws it,
    // because a front page of one card and empty space was the other failure.
    await tester.pumpWidget(
      MaterialApp(home: TrackSurface(today: DateTime(2026, 8, 12))),
    );
    await tester.pumpAndSettle();
    expect(find.text('THIS WEEK'), findsOneWidget);
    expect(find.text('0'), findsNothing);
    // In words, as You says it: a dash was read as a figure missing.
    expect(find.text('None'), findsNWidgets(2));
    expect(find.text('—'), findsNothing);
  });
}
