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
