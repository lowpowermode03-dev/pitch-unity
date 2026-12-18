// Browser integration and the isolated WebGPU bridge. Simulation data comes from WASM.
const status = document.querySelector('#status');
const errorPanel = document.querySelector('#error');
const canvas = document.querySelector('#scene');
function fail(message) { status.textContent = 'Unable to start'; errorPanel.hidden = false; errorPanel.textContent = message; }
async function loadEngine() {
  const response = await fetch('./engine.wasm');
  if (!response.ok) throw new Error(`Engine download failed (${response.status}).`);
  // arrayBuffer also works on hosts that do not supply application/wasm.
  const { instance } = await WebAssembly.instantiate(await response.arrayBuffer(), {});
  if (instance.exports.engine_api_version() !== 2) throw new Error('Unsupported engine interface version.');
  return instance.exports;
}
async function createRenderer(engine) {
  if (!navigator.gpu) throw new Error('WebGPU is unavailable. Use a current WebGPU-enabled browser over HTTPS or localhost.');
  const adapter = await navigator.gpu.requestAdapter();
  if (!adapter) throw new Error('No compatible WebGPU adapter was found.');
  const device = await adapter.requestDevice();
  device.lost.then(info => fail(`Graphics device lost: ${info.message || info.reason}. Reload to retry.`));
  const context = canvas.getContext('webgpu');
  if (!context) throw new Error('Could not create a WebGPU canvas context.');
  const format = navigator.gpu.getPreferredCanvasFormat();
  context.configure({ device, format, alphaMode: 'opaque' });
  const shaderResponse = await fetch('./scene.wgsl');
  if (!shaderResponse.ok) throw new Error(`Shader download failed (${shaderResponse.status}).`);
  const shader = device.createShaderModule({ code: await shaderResponse.text() });
  const info = await shader.getCompilationInfo();
  const errors = info.messages.filter(message => message.type === 'error');
  if (errors.length) throw new Error(`WGSL compilation failed: ${errors.map(e => e.message).join('; ')}`);
  const pipeline = await device.createRenderPipelineAsync({ layout: 'auto', vertex: { module: shader, entryPoint: 'vertex_main', buffers: [{ arrayStride: 24, attributes: [{ shaderLocation: 0, offset: 0, format: 'float32x3' }, { shaderLocation: 1, offset: 12, format: 'float32x3' }] }] }, fragment: { module: shader, entryPoint: 'fragment_main', targets: [{ format }] }, primitive: { topology: 'triangle-list', cullMode: 'none' }, depthStencil: { format: 'depth24plus', depthWriteEnabled: true, depthCompare: 'less' } });
  const buffer = device.createBuffer({ size: 16384 * 24, usage: GPUBufferUsage.VERTEX | GPUBufferUsage.COPY_DST });
  let depth, width = 0, height = 0;
  return () => {
    const dpr = Math.min(window.devicePixelRatio || 1, 2);
    const w = Math.max(1, Math.min(device.limits.maxTextureDimension2D, Math.round(canvas.clientWidth * dpr)));
    const h = Math.max(1, Math.min(device.limits.maxTextureDimension2D, Math.round(canvas.clientHeight * dpr)));
    if (w !== width || h !== height) { width = canvas.width = w; height = canvas.height = h; depth?.destroy(); depth = device.createTexture({ size: [w, h], format: 'depth24plus', usage: GPUTextureUsage.RENDER_ATTACHMENT }); }
    const count = engine.engine_vertex_count(), stride = engine.engine_vertex_stride();
    if (stride !== 24 || count > 16384) throw new Error('Invalid engine vertex buffer.');
    device.queue.writeBuffer(buffer, 0, engine.memory.buffer, engine.engine_vertices_ptr(), count * stride);
    const encoder = device.createCommandEncoder();
    const pass = encoder.beginRenderPass({ colorAttachments: [{ view: context.getCurrentTexture().createView(), clearValue: { r: 0.025, g: 0.07, b: 0.05, a: 1 }, loadOp: 'clear', storeOp: 'store' }], depthStencilAttachment: { view: depth.createView(), depthClearValue: 1, depthLoadOp: 'clear', depthStoreOp: 'store' } });
    pass.setPipeline(pipeline); pass.setVertexBuffer(0, buffer); pass.draw(count); pass.end(); device.queue.submit([encoder.finish()]);
  };
}
try {
  const engine = await loadEngine(); engine.engine_reset();
  const render = await createRenderer(engine);
  const score = document.querySelector('#score'), clock = document.querySelector('#clock');
  const keys = new Set(), directions = new Set();
  let pending = 0;
  const mapping = { ArrowUp: 'up', w: 'up', ArrowDown: 'down', s: 'down', ArrowLeft: 'left', a: 'left', ArrowRight: 'right', d: 'right' };
  window.addEventListener('keydown', event => {
    const key = event.key.length === 1 ? event.key.toLowerCase() : event.key;
    if (mapping[key] || key === ' ' || key === 'p' || key === 'x' || key === 'k') event.preventDefault();
    if (mapping[key]) keys.add(key);
    if (!event.repeat && (key === ' ' || key === 'p')) pending |= 1;
    if (!event.repeat && (key === 'x' || key === 'k')) pending |= 2;
  });
  window.addEventListener('keyup', event => keys.delete(event.key.length === 1 ? event.key.toLowerCase() : event.key));
  window.addEventListener('blur', () => { keys.clear(); directions.clear(); });
  document.querySelectorAll('[data-dir]').forEach(button => {
    button.addEventListener('pointerdown', event => { event.preventDefault(); button.setPointerCapture(event.pointerId); directions.add(button.dataset.dir); });
    for (const name of ['pointerup', 'pointercancel', 'lostpointercapture']) button.addEventListener(name, () => directions.delete(button.dataset.dir));
  });
  document.querySelectorAll('[data-action]').forEach(button => button.addEventListener('pointerdown', event => { event.preventDefault(); pending |= Number(button.dataset.action); }));
  document.querySelector('#restart').addEventListener('click', () => { engine.engine_reset(); pending = 0; });
  function updateInput() {
    const active = direction => directions.has(direction) || [...keys].some(key => mapping[key] === direction);
    const x = Number(active('right')) - Number(active('left'));
    const z = Number(active('up')) - Number(active('down'));
    engine.engine_input(x, z, pending); pending = 0;
  }
  status.textContent = 'Blue team · move to the ball';
  let previous, accumulator = 0;
  function frame(time) {
    try {
      if (previous !== undefined) accumulator += Math.min((time - previous) / 1000, 0.1);
      previous = time;
      while (accumulator >= 1 / 60) { updateInput(); engine.engine_step(); accumulator -= 1 / 60; }
      const seconds = Math.floor(engine.engine_ticks() / 60);
      score.textContent = `${engine.engine_home_score()} — ${engine.engine_away_score()}`;
      clock.textContent = `${String(Math.floor(seconds / 60)).padStart(2, '0')}:${String(seconds % 60).padStart(2, '0')} / 03:00`;
      const labels = ['', 'Blue goal', 'Red goal', 'Blue throw-in', 'Red throw-in', 'Blue corner', 'Red corner', 'Blue goal kick', 'Red goal kick'];
      status.textContent = seconds >= 180 ? 'Full time · press Restart to play again' : engine.engine_restart_ticks() > 0 ? `${labels[engine.engine_event()]} · restarting` : 'Blue team · move to the ball';
      render(); requestAnimationFrame(frame);
    } catch (error) { fail(error.message); console.error(error); }
  }
  requestAnimationFrame(frame);
} catch (error) { fail(error.message); console.error(error); }
