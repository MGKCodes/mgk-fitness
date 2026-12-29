import React from 'react';
import {Composition} from 'remotion';
import {FPS, H, SCALE, SECONDS, W, Where} from './kit';
import {Badge} from './Badge';
import {Stride} from './Stride';
import {Line} from './Line';

const options: Array<[string, React.FC<{where: Where}>]> = [
  ['Badge', Badge],
  ['Stride', Stride],
  ['Line', Line],
];
const screens: Where[] = ['building', 'thinking'];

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
          fps={FPS}
          width={W * SCALE}
          height={H * SCALE}
        />
      )),
    )}
  </>
);
