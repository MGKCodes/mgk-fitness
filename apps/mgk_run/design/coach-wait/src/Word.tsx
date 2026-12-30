import React from 'react';
import {measureText} from '@remotion/layout-utils';
import {C, E, SCREENS, Where, seg, turn} from './kit';
import {WAITING, WORD_FOR} from './words';

/**
 * The word beside the mark, taking turns and catching the light.
 *
 * Set as the app sets "Thinking…": Inter Regular 15 in textLabel, on the
 * row's own baseline, starting a fixed gap after the mark (the plate's word
 * starts 61.5 points in, which was the orb's room and leaves the mark
 * adrift). The plate's word is painted out first. Call only once the fonts
 * are in.
 *
 * The light is the mark's step carrying on: it passes through the trailing
 * chevron, the leading one, and then along the word, once every [step].
 */
const SIZE = 15;
/** Where the plate's own word starts, to paint it out. */
const PLATE_LEFT = 61.5;

export const Word: React.FC<{
  where: Where;
  t: number;
  step: number;
  left: number;
  /** One word that stays and catches no light, as the app has it today. */
  fixed?: string;
}> = ({where, t, step, left: LEFT, fixed}) => {
  const s = SCREENS[where];
  const baseline = s.cy + 4.15;

  const word = fixed ?? WAITING[Math.floor(t / WORD_FOR) % WAITING.length];
  const u = t % WORD_FOR;
  const shown = fixed
    ? 1
    : seg(u, 0, 0.22, E.out) * (1 - seg(u, WORD_FOR - 0.18, WORD_FOR, E.inOut));
  const rise = fixed ? 0 : (1 - seg(u, 0, 0.3, E.out)) * 4;

  const width = measureText({
    text: word,
    fontFamily: 'Inter',
    fontSize: SIZE,
    fontWeight: '400',
  }).width;

  // The light leaves the leading chevron at 0.45 of a step and takes 0.6 of
  // one to cross the word.
  const q = turn(t, step, -0.45) / 0.6;
  const band = 26;
  const sx = LEFT - band + (width + 2 * band) * Math.min(q, 1);
  const lit = !fixed && q <= 1 ? Math.sin(Math.PI * q) : 0;

  return (
    <>
      <rect x={PLATE_LEFT - 3} y={s.cy - 13} width={190} height={26} fill={s.ground} />
      <defs>
        <linearGradient
          id="light"
          gradientUnits="userSpaceOnUse"
          x1={sx - band}
          x2={sx + band}
          y1={0}
          y2={0}
        >
          <stop offset="0" stopColor={C.textLabel} />
          <stop offset="0.5" stopColor={C.white} stopOpacity={1} />
          <stop offset="1" stopColor={C.textLabel} />
        </linearGradient>
      </defs>
      <g opacity={shown} transform={`translate(0 ${rise})`}>
        <text x={LEFT} y={baseline} fontFamily="Inter" fontWeight={400} fontSize={SIZE} fill={C.textLabel}>
          {word}
        </text>
        <text
          x={LEFT}
          y={baseline}
          fontFamily="Inter"
          fontWeight={400}
          fontSize={SIZE}
          fill="url(#light)"
          opacity={lit}
        >
          {word}
        </text>
      </g>
    </>
  );
};
