# Browser football prototype

An early, simplified 11v11 prototype, **not Unity feature parity**. Zig owns
fixed-step player movement, basic AI, flat ball motion, possession, pass/shoot,
scoring and a three-minute clock; JavaScript handles input, WebGPU and UI. The
Unity project remains intact. See [MIGRATION.md](MIGRATION.md) for the audit,
rights gate and remaining milestones.

## Play and build

Node.js 22 and npm: `npm ci && npm test`, then `npm run build`. Serve with
`python3 -m http.server 8080 --directory dist` and open `http://localhost:8080/`
in a WebGPU-capable browser. HTTPS is required away from localhost. The locked
compiler package is Zig **0.13.0 for Linux x86-64**; other platforms need the
same compiler and an adapted path in the scripts.

Move with WASD/arrows or on-screen arrows. Blue attacks upward. The yellow marker
shows the controlled player; approach the ball to take possession. Space/P passes,
X/K shoots; the on-screen buttons offer touch input. Restart resets the match.
The simplified prototype has no fouls, offsides, set pieces, substitutions,
realistic keeper saves, airborne ball, animation or Unity-equivalent tactics.
The ball rebounds at boundaries. Graphics are simple blocks, not finished assets.

Vercel builds `dist`, serves WASM with the appropriate MIME type, and revalidates
unversioned assets. No server-side simulation or SPA routing is needed. Deployment
has not been performed; confirm redistribution permissions first. Future large
assets need versioned storage rather than being committed to Git.

## WASM ABI v2

`wasm32-freestanding`, no imports, exported linear `memory`; little-endian.
`engine_api_version() -> u32` returns 2. `engine_reset()` resets the match;
`engine_input(x: f32, z: f32, buttons: u32)` sets movement in [-1,1] and queues
pass (bit 0) / shoot (bit 1); actions are consumed on the next step.
`engine_step()` advances one 1/60-second tick, up to 180 seconds;
`engine_ticks()`, `engine_home_score()` and `engine_away_score()` return u32.
`engine_vertices_ptr()` returns a byte offset, `engine_vertex_count()` the
triangle-list count (maximum 4096), and `engine_vertex_stride()` 24 bytes. A
vertex is six f32 values: x, y, z in metres, linear RGB. Engine-owned vertex data
is valid until the next step/reset; reacquire the pointer and memory buffer after
calls. The bridge copies the active range into a reusable GPU buffer. The host
caps elapsed time at 100 ms, intentionally dropping excess wall time after a
pause; this is not a network lockstep policy. The shader is not PBR.

## Results recorded 2026-12-18

- `npm test`: four Zig native tests passed (reset/movement, goals, pass/shoot, full time);
  WASM compiled and Node tested the ABI, movement and reset.
- `node --check web/main.js`: passed.
- Original C# tests: not run; no .NET SDK/runtime available.
- Browser WebGPU initialization, WGSL compilation, rendering, input and actual
  playability have **not been verified** in a browser/GPU in this environment.
  Mobile, Vercel deployment and performance are also unverified. Test on real
  browsers/devices before considering the milestone complete.
