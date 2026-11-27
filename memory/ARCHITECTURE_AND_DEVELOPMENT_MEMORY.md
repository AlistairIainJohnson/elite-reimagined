# ARCHITECTURE_AND_DEVELOPMENT_MEMORY.md — Elite Reimagined

This memory log persists architectural decisions, implementation milestones, invariant constraints, and reference specifications for **Elite Reimagined**.

---

## 1. Project Overview & Architectural Vision
- **Target Engine**: Godot 4.7.2 Standard (`Forward+` on desktop, WebGL2-compatible export on Web, `Jolt Physics 3D`).
- **Target Experience**: Faithful yet modernized reimagining of BBC Micro *Elite* (Disc / 6502 Second Processor Edition).
- **Core Pillars**:
  1. **Canonical Simulation Core**: Deterministic 6502 Tribonacci 8-galaxy generator (2,048 star systems), `TT151`/`GVL` 8-bit modular economy, orthonormal `Basis` flight, `HITCH` laser combat, 3D elliptical scanner (`SCAN`), and docking envelopes.
  2. **Modern Faceted PBR & Retro Aesthetics**: Low-poly beveled PBR hulls derived from canonical 34 ship blueprints, crisp 2D vector cockpit HUD, procedural starscapes obeying figure-ground separation, and a toggleable **Classic Wireframe Mode**.
  3. **Activity-Driven 4-Stem Soundtrack**: 6-state adaptive orchestral score (`MusicDirector`) with *The Blue Danube* docking waltz homage and retro procedural SFX.
  4. **Accessibility & QoL**: Modernized Arcade-Sim defaults (pitch/roll/yaw + mouse aim + target lead reticle + forgiving docking) paired with a one-click **Classic 1984 Mode** toggle.
  5. **Data Externalization**: Zero hardcoded domain rules or parameters in core engine code; all tables stored in `data/*.json` and validated by `schemas/*.schema.json`.

---

## 2. Platform & Engine Invariants
- **Strictly Typed GDScript 2.0**: All engine code enforces static typing and return types.
- **Godot 4.7.2 Guardrails**:
  - Overriding methods with typed returns requires explicit returns.
  - `ThemeDB.set_project_theme()` does not exist; mutate `ThemeDB.get_project_theme()` in-place.
  - Audio Web playback type must be `0` (Stream mode): `audio/general/default_playback_type.web = 0`.
  - Input events use standard physical keycodes.
- **WebGL2 Compliance**:
  - No `instance uniform` arrays for room/ship instances exceeding 1024 instances.
  - Shaders use standard uniforms.

---

## 3. Milestones & Phase Progress

| Phase | Description | Status | Verification Summary |
| --- | --- | --- | --- |
| **Phase 0** | Scaffold, Data Extraction & Galaxy PRNG | Complete | 7/7 GUT tests passed (53 asserts), Tier 1 GDScript parse check OK, Tier 1b JSON schema validation OK. Verified Tibedied, Lave, Diso, Zaonce, Riedquat, 8-galaxy loop, and 2,048 systems. |
| **Phase 1** | Economy, Equipment & Docked Station UI | Complete | 14/14 GUT tests passed (112 asserts). Tier 1 & 1b OK. Tier 3 visual QA passed with 4 screenshots (`phase1_station_status.png`, `phase1_station_market.png`, `phase1_short_chart.png`, `phase1_long_chart.png`). Verified TT151/GVL market formulas, outfitting, multi-slot saves, short/long charts. |
| **Phase 2** | 34-Ship Blueprint Parser & Blender Pipeline | Complete | 21/21 GUT tests passed (354 asserts). All 34 ships extracted from 6502 assembly to `data/ships/*.json` + `ship_catalog.json` and validated by JSON schema. All 34 watertight faceted PBR `.glb` models built in headless Blender with authentic BBC line wireframes (`GL_LINES`) and sockets (`LaserMuzzle`, `EngineGlow`, `DockingSlot`). Tier 3 visual QA passed with 3 Metal screenshots (`phase2_cobra_pbr.png`, `phase2_cobra_wireframe.png`, `phase2_coriolis.png`). |
| **Phase 3** | Orthonormal Flight, Origin & Starscapes | Pending | — |
| **Phase 4** | Cockpit HUD, 3D Scanner, AI & Docking | Pending | — |
| **Phase 5** | 4-Stem Orchestral Soundtrack & SFX | Pending | — |
| **Phase 6** | Combat Ranks, Story Missions & Witchspace | Pending | — |
| **Phase 7** | Title Shell, Training Sim, QA & Exports | Pending | — |

---

## 4. Key Reference Data & Specifications
- Galaxy 0, System 0: `Tibedied` (seeds `0x5A4A`, `0x0248`, `0xB753`).
- Galaxy 0 Starting System: `Lave` (Rich Agricultural, Dictatorship, Tech Level 5, coordinates `20, 173`).
- Single Tribonacci Twist: `s0' = s1`, `s1' = s2`, `s2' = (s0 + s1 + s2) & 0xFFFF`. Advance system = 4 twists (`TT20`).
- Galactic Hyperdrive Jump: Rotate each of the 6 seed bytes left by 1 bit within its byte (`Ghy`). 8 jumps cycle back to Galaxy 0.
