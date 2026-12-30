import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/voice/domain/voice_choice.dart';

/// The cues are spoken in the best English voice the phone has installed, and
/// in the phone's own where it has nothing better.
///
/// The list is shaped as the speech plugin gives it on an iPhone.
Map<String, String> _voice(
  String name,
  String locale,
  String quality, [
  String? id,
]) => <String, String>{
  'name': name,
  'locale': locale,
  'quality': quality,
  'gender': 'unspecified',
  'identifier': id ?? 'com.apple.voice.$quality.$locale.$name',
};

void main() {
  test('with only the voices a phone ships with, the phone chooses', () {
    final picked = betterVoice(<Object?>[
      _voice('Daniel', 'en-GB', 'default'),
      _voice('Samantha', 'en-US', 'default'),
      // The novelty voices are ordinary quality too, which is why none of
      // this quality is ever picked here.
      _voice('Bells', 'en-US', 'default'),
      _voice('Whisper', 'en-US', 'default'),
    ], region: 'en-GB');

    expect(picked, isNull);
  });

  test('a downloaded voice is used', () {
    final picked = betterVoice(<Object?>[
      _voice('Daniel', 'en-GB', 'default'),
      _voice('Kate', 'en-GB', 'enhanced'),
    ], region: 'en-GB');

    expect(picked?['name'], 'Kate');
    expect(picked?['identifier'], 'com.apple.voice.enhanced.en-GB.Kate');
  });

  test('the best of them, where there are two', () {
    final picked = betterVoice(<Object?>[
      _voice('Kate', 'en-GB', 'enhanced'),
      _voice('Serena', 'en-GB', 'premium'),
    ], region: 'en-GB');

    expect(picked?['name'], 'Serena');
  });

  test('the runner’s own English before a better voice from elsewhere', () {
    final picked = betterVoice(<Object?>[
      _voice('Ava', 'en-US', 'premium'),
      _voice('Kate', 'en-GB', 'enhanced'),
    ], region: 'en_GB');

    expect(picked?['name'], 'Kate');
  });

  test('another English where theirs has nothing better', () {
    final picked = betterVoice(<Object?>[
      _voice('Daniel', 'en-GB', 'default'),
      _voice('Ava', 'en-US', 'premium'),
    ], region: 'en-GB');

    expect(picked?['name'], 'Ava');
  });

  test('never a voice in another language, however good', () {
    final picked = betterVoice(<Object?>[
      _voice('Anna', 'de-DE', 'premium'),
      _voice('Amélie', 'fr-CA', 'enhanced'),
    ], region: 'en-GB');

    expect(picked, isNull);
  });

  test('the same answer whatever order the phone lists them in', () {
    final List<Object?> voices = <Object?>[
      _voice('Stephanie', 'en-GB', 'enhanced'),
      _voice('Kate', 'en-GB', 'enhanced'),
      _voice('Oliver', 'en-GB', 'enhanced'),
    ];

    expect(betterVoice(voices, region: 'en-GB')?['name'], 'Kate');
    expect(
      betterVoice(voices.reversed.toList(), region: 'en-GB')?['name'],
      'Kate',
    );
  });

  test('a list it cannot read is passed over, not tripped on', () {
    final picked = betterVoice(<Object?>[
      null,
      'en-GB',
      <String, Object?>{'name': 'No locale', 'quality': 'premium'},
      <String, Object?>{
        'name': 'No identifier',
        'locale': 'en-GB',
        'quality': 'premium',
        'identifier': '',
      },
      _voice('Kate', 'en-GB', 'enhanced'),
    ], region: 'en-GB');

    expect(picked?['name'], 'Kate');
  });
}
