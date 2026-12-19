// Optional: npm install --no-save webgpu@0.6.2, then node scripts/test-shader.mjs
// Dawn's null backend validates WGSL and pipeline interfaces; it does not render.
import { readFile } from 'node:fs/promises';
const { create, globals } = await import('webgpu');
Object.assign(globalThis, globals);
const gpu = create(['backend=null']);
const adapter = await gpu.requestAdapter();
if (!adapter) throw new Error('No Dawn null adapter');
const device = await adapter.requestDevice();
const shader = device.createShaderModule({ code: await readFile('renderer/shaders/scene.wgsl', 'utf8') });
const info = await shader.getCompilationInfo();
for (const message of info.messages) console.log(`${message.type}: ${message.message}`);
if (info.messages.some(message => message.type === 'error')) throw new Error('WGSL compilation failed');
await device.createRenderPipelineAsync({ layout: 'auto', vertex: { module: shader, entryPoint: 'vertex_main', buffers: [{ arrayStride: 36, attributes: [
  { shaderLocation: 0, offset: 0, format: 'float32x3' },
  { shaderLocation: 1, offset: 12, format: 'float32x3' },
  { shaderLocation: 2, offset: 24, format: 'float32' },
  { shaderLocation: 3, offset: 28, format: 'float32x2' }
] }] }, fragment: { module: shader, entryPoint: 'fragment_main', targets: [{ format: 'bgra8unorm' }] }, primitive: { topology: 'triangle-list', cullMode: 'none' }, depthStencil: { format: 'depth24plus', depthWriteEnabled: true, depthCompare: 'less' } });
console.log('Dawn null-backend WGSL and pipeline validation passed (no rendering).');
device.destroy();
