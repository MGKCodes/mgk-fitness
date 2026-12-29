import React from 'react';
import {C, SCREENS, Screen, Where, turn, useFonts, useSeconds} from './kit';

/**
 * A · Badge.
 *
 * The coach's own mark, the one beside everything it writes, with a light
 * going round it. The mark is CoachBadge as mgk_ui draws it: a white square
 * rounded by a third of its side, and a C in Inter ExtraBold at 0.52 of it.
 */
const LAP = 1.44;

export const Badge: React.FC<{where: Where}> = ({where}) => {
  const ready = useFonts();
  const t = useSeconds();
  if (!ready) return null;

  const s = SCREENS[where];
  const big = where === 'building';
  const size = big ? 26 : 18;
  const off = big ? 3.5 : 2.75;
  const stroke = big ? 1.5 : 1.25;

  // The ring's outer edge sits on the text's left edge.
  const x = s.left + stroke / 2 + off;
  const y = s.cy - size / 2;
  const r = Math.floor(size / 3);

  const ring = {
    x: x - off,
    y: y - off,
    width: size + 2 * off,
    height: size + 2 * off,
    rx: r + off,
    fill: 'none',
    stroke: C.white,
    strokeWidth: stroke,
    pathLength: 100,
  };

  // The light: a head with a tail a third of the way round behind it. Each
  // layer ends at the head and is a little longer than the last, so they add
  // up to a tail that fades with no joins in it.
  const head = turn(t, LAP) * 100;
  const layers = 14;
  const tail = 34;

  return (
    <Screen where={where}>
      <rect {...ring} opacity={0.12} />
      {Array.from({length: layers}, (_, k) => {
        const len = (tail * (k + 1)) / layers;
        return (
          <rect
            key={k}
            {...ring}
            strokeDasharray={`${len} ${100 - len}`}
            strokeDashoffset={-(head - len)}
            strokeLinecap={k === 0 ? 'round' : 'butt'}
            opacity={0.16}
          />
        );
      })}
      <rect x={x} y={y} width={size} height={size} rx={r} fill={C.white} />
      <text
        x={x + size / 2}
        y={y + size / 2}
        textAnchor="middle"
        dominantBaseline="central"
        fontFamily="Inter"
        fontWeight={800}
        fontSize={Math.floor(size * 0.52)}
        fill={C.onPrimary}
      >
        C
      </text>
    </Screen>
  );
};
