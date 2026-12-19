// Deterministically extract and spatially cluster the CC0 MakeHuman head.
// Only the body group above the neck is used; no helper or joint geometry.
import { readFile, writeFile } from 'node:fs/promises';
import { createHash } from 'node:crypto';
const source = await readFile('engine/assets/makehuman/base.obj');
if (createHash('sha256').update(source).digest('hex') !== '8e761e6624b8f54536409135d1636da63b32486a90d4897f84e121d144f6fb4c') throw new Error('Unexpected MakeHuman source hash');
const vertices = [], faces = []; let group = '';
for (const line of source.toString('utf8').split(/\r?\n/)) {
  if (line.startsWith('v ')) vertices.push(line.trim().split(/\s+/).slice(1, 4).map(Number));
  else if (line.startsWith('g ')) group = line.trim().split(/\s+/)[1];
  else if (group === 'body' && line.startsWith('f ')) {
    const face = line.trim().split(/\s+/).slice(1).map(item => Number(item.split('/')[0]) - 1);
    if (face.every(index => vertices[index] && vertices[index][1] >= 6)) faces.push(face);
  }
}
const grid = 0.12, keys = new Map(), clusters = new Map();
for (const face of faces) for (const index of face) if (!keys.has(index)) {
  const p = vertices[index], key = p.map(value => Math.round(value / grid)).join(','); keys.set(index, key);
  const cluster = clusters.get(key) || { sum: [0, 0, 0], count: 0 }; p.forEach((value, i) => cluster.sum[i] += value); cluster.count++; clusters.set(key, cluster);
}
const triangles = [], unique = new Set();
for (const face of faces) for (let i = 1; i + 1 < face.length; i++) {
  const points = [face[0], face[i], face[i + 1]].map(index => keys.get(index));
  if (new Set(points).size !== 3) continue;
  const canonical = [...points].sort().join('|'); if (unique.has(canonical)) continue; unique.add(canonical);
  for (const key of points) {
    const c = clusters.get(key), [x,y,z] = c.sum.map(value => value / c.count);
    // Local metres, head base 1.48m; generic skin-detail UV, not a facial texture.
    triangles.push(x * 0.12, 1.48 + (y - 6) * 0.12, (z - 0.65) * 0.12, Math.max(0, Math.min(1, (x + 0.9) / 1.8)), Math.max(0, Math.min(1, (y - 6) / 2.5)));
  }
}
if (!triangles.length || triangles.length % 15) throw new Error('Invalid head geometry');
const output = Buffer.alloc(triangles.length * 4); triangles.forEach((value, i) => output.writeFloatLE(value, i * 4));
const path = 'engine/src/data/makehuman-head.bin';
if (process.argv.includes('--check')) {
  const existing = await readFile(path); if (!existing.equals(output)) throw new Error('Generated head is out of date');
} else await writeFile(path, output);
console.log(`MakeHuman head: ${triangles.length / 15} triangles, ${output.length} bytes`);
