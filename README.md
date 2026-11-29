# Elite Reimagined

[![Engine: Godot 4.7.2](https://img.shields.io/badge/Engine-Godot%204.7.2%20Standard-478CBF?logo=godotengine&logoColor=white)](https://godotengine.org/)
[![Physics: Jolt 3D](https://img.shields.io/badge/Physics-Jolt%203D-orange)](https://github.com/godot-jolt/godot-jolt)
[![Language: GDScript 2.0](https://img.shields.io/badge/Language-GDScript%202.0%20(Strictly%20Typed)-blue)](https://docs.godotengine.org/)
[![Tests: GUT Passed](https://img.shields.io/badge/Tests-60%2F60%20GUT%20Passed-brightgreen)](https://github.com/bitwes/Gut)
[![Data: Externalized JSON](https://img.shields.io/badge/Data-100%25%20Schema%20Validated-yellowgreen)](https://json-schema.org/)

A modernized, faithful reimagining of the canonical BBC Micro **Elite** (1984 Disc / 6502 Second Processor Edition), developed in **Godot 4.7.2 Standard** (`Forward+` on desktop, WebGL2 export support, and `Jolt Physics 3D`).

---

## Overview

**Elite Reimagined** bridges the gap between authentic 1984 simulation algorithms and modern space sim ergonomics. It combines clean-room algorithmic fidelity (exact 6502 seeds, Tribonacci galaxy generation, 8-bit market formulas, orthonormal basis flight, and 3D wireframe scanner) with modern low-poly beveled PBR ships, procedural starscapes, a dynamic 4-stem orchestral soundtrack, and a one-click toggle to switch into authentic 1984 vector wireframe aesthetics.

```
       ▲  [Forward View]
     ◄ ■ ► [Scanner / Instruments]
       ▼  [Orthonormal Basis Flight]
```

---

## Core Pillars & Features

### 1. Canonical Simulation Core
- **Tribonacci 8-Galaxy Generator**: Bit-for-bit recreation of the original 6502 pseudo-random number generator (`TT20`), producing the canonical 2,048 star systems (including Lave, Diso, Riedquat, Zaonce, and Tibedied) with authentic two-letter syllable naming tokens.
- **Modular Trading Economy**: Faithful implementation of the `TT151` and `GVL` 8-bit market mechanics across all 17 canonical commodities (Food, Textiles, Firearms, Minerals, Narcotics, Computers, Alien Items, etc.) with economic volatility, fluctuating supply, and contraband legal risks.
- **Orthonormal Basis Flight (`TIDY`)**: 3D orientation simulation driven by an orthonormal `Basis` (`nosev`, `roofv`, `sidev`) re-orthonormalized each physics tick to prevent cumulative floating-point rounding drift.
- **Floating Origin Bubble**: Combat and docking coordinate origin rebases seamlessly when moving beyond 2,500 meters, ensuring jitter-free precision across astronomical distances.

### 2. Dual Visual Aesthetic: Modern PBR & 1984 Retro Wireframe
- **34 Watertight PBR Ships & Stations**: Constructed from canonical 1984 vertices and 1991 Archimedes solid-face tables (Cobra Mk III, Viper, Krait, Anaconda, Thargoid, Coriolis Station, Dodecahedron Station, Cargo Canisters, and Asteroids) featuring authentic shipyard color palettes (Faulcon DeLacy, Core Dynamics, Lakon Spaceways, System Authority, etc.) with 1024×1024 PBR texture suites (albedo, normal, roughness, emission).
- **Retro Wireframe Mode Toggle (`V` / `O` Keypress)**: Instantaneously toggle between modern faceted PBR models and canonical 1984 green/white vector wireframes (`GL_LINES`). In wireframe mode, modern equipment attachments and engine plumes are automatically hidden for authentic 1984 aesthetics.
- **Vector Cockpit HUD & 3D Elliptical Scanner**: Beveled cockpit canopy frame with integrated 3D elliptical wireframe scanner (`SCAN`), altitude stalks, 4-way cycling space compass (`STN`, `PLN`, `SUN`, `BUY`), safe zone and hostile indicator bulbs (`S` / `E`), 4-slot missile bays, and radar contact distance telemetry.
- **Figure-Ground Deep Space Starscape**: Procedural 360° celestial sky shader adhering to strict figure-ground separation principles: near-black deep space void, desaturated low-emission nebulae, non-blooming background stars, and velocity stardust needle streaks.

### 3. Activity-Driven 4-Stem Adaptive Soundtrack & SFX
- **Dynamic Orchestral Score**: Top-level `MusicDirector` dynamically blending 4 stems (`strings`, `winds`, `brass`, `percussion`) across 6 activity states (`docked`, `cruise`, `approach`, `combat`, `thargoid`, `hyperspace`) using `AudioStreamSynchronized`.
- **Docking Waltz Homage**: High-fidelity symphonic arrangement of Johann Strauss II's *The Blue Danube*, Op. 314 seamlessly engaging during docking corridor approach and autopilot alignment.
- **Procedural Retro SFX**: Authentic sound effects for laser pulses, missile launches, shield impacts, hull hits, docking chimes, alert klaxons, and resonant hyperspace spool/emergence booms.

### 4. Space Flight, Combat & Planetary Navigation
- **3D Relativistic Hyperspace Conduit**: 5-second warp charge countdown with resonant spool audio, entry flash, camera FOV dilation from $58^\circ$ to $82^\circ$, 16 concentric rotating energy rings, $32\times$ boosted electric cyan stardust streaks, and a deep emergence sub-bass boom upon arriving in the destination star system.
- **High-Luminance Sun & Solar Scooping**: Realistic thermal gradient driving cabin temperature gauges (`CT`), corona fuel scooping (0.50 LY/sec), and emergency overheating alerts.
- **Procedural Planet Lave & Low Orbit**: Atmospheric boundary simulation driving cockpit radar altitude meters (`ALT`).
- **Tactical Combat Loops**: Multi-view laser mounts (Forward, Rear, Left, Right), missile lock-on and launch, ECM defense pulses (`E`), screen-clearing Energy Bombs (`Tab`), breakable asteroid mining with scoopable mineral drops, and hostile Witchspace Thargoid ambushes (`K` or mis-jump).
- **Docking Envelope & Smooth Autopilot**: Multi-stage docking computer aligning through corridor gates with roll synchronization and slot orientation.

### 5. Architectural Rule: Zero Hardcoded Domain Rules
Core GDScript source files contain zero hardcoded commodity tables, equipment stats, ship attributes, or mission parameters. All domain parameters are externalized in `data/*.json` and strictly validated by `schemas/*.schema.json`.

---

## Historical Lineage, Code Sources & Attributions

This project is built as an educational homage and architectural modernization of *Elite*. The algorithmic foundation, mathematical models, and visual topologies are directly derived from or cross-referenced against the following code sources and historical archives:

| Source / Project | Primary Authors / Maintainers | License / Status | Role in Elite Reimagined |
| :--- | :--- | :--- | :--- |
| **[Elite (BBC Micro, 1984)](http://www.elitehomepage.org/)** | David Braben & Ian Bell (Acornsoft) | Historical Copyright © 1984 Ian Bell & David Braben | Foundational game design, Tribonacci procedural galaxy generation (`TT20`), syllable token naming (`cpl`), modular 8-bit trading economy formulas (`TT151`/`GVL`), orthonormal basis flight (`TIDY`), 3D scanner (`SCAN`), and docking envelope tolerances. |
| **[BBC Micro Elite Annotated Disassembly](https://elite.bbcelite.com/)** | Mark Moxon | Creative Commons Attribution-NonCommercial 4.0 (CC BY-NC 4.0) | Complete mathematical reference and verification for 6502 assembly routines, PRNG seeds, galactic hyperdrive twist rotations, market pricing, and laser hit detection cones. |
| **[Elite Source Code Library](https://github.com/markmoxon/elite-source-code-library)** | Mark Moxon | Educational / Research | BeebAsm build cross-checks for the 6502 Second Processor and BBC Disc assembly listings of vertex and edge tables. |
| **[Ian Bell's BBC Elite Archive](http://www.elitehomepage.org/bbc/)** | Ian Bell | Original Author Archive / Historical Preservation | Original BBC BASIC ship builder disk images, coordinate tables, and canonical face descriptors for all 34 ships, stations, cargo, and ordnance. |
| **[Archimedes Elite 3D Solid Models (B5052480.C)](https://github.com/markmoxon/archimedes-elite)** | Warren Burch, David Braben, Ian Bell (Acornsoft / Superior Software, 1991) | Historical Copyright © 1991 Warren Burch, David Braben & Ian Bell | Canonical solid face topology triangulations, shipyard manufacturer color palettes, and surface normal orientations used in `build_ship_glbs.py`. |
| **[Elite: The New Kind](https://github.com/fesh0r/newkind)** | Christian Pinder | GPL-2.0-or-later | Reverse-engineered C reference for 32-bit floating-point adaptations of 8-bit 6502 arithmetic in trading and procedural generation. |
| **[Oolite Space Sim](https://github.com/OoliteProject/oolite)** | Giles Williams, Jens Ayton & Oolite Contributors | GPL-2.0 | Format references for canonical Elite `.dat` wireframe models and coordinate transformations. |
| **[The Blue Danube Op. 314](https://musopen.org/music/9862-the-blue-danube-op-314/)** | Johann Strauss II / Musopen Symphony Orchestra | Public Domain / CC0 1.0 Universal | Iconic docking waltz homage in `MusicDirector` when engaging the Docking Computer or entering the Coriolis approach corridor. |

### Engine & Third-Party Runtime Frameworks
- **[Godot Engine](https://godotengine.org/)**: Version 4.7.2 Standard (MIT License, Copyright © 2007–present Juan Linietsky, Ariel Manzur, and contributors).
- **[Jolt Physics 3D (Godot Jolt)](https://github.com/godot-jolt/godot-jolt)**: High-performance 3D physics solver (MIT License, Copyright © Jorrit Rouwe).
- **[GUT (Godot Unit Test)](https://github.com/bitwes/Gut)**: Automated test harness executing headless unit and integration test suites (MIT License, Copyright © Tom Wesley).

### Offline Tooling Ecosystem (`tools/`)
- **[uv](https://astral.sh/uv)**: High-performance Python package and environment manager (Astral Software).
- **[Blender (bpy)](https://www.blender.org/)**: Headless mesh construction, BMesh planar triangulation, UV unwrapping, and glTF 2.0 export (Blender Foundation).
- **Python Libraries**: `pygltflib`, `trimesh`, `jsonschema`, `numpy`, `scipy`, `Pillow`, `beautifulsoup4`, `httpx`, `mido`.

*Full machine-readable attributions and license texts are cataloged in [`data/dependencies_and_attributions.json`](data/dependencies_and_attributions.json).*

---

## Flight Controls & Keybindings

### In-Flight Controls

| Action | Primary Key | Secondary / Action | Description |
| :--- | :--- | :--- | :--- |
| **Pitch Down / Up** | `W` / `S` | `Up` / `Down` Arrow | Pitch ship nose down or up |
| **Roll Left / Right** | `A` / `D` | `Left` / `Right` Arrow | Bank ship left or right |
| **Yaw Left / Right** | `Z` / `C` | Mouse X (Arcade Mode) | Yaw ship left or right |
| **Accelerate / Decelerate** | `Space` / `Shift` | Mouse Wheel Up / Down | Adjust throttle |
| **Fire Active Laser** | `Enter` | Left Mouse Button | Fires active view laser mount |
| **Arm / Disarm Missile** | `M` | `U` | Cycles missile bay lock |
| **Fire Missile** | `F` | Right Mouse Button | Launches locked guided missile |
| **ECM Defense Pulse** | `E` | — | Emits electronic counter-measures |
| **Energy Bomb** | `Tab` | — | Clears all hostile ships within 8,000m |
| **Hyperdrive Jump** | `J` | `hyperspace_jump` | Initiates jump countdown to target star |
| **Cycle Space Compass** | `\` | `U` | Cycles compass: Station, Planet, Sun, Buoy |
| **Retro Wireframe Toggle** | `V` | `O` | Toggles between Modern PBR and 1984 Wireframe |
| **Docking Autopilot** | `C` | — | Engages automatic station docking corridor alignment |
| **Cockpit Views** | `1` / `2` / `3` / `4` | F1 / F2 / F3 / F4 | Forward, Rear, Left, Right viewports |
| **Witchspace Test Ambush** | `K` | — | Triggers instant Thargoid ambush |

---

## Project Structure

```
elite-reimagined/
├── assets/
│   ├── audio/          # 4-stem WAV stems (strings, winds, brass, percussion) & SFX
│   ├── icons/          # 17 vector SVG commodity icons
│   ├── ships/          # 34 watertight PBR GLB models + canonical wireframe meshes
│   └── textures/       # 1024x1024 procedural albedo, normal, roughness, and emission maps
├── core/
│   ├── audio/          # MusicDirector and dynamic 4-stem audio synchronization
│   ├── data/           # GameData schema-validated runtime configuration loader
│   ├── economy/        # TT151/GVL market engine, trading, and outfitting
│   ├── events/         # EventBus decoupled gameplay signals
│   ├── flight/         # FlightController orthonormal basis flight physics
│   ├── missions/       # MissionManager combat progression and story missions
│   ├── save/           # SaveManager multi-slot Commander Jameson persistence
│   └── universe/       # 6502 Tribonacci GalaxyGenerator and UniverseState
├── data/               # Externalized JSON definitions (commodities, ships, rules, music)
├── game/
│   ├── ai/             # TrafficManager, Police Vipers, and AI combat dogfighting
│   ├── cockpit/        # CockpitHUD, 3D elliptical scanner, and instrument dials
│   ├── combat/         # LaserBolt, GuidedMissile, and tactical weapon systems
│   ├── flight/         # PlayerShip and FlightSandbox local bubble
│   ├── ships/          # ShipVisual, ShipViewer, and equipment visual attachers
│   ├── space/          # HyperspaceTunnel conduit, velocity stardust, and starscape
│   ├── station/        # StationUI docked trading hub and StationDockingController
│   ├── training/       # Combat & flight simulator
│   ├── ui/             # TitleShell main menu and settings modals
│   └── world/          # SpaceSun, SpacePlanet, SpaceAsteroid, and SpaceCargo
├── schemas/            # Draft-07 JSON schemas validating all data/*.json files
├── tests/              # 60 GUT unit and physics integration test suites
├── tools/              # Python 3.13+ offline asset pipelines (Blender bpy, audio synthesis)
└── scripts/
    └── verify.sh       # Unified verification runner (GDScript parse, schemas, GUT, visual QA)
```

---

## Prerequisites & Setup

### Required
- **[Godot Engine 4.7.2 Standard](https://godotengine.org/)**: Runs the project (`Forward+`, Jolt 3D) and executes headless parse checks and GUT tests.
- **[uv](https://docs.astral.sh/uv/)**: Automatically provisions Python `>=3.13` and installs the locked tooling dependencies declared in [`tools/pyproject.toml`](tools/pyproject.toml) and [`tools/uv.lock`](tools/uv.lock).

### Optional (Asset Rebuilds & Exports Only)
- **[Blender](https://www.blender.org/)** (`bpy`): Only required to regenerate the 34 ship `.glb` models with `tools/ship_pipeline/build_ship_glbs.py` (pre-built `.glb` assets are already committed in `assets/ships/`).
- **[FluidSynth](https://www.fluidsynth.org/)** + GeneralUser GS SoundFont (`tools/audio_pipeline/.soundfonts/orchestra.sf2`): Only required to re-render the orchestral WAV stems via `tools/audio_pipeline/generate_audio_assets.py` (pre-rendered stems are already committed in `assets/audio/`).
- **Godot 4.7.2 Export Templates**: Only required to export the `Web` or `Windows Desktop` presets in [`export_presets.cfg`](export_presets.cfg).

### macOS Setup (Homebrew)

```bash
# Install declared system & CLI prerequisites from Brewfile
brew bundle

# Sync the locked Python 3.13+ tooling environment
uv sync --directory tools
```

---

## Verification & Automated Testing

The project includes a tiered verification protocol ensuring regression prevention and adherence to engine guardrails:

```bash
# Run full automated verification (GDScript static checks, JSON schemas, GUT tests)
./scripts/verify.sh

# Run verification with Metal visual screenshot QA (macOS Forward+)
./scripts/verify.sh --visual
```

### Verification Tiers
1. **Tier 1 (GDScript Static Check)**: Static compilation check across all scripts using `godot --headless --check-only`.
2. **Tier 1b (JSON Schemas & Assets)**: Python validation of all runtime JSON files against draft-07 schemas, plus structural validation of all 34 `.glb` models.
3. **Tier 2 (GUT Unit & Physics Suite)**: Headless execution of 60 unit tests (644 assertions) covering galaxy generation, market formulas, flight basis TIDY soak tests, equipment mounting, combat thermals, and audio stem volume tweening.
4. **Tier 3 (Visual QA on Metal Forward+)**: Automated frame capture and image analysis of station interfaces, hyperspace conduits, and retro wireframe models.

---

## License & Legal Disclaimer

- **Code & Original Assets**: The source code and original assets created for this project are made available under the [MIT License](LICENSE).
- **Attributions**: Portions of algorithms, coordinate tables, and design specifications are based on the original work of David Braben, Ian Bell, Warren Burch, Mark Moxon, and Christian Pinder. See the [Attributions](#historical-lineage-code-sources--attributions) section and [`data/dependencies_and_attributions.json`](data/dependencies_and_attributions.json) for full citations.
- **Legal Disclaimer**: *Elite* is a registered trademark of Frontier Developments plc. This project is an independent educational and non-commercial fan homage and is not affiliated with, endorsed by, or sponsored by Frontier Developments plc, Acornsoft, or Superior Software.
