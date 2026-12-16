// Renders every template's gallery preview (640x360 looping H.264) and poster (JPEG) into
// ../Sources/ManyMotions/Resources/MotionTemplates, next to a copy of the catalogue.
//   node scripts/render-previews.mjs [ids,comma]
import {openBrowser, renderMedia, renderStill, selectComposition} from '@remotion/renderer';
import fs from 'node:fs';
import path from 'node:path';
import {fileURLToPath} from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const out = path.resolve(root, '../Sources/ManyMotions/Resources/MotionTemplates');
const catalog = JSON.parse(fs.readFileSync(path.join(root, 'src/catalog.json'), 'utf8'));
const only = process.argv[2]?.split(',');
const serveUrl = path.join(root, 'build/bundle');
for (const dir of ['previews', 'posters']) fs.mkdirSync(path.join(out, dir), {recursive: true});
fs.copyFileSync(path.join(root, 'src/catalog.json'), path.join(out, 'catalog.json'));

const POSTER_AT = {Transition: 0.3, 'emoji-burst': 0.2, confetti: 0.3};
const browser = await openBrowser('chrome', {chromiumOptions: {gl: 'angle'}});
for (const t of catalog.templates) {
	if (only && !only.includes(t.id)) continue;
	const props = {aspect: '16:9', seconds: Math.min(t.seconds, 4.5)};
	if (t.kind === 'overlay') {
		props.transparent = false;
		props.backdrop = 'preview/presenter.mp4';
	}
	if (t.kind === 'slot' || t.optionalSlot) props.video = 'preview/presenter.mp4';
	const composition = await selectComposition({serveUrl, id: t.id, inputProps: props, puppeteerInstance: browser});
	const common = {composition, serveUrl, inputProps: props, puppeteerInstance: browser, scale: 1 / 3, chromiumOptions: {gl: 'angle'}};
	await renderMedia({
		...common,
		codec: 'h264',
		crf: 30,
		imageFormat: 'jpeg',
		jpegQuality: 85,
		pixelFormat: 'yuv420p',
		muted: true,
		concurrency: 3,
		x264Preset: 'slow',
		outputLocation: path.join(out, 'previews', `${t.id}.mp4`),
	});
	const at = POSTER_AT[t.id] ?? POSTER_AT[t.category] ?? 0.72;
	await renderStill({...common, frame: Math.round(at * (composition.durationInFrames - 1)), imageFormat: 'jpeg', jpegQuality: 82, output: path.join(out, 'posters', `${t.id}.jpg`)});
	console.log('ok', t.id);
}
await browser.close({silent: true});
