import React from 'react';
import {OffthreadVideo, staticFile} from 'remotion';
import {alpha, useMotion} from './core';

const resolve = (src: string) => (/^(https?:|data:|blob:)/.test(src) ? src : staticFile(src));

/** A video slot: the user's clip (muted, cover-fit) or, with no clip, a neutral placeholder. */
export const VideoSlot: React.FC<{
	src?: string;
	startFrom?: number;
	style?: React.CSSProperties;
	radius?: number;
	objectPosition?: string;
}> = ({src, startFrom = 0, style, radius = 0, objectPosition = '50% 35%'}) => {
	const {ink, u, props} = useMotion();
	const source = src ?? props.video;
	return (
		<div style={{position: 'absolute', overflow: 'hidden', borderRadius: radius * u, background: alpha(ink, 0.08), ...style}}>
			{source ? (
				<OffthreadVideo
					src={resolve(source)}
					muted
					startFrom={Math.round(startFrom * 30)}
					style={{width: '100%', height: '100%', objectFit: 'cover', objectPosition}}
				/>
			) : (
				<div
					style={{
						width: '100%',
						height: '100%',
						display: 'flex',
						alignItems: 'center',
						justifyContent: 'center',
						background: `linear-gradient(160deg, ${alpha(ink, 0.1)}, ${alpha(ink, 0.22)})`,
					}}
				>
					<svg width={120 * u} height={120 * u} viewBox="0 0 24 24" fill="none" stroke={alpha(ink, 0.4)} strokeWidth={1.2}>
						<circle cx="12" cy="8" r="4" />
						<path d="M4 21c1.5-4 4.5-6 8-6s6.5 2 8 6" />
					</svg>
				</div>
			)}
		</div>
	);
};
