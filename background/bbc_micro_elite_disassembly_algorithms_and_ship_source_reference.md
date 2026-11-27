# BBC Micro *Elite* (1984): Disassembly, Algorithms, and Ship Blueprint Reference

Because the original 1984 BBC Micro *Elite* 6502 source code and ship blueprint binaries are protected by copyright (© Ian Bell & David Braben / Acornsoft 1984; *Elite-A* extensions © Angus Duggan), this document does not reproduce proprietary source archives verbatim. Instead, it provides:
1. Direct links to Mark Moxon's fully annotated 6502 disassembly repositories, Ian Bell's original ship blueprint disks, and clean-room reference ports.
2. Exact mathematical specifications and reference implementations of the core procedural generation, economy, flight, combat, and ship-blueprint parsing algorithms so your coding agent can implement them cleanly in Godot.

---

## 1. Direct Links to Original Source Code, Disassemblies, and Ship Files

### Annotated 6502 Disassemblies & Deep Dives (Mark Moxon)
* **Main BBC Elite Disassembly & Deep-Dive Hub**: [https://elite.bbcelite.com/](https://elite.bbcelite.com/)
  * **Procedural Universe & System Generation (`TT20`, `TT24`)**: [https://elite.bbcelite.com/deep_dives/generating_system_data.html](https://elite.bbcelite.com/deep_dives/generating_system_data.html)
  * **Procedural System Names (`cpl` / two-letter tokens)**: [https://elite.bbcelite.com/deep_dives/generating_system_names.html](https://elite.bbcelite.com/deep_dives/generating_system_names.html)
  * **Market Prices & Availability (`TT151`, `GVL`, `QQ23`)**: [https://elite.bbcelite.com/deep_dives/market_prices_and_availability.html](https://elite.bbcelite.com/deep_dives/market_prices_and_availability.html)
  * **Commodity Data Table (`QQ23`)**: [https://elite.bbcelite.com/cassette/all/variable/qq23.html](https://elite.bbcelite.com/cassette/all/variable/qq23.html)
  * **Ship Blueprint Binary Format**: [https://elite.bbcelite.com/deep_dives/ship_blueprints.html](https://elite.bbcelite.com/deep_dives/ship_blueprints.html)
  * **3D Scanner Projection (`SCAN`)**: [https://elite.bbcelite.com/deep_dives/the_3d_scanner.html](https://elite.bbcelite.com/deep_dives/the_3d_scanner.html)
  * **Laser Hit Detection (`HITCH`)**: [https://elite.bbcelite.com/deep_dives/laser_hit_detection.html](https://elite.bbcelite.com/deep_dives/laser_hit_detection.html)
  * **Docking Checks & Docking Computer**: [https://elite.bbcelite.com/deep_dives/docking_checks.html](https://elite.bbcelite.com/deep_dives/docking_checks.html)
* **Complete GitHub Source Code Library Index**: [https://github.com/markmoxon/elite-source-code-library](https://github.com/markmoxon/elite-source-code-library)
  * **BBC Micro Cassette Edition (6502 Assembly)**: [https://github.com/markmoxon/elite-source-code-bbc-micro-cassette](https://github.com/markmoxon/elite-source-code-bbc-micro-cassette)
  * **BBC Micro Disc Edition (6502 Assembly)**: [https://github.com/markmoxon/elite-source-code-bbc-micro-disc](https://github.com/markmoxon/elite-source-code-bbc-micro-disc)
  * **6502 Second Processor Edition (BeebAsm)**: [https://github.com/markmoxon/6502sp-elite-beebasm](https://github.com/markmoxon/6502sp-elite-beebasm)
  * **Elite-A Expanded Edition (6502 Assembly)**: [https://github.com/markmoxon/elite-a-source-code-bbc-micro](https://github.com/markmoxon/elite-a-source-code-bbc-micro)

### Original Author Archives & Ship Blueprint Source Disks (Ian Bell)
* **Ian Bell's BBC Elite Archive**: [http://www.elitehomepage.org/bbc/](http://www.elitehomepage.org/bbc/)
  * Hosts original BBC Micro cassette and 6502 Second Processor source code archives, plus the original BBC BASIC ship-builder source disk images (`Elite ship sources` and `BBC Elite 2 ship sources`) containing the raw ship vertex, edge, and face definitions.

### C / OpenGL Reverse-Engineered & Open-Source References
* **Elite: The New Kind (C Reference Mirrors)**:
  * [https://github.com/fesh0r/newkind](https://github.com/fesh0r/newkind)
  * [https://github.com/davewongillies/newkind](https://github.com/davewongillies/newkind)
  * [https://github.com/davewongillies/elitegl](https://github.com/davewongillies/elitegl) (OpenGL/SDL port)
* **Oolite (GPL-2.0 Open-Source *Elite*-Inspired Implementation & Model Tools)**:
  * Main Repository: [https://github.com/OoliteProject/oolite](https://github.com/OoliteProject/oolite)
  * `.dat` / `.obj` Ship Model Converters (`Obj2DatTexNorm.py`, `Dat2ObjTex.py`): [https://wiki.alioth.net/index.php/Oolite_converters](https://wiki.alioth.net/index.php/Oolite_converters)

---

## 2. Core Procedural & Simulation Algorithms

### A. Procedural Galaxy & Seed Twisting (`TT20`, `Ghy`)
The universe contains **8 galaxies** of **256 systems** each. Every system is generated deterministically from three 16-bit unsigned integers `(s0, s1, s2)`.

* **Galaxy 0, System 0 (*Tibedied*) Initial Seeds (Little-Endian)**:
  * $s_0 = \text{0x5A4A}$ (`23114`)
  * $s_1 = \text{0x0248}$ (`584`)
  * $s_2 = \text{0xB753}$ (`46931`)
* **Single Tribonacci Twist**:
  $$s_0' = s_1, \quad s_1' = s_2, \quad s_2' = (s_0 + s_1 + s_2) \bmod 65536$$
* **Advancing to Next System (`TT20`)**: Execute the single Tribonacci twist **4 times** per system index (`0..255`).
* **Galactic Hyperdrive Jump (`Ghy`)**: Rotate each of the 6 bytes of `(s0, s1, s2)` left by 1 bit within its own 8-bit byte (`((b << 1) & 0xFF) | (b >> 7)`). Eight galactic jumps return the seed state to Galaxy 0.

```gdscript
# Clean-room GDScript reference for BBC Elite seed stepping
class_name EliteSeed

static func twist_once(seeds: PackedInt32Array) -> PackedInt32Array:
	var s0: int = seeds[0] & 0xFFFF
	var s1: int = seeds[1] & 0xFFFF
	var s2: int = seeds[2] & 0xFFFF
	var next_s2: int = (s0 + s1 + s2) & 0xFFFF
	return PackedInt32Array([s1, s2, next_s2])

static func twist_system(seeds: PackedInt32Array) -> PackedInt32Array:
	var current := seeds.duplicate()
	for i in range(4):
		current = twist_once(current)
	return current

static func rotate_byte_left(b: int) -> int:
	b &= 0xFF
	return ((b << 1) & 0xFF) | (b >> 7)

static func galactic_hyperdrive(seeds: PackedInt32Array) -> PackedInt32Array:
	var out := PackedInt32Array([0, 0, 0])
	for i in range(3):
		var lo: int = rotate_byte_left(seeds[i] & 0xFF)
		var hi: int = rotate_byte_left((seeds[i] >> 8) & 0xFF)
		out[i] = lo | (hi << 8)
	return out
```

### B. Commodity Market Pricing & Stock (`TT151`, `GVL`)
When entering a star system, roll an 8-bit random integer `market_rnd` ($0 \le \text{market\_rnd} \le 255$). Using the system's `economy` ($0 \dots 7$, where $0$ is Rich Industrial and $7$ is Poor Agricultural) and each commodity's `QQ23` row (`base_price`, `mask`, `economic_factor`, `base_quantity`):

$$\text{raw\_price} = (\text{base\_price} + (\text{market\_rnd} \mathbin{\&} \text{mask}) + (\text{economy} \times \text{economic\_factor})) \mathbin{\&} \text{0xFF}$$

$$\text{display\_price\_tenths} = \text{raw\_price} \times 4 \quad (\text{divide by } 10.0 \text{ for Credits})$$

$$\text{raw\_qty} = (\text{base\_quantity} + (\text{market\_rnd} \mathbin{\&} \text{mask}) - (\text{economy} \times \text{economic\_factor})) \mathbin{\&} \text{0xFF}$$

$$\text{available\_qty} = \begin{cases} 0 & \text{if } \text{raw\_qty} \ge 128 \text{ (signed 8-bit negative)} \\ \text{raw\_qty} \mathbin{\&} \text{0x3F} & \text{otherwise} \end{cases}$$

### C. Orthonormal Flight Orientation (`MVS4` / `TIDY`)
BBC *Elite* stores each vessel's orientation as three orthogonal unit vectors (`nosev`, `roofv`, `sidev`) rather than Euler angles. Rotation around pitch ($\alpha$) and roll ($\beta$) applies small-angle orthogonal updates followed by Gram-Schmidt renormalization (`TIDY`) to eliminate cumulative rounding drift:

```gdscript
# Clean-room GDScript orthonormal flight step
func apply_elite_flight(delta: float, pitch_input: float, roll_input: float, speed: float) -> void:
	var roll_angle: float = roll_input * max_roll_rate * delta
	var pitch_angle: float = pitch_input * max_pitch_rate * delta
	
	# Rotate around local forward axis (roll) and local right axis (pitch)
	transform.basis = transform.basis.rotated(transform.basis.z.normalized(), roll_angle)
	transform.basis = transform.basis.rotated(transform.basis.x.normalized(), pitch_angle)
	
	# Equivalent to BBC Elite's TIDY routine to prevent floating-point drift
	transform.basis = transform.basis.orthonormalized()
	
	# Advance along forward vector (-Z in Godot 3D space)
	global_position += -transform.basis.z * speed * delta
```

### D. 3D Elliptical Scanner Projection (`SCAN`)
Given a target ship's relative world offset $\Delta \mathbf{p} = \mathbf{p}_{\text{target}} - \mathbf{p}_{\text{player}}$, project $\Delta \mathbf{p}$ into the player ship's local basis:

$$x_{\text{local}} = \Delta \mathbf{p} \cdot \mathbf{v}_{\text{side}}, \quad y_{\text{local}} = \Delta \mathbf{p} \cdot \mathbf{v}_{\text{roof}}, \quad z_{\text{local}} = \Delta \mathbf{p} \cdot \mathbf{v}_{\text{nose}}$$

Map $(x_{\text{local}}, z_{\text{local}})$ onto the 2D elliptical scanner disc on the HUD, and draw a vertical stalk of length proportional to $y_{\text{local}}$ from the disc plane to the target blip (extending upward if $y_{\text{local}} > 0$, downward if $y_{\text{local}} < 0$).

---

## 3. Binary Ship Blueprint Specification & Mesh Reconstruction

Every ship, station, missile, asteroid, and cargo canister in BBC Micro *Elite* is defined by a compact binary blueprint block:

1. **20-Byte Ship Header (`#0..#19`)**:
   * **Byte `#0`**: Maximum cargo canisters spawned when destroyed.
   * **Bytes `#1..#2`**: 16-bit `targetable_area` (used by `HITCH` for laser hit radius and missile lock cone).
   * **Bytes `#3..#4`**: Offset to edge data block.
   * **Bytes `#5..#6`**: Offset to face normal data block (`#6` also encodes `laser_vertex_index * 4`).
   * **Byte `#7`**: Maximum number of edges.
   * **Byte `#8`**: Explosion cloud particle count.
   * **Byte `#9`**: Number of vertices $\times 6$.
   * **Bytes `#10..#11`**: 16-bit bounty reward in tenths of a Credit (`Cr * 10`).
   * **Byte `#12`**: Number of faces $\times 4$.
   * **Byte `#13`**: Dot-visibility distance threshold (beyond this range, render a single screen-space dot instead of polygons).
   * **Byte `#14`**: Maximum hull energy / shields.
   * **Byte `#15`**: Maximum speed.
   * **Bytes `#16..#17`**: Offset to explosion scale data.
   * **Byte `#18`**: Face normal scale exponent ($2^{\text{Byte \#18}}$).
   * **Byte `#19`**: Armament bitmask `%00lllmmm`:
     * Bits `0..2` (`mmm`): Number of missiles carried (`0..7`).
     * Bits `3..5` (`lll`): Enemy laser power.

2. **Vertex Records (6 Bytes per Vertex)**:
   * **Bytes `#0, #1, #2`**: Unsigned `|x|, |y|, |z|` coordinates.
   * **Byte `#3`**: Sign bits in bits `7, 6, 5` (`1` = negative, `0` = positive for `x, y, z`) plus visibility distance bits `4..0`.
   * **Bytes `#4..#5`**: Four 4-bit face indices (`0..15`) identifying up to 4 faces sharing this vertex.

3. **Edge Records (4 Bytes per Edge)**:
   * **Byte `#0`**: Visibility distance threshold.
   * **Byte `#1`**: Two 4-bit face indices bordering this edge (for backface culling: visible if either adjacent face normal points toward the camera).
   * **Bytes `#2, #3`**: Start and end vertex indices ($\times 4$).

4. **Face Normal Records (4 Bytes per Face)**:
   * **Byte `#0`**: Sign bits in bits `7, 6, 5` for `(nx, ny, nz)` plus visibility distance in bits `4..0`.
   * **Bytes `#1, #2, #3`**: Unsigned normal vector magnitudes `|nx|, |ny|, |nz|`.

### Python / Blender Mesh Reconstruction Algorithm
To convert the binary ship tables from `elite.bbcelite.com` or Ian Bell's ship source disks into watertight 3D `.glb` base meshes for Godot:

1. Decode all $N$ vertices into signed 3D coordinates $\mathbf{v}_i = (x_i, y_i, z_i)$ and record their adjacent face IDs.
2. Decode all $M$ face normals $\mathbf{n}_f = (nx_f, ny_f, nz_f)$.
3. For each face index $f \in [0, M-1]$:
   * Collect all vertices whose adjacent face list contains $f$.
   * Compute the face centroid $\mathbf{c}_f = \frac{1}{k}\sum \mathbf{v}_i$.
   * Construct an orthonormal tangent basis $(\mathbf{t}_1, \mathbf{t}_2)$ perpendicular to $\mathbf{n}_f$.
   * Sort the face's vertices counter-clockwise by `atan2((v - c_f) · t_2, (v - c_f) · t_1)`.
   * Emit a triangle fan `(v_sorted[0], v_sorted[j], v_sorted[j+1])` with outward normal $\mathbf{n}_f$.
4. Export each reconstructed hull as a `.glb` file alongside a `.json` / `.tres` sidecar storing the 20-byte header stats and the 3D position of `laser_vertex` (`Byte #6 / 4`).