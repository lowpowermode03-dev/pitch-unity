import { execFileSync } from 'node:child_process';
import { readFile } from 'node:fs/promises';
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
execFileSync(process.execPath, ['scripts/check-sourced-assets.mjs'], { stdio: 'inherit' });
execFileSync('./node_modules/@ryoppippi/zig-linux-x64/zig', ['test', 'engine/src/main.zig'], { stdio: 'inherit' });
execFileSync(process.execPath, ['scripts/build.mjs'], { stdio: 'inherit' });
const { instance } = await WebAssembly.instantiate(await readFile('dist/engine.wasm'), {});
const e = instance.exports;
assert.equal(e.engine_api_version(), 7); e.engine_reset();
assert.equal(e.engine_ticks(), 0); assert.equal(e.engine_vertex_stride(), 36); assert.equal(e.engine_celebration_ticks(), 0);
assert.ok(e.engine_vertex_count() > 0 && e.engine_vertex_count() <= 65536);
const snapshot = () => Array.from(new Float32Array(e.memory.buffer, e.engine_vertices_ptr(), e.engine_vertex_count() * 9));
const initial = snapshot(); assert.ok(initial.some((value, index) => index % 9 === 6 && value === 1)); assert.ok(initial.some((value,index) => index % 9 === 6 && value === 2)); assert.ok(initial.some((value,index) => index % 9 === 6 && value === 3));
for (let i = 0; i < initial.length; i += 9) {
  assert.ok(initial.slice(i, i + 9).every(Number.isFinite));
  if (initial[i + 6] === 3) { assert.ok(initial[i + 7] >= 0 && initial[i + 7] <= 1); assert.ok(initial[i + 8] >= 0 && initial[i + 8] <= 1); }
} e.engine_input(1, 0, 0); for (let i = 0; i < 60; i++) e.engine_step(); assert.equal(e.engine_ticks(), 60); assert.notDeepEqual(snapshot(), initial); assert.equal(e.engine_home_score(), 0); assert.equal(e.engine_away_score(), 0);
e.engine_reset(); assert.deepEqual(snapshot(), initial);
assert.equal(e.engine_camera_mode(), 0); assert.equal(e.engine_camera_y(), 26); e.engine_set_camera_mode(1); assert.equal(e.engine_camera_mode(), 1); e.engine_look(0.5, -4); assert.ok(Math.abs(e.engine_camera_yaw() - 0.5) < 0.0001); assert.ok(Math.abs(e.engine_camera_pitch() + 1.1) < 0.0001);
assert.ok(Number.isFinite(e.engine_camera_x()) && Number.isFinite(e.engine_camera_z()));
e.engine_reset(); const startStamina = e.engine_stamina(); e.engine_input(1, 0, 4); for(let i = 0; i < 600; i++) e.engine_step(); assert.ok(e.engine_stamina() < startStamina); const tired = e.engine_stamina(); e.engine_input(0, 0, 0); for(let i = 0; i < 600; i++) e.engine_step(); assert.ok(e.engine_stamina() > tired);
for (const [file, hash] of [['grass01_c.jpg','af88d2eae2cb99ee0374b1ac53d6b21d57bfa68b152cab21da6ced5dbe02433d'], ['grass01_n.jpg','d257633222833ef99b2d423651591f04cab2552e01830393ef6d5c88e3fc84c3'], ['crowd-goal.mp3','e7ef40aaa01d187204cf18bc201755503700e243e17cb4dfbe2241f8c041e284'], ['road01_c.jpg','abee2095950d3944ed50bdf823e64fac716a949dda23fe023f0131da2adbfac3'], ['human-skin-cc0.jpg','03947d566743beed2fe2357be32a1c3d195ab293d000c910d351e436daa17733']]) { assert.equal(createHash('sha256').update(await readFile(`dist/assets/${file}`)).digest('hex'), hash); }
assert.ok((await readFile('dist/nipplejs.js')).length > 0); assert.ok((await readFile('dist/nipplejs-LICENSE.txt')).length > 0);
console.log('WASM interface and deterministic reset: passed');
