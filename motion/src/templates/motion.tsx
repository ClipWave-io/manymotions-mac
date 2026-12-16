import React from 'react';
import {alpha, ease, isHighlight, lerp, MaskLine, Mono, rand, useClock, useMotion, words} from '../lib/core';

const fmt = (n: number, decimals = 0) =>
	n.toLocaleString('en-US', {minimumFractionDigits: decimals, maximumFractionDigits: decimals});

const decimalsOf = (v: number) => (Number.isInteger(v) ? 0 : Math.min(2, String(v).split('.')[1]?.length ?? 0));

/** Big counting number, a label above and a hairline progress rule under it. */
export const CounterRise: React.FC = () => {
	const {u, props, accent, muted, line, w, vertical} = useMotion();
	const {enter, exit, range} = useClock();
	const p = enter(0.1, 0.9);
	const count = range(0.25, 1.9, 0, props.value, ease.out);
	const out = exit();
	const finalText = `${props.prefix}${fmt(props.value, decimalsOf(props.value))}${props.suffix}`;
	const size = Math.min((vertical ? 300 : 340) * u, (w - 2 * (vertical ? 90 : 160) * u) / Math.max(1, finalText.length * 0.6));
	return (
		<div style={{position: 'absolute', inset: 0, display: 'flex', flexDirection: 'column', justifyContent: 'center', padding: `0 ${(vertical ? 90 : 160) * u}px`, opacity: 1 - out, transform: `translateY(${-out * 40 * u}px)`}}>
			<MaskLine p={p}>
				<Mono size={26}>{props.label}</Mono>
			</MaskLine>
			<div style={{fontSize: size, fontWeight: 650, letterSpacing: '-0.06em', lineHeight: 1, marginTop: 24 * u, fontVariantNumeric: 'tabular-nums', display: 'flex', alignItems: 'baseline'}}>
				<span style={{color: muted, fontWeight: 400, fontSize: size * 0.5}}>{props.prefix}</span>
				<span>{fmt(count, decimalsOf(props.value))}</span>
				<span style={{color: accent}}>{props.suffix}</span>
			</div>
			<div style={{position: 'relative', height: 3 * u, background: line, marginTop: 40 * u, width: Math.min(w * 0.7, 1200 * u)}}>
				<div style={{position: 'absolute', inset: 0, background: accent, transformOrigin: 'left', transform: `scaleX(${range(0.25, 1.9, 0, 1, ease.out)})`}} />
			</div>
			<MaskLine p={enter(0.6, 0.9)} style={{marginTop: 28 * u}}>
				<div style={{fontSize: 44 * u, fontWeight: 500, letterSpacing: '-0.02em', color: muted}}>{props.subtitle}</div>
			</MaskLine>
		</div>
	);
};

/** A line chart draws itself, the end point lands and a value tag counts up beside it. */
export const LineChart: React.FC = () => {
	const {u, props, accent, ink, line, muted, w, h, vertical} = useMotion();
	const {enter, exit, range} = useClock();
	const pad = (vertical ? 90 : 160) * u;
	const cw = w - pad * 2;
	const ch = (vertical ? h * 0.38 : h * 0.5);
	const top = vertical ? h * 0.36 : h * 0.3;
	const pts = [0.08, 0.14, 0.11, 0.22, 0.2, 0.34, 0.31, 0.48, 0.55, 0.52, 0.7, 0.86];
	const xy = pts.map((v, i) => [(i / (pts.length - 1)) * cw, ch - v * ch] as const);
	const path = xy.map(([x, y], i) => {
		if (i === 0) return `M ${x} ${y}`;
		const [px, py] = xy[i - 1];
		const mx = (px + x) / 2;
		return `C ${mx} ${py} ${mx} ${y} ${x} ${y}`;
	}).join(' ');
	const draw = range(0.3, 2.2, 0, 1, ease.inOut);
	const head = Math.min(pts.length - 1, draw * (pts.length - 1));
	const i0 = Math.floor(head);
	const f = head - i0;
	const [hx, hy] = i0 >= pts.length - 1 ? xy[pts.length - 1] : [lerp(xy[i0][0], xy[i0 + 1][0], f), lerp(xy[i0][1], xy[i0 + 1][1], f)];
	const out = exit();
	return (
		<div style={{position: 'absolute', inset: 0, opacity: 1 - out}}>
			<div style={{position: 'absolute', left: pad, top: top - 170 * u}}>
				<MaskLine p={enter(0, 0.8)}><Mono size={24}>{props.label}</Mono></MaskLine>
				<MaskLine p={enter(0.12, 0.9)}>
					<div style={{fontSize: 76 * u, fontWeight: 600, letterSpacing: '-0.04em', marginTop: 10 * u}}>{props.title}</div>
				</MaskLine>
			</div>
			<svg style={{position: 'absolute', left: pad, top, overflow: 'visible'}} width={cw} height={ch}>
				{[0, 0.25, 0.5, 0.75, 1].map((g) => (
					<line key={g} x1={0} x2={cw * enter(0.05 + g * 0.1, 0.9)} y1={g * ch} y2={g * ch} stroke={line} strokeWidth={1.5 * u} />
				))}
				<path d={`${path} L ${cw} ${ch} L 0 ${ch} Z`} fill={alpha(accent, 0.08)} style={{clipPath: `inset(0 ${(1 - draw) * 100}% 0 0)`}} />
				<path d={path} fill="none" stroke={accent} strokeWidth={6 * u} strokeLinecap="round" pathLength={1} strokeDasharray={1} strokeDashoffset={1 - draw} />
				<circle cx={hx} cy={hy} r={14 * u * enter(0.3, 0.4)} fill={accent} />
				<circle cx={hx} cy={hy} r={30 * u * enter(0.3, 0.4)} fill={alpha(accent, 0.18)} />
			</svg>
			<div style={{position: 'absolute', left: pad + hx + 30 * u, top: top + hy - 50 * u, background: ink, color: props.background, padding: `${10 * u}px ${20 * u}px`, borderRadius: 999, fontSize: 40 * u, fontWeight: 600, letterSpacing: '-0.02em', fontVariantNumeric: 'tabular-nums', opacity: enter(0.5, 0.4), transform: `translateX(${Math.min(0, w - pad - (pad + hx + 30 * u) - 260 * u)}px)`}}>
				{props.prefix}{fmt(props.value * draw, decimalsOf(props.value))}{props.suffix}
			</div>
			<div style={{position: 'absolute', left: pad, top: top + ch + 24 * u, width: cw, display: 'flex', justifyContent: 'space-between', opacity: enter(0.4, 0.8)}}>
				{props.items.slice(0, 6).map((m) => <Mono key={m} size={20} color={muted}>{m}</Mono>)}
			</div>
		</div>
	);
};

/** Horizontal bars grow in a stagger with their values. Items are "Label:value". */
export const BarRace: React.FC = () => {
	const {u, props, accent, line, ink, w, vertical} = useMotion();
	const {enter, exit, range} = useClock();
	const rows = props.items.slice(0, 6).map((it, i) => {
		const [label, raw] = it.split(':');
		return {label: label.trim(), value: Number(raw) || (6 - i) * 10};
	});
	const max = Math.max(...rows.map((r) => r.value), 1);
	const pad = (vertical ? 80 : 160) * u;
	const bw = w - pad * 2;
	const out = exit();
	return (
		<div style={{position: 'absolute', inset: 0, padding: `0 ${pad}px`, display: 'flex', flexDirection: 'column', justifyContent: 'center', gap: 26 * u, opacity: 1 - out}}>
			<MaskLine p={enter(0, 0.8)}>
				<div style={{fontSize: 72 * u, fontWeight: 620, letterSpacing: '-0.04em', marginBottom: 30 * u}}>{props.title}</div>
			</MaskLine>
			{rows.map((r, i) => {
				const g = range(0.35 + i * 0.12, 1.6 + i * 0.12, 0, 1, ease.out);
				const top = i === 0;
				return (
					<div key={r.label} style={{opacity: enter(0.25 + i * 0.1, 0.5)}}>
						<div style={{display: 'flex', justifyContent: 'space-between', fontSize: 30 * u, fontWeight: 500, marginBottom: 10 * u}}>
							<span>{r.label}</span>
							<span style={{fontVariantNumeric: 'tabular-nums', color: top ? accent : ink}}>{fmt(r.value * g)}{props.suffix}</span>
						</div>
						<div style={{height: 18 * u, background: line, borderRadius: 99, width: bw}}>
							<div style={{height: '100%', borderRadius: 99, background: top ? accent : alpha(ink, 0.85), width: `${(r.value / max) * 100 * g}%`}} />
						</div>
					</div>
				);
			})}
		</div>
	);
};

/** A ring fills to a percentage with the number in its centre and a caption beside. */
export const DonutStat: React.FC = () => {
	const {u, props, accent, line, muted, vertical} = useMotion();
	const {enter, exit, range} = useClock();
	const pct = Math.max(0, Math.min(100, props.value));
	const g = range(0.2, 1.8, 0, 1, ease.out);
	const R = 220 * u;
	const out = exit();
	return (
		<div style={{position: 'absolute', inset: 0, display: 'flex', flexDirection: vertical ? 'column' : 'row', alignItems: 'center', justifyContent: 'center', gap: 110 * u, opacity: 1 - out, transform: `scale(${1 - out * 0.04})`}}>
			<div style={{position: 'relative', width: R * 2 + 40 * u, height: R * 2 + 40 * u, transform: `scale(${lerp(0.85, 1, enter(0, 0.9))})`}}>
				<svg width="100%" height="100%" viewBox={`0 0 ${R * 2 + 40 * u} ${R * 2 + 40 * u}`} style={{transform: 'rotate(-90deg)'}}>
					<circle cx={R + 20 * u} cy={R + 20 * u} r={R} fill="none" stroke={line} strokeWidth={34 * u} />
					<circle cx={R + 20 * u} cy={R + 20 * u} r={R} fill="none" stroke={accent} strokeWidth={34 * u} strokeLinecap="round" pathLength={100} strokeDasharray={`${pct * g} 100`} />
				</svg>
				<div style={{position: 'absolute', inset: 0, display: 'flex', alignItems: 'center', justifyContent: 'center', fontSize: 150 * u, fontWeight: 640, letterSpacing: '-0.06em', fontVariantNumeric: 'tabular-nums'}}>
					{Math.round(pct * g)}<span style={{fontSize: 70 * u, color: accent, marginLeft: 4 * u}}>%</span>
				</div>
			</div>
			<div style={{maxWidth: 640 * u, textAlign: vertical ? 'center' : 'left'}}>
				<MaskLine p={enter(0.4, 0.8)}><Mono size={24}>{props.label}</Mono></MaskLine>
				<MaskLine p={enter(0.55, 0.9)} style={{marginTop: 18 * u}}>
					<div style={{fontSize: 64 * u, fontWeight: 600, letterSpacing: '-0.035em', lineHeight: 1.05}}>{props.title}</div>
				</MaskLine>
				<MaskLine p={enter(0.75, 0.9)} style={{marginTop: 18 * u}}>
					<div style={{fontSize: 34 * u, color: muted, lineHeight: 1.3}}>{props.subtitle}</div>
				</MaskLine>
			</div>
		</div>
	);
};

/** Odometer digits: each column rolls into place, last digit lands last. */
export const Odometer: React.FC<{value?: string; size?: number; align?: 'center' | 'left'}> = ({value, size, align = 'center'}) => {
	const {u, props, accent} = useMotion();
	const {range} = useClock();
	const text = value ?? `${props.prefix}${fmt(props.value, decimalsOf(props.value))}`;
	const {w, vertical} = useMotion();
	const fs = Math.min((size ?? 380) * u, (w * (align === 'center' ? 0.84 : vertical ? 0.84 : 0.4)) / Math.max(1, (text.length + props.suffix.length) * 0.64));
	let digitIndex = 0;
	return (
		<div style={{display: 'flex', justifyContent: align === 'center' ? 'center' : 'flex-start', alignItems: 'flex-end', fontSize: fs, fontWeight: 680, letterSpacing: '-0.05em', lineHeight: 1, fontVariantNumeric: 'tabular-nums'}}>
			{text.split('').map((ch, i) => {
				if (!/\d/.test(ch)) return <span key={i}>{ch}</span>;
				const d = Number(ch);
				const k = digitIndex++;
				const spins = 2 + k;
				const roll = range(0.1 + k * 0.08, 1.4 + k * 0.18, 0, 1, ease.out);
				const pos = roll * (spins * 10 + d);
				return (
					<span key={i} style={{display: 'inline-block', height: '1em', overflow: 'hidden', position: 'relative', width: '0.62em', verticalAlign: 'bottom', maskImage: 'linear-gradient(transparent, #000 18%, #000 82%, transparent)', WebkitMaskImage: 'linear-gradient(transparent, #000 18%, #000 82%, transparent)'}}>
						<span style={{position: 'absolute', left: 0, right: 0, top: 0, transform: `translateY(${-pos}em)`, display: 'flex', flexDirection: 'column', alignItems: 'center'}}>
							{Array.from({length: spins * 10 + d + 1}, (_, n) => (
								<span key={n} style={{height: '1em', lineHeight: 1}}>{n % 10}</span>
							))}
						</span>
					</span>
				);
			})}
			<span style={{color: accent}}>{props.suffix}</span>
		</div>
	);
};

export const OdometerNumber: React.FC = () => {
	const {u, props, muted} = useMotion();
	const {enter, exit} = useClock();
	const out = exit();
	return (
		<div style={{position: 'absolute', inset: 0, display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', opacity: 1 - out, transform: `translateY(${-out * 30 * u}px)`}}>
			<MaskLine p={enter(0, 0.7)}><Mono size={26}>{props.label}</Mono></MaskLine>
			<div style={{marginTop: 20 * u}}><Odometer /></div>
			<MaskLine p={enter(1.1, 0.8)} style={{marginTop: 20 * u}}>
				<div style={{fontSize: 46 * u, color: muted, fontWeight: 500, letterSpacing: '-0.02em'}}>{props.subtitle}</div>
			</MaskLine>
		</div>
	);
};

/** Two to three stat cards slide up in a stagger, each number counting. Items are "value|caption". */
export const StatCards: React.FC = () => {
	const {u, props, accent, ink, line, muted, vertical} = useMotion();
	const {enter, exit, range} = useClock();
	const cards = props.items.slice(0, 3).map((it) => {
		const [v, cap] = it.split('|');
		const m = v.match(/^([^\d-]*)(-?[\d.,]+)(.*)$/);
		return {pre: m?.[1] ?? '', num: Number((m?.[2] ?? '0').replace(/,/g, '')), post: m?.[3] ?? '', cap: cap ?? ''};
	});
	const out = exit();
	return (
		<div style={{position: 'absolute', inset: 0, display: 'flex', flexDirection: 'column', justifyContent: 'center', padding: `0 ${(vertical ? 70 : 140) * u}px`, gap: 50 * u, opacity: 1 - out}}>
			<MaskLine p={enter(0, 0.8)}>
				<div style={{fontSize: 68 * u, fontWeight: 620, letterSpacing: '-0.04em'}}>{props.title}</div>
			</MaskLine>
			<div style={{display: 'flex', flexDirection: vertical ? 'column' : 'row', gap: 28 * u}}>
				{cards.map((c, i) => {
					const p = enter(0.25 + i * 0.14, 0.9);
					const n = range(0.35 + i * 0.14, 1.8 + i * 0.14, 0, c.num, ease.out);
					const hot = i === 0;
					return (
						<div key={i} style={{flex: 1, padding: `${44 * u}px ${44 * u}px`, borderRadius: 28 * u, background: hot ? accent : 'transparent', color: hot ? '#fff' : ink, border: hot ? 'none' : `${2 * u}px solid ${line}`, opacity: p, transform: `translateY(${(1 - p) * 120 * u}px)`}}>
							<div style={{fontSize: 130 * u, fontWeight: 660, letterSpacing: '-0.05em', lineHeight: 1, fontVariantNumeric: 'tabular-nums'}}>
								{c.pre}{fmt(n, decimalsOf(c.num))}{c.post}
							</div>
							<div style={{fontSize: 30 * u, marginTop: 20 * u, color: hot ? 'rgba(255,255,255,0.85)' : muted, lineHeight: 1.3}}>{c.cap}</div>
						</div>
					);
				})}
			</div>
		</div>
	);
};

/** A segmented progress bar walks through labelled steps. */
export const ProgressSteps: React.FC = () => {
	const {u, props, accent, line, muted, ink, vertical} = useMotion();
	const {enter, exit, range, total} = useClock();
	const steps = props.items.slice(0, 5);
	const span = Math.max(0.6, (total - 1.4) / steps.length);
	const out = exit();
	return (
		<div style={{position: 'absolute', inset: 0, display: 'flex', flexDirection: 'column', justifyContent: 'center', padding: `0 ${(vertical ? 70 : 160) * u}px`, opacity: 1 - out}}>
			<MaskLine p={enter(0, 0.8)}><Mono size={24}>{props.label}</Mono></MaskLine>
			<MaskLine p={enter(0.1, 0.9)} style={{marginTop: 14 * u}}>
				<div style={{fontSize: 80 * u, fontWeight: 620, letterSpacing: '-0.045em'}}>{props.title}</div>
			</MaskLine>
			<div style={{display: 'flex', flexDirection: vertical ? 'column' : 'row', gap: (vertical ? 22 : 14) * u, marginTop: 70 * u}}>
				{steps.map((s, i) => {
					const fill = range(0.5 + i * span, 0.5 + (i + 1) * span, 0, 1, ease.inOut);
					const done = fill >= 1;
					const active = fill > 0;
					return (
						<div key={s} style={{flex: 1, opacity: enter(0.2 + i * 0.07, 0.6)}}>
							<div style={{height: 10 * u, borderRadius: 99, background: line, overflow: 'hidden'}}>
								<div style={{height: '100%', width: `${fill * 100}%`, background: accent}} />
							</div>
							<div style={{display: 'flex', alignItems: 'center', gap: 12 * u, marginTop: 20 * u}}>
								<Mono size={20} color={active ? accent : muted}>{String(i + 1).padStart(2, '0')}</Mono>
								<div style={{fontSize: 32 * u, fontWeight: 540, color: active ? ink : muted, letterSpacing: '-0.01em'}}>{s}{done ? ' ✓' : ''}</div>
							</div>
						</div>
					);
				})}
			</div>
		</div>
	);
};

/** "Made for ___": a vertical word wheel rotates through the list, the centre word in accent. */
export const WordWheel: React.FC = () => {
	const {u, props, accent, ink, vertical} = useMotion();
	const {t, enter, exit, total} = useClock();
	const list = props.items.length ? props.items : ['Editors'];
	const step = Math.max(0.55, (total - 1.2) / list.length);
	const raw = Math.max(0, (t - 0.6) / step);
	const idx = Math.floor(raw);
	const frac = raw - idx;
	const moving = ease.inOut(Math.min(1, Math.max(0, (frac - 0.6) / 0.4)));
	const pos = Math.min(list.length - 1, idx + moving);
	const fs = (vertical ? 110 : 130) * u;
	const lh = fs * 1.12;
	const out = exit();
	return (
		<div style={{position: 'absolute', inset: 0, display: 'flex', flexDirection: vertical ? 'column' : 'row', alignItems: vertical ? 'flex-start' : 'center', justifyContent: 'center', gap: (vertical ? 10 : 36) * u, padding: `0 ${(vertical ? 80 : 0) * u}px`, opacity: 1 - out}}>
			<MaskLine p={enter(0, 0.8)}>
				<div style={{fontSize: fs, fontWeight: 640, letterSpacing: '-0.05em', whiteSpace: 'nowrap'}}>{props.title}</div>
			</MaskLine>
			<div style={{position: 'relative', height: lh * 3, width: Math.max(...list.map((x) => x.length)) * fs * 0.6, overflow: 'hidden', maskImage: 'linear-gradient(transparent, #000 30%, #000 70%, transparent)', WebkitMaskImage: 'linear-gradient(transparent, #000 30%, #000 70%, transparent)'}}>
				{list.map((word, i) => {
					const d = i - pos;
					const focus = 1 - Math.min(1, Math.abs(d));
					return (
						<div key={word + i} style={{position: 'absolute', left: 0, top: lh + d * lh, height: lh, fontSize: fs, fontWeight: 640, letterSpacing: '-0.05em', lineHeight: `${lh}px`, color: focus > 0.5 ? accent : alpha(ink, 0.18), transform: `rotateX(${d * -28}deg)`, opacity: enter(0.15, 0.8) * (0.4 + focus * 0.6), whiteSpace: 'nowrap'}}>
							{word}
						</div>
					);
				})}
			</div>
		</div>
	);
};

/** Short words punch in one by one, then the full line holds. */
export const WordBuild: React.FC = () => {
	const {u, props, accent, w, vertical} = useMotion();
	const {pop, exit, total} = useClock();
	const list = props.items.length ? props.items : words(props.title);
	const gap = Math.min(0.42, (total - 1.4) / list.length);
	const fs = Math.min((vertical ? 150 : 190) * u, (w * (vertical ? 0.8 : 0.86)) / Math.max(4, list.join(' ').length * (vertical ? 0.3 : 0.52)));
	const out = exit();
	return (
		<div style={{position: 'absolute', inset: 0, display: 'flex', flexDirection: vertical ? 'column' : 'row', flexWrap: 'wrap', alignItems: vertical ? 'flex-start' : 'center', justifyContent: 'center', gap: `${fs * 0.05}px ${fs * 0.28}px`, padding: `0 ${(vertical ? 90 : 120) * u}px`, opacity: 1 - out}}>
			{list.map((word, i) => {
				const s = pop(0.15 + i * gap, 12, 0.6);
				const last = i === list.length - 1;
				return (
					<div key={i} style={{fontSize: fs, fontWeight: 720, letterSpacing: '-0.055em', lineHeight: 1, color: last ? accent : undefined, opacity: Math.min(1, s * 1.6), transform: `translateY(${(1 - s) * 60 * u}px) scale(${lerp(0.6, 1, s)})`, transformOrigin: '50% 80%'}}>
						{word}
					</div>
				);
			})}
		</div>
	);
};

/** Words drift in from scattered positions and settle into one sentence; one word in accent. */
export const ScatterAssemble: React.FC = () => {
	const {u, props, accent, w, h, vertical} = useMotion();
	const {range, exit} = useClock();
	const list = words(props.title);
	const fs = Math.min((vertical ? 120 : 150) * u, (w * 0.8 * (vertical ? 4 : 2)) / Math.max(6, props.title.length * 0.55));
	const out = exit();
	return (
		<div style={{position: 'absolute', inset: 0, display: 'flex', flexWrap: 'wrap', alignContent: 'center', justifyContent: 'center', gap: `${fs * 0.08}px ${fs * 0.26}px`, padding: `0 ${(vertical ? 80 : 160) * u}px`, opacity: 1 - out}}>
			{list.map((word, i) => {
				const p = range(0.1 + i * 0.06, 1.5 + i * 0.06, 0, 1, ease.out);
				const dx = (rand(i + 1) - 0.5) * w * 0.9;
				const dy = (rand(i + 11) - 0.5) * h * 0.8;
				const rot = (rand(i + 21) - 0.5) * 50;
				const hi = isHighlight(word, props.highlight, i, list.length);
				return (
					<span key={i} style={{fontSize: fs, fontWeight: 680, letterSpacing: '-0.05em', lineHeight: 1.02, color: hi ? accent : undefined, transform: `translate(${dx * (1 - p)}px, ${dy * (1 - p)}px) rotate(${rot * (1 - p)}deg) scale(${lerp(0.7, 1, p)})`, opacity: Math.min(1, p * 2), filter: `blur(${(1 - p) * 10 * u}px)`, display: 'inline-block'}}>
						{word}
					</span>
				);
			})}
		</div>
	);
};

/** Typewriter hero line with a blinking caret; then one word is struck and swapped for the accent word. */
export const TypewriterSwap: React.FC = () => {
	const {u, props, accent, w, vertical, ink} = useMotion();
	const {t, enter, exit, range} = useClock();
	const text = props.title;
	const typed = Math.floor(range(0.2, 0.2 + text.length * 0.045, 0, text.length, (x) => x));
	const doneAt = 0.2 + text.length * 0.045;
	const swap = props.highlight.trim();
	const target = props.subtitle.trim();
	const strike = swap && target ? range(doneAt + 0.3, doneAt + 0.7, 0, 1, ease.out) : 0;
	const replace = swap && target ? enter(doneAt + 0.7, 0.6) : 0;
	const fs = Math.min((vertical ? 110 : 140) * u, (w * 0.8 * (vertical ? 3 : 1)) / Math.max(8, text.length * 0.52));
	const caret = Math.floor(t * 2.2) % 2 === 0 || typed < text.length;
	const out = exit();
	const shown = text.slice(0, typed);
	const parts = swap && shown.includes(swap) ? shown.split(swap) : null;
	return (
		<div style={{position: 'absolute', inset: 0, display: 'flex', alignItems: 'center', justifyContent: vertical ? 'flex-start' : 'center', padding: `0 ${(vertical ? 80 : 140) * u}px`, opacity: 1 - out}}>
			<div style={{fontSize: fs, fontWeight: 620, letterSpacing: '-0.045em', lineHeight: 1.08}}>
				{parts ? (
					<>
						{parts[0]}
						<span style={{position: 'relative', display: 'inline-block'}}>
							<span style={{opacity: 1 - replace * 0.75, color: ink}}>{swap}</span>
							<span style={{position: 'absolute', left: 0, top: '54%', height: 8 * u, width: `${strike * 100}%`, background: accent}} />
							<span style={{position: 'absolute', left: '50%', ...(vertical ? {top: '92%'} : {bottom: '88%'}), whiteSpace: 'nowrap', color: accent, fontSize: '0.62em', fontWeight: 700, opacity: replace, transform: `translate(-50%, ${(1 - replace) * 30 * u}px) rotate(-3deg)`}}>{target}</span>
						</span>
						{parts.slice(1).join(swap)}
					</>
				) : shown}
				<span style={{display: 'inline-block', width: 6 * u, height: '0.9em', background: accent, marginLeft: 8 * u, verticalAlign: '-0.08em', opacity: caret ? 1 : 0}} />
			</div>
		</div>
	);
};

const GLYPHS = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789#%&*+/<>';

/** Headline decodes from scrambled glyphs on a faint grid, letter by letter. */
export const ScrambleHeadline: React.FC = () => {
	const {u, props, accent, line, w, h, vertical} = useMotion();
	const {frame, enter, exit, t} = useClock();
	const lines = props.title.toUpperCase().split(/\s*\/\s*|\n/);
	const longest = Math.max(...lines.map((l) => l.length));
	const fs = Math.min((vertical ? 120 : 150) * u, (w * 0.86) / (longest * 0.62));
	const cell = 60 * u;
	const out = exit();
	let k = 0;
	return (
		<div style={{position: 'absolute', inset: 0, opacity: 1 - out}}>
			<svg width={w} height={h} style={{position: 'absolute', inset: 0, opacity: enter(0, 1) * 0.9}}>
				{Array.from({length: Math.ceil(w / cell)}, (_, i) => <line key={'v' + i} x1={i * cell} x2={i * cell} y1={0} y2={h} stroke={line} strokeWidth={1} />)}
				{Array.from({length: Math.ceil(h / cell)}, (_, i) => <line key={'h' + i} y1={i * cell} y2={i * cell} x1={0} x2={w} stroke={line} strokeWidth={1} />)}
			</svg>
			<div style={{position: 'absolute', inset: 0, display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', gap: fs * 0.05}}>
				{lines.map((ln, li) => (
					<div key={li} style={{fontFamily: "'MM Geist Mono', monospace", fontSize: fs, fontWeight: 700, letterSpacing: '-0.02em', lineHeight: 1, whiteSpace: 'pre', color: li === lines.length - 1 ? accent : undefined}}>
						{ln.split('').map((ch, ci) => {
							const at = 0.2 + (k++) * 0.045;
							if (ch === ' ') return ' ';
							if (t < at) return <span key={ci} style={{opacity: 0}}>{ch}</span>;
							const settled = t > at + 0.35;
							const g = GLYPHS[Math.floor(rand(ci * 7 + li * 31 + Math.floor(frame / 2)) * GLYPHS.length)];
							return <span key={ci} style={{opacity: settled ? 1 : 0.55}}>{settled ? ch : g}</span>;
						})}
					</div>
				))}
			</div>
		</div>
	);
};

/** A checklist: tiles tick on in a stagger, each line strikes into place. */
export const Checklist: React.FC = () => {
	const {u, props, accent, line, ink, vertical} = useMotion();
	const {enter, exit, pop, total} = useClock();
	const items = props.items.slice(0, 6);
	const gap = Math.min(0.45, (total - 1.6) / Math.max(1, items.length));
	const out = exit();
	return (
		<div style={{position: 'absolute', inset: 0, display: 'flex', flexDirection: 'column', justifyContent: 'center', padding: `0 ${(vertical ? 80 : 220) * u}px`, opacity: 1 - out}}>
			<MaskLine p={enter(0, 0.8)}>
				<div style={{fontSize: 76 * u, fontWeight: 640, letterSpacing: '-0.045em', marginBottom: 44 * u}}>{props.title}</div>
			</MaskLine>
			{items.map((it, i) => {
				const at = 0.4 + i * gap;
				const row = enter(at, 0.6);
				const tick = pop(at + 0.2, 11, 0.5);
				return (
					<div key={it} style={{display: 'flex', alignItems: 'center', gap: 28 * u, padding: `${20 * u}px 0`, borderTop: `${1.5 * u}px solid ${line}`, opacity: row, transform: `translateX(${(1 - row) * -40 * u}px)`}}>
						<div style={{width: 58 * u, height: 58 * u, borderRadius: 14 * u, background: tick > 0.05 ? accent : 'transparent', border: `${2.5 * u}px solid ${tick > 0.05 ? accent : alpha(ink, 0.3)}`, display: 'flex', alignItems: 'center', justifyContent: 'center', transform: `scale(${lerp(0.7, 1, Math.min(1, tick))})`}}>
							<svg width={34 * u} height={34 * u} viewBox="0 0 24 24"><path d="M4 12.5l5 5L20 6.5" fill="none" stroke="#fff" strokeWidth={3.2} strokeLinecap="round" strokeLinejoin="round" pathLength={1} strokeDasharray={1} strokeDashoffset={1 - Math.min(1, tick)} /></svg>
						</div>
						<div style={{fontSize: 48 * u, fontWeight: 520, letterSpacing: '-0.02em'}}>{it}</div>
					</div>
				);
			})}
		</div>
	);
};

/** A route draws between pins on a dotted map grid; labels pop at each stop. */
export const RouteMap: React.FC = () => {
	const {u, props, accent, ink, line, w, h} = useMotion();
	const {enter, exit, range, pop} = useClock();
	const stops = props.items.slice(0, 5);
	const pts = stops.map((_, i) => {
		const x = w * (0.16 + (0.68 * i) / Math.max(1, stops.length - 1));
		const y = h * (0.5 + (i % 2 === 0 ? -0.14 : 0.14) * (rand(i + 3) * 0.6 + 0.7));
		return [x, y] as const;
	});
	const path = pts.map(([x, y], i) => {
		if (i === 0) return `M ${x} ${y}`;
		const [px, py] = pts[i - 1];
		return `Q ${(px + x) / 2} ${Math.min(py, y) - h * 0.18} ${x} ${y}`;
	}).join(' ');
	const draw = range(0.4, 2.4, 0, 1, ease.inOut);
	const dot = 36 * u;
	const out = exit();
	return (
		<div style={{position: 'absolute', inset: 0, opacity: 1 - out}}>
			<svg width={w} height={h} style={{position: 'absolute', inset: 0}}>
				{Array.from({length: Math.ceil(w / dot)}, (_, i) => Array.from({length: Math.ceil(h / dot)}, (_, j) => (
					<circle key={i + '-' + j} cx={i * dot + dot / 2} cy={j * dot + dot / 2} r={2 * u} fill={line} opacity={enter(rand(i * 13 + j) * 0.6, 0.6)} />
				)))}
				<path d={path} fill="none" stroke={alpha(ink, 0.15)} strokeWidth={4 * u} strokeDasharray={`${10 * u} ${12 * u}`} />
				<path d={path} fill="none" stroke={accent} strokeWidth={6 * u} strokeLinecap="round" pathLength={1} strokeDasharray={1} strokeDashoffset={1 - draw} />
			</svg>
			{pts.map(([x, y], i) => {
				const s = pop(0.4 + (i / Math.max(1, pts.length - 1)) * 2, 12, 0.6);
				return (
					<div key={i} style={{position: 'absolute', left: x, top: y, transform: `translate(-50%, -50%) scale(${s})`}}>
						<div style={{width: 30 * u, height: 30 * u, borderRadius: 99, background: i === pts.length - 1 ? accent : ink, border: `${6 * u}px solid ${props.background}`, boxShadow: `0 0 0 ${2 * u}px ${i === pts.length - 1 ? accent : ink}`}} />
						<div style={{position: 'absolute', left: '50%', top: 44 * u, transform: 'translateX(-50%)', whiteSpace: 'nowrap', background: i === pts.length - 1 ? accent : ink, color: '#fff', padding: `${8 * u}px ${16 * u}px`, borderRadius: 10 * u, fontSize: 28 * u, fontWeight: 560}}>{stops[i]}</div>
					</div>
				);
			})}
			<div style={{position: 'absolute', left: 90 * u, top: 80 * u}}>
				<MaskLine p={enter(0, 0.8)}><Mono size={24}>{props.label}</Mono></MaskLine>
				<MaskLine p={enter(0.1, 0.9)}><div style={{fontSize: 64 * u, fontWeight: 620, letterSpacing: '-0.04em', marginTop: 10 * u}}>{props.title}</div></MaskLine>
			</div>
		</div>
	);
};

/** A ribbon travels across the frame and threads labelled nodes together. */
export const RibbonLabels: React.FC = () => {
	const {u, props, accent, ink, w, h, vertical} = useMotion();
	const {range, pop, exit, enter} = useClock();
	const nodes = props.items.slice(0, 4);
	const draw = range(0.2, 2.2, 0, 1, ease.inOut);
	const pts = nodes.map((_, i) => {
		const f = (i + 0.5) / nodes.length;
		return vertical ? [w * (i % 2 ? 0.7 : 0.3), h * (0.2 + f * 0.65)] : [w * (0.1 + f * 0.8), h * (i % 2 ? 0.66 : 0.4)];
	});
	const path = vertical
		? `M ${w * 0.5} ${-20} ` + pts.map(([x, y]) => `S ${x + (x > w / 2 ? -200 : 200) * u} ${y - 140 * u} ${x} ${y}`).join(' ') + ` S ${w * 0.5} ${h - 40 * u} ${w * 0.5} ${h + 40}`
		: `M ${-20} ${h * 0.55} ` + pts.map(([x, y]) => `S ${x - 160 * u} ${y + (y > h / 2 ? -120 : 120) * u} ${x} ${y}`).join(' ') + ` S ${w - 80 * u} ${h * 0.5} ${w + 40} ${h * 0.45}`;
	const out = exit();
	return (
		<div style={{position: 'absolute', inset: 0, opacity: 1 - out}}>
			<svg width={w} height={h} style={{position: 'absolute', inset: 0}}>
				<path d={path} fill="none" stroke={alpha(accent, 0.18)} strokeWidth={54 * u} strokeLinecap="round" pathLength={1} strokeDasharray={1} strokeDashoffset={1 - draw} />
				<path d={path} fill="none" stroke={accent} strokeWidth={14 * u} strokeLinecap="round" pathLength={1} strokeDasharray={1} strokeDashoffset={1 - draw} />
			</svg>
			{pts.map(([x, y], i) => {
				const s = pop(0.5 + i * 0.42, 13, 0.6);
				return (
					<div key={i} style={{position: 'absolute', left: x, top: y, transform: `translate(-50%, -50%) scale(${s})`, background: props.background, color: ink, border: `${3 * u}px solid ${ink}`, borderRadius: 999, padding: `${14 * u}px ${30 * u}px`, fontSize: 38 * u, fontWeight: 600, letterSpacing: '-0.02em', whiteSpace: 'nowrap', boxShadow: `0 ${10 * u}px ${30 * u}px ${alpha('#000000', 0.08)}`}}>
						{nodes[i]}
					</div>
				);
			})}
			{props.title ? (
				<div style={{position: 'absolute', left: 90 * u, top: 70 * u}}>
					<MaskLine p={enter(0, 0.8)}><div style={{fontSize: 58 * u, fontWeight: 620, letterSpacing: '-0.04em'}}>{props.title}</div></MaskLine>
				</div>
			) : null}
		</div>
	);
};

/** Horizontal timeline: the rule draws, years drop onto it with captions. Items are "year|caption". */
export const Milestones: React.FC = () => {
	const {u, props, accent, line, muted, ink, w, h, vertical} = useMotion();
	const {range, enter, exit, pop} = useClock();
	const ms = props.items.slice(0, 5).map((it) => {
		const [y, c] = it.split('|');
		return {y, c: c ?? ''};
	});
	const pad = (vertical ? 120 : 160) * u;
	const draw = range(0.2, 1.8, 0, 1, ease.inOut);
	const out = exit();
	if (vertical) {
		const top = h * 0.22;
		const len = h * 0.62;
		return (
			<div style={{position: 'absolute', inset: 0, opacity: 1 - out}}>
				<div style={{position: 'absolute', left: pad, top: top - 140 * u}}><MaskLine p={enter(0, 0.8)}><div style={{fontSize: 70 * u, fontWeight: 640, letterSpacing: '-0.045em'}}>{props.title}</div></MaskLine></div>
				<div style={{position: 'absolute', left: pad, top, width: 3 * u, height: len * draw, background: line}} />
				{ms.map((m, i) => {
					const y = top + (len * (i + 0.5)) / ms.length;
					const s = pop(0.4 + i * 0.3, 13, 0.6);
					return (
						<div key={i} style={{position: 'absolute', left: pad - 14 * u, top: y - 14 * u, display: 'flex', gap: 40 * u, alignItems: 'center', opacity: Math.min(1, s)}}>
							<div style={{width: 31 * u, height: 31 * u, borderRadius: 99, background: i === ms.length - 1 ? accent : ink, transform: `scale(${s})`}} />
							<div>
								<div style={{fontSize: 64 * u, fontWeight: 660, letterSpacing: '-0.04em', color: i === ms.length - 1 ? accent : ink}}>{m.y}</div>
								<div style={{fontSize: 30 * u, color: muted}}>{m.c}</div>
							</div>
						</div>
					);
				})}
			</div>
		);
	}
	const yLine = h * 0.55;
	return (
		<div style={{position: 'absolute', inset: 0, opacity: 1 - out}}>
			<div style={{position: 'absolute', left: pad, top: h * 0.2}}><MaskLine p={enter(0, 0.8)}><div style={{fontSize: 76 * u, fontWeight: 640, letterSpacing: '-0.045em'}}>{props.title}</div></MaskLine></div>
			<div style={{position: 'absolute', left: pad, top: yLine, height: 3 * u, width: (w - pad * 2) * draw, background: line}} />
			{ms.map((m, i) => {
				const x = pad + ((w - pad * 2) * (i + 0.5)) / ms.length;
				const s = pop(0.35 + i * 0.28, 13, 0.6);
				const last = i === ms.length - 1;
				return (
					<div key={i} style={{position: 'absolute', left: x, top: yLine, transform: 'translateX(-50%)', display: 'flex', flexDirection: 'column', alignItems: 'center'}}>
						<div style={{width: 26 * u, height: 26 * u, borderRadius: 99, marginTop: -11.5 * u, background: last ? accent : ink, transform: `scale(${s})`}} />
						<div style={{marginTop: 30 * u, fontSize: 62 * u, fontWeight: 660, letterSpacing: '-0.04em', color: last ? accent : ink, opacity: Math.min(1, s), transform: `translateY(${(1 - Math.min(1, s)) * 30 * u}px)`}}>{m.y}</div>
						<div style={{fontSize: 28 * u, color: muted, opacity: Math.min(1, s), textAlign: 'center', maxWidth: 300 * u}}>{m.c}</div>
					</div>
				);
			})}
		</div>
	);
};

