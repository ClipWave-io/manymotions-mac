import React from 'react';
import {alpha, ease, isHighlight, lerp, MaskLine, Mono, useClock, useMotion, words} from '../lib/core';
import {VideoSlot} from '../lib/slot';
import {Odometer} from './motion';

/** Presenter panel geometry shared by the split layouts: right half on 16:9, top on 9:16, right 55% on 1:1. */
const usePanel = (side: 'left' | 'right' = 'right') => {
	const {w, h, u, vertical} = useMotion();
	const {range} = useClock();
	const g = 28 * u;
	const p = range(0, 0.9, 0, 1, ease.out);
	if (vertical) {
		const ph = h * 0.56;
		return {p, box: {left: g, top: g, width: w - g * 2, height: lerp(h - g * 2, ph - g, p)}, text: {left: 0, top: ph, width: w, height: h - ph}};
	}
	const pw = w * 0.5;
	const left = side === 'right' ? lerp(g, w - pw, p) : g;
	return {
		p,
		box: {left, top: g, width: lerp(w - g * 2, pw - g, p), height: h - g * 2},
		text: side === 'right' ? {left: 0, top: 0, width: w - pw, height: h} : {left: pw, top: 0, width: w - pw, height: h},
	};
};

const Panel: React.FC<{side?: 'left' | 'right'; children: React.ReactNode}> = ({side = 'right', children}) => {
	const {props} = useMotion();
	const {box, text} = usePanel(side);
	return (
		<>
			<VideoSlot startFrom={props.videoStart} radius={36} style={box} />
			<div style={{position: 'absolute', ...text, display: 'flex', flexDirection: 'column', justifyContent: 'center'}}>{children}</div>
		</>
	);
};

/** Presenter on one side, the spoken words land big on the other, one phrase at a time. */
export const SplitWords: React.FC = () => {
	const {u, props, accent, vertical} = useMotion();
	const {t, total} = useClock();
	const phrases = props.items.length ? props.items : [props.title];
	const span = (total - 0.9) / phrases.length;
	const idx = Math.min(phrases.length - 1, Math.max(0, Math.floor((t - 0.7) / span)));
	const local = t - 0.7 - idx * span;
	const list = words(phrases[idx]);
	return (
		<Panel>
			<div style={{padding: `0 ${(vertical ? 80 : 110) * u}px`, display: 'flex', flexWrap: 'wrap', gap: `${8 * u}px ${26 * u}px`, alignContent: 'center'}}>
				{list.map((wd, i) => {
					const p = ease.out(Math.min(1, Math.max(0, (local - i * 0.12) / 0.45)));
					const hi = isHighlight(wd, props.highlight, i, list.length);
					return (
						<span key={idx + '-' + i} style={{fontSize: (vertical ? 120 : 124) * u, fontWeight: 700, letterSpacing: '-0.05em', lineHeight: 1, color: hi ? accent : undefined, opacity: p, transform: `translateY(${(1 - p) * 50 * u}px)`, display: 'inline-block'}}>
							{wd}
						</span>
					);
				})}
			</div>
		</Panel>
	);
};

/** Presenter beside a branch diagram: a root label fans out into connected leaves. */
export const BranchPanel: React.FC = () => {
	const {u, props, accent, ink, line, vertical} = useMotion();
	const {range, pop} = useClock();
	const leaves = props.items.slice(0, 4);
	const H = vertical ? 700 * u : 760 * u;
	const W = vertical ? 900 * u : 780 * u;
	const rootY = H / 2;
	return (
		<Panel side="left">
			<div style={{position: 'relative', width: W, height: H, margin: '0 auto'}}>
				<svg width={W} height={H} style={{position: 'absolute', inset: 0}}>
					{leaves.map((_, i) => {
						const y = (H * (i + 0.5)) / leaves.length;
						const d = range(0.9 + i * 0.12, 1.7 + i * 0.12, 0, 1, ease.inOut);
						return <path key={i} d={`M ${W * 0.34} ${rootY} C ${W * 0.5} ${rootY} ${W * 0.46} ${y} ${W * 0.6} ${y}`} fill="none" stroke={i === 0 ? accent : alpha(ink, 0.35)} strokeWidth={4 * u} pathLength={1} strokeDasharray={1} strokeDashoffset={1 - d} />;
					})}
				</svg>
				<div style={{position: 'absolute', left: 0, top: rootY, width: W * 0.34, transform: `translateY(-50%) scale(${pop(0.6, 13)})`, transformOrigin: 'left center', background: ink, color: props.background, borderRadius: 20 * u, padding: `${22 * u}px ${24 * u}px`, fontSize: 36 * u, fontWeight: 640, letterSpacing: '-0.02em'}}>
					{props.title}
				</div>
				{leaves.map((leaf, i) => {
					const y = (H * (i + 0.5)) / leaves.length;
					const s = pop(1.5 + i * 0.14, 13);
					return (
						<div key={i} style={{position: 'absolute', left: W * 0.6, top: y, transform: `translateY(-50%) scale(${s})`, transformOrigin: 'left center', border: `${2.5 * u}px solid ${i === 0 ? accent : line}`, color: i === 0 ? accent : ink, borderRadius: 16 * u, padding: `${16 * u}px ${22 * u}px`, fontSize: 32 * u, fontWeight: 560, whiteSpace: 'nowrap', background: props.background}}>
							{leaf}
						</div>
					);
				})}
			</div>
		</Panel>
	);
};

/** Presenter beside a big rolling number and its caption. */
export const PresenterNumber: React.FC = () => {
	const {u, props, muted, vertical} = useMotion();
	const {enter} = useClock();
	return (
		<Panel>
			<div style={{padding: `0 ${(vertical ? 80 : 120) * u}px`}}>
				<MaskLine p={enter(0.7, 0.7)}><Mono size={24}>{props.label}</Mono></MaskLine>
				<div style={{marginTop: 14 * u}}><Odometer size={vertical ? 300 : 280} align="left" /></div>
				<MaskLine p={enter(1.4, 0.8)} style={{marginTop: 18 * u}}>
					<div style={{fontSize: 42 * u, color: muted, fontWeight: 500, letterSpacing: '-0.02em', maxWidth: 700 * u}}>{props.subtitle}</div>
				</MaskLine>
			</div>
		</Panel>
	);
};

/** Presenter beside a typewriter hero word under a small lead-in. */
export const PresenterTypewriter: React.FC = () => {
	const {u, props, accent, vertical} = useMotion();
	const {t, enter, range} = useClock();
	const word = props.highlight || props.title;
	const n = Math.floor(range(0.9, 0.9 + word.length * 0.07, 0, word.length, (x) => x));
	const caret = Math.floor(t * 2.2) % 2 === 0 || n < word.length;
	const {w} = useMotion();
	const avail = (vertical ? w : w * 0.5) - (vertical ? 160 : 200) * u;
	const hero = Math.min((vertical ? 150 : 140) * u, avail / Math.max(4, (word.length + 1) * 0.56));
	return (
		<Panel>
			<div style={{padding: `0 ${(vertical ? 80 : 120) * u}px`}}>
				<MaskLine p={enter(0.6, 0.7)}>
					<div style={{fontSize: 54 * u, fontWeight: 500, letterSpacing: '-0.03em'}}>{props.subtitle}</div>
				</MaskLine>
				<div style={{fontSize: hero, fontWeight: 720, letterSpacing: '-0.055em', lineHeight: 1.05, color: accent, marginTop: 6 * u, whiteSpace: 'nowrap'}}>
					{word.slice(0, n)}
					<span style={{display: 'inline-block', width: 8 * u, height: '0.85em', background: accent, marginLeft: 8 * u, verticalAlign: '-0.06em', opacity: caret ? 1 : 0}} />
				</div>
			</div>
		</Panel>
	);
};

/** Full-frame presenter shrinks into an editorial frame beside the title and label. */
export const FramedPresenter: React.FC = () => {
	const {u, props, w, h, accent, muted, vertical} = useMotion();
	const {range, enter} = useClock();
	const p = range(0.2, 1.2, 0, 1, ease.inOut);
	const g = 0;
	const target = vertical
		? {left: 70 * u, top: 360 * u, width: w - 140 * u, height: h * 0.5}
		: {left: w * 0.46, top: 110 * u, width: w * 0.54 - 110 * u, height: h - 220 * u};
	const box = {
		left: lerp(g, target.left, p),
		top: lerp(g, target.top, p),
		width: lerp(w, target.width, p),
		height: lerp(h, target.height, p),
	};
	return (
		<>
			<VideoSlot startFrom={props.videoStart} radius={lerp(0, 34, p)} style={box} />
			<div style={{position: 'absolute', ...(vertical ? {left: 70 * u, top: 110 * u, right: 70 * u} : {left: 120 * u, top: 0, bottom: 0, width: w * 0.46 - 200 * u}), display: 'flex', flexDirection: 'column', justifyContent: vertical ? 'flex-start' : 'center'}}>
				<MaskLine p={enter(0.9, 0.7)}><Mono size={24} color={accent}>{props.label}</Mono></MaskLine>
				<MaskLine p={enter(1.0, 0.9)} style={{marginTop: 18 * u}}>
					<div style={{fontSize: Math.min((vertical ? 88 : 96) * u, (vertical ? w - 140 * u : w * 0.46 - 200 * u) / Math.max(4, Math.max(...words(props.title).map((x) => x.length)) * 0.58)), fontWeight: 660, letterSpacing: '-0.05em', lineHeight: 1}}>{props.title}</div>
				</MaskLine>
				{!vertical && (
					<MaskLine p={enter(1.2, 0.9)} style={{marginTop: 26 * u}}>
						<div style={{fontSize: 36 * u, color: muted, lineHeight: 1.35}}>{props.subtitle}</div>
					</MaskLine>
				)}
			</div>
			{vertical && (
				<div style={{position: 'absolute', left: 70 * u, right: 70 * u, top: target.top + target.height + 50 * u}}>
					<MaskLine p={enter(1.2, 0.9)}><div style={{fontSize: 40 * u, color: muted, lineHeight: 1.35}}>{props.subtitle}</div></MaskLine>
				</div>
			)}
		</>
	);
};

/** Word-by-word caption for a talking head; the current word is boxed in accent. Overlay. */
export const TalkingCaption: React.FC = () => {
	const {u, props, accent, vertical, w} = useMotion();
	const {t, total, enter, exit} = useClock();
	const list = words(props.title);
	const per = Math.max(0.18, (total - 0.6) / list.length);
	const cur = Math.min(list.length - 1, Math.floor(Math.max(0, t - 0.2) / per));
	const chunk = vertical ? 3 : 5;
	const start = Math.floor(cur / chunk) * chunk;
	const shown = list.slice(start, start + chunk);
	const out = exit(0.3);
	return (
		<div style={{position: 'absolute', left: 0, right: 0, bottom: (vertical ? 520 : 120) * u, display: 'flex', justifyContent: 'center', opacity: enter(0, 0.3) * (1 - out)}}>
			<div style={{display: 'flex', flexWrap: 'wrap', justifyContent: 'center', gap: 6 * u, maxWidth: w * 0.86}}>
				{shown.map((wd, i) => {
					const on = start + i === cur;
					const past = start + i <= cur;
					return (
						<span key={start + i} style={{fontSize: (vertical ? 92 : 76) * u, fontWeight: 760, letterSpacing: '-0.03em', textTransform: 'uppercase', padding: `${2 * u}px ${14 * u}px`, borderRadius: 14 * u, background: on ? accent : 'transparent', color: '#fff', opacity: past ? 1 : 0.55, textShadow: on ? 'none' : `0 ${4 * u}px ${18 * u}px rgba(0,0,0,0.45)`, transform: `scale(${on ? 1.06 : 1})`}}>
							{wd}
						</span>
					);
				})}
			</div>
		</div>
	);
};

/** A fanned carousel of tilted cards slides past; the centre card straightens. Items are card titles. */
export const TiltedCarousel: React.FC = () => {
	const {u, props, accent, ink, w, h, vertical} = useMotion();
	const {range, enter, exit} = useClock();
	const cards = props.items.length ? props.items : ['One', 'Two', 'Three'];
	const pos = range(0.2, Math.max(1.5, cards.length * 0.6), -1.2, cards.length - 1, ease.inOut);
	const cw = (vertical ? 560 : 380) * u;
	const ch = cw * 1.25;
	const out = exit();
	return (
		<div style={{position: 'absolute', inset: 0, opacity: 1 - out}}>
			<div style={{position: 'absolute', left: 0, right: 0, top: (vertical ? 200 : 50) * u, textAlign: 'center', zIndex: 200}}>
				<MaskLine p={enter(0, 0.8)}><div style={{fontSize: 66 * u, fontWeight: 640, letterSpacing: '-0.045em'}}>{props.title}</div></MaskLine>
			</div>
			{cards.map((c, i) => {
				const d = i - pos;
				const focus = Math.max(0, 1 - Math.abs(d));
				const hot = focus > 0.5;
				return (
					<div key={i} style={{position: 'absolute', left: w / 2 + d * cw * 0.78 - cw / 2, top: h / 2 - ch / 2 + (vertical ? 120 : 70) * u + Math.abs(d) * 40 * u, width: cw, height: ch, borderRadius: 34 * u, background: hot ? accent : ink, color: '#fff', transform: `rotate(${d * 7}deg) scale(${lerp(0.82, 1, focus)})`, zIndex: Math.round(100 - Math.abs(d) * 10), boxShadow: `0 ${30 * u}px ${70 * u}px rgba(0,0,0,${0.12 + focus * 0.12})`, padding: 40 * u, display: 'flex', flexDirection: 'column', justifyContent: 'space-between'}}>
						<Mono size={22} color="rgba(255,255,255,0.7)">{String(i + 1).padStart(2, '0')} / {String(cards.length).padStart(2, '0')}</Mono>
						<div style={{fontSize: 64 * u, fontWeight: 660, letterSpacing: '-0.04em', lineHeight: 1.02}}>{c}</div>
					</div>
				);
			})}
		</div>
	);
};

/** Clean lower third: name rises from a mask, role slides after, a hairline grows. Overlay. */
export const LowerThird: React.FC = () => {
	const {u, props, accent, vertical} = useMotion();
	const {enter, exit, range} = useClock();
	const out = exit(0.5);
	const panel = range(0, 0.7, 0, 1, ease.out);
	return (
		<div style={{position: 'absolute', left: (vertical ? 60 : 110) * u, bottom: (vertical ? 460 : 110) * u, opacity: 1 - out, transform: `translateX(${-out * 40 * u}px)`}}>
			<div style={{position: 'relative', padding: `${26 * u}px ${36 * u}px ${28 * u}px ${36 * u}px`, borderRadius: 22 * u, overflow: 'hidden'}}>
				<div style={{position: 'absolute', inset: 0, background: 'rgba(255,255,255,0.94)', transformOrigin: 'left', transform: `scaleX(${panel})`, borderRadius: 22 * u}} />
				<div style={{position: 'relative', color: '#111'}}>
					<MaskLine p={enter(0.25, 0.7)}><div style={{fontSize: 54 * u, fontWeight: 650, letterSpacing: '-0.035em'}}>{props.name}</div></MaskLine>
					<div style={{display: 'flex', alignItems: 'center', gap: 14 * u, marginTop: 8 * u}}>
						<div style={{width: 34 * u * enter(0.45, 0.6), height: 4 * u, background: accent, borderRadius: 4 * u}} />
						<MaskLine p={enter(0.5, 0.7)}><Mono size={22} color="#555">{props.role}</Mono></MaskLine>
					</div>
				</div>
			</div>
		</div>
	);
};

/** Bold lower third: an accent bar wipes on carrying the name, role on a dark tab below. Overlay. */
export const LowerThirdBar: React.FC = () => {
	const {u, props, accent, vertical} = useMotion();
	const {range, exit, enter} = useClock();
	const out = exit(0.5);
	const a = range(0, 0.55, 0, 1, ease.out);
	const b = range(0.2, 0.75, 0, 1, ease.out);
	return (
		<div style={{position: 'absolute', left: (vertical ? 60 : 100) * u, bottom: (vertical ? 460 : 120) * u, clipPath: `inset(0 ${out * 100}% 0 0)`}}>
			<div style={{background: accent, color: '#fff', padding: `${16 * u}px ${30 * u}px`, fontSize: 58 * u, fontWeight: 760, letterSpacing: '-0.03em', textTransform: 'uppercase', clipPath: `inset(0 ${(1 - a) * 100}% 0 0)`, display: 'inline-block'}}>
				<span style={{opacity: enter(0.25, 0.4)}}>{props.name}</span>
			</div>
			<div />
			<div style={{background: '#111', color: '#fff', padding: `${12 * u}px ${30 * u}px`, fontSize: 28 * u, fontWeight: 520, letterSpacing: '0.02em', clipPath: `inset(0 ${(1 - b) * 100}% 0 0)`, display: 'inline-block'}}>
				<span style={{opacity: enter(0.45, 0.4)}}>{props.role}</span>
			</div>
		</div>
	);
};

/** Social comments pop in as bubbles with avatar initials and likes. Items are "handle|comment". Overlay. */
export const CommentPops: React.FC = () => {
	const {u, props, accent, vertical, w} = useMotion();
	const {pop, exit, total} = useClock();
	const list = props.items.slice(0, 4).map((it) => {
		const [hdl, txt] = it.split('|');
		return {hdl: hdl.trim(), txt: (txt ?? '').trim()};
	});
	const gap = Math.min(0.7, (total - 1) / Math.max(1, list.length));
	const out = exit(0.35);
	const colors = [accent, '#1F6FEB', '#2DA44E', '#8250DF'];
	return (
		<div style={{position: 'absolute', left: vertical ? 50 * u : 'auto', right: vertical ? 50 * u : 90 * u, top: vertical ? 300 * u : 120 * u, width: vertical ? w - 100 * u : 760 * u, display: 'flex', flexDirection: 'column', gap: 22 * u, opacity: 1 - out}}>
			{list.map((c, i) => {
				const s = pop(0.15 + i * gap, 12, 0.6);
				return (
					<div key={i} style={{display: 'flex', gap: 20 * u, alignItems: 'flex-start', background: '#fff', color: '#111', borderRadius: 26 * u, padding: `${20 * u}px ${26 * u}px`, boxShadow: `0 ${18 * u}px ${44 * u}px rgba(0,0,0,0.18)`, transform: `translateY(${(1 - s) * 40 * u}px) scale(${lerp(0.85, 1, s)})`, opacity: Math.min(1, s * 1.5), transformOrigin: 'right center'}}>
						<div style={{width: 64 * u, height: 64 * u, borderRadius: 99, background: colors[i % 4], color: '#fff', display: 'flex', alignItems: 'center', justifyContent: 'center', fontSize: 30 * u, fontWeight: 700, flexShrink: 0}}>{c.hdl.replace('@', '').slice(0, 1).toUpperCase()}</div>
						<div style={{flex: 1}}>
							<div style={{fontSize: 24 * u, fontWeight: 650, color: '#555'}}>{c.hdl}</div>
							<div style={{fontSize: 34 * u, fontWeight: 500, lineHeight: 1.25, marginTop: 4 * u}}>{c.txt}</div>
						</div>
						<div style={{fontSize: 28 * u, color: accent, fontWeight: 600, alignSelf: 'center'}}>♥ {Math.round(lerp(0, 120 + i * 371, Math.min(1, s)))}</div>
					</div>
				);
			})}
		</div>
	);
};

/** A call-out: a ring pulses on a point, a leader line draws to a label. Overlay. */
export const CallOut: React.FC = () => {
	const {u, props, accent, w, h, vertical} = useMotion();
	const {range, pop, exit, enter} = useClock();
	const px = w * (vertical ? 0.5 : 0.36);
	const py = h * (vertical ? 0.42 : 0.5);
	const lx = vertical ? px + 60 * u : px + 360 * u;
	const ly = vertical ? py - 360 * u : py - 220 * u;
	const draw = range(0.4, 1.0, 0, 1, ease.inOut);
	const ring = pop(0.1, 10, 0.6);
	const out = exit(0.35);
	return (
		<div style={{position: 'absolute', inset: 0, opacity: 1 - out}}>
			<svg width={w} height={h} style={{position: 'absolute', inset: 0}}>
				<circle cx={px} cy={py} r={70 * u * ring} fill="none" stroke={accent} strokeWidth={6 * u} />
				<circle cx={px} cy={py} r={70 * u + range(0.6, 1.6, 0, 60, ease.out) * u} fill="none" stroke={alpha(accent, 1 - range(0.6, 1.6, 0, 1))} strokeWidth={3 * u} />
				<path d={`M ${px + 50 * u} ${py - 50 * u} L ${lx - 40 * u} ${ly + 30 * u} L ${lx} ${ly + 30 * u}`} fill="none" stroke={accent} strokeWidth={5 * u} pathLength={1} strokeDasharray={1} strokeDashoffset={1 - draw} strokeLinejoin="round" />
			</svg>
			<div style={{position: 'absolute', left: lx + 10 * u, top: ly - 14 * u, background: accent, color: '#fff', padding: `${14 * u}px ${24 * u}px`, borderRadius: 16 * u, fontSize: 44 * u, fontWeight: 680, letterSpacing: '-0.02em', clipPath: `inset(0 ${(1 - enter(0.95, 0.5)) * 100}% 0 0)`, whiteSpace: 'nowrap'}}>
				{props.title}
			</div>
		</div>
	);
};

/** A quote card: oversized quote marks, the quote reveals line by line, attribution under a rule. */
export const QuoteCard: React.FC = () => {
	const {u, props, accent, muted, w, vertical} = useMotion();
	const {enter, exit, pop} = useClock();
	const q = props.title;
	const fs = Math.min((vertical ? 84 : 92) * u, (w * 0.8 * 3.2) / Math.max(20, q.length * 0.5));
	const list = words(q);
	const out = exit();
	return (
		<div style={{position: 'absolute', inset: 0, display: 'flex', flexDirection: 'column', justifyContent: 'center', padding: `0 ${(vertical ? 80 : 220) * u}px`, opacity: 1 - out}}>
			<div style={{fontFamily: "'MM Playfair', serif", fontSize: 300 * u, lineHeight: 0.6, color: accent, height: 140 * u, transform: `scale(${pop(0, 12)})`, transformOrigin: 'left bottom'}}>“</div>
			<div style={{fontFamily: "'MM Playfair', serif", fontSize: fs, fontWeight: 500, lineHeight: 1.18, letterSpacing: '-0.015em', display: 'flex', flexWrap: 'wrap', gap: `0 ${fs * 0.25}px`}}>
				{list.map((wd, i) => {
					const p = enter(0.3 + i * 0.05, 0.7);
					return <span key={i} style={{opacity: p, transform: `translateY(${(1 - p) * 24 * u}px)`, display: 'inline-block', fontStyle: isHighlight(wd, props.highlight, i, props.highlight ? list.length : -1) ? 'italic' : 'normal', color: isHighlight(wd, props.highlight, i, props.highlight ? list.length : -1) ? accent : undefined}}>{wd}</span>;
				})}
			</div>
			<div style={{display: 'flex', alignItems: 'center', gap: 20 * u, marginTop: 50 * u, opacity: enter(0.5 + list.length * 0.05, 0.7)}}>
				<div style={{width: 60 * u, height: 3 * u, background: accent}} />
				<div style={{fontSize: 34 * u, fontWeight: 600}}>{props.name}</div>
				<div style={{fontSize: 30 * u, color: muted}}>{props.role}</div>
			</div>
		</div>
	);
};

/** A title morphs into a product UI: a prompt box types the line and the action button presses. */
export const UIComposer: React.FC = () => {
	const {u, props, accent, ink, line, muted, w, vertical} = useMotion();
	const {range, enter, exit, t} = useClock();
	const morph = range(0.9, 1.6, 0, 1, ease.inOut);
	const text = props.subtitle;
	const n = Math.floor(range(1.7, 1.7 + text.length * 0.035, 0, text.length, (x) => x));
	const press = range(1.9 + text.length * 0.035, 2.1 + text.length * 0.035, 0, 1) - range(2.1 + text.length * 0.035, 2.3 + text.length * 0.035, 0, 1);
	const bw = Math.min(w - (vertical ? 100 : 400) * u, 1200 * u);
	const out = exit();
	const caret = Math.floor(t * 2.4) % 2 === 0;
	return (
		<div style={{position: 'absolute', inset: 0, display: 'flex', alignItems: 'center', justifyContent: 'center', opacity: 1 - out}}>
			<div style={{position: 'absolute', fontSize: 130 * u, fontWeight: 700, letterSpacing: '-0.055em', opacity: 1 - morph, transform: `scale(${lerp(1, 0.6, morph)}) translateY(${enter(0, 0.8) * 0 + (1 - enter(0, 0.8)) * 60 * u}px)`}}>
				{props.title}
			</div>
			<div style={{width: bw, borderRadius: 30 * u, background: props.background === '#FFFFFF' ? '#F7F7F7' : '#FFFFFF', border: `${2 * u}px solid ${line}`, boxShadow: `0 ${30 * u}px ${80 * u}px rgba(0,0,0,0.12)`, padding: 34 * u, opacity: morph, transform: `scale(${lerp(0.7, 1, morph)})`, color: '#111'}}>
				<Mono size={20} color={muted}>{props.label}</Mono>
				<div style={{fontSize: 44 * u, fontWeight: 500, letterSpacing: '-0.02em', minHeight: 130 * u, marginTop: 16 * u, lineHeight: 1.3}}>
					{text.slice(0, n)}
					<span style={{display: 'inline-block', width: 4 * u, height: '1em', background: accent, marginLeft: 4 * u, verticalAlign: '-0.12em', opacity: caret || n < text.length ? 1 : 0}} />
				</div>
				<div style={{display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginTop: 20 * u}}>
					<div style={{display: 'flex', gap: 12 * u}}>
						{['16:9', '4K', 'Voice'].map((c) => (
							<div key={c} style={{border: `${2 * u}px solid ${alpha(ink, 0.12)}`, borderRadius: 99, padding: `${8 * u}px ${18 * u}px`, fontSize: 24 * u, color: '#444'}}>{c}</div>
						))}
					</div>
					<div style={{background: accent, color: '#fff', borderRadius: 99, padding: `${16 * u}px ${36 * u}px`, fontSize: 30 * u, fontWeight: 650, transform: `scale(${1 - press * 0.08})`, boxShadow: `0 0 0 ${press * 14 * u}px ${alpha(accent, 0.2)}`}}>{props.name || 'Create'}</div>
				</div>
			</div>
		</div>
	);
};
