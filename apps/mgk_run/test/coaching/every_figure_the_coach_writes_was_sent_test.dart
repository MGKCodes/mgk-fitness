import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/domain/figure_check.dart';
import 'package:mgk_run/src/features/coaching/domain/screen_words.dart';

/// **A figure the app did not send is a figure that was made up**, and it would
/// sit on a runner's own screen looking like the rest of them. The server says
/// so and does not look, so this is the only thing in the way.
void main() {
  bool passes(String answer, String sent) =>
      figuresWereSent(sent: <String>[sent], answer: <String>[answer]);

  const run =
      'They ran 8 km in 44:08 at 5:31 /km. First half 5:40 /km, second half '
      '5:22 /km.';
  const splits =
      'Its splits, each 1 km and given as pace per kilometre, were 5:44, 5:41, '
      '5:39, 5:36, 5:30, 5:24, 5:19 and 5:15.';
  const effort = 'They put the effort at 4 out of 10.';
  const threshold =
      'Threshold run, 10 km. 2 km easy to warm up, then 5 × 1 km at 4:33 to '
      '4:43 /km, and 90 seconds of jogging after each, then 1.5 km easy to '
      'cool down.';
  const week =
      'They are in week 4 of 12 of a 21.1 km block. This is a build week of '
      'about 34 km. They have run 8 km this week, and 26 km is still set.';

  group('words with no figure in them pass', () {
    for (final answer in <String>[
      'You come to this one rested, so hold the first rep back and let the '
          'last be the quickest.',
      'You finished faster than you started.',
      'Once you are warm, let it come to you.',
      'Keep the easy one easy.',
      'No one has to rush this one.',
      'Seconds matter less than an even start.',
      'You’ve earned a quiet day — take it.',
      'You may march on at your own pace.',
    ]) {
      test(answer, () => expect(passes(answer, run), isTrue));
    }
  });

  group('a figure that was sent passes', () {
    for (final (answer, sent) in <(String, String)>[
      ('You ran 8 km in 44:08.', run),
      ('You held 5:31 /km.', run),
      ('You held 5:31/km.', run),
      ('You held 5:31 per kilometre.', run),
      ('You held 5:31 a kilometre.', run),
      ('You held 5:31 min/km.', run),
      ('That is 8km done.', run),
      ('That is 8 kilometres done.', run),
      ('That is eight kilometres done.', run),
      ('An 8-kilometre run.', run),
      ('An 8K.', run),
      ('It took 44:08 minutes.', run),
      ('The second half was 5:22 /km.', run),
      ('Your last split was 5:15 /km, against 5:44 /km for the first.', splits),
      ('From 5:44 to 5:15 /km.', splits),
      ('A 4 out of 10 is what easy feels like.', effort),
      ('Four out of ten is what easy feels like.', effort),
      ('You put it at 4/10.', effort),
      ('Hold 4:33 to 4:43 /km.', threshold),
      ('Take the 90 seconds.', threshold),
      ('Take the 90-second jogs.', threshold),
      ('Take the ninety seconds.', threshold),
      ('The 5 × 1 km is the point of it.', threshold),
      ('The 5x1km is the point of it.', threshold),
      ('The last 1.5 km is easy.', threshold),
      ('This is a build week with 26 km still set.', week),
      ('Week 4 of 12 is a build week.', week),
      ('You are in week 4.', week),
      ('Since 21 December.', 'They last ran on Monday 21 December.'),
      ('Since 21st December.', 'They last ran on Monday 21 December.'),
      ('Since the 21st of December.', 'They last ran on Monday 21 December.'),
      ('Since December 21.', 'They last ran on Monday 21 December.'),
      ('From 14 to 20 December.', 'From 14 to 20 December.'),
      ('You ran 1,200 m.', 'They ran 1200 m.'),
      ('You ran 1200 m.', 'They ran 1,200 m.'),
      ('Twenty-five minutes.', 'They ran for 25 minutes.'),
      ('Your two runs that day.', 'Their two runs that day come to 10 km.'),
      ('A half marathon.', 'They are aiming at a half marathon.'),
      ('You ran 3.1 miles.', 'They ran 3.1 mi.'),
      ('You ran 34 km a week.', 'They run 34 km a week.'),
      ('Fifty percent.', 'That is 50% of it.'),
    ]) {
      test('"$answer"', () => expect(passes(answer, sent), isTrue));
    }
  });

  group('a figure that was not sent drops the answer', () {
    for (final (answer, sent) in <(String, String)>[
      // The contract's own list, against text that holds none of them.
      ('That was a good 5K.', run),
      ('That is 50% of the week.', run),
      ('You ran 13km.', run),
      ('Rep 3 of 4 was the best.', threshold),
      ('Your best since 21 December.', run),
      // A whole number is not given by a part of another.
      ('You ran 5 km.', run),
      ('You held 5 /km.', run),
      ('You ran 31 minutes.', run),
      ('You ran 1 km.', 'They ran 21.1 km.'),
      ('You ran 21 km.', 'They ran 21.1 km.'),
      ('You ran 8.0 km.', run),
      ('You held 5:3 /km.', run),
      ('You held 5:32 /km.', run),
      ('It took 44:80.', run),
      ('It took 1:44:08.', run),
      // A sum the model did for itself.
      ('Your second half was 18 seconds quicker.', run),
      ('You have 26 km to go.', run),
      // True, and dropped: the unit is too far from the 8 to be sure of.
      ('8 of the 34 km are done.', 'They ran 8 of the 34 km set.'),
    ]) {
      test('"$answer"', () => expect(passes(answer, sent), isFalse));
    }
  });

  group('the right number of the wrong thing drops the answer', () {
    for (final (answer, sent) in <(String, String)>[
      ('Take 10 minutes to warm up.', 'Easy run, 10 km.'),
      ('Take ten minutes to warm up.', 'Easy run, 10 km.'),
      ('You ran 10 miles.', 'Easy run, 10 km.'),
      ('You ran 10.', 'Easy run, 10 km.'),
      ('You ran 10 in all.', 'Easy run, 10 km.'),
      ('10 of them were good.', 'Easy run, 10 km.'),
      ('10% more.', 'Easy run, 10 km.'),
      ('10 m more.', 'Easy run, 10 km.'),
      ('You ran at 10 km/h.', 'Easy run, 10 km.'),
      ('You run 10 km a week.', 'Easy run, 10 km.'),
      ('You ran it in 5:31.', run),
      ('You held 44:08 /km.', run),
      ('You held 5:31 /mi.', run),
      ('You held 5:31.', run),
      ('You held 5:31 per mile.', run),
      ('You put it at 10 out of 10.', effort),
      ('You put it at 4 out of 5.', effort),
      ('4 runs this week.', effort),
      ('You are 4 weeks in.', week),
      ('This week 4 runs went well.', week),
      ('You have 12 weeks of this.', week),
      ('Rep 4 of 12.', week),
      ('Week 12 of 4.', week),
      ('On 4 December.', week),
      ('On 5 May.', 'Easy run, 5 km.'),
      ('Do 5 reps of 1 km.', 'They ran 5 km and 1 km.'),
    ]) {
      test('"$answer"', () => expect(passes(answer, sent), isFalse));
    }
  });

  group('an amount in words is an amount', () {
    for (final answer in <String>[
      'You ran three kilometres more.',
      'You ran half of it well.',
      'Half the week is done.',
      'Twice as far as last time.',
      'Double what you did before.',
      'A couple of runs are left.',
      'A pair of runs are left.',
      'A dozen runs so far.',
      'A quarter of the way.',
      'Two thirds of the way.',
      'You are halfway there.',
      'You ran once this week.',
      'One run is left.',
      'One easy run is left.',
      'One or two runs are left.',
      'One in three runs was hard.',
      'Your third run of the week.',
      'Your second run of the week.',
      'A hundred metres more.',
      'Three and a half kilometres.',
      'A tenfold gain.',
      'A fortnight of this.',
      'Twenty-five minutes.',
      'Twenty five minutes.',
    ]) {
      test(answer, () => expect(passes(answer, run), isFalse));
    }

    test('and "half" passes only as the half that was sent', () {
      expect(passes('The second half was the better one.', run), isTrue);
      expect(passes('The second half was the better one.', effort), isFalse);
      expect(passes('Half of it was the better one.', run), isFalse);
    });
  });

  group('a figure that cannot be read drops the answer', () {
    for (final answer in <String>[
      'You ran 8½ km.',
      'You ran ⑧ km.',
      'You ran ٨ km.',
      'You ran 8\u{fe0f}\u{20e3} km.',
      'You ran 8\u{200b} km.',
      'You ran 8 5 km.',
      'It took 44 :08.',
      'It took 44: 08.',
      "You held 5'31\" /km.",
      'You ran -8 km.',
      'You ran ~8 km.',
      'You ran 8+ km.',
      'You ran v8 km.',
      'It took 1h05.',
      'It cost £8.',
      'You lost 8kg.',
      'At 8am.',
      'Your 8th km.',
      'You ran 8,5 km.',
    ]) {
      test(answer, () => expect(passes(answer, run), isFalse));
    }
  });

  group('across the headline and the detail', () {
    bool both(String headline, String detail) => figuresWereSent(
      sent: <String>[run],
      answer: <String>[headline, detail],
    );

    test('each is checked', () {
      expect(both('You ran 8 km.', 'It took 44:08.'), isTrue);
      expect(both('You ran 9 km.', 'It took 44:08.'), isFalse);
      expect(both('You ran 8 km.', 'It took 45:08.'), isFalse);
    });

    test('a figure split between them is not one either holds', () {
      expect(both('You ran 8', 'km of it well.'), isFalse);
      expect(both('You ran 8', 'minutes over.'), isFalse);
      expect(both('You held 8 km', 'per hour.'), isFalse);
      expect(both('It took 44', ':08 in all.'), isFalse);
    });
  });

  test('an amount of the app’s own that cannot be read costs only itself', () {
    expect(passes('You ran 8 km.', 'They ran twice, 8 km in all.'), isTrue);
    expect(passes('You ran twice.', 'They ran twice, 8 km in all.'), isFalse);
  });

  group('what comes back', () {
    const review = ScreenRequest(ScreenSurface.runReview, <String, String>{
      'facts': run,
      'splits': splits,
    });

    test('the contract’s own example of a review is kept', () {
      final words = screenWordsFrom(review, <String, Object?>{
        'headline': 'You finished faster than you started.',
        'detail':
            'Your last split was 5:15 /km, against 5:44 /km for the first. '
            'That is what an easy run looks like when the start is held back.',
      });
      expect(words!.headline, 'You finished faster than you started.');
      expect(words.offerChange, isFalse);
    });

    test('and its example of a check-in, with the button', () {
      const sent = <String, String>{
        'week':
            'Week 4 of 12, a build week. They ran 13 km that week, and 34 km '
            'was set in all. No run is logged for Thursday or Sunday.',
        'next_week': 'Week 5 of 12, a build week. 36 km is set in all.',
      };
      const answer = <String, Object?>{
        'text':
            'You ran 13 km of the 34 km set, with nothing logged for Thursday '
            'or Sunday. The next week is another build week, with 36 km set. '
            'If that does not suit you now, the week ahead can be adjusted.',
        'offer_change': true,
      };
      expect(
        screenWordsFrom(
          const ScreenRequest(ScreenSurface.checkIn, sent),
          answer,
        )!.offerChange,
        isTrue,
      );
    });

    test('there is no button without a next week, whatever it says', () {
      expect(
        screenWordsFrom(
          const ScreenRequest(ScreenSurface.checkIn, <String, String>{
            'week': 'They ran 13 km that week.',
          }),
          const <String, Object?>{
            'text': 'That is the plan done.',
            'offer_change': true,
          },
        )!.offerChange,
        isFalse,
      );
    });

    test('a part missing, empty, too long or not words is no answer', () {
      for (final bad in <Object?>[
        null,
        'You ran well.',
        const <String, Object?>{},
        const <String, Object?>{'headline': 'Well run.'},
        const <String, Object?>{'detail': 'Well run.'},
        const <String, Object?>{'headline': ' ', 'detail': 'Well run.'},
        const <String, Object?>{'headline': 8, 'detail': 'Well run.'},
        <String, Object?>{'headline': 'a' * 61, 'detail': 'Well run.'},
        <String, Object?>{'headline': 'Well run.', 'detail': 'a' * 402},
      ]) {
        expect(screenWordsFrom(review, bad), isNull, reason: '$bad');
      }
    });

    test('and one wrong figure in the detail loses the headline too', () {
      expect(
        screenWordsFrom(review, const <String, Object?>{
          'headline': 'You finished faster than you started.',
          'detail': 'Your last split was 5:14 /km. That is a good sign.',
        }),
        isNull,
      );
    });
  });
}
