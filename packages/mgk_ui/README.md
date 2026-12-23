# mgk_ui

The design system for the MGKCodes fitness suite: **pure greyscale, premium, and
shared**, so every app reads as one product. Extracted from Runio, which took the
palette from Liftio.

```dart
import 'package:mgk_ui/mgk_ui.dart';

MaterialApp(theme: AppTheme.dark, home: ...);
```

`AppTheme.dark` carries the colour scheme, the bundled typeface and the page
transitions. Apps should not build their own `ThemeData`.

## Colour tokens

| Token | Hex | Use |
|---|---|---|
| `bg` | `#1A1A1A` | App background (charcoal, not black) |
| `surface` | `#2D2D2D` | Cards |
| `elevated` | `#404040` | Inputs, elevated surfaces, borders |
| `textPrimary` | `#FFFFFF` | Headings, key numbers |
| `textSecondary` | `#9CA3AF` | Labels, supporting copy |
| `textTertiary` | `#6B7280` | Meta, timestamps, captions |
| `primary` (silver) | `#C0C0C0` | Primary buttons / active control |
| `onPrimary` | `#1A1A1A` | Text/icons on the silver primary |
| `success` | `#16A34A` | **Status only** (on target, complete) |
| `danger` | `#DC2626` | **Status only** (errors, over limit) |

**Colour rule:** greyscale everywhere; `success`/`danger` appear only to signal
status — never as decoration.

**`textSecondary` and `textTertiary` are cool (slate) greys, not neutral ones** —
they carry a slight blue cast, inherited from Liftio deliberately so the apps
match (ADR-0009). It is most visible when a text grey is used as a *fill* next to
the neutral silver `primary`. Do not "fix" it to neutral grey in one app; that
would break the parity the decision exists to preserve.

## Typography

Inter, bundled by this package rather than fetched at runtime so first paint
never waits on a network font. Static weights rather than the variable file:
variable weight-axis mapping is inconsistent across platforms and typography here
is design-critical.

Because the font ships from a package, its family is `packages/mgk_ui/Inter`.
Use `AppTheme.fontFamily` rather than writing `'Inter'`, which would silently
fall back to the platform default.

| Role | Weight / size |
|---|---|
| Hero numeral | Thin, 120–150 |
| Display | Semi Bold, 36–44 |
| Title | Semi Bold, 20–24 |
| Body | Regular, 15 |
| Label | Bold, 11–12, letter-spaced (`SectionLabel`) |
| Wordmark | Black, uppercase, tight tracking |

Numerals are the hero — large figures carry each screen.

## Radius & spacing

Both are scales — pick a step, never a number. Screens had drifted across seven
radii before the scale existed.

| Token | Value | Use |
|---|---|---|
| `AppRadius.chip` | 12 | Chips, tags, inline markers |
| `AppRadius.control` | 16 | Buttons, inputs |
| `AppRadius.card` | 18 | Cards, panels, list rows |
| `AppRadius.sheet` | 20 | Sheets and modals |

`AppSpacing` is a 4-point scale (`xs` 4 → `xxl` 32).

## Components

These are **the** implementation — build a screen from them rather than restyling
a `Text` to match. That is what keeps the system real; the drift they replaced
came from each screen re-deriving this README's prose.

- **`PrimaryButton`** — silver fill, charcoal text, full-width for CTAs, with a
  busy state.
- **Secondary** — a `TextButton`, styled by the theme in `textSecondary`.
- **`SectionLabel`** — the letter-spaced uppercase eyebrow. `LabelEmphasis.section`
  heads a section, `.stat` sits above a value, `.hero` is the widely-tracked
  at-a-glance readout.
- **`StatBlock`** — value in `textPrimary`, label in `textSecondary`.
  `StatSize.standard` / `.large` / `.hero` / `.display`. Values use tabular
  figures so a ticking number cannot shift the layout.
- **`AppCard`** — `surface` fill, `AppRadius.card`. The main structural device.
- **`GlassSurface`** — frosted panel. See the rule below before using it.
- **`PhotoBackdrop`** — the signature photo-and-scrim treatment.
- **`HeroNumeral`** — the README's own hero numeral, finally built: label, a
  huge thin figure and the unit small beside it. Value and unit are separate
  arguments, because one formatted string sets `km` at 112pt too.

## Direction F

The look approved for Run 2.0.0: a photograph and one thin numeral lead each
still screen, with no cards, white pill buttons, icon tabs and ruled tables.
These pieces sit **beside** the ones above. Nothing above changed, and a screen
uses one set or the other, not a mix.

- **`AppType`** holds complete text styles that take nothing from the theme.
  `title`, `finding`, `answer` and `body` are named. `AppType.text(size, ...)`
  sets anything else and refuses a size under 13.
- **`ThinNumeral`** is the one figure that leads a screen, at one of three
  `NumeralScale`s: `live` (136), `lead` (80), `result` (76). It shrinks to fit
  and does not grow with the phone's text size. Its `semanticsLabel` stands for
  the unit too.
- **`RuledTable`** takes a `RuledHeader` and `RuledRow`s of `RuledCell`s. A cell
  holds text that fills the row (`RuledCell`), a label (`.label`), a figure
  (`.end`), something drawn (`.drawing`), or is as wide as its contents
  (`.fit`). Text shrinks before a word is broken. One row can be `highlighted`,
  and a row with an `onTap` is a button at least 44 tall. Give a row with more
  than one figure a `semanticsLabel`, or its figures are read without their
  columns.
- **`PillButton`** is `filled`, `quiet` or `quietOnPhoto`, and `compact` (52),
  `standard` (56) or `live` (64, for the controls used mid-run).
- **`CoachBadge`** is the coach's mark. **`CoachBar`** is one line from the
  coach that opens the conversation.
- **`IconTabBar`** is the tabs. It takes the same `NavPillDestination`s as
  `FloatingNavBar`. Leave `IconTabBar.heightOf(context)` at the foot of a screen
  that scrolls behind it. Name a tab's index in `unread` and it carries a dot
  and is announced as new.
- **`PhotoGround`** is a placed photograph: which part shows, how strongly, and
  where the scrim falls. The photographs stay with the app.
- **`ChoicePills`** is a few short answers side by side.
- **`SegmentProgress`** is one bar to a rep, with the current one part filled.
- **`MessageComposer`** and **`QuestionBubble`** are your side of the
  conversation. The coach's side is plain text in `AppType.answer`.
- **`AppOpacity.disabled`** is how far a control that cannot be used is faded.
- **`screenFoot(context)`** is the home indicator's inset, or a minimum on a
  phone that has none.

### Where each part of the plates went

`apps/mgk_run/test/plates/direction_f.dart` is the approved look, drawn from
private widgets. `direction_f_pieces.dart` beside it draws the same screens from
this package. Every value in the first is accounted for here.

| In `direction_f.dart` | Value | Kind | Now |
|---|---|---|---|
| `_Ink.white`, `.onWhite`, `.mark` | `#FFFFFF`, `#1A1A1A`, `#6B7280` | Existing token | `textPrimary`, `onPrimary`, `textTertiary` |
| `_Ink.secondFill`, `.street` | `#2D2D2D` | Existing token | `surface` |
| `_Ink.secondFillOnPhoto`, `.notYet` | `#404040` | Existing token | `elevated` |
| `_Ink.soft`, `.body`, `.quiet`, `.label` | `#E3E5E8`, `#D5D8DD`, `#C9CDD3`, `#A9AFB9` | New token | `textSoft`, `textBody`, `textQuiet`, `textLabel` |
| `_Ink.choiceEdge` | `#5A5F68` | New token | `choiceEdge` |
| `_Ink.rule`, `.todayRow` | white at 0.2, 0.14 | New token | `hairline`, `rowHighlight` |
| `_Ink.lineEdge`, `.lineFill`, `.fieldFill` | white at 0.22, black at 0.34, 0.4 | New token | `veilEdge`, `veil`, `fieldVeil` |
| `_Ink.groundToday`, `.ground`, `.groundRunning` | `#0A0A0A`, `#0E0E0E`, `#121212` | New token | `groundPhoto`, `ground`, `groundLive` |
| `_margin` | 24 | New token | `AppSpacing.screen` |
| Gaps of 4, 8, 12, 16, 20 | | Existing token | `AppSpacing.xs` to `xl` |
| Gaps of 2, 6, 10, 14, 18, 22 between blocks | | Screen | Literals. They are off the 4 point scale, and each screen decides whether to keep them |
| Pill and row corners | 999, 16 | Existing token | `AppRadius.pill`, `.control` |
| Bubble corners | 22, 6 | New token | `AppRadius.bubble`, `.bubbleTail` |
| `_t` | Any size from 13 | New token | `AppType.text` |
| 34 semi bold, tracking -1 | `Half marathon` | New token | `AppType.title` |
| 19 semi bold on 25, 18 on 27, 15 on 22 | | New token | `AppType.finding`, `.answer`, `.body` |
| 136, 80 and 76 thin, with their shift left | 8, 5, 4 | New token | `NumeralScale.live`, `.lead`, `.result` |
| The thin figures | | New component | `ThinNumeral` |
| `_Ruled`, `_cell` and the header rows | | New component | `RuledTable`, `RuledRow`, `RuledCell`, `RuledHeader` |
| `_Pill` | 52, 56, 64 | New component | `PillButton` |
| `_CoachLetter`, `_CoachLine` | 26 and 30, 52 | New component | `CoachBadge`, `CoachBar` |
| `_Tabs`, `_foot` | 52 | New component | `IconTabBar`, `screenFoot` |
| `_Photo`, `_scrim`, `_Screen` | | New component | `PhotoGround`, `PhotoGround.gradient` |
| `_Feel` | 44 | New component | `ChoicePills` |
| `_RepBar` | 6 | New component | `SegmentProgress` |
| `_Composer` | 52 | New component | `MessageComposer` |
| The question's bubble | 270 at most | New component | `QuestionBubble` |
| `_StepsTable`, `_WeekTable`, `_RepsTable`, `_ChangeTable` | | Run | `RuledTable`s with Run's columns |
| `_WeekStrip`, `_ArcPainter` | | Run | A training week, and a plan's weekly distance |
| `_Map`, `_RoutePainter` | | Run | A route |
| `_RepTrack` | | Run | Where a rep's pace landed in its range |
| `_RunningFigures`, the figures row on Finished, the close cross | | Run | One screen's own layout |

## Motion components

Tokens alone were not enough: `AppMotion` and `Entrance` existed for months
while onboarding, auth and the in-run screen used none of it, and the pieces
that *were* animated had each hand-rolled their own. These are the vocabulary.

- **`Entrance`** — fade and lift, once, on first build. The staggering unit.
- **`CountUp`** — a figure counting to its value, then tweening between values.
- **`Pulse`** — the suite's one "this is live" signal. Stops when inactive;
  a controller left repeating never settles, burns a ticker and hangs
  `pumpAndSettle`.
- **`PressScale`** — a control acknowledging the finger. Wraps anything,
  including widgets with their own gesture handling. Already inside
  `PrimaryButton` and `DestructiveButton`, so most screens get it free. With an
  `onTap` it is also a stop for the keyboard: give it the `focusRadius` of what
  it wraps.
- **`KeyboardPress`** — the keyboard's half of `PressScale`, for something with
  its own touch handling: one stop for Tab, pressed by Enter or Space, ringed
  while a keyboard is on it. Never round a Material button or a text field,
  which take focus themselves.
- **`TypingIndicator`** — three dots, for a **scripted** beat. Distinct from
  `ThinkingIndicator`, which says "Thinking…" and is for a real model call.
  Dots for a beat, words for a wait — using words for a scripted pause would be
  the app claiming to think when it is not.
- **`SequencedReveal`** — a conversation arriving a line at a time. Only new
  children animate, so a growing transcript does not twitch on every keystroke.

All of them self-disable under `MediaQuery.disableAnimations`.

**Today and focus are different axes.** Today is a **fill** — solid silver with
inverted ink, and it stays the loudest thing on any surface. A focused item (the
day you tapped to get here) is **elevation** — one step up the surface ladder,
`surface` → `elevated`, with its label lifted to `textPrimary`. Never give focus
a silver border: that borrows today's colour at lower contrast and makes two
signals look like one weak version of the same thing.

## Glass: only over texture

`GlassSurface` blurs, brightens and tints what is behind it, with a lit edge and
a top sheen.

**Over flat charcoal the blur does nothing.** The effect *is* the distortion of
texture, so with nothing behind it a glass pane is a translucent box that costs a
`BackdropFilter` — at blur 8, 16, 24 and 36 the panes are indistinguishable. Only
the tint shows, and a tint is just a container.

So glass belongs only where something sits behind it — over the signature
photography or over a live map. Content on the flat base uses `AppCard`.

Note that a glass pane on top of a scrim is two treatments doing one job: where
`PhotoBackdrop`'s scrim already earns the legibility, leave it alone.

Tuned against real backgrounds rather than by eye:

| Parameter | Default | Why |
|---|---|---|
| `blurSigma` | 24 | 8 reads as a smudge with the backdrop still legible; 36 flattens it to a wash and loses the sense of depth |
| `tintOpacity` | 0.10 | 0.04 leaves text fighting a busy photo; 0.18 starts to milk over; 0.30 is opaque |
| `luminance` | 1.16 | Greyscale has no saturation to boost, so the lift is what makes the pane read as gathering light |

Legibility over photography is the real constraint — a label can land on a bright
patch. Keep body text at `textPrimary` on glass, and treat a busy backdrop as a
reason to raise the tint rather than to dim the text.

## Signature backdrop

`PhotoBackdrop` is charcoal fill, a monochrome photo at ~0.30, and a gradient
scrim. With no accent colour to carry the brand, this treatment *is* the brand,
so it must be identical everywhere rather than re-derived per screen.

**The treatment is shared; the photography is not.** Each app declares its own
images and passes an asset path, so the running app shows running scenes and the
lifting app shows lifting ones with no change to the component.

`ScrimStrength` picks how hard the scrim works: `balanced` for a headline and a
CTA at opposite ends, `grounded` for content stacking up from the base, `quiet`
where the photo is texture under dense content.

Pass `offset` from a scroll position — a third of the scroll distance is a good
starting point — and the photo drifts behind the content.

## Motion (a design goal, not a polish pass)

Shared so unrelated screens, in unrelated apps, move the same way:

- **`AppMotion`** — the durations and curves everything else draws from.
- **`Entrance`** — a one-shot fade-and-lift, staggered by `index`, for list rows
  and stacked sections.
- **`CountUp`** — hero numerals counting up on first appearance, tweening between
  values afterwards. With no colour, the numbers *are* the interface, so this is
  what makes a screen feel alive rather than printed.
- **`MgkPageTransitions`** — routes rise and fade instead of Cupertino's
  horizontal slide, which is a different motion language and makes the
  photographic backdrops slide across each other.
- **Parallax** — via `PhotoBackdrop.offset`.

Every one of these honours the platform's reduced-motion setting. Motion is a
genuine barrier for some people, not a preference.
