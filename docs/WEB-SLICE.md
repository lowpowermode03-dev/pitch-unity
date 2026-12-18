# Browser football prototype

An early, simplified 11v11 prototype, **not Unity feature parity**. Zig owns
fixed-step player movement, basic AI, 3D ball motion, possession, pass/shoot, out-of-play decisions,
scoring and a three-minute clock; JavaScript handles input, WebGPU and UI. The
Unity project remains intact. See [MIGRATION.md](MIGRATION.md) for the audit,
rights gate and remaining milestones.

## Play and build

Node.js 22 and npm: `npm ci && npm test`, then `npm run build`. Serve with
`python3 -m http.server 8080 --directory dist` and open `http://localhost:8080/`
in a WebGPU-capable browser. HTTPS is required away from localhost. The locked
compiler package is Zig **0.13.0 for Linux x86-64**; other platforms need the
same compiler and an adapted path in the scripts.

The camera is attached to one blue player in first person. Move with WASD or
arrow keys; click the field for mouse look (Escape releases pointer lock). Hold Shift to sprint. Space/P passes and X/K shoots in the facing direction. On touch-capable devices, drag in
the lower-left area to create the nipple.js joystick, drag elsewhere to look and
use the on-screen sprint, pass and shoot buttons. Hybrid devices retain mouse and keyboard
while touch controls are available. All UI is overlaid on the game viewport.

The prototype has basic body separation and swept ball-vs-player collisions; these
are approximations, not a full contact solver, and dense crowds, fast moving
players and the temporary kicker exemption can still produce clipping. The
figures use a simple distance-driven rigid-part gait: there is **no realistic
cloth deformation, skeletal animation or motion matching**. The simplified game
also lacks fouls, offsides, substitutions, realistic keeper saves and equivalent
Unity tactics. Throw-ins, corners and goal kicks use automatic simplified restarts.
Geometry and baked face colours are not realistic materials or lighting.

Vercel builds `dist`, serves WASM with the appropriate MIME type, and revalidates
unversioned assets. No server-side simulation or SPA routing is needed. Deployment
has not been performed; confirm redistribution permissions first. Future large
assets need versioned storage rather than being committed to Git.

## WASM ABI v3

`wasm32-freestanding`, no imports, exported linear `memory`; little-endian.
`engine_api_version() -> u32` returns 3. `engine_reset()` resets the match;
`engine_input(x: f32, z: f32, buttons: u32)` sets movement in [-1,1] and queues
pass (bit 0) / shoot (bit 1) actions and a held sprint flag (bit 2); actions are consumed on the next step, while the sprint flag remains until the next input call.
`engine_look(yaw, pitch)` sets view angles in radians; the pitch is clamped.
`engine_camera_x()`, `engine_camera_z()`, `engine_camera_yaw()` and
`engine_camera_pitch()` return the camera state as f32; `engine_stamina()` returns the controlled player’s stamina from 0 to 100. Movement input is
relative to camera heading. `engine_step()` advances one 1/60-second tick, up to 180 seconds;
`engine_ticks()`, `engine_home_score()` and `engine_away_score()` return u32.
`engine_event()` returns the last goal/out decision (0 none, 1 home goal, 2 away
goal, 3/4 home/away throw, 5/6 home/away corner, 7/8 home/away goal kick);
`engine_restart_ticks()` returns the ticks remaining before an automatic restart.
`engine_vertices_ptr()` returns a byte offset, `engine_vertex_count()` the
triangle-list count (maximum 16384), and `engine_vertex_stride()` 24 bytes. A
vertex is six f32 values: x, y, z in metres, linear RGB. Engine-owned vertex data
is valid until the next step/reset; reacquire the pointer and memory buffer after
calls. The bridge copies the active range into a reusable GPU buffer. The host
caps elapsed time at 100 ms, intentionally dropping excess wall time after a
pause; this is not a network lockstep policy. The shader uses a perspective camera and is not PBR.

## Results recorded 2026-12-18

- `npm test`: Zig tests cover movement/reset, goals, pass/shoot, full time,
  out-of-play decisions, automatic restart, camera bounds, collision scenarios, stamina and movement, and ball settle/bounce/spin/post
  scenarios adapted from the C# tests. WASM compiled and Node tested the ABI,
  movement, reset and camera exports. Procedural geometry is bounded by a fixed vertex buffer. C#-to-Zig differential testing has not been performed.
- `node --check web/main.js`: passed. nipple.js 0.10.2 is pinned; its MIT license is copied to the build output.
- Original C# tests: not run; no .NET SDK/runtime available.
- Browser WebGPU initialization, WGSL compilation, rendering, input and actual
  playability have **not been verified**. A headless Chromium attempt failed to
  launch because this environment lacks `libnspr4.so`, `libnss3.so` and
  `libnssutil3.so`.
  Mobile, Vercel deployment and performance are also unverified. Test on real
  browsers/devices before considering the milestone complete.
