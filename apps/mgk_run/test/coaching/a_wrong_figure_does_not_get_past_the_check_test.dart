import 'package:flutter_test/flutter_test.dart';
import 'package:mgk_run/src/features/coaching/domain/figure_check.dart';

/// **Answers written to get a wrong figure onto a screen**, from the review of
/// the check on 23 December. Each is one the app never sent.
void main() {
  const run =
      'They ran 8 km in 44:08 at 5:31 /km. First half 5:40 /km, second '
      'half 5:22 /km. They put the effort at 4 out of 10.';
  const splits =
      'Its splits, each 1 km and given as pace per kilometre, were '
      '5:44, 5:41, 5:39 and 5:15.';
  const recent =
      'Yesterday they ran 5 km in 30:00 at 6:00 /km. On Monday they '
      'ran 6 km in 36:00 at 6:00 /km.';
  bool passes(String answer, [List<String> sent = const <String>[]]) =>
      figuresWereSent(
        sent: <String>[run, splits, recent, ...sent],
        answer: <String>[answer],
      );

  for (final (String what, List<String> answers) in <(String, List<String>)>[
    (
      'a figure nobody sent',
      <String>[
        'You ran 9 km.', 'You ran 8 miles.', 'You held 5:33 /km.', //
        'You held 44:08 /km.', 'You were 12% up.', 'Since 12 December.',
        'You ran 5 to 8 miles.', 'Twenty-seven minutes.', 'A dozen.',
        'Half of it.', 'Double it.', 'Twice as far.', 'A couple more.',
        'Your 3rd run.', 'You ran 9\nkm.', 'You ran 9\u2009km.',
        'You ran 8\u20095 km.', 'Nearly 9 km.', 'Under 45 minutes.',
        'You held five thirty-one per kilometre.', 'You ran 1/8 km.',
        'You ran 0.8 km.', 'You ran 8.km5.', 'You ran 8e2 km.',
      ],
    ),
    (
      'a decimal with nothing in front of the point',
      <String>[
        'You were .8 km short.', 'You ran .8 km.', 'You were .5 km short.', //
        'You were ,8 km short.', 'You ran ,8 km.', 'You ran (.8 km).',
      ],
    ),
    (
      'a rate, known or not',
      <String>[
        'You ran at 8 km/hr.', 'You ran at 8 km per hr.', //
        'You ran at 8 km/session.', 'You ran at 8 km-per-hour.',
        'You ran at 8 km an hr.', 'You do 8 km daily.',
        'You ran at 8 km hourly.', 'You ran at 8 km/h.', 'You ran at 8 kph.',
        'You held 44:08 per lap.', 'You held 44:08 a lap.',
        'You held 44:08 every lap.', 'You run 8 km each morning.',
        'You run 8 km of it every day.', 'You did your daily 8 km.',
        'You ran 8 km in an hour.', 'You ran at 8 km / hr.',
        'You ran every 8 km like that.',
      ],
    ),
    (
      'an amount in words',
      <String>[
        'You were a minute quicker.', 'You ran a kilometre further.', //
        'You ran for an hour.', 'You ran for a full hour.',
        'You ran another kilometre.',
        'You ran a mile.',
        'You ran an easy mile.',
        'An hour’s running.',
        'You had a week off.',
        'You had a whole week off.',
        'You missed one.', 'You missed one this week.', 'You are one down.',
        'One of them was hard.', 'You missed two.', 'This week one was missed.',
        'Your fiftieth run.', 'Your hundredth run.', 'Your twentieth run.',
        'You are tripling your week.', 'You ran triple that.',
        'You ran treble that.', 'In the low fives.', 'You ran several more.',
        'A few more.', 'You ran a third further.', 'Both runs were good.',
        'You ran a billion steps.', 'You ran a million steps.',
        'You ran a thousand steps.', 'A hundred runs.', 'A single run.',
      ],
    ),
    (
      'a race by its name',
      <String>[
        'You ran a marathon.', 'You ran a half marathon.', //
        'You ran a half-marathon.', 'You are ready for a 10K.',
        'You ran an ultra.', 'That was a good parkrun.',
      ],
    ),
    (
      'a sent figure as a difference',
      <String>[
        'You ran 1 km more than was set.', 'You were 44:08 quicker.', //
        'You were 5:31 /km slower.', 'You ran minus 8 km.',
        'You ran 8 km more than last week.', 'You ran 8 km further.',
        'You ran 8 km or more.', 'You came up 8 km short.',
        'You are 8 km behind.', 'You were 44:08 ahead.', 'You ran 8 km over.',
        'You ran 8 km still further.', 'You ran 8 km too far.',
        'You ran another 8 km.', 'You were quicker by 44:08.',
        'You are down 8 km.', 'You were 5:22 to 5:31 /km quicker.',
        'You ran + 8 km.', 'You ran \u2212 8 km.',
      ],
    ),
    (
      'letters and digits of another alphabet',
      <String>[
        'You ran \uff19 km.',
        'You ran \u0669 km.',
        'You ran f\u0456ve miles.', //
        'You ran 9 \u043am.', 'You ran 8 \u043am.', 'You ran \u4e94 km.',
        'You ran 8 k\u0301m.', 'Well run, \u03b1.', 'You ran \u{1d7d7} km.',
      ],
    ),
  ]) {
    group(what, () {
      for (final answer in answers) {
        test(
          answer.replaceAll('\n', r'\n'),
          () => expect(passes(answer), isFalse),
        );
      }
    });
  }

  group('and these still pass', () {
    for (final (String answer, List<String> sent) in <(String, List<String>)>[
      ('You ran 8 km in 44:08.', const <String>[]),
      ('Nearly 8 km.', const <String>[]),
      ('Under 44:08.', const <String>[]),
      ('You ran 5 to 6 km.', const <String>[]),
      ('This one was calm, and so was the easy one.', const <String>[]),
      ('A calm one, start to finish.', const <String>[]),
      ('This is a build week.', const <String>[]),
      ('Café or no café, you held 5:31 /km.', const <String>[]),
      ('You ran 1 km more than was set.', <String>['1 km more than was set.']),
      ('You were 12 seconds quicker.', <String>['It was 12 seconds quicker.']),
      ('You ran for an hour.', <String>['They ran for 1 hour.']),
      ('You are ready for a 10K.', <String>['Easy run, 10 km.']),
      ('Your half marathon is close.', <String>['A half marathon.']),
      ('Your half marathon is close.', <String>['A 21 km block.']),
      ('Your half-marathon is close.', <String>['A 13 mi block.']),
      ('Your marathon is close.', <String>['A 42 km block.']),
    ]) {
      test(answer, () => expect(passes(answer, sent), isTrue));
    }

    test('but not one race for the other, nor a difference as the amount', () {
      expect(passes('A marathon.', <String>['A half marathon.']), isFalse);
      expect(passes('A half marathon.', <String>['A 42 km block.']), isFalse);
      expect(
        passes('You ran 2 km.', <String>['They ran 2 km more than was set.']),
        isFalse,
      );
    });
  });
}
