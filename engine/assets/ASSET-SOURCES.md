# Staged CC0 candidate assets (not in the game)

The files in `innerscene/` and `ambientcg/` are source assets for a future
renderer pipeline. They are not loaded, rendered, or copied to `dist/`. Their
presence does not change player visuals or establish performance. The project
as a whole still needs rights clearance before public distribution.

## Innerscene footballer GLBs

Innerscene's source pages identify these as CC0 1.0, derived from MakeHuman CC0
assets with original props. They are **static poses**, with no skeleton, clips or
muscle motion, not scans of named players:

- [Standing](https://www.innerscene.com/tools/library/3d-parts/soccer-player-standing-3d-person-team-sports-f55b1b4f)
- [Running](https://www.innerscene.com/tools/library/3d-parts/soccer-player-running-3d-person-team-sports-7293f9db)
- [Kicking](https://www.innerscene.com/tools/library/3d-parts/soccer-player-kicking-3d-person-team-sports-bc15ef89)
- [Source terms](https://www.innerscene.com/tools/library/terms)

The checked-in versions are optimized derivatives retrieved from
[`niktolis/pitchvolt-ai`](https://github.com/niktolis/pitchvolt-ai/tree/7e5e192541c06c2788cf8341ae297d543e433b7b/web/public/assets/hero)
at commit `7e5e192541c06c2788cf8341ae297d543e433b7b`, which describes its
source and optimization in its `docs/architecture/hero-assets.md`. They were
processed there to remove decorative ball/number nodes and reduce size. Source
originals are not stored here. Each contains 13 meshes and embedded images;
`EXT_texture_webp` and `KHR_texture_transform` are required. Locally inspected
GLB JSON has no skins, animations or external URIs. The source claims roughly
71k triangles per optimized pose; this has not been independently rendered or
performance-tested. These are high-detail reference assets, not yet suitable
as 22 animated actors in the existing 65,536-vertex CPU scene.

| File | SHA-256 | Git blob |
| --- | --- | --- |
| `innerscene/neutral-59ee4cbe96e07698.glb` | `59ee4cbe96e07698c139d6ef9aa6e3965bac553cb9f826c7238bef953d958662` | `736a76e1000e03954925016c8e75c2169f69a82f` |
| `innerscene/stride-61e0538d75e289c1.glb` | `61e0538d75e289c19576a74666a46418b357acd365855db94790ee3b7d75f450` | `5d88073f668548f2eab286655f2dcd30e5e9d1ac` |
| `innerscene/strike-4d09e5934a5ba79c.glb` | `4d09e5934a5ba79c46bd12c36dd85055e32ca58b269b8166aaa54c0e0b0b25e8` | `60c944bc6ff2a1a0829de1836ea6bc1ae1d869a2` |

## ambientCG Grass005

[Grass005](https://ambientcg.com/view?id=Grass005), by ambientCG, is provided
under [CC0 1.0](https://docs.ambientcg.com/license/). Color and OpenGL normal
maps were retrieved from `fastrouter/experiments-costa-vista`, commit
`23e87108a281ac827e2ea23691aa7bf4b544146e`, whose `ATTRIBUTION.md` identifies
them as the 1K Grass005 maps. These are **1024×1024**, lower resolution than
the already-used 2048×2048 grass maps, so they are not a resolution upgrade and
are staged for visual/material comparison only. Source calls the material
procedural with bitmap elements, not a photoscan.

| File | SHA-256 | Git blob |
| --- | --- | --- |
| `ambientcg/grass005-color.jpg` | `5fd8edc1a04e2b9b093229dd0ec41f29668dda9fc698f6610b12cdd83b7690cb` | `ff69ce196d4cb0281f58d1bcd8023f959eedcab4` |
| `ambientcg/grass005-normal.jpg` | `f89e3a1701511d379a9772774ec6b9d7b7ccf3e944fdcc2b98c09dee4cfd804f` | `e1341781be6dc35d5fc964b2851e4dde7a7485f0` |

`node scripts/check-sourced-assets.mjs` checks hashes and basic GLB container
properties, not texture visual quality, asset rights independently, glTF full
conformance or rendering. A future implementation needs mesh/material import,
texture-extension support, UVs, GPU instancing/LOD, animated licensed rigs, and
browser/device verification before these assets could replace current figures.
