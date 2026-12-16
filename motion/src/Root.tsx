import React from 'react';
import {CalculateMetadataFunction, Composition} from 'remotion';
import catalog from './catalog.json';
import {Aspect, MotionProps, Stage} from './lib/core';
import * as fx from './templates/fx';
import * as layout from './templates/layout';
import * as motion from './templates/motion';
import * as title from './templates/title';

const components: Record<string, React.FC> = {...motion, ...layout, ...title, ...fx};

export const FPS = 30;

const SIZES: Record<Aspect, [number, number]> = {'16:9': [1920, 1080], '9:16': [1080, 1920], '1:1': [1080, 1080]};

const metadata: CalculateMetadataFunction<MotionProps> = ({props}) => {
	const [width, height] = SIZES[props.aspect] ?? SIZES['16:9'];
	return {width, height, fps: FPS, durationInFrames: Math.max(15, Math.round(props.seconds * FPS))};
};

export const Root: React.FC = () => (
	<>
		{catalog.templates.map((t) => {
			const Component = components[t.component];
			if (!Component) throw new Error(`Missing component ${t.component} for ${t.id}`);
			const defaults = {...catalog.defaults, seconds: t.seconds, ...t.props} as MotionProps;
			return (
				<Composition
					key={t.id}
					id={t.id}
					component={(props: MotionProps) => (
						<Stage props={props}>
							<Component />
						</Stage>
					)}
					defaultProps={defaults}
					calculateMetadata={metadata}
					width={1920}
					height={1080}
					fps={FPS}
					durationInFrames={Math.round(t.seconds * FPS)}
				/>
			);
		})}
	</>
);
