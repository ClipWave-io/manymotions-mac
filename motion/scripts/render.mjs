// Renders one motion template. The ManyMotions app runs this with the bundled Node runtime.
//
//   node render.mjs <job.json>
//
// job.json: {
//   "serveUrl": "<bundle dir>",          // build/bundle, or the runtime's bundle
//   "id": "counter-rise",                // template id (= composition id)
//   "props": {...},                       // overrides on the template defaults
//   "out": "/abs/out.mov",
//   "format": "prores4444" | "h264" | "poster",
//   "scale": 1, "posterSeconds": 2, "crf": 18, "concurrency": 4,
//   "browserExecutable": null            // optional chrome-headless-shell path
// }
// Absolute file paths in props.video / props.video2 / props.image / props.backdrop are hard-linked into the
// bundle's public folder for the render and removed afterwards.
// stdout: one JSON object per line: {"progress":0.42} … then {"done":"/abs/out.mov","frames":150}.
import {renderMedia, renderStill, selectComposition} from '@remotion/renderer';
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';

const say = (obj) => process.stdout.write(JSON.stringify(obj) + '\n');

const job = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
const serveUrl = path.resolve(job.serveUrl);
const props = {...(job.props ?? {})};
const linked = [];

for (const key of ['video', 'video2', 'image', 'backdrop']) {
	const value = props[key];
	if (typeof value !== 'string' || !path.isAbsolute(value)) continue;
	if (!fs.existsSync(value)) throw new Error(`${key}: file not found: ${value}`);
	const name = `slot-${crypto.randomUUID()}${path.extname(value).toLowerCase()}`;
	const dest = path.join(serveUrl, 'public', name);
	// Remotion's file server refuses symlinks: hard-link (same volume) or copy.
	try {
		fs.linkSync(value, dest);
	} catch {
		fs.copyFileSync(value, dest);
	}
	linked.push(dest);
	props[key] = key === 'image' ? `/public/${name}` : name;
}

const cleanup = () => {
	for (const file of linked) fs.rmSync(file, {force: true});
};

try {
	const composition = await selectComposition({serveUrl, id: job.id, inputProps: props, browserExecutable: job.browserExecutable ?? null});
	const common = {
		composition,
		serveUrl,
		inputProps: props,
		browserExecutable: job.browserExecutable ?? null,
		chromiumOptions: {gl: 'angle'},
		scale: job.scale ?? 1,
	};
	if (job.format === 'poster') {
		const frame = Math.min(composition.durationInFrames - 1, Math.round((job.posterSeconds ?? composition.durationInFrames / 60) * composition.fps));
		await renderStill({...common, output: job.out, frame, imageFormat: 'jpeg', jpegQuality: 86});
		say({done: job.out, frames: 1});
	} else {
		const alpha = job.format === 'prores4444';
		await renderMedia({
			...common,
			outputLocation: job.out,
			codec: alpha ? 'prores' : 'h264',
			...(alpha ? {proResProfile: '4444', imageFormat: 'png', pixelFormat: 'yuva444p10le'} : {imageFormat: 'jpeg', jpegQuality: 92, crf: job.crf ?? 18, pixelFormat: 'yuv420p'}),
			muted: true,
			concurrency: job.concurrency ?? Math.max(1, Math.min(4, Math.floor((await import('node:os')).cpus().length / 2))),
			onProgress: ({progress}) => say({progress: Math.round(progress * 1000) / 1000}),
		});
		say({done: job.out, frames: composition.durationInFrames});
	}
} catch (error) {
	say({error: String(error?.message ?? error)});
	process.exitCode = 1;
} finally {
	cleanup();
}
