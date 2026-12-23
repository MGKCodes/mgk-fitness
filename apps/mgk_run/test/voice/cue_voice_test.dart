import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/voice/domain/run_speaker.dart';
import 'package:mgk_run/src/features/voice/presentation/cue_voice.dart';

import '../support/fake_speaker.dart';

/// One line at a time, and nothing a speaker does gets out.
void main() {
  // `testWidgets` for its clock, which the waits are counted on.
  testWidgets('a newer line takes the place of one that waits', (tester) async {
    final FakeSpeaker phone = FakeSpeaker()..holding = true;
    final CueVoice voice = CueVoice(phone)
      ..say('one')
      ..say('two')
      ..say('three');
    await tester.pump();
    expect(phone.said, <String>['one']);
    phone.finish();
    await tester.pump();
    expect(phone.said, <String>['one', 'three']);
    phone.finish();
    await tester.pump();
    expect(phone.said, hasLength(2));
    voice.close();
  });

  testWidgets('an answer to a press cuts off what is being said', (
    tester,
  ) async {
    final FakeSpeaker phone = FakeSpeaker()..holding = true;
    final CueVoice voice = CueVoice(phone)..say('one');
    await tester.pump();
    voice.say('Paused.', now: true);
    await tester.pump();
    expect(phone.stops, 1);
    expect(phone.said, <String>['one', 'Paused.']);
    voice.close();
    await tester.pump();
  });

  testWidgets('a line that waited too long is dropped', (tester) async {
    final FakeSpeaker phone = FakeSpeaker()..holding = true;
    final CueVoice voice = CueVoice(phone)
      ..say('one')
      ..say('Ten seconds.');
    await tester.pump(kLineWaits);
    phone.finish();
    await tester.pump();
    expect(phone.said, <String>['one']);
    voice.close();
  });

  testWidgets('closed, it stops at once and says nothing more', (tester) async {
    final FakeSpeaker phone = FakeSpeaker()..holding = true;
    final CueVoice voice = CueVoice(phone)
      ..say('one')
      ..say('two')
      ..close();
    await tester.pump();
    voice.say('three');
    await tester.pump();
    expect(phone.said, <String>['one']);
    expect(phone.stops, 1);
  });

  testWidgets('a speaker that never answers costs one line, not the rest', (
    tester,
  ) async {
    final _Hangs phone = _Hangs();
    final CueVoice voice = CueVoice(phone)..say('one');
    await tester.pump(kLineLimit);
    voice.say('two');
    await tester.pump();
    expect(phone.said, <String>['one', 'two']);
    voice.close();
    await tester.pump(kLineLimit);
  });

  for (final bool later in <bool>[false, true]) {
    testWidgets('one that throws ${later ? 'later' : 'at once'} is dropped', (
      tester,
    ) async {
      final _Throws phone = _Throws(later: later);
      final CueVoice voice = CueVoice(phone)..say('one');
      await tester.pump();
      voice.say('two', now: true);
      await tester.pump();
      voice.close();
      await tester.pump();
      expect(phone.asked, 2);
    });
  }
}

class _Hangs implements RunSpeaker {
  final List<String> said = <String>[];
  @override
  Future<void> speak(String line) {
    said.add(line);
    return Completer<void>().future;
  }

  @override
  Future<void> stop() => Completer<void>().future;
}

class _Throws implements RunSpeaker {
  _Throws({required this.later});
  final bool later;
  int asked = 0;

  @override
  Future<void> speak(String line) {
    asked++;
    if (later) return Future<void>.error(StateError('no voice'));
    throw StateError('no voice');
  }

  @override
  Future<void> stop() => throw StateError('no voice');
}
