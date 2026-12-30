import React from 'react';
import {Composition} from 'remotion';
import {FPS, H, SCALE, SECONDS, W, Where} from './kit';
import {Badge} from './Badge';
import {Stride} from './Stride';
import {Line} from './Line';
import {PROGRESS_SECONDS, Progress} from './Progress';
import {WAITING, WORD_FOR} from './words';

const options: Array<[string, React.FC<{where: Where}>]> = [
  ['Badge', Badge],
  ['Stride', Stride],
  ['Line', Line],
];
const screens: Where[] = ['building', 'thinking', 'coach'];
const rows: Where[] = ['thinking', 'coach'];
const size = {fps: FPS, width: W * SCALE, height: H * SCALE};

export const Root: React.FC = () => (
  <>
    {options.flatMap(([name, component]) =>
      screens.map((where) => (
        <Composition
          key={`${name}-${where}`}
          id={`${name}-${where}`}
          component={component}
          defaultProps={{where}}
          durationInFrames={Math.round(SECONDS * FPS)}
          {...size}
        />
      )),
    )}
    {/* The mark with the waiting words beside it: once through the set. */}
    {rows.map((where) => (
      <Composition
        key={`StrideWords-${where}`}
        id={`StrideWords-${where}`}
        component={Stride}
        defaultProps={{where, words: true}}
        durationInFrames={Math.round(WAITING.length * WORD_FOR * FPS)}
        {...size}
      />
    ))}
    {/* The line as progress: one sample wait, start to finish. */}
    <Composition
      id="Progress-building"
      component={Progress}
      durationInFrames={Math.round(PROGRESS_SECONDS * FPS)}
      {...size}
    />
  </>
);
