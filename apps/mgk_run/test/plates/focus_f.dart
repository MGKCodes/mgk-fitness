/// **The ring a keyboard shows** (F18): on a filled and a quiet button, a row,
/// a tab and a dialog's answers. Touch never shows it.
///
/// Regenerate with:
///
///     flutter test test/plates/focus_f.dart
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/settings/presentation/backup_consent_prompt.dart';
import 'package:mgk_run/src/features/settings/presentation/settings_pieces.dart';
import 'package:mgk_ui/mgk_ui.dart';

import 'plate.dart';

/// Every shape the ring takes on one page. Tab walks them top to bottom.
class _Pieces extends StatelessWidget {
  const _Pieces();

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.ground,
    body: SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: settingsSide,
            child: Column(
              children: <Widget>[
                PillButton(label: 'Start', onPressed: () {}),
                const SizedBox(height: AppSpacing.md),
                PillButton(
                  label: 'Not today',
                  kind: PillButtonKind.quiet,
                  onPressed: () {},
                ),
                const SizedBox(height: AppSpacing.xl),
              ],
            ),
          ),
          SettingsSection(
            title: 'Units',
            rows: <RuledRow>[
              settingsRow('Distance', value: 'Kilometres', onTap: () {}),
              settingsRow('Voice', value: 'On', onTap: () {}),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),
          Padding(
            padding: settingsSide,
            child: Column(
              children: <Widget>[
                ChoicePills(
                  labels: const <String>['Easy', 'Fine', 'Hard'],
                  selectedIndex: 1,
                  onSelected: (_) {},
                ),
                const SizedBox(height: AppSpacing.xl),
                CoachBar(
                  line: 'You kept Tuesday easy, so this is on.',
                  onTap: () {},
                ),
              ],
            ),
          ),
          const Spacer(),
          IconTabBar(
            selectedIndex: 0,
            onSelected: (_) {},
            destinations: const <NavPillDestination>[
              NavPillDestination(
                icon: Icons.home_outlined,
                selectedIcon: Icons.home_outlined,
                label: 'Today',
              ),
              NavPillDestination(
                icon: Icons.calendar_month_outlined,
                selectedIcon: Icons.calendar_month_outlined,
                label: 'Plan',
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

void main() {
  Future<void> tabs(WidgetTester tester, int count) async {
    for (int i = 0; i < count; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 700));
  }

  const Map<String, int> stops = <String, int>{
    'none': 0,
    'pill': 1,
    'pill-quiet': 2,
    'row': 3,
    'choice': 6,
    'coach': 8,
    'tab': 10,
  };
  stops.forEach((String name, int count) {
    testWidgets('focus-f-$name', (tester) async {
      await plate(
        tester,
        'focus-f-$name',
        const _Pieces(),
        pixelRatio: 2,
        drive: (tester) => tabs(tester, count),
      );
    });
  });

  for (final (String name, int count) in <(String, int)>[
    ('yes', 1),
    ('no', 2),
  ]) {
    testWidgets('focus-f-dialog-$name', (tester) async {
      await plate(
        tester,
        'focus-f-dialog-$name',
        Builder(
          builder: (BuildContext context) => Scaffold(
            backgroundColor: AppColors.ground,
            body: Center(
              child: TextButton(
                onPressed: () => askBackupConsent(context),
                child: const Text('ask'),
              ),
            ),
          ),
        ),
        pixelRatio: 2,
        drive: (tester) async {
          await tester.tap(find.text('ask'));
          await tester.pumpAndSettle();
          await tabs(tester, count);
        },
      );
    });
  }
}
