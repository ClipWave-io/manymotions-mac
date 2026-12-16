import React from 'react';
import {alpha, ease, fitSize, isHighlight, lerp, MaskLine, Mono, MONO, useClock, useMotion, words} from '../lib/core';
import {VideoSlot} from '../lib/slot';

const lines = (s: string) => s.split(/\s*\/\s*|\n/).filter(Boolean);

/** Editorial title: lines rise from masks, a small label and rule frame it. */
export const EditorialTitle: React.FC = () => {
	const {u, props, accent, muted, w, vertical} = useMotion();
	const {enter, exit} = useClock();
	const ls = lines(props.title);
	const longest = Math.max(...ls.map((l) => l.length));
	const fs = fitSize('x'.repeat(longest), w * (vertical ? 0.84 : 0.8), (vertical ? 150 : 190) * u, 0.55);
	const out = exit();
	return (
		<div style={{position: 'absolute', inset: 0, display: 'flex', flexDirection: 'column', justifyContent: 'center', padding: `0 ${(vertical ? 80 : 150) * u}px`, transform: `translateY(${-out * 50 * u}px)`, opacity: 1 - out}}>
			<div style={{display: 'flex', alignItems: 'center', gap: 18 * u, marginBottom: 30 * u}}>
				<div style={{width: 60 * u * enter(0, 0.8), height: 4 * u, background: accent}} />
				<MaskLine p={enter(0.1, 0.7)}><Mono size={24}>{props.label}</Mono></MaskLine>
			</div>
			{ls.map((l, i) => (
				<MaskLine key={i} p={enter(0.15 + i * 0.1, 1)}>
					<div style={{fontSize: fs, fontWeight: 680, letterSpacing: '-0.055em', lineHeight: 0.98, color: i === ls.length - 1 && ls.length > 1 ? accent : undefined}}>{l}</div>
				</MaskLine>
			))}
			<MaskLine p={enter(0.5, 0.9)} style={{marginTop: 36 * u}}>
				<div style={{fontSize: 40 * u, color: muted, letterSpacing: '-0.015em', maxWidth: 1100 * u}}>{props.subtitle}</div>
			</MaskLine>
		</div>
	);
};

/** Wide display title over a photo or clip; letters ripple up in a wave and settle. */
export const RippleDisplay: React.FC = () => {
	const {u, props, w, h, accent} = useMotion();
	const {t, enter, exit, range} = useClock();
	const text = props.title.toUpperCase();
	const fs = fitSize(text, w * 0.92, 300 * u, 0.62);
	const out = exit();
	const zoom = range(0, 4, 1.12, 1, ease.out);
	return (
		<div style={{position: 'absolute', inset: 0, opacity: 1 - out}}>
			{props.video || props.image ? (
				<div style={{position: 'absolute', inset: 0, transform: `scale(${zoom})`}}>
					{props.video ? <VideoSlot startFrom={props.videoStart} style={{inset: 0}} /> : <img src={props.image} style={{width: '100%', height: '100%', objectFit: 'cover'}} />}
					<div style={{position: 'absolute', inset: 0, background: 'linear-gradient(180deg, rgba(0,0,0,0.05), rgba(0,0,0,0.45))'}} />
				</div>
			) : null}
			<div style={{position: 'absolute', left: 0, right: 0, top: h / 2 - fs * 0.55, display: 'flex', justifyContent: 'center', fontFamily: "'MM Anton', 'MM Inter', sans-serif", fontSize: fs, lineHeight: 1.1, letterSpacing: '0.01em', color: props.video || props.image ? '#fff' : undefined}}>
				{text.split('').map((ch, i) => {
					const p = enter(0.1 + i * 0.035, 0.9);
					const wave = Math.sin(t * 5 - i * 0.5) * Math.max(0, 1 - (t - 0.2 - i * 0.035) / 1.6) * 30 * u;
					return <span key={i} style={{display: 'inline-block', whiteSpace: 'pre', opacity: p, transform: `translateY(${(1 - p) * fs * 0.6 + wave}px)`}}>{ch}</span>;
				})}
			</div>
			<div style={{position: 'absolute', left: 0, right: 0, top: h / 2 + fs * 0.62, display: 'flex', justifyContent: 'center'}}>
				<MaskLine p={enter(0.7, 0.8)}><Mono size={28} color={props.video || props.image ? 'rgba(255,255,255,0.85)' : accent}>{props.subtitle}</Mono></MaskLine>
			</div>
		</div>
	);
};

/** Split headline with a radial selector: words orbit on a wheel, the one at the pointer lights up. */
export const RadialSelector: React.FC = () => {
	const {u, props, accent, ink, line, vertical, w, h} = useMotion();
	const {range, enter, exit, total} = useClock();
	const list = props.items.length ? props.items : ['Ideas'];
	const step = 360 / Math.max(list.length, 6);
	const R = (vertical ? 420 : 480) * u;
	const turns = range(0.6, total - 0.6, 0, list.length - 1, ease.inOut);
	const snapped = Math.round(turns);
	const rot = -turns * step;
	const cx = vertical ? w / 2 - R * 0.2 : w * 0.55;
	const cy = vertical ? h * 0.62 : h / 2;
	const out = exit();
	return (
		<div style={{position: 'absolute', inset: 0, opacity: 1 - out}}>
			<div style={{position: 'absolute', ...(vertical ? {left: 80 * u, top: 220 * u} : {left: 130 * u, top: 0, bottom: 0, display: 'flex', alignItems: 'center'})}}>
				<MaskLine p={enter(0, 0.9)}><div style={{fontSize: (vertical ? 110 : 120) * u, fontWeight: 680, letterSpacing: '-0.05em', lineHeight: 1}}>{props.title}</div></MaskLine>
			</div>
			<svg width={w} height={h} style={{position: 'absolute', inset: 0}}>
				<circle cx={cx - R} cy={cy} r={R} fill="none" stroke={line} strokeWidth={2 * u} strokeDasharray={`${3 * u} ${10 * u}`} opacity={enter(0.2, 1)} />
			</svg>
			{list.map((word, i) => {
				const a = ((i * step + rot) * Math.PI) / 180;
				const x = cx - R + Math.cos(a) * R;
				const y = cy + Math.sin(a) * R;
				const on = i === snapped;
				const vis = Math.cos(a) > -0.2 ? 1 : 0;
				return (
					<div key={i} style={{position: 'absolute', left: x, top: y, transform: `translate(${24 * u}px, -50%) rotate(${(i * step + rot)}deg)`, transformOrigin: `${-24 * u}px 50%`, fontSize: (on ? 92 : 64) * u, fontWeight: on ? 700 : 500, letterSpacing: '-0.04em', color: on ? accent : alpha(ink, 0.25), whiteSpace: 'nowrap', opacity: vis * enter(0.3, 0.8), transition: 'none'}}>
						{word}
					</div>
				);
			})}
			<div style={{position: 'absolute', left: cx - 20 * u, top: cy - 10 * u, width: 0, height: 0, borderTop: `${10 * u}px solid transparent`, borderBottom: `${10 * u}px solid transparent`, borderLeft: `${18 * u}px solid ${accent}`, opacity: enter(0.4, 0.5)}} />
		</div>
	);
};

/** Spaced monospaced end card: brand line, url and a ticking frame counter. */
export const MonoEndCard: React.FC = () => {
	const {u, props, accent, muted, line, w} = useMotion();
	const {enter, exit, frame} = useClock();
	const text = props.title.toUpperCase();
	const fs = fitSize(text, w * 0.8, 96 * u, 0.62 + 0.4);
	const out = exit(0.6);
	return (
		<div style={{position: 'absolute', inset: 0, display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', opacity: 1 - out}}>
			<div style={{fontFamily: MONO, fontSize: fs, fontWeight: 500, letterSpacing: `${enter(0, 1.6) * 0.4 + 0.1}em`, opacity: enter(0, 0.8)}}>{text}</div>
			<div style={{width: 520 * u * enter(0.4, 1), height: 2 * u, background: line, margin: `${36 * u}px 0`}} />
			<div style={{display: 'flex', gap: 40 * u, opacity: enter(0.7, 0.8)}}>
				<Mono size={24} color={accent}>{props.url}</Mono>
				<Mono size={24} color={muted}>{props.subtitle}</Mono>
				<Mono size={24} color={muted}>{String(frame).padStart(4, '0')}</Mono>
			</div>
		</div>
	);
};

/** Headline in two halves: the first words rise, the rest drop, and a tag opens between them. */
export const SplitHeadline: React.FC = () => {
	const {u, props, accent, w, h} = useMotion();
	const {range, enter, exit} = useClock();
	const list = words(props.title);
	const cut = Math.max(1, Math.ceil(list.length / 2));
	const top = list.slice(0, cut).join(' ');
	const bottom = list.slice(cut).join(' ');
	const fs = fitSize(top.length > bottom.length ? top : bottom, w * 0.84, 240 * u, 0.55);
	const open = range(0.8, 1.5, 0, 1, ease.inOut);
	const gap = fs * 0.36 * open;
	const out = exit();
	const row = (text: string, dir: -1 | 1, delay: number) => (
		<div style={{position: 'absolute', left: 0, right: 0, top: h / 2 + (dir < 0 ? -fs * 0.98 - gap : gap * 1 + fs * 0.02), height: fs * 1.05, overflow: 'hidden', display: 'flex', justifyContent: 'center'}}>
			<div style={{fontSize: fs, fontWeight: 760, letterSpacing: '-0.06em', lineHeight: 1.05, color: dir > 0 ? accent : undefined, transform: `translateY(${(1 - enter(delay, 0.9)) * 105}%)`}}>{text}</div>
		</div>
	);
	return (
		<div style={{position: 'absolute', inset: 0, opacity: 1 - out}}>
			{row(top, -1, 0)}
			{bottom ? row(bottom, 1, 0.12) : null}
			<div style={{position: 'absolute', left: 0, right: 0, top: h / 2 - gap, height: gap * 2, display: 'flex', alignItems: 'center', justifyContent: 'center', overflow: 'hidden'}}>
				<div style={{background: props.ink, color: props.background, padding: `${10 * u}px ${30 * u}px`, borderRadius: 99, fontSize: 40 * u, fontWeight: 600, letterSpacing: '-0.01em', opacity: enter(1.2, 0.5), transform: `scale(${lerp(0.8, 1, enter(1.2, 0.5))})`}}>{props.subtitle}</div>
			</div>
		</div>
	);
};

/** One word echoed in stacked outlines that collapse into the solid word. */
export const OutlineStack: React.FC = () => {
	const {u, props, accent, ink, w} = useMotion();
	const {range, exit} = useClock();
	const text = props.title.toUpperCase();
	const fs = fitSize(text, w * 0.84, 260 * u, 0.6);
	const collapse = range(0.3, 1.6, 0, 1, ease.inOut);
	const out = exit();
	const copies = 6;
	return (
		<div style={{position: 'absolute', inset: 0, display: 'flex', alignItems: 'center', justifyContent: 'center', opacity: 1 - out}}>
			{Array.from({length: copies}, (_, i) => {
				const k = i - (copies - 1) / 2;
				const solid = i === Math.floor(copies / 2);
				return (
					<div key={i} style={{position: 'absolute', fontFamily: "'MM Anton', sans-serif", fontSize: fs, letterSpacing: '0.01em', lineHeight: 1, transform: `translateY(${k * fs * 0.6 * (1 - collapse)}px)`, color: solid ? ink : 'transparent', WebkitTextStroke: solid ? undefined : `${2.5 * u}px ${k < 0 ? accent : alpha(ink, 0.5)}`, opacity: solid ? 1 : 1 - collapse * 0.9, zIndex: solid ? 2 : 1}}>
						{text}
					</div>
				);
			})}
			<div style={{position: 'absolute', bottom: 160 * u, opacity: collapse}}><Mono size={26} color={accent}>{props.subtitle}</Mono></div>
		</div>
	);
};

/** Headline with a marker stroke sweeping behind the highlighted words. */
export const MarkerHighlight: React.FC = () => {
	const {u, props, accent, w, vertical} = useMotion();
	const {enter, exit, range} = useClock();
	const list = words(props.title);
	const fs = Math.min((vertical ? 130 : 140) * u, (w * 0.84 * (vertical ? 4 : 2)) / Math.max(10, props.title.length * 0.55));
	const sweep = range(0.9, 1.5, 0, 1, ease.inOut);
	const out = exit();
	return (
		<div style={{position: 'absolute', inset: 0, display: 'flex', flexWrap: 'wrap', alignContent: 'center', justifyContent: vertical ? 'flex-start' : 'center', gap: `${fs * 0.1}px ${fs * 0.26}px`, padding: `0 ${(vertical ? 80 : 180) * u}px`, opacity: 1 - out}}>
			{list.map((wd, i) => {
				const p = enter(0.1 + i * 0.06, 0.8);
				const hi = isHighlight(wd, props.highlight, i, list.length);
				return (
					<span key={i} style={{position: 'relative', fontSize: fs, fontWeight: 680, letterSpacing: '-0.05em', lineHeight: 1.05, display: 'inline-block', opacity: p, transform: `translateY(${(1 - p) * 30 * u}px)`, color: hi && sweep > 0.5 ? '#fff' : undefined}}>
						{hi && <span style={{position: 'absolute', left: -0.08 * fs, right: -0.08 * fs, top: '12%', bottom: '4%', background: accent, transformOrigin: 'left', transform: `scaleX(${sweep}) skewX(-6deg)`, borderRadius: 8 * u, zIndex: -1}} />}
						<span style={{position: 'relative'}}>{wd}</span>
					</span>
				);
			})}
		</div>
	);
};

/** Chapter card: a large index number counts in beside the chapter title. */
export const ChapterCard: React.FC = () => {
	const {u, props, accent, muted, line, vertical} = useMotion();
	const {enter, exit, range} = useClock();
	const num = String(Math.round(range(0.1, 0.8, 0, props.value, ease.out))).padStart(2, '0');
	const out = exit();
	return (
		<div style={{position: 'absolute', inset: 0, display: 'flex', flexDirection: vertical ? 'column' : 'row', alignItems: vertical ? 'flex-start' : 'center', justifyContent: 'center', gap: 60 * u, padding: `0 ${(vertical ? 80 : 160) * u}px`, opacity: 1 - out}}>
			<div style={{fontFamily: MONO, fontSize: 280 * u, fontWeight: 300, letterSpacing: '-0.06em', color: accent, lineHeight: 1, opacity: enter(0, 0.6)}}>{num}</div>
			<div style={{borderLeft: vertical ? 'none' : `${2 * u}px solid ${line}`, paddingLeft: vertical ? 0 : 60 * u}}>
				<MaskLine p={enter(0.3, 0.7)}><Mono size={26} color={muted}>{props.label}</Mono></MaskLine>
				<MaskLine p={enter(0.4, 0.9)} style={{marginTop: 16 * u}}>
					<div style={{fontSize: 110 * u, fontWeight: 680, letterSpacing: '-0.05em', lineHeight: 1}}>{props.title}</div>
				</MaskLine>
			</div>
		</div>
	);
};

/** Subscribe call to action: a cursor glides in, presses, the button flips to subscribed and a bell rings. Overlay. */
export const SubscribeCTA: React.FC = () => {
	const {u, props, accent, w, h, vertical} = useMotion();
	const {range, pop, exit, t} = useClock();
	const appear = pop(0.05, 12, 0.6);
	const cursor = range(0.5, 1.3, 0, 1, ease.inOut);
	const press = range(1.3, 1.42, 0, 1) - range(1.42, 1.6, 0, 1);
	const done = t > 1.42;
	const bell = done ? Math.sin((t - 1.6) * 30) * Math.max(0, 1 - (t - 1.6) * 1.6) * 22 : 0;
	const cx = w / 2;
	const cy = vertical ? h * 0.72 : h * 0.8;
	const out = exit(0.4);
	return (
		<div style={{position: 'absolute', inset: 0, opacity: 1 - out}}>
			<div style={{position: 'absolute', left: cx, top: cy, transform: `translate(-50%, -50%) scale(${appear * (1 - press * 0.06)})`, display: 'flex', alignItems: 'center', gap: 18 * u}}>
				<div style={{background: done ? '#2a2a2a' : accent, color: '#fff', borderRadius: 99, padding: `${22 * u}px ${50 * u}px`, fontSize: 44 * u, fontWeight: 700, letterSpacing: '-0.01em', boxShadow: `0 ${16 * u}px ${40 * u}px rgba(0,0,0,0.25)`}}>
					{done ? props.subtitle || 'Subscribed' : props.title || 'Subscribe'}
				</div>
				<div style={{width: 92 * u, height: 92 * u, borderRadius: 99, background: '#2a2a2a', display: 'flex', alignItems: 'center', justifyContent: 'center', transform: `rotate(${bell}deg) scale(${done ? pop(1.5, 10, 0.5) : 0})`}}>
					<svg width={46 * u} height={46 * u} viewBox="0 0 24 24" fill="#fff"><path d="M12 22a2.5 2.5 0 0 0 2.4-2h-4.8A2.5 2.5 0 0 0 12 22Zm7-6V11a7 7 0 0 0-5.5-6.8V3.5a1.5 1.5 0 0 0-3 0v.7A7 7 0 0 0 5 11v5l-2 2v1h18v-1Z" /></svg>
				</div>
			</div>
			<svg width={56 * u} height={56 * u} viewBox="0 0 24 24" style={{position: 'absolute', left: lerp(w * 0.85, cx + 10 * u, cursor), top: lerp(h * 1.05, cy + 6 * u, cursor), transform: `scale(${1 - press * 0.15})`, filter: 'drop-shadow(0 4px 8px rgba(0,0,0,0.35))'}}>
				<path d="M4 2l15 9.5-6.6 1.4 3.9 7.2-2.7 1.4-3.9-7.2L4 19Z" fill="#fff" stroke="#111" strokeWidth={1.3} strokeLinejoin="round" />
			</svg>
		</div>
	);
};

/** Logo reveal: a shape wipe uncovers the mark, the wordmark tracks in after it. */
export const LogoReveal: React.FC = () => {
	const {u, props, accent, ink} = useMotion();
	const {range, enter, exit, pop} = useClock();
	const wipe = range(0, 0.8, 0, 1, ease.inOut);
	const uncover = range(0.6, 1.3, 0, 1, ease.inOut);
	const out = exit();
	const mark = props.label || props.title.slice(0, 1);
	const {vertical, w} = useMotion();
	const size = 220 * u;
	const word = Math.min(140 * u, (vertical ? w * 0.84 : w * 0.84 - size - 50 * u) / Math.max(3, props.title.length * 0.6));
	return (
		<div style={{position: 'absolute', inset: 0, display: 'flex', flexDirection: vertical ? 'column' : 'row', alignItems: 'center', justifyContent: 'center', gap: 50 * u, opacity: 1 - out, transform: `scale(${1 + out * 0.05})`}}>
			<div style={{position: 'relative', width: size, height: size}}>
				{props.image ? (
					<img src={props.image} style={{width: '100%', height: '100%', objectFit: 'contain', clipPath: `inset(${(1 - uncover) * 100}% 0 0 0)`}} />
				) : (
					<div style={{width: '100%', height: '100%', borderRadius: 54 * u, background: ink, color: props.background, display: 'flex', alignItems: 'center', justifyContent: 'center', fontSize: 150 * u, fontWeight: 760, letterSpacing: '-0.06em', clipPath: `inset(${(1 - uncover) * 100}% 0 0 0 round ${54 * u}px)`, transform: `scale(${lerp(0.8, 1, pop(0.6, 12))})`}}>
						{mark}
					</div>
				)}
				<div style={{position: 'absolute', left: 0, right: 0, bottom: 0, height: '100%', background: accent, borderRadius: 54 * u, transformOrigin: 'bottom', transform: `scaleY(${wipe * (1 - uncover)})`}} />
			</div>
			<div style={{overflow: 'hidden'}}>
				<div style={{fontSize: word, fontWeight: 720, letterSpacing: `${lerp(0.2, -0.05, enter(1.0, 1.2))}em`, opacity: enter(1.0, 0.8), whiteSpace: 'nowrap'}}>{props.title}</div>
				<MaskLine p={enter(1.4, 0.8)}><Mono size={24}>{props.subtitle}</Mono></MaskLine>
			</div>
		</div>
	);
};

/** End card: headline, link pill and a pulsing action button. */
export const EndCard: React.FC = () => {
	const {u, props, accent, muted, vertical} = useMotion();
	const {enter, t, pop} = useClock();
	const pulse = 1 + Math.max(0, Math.sin((t - 1.4) * 4)) * 0.03 * (t > 1.4 ? 1 : 0);
	const ls = lines(props.title);
	return (
		<div style={{position: 'absolute', inset: 0, display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', textAlign: 'center', padding: `0 ${(vertical ? 70 : 200) * u}px`}}>
			{ls.map((l, i) => (
				<MaskLine key={i} p={enter(0.1 + i * 0.1, 0.9)}>
					<div style={{fontSize: (vertical ? 120 : 140) * u, fontWeight: 700, letterSpacing: '-0.055em', lineHeight: 1}}>{l}</div>
				</MaskLine>
			))}
			<MaskLine p={enter(0.4, 0.8)} style={{marginTop: 30 * u}}>
				<div style={{fontSize: 40 * u, color: muted}}>{props.subtitle}</div>
			</MaskLine>
			<div style={{marginTop: 60 * u, display: 'flex', flexDirection: vertical ? 'column' : 'row', alignItems: 'center', gap: 24 * u}}>
				<div style={{background: accent, color: '#fff', borderRadius: 99, padding: `${24 * u}px ${54 * u}px`, fontSize: 42 * u, fontWeight: 680, transform: `scale(${pop(0.8, 12) * pulse})`}}>{props.name || 'Get started'}</div>
				<div style={{fontFamily: MONO, fontSize: 30 * u, letterSpacing: '0.06em', opacity: enter(1.0, 0.6)}}>{props.url}</div>
			</div>
		</div>
	);
};

/** Aperture blades open from the centre to reveal the title (or the clip) behind them. */
export const ApertureOpen: React.FC = () => {
	const {u, props, accent, ink, w, h} = useMotion();
	const {range, enter, exit} = useClock();
	const open = range(0.2, 1.4, 0, 1, ease.inOut);
	const blades = 7;
	const R = Math.hypot(w, h);
	const hole = open * R * 0.6;
	const out = exit();
	return (
		<div style={{position: 'absolute', inset: 0, opacity: 1 - out}}>
			{props.video ? <VideoSlot startFrom={props.videoStart} style={{inset: 0}} /> : null}
			<div style={{position: 'absolute', inset: 0, display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center'}}>
				<MaskLine p={enter(0.9, 0.9)}><div style={{fontSize: 170 * u, fontWeight: 720, letterSpacing: '-0.055em', color: props.video ? '#fff' : undefined}}>{props.title}</div></MaskLine>
				<MaskLine p={enter(1.1, 0.8)}><Mono size={26} color={props.video ? 'rgba(255,255,255,0.85)' : accent}>{props.subtitle}</Mono></MaskLine>
			</div>
			<svg width={w} height={h} style={{position: 'absolute', inset: 0}}>
				{Array.from({length: blades}, (_, i) => {
					const a = (i / blades) * Math.PI * 2 + open * 1.2;
					const ox = w / 2 + Math.cos(a) * hole;
					const oy = h / 2 + Math.sin(a) * hole;
					const tx = Math.cos(a + Math.PI / 2) * R;
					const ty = Math.sin(a + Math.PI / 2) * R;
					const bx = Math.cos(a) * R;
					const by = Math.sin(a) * R;
					return <path key={i} d={`M ${ox - tx} ${oy - ty} L ${ox + tx} ${oy + ty} L ${ox + tx + bx} ${oy + ty + by} L ${ox - tx + bx} ${oy - ty + by} Z`} fill={i % 2 ? ink : alpha(ink, 0.92)} stroke={alpha(accent, 0.9)} strokeWidth={2 * u} />;
				})}
			</svg>
		</div>
	);
};
