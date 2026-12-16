import React, {createContext, useContext, useEffect, useState} from 'react';
import {
	AbsoluteFill,
	continueRender,
	delayRender,
	Easing,
	interpolate,
	OffthreadVideo,
	spring,
	staticFile,
	useCurrentFrame,
	useVideoConfig,
} from 'remotion';

export type Aspect = '16:9' | '9:16' | '1:1';

export type MotionProps = {
	aspect: Aspect;
	seconds: number;
	transparent: boolean;
	accent: string;
	background: string;
	ink: string;
	font: string;
	title: string;
	subtitle: string;
	label: string;
	items: string[];
	value: number;
	prefix: string;
	suffix: string;
	highlight: string;
	name: string;
	role: string;
	url: string;
	video: string;
	video2: string;
	videoStart: number;
	image: string;
	backdrop: string;
};

export const FONTS: Record<string, {file: string; family: string; weight?: string}> = {
	Inter: {file: 'fonts/Inter/Inter[opsz,wght].ttf', family: 'MM Inter', weight: '100 900'},
	Geist: {file: 'fonts/Geist/Geist[wght].ttf', family: 'MM Geist', weight: '100 900'},
	'Geist Mono': {file: 'fonts/GeistMono/GeistMono[wght].ttf', family: 'MM Geist Mono', weight: '100 900'},
	Playfair: {file: 'fonts/PlayfairDisplay/PlayfairDisplay[wght].ttf', family: 'MM Playfair', weight: '400 900'},
	'Space Grotesk': {file: 'fonts/SpaceGrotesk/SpaceGrotesk[wght].ttf', family: 'MM Space Grotesk', weight: '300 700'},
	Anton: {file: 'fonts/Anton/Anton-Regular.ttf', family: 'MM Anton'},
};

const loaded = new Map<string, Promise<void>>();

const loadFont = (name: string) => {
	const spec = FONTS[name] ?? FONTS.Inter;
	if (!loaded.has(spec.family)) {
		const face = new FontFace(spec.family, `url('${staticFile(spec.file)}') format('truetype')`, {
			weight: spec.weight ?? '400',
		});
		loaded.set(
			spec.family,
			face.load().then((f) => {
				(document.fonts as unknown as {add: (f: FontFace) => void}).add(f);
			}),
		);
	}
	return loaded.get(spec.family)!;
};

export const family = (name: string) => `'${(FONTS[name] ?? FONTS.Inter).family}', system-ui, sans-serif`;
export const MONO = family('Geist Mono');

export const ease = {
	out: Easing.bezier(0.16, 1, 0.3, 1),
	inOut: Easing.bezier(0.65, 0, 0.35, 1),
	in: Easing.bezier(0.7, 0, 0.84, 0),
	soft: Easing.bezier(0.33, 1, 0.68, 1),
};

type Ctx = {
	props: MotionProps;
	u: number;
	w: number;
	h: number;
	vertical: boolean;
	square: boolean;
	font: string;
	ink: string;
	accent: string;
	bg: string;
	muted: string;
	line: string;
	dark: boolean;
};

const MotionContext = createContext<Ctx | null>(null);

export const useMotion = () => {
	const ctx = useContext(MotionContext);
	if (!ctx) throw new Error('useMotion outside <Stage>');
	return ctx;
};

const luminance = (hex: string) => {
	const m = hex.replace('#', '');
	if (m.length < 6) return 1;
	const [r, g, b] = [0, 2, 4].map((i) => parseInt(m.slice(i, i + 2), 16) / 255);
	return 0.2126 * r + 0.7152 * g + 0.0722 * b;
};

export const alpha = (hex: string, a: number) => {
	const m = hex.replace('#', '');
	if (m.length < 6) return hex;
	const [r, g, b] = [0, 2, 4].map((i) => parseInt(m.slice(i, i + 2), 16));
	return `rgba(${r},${g},${b},${a})`;
};

/** Root of every template: background, fonts, design unit (1u = 1px at an 800 px short side). */
export const Stage: React.FC<{props: MotionProps; children: React.ReactNode; overlay?: boolean}> = ({props, children}) => {
	const {width, height} = useVideoConfig();
	const [handle] = useState(() => delayRender('fonts'));
	useEffect(() => {
		Promise.all(Object.keys(FONTS).map(loadFont))
			.then(() => continueRender(handle))
			.catch(() => continueRender(handle));
	}, [handle, props.font]);
	const u = Math.min(width, height) / 800;
	const transparent = props.transparent;
	const dark = luminance(props.background) < 0.4;
	const ctx: Ctx = {
		props,
		u,
		w: width,
		h: height,
		vertical: height > width * 1.1,
		square: Math.abs(width - height) < 10,
		font: family(props.font),
		ink: props.ink,
		accent: props.accent,
		bg: props.background,
		muted: alpha(props.ink, 0.55),
		line: alpha(props.ink, 0.14),
		dark,
	};
	return (
		<MotionContext.Provider value={ctx}>
			<AbsoluteFill
				style={{
					background: transparent ? 'transparent' : props.background,
					fontFamily: ctx.font,
					color: props.ink,
					overflow: 'hidden',
					fontFeatureSettings: '"ss01", "cv11"',
				}}
			>
				{props.backdrop ? (
					<AbsoluteFill>
						<OffthreadVideo src={staticFile(props.backdrop)} muted style={{width: '100%', height: '100%', objectFit: 'cover'}} />
					</AbsoluteFill>
				) : null}
				{children}
			</AbsoluteFill>
		</MotionContext.Provider>
	);
};

/** Timing helpers in seconds. `exit` runs over the last `len` seconds of the composition. */
export const useClock = () => {
	const frame = useCurrentFrame();
	const {fps, durationInFrames} = useVideoConfig();
	const t = frame / fps;
	const total = durationInFrames / fps;
	const enter = (at: number, len = 0.8, easing = ease.out) =>
		interpolate(t, [at, at + len], [0, 1], {extrapolateLeft: 'clamp', extrapolateRight: 'clamp', easing});
	const exit = (len = 0.45, easing = ease.in) =>
		interpolate(t, [total - len, total], [0, 1], {extrapolateLeft: 'clamp', extrapolateRight: 'clamp', easing});
	const pop = (at: number, damping = 14, mass = 0.7) =>
		spring({frame: frame - Math.round(at * fps), fps, config: {damping, mass, stiffness: 140}});
	const range = (from: number, to: number, a: number, b: number, easing = ease.inOut) =>
		interpolate(t, [from, to], [a, b], {extrapolateLeft: 'clamp', extrapolateRight: 'clamp', easing});
	return {frame, fps, t, total, enter, exit, pop, range};
};

export const lerp = (a: number, b: number, p: number) => a + (b - a) * p;

/** Deterministic pseudo-random in [0,1). */
export const rand = (seed: number) => {
	const x = Math.sin(seed * 12.9898 + 78.233) * 43758.5453;
	return x - Math.floor(x);
};

/** A line of text revealed from behind a mask, rising into place. */
export const MaskLine: React.FC<{
	p: number;
	children: React.ReactNode;
	style?: React.CSSProperties;
	from?: number;
}> = ({p, children, style, from = 110}) => (
	<div style={{overflow: 'hidden', paddingBottom: '0.08em', marginBottom: '-0.08em', ...style}}>
		<div style={{transform: `translateY(${(1 - p) * from}%)`, willChange: 'transform'}}>{children}</div>
	</div>
);

export const Mono: React.FC<{children: React.ReactNode; size?: number; style?: React.CSSProperties; color?: string}> = ({
	children,
	size = 22,
	style,
	color,
}) => {
	const {u, muted} = useMotion();
	return (
		<div
			style={{
				fontFamily: MONO,
				fontSize: size * u,
				letterSpacing: '0.14em',
				textTransform: 'uppercase',
				color: color ?? muted,
				fontWeight: 500,
				...style,
			}}
		>
			{children}
		</div>
	);
};

/** Fit a font size so `text` stays within `maxWidth` px (rough average glyph width). */
export const fitSize = (text: string, maxWidth: number, base: number, glyph = 0.56) =>
	Math.min(base, maxWidth / Math.max(1, text.length * glyph));

export const words = (s: string) => s.split(/\s+/).filter(Boolean);

/** The accent word is the `highlight` param when it appears in the text, otherwise the last word. */
export const isHighlight = (word: string, highlight: string, index: number, count: number) => {
	const clean = (x: string) => x.toLowerCase().replace(/[^\p{L}\p{N}]/gu, '');
	if (highlight.trim()) return clean(word) === clean(highlight) || highlight.split(/\s+/).map(clean).includes(clean(word));
	return index === count - 1;
};
