import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/preview/fake_auth_repository.dart';
import 'package:mgk_run/src/features/coaching/domain/ai_consent.dart';
import 'package:mgk_run/src/features/home/presentation/home_shell.dart';
import 'package:mgk_run/src/features/legal/domain/disclaimer_store.dart';
import 'package:mgk_run/src/features/recording/presentation/recording_screen.dart';
import 'package:mgk_run/src/features/recording/presentation/run_start_screen.dart';
import 'package:mgk_run/src/features/settings/domain/unit_settings.dart';
import 'package:mgk_run/src/features/settings/presentation/settings_screen.dart';
import 'package:mgk_run/src/features/voice/data/file_voice_setting.dart';
import 'package:mgk_run/src/features/voice/domain/cue_words.dart';
import 'package:mgk_run/src/features/voice/domain/run_speaker.dart';
import 'package:mgk_run/src/features/voice/domain/voice_setting.dart';
import 'package:mgk_ui/mgk_ui.dart';
import 'package:mgk_units/mgk_units.dart';

import '../recording/support/live_run.dart';
import '../support/fake_speaker.dart';

/// One switch, in two places, off until it is turned on, and remembered.
void main() {
  Future<LiveRun> openStart(
    WidgetTester tester, {
    RunSpeaker? speaker,
    VoiceSetting? setting,
  }) async {
    await tester.binding.setSurfaceSize(const Size(420, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final LiveRun run = LiveRun();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: HomeShell(
          aiConsent: InMemoryAiConsentStore.granted(),
          disclaimer: InMemoryDisclaimerStore(acknowledged: true),
          auth: FakeAuthRepository(signedIn: true, email: 'sam@example.com'),
          recorderFactory: () => run,
          speaker: speaker,
          voiceSetting: setting,
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Record a run'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(RunStartScreen), findsOneWidget);
    return run;
  }

  Future<RecordingScreen> theRun(WidgetTester tester) async {
    await tester.tap(find.text('Start'));
    for (int i = 0; i < 5; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    return tester.widget<RecordingScreen>(find.byType(RecordingScreen));
  }

  testWidgets('off unless it is turned on', (tester) async {
    final LiveRun run = await openStart(tester, speaker: FakeSpeaker());
    expect(find.text('Cues off'), findsOneWidget);
    expect((await theRun(tester)).spokenCues, isFalse);
    await run.stop();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('turned on at the start: heard, kept, and given to the run', (
    tester,
  ) async {
    final FakeSpeaker phone = FakeSpeaker();
    final InMemoryVoiceSetting setting = InMemoryVoiceSetting();
    final LiveRun run = await openStart(
      tester,
      speaker: phone,
      setting: setting,
    );
    await tester.tap(find.text('Cues off'));
    await tester.pump();
    expect(find.text('Cues on'), findsOneWidget);
    expect(phone.said, <String>[CueWords.on]);
    expect(setting.on, isTrue);
    final RecordingScreen screen = await theRun(tester);
    expect(screen.spokenCues, isTrue);
    expect(screen.speaker, same(phone));
    await run.stop();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('remembered from last time, and turned off again', (
    tester,
  ) async {
    final FakeSpeaker phone = FakeSpeaker();
    final InMemoryVoiceSetting setting = InMemoryVoiceSetting(on: true);
    final LiveRun run = await openStart(
      tester,
      speaker: phone,
      setting: setting,
    );
    await tester.tap(find.text('Cues on'));
    await tester.pump();
    expect(setting.on, isFalse);
    expect(phone.said, isEmpty);
    expect((await theRun(tester)).spokenCues, isFalse);
    await run.stop();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('turned during a run, it is the same setting', (tester) async {
    final FakeSpeaker phone = FakeSpeaker();
    final InMemoryVoiceSetting setting = InMemoryVoiceSetting(on: true);
    final LiveRun run = await openStart(
      tester,
      speaker: phone,
      setting: setting,
    );
    final RecordingScreen screen = await theRun(tester);
    final int said = phone.said.length;
    screen.onSpokenCues!(false);
    expect(setting.on, isFalse);
    screen.onSpokenCues!(true);
    expect(setting.on, isTrue);
    // The run answers in its own voice, so the shell says nothing over it.
    expect(phone.said, hasLength(said));
    await run.stop();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('not offered where there is no voice', (tester) async {
    await openStart(tester);
    expect(find.textContaining('Cues'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a screen reader is told what it is and which way it is', (
    tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await openStart(tester, speaker: FakeSpeaker());
    expect(
      tester.getSemantics(find.bySemanticsLabel('Spoken cues')),
      isSemantics(
        label: 'Spoken cues',
        isButton: true,
        hasToggledState: true,
        isToggled: false,
        hasTapAction: true,
      ),
    );
    handle.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('and in Settings', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final List<bool> asked = <bool>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: SettingsScreen(
          unit: UnitSystem.metric,
          settings: InMemoryUnitSettings(),
          auth: FakeAuthRepository(signedIn: true, email: 'sam@example.com'),
          onSpokenCues: asked.add,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Spoken cues'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('On'));
    await tester.pumpAndSettle();
    expect(asked, <bool>[true]);
    expect(find.text('On'), findsOneWidget);
  });

  for (final (UnitSystem unit, String said, String unsaid)
      in <(UnitSystem, String, String)>[
        (UnitSystem.metric, 'each kilometre on other runs', 'mile'),
        (UnitSystem.imperial, 'each mile on other runs', 'kilometre'),
      ]) {
    testWidgets('the sheet names the unit they run in: ${unit.name}', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: SettingsScreen(
            unit: unit,
            settings: InMemoryUnitSettings(),
            auth: FakeAuthRepository(signedIn: true, email: 'sam@example.com'),
            onSpokenCues: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Spoken cues'));
      await tester.pumpAndSettle();
      expect(find.textContaining(said), findsOneWidget);
      expect(find.textContaining(unsaid), findsNothing);
    });
  }

  group('kept in a file', () {
    late Directory folder;
    setUp(() => folder = Directory.systemTemp.createTempSync('cues'));
    tearDown(() => folder.deleteSync(recursive: true));
    FileVoiceSetting setting() =>
        FileVoiceSetting(directory: () async => folder);

    test('off to begin with, and then whatever it was left at', () async {
      expect(await setting().read(), isFalse);
      await setting().write(true);
      expect(await setting().read(), isTrue);
      await setting().write(false);
      expect(await setting().read(), isFalse);
    });

    test('off, and no error, where there is nowhere to keep it', () async {
      final FileVoiceSetting nowhere = FileVoiceSetting(
        directory: () async => throw const FileSystemException('none'),
      );
      await nowhere.write(true);
      expect(await nowhere.read(), isFalse);
    });
  });

  test('one file knows the speech plugin', () {
    final Iterable<String> who = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .where((f) => f.readAsStringSync().contains('package:flutter_tts'))
        .map((f) => f.uri.pathSegments.last);
    expect(who, <String>['plugin_run_speaker.dart']);
  });
}
