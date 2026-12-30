import React from 'react';
import {C, SCREENS, Screen, Where, turn, useFonts, useSeconds} from './kit';
import {Word} from './Word';

/**
 * B · Stride.
 *
 * Run's own mark, the one the app opens on, running on the spot: a step
 * passes from the trailing chevron to the leading one, and the mark gives a
 * little with it. The mark keeps the icon's proportions
 * (tool/build_app_icons.py), as the launch film does.
 *
 * The first cut had the air going past in thin lines to the right of the
 * mark. They were taken off on 30 December 2026: the mark alone is the wait.
 */
const STEP = 1.2;

/** The row's word: Inter 15, whose capitals are 0.727 of that tall. */
const CAP = 15 * 0.727;
/** How far the word's baseline sits under the middle of the row. */
const BASELINE = 4.15;
/** Between the mark and the word. */
const GAP = 10;

/** The mark's proportions at a canvas of [m]. */
const markOf = (m: number) => {
  const w = 0.61 * m;
  return {
    stroke: 0.09 * m,
    half: 0.215 * w,
    lean: 0.2 * w,
    gap: 0.36 * w,
    rise: 0.215 * w,
    width: 0.36 * w + 0.2 * w + 0.09 * m,
    height: 2 * 0.215 * w + 0.215 * w + 0.09 * m,
  };
};

/** 1 at the middle of a window [width] wide around [at], 0 outside it. */
const bump = (p: number, at: number, width: number): number => {
  let d = Math.abs(p - at);
  if (d > 0.5) d = 1 - d;
  if (d > width / 2) return 0;
  const c = Math.cos((Math.PI * d) / width);
  return c * c;
};

export const Stride: React.FC<{where: Where; words?: boolean}> = ({where, words = false}) => {
  const ready = useFonts();
  const t = useSeconds();
  if (!ready) return null;
  const s = SCREENS[where];
  const big = where === 'building';

  // Beside a word the mark is set like a capital letter: it stands on the
  // word's baseline and reaches its cap height, with half a point over at
  // each end as a round letter has. Centred on the row instead, at 15
  // points, it hung 3.5 points below the baseline and read as out of line.
  const ink = big ? 21 : CAP + 1.1;
  const m = ink / 0.48345;
  const g = markOf(m);

  // Holding pace: a little forward and back, once a step.
  const p = turn(t, STEP);
  const give = big ? 1.1 : 0.6;
  const sway = Math.sin(2 * Math.PI * p) * give;
  const cx = s.left + g.width / 2 + give + sway;
  const cy = big ? s.cy : s.cy + BASELINE - CAP / 2;
  const right = s.left + g.width + 2 * give;

  return (
    <Screen where={where}>
      {big ? null : (
        <Word
          where={where}
          t={t}
          step={STEP}
          left={right + GAP}
          fixed={words ? undefined : 'Thinking…'}
        />
      )}
      {[0, 1].map((i) => {
        const x = cx - g.gap / 2 - g.lean / 2 + i * g.gap;
        const y = cy + g.rise / 2 - i * g.rise;
        // The step passes from the trailing chevron to the leading one.
        const lit = 0.5 + 0.5 * bump(p, 0.18 + i * 0.26, 0.6);
        return (
          <polyline
            key={i}
            points={`${x},${y - g.half} ${x + g.lean},${y} ${x},${y + g.half}`}
            fill="none"
            stroke={C.white}
            strokeWidth={g.stroke}
            strokeLinecap="round"
            strokeLinejoin="round"
            opacity={lit}
          />
        );
      })}
    </Screen>
  );
};
