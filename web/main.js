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
  if (instance.exports.engine_api_version() !== 7) throw new Error('Unsupported engine interface version.');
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
  const pipeline = await device.createRenderPipelineAsync({ layout: 'auto', vertex: { module: shader, entryPoint: 'vertex_main', buffers: [{ arrayStride: 36, attributes: [{ shaderLocation: 0, offset: 0, format: 'float32x3' }, { shaderLocation: 1, offset: 12, format: 'float32x3' }, { shaderLocation: 2, offset: 24, format: 'float32' }, { shaderLocation: 3, offset: 28, format: 'float32x2' }] }] }, fragment: { module: shader, entryPoint: 'fragment_main', targets: [{ format }] }, primitive: { topology: 'triangle-list', cullMode: 'none' }, depthStencil: { format: 'depth24plus', depthWriteEnabled: true, depthCompare: 'less' } });
  const buffer = device.createBuffer({ size: 65536 * 36, usage: GPUBufferUsage.VERTEX | GPUBufferUsage.COPY_DST });
  const camera = device.createBuffer({ size: 32, usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST });
  async function loadTexture(path, format) {
    const response = await fetch(path);
    if (!response.ok) throw new Error(`Texture download failed (${response.status}).`);
    const bitmap = await createImageBitmap(await response.blob(), { colorSpaceConversion: 'none' });
    try {
      if (bitmap.width > device.limits.maxTextureDimension2D || bitmap.height > device.limits.maxTextureDimension2D) throw new Error('Texture exceeds device limits.');
      const texture = device.createTexture({ size: [bitmap.width, bitmap.height], format, usage: GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.COPY_DST | GPUTextureUsage.RENDER_ATTACHMENT });
      device.queue.copyExternalImageToTexture({ source: bitmap }, { texture }, [bitmap.width, bitmap.height]);
      return texture;
    } finally { bitmap.close(); }
  }
  const [grass, grassNormal, stadiumTexture, skinTexture] = await Promise.all([loadTexture('./assets/grass01_c.jpg', 'rgba8unorm-srgb'), loadTexture('./assets/grass01_n.jpg', 'rgba8unorm'), loadTexture('./assets/road01_c.jpg', 'rgba8unorm-srgb'), loadTexture('./assets/human-skin-cc0.jpg', 'rgba8unorm-srgb')]);
  const sampler = device.createSampler({ addressModeU: 'repeat', addressModeV: 'repeat', magFilter: 'linear', minFilter: 'linear' });
  const cameraGroup = device.createBindGroup({ layout: pipeline.getBindGroupLayout(0), entries: [
    { binding: 0, resource: { buffer: camera } }, { binding: 1, resource: sampler },
    { binding: 2, resource: grass.createView() }, { binding: 3, resource: grassNormal.createView() }, { binding: 4, resource: stadiumTexture.createView() }, { binding: 5, resource: skinTexture.createView() }
  ] });
  let depth, width = 0, height = 0;
  return () => {
    const dpr = Math.min(window.devicePixelRatio || 1, 2);
    const w = Math.max(1, Math.min(device.limits.maxTextureDimension2D, Math.round(canvas.clientWidth * dpr)));
    const h = Math.max(1, Math.min(device.limits.maxTextureDimension2D, Math.round(canvas.clientHeight * dpr)));
    if (w !== width || h !== height) { width = canvas.width = w; height = canvas.height = h; depth?.destroy(); depth = device.createTexture({ size: [w, h], format: 'depth24plus', usage: GPUTextureUsage.RENDER_ATTACHMENT }); }
    const count = engine.engine_vertex_count(), stride = engine.engine_vertex_stride();
    if (stride !== 36 || count > 65536) throw new Error('Invalid engine vertex buffer.');
    device.queue.writeBuffer(buffer, 0, engine.memory.buffer, engine.engine_vertices_ptr(), count * stride);
    device.queue.writeBuffer(camera, 0, new Float32Array([engine.engine_camera_x(), engine.engine_camera_y(), engine.engine_camera_z(), 0, engine.engine_camera_yaw(), engine.engine_camera_pitch(), w / h, 0]));
    const encoder = device.createCommandEncoder();
    const pass = encoder.beginRenderPass({ colorAttachments: [{ view: context.getCurrentTexture().createView(), clearValue: { r: 0.27, g: 0.42, b: 0.49, a: 1 }, loadOp: 'clear', storeOp: 'store' }], depthStencilAttachment: { view: depth.createView(), depthClearValue: 1, depthLoadOp: 'clear', depthStoreOp: 'store' } });
    pass.setPipeline(pipeline); pass.setBindGroup(0, cameraGroup); pass.setVertexBuffer(0, buffer); pass.draw(count); pass.end(); device.queue.submit([encoder.finish()]);
  };
}
try {
  const engine = await loadEngine(); engine.engine_reset();
  const render = await createRenderer(engine);
  const score = document.querySelector('#score'), clock = document.querySelector('#clock'), stamina = document.querySelector('#stamina');
  const cameraButton = document.querySelector('#camera');
  function updateCameraLabel() { const first = engine.engine_camera_mode() === 1; cameraButton.textContent = first ? '1P' : 'TV'; cameraButton.setAttribute('aria-label', first ? 'Switch to broadcast camera' : 'Switch to first-person camera'); }
  cameraButton.addEventListener('click', () => { engine.engine_set_camera_mode(engine.engine_camera_mode() === 0 ? 1 : 0); if (engine.engine_camera_mode() === 0 && document.pointerLockElement === canvas) document.exitPointerLock(); touchPointer = null; updateCameraLabel(); });
  updateCameraLabel();
  const keys = new Set();
  const crowdCheer = new Audio('./assets/crowd-goal.mp3'); crowdCheer.preload = 'none'; crowdCheer.volume = 0.55;
  const soundButton = document.querySelector('#sound'); let soundMuted = false, previousGoals = 0;
  soundButton.addEventListener('click', () => { soundMuted = !soundMuted; crowdCheer.muted = soundMuted; soundButton.textContent = soundMuted ? '×' : '♪'; soundButton.setAttribute('aria-label', soundMuted ? 'Unmute crowd sound' : 'Mute crowd sound'); soundButton.setAttribute('aria-pressed', String(soundMuted)); });
  const touchControls = document.querySelector('#touch-controls');
  let pending = 0, stickX = 0, stickZ = 0, yaw = 0, pitch = -0.28, touchPointer = null, lastX = 0, lastY = 0, sprintTouch = false;
  const mapping = { ArrowUp: 'up', w: 'up', ArrowDown: 'down', s: 'down', ArrowLeft: 'left', a: 'left', ArrowRight: 'right', d: 'right' };
  // Capability detection rather than a mobile/desktop UA guess: hybrids retain both inputs.
  function enableTouch() { touchControls.hidden = false; }
  if (navigator.maxTouchPoints > 0 || matchMedia('(any-pointer: coarse)').matches) enableTouch();
  window.addEventListener('pointerdown', event => { if (event.pointerType === 'touch') enableTouch(); }, { capture: true });
  if (!window.nipplejs) throw new Error('Touch joystick library failed to load.');
  const joystick = window.nipplejs.create({ zone: document.querySelector('#stick-zone'), mode: 'dynamic', size: 110, color: 'white', restOpacity: 0.55 });
  joystick.on('move', (_event, data) => { const force = Math.min(1, data.force || 0); stickX = data.vector.x * force; stickZ = data.vector.y * force; });
  joystick.on('end', () => { stickX = 0; stickZ = 0; });
  window.addEventListener('keydown', event => {
    const key = event.key.length === 1 ? event.key.toLowerCase() : event.key;
    if (mapping[key] || key === ' ' || key === 'p' || key === 'x' || key === 'k') event.preventDefault();
    if (mapping[key] || key === 'Shift') keys.add(key);
    if (!event.repeat && (key === ' ' || key === 'p')) pending |= 1;
    if (!event.repeat && (key === 'x' || key === 'k')) pending |= 2;
  });
  window.addEventListener('keyup', event => keys.delete(event.key.length === 1 ? event.key.toLowerCase() : event.key));
  window.addEventListener('blur', () => { keys.clear(); stickX = 0; stickZ = 0; sprintTouch = false; });
  canvas.addEventListener('pointerdown', event => {
    if (engine.engine_camera_mode() !== 1) return;
    if (event.pointerType === 'mouse') { if (document.pointerLockElement !== canvas) canvas.requestPointerLock?.(); }
    else if (event.pointerType === 'touch' && touchPointer === null) { touchPointer = event.pointerId; lastX = event.clientX; lastY = event.clientY; canvas.setPointerCapture(event.pointerId); }
  });
  window.addEventListener('mousemove', event => { if (document.pointerLockElement === canvas) { yaw += event.movementX * 0.003; pitch = Math.max(-1.1, Math.min(0.8, pitch - event.movementY * 0.003)); } });
  canvas.addEventListener('pointermove', event => { if (event.pointerId === touchPointer) { yaw += (event.clientX - lastX) * 0.005; pitch = Math.max(-1.1, Math.min(0.8, pitch - (event.clientY - lastY) * 0.005)); lastX = event.clientX; lastY = event.clientY; } });
  for (const type of ['pointerup', 'pointercancel', 'lostpointercapture']) canvas.addEventListener(type, event => { if (event.pointerId === touchPointer) touchPointer = null; });
  const sprintButton = document.querySelector('#sprint');
  sprintButton.addEventListener('pointerdown', event => { event.preventDefault(); sprintTouch = true; sprintButton.setPointerCapture(event.pointerId); });
  for (const type of ['pointerup', 'pointercancel', 'lostpointercapture']) sprintButton.addEventListener(type, () => { sprintTouch = false; });
  document.querySelectorAll('[data-action]').forEach(button => button.addEventListener('pointerdown', event => { event.preventDefault(); pending |= Number(button.dataset.action); }));
  document.querySelector('#restart').addEventListener('click', () => { engine.engine_reset(); updateCameraLabel(); pending = 0; yaw = 0; pitch = -0.28; previousGoals = 0; crowdCheer.pause(); crowdCheer.currentTime = 0; });
  function updateInput() {
    const active = direction => [...keys].some(key => mapping[key] === direction);
    const x = Math.max(-1, Math.min(1, Number(active('right')) - Number(active('left')) + stickX));
    const z = Math.max(-1, Math.min(1, Number(active('up')) - Number(active('down')) + stickZ));
    engine.engine_look(yaw, pitch); engine.engine_input(x, z, pending | ((keys.has('Shift') || sprintTouch) ? 4 : 0)); pending = 0;
  }
  status.textContent = 'WASD move · mouse look · Shift sprint · Space pass · X shoot';
  let previous, accumulator = 0;
  function frame(time) {
    try {
      if (previous !== undefined) accumulator += Math.min((time - previous) / 1000, 0.1);
      previous = time;
      while (accumulator >= 1 / 60) { updateInput(); engine.engine_step(); accumulator -= 1 / 60; }
      const seconds = Math.floor(engine.engine_ticks() / 60);
      stamina.style.width = `${Math.max(0, Math.min(100, engine.engine_stamina()))}%`;
      const home = engine.engine_home_score(), away = engine.engine_away_score(), goals = home + away;
      if (goals > previousGoals && !soundMuted) { crowdCheer.currentTime = 0; crowdCheer.play().catch(() => {}); }
      previousGoals = goals;
      score.textContent = `${home} — ${away}`;
      clock.textContent = `${String(Math.floor(seconds / 60)).padStart(2, '0')}:${String(seconds % 60).padStart(2, '0')} / 03:00`;
      const labels = ['', 'France goal', 'Spain goal', 'France throw-in', 'Spain throw-in', 'France corner', 'Spain corner', 'France goal kick', 'Spain goal kick'];
      status.textContent = seconds >= 180 ? 'Full time · press Restart to play again' : engine.engine_celebration_ticks() > 0 ? labels[engine.engine_event()] : engine.engine_restart_ticks() > 0 ? `${labels[engine.engine_event()]} · restarting` : (engine.engine_camera_mode() === 0 ? (touchControls.hidden ? 'WASD move · Shift sprint · Space pass · X shoot · TV camera' : 'Use the stick to move · TV camera') : (touchControls.hidden ? 'WASD move · mouse look · Shift sprint · Space pass · X shoot' : 'Drag to look · use the stick to move'));
      render(); requestAnimationFrame(frame);
    } catch (error) { fail(error.message); console.error(error); }
  }
  requestAnimationFrame(frame);
} catch (error) { fail(error.message); console.error(error); }
