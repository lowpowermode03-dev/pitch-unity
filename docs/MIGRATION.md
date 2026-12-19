# Unity → Zig/WebGPU migration map

Audit of the tracked repository, 2026-12-18. This is a staged rewrite, not a C#
to Zig conversion. The Unity app and its tests remain intact. The browser prototype implements only simplified versions of some match systems below; it is not a port or parity implementation. Preserve behaviour through
fixtures and differential tests against the C# core, not assumptions based on
this table. In particular, distinguish intended rules from the existing
approximations and document any deliberate changes.

| Existing system | Existing implementation | Zig / browser target and behaviour to preserve | Replacement and validation |
| --- | --- | --- | --- |
| Match lifecycle, 11v11 | `Core/MatchEngine.cs`, `TeamState`, `PitchSpec.cs`; 60 Hz, phases, clock, events, half-time, goals, out-of-play, restarts and substitutions | Fixed-capacity match state, 22 player slots, events, same pitch dimensions and phase transitions | Rewrite state machine and seeded randomness; compare scripted phase/event traces and clock against C# tests, including substitutions and full match. The prototype has 22 slots, a three-minute clock and scoring, but no halves, events or substitutions. |
| Player movement, fatigue | `PlayerAgent.cs`: steering, acceleration, stamina, state and attributes | Fixed-step player state and steering, stamina/speed behaviour | Initial acceleration, deceleration and stamina model implemented with default attributes; AI and collisions differ. Rewrite without Unity; compare positions, sprint/fatigue and boundaries over fixed inputs; add collision and animation sync tests. |
| Ball | `BallPhysics.cs`: gravity, drag, Magnus spin, bounce, rolling resistance and goal frame checks | Reimplement constants and integration in Zig | Compare trajectories, settling, bounce, spin and frame collision against reference fixtures. Check crossbar logic independently rather than assuming the existing approximation is correct. The prototype now translates the core gravity, drag, Magnus, bounce, rolling and frame approximation; reference scenarios run in Zig, but differential C# comparison is still pending. |
| Team tactics and AI | `TeamAI.cs`, formations and team setup in `PlayerAgent.cs`/`MatchEngine.cs`: 4-4-2, 4-3-3, 3-5-2, pressing, marking, support, pass choices and off-ball runs | Port formation anchors, team shape, roles, shared actions and seeded decisions | Reimplement and compare seeded decision and formation traces; test coverage, pass/shoot decisions and offside-aware movement. Adaptive tactics remain new work. |
| Goalkeepers | `TeamAI.cs` goalkeeper positioning; `MatchEngine.cs` save, claim and distribution | Port line positioning, saves and distribution | Scenario tests for shots, claims and release; The prototype has only basic goalkeeper positioning, not saves or claims. |
| Rules | `Referee.cs` tackle/card and approximate offside; `MatchEngine.cs` fouls, set pieces and event handling | Preserve current decisions initially; port all restart types | Goal/out classification and simplified automatic throw/corner/goal-kick restarts are implemented; fouls, offside and full restarts are not. Golden tests for tackles, cards, offside-at-pass, penalty areas and restart placement; improve approximation separately. |
| Controls | `ControlModel.cs` and `Game/TouchControlsUI.cs`: stick, sprint, charge, pass, through, lob, shoot and tackle | Zig consumes explicit input commands; JS translates keyboard/touch | Rebuild browser input and accessible controls; replay input traces at 60 Hz; The prototype has keyboard/mouse and nipple.js touch movement, optional first-person look, pass and shoot only. |
| Rendering and stadium | Unity `MatchView.cs`, `StadiumView.cs`, URP shaders and generated geometry/textures | Zig supplies scene data; isolated browser WebGPU bridge and WGSL replace Unity/URP | The prototype draws a basic sideline-follow or first-person view of a pitch, faceted ball, procedural multi-part players, goals and tiered stands; full PBR, shadows, detailed grass, stadium and streaming all require implementation and GPU validation. Basic grass texture/normal mapping and directional shading are present but unverified in a browser. |
| Animation | `MatchView.cs` procedural player visuals and states | Animation state, blend, IK and ball-contact sync in a new system | New assets/rigging or procedural approach; verify foot locking, transitions and contacts visually; a rudimentary joint-driven gait, limb bulge and procedural garment deformation exist; there is no scanned motion, skeletal skinning or physical cloth simulation. |
| Crowd, audio, broadcast | `CrowdRenderer.cs`, `AudioDirector.cs`, `BroadcastCamera.cs`, `ReplayDirector.cs`, `IntroDirector.cs`, `TrophyIntroView.cs` and `ReplayBuffer` in `Referee.cs` | Migrate event-driven presentation, camera decisions and replay semantics | Replace Unity rendering/audio and snapshot storage; test event-to-camera selection and replay round trips. Crowd LOD, richer reactions and cinematics are new work. |
| Quality and UI | `ControlModel.cs` quality model; `QualityDirector.cs`, `BroadcastHUD.cs`, `GameBootstrap.cs` | Browser capability detection, settings and instrumentation | Replace Unity UI/scaling and measure real GPU/frame timing; test device loss and low capability paths. Slice only detects basic WebGPU support. |
| Build and tests | `build/export.sh`, Unity editor tools, `tests/CoreTests`, edit-mode tests, CI | Separate pinned Zig/WASM build, WGSL, Vercel static output and test suite | Retain Android build; cross-run C# and Zig fixtures, WASM ABI tests, WebGPU browser integration and mobile device tests. |

## Provenance and permission gate

`README.md` and `tools/asset_generator.py` state that project code, procedural
textures and artwork are original and not extracted. The tracked assets are C#,
Unity shader source, settings, generated placeholders, the texture generator,
and a checked-in debug keystore; the initial Unity audit found no third-party model/texture library in the tracked tree. The web prototype now includes CC0 grass, asphalt and photographic skin maps, a MakeHuman base mesh and a CC0 goal-cheer excerpt; see `WEB-SLICE.md` for source and hashes. Unity/URP and other packages in `Packages/manifest.json`, plus nipple.js 0.10.2 (MIT) for the browser joystick, are
external dependencies with their own terms. These statements are not an
independent rights audit. **There is no LICENSE or explicit redistribution grant
in this checkout.** Obtain permission from the rights holders before publishing,
distributing derivatives or reusing assets outside the authorized project.
The new slice uses generated geometry and CC0 grass maps, and no Unity assets; this does not resolve
the repository's licensing status. Do not deploy publicly until permission is
confirmed. The Vercel configuration is preparation, not a deployment.

## Milestone status

1. **In progress:** Zig→WASM build and host ABI tested; WebGPU/WGSL scene implemented, but actual browser/GPU execution is not verified in this environment.
2. **Partial:** 22 entities, movement and a first translation of the Unity ball model; differential validation is pending.
3. **Partial:** prototype controls, basic team movement, passing, shooting, scoring and clock; real browser playability remains unverified and the Unity feature set is not present.
4. **Not started:** player animation, full tactics, stadium, lighting and crowd.
5. **Not started:** broadcast, replay, weather and performance work.

No AAA visual fidelity, mobile performance, or full determinism across platforms
has been demonstrated. Later milestones require their own build, tests and
real-browser/device evidence before being marked complete.

## Next concrete milestone

Split immutable stadium/pitch geometry from changing crowd/player/ball geometry
and upload the static range only when rebuilt; add explicit ABI capacity and
range tests before further visual complexity. Then port a modular configurable
match clock and half-time state with side changes, using C# scenarios as a
reference. The current clock is still a fixed three-minute single period; no
claim of match-lifecycle parity is justified. Browser rendering must be tested
on an environment with a working WebGPU browser, and a complete match plus
physical mobile testing remain outstanding.
