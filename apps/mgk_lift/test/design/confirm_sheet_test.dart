import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_lift/src/design/design.dart';
import 'package:mgk_lift/src/features/photos/presentation/photo_sheets.dart';
import 'package:mgk_ui/mgk_ui.dart';

import '../tracking/phone_sizes.dart';
import '../tracking/session_driver.dart';

/// Opens [ask] from a button and keeps what each opening gives back.
Future<List<Object?>> _open(
  WidgetTester tester,
  Future<Object?> Function(BuildContext) ask, {
  Size size = const Size(393, 852),
  double text = 1,
}) async {
  final given = <Object?>[];
  await pumpPhone(
    tester,
    Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () async => given.add(await ask(context)),
          child: const Text('open'),
        ),
      ),
    ),
    size: size,
    text: text,
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return given;
}

Future<String?> _three(BuildContext context) => showConfirmSheet<String>(
  context: context,
  question: 'Wednesday upper body is still open',
  explanation:
      'Resume it, or discard it and start Push? Discarding drops every set '
      "you have logged in it, and it can't be undone.",
  choices: const <ConfirmChoice<String>>[
    ConfirmChoice<String>.main('Resume it', 'resume'),
    ConfirmChoice<String>.danger(
      'Discard it',
      'discard',
      said: 'Discard it and start Push',
    ),
    ConfirmChoice<String>('Cancel', null),
  ],
);

void main() {
  for (final (label, value) in const <(String, String?)>[
    ('Resume it', 'resume'),
    ('Discard it', 'discard'),
    ('Cancel', null),
  ]) {
    testWidgets('$label gives back $value', (tester) async {
      final given = await _open(tester, _three);
      await tester.tap(slab(label));
      await tester.pumpAndSettle();
      expect(given, <Object?>[value]);
    });
  }

  group('dismissed, it gives back nothing', () {
    for (final (name, dismiss)
        in <(String, Future<void> Function(WidgetTester))>[
          ('by the ground above it', (t) => t.tapAt(const Offset(200, 40))),
          ('by the back gesture', (t) => t.binding.handlePopRoute()),
          (
            'by pulling it down',
            (t) =>
                t.fling(find.byType(SheetHandle), const Offset(0, 500), 2000),
          ),
        ]) {
      testWidgets(name, (tester) async {
        final given = await _open(tester, _three);
        await dismiss(tester);
        await tester.pumpAndSettle();
        expect(given, <Object?>[null]);
      });
    }
  });

  for (final phone in <({String name, Size size, double text})>[
    ...kTightPhones,
    (name: 'a small phone on its side', size: const Size(568, 320), text: 2),
  ]) {
    testWidgets('every answer can be pressed at ${phone.name}', (tester) async {
      await _open(tester, _three, size: phone.size, text: phone.text);
      expect(tester.takeException(), isNull);
      for (final label in <String>['Resume it', 'Discard it', 'Cancel']) {
        if (phone.size.height < 480) await tester.ensureVisible(slab(label));
        await tester.pumpAndSettle();
        expect(slab(label).hitTestable(), findsOneWidget, reason: label);
      }
    });
  }

  testWidgets('a screen reader hears what the red answer does', (tester) async {
    final semantics = tester.ensureSemantics();
    await _open(tester, _three);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Discard it and start Push')),
      isSemantics(isButton: true, hasTapAction: true),
    );
    expect(
      tester.getSemantics(
        find.bySemanticsLabel('Wednesday upper body is still open'),
      ),
      isSemantics(isHeader: true),
    );
    semantics.dispose();
  });

  testWidgets('deleting a photo: Keep it is false, Delete is true', (
    tester,
  ) async {
    final given = await _open(tester, confirmPhotoDelete);
    expect(find.text('Delete this photo?'), findsOneWidget);
    await tester.tap(slab('Keep it'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(slab('Delete'));
    await tester.pumpAndSettle();
    expect(given, <Object?>[false, true]);
  });
}
