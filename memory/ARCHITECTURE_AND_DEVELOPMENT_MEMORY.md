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
| **Phase 2** | 34-Ship Blueprint Parser & Blender Pipeline | Complete | 21/21 GUT tests passed (354 asserts). All 34 ships extracted from 6502 assembly to `data/ships/*.json` + `ship_catalog.json` and validated by JSON schema. Solid watertight PBR `.glb` models built in headless Blender with canonical 1991 Acorn Archimedes topology (B5052480.C), shipyard color palettes (`background/canonical colour palettes.md`), authentic BBC wireframes (`GL_LINES`), and spatial empties. Upgraded all 34 ships and stations across Batches 1–4 with Option A Procedural Hard-Surface Detailing & 1024x1024 PBR texture suites (albedo, normal, roughness, emission). |
| **Phase 3** | Orthonormal Flight, Origin & Starscapes | Complete | 28/28 GUT tests passed (381 asserts). 10,000-tick TIDY soak test verified basis orthogonality error < 1e-5. Floating origin rebase verified at 2,500m with continuous universe coordinates. Multi-directional cockpit views (Front, Rear, Left, Right) verified. Modern Arcade-Sim and Classic 1984 flight modes implemented. Figure-ground starscape sky shader and velocity stardust integrated and visually verified on macOS Metal Forward+ (`flight_sandbox_qa.png`). |
| **Phase 4** | Cockpit HUD, 3D Scanner, AI & Docking | Complete | Solid opaque cockpit dashboard (#12151C), beveled canopy frame struts, 3D elliptical wireframe scanner (`SCAN`) with multi-contact altitude stalks, space compass, 8-ladder status meters, laser reticle, 360° omnidirectional starscape, 17 vector commodity icons. 1984 BBC Micro station docking alignment envelope (corridor, roll sync, lateral drift, speed gate), 4-stage autopilot state machine, and autonomous AI traffic (Viper, Transporter, Krait). Upgraded 7 ships (Krait double canopy, Fer-de-Lance centered rear engines, Cougar canopy, Transporter dual windows, Anaconda heavy twin nozzles, Viper dual triangular glowing cowls, Mamba rectangular cowl). Tapered velocity stardust particle streak shader. 33/33 GUT tests passed. |
| **Phase 5** | 4-Stem Orchestral Soundtrack & SFX | Complete | Zero hardcoded tracks or parameters in core engine code; fully externalized in `schemas/music_manifest.schema.json` and `data/music_manifest.json`. Top-level `MusicDirector` (`core/audio/music_director.gd`) with dual-bank 4-stem players (`strings`, `winds`, `brass`, `percussion`), horizontal movement transitions (`docked`, `cruise`, `approach`, `combat`, `thargoid`, `hyperspace`), threat-scaled dB volume curve tweening, and procedural retro SFX (`laser_pulse`, `missile_launch`, `shield_impact`, `hull_hit`, `docking_chime`, `alert_klaxon`, `engine_hum`). Integrated *The Blue Danube* Op. 314 waltz (Musopen CC0 public domain) on docking approach. Configured `default_bus_layout.tres` (Master, Music, SFX, Engine, UI). 33/33 GUT tests passed (503 asserts). |
| **Phase 5.1** | Modular Visual Equipment, Horizontal Slot, Station Launch & Weapons FX | Complete | Fully externalized in `schemas/equipment_visuals.schema.json` and `data/equipment_visuals.json`. Built `EquipmentVisualAttacher` (`game/ships/equipment_visual_attacher.gd`) mounting visible laser barrels, ventral pylon racks with live depleting 3D missiles, ventral cargo pods, dorsal ECM blades, and scoop cowls on player, NPC, and hangar ships. Rotated Coriolis and Dodecahedron docking slots to canonical horizontal ($24\text{m} \times 8\text{m}$) with horizontal ribs, lights, and guide pylons. Replaced jerky autopilot discrete steps with smooth SO(3) `Basis.slerp()`. Implemented inside-bay station launch sequence with interior tunnel illumination, clearance check, and flight handover. Added 3D glowing `LaserBolt` and 3D accelerating `GuidedMissile` with rocket flame. Added Witchspace Navigation Buoy and onboard Hyperdrive (`KEY_J`) jump countdown. 37/37 GUT tests passed (524 asserts). |
| **Phase 5.2** | Tactical Combat & Equipment In-Flight Loops (ECM, Energy Bomb, Laser Thermals, Scooping, Asteroid Mining) | Complete | 51/51 GUT tests passed (585 asserts). Externalized in `schemas/tactical_combat.schema.json` & `data/tactical_combat_config.json`. Active ECM pulses ('E') detonating hostile missiles in 1,500m. Screen-clearing Energy Bomb ('Tab') dealing 220 damage. Laser heating & overheat lockout on 'LT' gauge. Fuel Scoops gathering cargo canisters & minerals at <=32 m/s. Breakable asteroid fields shattering into boulders, splinters, and mineral drops. 'S' & 'E' cockpit dashboard indicator bulbs and 4-slot missile status boxes. |
| **Phase 5.3** | Solar System Scale, Celestial Bodies, Multi-Target Compass & Witchspace Ambush | Complete | 56/56 GUT tests passed (619 asserts). Externalized in `schemas/solar_system.schema.json` & `data/solar_system_config.json`. High-luminance incandescent Sun (SpaceSun) driving Cabin Temp ('CT') gauge, solar corona fuel scooping (0.5 LY/sec), and critical thermal damage. Procedural Planet Lave (SpacePlanet) driving Altitude ('ALT') gauge and atmospheric boundary. 4-way cycling Space Compass ('\' / 'U') tracking Station (STN), Planet (PLN), Sun (SUN), and Witchspace Buoy (BUY). Witchspace interdiction ambush ('K' / mis-jump chance) with eerie alien hyperspace sky, 4-stem Thargoid orchestral score, erratic spinning red compass ('WITCH'), bio-mechanical Thargoid motherships, Thargon drone swarms, and Alien Artifact wreck drops. |
| **Phase 6** | Combat Ranks, Story Missions & Witchspace | Complete | Fully externalized in `schemas/missions.schema.json` and `data/missions.json`. Built `MissionManager` (`core/missions/mission_manager.gd`) handling canonical mission progression (Mission 1: The Constrictor Hunt, 256 kills, 5,000 Cr; Mission 2: Thargoid Invasion & Classified Plans, 1,280 kills, 10,000 Cr + Naval Energy Unit). Integrated mission dispatch bulletins and active objectives into `game/station/station_ui.gd`. Combat rating progression (Harmless -> Mostly Harmless -> Poor -> Average -> Above Average -> Competent -> Dangerous -> Deadly -> Elite). 40/40 GUT tests passed (541 asserts). |
| **Phase 7** | Title Shell, Training Sim, QA & Complete Initial Build | Complete | Main Scene configured to `run/main_scene="res://game/ui/title_shell.tscn"`. Features 3D rotating golden winged emblem (`logo.glb`) against omnidirectional starscape, Start New Career, Continue Saved Game, Combat & Flight Simulator (`game/training/training_simulator.tscn`), 34-Ship Interactive Hangar, Audio/Flight Settings Modal (with live `AudioServer` bus volume sliders and Classic 1984 flight toggle), and Live Credits Modal. Full historical attributions manifest created and validated in `data/dependencies_and_attributions.json`. Visual QA verified on macOS Metal Forward+. Full automated verification passed (40/40 GUT tests, 541 asserts, 0 failures). Initial build 100% complete. |
| **Phase 7.1** | Settings Menu, Interactive Key Remapping & Easy Mode | Complete | Externalized `schemas/keybindings.schema.json` and `data/keybindings.json` with 32 input actions across 5 categories. Built `KeybindingsManager` (`core/input/keybindings_manager.gd`) with runtime remapping and persistent `user://custom_keybindings.json` overrides. Built tabbed `SettingsMenu` (`game/ui/settings_menu.gd`) accessible from Title Shell, Station UI (`[O]` / `[F1]`), and in-flight HUD (`[ESC]` / `[F1]`). Implemented Easy Mode assists: 50% incoming damage reduction on shields/hull, doubled station safe speed (70 m/s) and docking corridor speed (44 m/s), doubled collision fatal speed (50 m/s), and instant 100,000 Cr cash grant. All 93/93 GUT tests passed (887 asserts). |

---

## 4. Key Reference Data & Specifications
- Galaxy 0, System 0: `Tibedied` (seeds `0x5A4A`, `0x0248`, `0xB753`).
- Galaxy 0 Starting System: `Lave` (Rich Agricultural, Dictatorship, Tech Level 5, coordinates `20, 173`).
- Single Tribonacci Twist: `s0' = s1`, `s1' = s2`, `s2' = (s0 + s1 + s2) & 0xFFFF`. Advance system = 4 twists (`TT20`).
- Galactic Hyperdrive Jump: Rotate each of the 6 seed bytes left by 1 bit within its byte (`Ghy`). 8 jumps cycle back to Galaxy 0.

---

## 5. 34-Ship Blueprint & 3D Asset Pipeline Specifications

### 5.1 Acorn Archimedes Solid 3D Topology (B5052480.C)
Derived from the original 1991 C codebase by David Braben, Ian Bell, and Warren Burch:
- **Coriolis & Dodecahedron Stations**: Annular front docking faces triangulated via BMesh with consistent face normals, 25m recessed docking bay tunnels (`Mat_DockingBay`), and yellow/cyan perimeter landing light borders (`Mat_LandingLights`).
- **Krait**: Wingtip prongs (`{3, 5, 1}`, `{5, 3, 2}`, `{4, 6, 2}`, `{6, 4, 1}`) plus 3D tapered needle spikes (`3->5`, `4->6`), spine-split dual canopy triangles (`[7, 10, 8]` & `[7, 8, 9]`), and twin engine recesses (`[11, 13, 12]` & `[14, 15, 16]`).
- **Mamba**: Dual-layer cockpit canopy (`[5, 6, 7, 8]`), central rear engine glow (`[15, 16, 17, 18]`), bottom decorative contrast facets (`[19, 22, 23]` & `[20, 21, 24]`), and 3D extruded scoop ribs (`9->11`, `10->14`).
- **Adder**: Sealed rear hull at `Z=-110` using canonical 3-facet triangulation (`[3, 4, 9]`, `[4, 5, 8, 9]`, `[5, 6, 8]`) and forward cockpit canopy (`[14, 15, 16, 17]`).
- **Missile**: 4 double-sided planar triangular stabilizer fins (`[5, 9, 15]`, `[6, 10, 16]`, `[7, 11, 14]`, `[8, 12, 13]`) and rocket nozzle exhaust (`[5, 6, 7, 8]`).
- **Cougar**: Ridge-split canopy triangles (`[11, 12, 13]` & `[11, 14, 12]`) and rectangular rear engine exhaust (`[15, 16, 18, 17]`).
- **Moray Star Boat**: Forward nose canopies (`[0, 10, 11]` & `[1, 13, 12]`) and rear triangular engine exhaust (`[7, 8, 9]`).
- **Transporter**: Dual side windows (`[18, 19, 20]`/`[16, 17, 21]` and `[22, 23, 24]`/`[25, 26, 27]`), front viewport (`[33, 34, 35, 36]`), and longitudinal bottom strakes (`29->30`, `31->32`).
- **Laser Needles**: 3D tapered laser cannon spikes on `cobra_mk_3`, `cobra_mk_3_p`, `cobra_mk_1`, and `asp_mk_2`.
- **Gecko & Thargoid**: 3D extruded bottom radiator/shield ribs.
- **Elite Logo & Alloy Plate**: Fully extruded 3D winged plaque with raised lettering and solid metal cargo ingot.

### 5.2 Canonical Shipyard & Superpower Color Palettes
Configured in `tools/ship_pipeline/build_ship_glbs.py` referencing `background/canonical colour palettes.md`:
- **Faulcon DeLacy** (Cobra Mk I/III, Viper, Python, Anaconda, Sidewinder, Krait): Industrial weathered gunmetal, matte dark panels, vibrant orange accents, warm blue engine trails, cyan canopies.
- **Zorgon Peterson** (Fer-de-Lance, Adder, Hauler): Sleek metallic silver/platinum, high polish (roughness ~0.25), dark gloss trim, electric cyan engine glows, tinted gold canopies.
- **Core Dynamics** (Eagle, Vulture, Dropship archetype): Matte tactical grey, dark olive/drab contrast, high roughness, hazard amber engines, gold/amber canopies.
- **Gutamaya** (Imperial Courier / Clipper aesthetic): Pristine pearl white, polished chrome trim, sky blue engine luminescence, dark indigo tinted glass.
- **Lakon Spaceways** (Asp Mk II, Transporter, Shuttle): Utilitarian industrial yellow/orange with dark slate trim, bright amber engine glow, high-visibility green/cyan canopies.
- **Saud Kruger** (Moray Star Boat): Luxury aquatic deep pearl white, iridescent cyan accents, soft turquoise engine glow, emerald canopies.
- **System Authority / Police** (Viper, Coriolis, Dodecahedron): High-contrast naval white/blue with patrol yellow/red warning beacons and perimeter landing strip arrays.
- **Thargoid / Thargon**: Bio-mechanical iridescent chitin, olive green / deep bronze hues, luminous organic amber/orange drives, insectoid violet/red sensory apertures.
- **Dark Wheel / Prototype** (Cobra Mk III Prototype, Constrictor, Cougar): Stealth matte obsidian (`#0C0D10`), metallic carbon accents, blood crimson / dark violet engine emission, crimson canopies.

### 5.3 Hard-Surface Procedural Detailing & Material Pipeline (Option A)
Reference: `background/adding_detail_to_models.md` and approved plan.
- **Architectural Invariant — The Silhouette is Sacred**: Bounding envelopes, collision radii, and canonical 1984 6502/1991 Archimedes exterior silhouette vertices must never be modified. Detailing is achieved via subtractive insets (cockpit frames, recessed bays), micro-additive functional appendages (thruster bells, sensor fins, antennas, RCS quads, intake grilles), and multi-material PBR slot mapping.
- **7 Standardized Material Slots**:
  - `Slot 0: Mat_Hull`: PBR hull with manufacturer-specific metallic/roughness properties.
  - `Slot 1: Mat_DockingBay`: Matte deep non-reflective dark grey/black for station docking tunnels.
  - `Slot 2: Mat_EngineGlow`: High-emission core discs (strength 4.0–6.0) inside thruster nozzles and exhaust bays.
  - `Slot 3: Mat_Canopy`: Low-roughness (~0.08), high-specularity cockpit canopy glass.
  - `Slot 4: Mat_LandingLights`: Pulsing emission beacons (landing lights, seeker rings, navigational lights).
  - `Slot 5: Mat_Lettering`: Embossed metallic heraldry and ship registration marks.
  - `Slot 6: Mat_Detail`: Dark gunmetal (`#2B303A`, metallic 0.85, roughness 0.35) for mechanical fittings, nozzles, rails, and antennas.
- **Procedural Geometric Detailing Primitives**:
  - `add_thruster_nozzle()`: Cylindrical/conical nozzle bells with interior glowing emitter discs.
  - `add_box()`: Axis-aligned equipment housings, turret mountings, and cargo door framing.
  - `add_cylinder()`: Laser cannon barrels, defensive turrets, communications spires, and hydraulic rails.
  - `add_antenna_fin()`: Swept aerodynamic sensor blades and telemetry fins.
  - `add_spike()`: 4-sided tapered 3D laser cannon needle spikes.
  - `add_strake_rib()`: 3D extruded radiator fins, belly strakes, and heat-sink vanes.
- **Iterative Batch Rollout**:
  - **Batch 1 (Complete & Textured)**: `cobra_mk_3` / `cobra_mk_3_p`, `coriolis`, `dodo`, `viper`, `canister`, `missile`.
    - *PBR Texture Pipeline (`tools/ship_pipeline/texture_generator.py`)*: Procedural 1024x1024 texture suites (Albedo, Tangent-Space Normal Map via height-gradient Sobel convolution, Roughness, Emission) mapped via automated UV Smart Project and embedded into GLB containers.
    - *Cobra Mk III / Prototype*: Forward beveled bridge canopy with tinted glass (`Mat_Canopy`) and raised structural frame + mullion (`Mat_Detail`); underside cargo scoop bay placed squarely on the ventral hull at `Z=-3.88m` with hydraulic door tracks, intake grill louvers, and bold yellow/black hazard warning stripes; twin heavy ion thruster bell nozzles (`add_thruster_nozzle`) with glowing emitter discs and interconnecting fuel manifolds; wingtip 4-way attitude RCS blocks; under-wing dual missile launch rails.
    - *Viper*: High-output circular rear thruster nozzle taking up 60% of rear facade with 4 hydraulic thrust-vectoring flaps; sleek aerodynamic dart profile with flush combat canopy visor and high-contrast yellow police chevrons rendered via PBR texture (floating block removed); dorsal swept antenna fin; twin upper-flank military laser cannon barrels.
    - *Cargo Canister*: Safety yellow PBR finish with diagonal hazard stripes on collar bands, stenciled labeling, and center magnetic grapple docking targets; circumferential hexagonal collar clamping bands; end handling cages; top and bottom magnetic grapple latch plates.
    - *Missile*: Tactical mil-spec grey/white PBR texture with vibrant orange stabilizer fins, interstage separation rings, and "DANGER / ROCKET MOTOR" caution stencils; 4 manifold 3D triangular stabilizer fins (`add_fin_tri`); nose optical seeker dome with sensor collar; rear rocket exhaust bell nozzle with glowing plume; belly umbilical connector rail.
    - *Coriolis & Dodecahedron*: Textured modular districts with deep recessed service trenches and thousands of glowing golden (`#FFD060`) and cyan (`#60E0FF`) habitat window lights; 25m recessed tunnel with 3 internal structural ring bulkheads; runway approach landing lights along ceiling and floor; 4 entrance defense turret housings with twin barrels; 4 perimeter corner antenna spires; docking slot flanking navigation hazard pylons with warning beacons.
    - *Viewer QoL*: Integrated interactive Underside flip toggle (`F` key / `FLIP VIEW [F]` button) and `ELITE_VIEWER_ANGLE` environment variable.
    - *Verification*: Polygons all within WebGL 2 budget (79–254 polygons, 46–128 KB GLB size with embedded 1K textures). Schema validation OK, topological glTF checks OK, 21/21 GUT tests passed (354 asserts), Forward+ visual QA captures verified in `_verify/*_detail_qa.png`, `_verify/cobra_mk_3_underside_qa.png`, and `_verify/*_wireframe_qa.png`.
  - **Batch 2**: Heavy freighters & capital ships (`anaconda`, `python` / `python_p`, `boa`, `transporter`, `rock_hermit`).
  - **Batch 3**: High-speed interceptors & luxury yachts (`fer_de_lance`, `mamba`, `cougar`, `moray`, `asp_mk_2`, `constrictor`).
  - **Batch 4**: Light scouts, shuttles & alien threats (`sidewinder`, `adder`, `krait`, `gecko`, `cobra_mk_1`, `shuttle`, `worm`, `escape_pod`, `thargoid`, `thargon`, `asteroid`, `boulder`, `splinter`, `plate`, `logo`).
  - **Catalog-Wide Geometric & Detailing Corrections (22 User-Directed Refinements Completed)**:
    - *Python & Python Pirate*: Replaced oversized 4-nozzle cluster with twin nozzles (`outer_radius=1.8`) positioned strictly within rear diamond face at `Y=-28.0`; removed floating dorsal canopy bridge, ventral cargo bay grill, and wingtip blocks.
    - *Boa*: Removed disconnected bottom locking rails/guns and dorsal mast; placed single heavy industrial nozzle flush inside rear transom triangle at `(0.0, -26.75, -0.92)`.
    - *Anaconda*: Removed floating dorsal bridge, turret barbette, antenna, ventral cargo tracks, and rear cluster, restoring pristine canonical cruiser lines.
    - *Rock Hermit*: Removed floating surface telemetry spire masts and polar beacons; preserved excavated Face 0 docking cavern with navigation light guides.
    - *Viper*: Excluded rear triangular interior cycles from generic engine glow so triangles render as hull panels; circular nozzle at `Y=-5.7` exclusively owns circular engine glow; removed perimeter flaps.
    - *Sidewinder*: Removed floating dorsal canopy bridge, ventral cargo hatch, and wingtip blocks; kept twin rear drive exhausts.
    - *Mamba*: Removed floating flank radiator boxes and wingtip verniers; preserved central racing nozzle.
    - *Gecko*: Removed floating dorsal cargo collar box and forward disconnected nose barrel; preserved rear twin nozzles.
    - *Cobra Mk I*: Removed floating dorsal canopy bridge and ventral fuel scoop box; preserved rear twin nozzles.
    - *Worm*: Removed floating forward magnetic tow hitch and top roll cage bars; preserved rear propulsion bell.
    - *Fer-de-Lance*: Moved twin ion drive nozzles inward to `X=±1.4` (well inside `[-3.0, 3.0]` transom bounds).
    - *Moray Star Boat*: Removed floating circular nozzle; triangular engine on Face 4 recessed along normal with `Mat_EngineGlow` floor for authentic attached triangular exhaust.
    - *Thargoid*: Removed 4 floating outer launch aperture boxes; preserved central crystalline core nodes.
    - *Thargon*: Removed floating yellow nose sensory ball and wing leading edge spines; preserved rear bio-thruster slit.
    - *Constrictor*: Removed floating canopy bridge; preserved rear stealth drive nozzle.
    - *Cougar*: Removed floating slanted dorsal stabilizer fins and nose barrels; preserved twin rear thrusters.
    - *Escape Pod*: Mounted flashing emergency beacon mast directly on apex vertex 2 `(-1.75, -3.0, 3.5)`; mounted rear thruster flush on Face 0.
    - *Alloy Plate*: Removed all added 3D notches and stamp boxes; preserved clean gold ingot geometry.
    - *Cargo Canister*: Removed collar elements on top, front, and back sides, retaining only flat latch element on bottom face (`Z=-3.3`); replaced square end blocks with 5-sided pentagonal end caps matching the canister cross-section.
    - *Boulder & Asteroid*: Removed added 3D surface boxes; skinned with silicate rock PBR theme (`mineral_albedo`, `mineral_normal`, `mineral_roughness`).
    - *Splinter*: Removed added 3D boxes; skinned with polished gold/plate theme (`plate`).
    - *Transporter*: Removed floating roof cargo rack brackets and front heavy docking bumper; preserved rear propulsion bells.
    - *Krait*: Replaced circular exhaust nozzles with authentic 3D triangular exhaust cowls (`add_triangular_exhaust_cowl`) matching and framing the twin glowing engine triangles (`[11, 12, 13]` and `[14, 15, 16]`).
    - *Asp Mk II*: Replaced quad added thrusters with a single heavy thruster nozzle centered at `(0.0, -11.25, 0.0)`. Excluded Face 11 rear diamond interior facet `[13, 15, 14, 16]` from generic engine glow so it renders as standard hull rather than a double-triangle glow; the circular thruster nozzle exclusively owns the circular exhaust glow.
    - *Cobra Mk III & Prototype*: Replaced circular thruster nozzles with dual 3D square exhaust cowls (`add_quad_exhaust_cowl`) matching and framing the underlying square engine facets (`[12, 13, 18, 19]` and `[14, 15, 16, 17]`) on rear Face 9.
    - *Sidewinder*: Replaced twin circular thruster nozzles with a single central 3D square exhaust cowl (`add_quad_exhaust_cowl`) over the central square engine facet `[6, 7, 8, 9]` at `Y=-7.0`.
    - *Fer-de-Lance*: Underside glowing triangle on Face 9 offset outward by 5cm along downward normal `-Z` (`v[2] - 0.05`) with a `Mat_Detail` perimeter casing, completely eliminating horizontal z-fighting and preventing it from disappearing behind the hull.
    - *Constrictor*: Two underside red glowing triangles on Face 9 offset outward by 5cm along downward normal `-Z` (`v[2] - 0.05`) with `Mat_Detail` casing, preventing occlusion and z-buffer flicker when viewed from angles.
    - *Orbital Shuttle*: Removed the floating underside boarding ramp frame box at `Z=-4.95`, eliminating the floating grey rectangle.
    - *Boulder, Asteroid & Rock Hermit*: Completely replaced artificial geometric ellipses and straight line drawings with multi-octave fractal Brownian motion (fBm), domain-warped shear, ridged multifractal crags and fissures, fine crystalline regolith grain, and organic normal/roughness maps in `texture_generator.py`, giving all celestial silicate rocks authentic, natural geologic appearances.
  - **Verification**: All 34 GLBs re-exported via headless Blender, passed `validate_ships.py` schema and topological checks, passed Godot 4.7.2 reimport, 28/28 GUT tests passed (381 assertions), and visual QA captures verified across all updated assets in `_verify/*_fix.png`, `_verify/*_square_exhaust.png`, and `_verify/*_rock_texture.png`.

### 5.4 Phase 4: Cockpit HUD, 3D Scanner, 360° Omnidirectional Starscape & Market Icons
- **Market Commodity Icons**:
  - 17 thematic SVG vector icons generated in `assets/icons/commodities/` for all canonical commodities (`food`, `textiles`, `radioactives`, `slaves`, `liquor_wines`, `luxuries`, `narcotics`, `computers`, `machinery`, `alloys`, `firearms`, `furs`, `minerals`, `gold`, `platinum`, `gem_stones`, `alien_items`).
  - Schema validated with `"icon"` path in `schemas/commodities.schema.json` and assigned in `data/commodities.json`.
  - Displayed cleanly alongside commodity names in `game/station/station_ui.gd` market table.
- **360° Omnidirectional 3D Celestial Starscape**:
  - Upgraded `game/shaders/starscape.gdshader` to feature:
    - Distant majestic spiral galaxy (Andromeda archetype with warm core bulge, two-arm logarithmic spiral, and dark dust lane) anchored at fixed coordinates `vec3(0.57, 0.38, -0.73)`.
    - Multi-layer gaseous emission nebulae with dual-tinting (cool slate/cyan and violet/magenta) and interstellar dust absorption lanes.
    - Galactic plane diffuse belt running across the celestial sphere.
    - 3-tier background starfields with prominent landmark navigation stars featuring subtle 4-point diffraction spikes.
    - Full 360° omnidirectional seamless return in pitch, roll, and yaw.
    - Softened and dimmed starscape luminance: peak brightness $\le 0.40$ (down from 0.62), nebula intensity $0.08$ (down from 0.15), and near-black deep space void `#020306` (`vec3(0.008, 0.012, 0.022)`).
- **Opaque Cockpit Dashboard & Canopy Frame**:
  - Implemented `game/cockpit/cockpit_hud.tscn` and `cockpit_hud.gd`:
    - 100% solid, opaque dashboard console (`#12151C`) occupying the lower 38% of the screen, completely occluding stars and space below the canopy window sill.
    - Beveled structural canopy framing struts on left, right, and top.
    - Central laser targeting crosshair reticle in the viewport.
    - Multi-directional view labels (`FORWARD`, `REAR`, `LEFT`, `RIGHT`) synchronized with camera view switching.
    - Tuned camera vertical FOV to `58.0°` (giving ~89° horizontal on 16:9 displays), eliminating the wide-angle fisheye lens distortion and edge stretching when yawing/pitching.
    - Hidden player exterior hull (`ship_visual.visible = false`) in first-person cockpit flight to eliminate backface clipping.
- **3D Elliptical Scanner (`SCAN`) & Dashboard Flight Instruments**:
  - Canonical 1984 3D wireframe scanner ellipse with center cross, own-ship indicator, and real-time contact projection with vertical altitude stalks.
  - Dual-hemisphere Target Space Compass (solid pip when target is ahead, hollow ring when behind).
  - 8 segmented status meters: Forward Shield (`FS`), Aft Shield (`AS`), Fuel (`FU`), Cabin Temp (`CT`), Laser Temp (`LT`), Altitude (`ALT`), Speed (`SP`), and Energy Banks (`E1`..`E3`).
  - In `flight_sandbox.tscn`, rotating Coriolis Station placed in deep space providing a live target for the 3D scanner, compass, and canopy visuals.
- **Ship-Specific Cockpit HUD Variations**:
  - Fully externalized configuration system: `schemas/cockpit_configurations.schema.json` and `data/cockpit_configurations.json` mapped to all 34 ships across 7 cockpit archetypes:
    1. `faulcon_delacy_classic` (Cobra Mk III, Python, Anaconda, Cobra Mk I, Cobra Prototype): Classic trapezoid canopy, 62% dashboard split, industrial charcoal/cyan theme, standard crosshair.
    2. `system_authority_interceptor` (Viper): Armored slit canopy with vertical blast spine, heavy A-pillars, 65% tactical split, gold/amber alert palette, tactical chevron reticle.
    3. `scout_panoramic` (Sidewinder, Adder, Gecko): Panoramic bubble canopy with slender curved pillars, lowered 58% split for wide scouting visibility, cyan/mint palette, circle-dot reticle.
    4. `zorgon_peterson_luxury` (Fer-de-Lance, Mamba): Hexagonal sleek 45° chamfered bezels, luxury obsidian `#0D1016` & ice-blue yacht interior, diamond targeting reticle.
    5. `lakon_industrial_greenhouse` (Transporter, Asp Mk II, Shuttle): Multi-pane industrial greenhouse frame with vertical center mullion and horizontal transom beam, amber-green palette, bracket reticle.
    6. `gutamaya_imperial` (Cougar): Curved imperial arched frame, silver/azure palette, concentric circle reticle.
    7. `raider_letterbox` (Krait, Worm): Ultra-low profile letterbox combat visor, 68% high armor split, blood crimson alert palette, high-contrast chevron.
  - Dynamic procedural rendering in `CockpitHUD` updates geometry, bezels, instruments, and reticle style dynamically when switching ships.
- **Velocity Stardust Subtlety Rework**:
  - Replaced chunky 3D rectangular box mesh (`0.08 x 0.08 x 0.60`) with an ultra-fine tapered cross-quad needle mesh (6mm width, `z = +0.02` at head to `z = -0.70` at tail).
  - Dedicated unshaded shader `game/shaders/stardust_streak.gdshader`:
    - Soft lateral alpha feathering across width (`smoothstep(taper, 0.0, lateral_dist)`), completely eliminating harsh polygon rectangular edges.
    - Subtle pinpoint leading dust speck at the head (`UV.y > 0.80`) moving in the direction of motion.
    - Smooth longitudinal trailing decay along the tail (`pow(UV.y, 1.6)`).
    - Cockpit camera proximity fade ($<2.5$m) to guarantee no particle appears as an oversized artifact near the camera eye.
    - Strictly compliant with figure-ground luminance invariants (desaturated cool grey `#B8C7E0`, unshaded, alpha $\le 0.35$, never bloom).
- **Verification**: 28/28 GUT tests passed (381 assertions), Forward+ visual QA captures verified in `_verify/phase4_market_icons.png`, `_verify/phase4_cockpit_forward.png`, `_verify/phase4_starscape_galaxy.png`, `_verify/phase4_stardust_subtle.png`, and ship cockpits `_verify/cockpit_*.png`.

### 5.5 Phase 5.1: Modular Visual Equipment, Horizontal Slot, Station Launch & Combat FX
- **Modular Visual Equipment System**:
  - Fully externalized configuration in `schemas/equipment_visuals.schema.json` and `data/equipment_visuals.json`.
  - Implemented `EquipmentVisualAttacher` (`game/ships/equipment_visual_attacher.gd`) mounting visible attachments on any ship model:
    - Visible forward/aft/side laser cannon barrels with emitter rings.
    - Ventral pylon racks mounting 3D missiles with live launch depletion updating exterior visuals.
    - Heavy ventral cargo pod attachment for expanded holds.
    - Dorsal ECM countermeasure blade antenna.
    - Ventral fuel scoop cowls with magnetic intake louvers.
  - Attached dynamically to player ship in space, AI traffic ships, and the 3D ship viewer/hangar.
- **Station Docking Alignment & Launch Sequence**:
  - Rotated Coriolis and Dodecahedron station docking slots to canonical 1984 horizontal ($24\text{m} \times 8\text{m}$) with horizontal structural ribs, runway lights, and hazard markers.
  - Replaced stepped autopilot rotations with smooth SO(3) spherical linear interpolation (`Basis.slerp()`), matching station roll rate and gliding smoothly through the docking portal.
  - Built an interior station launch sequence starting inside the illuminated station dock and launching outward through the bay doors before flight control handover.
- **Weapons FX & Hyperspace Witchspace Buoy**:
  - Implemented 3D glowing `LaserBolt` with unshaded core, HDR bloom aura, velocity alignment, and hit particles.
  - Implemented 3D self-propelled `GuidedMissile` with homing trajectory, rocket plume, and proximity detonation.
  - Added Witchspace Navigation Buoy in orbital proximity to provide a visual anchor for jump alignment.
  - Integrated onboard Hyperdrive (`KEY_J`) with audio spin-up klaxon, HUD countdown, and hyperspace jump transition.

### 5.6 Phase 6: Combat Ranks, Story Missions & Progression
- **Canonical Missions Engine**:
  - Externalized missions in `schemas/missions.schema.json` and `data/missions.json`:
    - *Mission 1 (The Constrictor Hunt)*: Triggered at 256 kills (Dangerous rating). High-speed prototype stolen from Naval Shipyards at Reesdice. Reward: 5,000 Cr.
    - *Mission 2 (Thargoid Invasion & Classified Plans)*: Triggered at 1,280 kills (Deadly rating). Deliver classified battle plans to Naval Command at Birera. Reward: 10,000 Cr + Naval Energy Unit upgrade.
  - Authored `MissionManager` (`core/missions/mission_manager.gd`) handling eligibility checks, mission state tracking, target verification, and completion rewards.
  - Integrated dispatch notices into `game/station/station_ui.gd` commander status tab.

### 5.7 Phase 7: Title Shell, Training Simulator, Dependencies & Initial Build Completeness
- **Title Shell & Main Navigation**:
  - Configured `project.godot` to launch directly into `game/ui/title_shell.tscn`.
  - Features 3D rotating golden winged emblem (`logo.glb`) framed on the right side over the 360° omnidirectional starscape.
  - Navigation menu:
    - `[1] START NEW CAREER (JAMESON / LAVE)` -> Station UI docked at Lave.
    - `[2] CONTINUE CAREER (LOAD SAVE)` -> Load from saved commander state slots.
    - `[3] COMBAT & FLIGHT SIMULATOR` -> Dedicated live training range with drone combat.
    - `[4] 34-SHIP HANGAR ARCHIVE` -> Interactive 34-ship PBR/Wireframe viewer with live equipment preview.
    - `[5] SETTINGS & AUDIO` -> Live volume sliders (`Master`, `Music`, `SFX`) and Classic 1984 flight toggle.
    - `[6] CREDITS & ATTRIBUTIONS` -> Live scrolling credits loaded dynamically from `dependencies_and_attributions.json`.
    - `[7] QUIT SIMULATOR` -> Clean desktop application exit.
- **Combat & Flight Training Simulator (`game/training/training_simulator.tscn`)**:
  - Instant zero-risk flight environment for testing combat mechanics, mouse aim, pulse laser firing (`LMB` / `F` / `A`), missile locking (`T`), and HUD telemetry.
  - Features an autonomous target drone executing evasion maneuvers in deep space with complete HUD instrumentation and return to title shell (`ESC`).
- **Dependencies & Attributions Deliverable**:
  - Created and schema-validated `data/dependencies_and_attributions.json` (and root `dependencies_and_attributions.json`) documenting historical mathematical and algorithmic roots (David Braben, Ian Bell, Mark Moxon), Godot Engine 4.7.2, Jolt 3D physics, GUT testing framework, Musopen CC0 Blue Danube waltz, 34 PBR ship models, procedural shaders, and Python offline tooling.
- **Verification & Compliance**:
  - 100% compliant with zero hardcoded business data rule (all configurations, missions, cockpit layouts, equipment visuals externalized in JSON).
  - 42/42 GUT tests passed (548 assertions, 0 failures, 0 errors).
  - Static parse checks passed for all GDScripts.
  - Visual QA screenshots verified on macOS Metal Forward+. Initial build is complete, verified, and ready for play.

### 5.8 Phase 7.1: Combat, Security Systems & Audio Suite Refinement
- **Laser Crosshair Convergence**:
  - Cockpit crosshair reticle screen coordinates synchronized across display modes (`get_crosshair_screen_pos()`).
  - Twin wing laser hardpoints dynamically project 3D ray from the cockpit camera through the crosshair reticle to an 800m convergence point (`aim_target = camera.global_position + camera.project_ray_normal(xhair_pos) * 800.0`), aligning fired laser bolts with screen crosshairs.
  - Added damage dealing on `LaserBolt` with proximity detection against `targetable_ships`.
- **Missile Target Lock & Agile Homing**:
  - Added `find_missile_target()` scoring targets in the player's frontal cone and passing the locked target to `GuidedMissile.setup()`.
  - Upgraded missile homing turn rate (`5.0 * delta`) and proximity detonation radius (12.0m) delivering 120 damage to targets.
  - Connected `take_damage()` across `AIShip` and `PlayerShip` with shield depletion, hull health, and explosion triggers.
- **Space Station Safe Zone & Police Scramble**:
  - Externalized safe zone radius (5,000m) and `weapons_discharge_penalty` (15 legal points) in `data/gameplay_rules.json`.
  - `TrafficManager` monitors safe zone weapons discharge: triggers `alert_klaxon`, switches `MusicDirector` to `combat`, flags the player as an Offender, flashes HUD emergency warning banner, and scrambles patrol Vipers.
  - If fewer than 2 police ships are in proximity, an additional Police Interceptor Viper is launched outward directly from the Coriolis docking face.
- **Radar Contacts Readout & Color Legend**:
  - Built real-time HUD contact identification panel displaying the 3 closest contacts with matched color pips, known/unknown contact classification (<1,500m), distances in km, and a four-class color legend (Station cyan, Police green, Trader yellow, Hunter orange).
- **Automated Station Bay Launch**:
  - Smooth 22 m/s automated clearance glide out of the illuminated station bay before handoff to manual flight controls.
- **Symphonic Audio Suite**:
  - Replaced repetitive arpeggios with 16-bar symphonic adagio movements (French horns, strings, flutes, timpani) across 4 synchronized stems.

### 5.9 Phase 7.2: Symphonic Audio Overhaul, SFX Fixes & Dogfighting AI
- **Infinite SFX Looping Elimination**:
  - Fixed `MusicDirector._load_stream()` mutating `AudioStreamWAV.loop_mode = LOOP_FORWARD` unconditionally on all streams.
  - Implemented differentiated caching key and strictly set `loop_mode = LOOP_DISABLED` for all SFX (lasers, klaxons, missiles, hits, chimes) and `LOOP_FORWARD` exclusively for musical movement stems and engine hum.
- **AI Combat Interception & Dogfight Peel-Away Maneuvers**:
  - Replaced linear pursuit with an authentic Elite dogfighting state machine in `AIShip`.
  - When closing within 85m of the player, AI ships initiate an orthogonal break-off peel-away maneuver at high speed (75 m/s) until separation reaches >260m, preventing hovering on top of the player's cockpit or point-blank laser spamming.
- **Full 64-Bar "The Blue Danube" Docking Suite**:
  - Expanded Strauss's *An der schönen blauen Donau*, Op. 314 from 16 bars to a complete 64-bar authentic waltz suite (83.5 seconds, 138 BPM, 3/4 time) featuring Theme 1A, Theme 1A variation, Theme 1B cascading arches, and Waltz No. 2 with harp sweeps and French Horn chorales.
- **Continuous 64-Bar Deep Space Cruise Movement**:
  - Expanded `cruise` movement from 16 bars to a sprawling 64-bar symphonic suite (4 minutes 16 seconds, 60 BPM, 4/4 time) across 4 celestial movements (Deep Drift, The Outer Rim, Galactic Horizon, Frontier Core Transit).
  - Completely eliminated the repetitive 2-bar timpani pulse. In `data/music_manifest.json`, cruise percussion default volume is set to `-60 dB` during peaceful flight (threat = 0), only rising when danger approaches.
- **Enhanced Radar Contacts Readout & High-Contrast Legend**:
  - Raised HUD contact panel contrast with high-visibility text (`#E0E6ED` for identified contacts, `#828B99` for `>1.5km UNKNOWN`).
  - Added a 3-row comprehensive color key: Cyan (Station), Green (Police), Yellow (Trader), Orange (Hunter), Red (Hostile), and outline for Unknown.
### 5.12 Phase 5.2: Tactical Combat & Equipment In-Flight Loops (ECM, Energy Bomb, Laser Thermals, Fuel Scooping & Asteroid Mining)
- **Zero Hardcoding Invariant & Schema Validation**:
  - Created `schemas/tactical_combat.schema.json` and externalized `data/tactical_combat_config.json` with parameters for ECM, Energy Bomb, laser thermals, fuel scooping, asteroid mining drops, and role-based wreck cargo drop tables.
  - Added loader `GameData.get_tactical_combat_config()`.
- **Active ECM System (`E` Key / `ecm_cycle` Action)**:
  - Toggled with `E` key when `ecm_system` is installed.
  - Drains energy from HUD energy banks (0.08/sec) while active. Emits ECM pulses every 0.45s that detonate all airborne hostile guided missiles within 1,500m.
  - Flashes `E` indicator bulb in bright cyan/amber and plays retro alarm SFX.
- **Energy Bomb Shockwave (`TAB` Key)**:
  - Consumes single-use energy bomb (`energy_bomb` in equipment inventory).
  - Emits full-screen white/cyan expansion shockwave, camera shake, and devastating blast (220 damage) destroying all hostile fighters and missiles within 2,500m.
- **Dynamic Laser Heating (`LT` Meter) & Thermal Overheat**:
  - Each laser shot generates +0.12 thermal load on `LT` meter.
  - Laser cools down continuously at 0.26/sec.
  - Reaching 1.0 (100%) triggers thermal overheat lockout until laser cools below 0.60.
- **Multi-Directional Laser Hardpoints**:
  - Checks installed weapon per view direction (`front_laser`, `rear_laser`, `left_laser`, `right_laser`).
  - Blocks firing and warns if no laser is mounted on the active cockpit view.
  - Automatically calculates view-aligned convergence trajectory and hardpoint spawns for Front, Rear, Left, and Right views.
- **Floating Cargo Wreck Drops & Fuel Scooping**:
  - Destroyed ships drop authentic 3D tumbling cargo canisters (`canister.glb`) or alloy plates (`plate.glb`) with drift velocity.
  - `Fuel Scoops` mechanic in `PlayerShip`:
    - Approaching within 14m at safe scooping speed ($\le 32\text{ m/s}$) scoops the canister directly into cargo hold inventory (`ustate.cargo_inventory`).
    - Approaching at excessive speed ($> 32\text{ m/s}$) smashes and vaporizes the cargo, dealing damage to shields.
    - Impact without fuel scoops bounces off shields.
- **Breakable Asteroid Fields & Asteroid Mining**:
  - Spawned cluster of 6 asteroids and boulders (`SpaceAsteroid`) in space.
  - Large asteroids shatter into 3 boulders under laser fire; boulders shatter into 3 splinters; splinters shatter and yield scoopable Mineral or Alloy cargo!
- **Cockpit HUD Bulbs & Missile Status Meter**:
  - `S` Bulb (Safe Zone): illuminated green when within 5,000m safe zone, dim grey when outside.
  - `E` Bulb (Hostile / ECM): illuminated red when threats are near; pulsing cyan/amber during active ECM.
  - 4-Slot Missile Status Box: 4 dashboard slots displaying Armed/Ready (Green), Target Locked (Red), or Depleted/Empty (Dark).
- **Automated Verification**:
  - 51/51 GUT tests passed (585 assertions, 0 failures across 8 test suites), including dedicated `test_tactical_combat.gd`.
  - Static analysis clean across all 8 modules.
  - Visual QA verified on macOS Metal Forward+ (`flight_tactical_combat.png`).

### 5.13 Phase 5.3: Solar System Scale, Celestial Bodies, Multi-Target Compass & Witchspace Ambush
- **Zero Hardcoding Invariant & Schema Validation**:
  - Created `schemas/solar_system.schema.json` and externalized `data/solar_system_config.json` defining properties for the Sun (radius 1600m, heat start 6500m, critical 2200m, scooping band, overheat damage 28/s), Planet Lave (radius 3200m, atmosphere 450m, ocean/land/atmosphere palette), Witchspace parameters (misjump chance 0.05, 2 motherships, 3 drones/mothership, Alien Artifact commodity luxuries), and 4-way compass target registry.
  - Added loader `GameData.get_solar_system_config()`.
- **High-Luminance Incandescent Sun (`SpaceSun`) & Solar Fuel Scooping**:
  - Emissive sphere with unshaded core (`Color(1.0, 0.95, 0.75)`, emission 10.0) and translucent outer corona glow (`Color(1.0, 0.65, 0.15, 0.28)`).
  - Continuous heat gradient calculation driving `CockpitHUD.cabin_temp` (`CT` gauge) from ambient 0.15 up to 1.0 critical limit.
  - Skimming the solar corona between 0.45 and 0.92 heat replenishes hyperdrive fuel at 0.50 LY/sec with chime sound effects and HUD feedback when `fuel_scoops` are fitted.
  - Approaching beyond critical thermal distance (>0.92 heat) triggers emergency alarm and inflicts thermal damage to shields and hull.
- **Procedural Planet Lave (`SpacePlanet`) & Atmospheric Low Orbit**:
  - Large spherical planetary body with oceanic albedo and translucent Rayleigh-scattering atmospheric rim (`#40A8FF`).
  - Automatically calculates altitude above planetary crust, driving `CockpitHUD.altitude_m` (`ALT` gauge) when descending within 1,200m of the planetary surface.
  - Planetary crust impact warning banner and high-speed collision damage.
- **4-Target Cycling Space Compass**:
  - Keybinds `\` and `U` (or `cycle_compass` action) cycle through 4 navigational targets:
    1. `STN`: Coriolis Station (cyan target dot)
    2. `PLN`: Planet Lave (planetary center)
    3. `SUN`: System Sun (solar corona navigation)
    4. `BUY`: Witchspace Navigation Buoy (hyperspace beacon)
  - Below the compass well, the active 3-letter target code is rendered in high-contrast text (`STN`, `PLN`, `SUN`, `BUY`).
  - Compass needle displays solid circle when target is ahead (`rel_dir.z < 0`), or hollow ring when behind (`rel_dir.z >= 0`).
- **Witchspace Interdiction & Thargoid Ambush**:
  - Triggered naturally by hyperspace mis-jump (`KEY_J` with 5% chance or `ELITE_FORCE_WITCHSPACE=1`) or directly via `KEY_K`.
  - Hyperspace skybox transforms into a deep violet/indigo void (`#0F0318`, `#280634` nebula glow) with purple ambient illumination.
  - Soundtrack immediately switches to the ominous, percussive 4-stem Thargoid movement (`MusicDirector.switch_state("thargoid")`).
  - Space Compass enters erratic Witchspace mode: displays `WITCH` in flashing red with the compass needle spinning wildly around the circumference (`Time.get_ticks_msec() * 0.008`).
  - Spawns 2 bio-mechanical faceted Thargoid Motherships and 6 octagonal Thargon support drones with insectoid green/red sensory apertures and relentless combat AI targeting the player.
  - Destroyed Thargoid motherships drop valuable Alien Artifacts (`SpaceCargo` with `luxuries`) and alloy plating.
  - Defeating the entire Thargoid ambush swarm collapses Witchspace, restores the natural starscape sky, and clears hyperdrive navigation.
- **Automated Verification**:
  - 56/56 GUT tests passed (619 assertions, 0 failures across 9 test suites), including dedicated `test_solar_system_witchspace.gd`.
  - Full Tier 1 GDScript static parse check passed cleanly across all 35 modules.
  - Full Tier 1b JSON schema and ship asset validation passed 100%.
  - Visual QA verified on macOS Metal Forward+ (`_verify/flight_celestial_compass.png` and `_verify/flight_witchspace_ambush.png`).

---

## 5. Current State & Future Development Roadmap

### 5.1 Current Project State (Baseline Complete)
- **100% Operational Baseline**:
  - **Simulation Core**: Deterministic 6502 Tribonacci PRNG generating 8 galaxies (2,048 systems) with canonical names and coordinates; 8-bit TT151/GVL economy across 17 commodities; save game persistence.
  - **Assets & Rendering**: All 34 canonical ships, space stations, asteroids, and cargo items reconstructed as watertight PBR `.glb` models with 1024×1024 procedural textures and embedded BBC Micro `GL_LINES` wireframe submeshes.
  - **Flight & Combat**: Orthonormal basis flight with floating origin rebasing at 2,500m; multi-view laser mounts; missile lock/launch; ECM defense; energy bombs; asteroid mining; solar corona scooping; atmospheric low-orbit altitude calculation; Witchspace Thargoid ambushes.
  - **HUD & Scanner**: Vector canopy HUD with 3D elliptical scanner (`SCAN`), altitude stalks, 4-way compass (`STN`, `PLN`, `SUN`, `BUY`), safe zone and hostile indicator bulbs (`S` / `E`), radar contacts telemetry box.
  - **Adaptive Audio**: 4-stem orchestral soundtrack (`strings`, `winds`, `brass`, `percussion`) across 6 activity movements, 16-bar symphonic hyperspace suite, Strauss *Blue Danube* waltz for docking, and procedural retro SFX.
  - **3D Hyperspace Conduit**: 5-second warp spool countdown, FOV dilation from 58° to 82°, 16 rotating conduit rings, 32× boosted cyan velocity stardust streaks, and sub-bass emergence boom.
  - **Retro Wireframe Mode**: `V` / `O` keypress toggle switching all space objects between modern faceted PBR and 1984 vector lines, hiding modern attachments and engine plumes in wireframe mode.
  - **Quality & Verification**: 60/60 GUT tests passing (644 assertions), clean GDScript static compilation, 100% JSON schema validation, and verified visual QA on macOS Metal Forward+.

### 5.2 Consolidated Architectural Decisions
1. **Zero Hardcoded Domain Logic**: Strict separation between core generic GDScript primitives and domain data (`data/*.json` validated by `schemas/*.schema.json`).
2. **Flight Model Ergonomics**: Modernized Arcade-Sim default with mouse aim, auto-damping, and yaw authority, paired with an authentic Classic 1984 mode toggle.
3. **Safe Zone Law Enforcement**: 5,000m perimeter around space stations with 35 m/s speed limit, 5.0s grace period, and HUD warning banners before System Authority police scramble; compliance (slowing down) clears warnings without violence.
4. **Docking Envelope**: Horizontal slot orientation ($24\text{m} \times 8\text{m}$) with SO(3) `Basis.slerp()` autopilot alignment and roll synchronization.
5. **Figure-Ground Visual Hierarchy**: Deep space void and nebulae keep low luminance and zero bloom, reserving emission and bloom exclusively for combat VFX, lasers, and scanner contacts.
6. **Web Export Safeguards**: `audio/general/default_playback_type.web = 0` (Stream mode) and user-gesture HTML start gate to satisfy browser autoplay policies prior to `AudioContext` startup.
7. **CI/CD & GitHub Pages Deployment**: Automated headless export pipeline via `.github/workflows/deploy.yml` compiling the single-threaded WebGL 2 Web build (`build/web/index.html`) using Godot 4.7.2 and deploying to GitHub Pages via `actions/deploy-pages@v4`.

### 5.3 Future Expansion Roadmap

```mermaid
graph TD
    Baseline["Completed Baseline<br/>(34 PBR Ships, Economy, Audio, Combat, Title Shell)"] --> P1["Phase 1: Advanced Flight & Multi-Tier Travel<br/>(FA-Off Drift, Cruise Engines, Trade Lanes, Supercruise)"]
    P1 --> P2["Phase 2: Modular Outfitting & Extraction<br/>(SYS/ENG/WEP Power Pips, Sub-Targeting, Core Mining, FSS)"]
    P2 --> P3["Phase 3: Living Factions & 3D Bar Hub<br/>(3D Station Bar Social Hub, Minor Factions, BGS Economy)"]
    P3 --> P4["Phase 4: Endgame Engineering & Modding<br/>(5-Grade Engineering, Tech Brokers, .pck Mod Loader)"]
```

#### Phase 1: Advanced Flight Dynamics & Multi-Tier In-System Travel
- **Flight Assist Off (FA-Off) / Engine Kill**: Cutting active damping preserves linear momentum, enabling 180° flip-and-burn retro-firing while sliding along original vector.
- **Multi-Tier Travel Stack**:
  - *Sub-Light Combat*: 0–150 m/s with full weapon, shield, and lateral thruster access.
  - *Cruise Engines*: Spools over 3s to surge at ~400 m/s for interplanetary transitions; disrupted by hostile fire or missile locks.
  - *Trade Lane Rings*: Procedural ring-pair highways (5–7 km spacing) linking planets and stations at ~2,500 m/s in Core systems.
  - *Supercruise & Jump Holes*: High-speed astronomical travel in frontier systems; unstable Jump Holes hidden in nebulae and asteroid fields for illicit shortcuts.
- **Deep-Space Fuel Scooping**: Plasma skimming near main-sequence star exclusion zones with heat gauge scaling and neutron star jet-cone supercharging.

#### Phase 2: Modular Outfitting, Tactical Combat & Deep Core Extraction
- **Power Distributor (SYS / ENG / WEP)**: Dynamic 6-pip routing (default 2:2:2):
  - *SYS*: Up to 60% damage resistance for active shields and defensive utility recharge (Chaff, ECM).
  - *ENG*: Powers thruster boost capacitor and increases angular turn rates.
  - *WEP*: Weapon cooling, firing capacitor, and sustained beam laser duration.
- **Modular Internal Compartments**: Core Internals (Power Plant, Thrusters, FSD, Life Support, Sensors) and Optional Internals (Bi-Weave/Prismatic Shields, Cargo Racks, Hull Reinforcements, Refineries).
- **Deep Core Asteroid Extraction**: Pulse Wave Analyser highlighting fissure rocks; Seismic Charge Launcher splitting asteroids into high-yield mineral chunks; Collector Limpets.
- **Full Spectrum System Scanner (FSS)**: Deep-space radio frequency scanning to discover astronomical anomalies, pirate outposts, and salvage wrecks.

#### Phase 3: Dynamic Factions, Living Economy & 3D Station Bar Social Hub
- **3D Station Bar Social Hub**: Replaces 2D docked menu with a walk-in 3D bar: diegetic bartenders, local patrons, mission bulletin terminals, and holographic GalNet news displays.
- **Background Simulation (BGS)**: Procedural minor factions with dynamic economic states (Boom, Bust, Civil War, Famine, Outbreak, Lockdown) affecting commodity values and security levels.
- **Reputation & Empathy Matrix**: Faction standing determines bounty hunting licenses, naval rank progression, and security response times.

#### Phase 4: Horizontal Endgame Progression, Engineering & Modding
- **5-Grade Modular Engineering**: Experimental weapon and engine modifications with specialized material requirements gathered from mining, combat salvage, and planetary scans.
- **Tech Broker Unlocks**: Rare hybrid Alien/Guardian experimental modules (Corrosion Resistant Racks, Remote Release Flak, FSD Boosters).
- **Community Modding**: Hot-reloadable Godot `.pck` expansion loader allowing community-authored ship blueprints, custom star systems, and new missions without recompilation.


- **Hyperspace Symphonic Suite & Cruise State Handover**:
  - Replaced legacy 4-bar (10s) hyperspace music with a full 16-bar (40.0s at 96 BPM) symphonic suite across all 4 stems (`strings`, `winds`, `brass`, `percussion`).
  - Synthesized dedicated sound effects: `hyperspace_charge.wav` (3.5s ascending resonant sweep) and `hyperspace_exit.wav` (2.0s deep sub-bass emergence boom).
  - Resolved post-jump loop bug in `flight_sandbox.gd`: upon hyperspace arrival at the target star system, the `MusicDirector` immediately transitions back to the `cruise` soundtrack (`md.switch_state("cruise", false)`).
- **3D Relativistic Hyperspace Conduit (`HyperspaceTunnel`)**:
  - Externalized in `schemas/solar_system.schema.json` and `data/solar_system_config.json` with dynamic timing (`countdown_duration_sec: 5.0`, `transit_duration_sec: 4.5`, `warp_fov: 82.0`, `warp_stardust_multiplier: 35.0`).
  - Implemented 3-phase jump sequence (`HyperspaceState.IDLE -> CHARGING -> TRANSIT`):
    - *Charging Phase*: Resonant hyperdrive spool-up audio, HUD countdown, subtle pre-jump jitter.
    - *Transit Phase*: Bright cyan warp flash (`trigger_warp_flash()`), camera FOV dilation from $58^\circ$ to $82^\circ$, 16 concentric glowing energy rings (`TorusMesh` oriented along $-Z$) rotating at progressive angular speeds with longitudinal filament conduit, velocity stardust boosted $32\times$ into vivid electric cyan streaks (`#59D9FF`).
    - *Arrival Phase*: Camera FOV restores smoothly, sub-bass emergence boom plays, bright deceleration white flash, destination system coordinates and remaining fuel displayed on HUD banner.
- **Retro Wireframe Mode Toggle (`V` / `O` Keypress)**:
  - Added global `EventBus.wireframe_mode_toggled(enabled: bool)`.
  - Added `toggle_wireframe` action in `project.godot` mapped to `V` (`KEY_V`, 86) and `O` (`KEY_O`, 79).
  - Integrated into `ShipVisual`:
    - On `_ready()` and upon receiving `EventBus.wireframe_mode_toggled`, toggles between modern faceted PBR hulls and canonical 1984 BBC Micro line meshes (`GL_LINES`).
    - Automatically hides modern equipment attachments (`_EquipmentAttachments` laser barrels, missile racks, cargo pods) and filled engine glow plumes in wireframe mode for 100% authentic 1984 vector aesthetics.
    - Synchronized across all 34 canonical ships, Coriolis and Dodecahedron space stations, asteroids, boulders, splinters, and cargo canisters.
  - Interactive keybinds (`V` or `O`) supported in:
    - In-Flight Cockpit (`flight_sandbox.gd`) with immediate HUD banner confirmation ("RENDER MODE: RETRO 1984 WIREFRAME" / "RENDER MODE: MODERN FACETED PBR") and UI chime.
    - Main Menu / Title Screen (`title_shell.gd`), syncing with Settings Modal checkbox and rotating golden emblem.
    - 34-Ship Interactive Hangar (`ship_viewer.gd`), syncing with UI mode button.
- **Automated Verification**:
  - 60/60 GUT tests passed (644 assertions, 0 failures across 9 test suites).
  - Full Tier 1 GDScript static parse check passed cleanly across all 37 modules.
  - Full Tier 1b JSON schema and all 34 GLB asset topological checks passed 100%.
  - Metal Forward+ visual QA verified on Apple Silicon (`_verify/flight_hyperspace_tunnel.png`, `_verify/flight_wireframe_retro.png`, `_verify/ship_viewer_retro_wireframe.png`).

### 5.14 Settings Menu, Interactive Key Remapping & Easy Mode (Phase 7.1)
- **Externalized Keybindings**: `schemas/keybindings.schema.json` and `data/keybindings.json` define 32 actions across 5 categories.
- **KeybindingsManager**: Persistent custom key remappings in `user://custom_keybindings.json`, real-time runtime remapping.
- **Settings Menu**: Tabbed modal UI (`game/ui/settings_menu.gd`) accessible from Title Shell, Station UI (`[O]` / `[F1]`), and Flight Cockpit (`[ESC]` / `[F1]`).
- **Easy Mode**:
  - 50% damage reduction on shields and hull when attacked.
  - Doubled station collision safe speed (70 m/s) and docking corridor speed (44 m/s).
  - Instant 100,000 Cr cash grant option.

### 5.16 Web Audio Skipping Elimination via Render Load Shedding & Single-Stream Decoding (Phase 7.3)
- **Problem**: Audio on Web skipped and stuttered during heavy 3D rendering (title screen emblem, planets, 3D ships) but played smoothly on the 2D marketplace screen and during blank wireframe flight.
- **Root Cause**: In Godot's single-threaded Web export, WebGL2 rendering and Web Audio buffer filling execute sequentially on the browser main thread. Heavy fragment shaders (procedural starscape sky with 15 noise octaves per pixel, procedural planet with 480 hash calls per fragment, procedural sun), full-screen FBO ping-pong bloom (`glow_enabled`), 2x MSAA frame resolving, and decoding 4 to 8 simultaneous Ogg Vorbis streams caused frame times to spike to 40–80 ms, completely draining the Web Audio queue.
- **Implementation & Fixes**:
  - **Web Audio Queue Buffer**: Increased `audio/driver/output_latency.web` to `150` ms (~8,192 samples / 185 ms queue) in `project.godot`, ensuring deep buffer headroom against frame drops.
  - **MSAA 3D Web Override**: Added `anti_aliasing/quality/msaa_3d.web=0` in `project.godot` to eliminate multi-sampled framebuffer blits on WebGL2.
  - **Full-Screen Bloom Elimination on Web**: At runtime on Web (`OS.has_feature("web")`), explicitly set `environment.glow_enabled = false` across `TitleShell`, `FlightSandbox`, `TrainingSimulator`, and `ShipViewer`, eliminating 6 full-screen downsample/upsample passes per frame.
  - **Procedural Shader Fast Mode**:
    - `starscape.gdshader`: Added `fast_mode` uniform to bypass heavy 3D FBM nebulae and galactic belt on Web while preserving crisp 3D stars and the Andromeda spiral galaxy.
    - `planet_surface.gdshader`: Added `fast_mode` uniform to skip finite-difference slope lookups and 4-octave domain warping on Web, reducing hash calculations by ~95%.
    - `planet_clouds.gdshader` & `sun_surface.gdshader`: Added `fast_mode` to bypass nested FBM loops on Web.
    - `SpacePlanet` & `SpaceSun`: Reduced sphere tessellation (32 segments / 16 rings on Web) and set `fast_mode` on materials.
  - **Single-Stream Web Audio Decoding**:
    - Mixed and loudness-normalized all 6 movement suites into dedicated stereo Ogg Vorbis streams (`{movement}_mix.ogg`, -1.5 dBFS peak).
    - Updated `MusicDirector` (`core/audio/music_director.gd`): when `OS.has_feature("web")`, streams exclusively from the single movement mix on 1 player (with smooth crossfades), slashing WebAudio CPU decoding overhead by 75–87%. Desktop continues using the full 4-stem threat curve system.
- **Verification**:
  - Full `./scripts/verify.sh` passed 100%: 93/93 GUT tests (887 asserts, 0 failures).

### 5.17 Expanded Port Parity & Hidden-Line Removal (Phase 8)
- **3-Mode Render Cycling (`[V]` Key)**:
  - Upgraded `UniverseState` (`RenderMode` enum: `PBR`, `WIREFRAME`, `HIDDEN_LINE`) and `EventBus.render_mode_changed` + `SaveManager` persistence.
  - `ShipVisual` renders an opaque unshaded black occluder hull (`scale = 0.994`, WebGL2-safe without `instance uniform`) behind `wireframe_node` in `HIDDEN_LINE`, synced across `SpacePlanet`, `SpaceSun`, `GuidedMissile`, `TitleShell`, `ShipViewer`, `TrainingSimulator`, `FlightSandbox`, and `SettingsMenu`.
- **Full NPC Traffic Pool, Faction Combat & Slot Lifecycle (`TrafficManager`, `AIShip`)**:
  - Expanded `traffic_profiles` in `data/tactical_combat_config.json` across all ship classes (including `worm`, `cobra_mk_1`, `cobra_mk_3`, `asp_mk_2`, `moray`, `fer_de_lance`) plus rare stealth `cougar` encounters (decloaks on fire/hit, drops `cloaking_device` salvage) and deep-space `[J]` pirate ambushes.
  - Implemented AI-vs-AI faction combat (Police/Hunters vs Pirates, Pirates vs Traders), NPC station slot launching/docking, and inert Thargon scooping (`alien_items`) when a Thargoid mothership is destroyed.
- **Dockable Rock Hermits (`StationDockingController`, `StationUINode`, `CockpitHUD`)**:
  - Added `HRM` compass target, Fugitive-friendly proximity/speed docking envelope (`data/station_docking_config.json`), and Rock Hermit Outpost market mode.
- **Later-Port Equipment, Missions, Trumbles & QoL**:
  - Added `cloaking_device` (`[L]`) and `ecm_jammer` (`[Z]`) in `data/equipment.json`, `data/keybindings.json`, `PlayerShip`, and `CockpitHUD`.
  - Added `mission_3_supernova` (solar pulsing, heat escalation, safe-neighbor evacuation) and repeatable Courier/VIP contracts in `data/missions.json` and `MissionManager`.
  - Added Trumbles (`data/gameplay_rules.json`), jump reproduction/food consumption, dashboard sprites, and sun-skimming thermal purge (`CT >= 0.85`).
  - Added `GalaxyGenerator.find_hyperspace_route()` multi-hop route rendering in `LongRangeChart`, `data/gnn_bulletins.json` GNN dispatches, `PortraitRenderer`, and New Career Commander Name input in `TitleShell`.
- **Verification**:
  - Full `./scripts/verify.sh --visual` passed cleanly across all tiers: Tier 1 static checks, Tier 1b schema/GLB validation, Tier 2 GUT suite (**97/97 tests, 928 asserts, 0 failures**), and Tier 3 Metal Forward+ visual captures.

### 5.18 Performance Optimization Pass (Phase 9)
- **Web Bundle & Asset Reduction (~55 MB Saved)**:
  - Updated `export_presets.cfg` Web `exclude_filter` to omit the 24 desktop-only music stems (`*_strings.ogg`, `*_winds.ogg`, `*_brass.ogg`, `*_percussion.ogg`, ~39 MB) and unused raw `assets/textures/*` (5.6 MB), while keeping desktop presets intact.
  - Downscaled embedded rock PNG textures in `asteroid.glb`, `boulder.glb`, and `rock_hermit.glb` from `1024×1024` to `256×256`, shrinking them from 2.8 MB each (8.4 MB total) to ~163–167 KB each (~492 KB total).
  - Re-encoded the 6 Web `*_mix.ogg` streams at Vorbis `-q 4`, reducing total mix size from 13 MB to 9.9 MB.
- **Runtime Resource Caching & Allocation Elimination**:
  - `LaserBolt`: shared `static` `CylinderMesh` and color-keyed `StandardMaterial3D` cache, scale-taper fade instead of mutating shared material alpha, `length_squared()` hit detection, and zero per-frame combined target array allocation.
  - `ShipVisual` & `EquipmentVisualAttacher`: added `static` `PackedScene`, `Mesh`, and `StandardMaterial3D` caches across ship spawns and equipment attachments.
- **CPU Hot-Path & HUD/Scanner Throttling**:
  - `CockpitHUD`: cached `/root/UniverseState` and `energy_recharge` config; throttled `queue_redraw()` to 30 Hz on Web (immediate on damage/warp/banner/view events).
  - `TrafficManager`: cached safe-zone rules and throttled scanner `contacts` rebuilds to 20 Hz (15 Hz on Web) with `distance_squared_to()` faction checks.
  - `PlayerShip`: cached `tactical_combat_config`, switched swept collision and scoop checks to `distance_squared_to()`, and throttled cargo scoop scans to ~20 Hz.
  - `FlightSandbox`: throttled `origin_label.text` formatting to 5 Hz.
- **GPU Offload & Web Scaling**:
  - `VelocityStardust` + `stardust_streak.gdshader`: offloaded all 380-particle wrapping, velocity offset, streak basis, and proximity fade to the vertex shader via `INSTANCE_CUSTOM`, eliminating the per-frame GDScript loop and MultiMesh buffer uploads (capped at 200 particles on Web).
  - `starscape_baked.gdshader` + `assets/sky/starscape_4k.png` (510 KB, `4096×2048` equirectangular PNG baked via `tools/bake_starscape.gd`): replaced per-pixel procedural 3D FBM nebulae + 3-layer hash starfield in `starscape_environment.tres` with a single texture fetch + `witchspace_mix` tinting.
  - `planet_surface.gdshader` & `sun_corona.gdshader`: ensured `fast_mode` skips remaining `fbm5` cloud-shadow/city-light and `fbm2` streamer loops on Web (`SpaceSun` sets `fast_mode` on `_corona_mat`).
  - `project.godot` & `FlightSandbox`: added `common/physics_ticks_per_second.web=30` and capped Web 3D resolution scale (`scaling_3d_scale = 0.75`) on HiDPI screens (`screen_get_scale() > 1.25`).
- **Verification**:
  - `./scripts/verify.sh --visual` passed cleanly (97/97 GUT tests, 928 asserts, 7 visual captures + `perf_flight.png`).

### 5.19 High-Poly 3D Model Detail Mode (Phase 10)
- **Externalized Per-Class Detail Profiles**:
  - Added `data/model_detail_profiles.json` + `schemas/model_detail_profiles.schema.json` defining 5 Blender geometry profiles (`rock_organic`, `alien_curved`, `station_detailed`, `civilian_curved`, `fighter_hard_surface`) across all 34 models.
- **Dual-Submesh `.glb` Pipeline (`Hull` + `HullHigh`)**:
  - Updated `tools/ship_pipeline/build_ship_glbs.py` (`build_high_poly_hull()`) to generate a smoothed/beveled/displaced `HullHigh` submesh inside every `.glb`, sharing `Hull`'s embedded PBR textures/materials (only `8.1 MB` total for all 34 models).
  - Unifies normals (`bmesh.ops.recalc_face_normals`) before applying `BEVEL`, `SUBSURF`, `DISPLACE` (for organic rocks), and `EDGE_SPLIT` smooth shading.
- **Runtime Switching, Settings UI & Persistence**:
  - Added `UniverseStateNode.ModelDetail` (`STANDARD`, `HIGH_POLY`; defaults to `HIGH_POLY` on Desktop, `STANDARD` on Web), `EventBus.model_detail_changed`, and `SaveManager` persistence.
  - `ShipVisual` discovers `HullHigh` and swaps live between `Hull` (Standard / `HIDDEN_LINE` occluder) and `HullHigh` (High-Poly PBR).
  - Added **3D MODEL DETAIL** selector (`STANDARD (CLASSIC FACETED)` / `HIGH-POLY (DETAILED & BEVELED)`) to `SettingsMenu`.
- **Verification**:
  - `./scripts/verify.sh --visual` passed cleanly (**100/100 GUT tests, 999 assertions**, all schemas and visual captures).








