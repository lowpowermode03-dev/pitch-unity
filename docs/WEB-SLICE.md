# FIFA Online 26 — unofficial browser prototype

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

The FIFA Online 26 name is a requested prototype title; this project is not
affiliated with or endorsed by FIFA. A basic sideline tracking camera is the default; the TV/1P button switches
to the original first-person view attached to the controlled player. The scoreboard uses
the geographical team names France and Spain; it is not an official team or
licensed roster, and the kits and generic faces are not authentic likenesses. Move with WASD or
arrow keys relative to the sideline view; in first-person mode click the field
for mouse look (Escape releases pointer lock). Hold Shift to sprint. Space/P passes
and X/K shoots toward the opposing end in TV mode, or the facing direction in first person. On touch-capable devices, drag in
the lower-left area to create the nipple.js joystick, drag elsewhere to look and
use the on-screen sprint, pass and shoot buttons. The in-game sound button
mutes the short goal cheer; browser autoplay policies may require interaction first. Hybrid devices retain mouse and keyboard
while touch controls are available. All UI is overlaid on the game viewport.

The prototype has basic body separation and swept ball-vs-player collisions; these
are approximations, not a full contact solver, and dense crowds, fast moving
players and the temporary kicker exemption can still produce clipping. The
figures use a simple distance-driven joint approximation: knees, feet and
forearms change pose, and limb mesh radius varies slightly with movement. This is
not scanned motion, anatomical muscle simulation, foot IK or skeletal skinning,
and foot sliding can still occur. Shirt and shorts meshes
have bounded, movement-driven procedural vertex deformation, with numbers
following the shirt surface. This is not physical cloth simulation or motion matching; the controlled body is hidden in first person. The simplified game
also lacks fouls, offsides, substitutions, realistic keeper saves and equivalent
Unity tactics. Throw-ins, corners and goal kicks use automatic simplified restarts.
The pitch uses a photographic grass texture and normal map; other geometry uses
simple vertex colours. Sun-like directional shading, distance fog and a filmic
curve are always enabled, but these are not PBR, real shadows, bloom or a full
cinematic post-processing pipeline. There are no realistic player models, hair
meshes or physical cloth simulation. The nearest player within 25 m uses a simplified head extracted from
MakeHuman; other heads and forearms use low-poly ellipsoids. The LOD can pop; a real CC0 human-skin photograph supplies subtle luminance detail,
not a real person's face or a scanned player model. The stadium has larger low-detail tiered stands, an asphalt-based texture on
stand structures, a canopy, structural trusses, tunnel facades, floodlight geometry and animated crowd billboards; it is not a detailed crowd
simulation. The figures have procedural numbers and original, unofficial crests.

Vercel builds `dist`, serves WASM with the appropriate MIME type, and revalidates
unversioned assets. No server-side simulation or SPA routing is needed. Deployment
has not been performed; confirm redistribution permissions first. Future large
assets need versioned storage rather than being committed to Git.

## WASM ABI v7

`wasm32-freestanding`, no imports, exported linear `memory`; little-endian.
`engine_api_version() -> u32` returns 7. `engine_reset()` resets the match;
`engine_input(x: f32, z: f32, buttons: u32)` sets movement in [-1,1] and queues
pass (bit 0) / shoot (bit 1) actions and a held sprint flag (bit 2); actions are consumed on the next step, while the sprint flag remains until the next input call.
`engine_look(yaw, pitch)` sets view angles in radians; the pitch is clamped.
`engine_set_camera_mode(u32)` selects sideline (0) or first person (1);
`engine_camera_mode()` returns the mode. `engine_camera_x()`, `engine_camera_y()`, `engine_camera_z()`, `engine_camera_yaw()` and
`engine_camera_pitch()` return the camera state as f32; `engine_stamina()` returns the controlled player’s stamina from 0 to 100. Movement input is
relative to camera heading. `engine_step()` advances one 1/60-second tick, up to 180 seconds;
`engine_ticks()`, `engine_home_score()` and `engine_away_score()` return u32.
`engine_event()` returns the last goal/out decision (0 none, 1 home goal, 2 away
goal, 3/4 home/away throw, 5/6 home/away corner, 7/8 home/away goal kick);
`engine_restart_ticks()` returns the ticks remaining before an automatic restart;
`engine_celebration_ticks()` returns the remaining goal-reaction ticks.
`engine_vertices_ptr()` returns a byte offset, `engine_vertex_count()` the
triangle-list count (maximum 65536), and `engine_vertex_stride()` 36 bytes. A
vertex is nine f32 values: x, y, z in metres, linear RGB, a material ID
(0 = coloured geometry, 1 = grass, 2 = stadium, 3 = skin), then two UV coordinates. Engine-owned vertex data
is valid until the next step/reset/camera-mode change; reacquire the pointer and memory buffer after
calls. The bridge copies the active range into a reusable GPU buffer. The host
caps elapsed time at 100 ms, intentionally dropping excess wall time after a
pause; this is not a network lockstep policy. The shader uses a perspective camera and is not PBR.

## Results recorded 2026-12-18

- `npm test`: Zig tests cover movement/reset, goals, pass/shoot, full time,
  out-of-play decisions, automatic restart, camera bounds, collision scenarios, garment/limb deformation, stamina and movement, and ball settle/bounce/spin/post
  scenarios adapted from the C# tests. WASM compiled and Node tested the ABI,
  movement, reset and camera exports. Procedural geometry is bounded by a fixed vertex buffer. C#-to-Zig differential testing has not been performed.
- WGSL and pipeline validation: `npm install --no-save webgpu@0.6.2` then
  `node scripts/test-shader.mjs` passed with Dawn’s null backend. This verifies
  compilation and pipeline interfaces, not rendering or browser execution.
- `node --check web/main.js`: passed. nipple.js 0.10.2 is pinned; its MIT license is copied to the build output.
- Original C# tests: not run; no .NET SDK/runtime available.
- Browser WebGPU initialization, browser WGSL compilation, rendering, input and actual
  playability have **not been verified**. A headless Chromium attempt failed to
  launch because this environment lacks `libnspr4.so`, `libnss3.so` and
  `libnssutil3.so`.
  Mobile, Vercel deployment and performance are also unverified. Test on real
  browsers/devices before considering the milestone complete.

## Asset provenance

`web/assets/grass01_c.jpg`, `grass01_n.jpg` and `road01_c.jpg` are from
[Calinou/seamless-textures](https://github.com/Calinou/seamless-textures),
commit `b4c1fd2598606243f4b67016dee1e606951a82d5`; the repository states CC0
1.0 and its license text is included as `web/assets/grass-CC0.txt`. The source
blobs are `110f4327c1f3a6321c7044f808e9aafca466f770` and
`c446fbb613b40b7002d4f7a67ee7244f261e4b1c`, and
`b79d39f48a1f89eee893b91e5fe9b27df33e075f`; build tests verify SHA-256 hashes.
This asset license does not resolve the missing license grant for this project.
No official club badges, real player names or likenesses are included.

`web/assets/crowd-goal.mp3` is a CC0 excerpt of Philipp Feit / itmightgetloud's
[Millerntor Stadium goal reaction](https://freesound.org/people/itmightgetloud/sounds/829455/).
The excerpt was taken from [BeVieira07/boleiro-manager](https://github.com/BeVieira07/boleiro-manager),
commit `a035d7007c3c4d3e26cd2cbd54f78f40b4af8293`, blob
`ed149f4b976fd1d3131ddd1fcb920f900a127a00`; its source notes identify it as a
15.0–17.9 second CC0 clip. SHA-256 is checked by the build test. Playback is
triggered by goals only; it is not continuous crowd ambience.

`web/assets/human-skin-cc0.jpg` is an anonymous photograph of human skin from
[Wikimedia Commons](https://commons.wikimedia.org/wiki/File:Image_skin_texture.jpg),
which lists the file as CC0 1.0. The identical file was retrieved from
[v...211/comfyUI-SkinDetailer.-py](https://github.com/vvvvvvvvvvvv211/comfyUI-SkinDetailer.-py)
commit `7e22a52ee76fc17c3d56f3394e5df836ca22ad85`, blob
`07d51f9935e8d628e4a4208a00f154e6ee629aae`. Only its luminance modulates
generic skin colours; it is not a facial texture or an individual's likeness.
The detailed head is derived from the CC0 MakeHuman base mesh, not a scan. It is
static: there is no facial animation, skeletal skinning or anatomical muscle
model. `engine/assets/makehuman/base.obj` is the original full body source; the
converter uses only faces in its body group above the neck. Rebuild the derived
head with `node scripts/prepare-head.mjs`. Builds verify the checked-in binary
matches the source and converter. Only one nearby player uses this head at a time.

The prototype rebuilds and uploads a large scene buffer each fixed step; actual
GPU memory use and performance, especially on phones, remain unmeasured.

### MakeHuman head source

The CC0 base mesh comes from [makehumancommunity/makehuman](https://github.com/makehumancommunity/makehuman),
commit `a8bc2d54ff0ac92e78ff71431b1023eda42bf482`, blob
`d26635e9326e3cca30778fd7b9c00062b03cce09` (`makehuman/data/3dobjs/base.obj`).
The source header identifies the 2020 CC0 release by Data Collection AB, Joel
Palmius and Jonas Hauquier; the asset license is included in
`engine/assets/makehuman/LICENSE.ASSETS.md`. MakeHuman's program code is
separately AGPL; none of that code is imported. The extracted, clustered head is
1,884 triangles and uses the existing generic skin-detail photo, not MakeHuman
face textures or a real player's likeness. Rights in the rest of this project
remain unresolved.

### Overhaul pass — 2026-12-18

The sideline camera is fixed-step smoothed and follows a weighted ball/player
position; it is not a broadcast director or replay system. The selected player
is rendered in this mode. WASM ABI changed from 6 to 7. The reset scene contains
63,330 vertices, leaving little room in the 65,536-vertex buffer. The entire
scene is still rebuilt and uploaded, so a static/dynamic buffer split is a
priority before adding geometry. The 0.13.0 compiler remains pinned: the
available `@ryoppippi/zig-linux-x64` registry latest inspected was a 0.14.0
development build, not a stable upgrade candidate. A current stable compiler
should be evaluated using an appropriately pinned distribution in a separate
validated change.

Validation: `npm test` passed 22 Zig tests and Node/WASM checks;
`node scripts/test-shader.mjs` passed Dawn null-backend validation. No browser
or physical mobile/GPU test was possible in this environment: the earlier
Chromium launch lacked NSS/NSPR libraries and no browser executable is present.
Camera framing, inputs, performance, and actual rendering remain unverified.
