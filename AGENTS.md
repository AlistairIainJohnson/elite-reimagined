# AGENTS.md — Elite Reimagined (Godot 4.7.2)

## Mandatory Project Memory Review
- Read [memory/ARCHITECTURE_AND_DEVELOPMENT_MEMORY.md](memory/ARCHITECTURE_AND_DEVELOPMENT_MEMORY.md) at the start of every session before designing or implementing changes, and keep it updated when major architecture or milestones land.

## Stack & Engine Invariants
- **Engine**: Godot 4.7.2 Standard (`Forward+` renderer, `Jolt Physics 3D` default).
- **Primary Runtime Language**: Strictly typed **GDScript 2.0**.
- **Offline Tooling Language**: Python 3.13+ managed with `uv` in `tools/`, plus headless **Blender** (`bpy`) for ship blueprint mesh reconstruction.
- **Architectural Rule — Data Externalization**: Zero hardcoded domain rules, tables, or constants in core engine GDScript. All commodity data, equipment tables, ship blueprint headers/stats, system name tokens, ranks, and mission parameters MUST reside in external JSON files in `data/` and be validated against `schemas/`.
- **Coordinate System & Local Bubble**:
  - Right-handed Y-up (`1.0 unit = 1.0 meter`).
  - Active combat/docking bubble kept near `(0, 0, 0)`.
  - Floating origin rebasing triggered when player distance from origin exceeds `2,500.0 m`.
- **Flight & Orientation Invariant**:
  - Ships use an orthonormal `Basis` (`nosev`, `roofv`, `sidev`).
  - Call `transform.basis = transform.basis.orthonormalized()` every physics tick (`TIDY`) to prevent cumulative floating-point rounding drift.
  - Support both **Modernized Arcade-Sim Default** (pitch/roll/yaw + mouse aim + target lead) and **Classic 1984 Mode** (pitch/roll-only, strict BBC docking tolerances).

## Web Platform & WebGL 2 Invariants
- **Web Audio Mixer Pipeline**:
  - Always enforce `audio/general/default_playback_type.web = 0` (Stream mode) in `project.godot`. Never use Sample mode (`1`) when using custom buses, bus effects, or dynamic stems.
  - Wrap Web exports in a custom HTML shell (`web/shell.html`) with a user-gesture start gate to satisfy browser autoplay policies prior to `AudioContext` startup.
- **WebGL 2 Shader Uniform Limits**:
  - **NEVER** use `instance uniform` for ship models, occluders, or starfields (hardware uniform buffer cap in WebGL 2).
  - Use standard uniforms and `ShaderMaterial`.
- **Web Renderer & Audio Buffer**:
  - Always set `renderer/rendering_method.web="gl_compatibility"`, `anti_aliasing/quality/msaa_3d.web=0`, and `audio/driver/output_latency.web=150` (or higher) in `project.godot` to prevent WebGL2 fallback stalls and audio buffer underruns on the single-threaded Web main thread.
  - On Web (`OS.has_feature("web")`), disable `environment.glow_enabled` (avoids 6 full-screen bloom passes per frame) and enable `fast_mode` on heavy procedural fragment shaders (`starscape`, `planet_surface`, `planet_clouds`, `sun_surface`).
- **Web Music Encoding & Single-Stream Decoding**:
  - Store music loops as `.ogg` (Ogg Vorbis, `AudioStreamOggVorbis`), never large `.wav` files imported with IMA-ADPCM (`compress/mode=2`).
  - On Web (`OS.has_feature("web")`), `MusicDirector` must stream a single pre-mixed movement `.ogg` (`*_mix.ogg`) rather than decoding 4–8 simultaneous stem streams on the browser main thread.

## Hidden-Line Removal (HLR) Invariants
- Black depth-occluding materials used for `RenderMode.HIDDEN_LINE` **MUST** set `cull_mode = BaseMaterial3D.CULL_DISABLED` so inward or mixed-winding hull faces never cull and expose background objects.
- Procedural sphere occluders (`SpaceSun`, `SpacePlanet`) **MUST** use the exact same `(lon_segs, lat_segs)` polyhedron tessellation as their wireframe mesh (slightly inset, e.g. `0.996 * radius`) and rotate in sync so wireframe chords never dip inside the occluder.
- When syncing a legacy boolean (`classic_wireframe_mode`) with a multi-state enum (`render_mode`), always guard setters against re-entrant overwrites.

## Figure-Ground Starscape & Luminance Invariants
- Deep space void: near-black (`#03050B`–`#070B14`, emission `0.0`).
- Nebula clouds: saturation `≤ 30%`, linear albedo `≤ 0.12`, emission below glow threshold (`< 1.0`).
- Skybox background stars: peak linear brightness `≤ 0.65`, no twinkling (`< 5%` variation), never bloom.
- Foreground combat VFX and target dots exclusively own bloom/HDR (`> 1.0` linear).
- Velocity stardust: desaturated cool grey, unshaded, `alpha ≤ 0.35`.

## Audio Architecture Invariants
- Dynamic soundtrack driven by `MusicDirector` using top-level `AudioStreamInteractive` switching between `AudioStreamSynchronized` 4-stem clips (`strings`, `winds`, `brass`, `percussion`).
- **NEVER** nest `AudioStreamInteractive` inside `AudioStreamSynchronized` (Godot proposal #12957).
- Support standardized 4-stem OGG manifest in `data/music_manifest.json` for live stem hot-swapping.

## Verification Protocol (Mandatory Before Reporting Completion)
Run the unified script:
```bash
./scripts/verify.sh --visual
```
Or run individual tiers:
1. Refresh class cache: `godot --headless --path . --import`
2. GDScript parse check: `godot --headless --path . --check-only --script <res://path/to/script.gd>`
3. Schema & Python validation: `uv run --directory tools python -m unittest discover -s . -p "test_*.py" -v`
4. Headless GUT test suite: `godot --headless --path . -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit`
5. Non-headless visual QA on macOS Metal: `godot --path . --resolution 1280x720 -s tools/capture_frame.gd -- <scene> _verify/<name>.png`

## GitHub Pages CI Invariant
- In `.github/workflows/deploy.yml`, keep `actions/upload-pages-artifact` and `actions/deploy-pages` in separate `build` and `deploy` (`needs: build`) jobs so artifact metadata is always available before deployment.

## 3D Model, UV & Attachment Invariants
- **Outward Normals on Base & High-Poly Meshes**: Always run `remove_doubles` + `recalc_face_normals` on base `Hull` meshes (except flat `logo`/`plate`) before UV unwrapping, not only inside `build_high_poly_hull`.
- **UV Projection Dispatch & Ordering**:
  - Project/re-project UVs on `HullHigh` **after** `DetailBevel` / `DetailSubsurf` / `RockDisplace` modifiers.
  - Use `project_station_face_uvs` (`tile_meters=76.0`) for stations (`coriolis`, `dodo`), `project_organic_rock_uvs` (continuous 3D oblique UVs) for curved/asymmetric meshes (`rock_hermit`, `asteroid`, `boulder`, `splinter`, `thargon`), and continuous linear symmetric UVs (`0.65 * dx + 0.35 * (1.0 - dz)`) for standard ships (avoid per-polygon normal-axis switching on slanted/subdivided hulls).
- **Coplanar Details & High-Poly Profiles**: Offset interior emissive/canopy sub-faces outward (`0.06–0.08 m`) so they never z-fight or clip; keep sharp asymmetric hulls (`thargon`) on `fighter_hard_surface` rather than Catmull-Clark `alien_curved`.
- **Hardpoint Placement (`EquipmentVisualAttacher`)**: Derive forward-mid (`-Z`) pylon positions from the active mesh's `AABB` (`HullHigh` when visible, else `Hull`), match rail count to carried/max missiles, and suppress `front_laser` barrels when `blueprint.laser_power <= 0`.
