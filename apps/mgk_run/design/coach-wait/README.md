# How the coach waits

Three designs for what Run shows while its coach is working, drawn in
[Remotion](https://www.remotion.dev) and rendered to video so they could be
watched before one was built.

**Chosen and built (30 December 2026).** Matthew picked a pair on watching
them, and both are in the app:

- **While a plan is made: the Line, laid once, as progress**
  (`Progress-building`). It moves on the three real steps of
  `PlanRepository.create` and names the one under way: "The outline",
  "Your first week", "The week after", with "1 of 3". No seconds are shown,
  because the app has no honest figure for how long a plan takes. Built as
  `PlanProgressLine` (`lib/src/features/coaching/presentation/plan_progress_line.dart`).
- **Wherever else the coach thinks: the mark with words that take turns**
  (`StrideWords-*`), in place of "Thinking…". A lookup keeps its own true
  line. Built as `CoachThinking`
  (`lib/src/features/coaching/presentation/coach_waiting.dart`), with the
  words in `CoachWaitingWords`.

The numbers in the Flutter pieces are the ones in `src/Progress.tsx`,
`src/Stride.tsx`, `src/Word.tsx` and `src/words.ts`. Change one side and
change the other.

**How the build was checked against the films.** By plates, not by a film of
the app: the redrawn plates were read beside the film stills, and the mark was
measured against the capital beside it (half a point over at the cap line and
at the baseline, as in the film, at ordinary and at large text). How it
*moves* in the app has been checked by tests of the timings only; the pace is
judged on a phone.

**The films here now show the old plates.** They were rendered when the
plates still had the orb, which the films paint out. The plates have since
been redrawn with the real pieces, so rendering again would paint over those.
The rendered films are kept on the page they were shown on; this folder is
the record of how the choice was made.

The coach waits in three places, and the designs are drawn on each:

- **building**: while the plan is made, above "Give me a moment to put your
  weeks together." This can last many seconds.
- **thinking**: plan setup, between an answer and the next question, beside
  "Thinking…".
- **coach**: the Coach tab, after a question is sent. The same row.

| Film | The idea |
|---|---|
| **Badge** | The coach's own mark, the one beside everything it writes, with a light going round it |
| **Stride** | Run's mark, the one the app opens on, running on the spot: a step passes through the two chevrons. Its first cut had lines of air beside it, taken off on 30 December 2026 |
| **Line** | The plan's own drawing being made: the dotted line of "The whole block", laid down by its dot |

What it replaces is `CoachOrb` in `packages/mgk_ui`, a small sphere that
breathes. Lift's coach waits with the same orb, so the one chosen here is
built as Run's own piece and the orb is left alone.

## What is real in these

The screens are the app's own plates (`plates/setup-f-building.png`,
`plates/setup-f-thinking.png`, `plates/coach-tab-thinking.png`), with the orb
painted out and nothing else touched. The first eight films set no words of
their own. The three later ones do, and every one of those words is in
`src/words.ts` with what it may not say (approved with the films). The
progress film's timings are a made-up sample; the app has no figure for how
long a plan takes. The C is Inter ExtraBold, the
badge is `CoachBadge`'s geometry, the chevrons are the icon's
(`tool/build_app_icons.py`), and the line is the sample block the Plan plates
draw.

## This is the sketchbook, not what ships

The app cannot play a Remotion film. The chosen pair was rebuilt in Flutter
with the same numbers. Both hold still under Reduce Motion: the line's dot
rests at the end of what has finished, and the mark stands beside a plain
"Thinking…".

## Rendering the films

From this folder. `public/` is not committed: the render script copies the
app's font and the two plates into it.

```
npm install
flutter test test/plates/plan_setup_f.dart test/plates/coach_tab.dart   # from apps/mgk_run, draws the plates
./render.sh                                     # all eleven films, into out/
./render.sh Line-building                       # or one
```

The looping films are 7.2 seconds and every design's cycle divides that, so
one played on a loop has no seam. The films with words run once through the
six words (14.4 seconds); the progress film is one sample wait (19.2).

Remotion is free for individuals and for companies of up to three people.
