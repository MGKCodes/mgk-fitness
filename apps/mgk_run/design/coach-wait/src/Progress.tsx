import React from 'react';
import {C, E, SCREENS, Screen, lerp, seg, useFonts, useSeconds} from './kit';
import {WEEKS, along, at} from './Line';
import {STEPS} from './words';

/**
 * C, as progress.
 *
 * The same dotted line, but it is laid once, and how far the dot has got is
 * how far the work has got. The whole line is there faintly from the start,
 * so the runner can see what is left.
 *
 * It moves on what the app really knows. Making a plan is three steps
 * (PlanRepository.create): the outline, this week's sessions, next week's.
 * Each step owns a stretch of the line. Inside a step the dot creeps toward
 * the end of its stretch and slows as it nears it, so it never stands still
 * and never arrives early; when the step really finishes it closes the gap
 * and the next begins.
 *
 * This film is a sample wait, with the steps finishing at 9, 13.5 and 17
 * seconds. Those times are made up for the film: the app has no figure for
 * how long a step takes, and the design does not need one.
 */
export const PROGRESS_SECONDS = 19.2;

/** When each step finishes in this sample, in seconds. */
const ENDS = [9, 13.5, 17];
/** How far along the line each step may take the dot. */
const MARKS = [0.55, 0.8, 0.96];
/** How quickly the dot closes on the end of its stretch, in seconds. */
const PACE = [3.4, 1.9, 1.5];
const CATCH = 0.45;

const creep = (since: number, span: number, pace: number): number =>
  span * (1 - Math.exp(-Math.max(0, since) / pace));

const progressAt = (t: number): number => {
  const e1 = creep(ENDS[0], MARKS[0], PACE[0]);
  if (t < ENDS[0]) return creep(t, MARKS[0], PACE[0]);
  const two =
    lerp(e1, MARKS[0], seg(t, ENDS[0], ENDS[0] + CATCH, E.out)) +
    creep(t - ENDS[0], MARKS[1] - MARKS[0], PACE[1]);
  if (t < ENDS[1]) return two;
  const e2 = MARKS[0] + creep(ENDS[1] - ENDS[0], MARKS[1] - MARKS[0], PACE[1]);
  const three =
    lerp(e2, MARKS[1], seg(t, ENDS[1], ENDS[1] + CATCH, E.out)) +
    creep(t - ENDS[1], MARKS[2] - MARKS[1], PACE[2]);
  if (t < ENDS[2]) return three;
  const e3 = MARKS[1] + creep(ENDS[2] - ENDS[1], MARKS[2] - MARKS[1], PACE[2]);
  return lerp(e3, 1, seg(t, ENDS[2], ENDS[2] + 0.6, E.inOut));
};

export const Progress: React.FC = () => {
  const ready = useFonts();
  const t = useSeconds();
  if (!ready) return null;

  const s = SCREENS.building;
  const box = {x: s.left + 4, w: 337, top: 662, h: 44};
  const lo = Math.min(...WEEKS);
  const hi = Math.max(...WEEKS);
  const pts = WEEKS.map((v, i) => ({
    x: box.x + (i * box.w) / (WEEKS.length - 1),
    y: box.top + box.h - ((v - lo) / (hi - lo)) * box.h,
  }));
  const {dots, total} = along(pts, 6.4);

  const reached = progressAt(t) * total;
  const head = at(pts, reached);
  const arrive = seg(t, 0, 0.3, E.out);
  const leave = 1 - seg(t, 18.3, 18.9, E.inOut);
  // The dot breathes a little while it waits on a step, so a slow stretch
  // still reads as working.
  const done = t >= ENDS[2] + 0.6;
  const headR = 4.25 + (done ? 0 : 0.45 * Math.sin((2 * Math.PI * t) / 1.2));

  const step = t < ENDS[0] ? 0 : t < ENDS[1] ? 1 : 2;
  const since = t - (step === 0 ? 0 : ENDS[step - 1]);
  const said = seg(since, 0, 0.3, E.out);
  const label = {
    fontFamily: 'Inter',
    fontWeight: 400,
    fontSize: 13,
  };
  const baseline = 733;

  return (
    <Screen where="building">
      <g opacity={arrive * leave}>
        {dots.map((d, i) => {
          const laid = seg(reached - d.d, 2.5, 9.5, E.out);
          return (
            <circle
              key={i}
              cx={d.x}
              cy={d.y}
              r={1.3}
              fill={laid > 0 ? C.white : C.silver}
              opacity={lerp(0.2, 0.92, laid)}
            />
          );
        })}
        <circle cx={head.x} cy={head.y} r={headR} fill={C.white} />
        <g opacity={said}>
          <text x={s.left} y={baseline} fill={C.textLabel} {...label}>
            {STEPS[step]}
          </text>
          <text x={369} y={baseline} textAnchor="end" fill={C.textLabel} {...label}>
            {`${step + 1} of ${STEPS.length}`}
          </text>
        </g>
      </g>
    </Screen>
  );
};
