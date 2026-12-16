import React from 'react';
import {alpha, ease, fitSize, lerp, Mono, rand, useClock, useMotion} from '../lib/core';
import {VideoSlot} from '../lib/slot';

/** Transition timing: covers by the middle, uncovers by the end. 0 → 1 → 2. */
const useCover = () => {
	const {t, total} = useClock();
	const mid = total / 2;
	const p = t < mid ? ease.inOut(Math.min(1, t / mid)) : 1 + ease.inOut(Math.min(1, (t - mid) / mid));
	return p;
};

/** A diagonal accent panel sweeps across, chased by an ink panel. Place it across a cut. */
export const ShapeWipe: React.FC = () => {
	const {w, h, accent, ink} = useMotion();
	const p = useCover();
	const span = w + h;
	const pos = (lag: number) => {
		const q = Math.max(0, Math.min(2, p - lag));
		return q <= 1 ? lerp(-span, 0, q) : lerp(0, span, q - 1);
	};
	const panel = (x: number, color: string): React.CSSProperties => ({
		position: 'absolute', top: -h, height: h * 3, left: x - h * 0.2, width: span, background: color, transform: 'skewX(-18deg)',
	});
	return (
		<>
			<div style={panel(pos(0), accent)} />
			<div style={panel(pos(0.12), ink)} />
		</>
	);
};

/** Staggered vertical bars drop in and out. */
export const StripeWipe: React.FC = () => {
	const {w, h, accent, ink} = useMotion();
	const {t, total} = useClock();
	const n = 8;
	return (
		<>
			{Array.from({length: n}, (_, i) => {
				const d = (i / n) * total * 0.25;
				const len = total * 0.38;
				const inP = ease.inOut(Math.min(1, Math.max(0, (t - d) / len)));
				const outP = ease.inOut(Math.min(1, Math.max(0, (t - d - total * 0.5) / len)));
				const y = inP < 1 || outP <= 0 ? lerp(-h, 0, inP) : lerp(0, h, outP);
				return <div key={i} style={{position: 'absolute', left: (w / n) * i - 1, width: w / n + 2, top: y, height: h, background: i % 3 === 1 ? accent : ink}} />;
			})}
		</>
	);
};

/** A circle iris closes to a dot of accent and opens again. */
export const IrisWipe: React.FC = () => {
	const {w, h, ink, accent} = useMotion();
	const p = useCover();
	const R = Math.hypot(w, h) / 2;
	const r = p <= 1 ? lerp(R, 0, p) : lerp(0, R, p - 1);
	const dot = Math.max(0, 1 - Math.abs(p - 1) * 4);
	return (
		<svg width={w} height={h} style={{position: 'absolute', inset: 0}}>
			<defs>
				<mask id="iris">
					<rect width={w} height={h} fill="#fff" />
					<circle cx={w / 2} cy={h / 2} r={r} fill="#000" />
				</mask>
			</defs>
			<rect width={w} height={h} fill={ink} mask="url(#iris)" />
			<circle cx={w / 2} cy={h / 2} r={40 * dot * (h / 1080)} fill={accent} />
		</svg>
	);
};

/** Tiles flip in a diagonal wave to cover the frame and flip away. */
export const TileWipe: React.FC = () => {
	const {w, h, accent, ink} = useMotion();
	const {t, total} = useClock();
	const cols = 8;
	const size = w / cols;
	const rows = Math.ceil(h / size);
	return (
		<>
			{Array.from({length: cols * rows}, (_, k) => {
				const c = k % cols;
				const r = Math.floor(k / cols);
				const d = ((c + r) / (cols + rows)) * total * 0.3;
				const a = ease.inOut(Math.min(1, Math.max(0, (t - d) / (total * 0.22))));
				const b = ease.inOut(Math.min(1, Math.max(0, (t - d - total * 0.48) / (total * 0.22))));
				const s = a - b;
				return <div key={k} style={{position: 'absolute', left: c * size, top: r * size, width: size + 1, height: size + 1, background: (c + r) % 5 === 0 ? accent : ink, transform: `scale(${s}) rotate(${(1 - s) * 90}deg)`, borderRadius: (1 - s) * size * 0.3}} />;
			})}
		</>
	);
};

/** Warm light leak: soft colour blooms drift across the frame (screen it over footage). */
export const LightLeak: React.FC = () => {
	const {w, h, props} = useMotion();
	const {t, total} = useClock();
	const env = Math.sin(Math.min(1, t / total) * Math.PI);
	const blobs = [
		{c: '#FF6A2B', x: 0.1, y: 0.3, r: 0.7, s: 0.12},
		{c: '#FFC46B', x: 0.45, y: 0.15, r: 0.55, s: -0.08},
		{c: props.accent, x: 0.85, y: 0.7, r: 0.65, s: 0.1},
		{c: '#FFE7C2', x: 0.6, y: 0.5, r: 0.35, s: 0.18},
	];
	return (
		<div style={{position: 'absolute', inset: 0, mixBlendMode: 'screen', opacity: Math.min(1, env * 1.4)}}>
			{blobs.map((b, i) => {
				const x = (b.x + t * b.s) * w;
				const y = b.y * h + Math.sin(t * 1.3 + i) * h * 0.05;
				const r = b.r * Math.max(w, h);
				return <div key={i} style={{position: 'absolute', left: x - r / 2, top: y - r / 2, width: r, height: r, borderRadius: '50%', background: `radial-gradient(circle, ${alpha(b.c, 1)} 0%, ${alpha(b.c, 0.55)} 35%, ${alpha(b.c, 0)} 70%)`, filter: `blur(${r * 0.06}px)`}} />;
			})}
		</div>
	);
};

/** Film burn: an orange-white flare eats the frame from one edge, flashes, then clears. */
export const FilmBurn: React.FC = () => {
	const {w, h} = useMotion();
	const {t, total, frame} = useClock();
	const k = t / total;
	const grow = Math.sin(Math.min(1, k) * Math.PI);
	const flick = 0.85 + rand(frame) * 0.15;
	return (
		<div style={{position: 'absolute', inset: 0, opacity: grow * flick}}>
			<div style={{position: 'absolute', inset: 0, background: `radial-gradient(ellipse ${lerp(20, 160, grow)}% ${lerp(30, 180, grow)}% at 100% 30%, #FFFDF5 0%, #FFD27A 18%, #FF7A1A 38%, rgba(180,30,0,0.7) 58%, rgba(0,0,0,0) 75%)`}} />
			<div style={{position: 'absolute', inset: 0, background: `radial-gradient(ellipse ${lerp(10, 90, grow)}% ${lerp(10, 70, grow)}% at 0% 90%, rgba(255,240,210,0.9) 0%, rgba(255,120,40,0.6) 35%, rgba(0,0,0,0) 70%)`}} />
			<svg width={w} height={h} style={{position: 'absolute', inset: 0, mixBlendMode: 'overlay', opacity: 0.5}}>
				<filter id="burnNoise"><feTurbulence baseFrequency="0.8" numOctaves={2} seed={frame} /></filter>
				<rect width={w} height={h} filter="url(#burnNoise)" />
			</svg>
		</div>
	);
};

/** Emoji burst: emoji spray out from a point with gravity and spin. Overlay. Items are emoji. */
export const EmojiBurst: React.FC = () => {
	const {w, h, u, props} = useMotion();
	const {t} = useClock();
	const set = props.items.length ? props.items : ['🔥', '❤️', '😂', '👏'];
	const n = 36;
	const ox = w / 2;
	const oy = h * 0.62;
	return (
		<>
			{Array.from({length: n}, (_, i) => {
				const start = rand(i * 3) * 0.5;
				const life = t - start;
				if (life < 0) return null;
				const ang = -Math.PI / 2 + (rand(i * 7) - 0.5) * Math.PI * 1.1;
				const v = (900 + rand(i * 11) * 900) * u;
				const x = ox + Math.cos(ang) * v * life;
				const y = oy + Math.sin(ang) * v * life + 0.5 * 2200 * u * life * life;
				const fade = Math.max(0, 1 - life / 1.8);
				return <div key={i} style={{position: 'absolute', left: x, top: y, fontSize: (60 + rand(i * 5) * 60) * u, transform: `translate(-50%,-50%) rotate(${(rand(i) - 0.5) * 400 * life}deg) scale(${Math.min(1, life * 6)})`, opacity: fade}}>{set[i % set.length]}</div>;
			})}
		</>
	);
};

/** Confetti: paper pieces fall and flutter in brand colours. Overlay. */
export const Confetti: React.FC = () => {
	const {w, h, u, accent, ink} = useMotion();
	const {t, total} = useClock();
	const colors = [accent, ink, '#FFC83D', '#3D7BFF', '#FFFFFF'];
	const fade = Math.max(0, Math.min(1, (total - t) / 0.6));
	return (
		<div style={{position: 'absolute', inset: 0, opacity: fade}}>
			{Array.from({length: 90}, (_, i) => {
				const delay = rand(i * 2) * 0.8;
				const life = Math.max(0, t - delay);
				const x = rand(i * 3) * w + Math.sin(life * (2 + rand(i) * 3) + i) * 60 * u;
				const y = -40 * u + life * (380 + rand(i * 5) * 420) * u;
				const flip = Math.cos(life * (6 + rand(i * 9) * 6));
				return <div key={i} style={{position: 'absolute', left: x, top: y, width: 18 * u, height: 30 * u, background: colors[i % colors.length], transform: `rotate(${life * 200 * (rand(i * 13) - 0.5) + i * 20}deg) scaleY(${flip})`, borderRadius: 3 * u, boxShadow: colors[i % colors.length] === '#FFFFFF' ? `0 0 0 ${1 * u}px rgba(0,0,0,0.1)` : undefined}} />;
			})}
		</div>
	);
};

/** Film look overlay: grain, gate weave vignette, dust specks and a gentle flicker. */
export const FilmGrain: React.FC = () => {
	const {w, h, u} = useMotion();
	const {frame} = useClock();
	return (
		<div style={{position: 'absolute', inset: 0}}>
			<svg width={w} height={h} style={{position: 'absolute', inset: 0, opacity: 0.22, mixBlendMode: 'overlay'}}>
				<filter id="grain"><feTurbulence type="fractalNoise" baseFrequency={0.9} numOctaves={2} seed={frame % 24} /><feColorMatrix type="saturate" values="0" /></filter>
				<rect width={w} height={h} filter="url(#grain)" />
			</svg>
			<div style={{position: 'absolute', inset: 0, background: 'radial-gradient(ellipse at center, rgba(0,0,0,0) 55%, rgba(0,0,0,0.55) 100%)', opacity: 0.85 + rand(frame) * 0.1}} />
			{Array.from({length: 6}, (_, i) => {
				const show = rand(frame * 7 + i) > 0.82;
				if (!show) return null;
				return <div key={i} style={{position: 'absolute', left: rand(frame * 3 + i) * w, top: rand(frame * 5 + i) * h, width: (2 + rand(i + frame) * 5) * u, height: (2 + rand(i * 2 + frame) * 14) * u, borderRadius: 4 * u, background: rand(i + frame * 11) > 0.5 ? 'rgba(255,255,255,0.7)' : 'rgba(0,0,0,0.6)'}} />;
			})}
		</div>
	);
};

/** Glitch title: RGB-split slices jitter, then lock into a clean headline. */
export const GlitchTitle: React.FC = () => {
	const {u, props, w, accent, ink} = useMotion();
	const {frame, t, exit} = useClock();
	const text = props.title.toUpperCase();
	const fs = fitSize(text, w * 0.84, 220 * u, 0.62);
	const settle = Math.max(0, 1 - t / 1.2);
	const burst = t > 2.2 && t < 2.4 ? 0.7 : 0;
	const amt = Math.max(settle, burst);
	const out = exit(0.3);
	const layer = (color: string, dx: number, blend: React.CSSProperties['mixBlendMode']) => (
		<div style={{position: 'absolute', inset: 0, display: 'flex', alignItems: 'center', justifyContent: 'center', color, mixBlendMode: blend, transform: `translateX(${dx}px)`}}>
			{text}
		</div>
	);
	const slices = 6;
	return (
		<div style={{position: 'absolute', inset: 0, fontFamily: "'MM Anton', sans-serif", fontSize: fs, letterSpacing: '0.01em', opacity: (t > 0.05 ? 1 : 0) * (1 - out)}}>
			{Array.from({length: slices}, (_, i) => {
				const off = (rand(frame * 13 + i) - 0.5) * 120 * u * amt;
				return (
					<div key={i} style={{position: 'absolute', inset: 0, clipPath: `inset(${(i / slices) * 100}% 0 ${100 - ((i + 1) / slices) * 100}% 0)`, transform: `translateX(${off}px)`}}>
						{layer(accent, -10 * u * amt, 'normal')}
						{layer('#00E5FF', 10 * u * amt, props.transparent ? 'normal' : 'multiply')}
						{layer(ink, 0, 'normal')}
					</div>
				);
			})}
			<div style={{position: 'absolute', left: 0, right: 0, bottom: 200 * u, display: 'flex', justifyContent: 'center', opacity: 1 - settle}}><Mono size={26} color={accent}>{props.subtitle}</Mono></div>
		</div>
	);
};

/** Spotlight: the frame dims except a soft circle that glides to the point of interest. Overlay. */
export const SpotlightFocus: React.FC = () => {
	const {w, h, u, props, accent, vertical} = useMotion();
	const {range, enter, exit} = useClock();
	const x = range(0.2, 1.2, 0.3, 0.5, ease.inOut) * w;
	const y = range(0.2, 1.2, 0.4, 0.36, ease.inOut) * h;
	const r = range(0, 1.2, 700, 190, ease.inOut) * u;
	const out = exit(0.4);
	return (
		<div style={{position: 'absolute', inset: 0, opacity: 1 - out}}>
			<svg width={w} height={h} style={{position: 'absolute', inset: 0}}>
				<defs>
					<filter id="spotSoft"><feGaussianBlur stdDeviation={18 * u} /></filter>
					<mask id="spot">
						<rect width={w} height={h} fill="#fff" />
						<circle cx={x} cy={y} r={r} fill="#000" filter="url(#spotSoft)" />
					</mask>
				</defs>
				<rect width={w} height={h} fill="rgba(0,0,0,0.68)" mask="url(#spot)" />
				<circle cx={x} cy={y} r={r + 10 * u} fill="none" stroke={alpha(accent, enter(1.1, 0.4))} strokeWidth={4 * u} />
			</svg>
			{props.title ? <div style={{position: 'absolute', ...(vertical ? {left: x, top: y + r + 40 * u, transform: 'translateX(-50%)'} : {left: x + r + 40 * u, top: y - 30 * u}), background: accent, color: '#fff', padding: `${10 * u}px ${22 * u}px`, borderRadius: 12 * u, fontSize: 40 * u, fontWeight: 650, opacity: enter(1.2, 0.4), whiteSpace: 'nowrap'}}>{props.title}</div> : null}
		</div>
	);
};

/** Before / after: a divider sweeps across two clips with labels riding on it. */
export const BeforeAfter: React.FC = () => {
	const {u, props, w, h, accent} = useMotion();
	const {range, enter} = useClock();
	const x = range(0.6, 2.2, 0.92, 0.5, ease.inOut) * w;
	return (
		<div style={{position: 'absolute', inset: 0}}>
			<VideoSlot src={props.video} startFrom={props.videoStart} style={{inset: 0}} />
			<div style={{position: 'absolute', inset: 0, clipPath: `inset(0 0 0 ${x}px)`}}>
				<VideoSlot src={props.video2 || props.video} startFrom={props.videoStart} style={{inset: 0, filter: props.video2 ? undefined : 'saturate(1.35) contrast(1.12) brightness(1.06)'}} />
			</div>
			<div style={{position: 'absolute', left: x - 3 * u, top: 0, width: 6 * u, height: h, background: '#fff', boxShadow: '0 0 20px rgba(0,0,0,0.35)'}} />
			<div style={{position: 'absolute', left: x - 36 * u, top: h / 2 - 36 * u, width: 72 * u, height: 72 * u, borderRadius: 99, background: '#fff', display: 'flex', alignItems: 'center', justifyContent: 'center', color: '#111', fontSize: 30 * u, fontWeight: 700}}>‹›</div>
			<div style={{position: 'absolute', left: x - 30 * u, top: 60 * u, transform: 'translateX(-100%)', background: 'rgba(0,0,0,0.6)', color: '#fff', padding: `${10 * u}px ${22 * u}px`, borderRadius: 99, fontSize: 30 * u, fontWeight: 600, opacity: enter(0.8, 0.5)}}>{props.label || 'Before'}</div>
			<div style={{position: 'absolute', left: x + 30 * u, top: 60 * u, background: accent, color: '#fff', padding: `${10 * u}px ${22 * u}px`, borderRadius: 99, fontSize: 30 * u, fontWeight: 600, opacity: enter(0.8, 0.5)}}>{props.subtitle || 'After'}</div>
		</div>
	);
};

/** A hand-drawn marker circle and arrow scribble around a point. Overlay. */
export const ScribbleCircle: React.FC = () => {
	const {w, h, u, accent, props, vertical} = useMotion();
	const {range, enter, exit} = useClock();
	const cx = w * 0.5;
	const cy = h * (vertical ? 0.42 : 0.48);
	const rx = (vertical ? 330 : 380) * u;
	const ry = (vertical ? 230 : 200) * u;
	const d = `M ${cx - rx * 0.2} ${cy - ry} C ${cx + rx * 0.9} ${cy - ry * 1.1}, ${cx + rx * 1.1} ${cy + ry * 0.9}, ${cx} ${cy + ry} C ${cx - rx * 1.1} ${cy + ry * 1.05}, ${cx - rx * 1.05} ${cy - ry * 0.8}, ${cx + rx * 0.15} ${cy - ry * 1.08}`;
	const draw = range(0.1, 0.9, 0, 1, ease.inOut);
	const arrow = range(0.8, 1.3, 0, 1, ease.inOut);
	const ax = cx + rx * 1.05;
	const ay = cy + ry * 1.3;
	const out = exit(0.35);
	return (
		<div style={{position: 'absolute', inset: 0, opacity: 1 - out}}>
			<svg width={w} height={h} style={{position: 'absolute', inset: 0, overflow: 'visible'}}>
				<path d={d} fill="none" stroke={accent} strokeWidth={12 * u} strokeLinecap="round" pathLength={1} strokeDasharray={1} strokeDashoffset={1 - draw} />
				<path d={`M ${ax + 200 * u} ${ay + 120 * u} Q ${ax + 40 * u} ${ay + 90 * u} ${ax - 40 * u} ${ay - 40 * u}`} fill="none" stroke={accent} strokeWidth={10 * u} strokeLinecap="round" pathLength={1} strokeDasharray={1} strokeDashoffset={1 - arrow} />
				<path d={`M ${ax - 40 * u} ${ay - 40 * u} l ${4 * u} ${50 * u} M ${ax - 40 * u} ${ay - 40 * u} l ${46 * u} ${16 * u}`} fill="none" stroke={accent} strokeWidth={10 * u} strokeLinecap="round" opacity={arrow > 0.95 ? 1 : 0} />
			</svg>
			{props.title ? <div style={{position: 'absolute', left: Math.min(ax + 120 * u, w - 260 * u), top: Math.min(ay + 130 * u, h - 140 * u), transform: 'translateX(-50%) rotate(-4deg)', fontFamily: "'MM Space Grotesk', sans-serif", fontSize: 54 * u, fontWeight: 700, color: accent, opacity: enter(1.2, 0.4), whiteSpace: 'nowrap', textShadow: '0 2px 12px rgba(0,0,0,0.25)'}}>{props.title}</div> : null}
		</div>
	);
};
