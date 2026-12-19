import { execFileSync } from 'node:child_process';
import { cpSync, mkdirSync, rmSync } from 'node:fs';
const zig = './node_modules/@ryoppippi/zig-linux-x64/zig';
execFileSync(process.execPath, ['scripts/prepare-head.mjs', '--check'], { stdio: 'inherit' });
rmSync('dist', { recursive: true, force: true }); mkdirSync('dist', { recursive: true });
execFileSync(zig, ['build-exe', 'engine/src/main.zig', '-target', 'wasm32-freestanding', '-O', 'ReleaseSmall', '-fno-entry', '-rdynamic', '-femit-bin=dist/engine.wasm'], { stdio: 'inherit' });
cpSync('web', 'dist', { recursive: true }); cpSync('renderer/shaders/scene.wgsl', 'dist/scene.wgsl'); cpSync('node_modules/nipplejs/dist/nipplejs.js', 'dist/nipplejs.js'); cpSync('node_modules/nipplejs/LICENSE', 'dist/nipplejs-LICENSE.txt');
console.log('Built dist/ with Zig 0.13.0');
