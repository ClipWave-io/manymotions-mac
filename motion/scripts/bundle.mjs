// Bundles the Remotion project into build/bundle (the serve URL every render uses).
import {bundle} from '@remotion/bundler';
import path from 'node:path';
import {fileURLToPath} from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const out = await bundle({
	entryPoint: path.join(root, 'src/index.ts'),
	outDir: path.join(root, 'build/bundle'),
	publicDir: path.join(root, 'public'),
});
console.log(out);
