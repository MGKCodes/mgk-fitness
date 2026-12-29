import React from 'react';
import {C, SCREENS, Screen, Where, turn, useSeconds} from './kit';

/**
 * B · Stride.
 *
 * Run's own mark, the one the app opens on, running on the spot: it holds its
 * place and the air goes past it. The mark keeps the icon's proportions
 * (tool/build_app_icons.py), as the launch film does.
 */
const STEP = 1.2;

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

export const Stride: React.FC<{where: Where}> = ({where}) => {
  const t = useSeconds();
  const s = SCREENS[where];
  const big = where === 'building';

  const ink = big ? 21 : 15;
  const m = ink / 0.48345;
  const g = markOf(m);

  // Holding pace: a little forward and back, once a step.
  const p = turn(t, STEP);
  const sway = Math.sin(2 * Math.PI * p) * (big ? 1.1 : 0.7);
  const cx = s.left + g.width / 2 + (big ? 1.1 : 0.7) + sway;
  const cy = s.cy;
  const right = s.left + g.width + (big ? 2.2 : 1.4);

  // The air. Each line keeps to its lane and comes round once a step. The
  // lanes level with the mark stop short of it; the outer two go past.
  // Between answers the word "Thinking..." starts 61.5 points in, so the air
  // there is short and stops well before it.
  const reach = big ? 78 : 11;
  const stop = big ? Infinity : 55;
  const lanes = big
    ? [
        {y: -13.5, len: 26, at: 0.0, o: 0.3, past: true},
        {y: -5, len: 16, at: 0.37, o: 0.42, past: false},
        {y: 4, len: 30, at: 0.68, o: 0.36, past: false},
        {y: 13.5, len: 20, at: 0.21, o: 0.28, past: true},
        {y: -9.5, len: 10, at: 0.55, o: 0.22, past: false},
        {y: 9, len: 12, at: 0.86, o: 0.24, past: false},
      ]
    : [
        {y: -6, len: 4.5, at: 0.0, o: 0.42, past: false},
        {y: 0.5, len: 6, at: 0.4, o: 0.5, past: false},
        {y: 6.5, len: 4, at: 0.72, o: 0.38, past: false},
      ];

  return (
    <Screen where={where}>
      {lanes.map((l, i) => {
        const q = turn(t, STEP, l.at);
        const from = right + reach;
        const to = l.past ? s.left - 4 : right + 3;
        // Slow to arrive, quick to pass: it is the runner who is moving.
        const x = from + (to - from) * Math.pow(q, 1.35);
        const fade = Math.sin(Math.PI * q);
        const len = l.len * (0.45 + 0.55 * fade);
        return (
          <line
            key={i}
            x1={x}
            x2={Math.min(x + len, from + 6, stop)}
            y1={cy + l.y}
            y2={cy + l.y}
            stroke={C.white}
            strokeWidth={big ? 1.25 : 1}
            strokeLinecap="round"
            opacity={l.o * fade}
          />
        );
      })}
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
