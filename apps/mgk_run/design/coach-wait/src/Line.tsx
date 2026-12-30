import React from 'react';
import {C, E, SCREENS, Screen, Where, lerp, seg, turn, useSeconds} from './kit';

/**
 * C · Line.
 *
 * The plan's own drawing, being made. "The whole block" on the Plan tab draws
 * the weeks as one line: solid for what is run, dotted for what is to come,
 * a dot where the runner is. Nothing of a new plan is run, so this is the
 * dotted line, laid down by the dot, across the width the words are set to.
 *
 * The shape is the board's sample block (weeks of 31 to 49 km with a deload
 * and a taper), not this runner's plan: it loops, and says nothing of how far
 * along the work is.
 */
export const WEEKS = [31, 32, 35, 38, 26, 40, 43, 46, 34, 49, 38, 24];
const SHORT = [30, 40, 33, 46];

type P = {x: number; y: number};

/** Points along a line of straight pieces, [gap] apart, with how far each is. */
export const along = (pts: P[], gap: number): {dots: Array<P & {d: number}>; total: number} => {
  const dots: Array<P & {d: number}> = [];
  let done = 0;
  let next = 0;
  for (let i = 0; i < pts.length - 1; i++) {
    const a = pts[i];
    const b = pts[i + 1];
    const len = Math.hypot(b.x - a.x, b.y - a.y);
    while (next <= done + len) {
      const p = (next - done) / len;
      dots.push({x: lerp(a.x, b.x, p), y: lerp(a.y, b.y, p), d: next});
      next += gap;
    }
    done += len;
  }
  return {dots, total: done};
};

/** Where [d] along the line is. */
export const at = (pts: P[], d: number): P => {
  let done = 0;
  for (let i = 0; i < pts.length - 1; i++) {
    const a = pts[i];
    const b = pts[i + 1];
    const len = Math.hypot(b.x - a.x, b.y - a.y);
    if (d <= done + len) {
      const p = (d - done) / len;
      return {x: lerp(a.x, b.x, p), y: lerp(a.y, b.y, p)};
    }
    done += len;
  }
  return pts[pts.length - 1];
};

export const Line: React.FC<{where: Where}> = ({where}) => {
  const t = useSeconds();
  const s = SCREENS[where];
  const big = where === 'building';

  // Building: the width of the words, in the room above them. Between
  // answers: the orb's own small place beside "Thinking...".
  const box = big
    ? {x: s.left + 4, w: 337, top: 676, h: 44}
    : {x: s.left + 2.5, w: 19, top: s.cy - 5.5, h: 11};
  const values = big ? WEEKS : SHORT;
  const lo = Math.min(...values);
  const hi = Math.max(...values);
  const pts = values.map((v, i) => ({
    x: box.x + (i * box.w) / (values.length - 1),
    y: box.top + box.h - ((v - lo) / (hi - lo)) * box.h,
  }));

  const cycle = big ? 3.6 : 1.8;
  const c = turn(t, cycle) * cycle;
  const k = cycle / 3.6;
  const drawn = seg(c, 0.1 * k, 2.55 * k, E.inOut);
  const arrive = seg(c, 0, 0.18 * k, E.out);
  const leave = 1 - seg(c, 2.95 * k, 3.4 * k, E.inOut);

  const {dots, total} = along(pts, big ? 6.4 : 3.3);
  const reached = drawn * total;
  const head = at(pts, reached);
  const r = big ? 1.3 : 0.9;
  const headR = big ? 4.25 : 2.3;

  return (
    <Screen where={where}>
      <g opacity={leave}>
        {dots.map((d, i) => {
          // A dot comes up as the head passes it, not all at once.
          const up = seg(reached - d.d, headR * 0.6, headR * 0.6 + 7, E.out);
          if (up <= 0) return null;
          return <circle key={i} cx={d.x} cy={d.y} r={r} fill={C.silver} opacity={0.9 * up} />;
        })}
        <circle cx={head.x} cy={head.y} r={headR} fill={C.white} opacity={arrive} />
      </g>
    </Screen>
  );
};
