import { readFile } from 'node:fs/promises';
import { createHash } from 'node:crypto';
import assert from 'node:assert/strict';

// Integrity/properties of locally staged third-party assets, not a complete
// glTF validator and not proof that the renderer supports these models.
const files = [
  ['engine/assets/innerscene/neutral-59ee4cbe96e07698.glb', '59ee4cbe96e07698c139d6ef9aa6e3965bac553cb9f826c7238bef953d958662'],
  ['engine/assets/innerscene/stride-61e0538d75e289c1.glb', '61e0538d75e289c19576a74666a46418b357acd365855db94790ee3b7d75f450'],
  ['engine/assets/innerscene/strike-4d09e5934a5ba79c.glb', '4d09e5934a5ba79c46bd12c36dd85055e32ca58b269b8166aaa54c0e0b0b25e8'],
  ['engine/assets/ambientcg/grass005-color.jpg', '5fd8edc1a04e2b9b093229dd0ec41f29668dda9fc698f6610b12cdd83b7690cb'],
  ['engine/assets/ambientcg/grass005-normal.jpg', 'f89e3a1701511d379a9772774ec6b9d7b7ccf3e944fdcc2b98c09dee4cfd804f'],
];
for (const [path, expected] of files) {
  const bytes = await readFile(path);
  assert.equal(createHash('sha256').update(bytes).digest('hex'), expected, `${path}: unexpected hash`);
  if (!path.endsWith('.glb')) continue;
  assert.equal(bytes.toString('ascii', 0, 4), 'glTF');
  assert.equal(bytes.readUInt32LE(4), 2);
  assert.equal(bytes.readUInt32LE(8), bytes.length);
  const jsonLength = bytes.readUInt32LE(12);
  assert.equal(bytes.toString('ascii', 16, 20), 'JSON');
  assert.ok(jsonLength <= bytes.length - 20);
  const gltf = JSON.parse(bytes.toString('utf8', 20, 20 + jsonLength));
  assert.ok(gltf.meshes?.length && gltf.materials?.length && gltf.images?.length);
  assert.ok(!(gltf.skins?.length || gltf.animations?.length), `${path}: expected static model`);
  assert.ok([...(gltf.images || []), ...(gltf.buffers || [])].every(item => !item.uri), `${path}: external asset URI`);
}
console.log('Staged CC0 asset hashes and basic GLB container checks passed (not rendered).');
