// Design check: renders frames of templates at fractions of their duration into a folder.
//   node scripts/frames.mjs <outDir> <aspect> <ids,comma|all> [fractions=0.15,0.4,0.7,0.95]
import {openBrowser, renderStill, selectComposition} from '@remotion/renderer';
import fs from 'node:fs';
import path from 'node:path';
import {fileURLToPath} from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const catalog = JSON.parse(fs.readFileSync(path.join(root, 'src/catalog.json'), 'utf8'));
const [outDir, aspect = '16:9', which = 'all', fr = '0.15,0.4,0.7,0.95'] = process.argv.slice(2);
const ids = which === 'all' ? catalog.templates.map((t) => t.id) : which.split(',');
const fractions = fr.split(',').map(Number);
const serveUrl = path.join(root, 'build/bundle');
fs.mkdirSync(outDir, {recursive: true});
const browser = await openBrowser('chrome', {chromiumOptions: {gl: 'angle'}});
for (const id of ids) {
	const t = catalog.templates.find((x) => x.id === id);
	const props = {aspect};
	if (t.kind === 'overlay') {
		props.transparent = false;
		props.backdrop = 'preview/presenter.mp4';
	}
	if (t.kind === 'slot' || t.optionalSlot) props.video = 'preview/presenter.mp4';
	const composition = await selectComposition({serveUrl, id, inputProps: props, puppeteerInstance: browser});
	for (const [i, f] of fractions.entries()) {
		const frame = Math.min(composition.durationInFrames - 1, Math.round(f * (composition.durationInFrames - 1)));
		await renderStill({composition, serveUrl, inputProps: props, frame, output: path.join(outDir, `${id}_${aspect.replace(':', 'x')}_${i}.jpg`), imageFormat: 'jpeg', jpegQuality: 80, scale: 0.5, puppeteerInstance: browser});
	}
	console.log('ok', id);
}
await browser.close({silent: true});
