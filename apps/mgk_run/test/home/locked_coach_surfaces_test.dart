import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/preview/fake_auth_repository.dart';
import 'package:mgk_run/src/core/database/app_database.dart';
import 'package:mgk_run/src/features/coaching/data/coach_client.dart';
import 'package:mgk_run/src/features/coaching/domain/coach_access.dart';
import 'package:mgk_run/src/features/coaching/presentation/coach_conversation.dart';
import 'package:mgk_run/src/features/coaching/presentation/coach_gate_sheet.dart';
import 'package:mgk_run/src/features/home/presentation/home_shell.dart';
import 'package:mgk_run/src/features/recording/domain/run_summary.dart';
import 'package:mgk_ui/mgk_ui.dart';

/// A coach that is present but never asked anything.
///
/// Required rather than incidental: the reveal is mounted behind
/// `if (_chat != null)`, so a shell with no coach seam draws no mark at all —
/// which is correct (a build that cannot coach must not advertise coaching) and
/// would make every assertion below pass for the wrong reason. Production wires
/// `CoachService`, which implements this, for free and paying runners alike;
/// the tier is enforced at the Edge Function and drawn from `_access`.
class _SilentChat implements CoachChatClient {
  @override
  Future<ChatTurn> chat({
    required String brief,
    required List<ChatMessage> history,
    required String message,
  }) async => const ChatTurn(reply: '');
}

/// The two surfaces that gave the coach's reading away for free.
///
/// Both are computed in Dart, so both cost nothing to produce and neither was
/// gated: the coach's mark sat silent on Home with no way to learn what it was
/// (it is a tab now, and the tab says),
/// and Profile's standing card told a free runner where their training stood —
/// which is the *reading* `coach_access.dart` says the subscription buys.
///
/// Asserted through the real [HomeShell] rather than against the two widgets,
/// for the reason this release has now paid for four times: a widget cannot
/// test the argument its caller declined to pass, and every one of those four
/// defects was a correct widget wired to nothing. So the tier is pinned on the
/// shell and the assertions are made on what a runner would actually see.
void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  /// A shell with one run behind it, at a pinned tier.
  ///
  /// One run rather than none: `TrainingStanding` needs something to read, and
  /// an empty log produces the "nothing yet" standing, which would let the
  /// locked assertions pass for the wrong reason.
  Widget shellAt(CoachAccess access) => MaterialApp(
    theme: AppTheme.dark,
    home: HomeShell(
      auth: FakeAuthRepository(signedIn: true, email: 'dev@mgkcodes.com'),
      access: access,
      chatClient: _SilentChat(),
      historySource: () async => <RunSummary>[
        RunSummary(
          startedAt: DateTime.now().subtract(const Duration(days: 2)),
          duration: const Duration(minutes: 41, seconds: 8),
          distanceMeters: 7400,
        ),
      ],
    ),
  );

  group('the Coach tab says what it is', () {
    testWidgets('a free runner is told the coach costs money', (tester) async {
      await tester.pumpWidget(shellAt(CoachAccess.free));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Coach'));
      await tester.pumpAndSettle();

      expect(
        find.text(CoachGateSheet.title),
        findsOneWidget,
        reason: 'the tab is the door, and a door says what is behind it',
      );
      expect(find.byType(CoachConversation), findsNothing);
    });

    testWidgets('a subscriber is not sold what they already bought', (
      tester,
    ) async {
      await tester.pumpWidget(shellAt(CoachAccess.subscribed));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Coach'));
      await tester.pumpAndSettle();

      expect(
        find.text(CoachGateSheet.title),
        findsNothing,
        reason: 'the door must never reach somebody who has paid',
      );
    });

    testWidgets('and its reading is flagged only to somebody who bought it', (
      tester,
    ) async {
      // `_note` is worked out on the phone from the run log, so it exists for
      // everybody. The mark that says there is one is the coach's voice.
      bool marked() => tester
          .widget<IconTabBar>(find.byType(IconTabBar))
          .unread
          .contains(HomeTabs.coach);

      await tester.pumpWidget(shellAt(CoachAccess.free));
      await tester.pumpAndSettle();
      expect(marked(), isFalse);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(shellAt(CoachAccess.subscribed));
      await tester.pumpAndSettle();
      expect(marked(), isTrue);
    });
  });

  group("Profile's standing is the paid reading", () {
    /// The locked copy, from the screen that owns it. Matched on the headline
    /// rather than the whole card so a wording change is one edit.
    const locked = 'Your coach reads your training.';

    testWidgets('a free runner gets the door, not the reading', (tester) async {
      await tester.pumpWidget(shellAt(CoachAccess.free));
      await tester.pumpAndSettle();
      await tester.tap(find.text('You'));
      await tester.pumpAndSettle();

      expect(
        find.text(locked),
        findsOneWidget,
        reason: 'the card stays as a door — removing it hides the paywall',
      );
      // The card's own heading survives, because the card does.
      expect(find.text('Your coach'), findsOneWidget);
    });

    testWidgets('a subscriber gets the reading', (tester) async {
      await tester.pumpWidget(shellAt(CoachAccess.subscribed));
      await tester.pumpAndSettle();
      await tester.tap(find.text('You'));
      await tester.pumpAndSettle();

      expect(
        find.text(locked),
        findsNothing,
        reason: 'a paying runner must get their standing, not an offer',
      );
      expect(find.text('Your coach'), findsOneWidget);
    });
  });
}
