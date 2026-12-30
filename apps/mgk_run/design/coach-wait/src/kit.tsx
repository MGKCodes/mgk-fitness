import React, {useEffect, useState} from 'react';
import {
  AbsoluteFill,
  Easing,
  Img,
  continueRender,
  delayRender,
  interpolate,
  staticFile,
  useCurrentFrame,
  useVideoConfig,
} from 'remotion';
import {loadFont} from '@remotion/fonts';

/** The phone every plate is drawn at, in points. The films are drawn at 2x. */
export const W = 393;
export const H = 852;
export const SCALE = 2;
export const FPS = 60;

/**
 * Every film is this long, and every option's cycle divides it, so a film
 * played on a loop has no seam.
 */
export const SECONDS = 7.2;

/** AppColors. */
export const C = {
  white: '#FFFFFF',
  silver: '#C0C0C0',
  elevated: '#404040',
  onPrimary: '#1A1A1A',
  textLabel: '#A9AFB9',
};

/**
 * The two screens the coach waits on, as the plate tests draw them, and where
 * the orb sits on each. The orb is painted out and the option drawn in its
 * place: nothing else on either screen is touched.
 */
export type Where = 'building' | 'thinking' | 'coach';

export const SCREENS: Record<
  Where,
  {
    plate: string;
    /** The ground behind the orb, read off the plate. */
    ground: string;
    /** The patch that hides the orb and its light. */
    patch: {x: number; y: number; w: number; h: number};
    /** Where the text beside or under it starts: the edge a piece lines up on. */
    left: number;
    /** The middle of the orb, top to bottom. */
    cy: number;
    /** How tall a piece may be here. */
    size: number;
  }
> = {
  // Plan setup, while the plan is made: the orb sits above the coach's words.
  building: {
    plate: 'setup-f-building.png',
    ground: '#0A0A0A',
    patch: {x: 14, y: 696, w: 56, h: 50},
    left: 24,
    cy: 720.25,
    size: 22,
  },
  // Plan setup, between an answer and the next question: beside "Thinking...".
  thinking: {
    plate: 'setup-f-thinking.png',
    ground: '#0E0E0E',
    patch: {x: 14, y: 706, w: 44, h: 42},
    left: 24,
    cy: 727.25,
    size: 18,
  },
  // The Coach tab, after a question is sent: the same row, under the badge
  // the screen is headed with.
  coach: {
    plate: 'coach-tab-thinking.png',
    ground: '#0E0E0E',
    patch: {x: 14, y: 634, w: 44, h: 42},
    left: 24,
    cy: 655.25,
    size: 18,
  },
};

const fonts = Promise.all([
  loadFont({family: 'Inter', url: staticFile('Inter-ExtraBold.ttf'), weight: '800'}),
  loadFont({family: 'Inter', url: staticFile('Inter-Regular.ttf'), weight: '400'}),
]);

/** True once Inter is in, so nothing is drawn in a fallback. */
export const useFonts = (): boolean => {
  const [ready, setReady] = useState(false);
  const [handle] = useState(() => delayRender('Inter'));
  useEffect(() => {
    fonts.then(() => {
      setReady(true);
      continueRender(handle);
    });
  }, [handle]);
  return ready;
};

/** Seconds since the first frame. */
export const useSeconds = (): number => {
  const frame = useCurrentFrame();
  const {fps} = useVideoConfig();
  return frame / fps;
};

export const E = {
  out: Easing.bezier(0.16, 1, 0.3, 1),
  inOut: Easing.bezier(0.65, 0, 0.35, 1),
  linear: Easing.linear,
};

/** 0 before [a], 1 after [b], eased between. */
export const seg = (
  t: number,
  a: number,
  b: number,
  easing: (n: number) => number = E.inOut,
): number =>
  interpolate(t, [a, b], [0, 1], {
    extrapolateLeft: 'clamp',
    extrapolateRight: 'clamp',
    easing,
  });

export const lerp = (a: number, b: number, p: number): number => a + (b - a) * p;

/** How far through its cycle of [period] seconds a loop is, 0 to 1. */
export const turn = (t: number, period: number, offset = 0): number => {
  const p = (t / period + offset) % 1;
  return p < 0 ? p + 1 : p;
};

/** The real screen, with the orb painted out. Children are drawn in points. */
export const Screen: React.FC<{where: Where; children: React.ReactNode}> = ({
  where,
  children,
}) => {
  const s = SCREENS[where];
  return (
    <AbsoluteFill style={{background: s.ground}}>
      <div
        style={{
          width: W,
          height: H,
          transform: `scale(${SCALE})`,
          transformOrigin: '0 0',
          position: 'relative',
          overflow: 'hidden',
          fontFamily: 'Inter',
        }}
      >
        <Img
          src={staticFile(s.plate)}
          style={{position: 'absolute', inset: 0, width: W, height: H}}
        />
        <div
          style={{
            position: 'absolute',
            left: s.patch.x,
            top: s.patch.y,
            width: s.patch.w,
            height: s.patch.h,
            background: s.ground,
          }}
        />
        <svg
          width={W}
          height={H}
          viewBox={`0 0 ${W} ${H}`}
          style={{position: 'absolute', inset: 0, overflow: 'visible'}}
        >
          {children}
        </svg>
      </div>
    </AbsoluteFill>
  );
};
