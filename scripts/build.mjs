import { build } from 'esbuild';
import { mkdir, readFile, writeFile } from 'node:fs/promises';

await mkdir('dist', { recursive: true });
await build({ entryPoints: ['src/main.jsx'], bundle: true, minify: true, sourcemap: true, outdir: 'dist/assets', loader: { '.css': 'css' }, target: ['es2020'] });
const html = await readFile('index.html', 'utf8');
await writeFile('dist/index.html', html.replace('<script type="module" src="/src/main.jsx"></script>', '<link rel="stylesheet" href="/assets/main.css"/><script type="module" src="/assets/main.js"></script>'));
console.log('Built NCR BILLIONAIRE into dist/.');
