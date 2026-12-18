# Browser vertical slice

This is a calibration scene, **not a playable football game**. The original Unity
project is unchanged. See [MIGRATION.md](MIGRATION.md) for the audit, rights
gate, gaps and milestone status.

## Build and test

Requires Node.js 22 and npm; `npm ci && npm test` runs Zig native tests, builds
WASM and exercises its real exports in Node. `npm run build` writes `dist/`.
The locked npm package supplies Zig **0.13.0 for Linux x86-64**; on other
platforms install that exact Zig release separately and adapt the compiler path
in the scripts. No Zig binaries or build output are tracked. To serve locally:
`python3 -m http.server 8080 --directory dist` and open
`http://localhost:8080/` in a WebGPU-capable browser. HTTPS is required away
from localhost. A server is needed for fetch; opening the HTML as a file is not
supported. The renderer reports unsupported WebGPU, shader errors and device
loss rather than silently failing.

Vercel uses `npm run build`, serves `dist`, supplies the WASM MIME type and
revalidates the unversioned WASM/shader. Relative URLs work at the static root.
There is no SPA router or server-side simulation. Deployment has not been
performed; confirm redistribution permissions first. Future large assets need a
separate versioned storage/streaming plan rather than committing binaries.

## WASM ABI v1

`wasm32-freestanding`, no imports, exported linear `memory`; little-endian.
`engine_api_version() -> u32` is 1. `engine_reset()` rebuilds initial scene;
`engine_step()` advances exactly one 1/60-second tick and rebuilds it;
`engine_ticks() -> u32` wraps on overflow. `engine_vertices_ptr() -> u32` is a
byte offset in memory; `engine_vertex_count() -> u32` is the number of triangle
list vertices (maximum 512); `engine_vertex_stride() -> u32` is 24 bytes. Each
vertex is six consecutive f32 values: x, y, z in metres, then linear RGB.
Data is engine-owned, read-only to the host, valid until the next step/reset;
reacquire the pointer and memory buffer after calls. The bridge copies the
active range to a reusable GPU buffer. Scene data has no match semantics yet.
The host caps elapsed time at 100 ms to avoid unbounded catch-up after a pause;
this intentionally discards excess wall time and is not a network lockstep
policy. The orthographic shader is deliberately simple, not PBR.

## Results recorded 2026-12-18

- `npm test`: one Zig native test passed; WASM compiled and Node instantiated it,
  checked ABI, bounded vertex count, stepping and deterministic reset.
- `npm run build`: passed in Linux x86-64 with Zig 0.13.0 and Node 22.22.3.
- `node --check web/main.js`: passed. Local HTTP requests returned 200 for the WASM and shader; WASM was served as `application/wasm`.
- Original C# tests: not run; no `dotnet` SDK/runtime available in this environment.
- Browser WebGPU initialization, WGSL compilation, rendering, mobile behaviour,
  Vercel deployment and real-world performance: **not verified**. No browser/GPU
  was available in the execution environment. Verify manually on real supported
  browsers and add automated GPU browser tests before calling milestone 1 done.
