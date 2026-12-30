# How the coach waits

Three designs for what Run shows while its coach is working, drawn in
[Remotion](https://www.remotion.dev) and rendered to video so they could be
watched before one was built.

**Where it stands (30 December 2026).** On watching them Matthew leaned to the
**Line** while a plan is made and the **mark** (Stride, without its lines of
air) wherever else the coach thinks, and asked for two more things, which are
drawn here and not yet confirmed:

- **Words that take turns** in place of "Thinking…": `StrideWords-*`, the
  words in [`src/words.ts`](src/words.ts).
- **A sense of progress** while the plan is made: `Progress-building`, the
  same line laid once, moving on the three real steps of
  `PlanRepository.create`.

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
`src/words.ts` with what it may not say: proposed copy, not approved. The
progress film's timings are a made-up sample; the app has no figure for how
long a plan takes. The C is Inter ExtraBold, the
badge is `CoachBadge`'s geometry, the chevrons are the icon's
(`tool/build_app_icons.py`), and the line is the sample block the Plan plates
draw.

## This is the sketchbook, not what ships

The app cannot play a Remotion film. The chosen one is rebuilt in Flutter with
the same numbers, then filmed from the app and compared with the film here.
Each design holds still under Reduce Motion, as the orb does.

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
