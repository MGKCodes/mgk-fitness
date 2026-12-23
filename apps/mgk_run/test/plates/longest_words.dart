/// The longest answers the coach may give a screen, so a plate can show that
/// the longest still fits. Each is as long as `ScreenRoom` lets it be, to the
/// letter, which `the_longest_words_fit_test.dart` holds.
library;

import 'package:mgk_run/src/features/coaching/domain/screen_words.dart';

const String longestHeadline =
    'Eight kilometres, and the easy half of it stayed easy to run';

const String longestDetail =
    'You let the first few kilometres go by without chasing the watch, and '
    'that was why there was something left for the last of them, when the '
    'pace came down by itself and you did not have to look for it. '
    'Keep the next one just as calm, even if your legs feel good on the '
    'day, because the run after it is the one this week was built around '
    'and it will ask a great deal more of you than this one did today.';

const String longestLine =
    'Let the first few minutes be slower than feels right, then settle, '
    'because today is there to loosen what the weekend left in your legs, '
    'and nothing about the week depends on how fast it goes past you.';

const String longestCheckIn =
    'You kept the week going, and that is the hard part of a week like this'
    ' one. The two easy runs did what they were there for, and the long one'
    ' went out calmly and came back the same way. The session in the middle'
    ' was cut short. One short session does not undo anything, and it is '
    'better to stop than to finish it with a stride you do not trust. What '
    'I would watch is the day after it. You ran again the next morning, and'
    ' both that run and the one behind it felt harder than they were meant '
    'to. The week ahead asks for a little more than this one did, with its '
    'hardest day early. If you are still carrying some of this, it would be'
    ' fair to move that day or take a little off it, and lose nothing at '
    'all.';

const ScreenWords longestReview = ScreenWords(
  headline: longestHeadline,
  text: longestDetail,
);
