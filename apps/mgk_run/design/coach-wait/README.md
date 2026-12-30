# How the coach waits

Three designs for what Run shows while its coach is working, drawn in
[Remotion](https://www.remotion.dev) and rendered to video so they could be
watched before one was built. **None is chosen yet.**

The coach waits in two places in plan setup, and each design is drawn in both:

- **building**: while the plan is made, above "Give me a moment to put your
  weeks together." This can last many seconds.
- **thinking**: between an answer and the next question, beside "Thinking...".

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
`plates/setup-f-thinking.png`), with the orb painted out and nothing else
touched. The films set no words of their own. The C is Inter ExtraBold, the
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
flutter test test/plates/plan_setup_f.dart     # from apps/mgk_run, draws the plates
./render.sh                                     # all six films, into out/
./render.sh Line-building                       # or one
```

Every film is 7.2 seconds and every design's cycle divides that, so a film
played on a loop has no seam.

Remotion is free for individuals and for companies of up to three people.
