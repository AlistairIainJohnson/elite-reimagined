#!/usr/bin/env python3
"""
build_ship_glbs.py - Headless Blender Faceted PBR & Wireframe Pipeline for Elite Reimagined.

Reconstructs all 34 canonical BBC 1984 / Archimedes 1991 ships with full 3D geometry & shipyard palettes:
  - Shipyard & Superpower Color Palettes (Gutamaya, Core Dynamics, Lakon, Faulcon DeLacy, Saud Kruger, Zorgon Peterson, Thargoids, System Authority).
  - Clean annular face 0 triangulation and recessed 25m docking bay tunnels with landing lights for Coriolis & Dodecahedron.
  - Solid 3D laser cannon spikes for Cobra Mk I/II/III, Asp Mk II, and Krait wingtip prongs.
  - Stabilizer fins for Missile.
  - Solid sealed rear hull for Adder (Archimedes facets).
  - Reflective cockpit windows for Cougar, Krait, Transporter, Adder, Moray, Shuttle, Fer-de-Lance, Mamba.
  - Solid 3D extruded wings, beveled plaque, and raised 3D "ELITE" lettering for the Elite Logo.
  - Solid 3D cargo ingots for Alloy Plate.
  - Surface panel ribs and bottom strakes for Gecko, Thargoid, Transporter, and Mamba.
  - Glowing engine exhaust nozzles.
  - Authentic BBC line wireframes (GL_LINES) in classic phosphor green.
  - Spatial sockets: LaserMuzzle, EngineGlow, DockingSlot.
"""

import sys
import os
import json
import math
from pathlib import Path

# Paths
ROOT_DIR = Path(__file__).resolve().parent.parent.parent
DATA_SHIPS_DIR = ROOT_DIR / "data" / "ships"
MODEL_DETAIL_PROFILES_PATH = ROOT_DIR / "data" / "model_detail_profiles.json"
ASSETS_SHIPS_DIR = ROOT_DIR / "assets" / "ships"


def load_model_detail_profiles() -> dict:
    if MODEL_DETAIL_PROFILES_PATH.exists():
        with open(MODEL_DETAIL_PROFILES_PATH, "r", encoding="utf-8") as f:
            return json.load(f)
    return {"profiles": {}, "ship_profiles": {}}


def build_high_poly_hull(hull_obj, ship_id: str):
    """Generates a smoothed/beveled/displaced HullHigh mesh sharing Hull's materials."""
    import bmesh

    cfg = load_model_detail_profiles()
    prof_name = cfg.get("ship_profiles", {}).get(ship_id, "fighter_hard_surface")
    prof = cfg.get("profiles", {}).get(prof_name, {})
    if not prof:
        return None

    high_mesh = hull_obj.data.copy()
    high_mesh.name = "HullHighMesh"
    high_obj = bpy.data.objects.new("HullHigh", high_mesh)
    bpy.context.collection.objects.link(high_obj)

    # Weld coincident vertices and unify face normals so Bevel/Subsurf/Displace are watertight
    bm = bmesh.new()
    bm.from_mesh(high_mesh)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(high_mesh)
    bm.free()

    bpy.context.view_layer.objects.active = high_obj
    bpy.ops.object.select_all(action='DESELECT')
    high_obj.select_set(True)

    mode = prof.get("mode", "fighter_hard_surface")
    bevel_w = float(prof.get("bevel_width", 0.0))
    bevel_segs = int(prof.get("bevel_segments", 0))
    subdiv_lv = int(prof.get("subdiv_levels", 0))
    disp_str = float(prof.get("displace_strength", 0.0))
    disp_scale = float(prof.get("displace_scale", 1.0))

    # 1. Angle-limited Bevel for hard-surface edges, stations, civilian curves, and alien rims
    if bevel_w > 0.0 and bevel_segs > 0:
        bev = high_obj.modifiers.new(name="DetailBevel", type='BEVEL')
        bev.width = bevel_w
        bev.segments = bevel_segs
        bev.limit_method = 'ANGLE'
        bev.angle_limit = math.radians(24.0)
        bev.use_clamp_overlap = True
        bpy.ops.object.modifier_apply(modifier=bev.name)

    # 2. Subdivision Surface for rocks, alien saucers, and rounded civilian craft
    if subdiv_lv > 0:
        sub = high_obj.modifiers.new(name="DetailSubsurf", type='SUBSURF')
        sub.levels = subdiv_lv
        sub.render_levels = subdiv_lv
        sub.subdivision_type = 'CATMULL_CLARK'
        bpy.ops.object.modifier_apply(modifier=sub.name)

    # 3. Procedural 3D Displacement for natural craggy rocks & asteroids
    if mode == "rock_organic" and disp_str > 0.0:
        tex = bpy.data.textures.new(name=f"RockDisp_{ship_id}", type='CLOUDS')
        tex.noise_scale = disp_scale
        tex.noise_depth = 2
        disp = high_obj.modifiers.new(name="RockDisplace", type='DISPLACE')
        disp.texture = tex
        disp.texture_coords = 'LOCAL'
        # Keep rock_hermit displacement gentler so the docking slot remains clear
        disp.strength = disp_str * (0.45 if ship_id == "rock_hermit" else 1.0)
        disp.mid_level = 0.5
        bpy.ops.object.modifier_apply(modifier=disp.name)

    # 4. Smooth Shading + Angle-based Edge Split for crisp creases & smooth curves
    if bool(prof.get("smooth_shading", True)):
        for poly in high_obj.data.polygons:
            poly.use_smooth = True
        smooth_deg = float(prof.get("smooth_angle_deg", 42.0))
        es = high_obj.modifiers.new(name="DetailEdgeSplit", type='EDGE_SPLIT')
        es.use_edge_angle = True
        es.split_angle = math.radians(smooth_deg)
        bpy.ops.object.modifier_apply(modifier=es.name)

    return high_obj


def project_symmetric_hull_uvs(hull_obj) -> None:
    """Projects mirror-symmetric tri-planar (box-aligned) UVs around X=0.
    Bisects X=0 first so centerline-spanning faces never lose left/right symmetry,
    and chooses the dominant face-normal axis per polygon to eliminate polar/front/rear smearing."""
    import bmesh
    from mathutils import Vector

    mesh = hull_obj.data
    if not mesh.vertices:
        return

    # Split any faces crossing X=0 so both halves get clean, symmetric UVs
    bm = bmesh.new()
    bm.from_mesh(mesh)
    geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
    bmesh.ops.bisect_plane(bm, geom=geom, dist=0.0005, plane_co=(0.0, 0.0, 0.0), plane_no=(1.0, 0.0, 0.0))
    bm.to_mesh(mesh)
    bm.free()

    uv_layer = mesh.uv_layers.active
    if uv_layer is None:
        uv_layer = mesh.uv_layers.new(name="UVMap")

    xs = [abs(v.co.x) for v in mesh.vertices]
    ys = [v.co.y for v in mesh.vertices]
    zs = [v.co.z for v in mesh.vertices]
    half_x = max(max(xs), 1e-4)
    min_y, max_y = min(ys), max(ys)
    y_span = max(max_y - min_y, 1e-4)
    min_z, max_z = min(zs), max(zs)
    z_span = max(max_z - min_z, 1e-4)
    z_mid = 0.5 * (min_z + max_z)
    half_z = max(0.5 * z_span, 1e-4)

    for poly in mesh.polygons:
        n = poly.normal
        is_bulkhead = abs(n.y) >= 0.85
        for loop_idx in poly.loop_indices:
            co = mesh.vertices[mesh.loops[loop_idx].vertex_index].co
            dx = abs(co.x) / half_x
            if is_bulkhead:
                # Pure front / rear bulkheads: symmetric X-Z projection
                u = dx
                v = (co.z - min_z) / z_span
            else:
                # Continuous linear symmetric projection across top, sides, and bottom:
                # keeps lines straight and symmetric without axis-switching kinks or horizontal UV compression
                dz = (co.z - z_mid) / half_z
                u = 0.65 * dx + 0.35 * (1.0 - dz)
                v = (co.y - min_y) / y_span
            uv_layer.data[loop_idx].uv = (u, v)


def project_organic_rock_uvs(hull_obj) -> None:
    """Projects continuous seam-free 3D oblique UVs for organic rocks (asteroid, boulder,
    splinter, rock_hermit) so curved surfaces never show bulkhead-threshold or mirror seams."""
    mesh = hull_obj.data
    if not mesh.vertices:
        return

    uv_layer = mesh.uv_layers.active
    if uv_layer is None:
        uv_layer = mesh.uv_layers.new(name="UVMap")

    xs = [v.co.x for v in mesh.vertices]
    ys = [v.co.y for v in mesh.vertices]
    zs = [v.co.z for v in mesh.vertices]
    x_mid = 0.5 * (min(xs) + max(xs))
    y_mid = 0.5 * (min(ys) + max(ys))
    z_mid = 0.5 * (min(zs) + max(zs))
    half_x = max(0.5 * (max(xs) - min(xs)), 1e-4)
    half_y = max(0.5 * (max(ys) - min(ys)), 1e-4)
    half_z = max(0.5 * (max(zs) - min(zs)), 1e-4)

    for poly in mesh.polygons:
        for loop_idx in poly.loop_indices:
            co = mesh.vertices[mesh.loops[loop_idx].vertex_index].co
            nx = (co.x - x_mid) / half_x
            ny = (co.y - y_mid) / half_y
            nz = (co.z - z_mid) / half_z
            u = 0.5 + 0.32 * nx + 0.16 * ny
            v = 0.5 + 0.32 * nz + 0.16 * ny
            uv_layer.data[loop_idx].uv = (u, v)


def project_station_face_uvs(hull_obj, tile_meters: float = 48.0) -> None:
    """Projects uniform-scale, spin-axis-aligned tangent UVs per station face
    so districts never stretch across faces and adjoining facets align cleanly."""
    from mathutils import Vector

    mesh = hull_obj.data
    if not mesh.polygons:
        return
    uv_layer = mesh.uv_layers.active
    if uv_layer is None:
        uv_layer = mesh.uv_layers.new(name="UVMap")

    spin_axis = Vector((0.0, 1.0, 0.0))
    fallback_axis = Vector((0.0, 0.0, 1.0))

    for poly in mesh.polygons:
        n = poly.normal
        if n.length_squared < 1e-6:
            n = Vector((0.0, 0.0, 1.0))
        else:
            n = n.normalized()
        ref = spin_axis if abs(n.dot(spin_axis)) < 0.90 else fallback_axis
        tangent = ref.cross(n).normalized()
        bitangent = n.cross(tangent).normalized()

        for loop_idx in poly.loop_indices:
            co = mesh.vertices[mesh.loops[loop_idx].vertex_index].co
            u = co.dot(tangent) / tile_meters + 0.5
            v = co.dot(bitangent) / tile_meters + 0.5
            uv_layer.data[loop_idx].uv = (u, v)
TEXTURES_DIR = ROOT_DIR / "assets" / "textures" / "ships"
ASSETS_SHIPS_DIR.mkdir(parents=True, exist_ok=True)
TEXTURES_DIR.mkdir(parents=True, exist_ok=True)

# Theme to PBR Texture Maps
THEME_TEXTURES = {
    "station": {
        "albedo": TEXTURES_DIR / "station_albedo.png",
        "normal": TEXTURES_DIR / "station_normal.png",
        "roughness": TEXTURES_DIR / "station_roughness.png",
        "emission": TEXTURES_DIR / "station_emission.png",
    },
    "faulcon_delacy": {
        "albedo": TEXTURES_DIR / "faulcon_delacy_albedo.png",
        "normal": TEXTURES_DIR / "faulcon_delacy_normal.png",
        "roughness": TEXTURES_DIR / "faulcon_delacy_roughness.png",
    },
    "faulcon_delacy_pirate": {
        "albedo": TEXTURES_DIR / "faulcon_delacy_pirate_albedo.png",
        "normal": TEXTURES_DIR / "faulcon_delacy_pirate_normal.png",
        "roughness": TEXTURES_DIR / "faulcon_delacy_pirate_roughness.png",
    },
    "system_authority": {
        "albedo": TEXTURES_DIR / "system_authority_albedo.png",
        "normal": TEXTURES_DIR / "system_authority_normal.png",
        "roughness": TEXTURES_DIR / "system_authority_roughness.png",
    },
    "cargo": {
        "albedo": TEXTURES_DIR / "cargo_albedo.png",
        "normal": TEXTURES_DIR / "cargo_normal.png",
        "roughness": TEXTURES_DIR / "cargo_roughness.png",
    },
    "missile": {
        "albedo": TEXTURES_DIR / "missile_albedo.png",
        "normal": TEXTURES_DIR / "missile_normal.png",
        "roughness": TEXTURES_DIR / "missile_roughness.png",
    },
    "lakon_spaceways": {
        "albedo": TEXTURES_DIR / "lakon_spaceways_albedo.png",
        "normal": TEXTURES_DIR / "lakon_spaceways_normal.png",
        "roughness": TEXTURES_DIR / "lakon_spaceways_roughness.png",
    },
    "zorgon_peterson": {
        "albedo": TEXTURES_DIR / "zorgon_peterson_albedo.png",
        "normal": TEXTURES_DIR / "zorgon_peterson_normal.png",
        "roughness": TEXTURES_DIR / "zorgon_peterson_roughness.png",
    },
    "gutamaya": {
        "albedo": TEXTURES_DIR / "gutamaya_albedo.png",
        "normal": TEXTURES_DIR / "gutamaya_normal.png",
        "roughness": TEXTURES_DIR / "gutamaya_roughness.png",
    },
    "saud_kruger": {
        "albedo": TEXTURES_DIR / "saud_kruger_albedo.png",
        "normal": TEXTURES_DIR / "saud_kruger_normal.png",
        "roughness": TEXTURES_DIR / "saud_kruger_roughness.png",
    },
    "core_dynamics": {
        "albedo": TEXTURES_DIR / "core_dynamics_albedo.png",
        "normal": TEXTURES_DIR / "core_dynamics_normal.png",
        "roughness": TEXTURES_DIR / "core_dynamics_roughness.png",
    },
    "dark_wheel": {
        "albedo": TEXTURES_DIR / "dark_wheel_albedo.png",
        "normal": TEXTURES_DIR / "dark_wheel_normal.png",
        "roughness": TEXTURES_DIR / "dark_wheel_roughness.png",
    },
    "thargoid": {
        "albedo": TEXTURES_DIR / "thargoid_albedo.png",
        "normal": TEXTURES_DIR / "thargoid_normal.png",
        "roughness": TEXTURES_DIR / "thargoid_roughness.png",
        "emission": TEXTURES_DIR / "thargoid_emission.png",
    },
    "rock_hermit": {
        "albedo": TEXTURES_DIR / "rock_hermit_albedo.png",
        "normal": TEXTURES_DIR / "rock_hermit_normal.png",
        "roughness": TEXTURES_DIR / "rock_hermit_roughness.png",
    },
    "mineral": {
        "albedo": TEXTURES_DIR / "mineral_albedo.png",
        "normal": TEXTURES_DIR / "mineral_normal.png",
        "roughness": TEXTURES_DIR / "mineral_roughness.png",
    },
    "escape_pod": {
        "albedo": TEXTURES_DIR / "escape_pod_albedo.png",
        "normal": TEXTURES_DIR / "escape_pod_normal.png",
        "roughness": TEXTURES_DIR / "escape_pod_roughness.png",
    },
    "plate": {
        "albedo": TEXTURES_DIR / "plate_albedo.png",
        "normal": TEXTURES_DIR / "plate_normal.png",
        "roughness": TEXTURES_DIR / "plate_roughness.png",
    },
    "logo": {
        "albedo": TEXTURES_DIR / "plate_albedo.png",
        "normal": TEXTURES_DIR / "plate_normal.png",
        "roughness": TEXTURES_DIR / "plate_roughness.png",
    },
}

try:
    import bpy
    import bmesh
    from mathutils import Vector
except ImportError:
    print("Error: build_ship_glbs.py must be run inside Blender via /Applications/Blender.app/Contents/MacOS/Blender --background --python ...")
    sys.exit(1)


# Canonical Shipyard & Lore Palettes from background/canonical colour palettes.md
THEME_PALETTES = {
    # Faulcon DeLacy: Weathered slate grey, dark steel, muted navy with red/orange accents
    "faulcon_delacy": {
        "hull": (0.68, 0.72, 0.76, 1.0),
        "metallic": 0.40,
        "roughness": 0.42,
        "detail": (0.18, 0.22, 0.28, 1.0),
        "detail_metallic": 0.50,
        "detail_roughness": 0.35,
        "engine": (0.2, 0.7, 1.0, 1.0),
        "canopy": (0.06, 0.09, 0.14, 1.0),
    },
    # Faulcon DeLacy Pirate / Outlaw: Dark weathered steel, oxidized iron, aggressive orange/red
    "faulcon_delacy_pirate": {
        "hull": (0.22, 0.24, 0.26, 1.0),
        "metallic": 0.45,
        "roughness": 0.50,
        "detail": (0.35, 0.20, 0.16, 1.0),
        "detail_metallic": 0.30,
        "detail_roughness": 0.60,
        "engine": (1.0, 0.35, 0.08, 1.0),
        "canopy": (0.08, 0.05, 0.05, 1.0),
    },
    # Zorgon Peterson: High-contrast crimson red, dark metallic grey / stark white, ice blue engine
    "zorgon_peterson": {
        "hull": (0.72, 0.08, 0.10, 1.0),
        "metallic": 0.30,
        "roughness": 0.28,
        "detail": (0.12, 0.12, 0.15, 1.0),
        "detail_metallic": 0.65,
        "detail_roughness": 0.25,
        "engine": (0.15, 0.80, 1.0, 1.0),
        "canopy": (0.05, 0.08, 0.12, 1.0),
    },
    # Gutamaya (The Empire): Glossy pure white with black trim and cyan/blue canopy accents
    "gutamaya": {
        "hull": (0.95, 0.96, 0.98, 1.0),
        "metallic": 0.15,
        "roughness": 0.18,
        "detail": (0.08, 0.10, 0.14, 1.0),
        "detail_metallic": 0.70,
        "detail_roughness": 0.22,
        "engine": (0.15, 0.55, 1.0, 1.0),
        "canopy": (0.04, 0.18, 0.28, 1.0),
    },
    # Saud Kruger: Crisp yacht white / light silver with dark tinted glass and black accents
    "saud_kruger": {
        "hull": (0.90, 0.92, 0.95, 1.0),
        "metallic": 0.25,
        "roughness": 0.20,
        "detail": (0.12, 0.14, 0.16, 1.0),
        "detail_metallic": 0.80,
        "detail_roughness": 0.15,
        "engine": (0.10, 0.65, 0.90, 1.0),
        "canopy": (0.03, 0.08, 0.12, 1.0),
    },
    # Lakon Spaceways: Utilitarian industrial yellow / burnt orange, rugged industrial charcoal
    "lakon_spaceways": {
        "hull": (0.88, 0.60, 0.12, 1.0),
        "metallic": 0.20,
        "roughness": 0.45,
        "detail": (0.18, 0.20, 0.22, 1.0),
        "detail_metallic": 0.35,
        "detail_roughness": 0.55,
        "engine": (1.0, 0.55, 0.12, 1.0),
        "canopy": (0.06, 0.08, 0.10, 1.0),
    },
    # Core Dynamics (The Federation): Matte dark charcoal grey / gunmetal with tactical markings
    "core_dynamics": {
        "hull": (0.24, 0.26, 0.28, 1.0),
        "metallic": 0.50,
        "roughness": 0.38,
        "detail": (0.45, 0.15, 0.15, 1.0),
        "detail_metallic": 0.40,
        "detail_roughness": 0.35,
        "engine": (0.20, 0.75, 1.0, 1.0),
        "canopy": (0.05, 0.08, 0.12, 1.0),
    },
    # System Authority & Police: Dark police midnight navy/black with high-vis yellow hazard trim
    "system_authority": {
        "hull": (0.10, 0.13, 0.18, 1.0),
        "metallic": 0.35,
        "roughness": 0.30,
        "detail": (0.95, 0.82, 0.10, 1.0),
        "detail_metallic": 0.15,
        "detail_roughness": 0.40,
        "engine": (0.10, 0.50, 1.0, 1.0),
        "canopy": (0.04, 0.08, 0.14, 1.0),
    },
    # Thargoids: Organic mottled olive-brown carapace with bioluminescent emerald green glow
    "thargoid": {
        "hull": (0.28, 0.34, 0.20, 1.0),
        "metallic": 0.45,
        "roughness": 0.32,
        "detail": (0.16, 0.20, 0.14, 1.0),
        "detail_metallic": 0.55,
        "detail_roughness": 0.28,
        "engine": (0.10, 1.0, 0.30, 1.0),
        "canopy": (0.10, 0.35, 0.15, 1.0),
    },
    # The Dark Wheel & Secret Missions: Matte stealth midnight black with menacing blood red engine
    "dark_wheel": {
        "hull": (0.08, 0.09, 0.11, 1.0),
        "metallic": 0.60,
        "roughness": 0.25,
        "detail": (0.05, 0.05, 0.06, 1.0),
        "detail_metallic": 0.40,
        "detail_roughness": 0.40,
        "engine": (1.0, 0.08, 0.05, 1.0),
        "canopy": (0.03, 0.03, 0.04, 1.0),
    },
    # Space Stations (Coriolis & Dodecahedron): Structural titanium-steel with amber beacon
    "station": {
        "hull": (0.55, 0.58, 0.64, 1.0),
        "metallic": 0.35,
        "roughness": 0.60,
        "detail": (0.30, 0.32, 0.36, 1.0),
        "detail_metallic": 0.40,
        "detail_roughness": 0.50,
        "engine": (0.90, 0.80, 0.40, 1.0),
        "canopy": (0.05, 0.07, 0.10, 1.0),
    },
    # Rock Hermit: Excavated silicate regolith with amber warning beacon
    "rock_hermit": {
        "hull": (0.38, 0.35, 0.32, 1.0),
        "metallic": 0.05,
        "roughness": 0.85,
        "detail": (0.25, 0.22, 0.20, 1.0),
        "detail_metallic": 0.05,
        "detail_roughness": 0.90,
        "engine": (1.0, 0.60, 0.10, 1.0),
        "canopy": (0.04, 0.04, 0.04, 1.0),
    },
    # Minerals (Asteroid, Boulder, Splinter)
    "mineral": {
        "hull": (0.36, 0.34, 0.32, 1.0),
        "metallic": 0.05,
        "roughness": 0.85,
        "detail": (0.48, 0.45, 0.42, 1.0),
        "detail_metallic": 0.10,
        "detail_roughness": 0.80,
        "engine": (0.0, 0.0, 0.0, 1.0),
        "canopy": (0.05, 0.05, 0.05, 1.0),
    },
    # Cargo Canister: Safety yellow hazard container
    "cargo": {
        "hull": (0.92, 0.68, 0.12, 1.0),
        "metallic": 0.25,
        "roughness": 0.40,
        "detail": (0.10, 0.10, 0.10, 1.0),
        "detail_metallic": 0.20,
        "detail_roughness": 0.50,
        "engine": (0.0, 0.0, 0.0, 1.0),
        "canopy": (0.05, 0.05, 0.05, 1.0),
    },
    # Alloy Plate: Polished mirror titanium-gold ingot
    "plate": {
        "hull": (0.92, 0.78, 0.32, 1.0),
        "metallic": 0.95,
        "roughness": 0.15,
        "detail": (0.70, 0.55, 0.20, 1.0),
        "detail_metallic": 0.90,
        "detail_roughness": 0.25,
        "engine": (0.0, 0.0, 0.0, 1.0),
        "canopy": (0.05, 0.05, 0.05, 1.0),
    },
    # Missile: Tactical mil-spec matte light grey with hazard orange fins & high-heat plume
    "missile": {
        "hull": (0.85, 0.85, 0.88, 1.0),
        "metallic": 0.30,
        "roughness": 0.40,
        "detail": (0.95, 0.40, 0.05, 1.0),
        "detail_metallic": 0.15,
        "detail_roughness": 0.45,
        "engine": (1.0, 0.35, 0.05, 1.0),
        "canopy": (0.05, 0.05, 0.05, 1.0),
    },
    # Escape Pod: International rescue safety orange with bright locator beacon
    "escape_pod": {
        "hull": (0.96, 0.55, 0.10, 1.0),
        "metallic": 0.25,
        "roughness": 0.35,
        "detail": (0.95, 0.95, 0.95, 1.0),
        "detail_metallic": 0.10,
        "detail_roughness": 0.30,
        "engine": (0.20, 0.70, 1.0, 1.0),
        "canopy": (0.05, 0.08, 0.12, 1.0),
    },
    # Elite Logo: Heraldic gold wings, midnight navy plaque, polished gold 3D lettering
    "logo": {
        "hull": (0.95, 0.80, 0.25, 1.0),
        "metallic": 0.95,
        "roughness": 0.15,
        "detail": (0.08, 0.10, 0.16, 1.0),
        "detail_metallic": 0.50,
        "detail_roughness": 0.30,
        "lettering": (1.0, 0.88, 0.35, 1.0),
        "engine": (0.0, 0.0, 0.0, 1.0),
        "canopy": (0.05, 0.05, 0.05, 1.0),
    },
}

# Ship ID to Shipyard Palette Theme Mapping
SHIP_THEMES = {
    # Faulcon DeLacy Multi-Purpose Classics
    "cobra_mk_3": "faulcon_delacy",
    "cobra_mk_1": "faulcon_delacy",
    "python": "faulcon_delacy",
    "anaconda": "faulcon_delacy",
    "sidewinder": "faulcon_delacy",
    "adder": "faulcon_delacy",
    "gecko": "faulcon_delacy",
    # Faulcon DeLacy Outlaws / Raiders
    "cobra_mk_3_p": "faulcon_delacy_pirate",
    "python_p": "faulcon_delacy_pirate",
    "krait": "faulcon_delacy_pirate",
    # Zorgon Peterson High-Speed & Luxury Interceptors
    "fer_de_lance": "zorgon_peterson",
    "mamba": "zorgon_peterson",
    # Gutamaya (The Empire)
    "cougar": "gutamaya",
    # Saud Kruger Luxury Yachts & Transports
    "moray": "saud_kruger",
    "shuttle": "saud_kruger",
    # Lakon Spaceways Heavy Freighters & Miners
    "transporter": "lakon_spaceways",
    "worm": "lakon_spaceways",
    "boa": "lakon_spaceways",
    # Core Dynamics Tactical & Military
    "asp_mk_2": "core_dynamics",
    # System Authority Police
    "viper": "system_authority",
    # The Dark Wheel & Secret Missions
    "constrictor": "dark_wheel",
    "logo": "logo",
    # Thargoids
    "thargoid": "thargoid",
    "thargon": "thargoid",
    # Space Stations
    "coriolis": "station",
    "dodo": "station",
    "rock_hermit": "rock_hermit",
    # Minerals, Cargo & Ordnance
    "asteroid": "mineral",
    "boulder": "mineral",
    "splinter": "plate",
    "canister": "cargo",
    "plate": "plate",
    "missile": "missile",
    "escape_pod": "escape_pod",
}


def create_pbr_material(name: str, base_color, metallic: float, roughness: float,
                       albedo_path: Path = None, normal_path: Path = None,
                       roughness_path: Path = None, emission_path: Path = None) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    nodes = mat.node_tree.nodes
    nodes.clear()
    links = mat.node_tree.links

    bsdf = nodes.new(type="ShaderNodeBsdfPrincipled")
    bsdf.location = (0, 0)
    bsdf.inputs["Base Color"].default_value = base_color
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness

    out = nodes.new(type="ShaderNodeOutputMaterial")
    out.location = (600, 0)
    links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    if albedo_path and albedo_path.exists():
        img = bpy.data.images.load(str(albedo_path))
        tex_col = nodes.new(type="ShaderNodeTexImage")
        tex_col.image = img
        tex_col.location = (-400, 200)
        links.new(tex_col.outputs["Color"], bsdf.inputs["Base Color"])

    if normal_path and normal_path.exists():
        img_norm = bpy.data.images.load(str(normal_path))
        img_norm.colorspace_settings.name = "Non-Color"
        tex_norm = nodes.new(type="ShaderNodeTexImage")
        tex_norm.image = img_norm
        tex_norm.location = (-400, -200)
        norm_node = nodes.new(type="ShaderNodeNormalMap")
        norm_node.location = (-150, -200)
        links.new(tex_norm.outputs["Color"], norm_node.inputs["Color"])
        links.new(norm_node.outputs["Normal"], bsdf.inputs["Normal"])

    if roughness_path and roughness_path.exists():
        img_rough = bpy.data.images.load(str(roughness_path))
        img_rough.colorspace_settings.name = "Non-Color"
        tex_rough = nodes.new(type="ShaderNodeTexImage")
        tex_rough.image = img_rough
        tex_rough.location = (-400, 0)
        links.new(tex_rough.outputs["Color"], bsdf.inputs["Roughness"])

    if emission_path and emission_path.exists():
        img_emit = bpy.data.images.load(str(emission_path))
        tex_emit = nodes.new(type="ShaderNodeTexImage")
        tex_emit.image = img_emit
        tex_emit.location = (-400, -400)
        links.new(tex_emit.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = 3.0

    return mat


def create_emission_material(name: str, color, strength: float = 3.0) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    nodes = mat.node_tree.nodes
    nodes.clear()
    emission = nodes.new(type="ShaderNodeEmission")
    emission.location = (0, 0)
    emission.inputs["Color"].default_value = color
    emission.inputs["Strength"].default_value = strength
    out = nodes.new(type="ShaderNodeOutputMaterial")
    out.location = (300, 0)
    mat.node_tree.links.new(emission.outputs["Emission"], out.inputs["Surface"])
    return mat


def get_cycles_from_edges(edges):
    adj = {}
    for v1, v2 in edges:
        adj.setdefault(v1, []).append(v2)
        adj.setdefault(v2, []).append(v1)
    
    visited = set()
    cycles = []
    for v1, v2 in edges:
        edge = tuple(sorted((v1, v2)))
        if edge in visited:
            continue
        stack = [(v2, [v1, v2])]
        found_cycle = None
        while stack:
            curr, path = stack.pop()
            for nxt in adj.get(curr, []):
                if nxt == path[-2]:
                    continue
                if nxt == v1:
                    found_cycle = path
                    break
                if nxt not in path:
                    stack.append((nxt, path + [nxt]))
            if found_cycle:
                break
        if found_cycle and len(found_cycle) >= 3:
            for i in range(len(found_cycle)):
                a, b = found_cycle[i], found_cycle[(i+1)%len(found_cycle)]
                visited.add(tuple(sorted((a, b))))
            cycles.append(found_cycle)
    return cycles


def add_spike(verts, face_entries, v_base_idx: int, v_tip_idx: int, mat_idx: int, radius: float = 0.25):
    """Extrudes an open needle edge into a 4-sided tapered 3D pyramid spike."""
    b = Vector(verts[v_base_idx])
    t = Vector(verts[v_tip_idx])
    d = t - b
    length = d.length
    if length < 1e-4:
        return
    d_norm = d.normalized()
    ref = Vector((0, 0, 1)) if abs(d_norm.z) < 0.9 else Vector((1, 0, 0))
    p1 = d_norm.cross(ref).normalized()
    p2 = d_norm.cross(p1)

    b0 = b + radius * p1
    b1 = b + radius * p2
    b2 = b - radius * p1
    b3 = b - radius * p2

    idx_start = len(verts)
    verts.extend([
        (b0.x, b0.y, b0.z),
        (b1.x, b1.y, b1.z),
        (b2.x, b2.y, b2.z),
        (b3.x, b3.y, b3.z),
    ])

    face_entries.append(([idx_start, idx_start + 1, v_tip_idx], mat_idx))
    face_entries.append(([idx_start + 1, idx_start + 2, v_tip_idx], mat_idx))
    face_entries.append(([idx_start + 2, idx_start + 3, v_tip_idx], mat_idx))
    face_entries.append(([idx_start + 3, idx_start, v_tip_idx], mat_idx))
    face_entries.append(([idx_start + 3, idx_start + 2, idx_start + 1, idx_start], mat_idx))


def add_strake_rib(verts, face_entries, v1_idx: int, v2_idx: int, normal_vec: Vector, mat_idx: int, width: float = 0.25, height: float = 0.08):
    """Extrudes an open line segment on a hull face into a 3D rectangular panel strake/rib."""
    p1 = Vector(verts[v1_idx])
    p2 = Vector(verts[v2_idx])
    d = p2 - p1
    length = d.length
    if length < 1e-4:
        return
    d_norm = d.normalized()
    n_norm = normal_vec.normalized()
    # Lateral vector on surface
    lat = d_norm.cross(n_norm).normalized() * (width * 0.5)
    up = n_norm * height

    # 4 top vertices and 4 base vertices
    t0 = p1 - lat + up
    t1 = p1 + lat + up
    t2 = p2 + lat + up
    t3 = p2 - lat + up

    b0 = p1 - lat
    b1 = p1 + lat
    b2 = p2 + lat
    b3 = p2 - lat

    s = len(verts)
    verts.extend([
        (t0.x, t0.y, t0.z), (t1.x, t1.y, t1.z), (t2.x, t2.y, t2.z), (t3.x, t3.y, t3.z),
        (b0.x, b0.y, b0.z), (b1.x, b1.y, b1.z), (b2.x, b2.y, b2.z), (b3.x, b3.y, b3.z)
    ])

    face_entries.append(([s, s+1, s+2, s+3], mat_idx))       # Top
    face_entries.append(([s, s+3, s+7, s+4], mat_idx))       # Left
    face_entries.append(([s+1, s, s+4, s+5], mat_idx))       # End 1
    face_entries.append(([s+2, s+1, s+5, s+6], mat_idx))     # Right
    face_entries.append(([s+3, s+2, s+6, s+7], mat_idx))     # End 2


def add_logo_letter_stroke(verts, face_entries, p1_vec: Vector, p2_vec: Vector, mat_idx: int, thickness: float = 0.22, depth: float = 0.18):
    """Extrudes a 2D stroke segment on the front of the logo plaque into a raised 3D metallic bar."""
    d = p2_vec - p1_vec
    length = d.length
    if length < 1e-4:
        return
    d_norm = d.normalized()
    n_norm = Vector((0.0, -1.0, 0.0))
    lat = d_norm.cross(n_norm).normalized() * (thickness * 0.5)
    out = n_norm * depth

    t0 = p1_vec - lat + out
    t1 = p1_vec + lat + out
    t2 = p2_vec + lat + out
    t3 = p2_vec - lat + out

    b0 = p1_vec - lat
    b1 = p1_vec + lat
    b2 = p2_vec + lat
    b3 = p2_vec - lat

    s = len(verts)
    verts.extend([
        (t0.x, t0.y, t0.z), (t1.x, t1.y, t1.z), (t2.x, t2.y, t2.z), (t3.x, t3.y, t3.z),
        (b0.x, b0.y, b0.z), (b1.x, b1.y, b1.z), (b2.x, b2.y, b2.z), (b3.x, b3.y, b3.z)
    ])

    face_entries.append(([s, s+1, s+2, s+3], mat_idx))       # Front
    face_entries.append(([s, s+3, s+7, s+4], mat_idx))       # Side 1
    face_entries.append(([s+1, s, s+4, s+5], mat_idx))       # Cap 1
    face_entries.append(([s+2, s+1, s+5, s+6], mat_idx))     # Side 2
    face_entries.append(([s+3, s+2, s+6, s+7], mat_idx))     # Cap 2


def add_box(verts, face_entries, center: Vector, size: Vector, mat_idx: int):
    """Adds a 3D axis-aligned cuboid centered at center with dimensions size."""
    hx, hy, hz = size.x * 0.5, size.y * 0.5, size.z * 0.5
    s = len(verts)
    verts.extend([
        (center.x - hx, center.y - hy, center.z - hz),
        (center.x + hx, center.y - hy, center.z - hz),
        (center.x + hx, center.y + hy, center.z - hz),
        (center.x - hx, center.y + hy, center.z - hz),
        (center.x - hx, center.y - hy, center.z + hz),
        (center.x + hx, center.y - hy, center.z + hz),
        (center.x + hx, center.y + hy, center.z + hz),
        (center.x - hx, center.y + hy, center.z + hz),
    ])
    face_entries.append(([s+0, s+3, s+2, s+1], mat_idx)) # -Z
    face_entries.append(([s+4, s+5, s+6, s+7], mat_idx)) # +Z
    face_entries.append(([s+0, s+1, s+5, s+4], mat_idx)) # -Y
    face_entries.append(([s+2, s+3, s+7, s+6], mat_idx)) # +Y
    face_entries.append(([s+0, s+4, s+7, s+3], mat_idx)) # -X
    face_entries.append(([s+1, s+2, s+6, s+5], mat_idx)) # +X


def add_cylinder(verts, face_entries, start_p: Vector, end_p: Vector, radius: float, segments: int, mat_idx: int, cap_start: bool = True, cap_end: bool = True):
    """Adds a cylinder between start_p and end_p with given radius and segment count."""
    axis = end_p - start_p
    length = axis.length
    if length < 1e-4:
        return
    axis_n = axis.normalized()
    ref = Vector((0, 0, 1)) if abs(axis_n.z) < 0.9 else Vector((1, 0, 0))
    r1 = axis_n.cross(ref).normalized() * radius
    r2 = axis_n.cross(r1).normalized() * radius

    start_indices = []
    end_indices = []
    for i in range(segments):
        angle = 2.0 * math.pi * i / segments
        ca = math.cos(angle)
        sa = math.sin(angle)
        rad_v = ca * r1 + sa * r2
        p_start = start_p + rad_v
        p_end = end_p + rad_v
        start_indices.append(len(verts))
        verts.append((p_start.x, p_start.y, p_start.z))
        end_indices.append(len(verts))
        verts.append((p_end.x, p_end.y, p_end.z))

    for i in range(segments):
        i_next = (i + 1) % segments
        face_entries.append(([start_indices[i], start_indices[i_next], end_indices[i_next], end_indices[i]], mat_idx))

    if cap_start:
        face_entries.append((list(reversed(start_indices)), mat_idx))
    if cap_end:
        face_entries.append((end_indices, mat_idx))


def add_thruster_nozzle(verts, face_entries, base_center: Vector, axis: Vector, outer_radius: float, inner_radius: float, depth: float, segments: int, mat_casing: int, mat_glow: int):
    """Generates a detailed thruster bell nozzle pointing along axis with an interior glowing core."""
    axis_n = axis.normalized()
    mouth_center = base_center + axis_n * depth
    ref = Vector((0, 0, 1)) if abs(axis_n.z) < 0.9 else Vector((1, 0, 0))
    r1 = axis_n.cross(ref).normalized()
    r2 = axis_n.cross(r1).normalized()

    base_outer_idx = []
    mouth_outer_idx = []
    mouth_inner_idx = []
    glow_disc_idx = []

    for i in range(segments):
        angle = 2.0 * math.pi * i / segments
        ca = math.cos(angle)
        sa = math.sin(angle)
        rad_dir = ca * r1 + sa * r2

        p_bo = base_center + rad_dir * (outer_radius * 0.85)
        p_mo = mouth_center + rad_dir * outer_radius
        p_mi = mouth_center + rad_dir * inner_radius
        p_gd = base_center + rad_dir * (inner_radius * 0.80) + axis_n * (depth * 0.15)

        base_outer_idx.append(len(verts))
        verts.append((p_bo.x, p_bo.y, p_bo.z))
        mouth_outer_idx.append(len(verts))
        verts.append((p_mo.x, p_mo.y, p_mo.z))
        mouth_inner_idx.append(len(verts))
        verts.append((p_mi.x, p_mi.y, p_mi.z))
        glow_disc_idx.append(len(verts))
        verts.append((p_gd.x, p_gd.y, p_gd.z))

    for i in range(segments):
        i_next = (i + 1) % segments
        # Outer casing wall
        face_entries.append(([base_outer_idx[i], base_outer_idx[i_next], mouth_outer_idx[i_next], mouth_outer_idx[i]], mat_casing))
        # Mouth lip rim
        face_entries.append(([mouth_outer_idx[i], mouth_outer_idx[i_next], mouth_inner_idx[i_next], mouth_inner_idx[i]], mat_casing))
        # Interior nozzle throat wall
        face_entries.append(([mouth_inner_idx[i], mouth_inner_idx[i_next], glow_disc_idx[i_next], glow_disc_idx[i]], mat_casing))

    # Glowing emitter core disc inside nozzle
    face_entries.append((glow_disc_idx, mat_glow))
    # Base casing cap
    face_entries.append((list(reversed(base_outer_idx)), mat_casing))


def add_triangular_exhaust_cowl(verts, face_entries, tri_v_indices, depth=0.6, scale_outer=1.15, scale_inner=0.88):
    """Builds a solid triangular exhaust nozzle cowl over a triangular engine facet."""
    pts = [Vector(verts[vi]) for vi in tri_v_indices]
    c = (pts[0] + pts[1] + pts[2]) / 3.0

    # Normal of triangle pointing rearward (along -Y)
    edge1 = pts[1] - pts[0]
    edge2 = pts[2] - pts[0]
    n = edge1.cross(edge2).normalized()
    if n.y > 0:
        n = -n
        pts = [pts[0], pts[2], pts[1]]

    # Rim at the hull surface (scale_outer)
    base_outer = []
    for p in pts:
        op = c + (p - c) * scale_outer
        base_outer.append(len(verts))
        verts.append((op.x, op.y, op.z))

    # Extruded tip rim rearward along normal n
    tip_outer = []
    tip_inner = []
    for p in pts:
        op = c + (p - c) * scale_outer + n * depth
        ip = c + (p - c) * scale_inner + n * depth
        tip_outer.append(len(verts))
        verts.append((op.x, op.y, op.z))
        tip_inner.append(len(verts))
        verts.append((ip.x, ip.y, ip.z))

    # Side outer faces (Mat_Detail)
    for i in range(3):
        i_next = (i + 1) % 3
        face_entries.append(([base_outer[i], base_outer[i_next], tip_outer[i_next], tip_outer[i]], 6))

    # Tip end rim (Mat_Detail)
    for i in range(3):
        i_next = (i + 1) % 3
        face_entries.append(([tip_outer[i], tip_outer[i_next], tip_inner[i_next], tip_inner[i]], 6))

    # Inner cowl walls back to hull (Mat_Detail)
    base_inner = []
    for p in pts:
        ip = c + (p - c) * scale_inner
        base_inner.append(len(verts))
        verts.append((ip.x, ip.y, ip.z))
    for i in range(3):
        i_next = (i + 1) % 3
        face_entries.append(([tip_inner[i_next], tip_inner[i], base_inner[i], base_inner[i_next]], 6))


def add_quad_exhaust_cowl(verts, face_entries, quad_v_indices, depth=1.2, scale_outer=1.12, scale_inner=0.88):
    """Builds a solid 4-sided rectangular/square exhaust cowl over a rectangular engine facet."""
    pts = [Vector(verts[vi]) for vi in quad_v_indices]
    c = (pts[0] + pts[1] + pts[2] + pts[3]) * 0.25

    # Compute normal pointing rearward (-Y)
    edge1 = pts[1] - pts[0]
    edge2 = pts[2] - pts[0]
    n = edge1.cross(edge2).normalized()
    if n.y > 0:
        n = -n
        pts = list(reversed(pts))

    # Hull base outer ring
    base_outer = []
    for p in pts:
        op = c + (p - c) * scale_outer
        base_outer.append(len(verts))
        verts.append((op.x, op.y, op.z))

    # Extruded tip rim rearward along normal n
    tip_outer = []
    tip_inner = []
    for p in pts:
        op = c + (p - c) * scale_outer + n * depth
        ip = c + (p - c) * scale_inner + n * depth
        tip_outer.append(len(verts))
        verts.append((op.x, op.y, op.z))
        tip_inner.append(len(verts))
        verts.append((ip.x, ip.y, ip.z))

    # Side outer faces (Mat_Detail, slot 6)
    for i in range(4):
        i_next = (i + 1) % 4
        face_entries.append(([base_outer[i], base_outer[i_next], tip_outer[i_next], tip_outer[i]], 6))

    # Tip end rim (Mat_Detail, slot 6)
    for i in range(4):
        i_next = (i + 1) % 4
        face_entries.append(([tip_outer[i], tip_outer[i_next], tip_inner[i_next], tip_inner[i]], 6))

    # Inner cowl walls back to hull (Mat_Detail, slot 6)
    base_inner = []
    for p in pts:
        ip = c + (p - c) * scale_inner
        base_inner.append(len(verts))
        verts.append((ip.x, ip.y, ip.z))
    for i in range(4):
        i_next = (i + 1) % 4
        face_entries.append(([tip_inner[i_next], tip_inner[i], base_inner[i], base_inner[i_next]], 6))


def add_antenna_fin(verts, face_entries, root_p: Vector, tip_p: Vector, fin_width: float, thickness: float, mat_idx: int):
    """Adds a thin tapered aerodynamic sensor / antenna fin."""
    d = tip_p - root_p
    d_norm = d.normalized()
    ref = Vector((0, 1, 0)) if abs(d_norm.y) < 0.9 else Vector((1, 0, 0))
    lat = d_norm.cross(ref).normalized() * (thickness * 0.5)
    fwd = d_norm * (fin_width * 0.5)

    p0 = root_p - fwd - lat
    p1 = root_p + fwd - lat
    p2 = tip_p + (fwd * 0.35) - lat
    p3 = tip_p - (fwd * 0.35) - lat

    p4 = root_p - fwd + lat
    p5 = root_p + fwd + lat
    p6 = tip_p + (fwd * 0.35) + lat
    p7 = tip_p - (fwd * 0.35) + lat

    s = len(verts)
    verts.extend([
        (p0.x, p0.y, p0.z), (p1.x, p1.y, p1.z), (p2.x, p2.y, p2.z), (p3.x, p3.y, p3.z),
        (p4.x, p4.y, p4.z), (p5.x, p5.y, p5.z), (p6.x, p6.y, p6.z), (p7.x, p7.y, p7.z)
    ])

    face_entries.append(([s+0, s+1, s+2, s+3], mat_idx)) # Side 1
    face_entries.append(([s+7, s+6, s+5, s+4], mat_idx)) # Side 2
    face_entries.append(([s+1, s+5, s+6, s+2], mat_idx)) # Leading edge
    face_entries.append(([s+3, s+2, s+6, s+7], mat_idx)) # Tip cap
    face_entries.append(([s+0, s+3, s+7, s+4], mat_idx)) # Trailing edge


def add_canopy_bridge(verts, face_entries, front_c: Vector, rear_c: Vector, front_hw: float, rear_hw: float, normal_dir: Vector, mat_canopy: int, mat_frame: int):
    """Adds a raised faceted cockpit canopy with tinted glass, structural perimeter frame, and center mullion."""
    n = normal_dir.normalized()
    g_elev = n * 0.08
    f_elev = n * 0.16
    f_thick = 0.22

    # Glass vertices
    g0 = front_c + Vector((-front_hw, 0.0, 0.0)) + g_elev
    g1 = front_c + Vector((front_hw, 0.0, 0.0)) + g_elev
    g2 = rear_c + Vector((rear_hw, 0.0, 0.0)) + g_elev
    g3 = rear_c + Vector((-rear_hw, 0.0, 0.0)) + g_elev

    # Outer frame vertices
    f0 = front_c + Vector((-front_hw - f_thick, 0.0, 0.0)) + f_elev
    f1 = front_c + Vector((front_hw + f_thick, 0.0, 0.0)) + f_elev
    f2 = rear_c + Vector((rear_hw + f_thick, 0.0, 0.0)) + f_elev
    f3 = rear_c + Vector((-rear_hw - f_thick, 0.0, 0.0)) + f_elev

    s = len(verts)
    verts.extend([
        (g0.x, g0.y, g0.z), (g1.x, g1.y, g1.z), (g2.x, g2.y, g2.z), (g3.x, g3.y, g3.z),
        (f0.x, f0.y, f0.z), (f1.x, f1.y, f1.z), (f2.x, f2.y, f2.z), (f3.x, f3.y, f3.z)
    ])

    # Canopy Glass facet (Mat_Canopy)
    face_entries.append(([s+0, s+1, s+2, s+3], mat_canopy))

    # Outer frame bevel collar (Mat_Detail)
    face_entries.append(([s+4, s+5, s+1, s+0], mat_frame)) # Front bevel
    face_entries.append(([s+5, s+6, s+2, s+1], mat_frame)) # Right bevel
    face_entries.append(([s+6, s+7, s+3, s+2], mat_frame)) # Rear bevel
    face_entries.append(([s+7, s+4, s+0, s+3], mat_frame)) # Left bevel

    # Centerline structural mullion dividing left and right viewports
    add_box(verts, face_entries, center=(front_c + rear_c) * 0.5 + n * 0.12, size=Vector((0.24, (rear_c - front_c).length, 0.14)), mat_idx=mat_frame)


def add_cobra_details(verts, face_entries, ship_id: str):
    """Batch 1: Procedural hard-surface detailing for Cobra Mk III & Cobra Mk III Prototype."""
    # 1. Forward Cockpit Bridge & Armored Canopy
    n_slope = Vector((0.0, 0.4472, 0.8944))
    add_canopy_bridge(
        verts, face_entries,
        front_c=Vector((0.0, 16.2, 1.4)),
        rear_c=Vector((0.0, 11.6, 3.7)),
        front_hw=2.6,
        rear_hw=3.6,
        normal_dir=n_slope,
        mat_canopy=3,
        mat_frame=6
    )

    # 2. Underside Cargo Scoop & Heavy Bay Doors (Positioned cleanly on ventral hull at Z=-3.88)
    add_box(verts, face_entries, center=Vector((0.0, 0.5, -3.88)), size=Vector((7.8, 9.2, 0.35)), mat_idx=6)
    for y_grill in [2.8, 0.5, -1.8]:
        add_box(verts, face_entries, center=Vector((0.0, y_grill, -3.80)), size=Vector((6.4, 0.45, 0.22)), mat_idx=6)
    # Hydraulic hinge rail brackets flanking scoop
    add_box(verts, face_entries, center=Vector((-4.0, 0.5, -3.85)), size=Vector((0.35, 8.4, 0.25)), mat_idx=6)
    add_box(verts, face_entries, center=Vector((4.0, 0.5, -3.85)), size=Vector((0.35, 8.4, 0.25)), mat_idx=6)

    # 3. Rear Engine Bay Twin Square Ion Thruster Cowls over the glowing engine squares
    add_quad_exhaust_cowl(verts, face_entries, [12, 13, 18, 19], depth=1.4, scale_outer=1.12, scale_inner=0.88)
    add_quad_exhaust_cowl(verts, face_entries, [14, 15, 16, 17], depth=1.4, scale_outer=1.12, scale_inner=0.88)
    add_cylinder(verts, face_entries, Vector((-2.0, -10.5, -0.5)), Vector((2.0, -10.5, -0.5)), radius=0.20, segments=6, mat_idx=6)

    # 4. Wingtip Attitude RCS Blocks (Left at X=-32, Right at X=+32)
    add_box(verts, face_entries, center=Vector((-31.5, -9.8, -1.8)), size=Vector((1.2, 1.2, 0.8)), mat_idx=6)
    add_box(verts, face_entries, center=Vector((31.5, -9.8, -1.8)), size=Vector((1.2, 1.2, 0.8)), mat_idx=6)

    # 5. Under-Wing Missile Launch Guide Rails
    add_box(verts, face_entries, center=Vector((-14.0, 1.5, -1.2)), size=Vector((0.45, 3.8, 0.35)), mat_idx=6)
    add_box(verts, face_entries, center=Vector((14.0, 1.5, -1.2)), size=Vector((0.45, 3.8, 0.35)), mat_idx=6)


def add_viper_details(verts, face_entries):
    """Batch 1: Procedural hard-surface detailing for Viper (System Authority Police Interceptor)."""
    # 1. Twin Triangular Exhaust Cowls over the canonical glowing engine triangles ([9, 12, 13] and [10, 11, 14])
    add_triangular_exhaust_cowl(verts, face_entries, [9, 12, 13], depth=0.8, scale_outer=1.12, scale_inner=0.88)
    add_triangular_exhaust_cowl(verts, face_entries, [10, 11, 14], depth=0.8, scale_outer=1.12, scale_inner=0.88)

    # 2. Dorsal Spine Swept Antenna Fin
    add_antenna_fin(verts, face_entries, root_p=Vector((0.0, -0.5, 4.0)), tip_p=Vector((0.0, -2.8, 5.8)), fin_width=2.2, thickness=0.18, mat_idx=6)

    # 3. Twin Military Laser Cannon Barrels on Upper Flanks
    add_cylinder(verts, face_entries, Vector((-2.2, 6.0, 2.6)), Vector((-2.2, 14.5, 1.2)), radius=0.18, segments=6, mat_idx=6)
    add_cylinder(verts, face_entries, Vector((2.2, 6.0, 2.6)), Vector((2.2, 14.5, 1.2)), radius=0.18, segments=6, mat_idx=6)


def add_canister_details(verts, face_entries):
    """Batch 1: Procedural hard-surface detailing for Cargo Canister."""
    # 1. Single flat latch element on the flat bottom face (Face 3 at Z = -3.25)
    add_box(verts, face_entries, center=Vector((0.0, 0.0, -3.3)), size=Vector((2.2, 2.2, 0.1)), mat_idx=6)

    # 2. Pentagonal end caps matching vertices 0..4 (at X = +6.0) and 5..9 (at X = -6.0)
    # End cap at X = +6.0
    v_end_pos = [verts[i] for i in range(5)]
    c_pos = Vector((6.0, sum(v[1] for v in v_end_pos) / 5.0, sum(v[2] for v in v_end_pos) / 5.0))
    inset_pos_base = []
    inset_pos_tip = []
    for v in v_end_pos:
        v_vec = Vector(v)
        inset_v = c_pos + (v_vec - c_pos) * 0.85
        inset_pos_base.append(len(verts))
        verts.append((6.0, inset_v.y, inset_v.z))
        inset_pos_tip.append(len(verts))
        verts.append((6.15, inset_v.y, inset_v.z))
    # Cap face
    face_entries.append((inset_pos_tip, 6))
    # Side rims
    for i in range(5):
        i_next = (i + 1) % 5
        face_entries.append(([inset_pos_base[i], inset_pos_base[i_next], inset_pos_tip[i_next], inset_pos_tip[i]], 6))

    # End cap at X = -6.0
    v_end_neg = [verts[i + 5] for i in range(5)]
    c_neg = Vector((-6.0, sum(v[1] for v in v_end_neg) / 5.0, sum(v[2] for v in v_end_neg) / 5.0))
    inset_neg_base = []
    inset_neg_tip = []
    for v in v_end_neg:
        v_vec = Vector(v)
        inset_v = c_neg + (v_vec - c_neg) * 0.85
        inset_neg_base.append(len(verts))
        verts.append((-6.0, inset_v.y, inset_v.z))
        inset_neg_tip.append(len(verts))
        verts.append((-6.15, inset_v.y, inset_v.z))
    # Cap face (reverse winding for outward normal pointing -X)
    face_entries.append((list(reversed(inset_neg_tip)), 6))
    # Side rims
    for i in range(5):
        i_next = (i + 1) % 5
        face_entries.append(([inset_neg_base[i_next], inset_neg_base[i], inset_neg_tip[i], inset_neg_tip[i_next]], 6))


def add_fin_tri(verts, face_entries, v1_idx: int, v2_idx: int, v3_idx: int, thickness: float, mat_idx: int):
    """Extrudes a planar triangular fin into a solid manifold 3D prism."""
    p1 = Vector(verts[v1_idx])
    p2 = Vector(verts[v2_idx])
    p3 = Vector(verts[v3_idx])
    n = (p2 - p1).cross(p3 - p1).normalized() * (thickness * 0.5)
    s = len(verts)
    verts.extend([
        (p1.x + n.x, p1.y + n.y, p1.z + n.z),
        (p2.x + n.x, p2.y + n.y, p2.z + n.z),
        (p3.x + n.x, p3.y + n.y, p3.z + n.z),
        (p1.x - n.x, p1.y - n.y, p1.z - n.z),
        (p2.x - n.x, p2.y - n.y, p2.z - n.z),
        (p3.x - n.x, p3.y - n.y, p3.z - n.z),
    ])
    face_entries.append(([s+0, s+1, s+2], mat_idx)) # Side A
    face_entries.append(([s+5, s+4, s+3], mat_idx)) # Side B
    face_entries.append(([s+0, s+3, s+4, s+1], mat_idx)) # Rim 1
    face_entries.append(([s+1, s+4, s+5, s+2], mat_idx)) # Rim 2
    face_entries.append(([s+2, s+5, s+3, s+0], mat_idx)) # Rim 3


def add_missile_details(verts, face_entries):
    """Batch 1: Procedural hard-surface detailing for Guided Missile."""
    # 4 Solid 3D triangular stabilizer fins attached to fuselage
    add_fin_tri(verts, face_entries, 5, 9, 15, thickness=0.06, mat_idx=6)
    add_fin_tri(verts, face_entries, 7, 11, 14, thickness=0.06, mat_idx=6)
    add_fin_tri(verts, face_entries, 6, 10, 16, thickness=0.06, mat_idx=6)
    add_fin_tri(verts, face_entries, 8, 12, 13, thickness=0.06, mat_idx=6)

    # 1. Optical Seeker Dome / Guidance Cap at Nose
    add_cylinder(verts, face_entries, Vector((0.0, 15.0, 0.0)), Vector((0.0, 16.8, 0.0)), radius=0.6, segments=8, mat_idx=3, cap_start=False, cap_end=True)
    add_cylinder(verts, face_entries, Vector((0.0, 14.6, 0.0)), Vector((0.0, 15.1, 0.0)), radius=0.8, segments=8, mat_idx=6)

    # 2. Rear Rocket Bell Exhaust Nozzle
    add_thruster_nozzle(verts, face_entries, base_center=Vector((0.0, -10.8, 0.0)), axis=Vector((0.0, -1.0, 0.0)), outer_radius=1.35, inner_radius=1.05, depth=1.5, segments=8, mat_casing=6, mat_glow=2)

    # 3. Fuselage Umbilical Connector Rail along Belly
    add_box(verts, face_entries, center=Vector((0.0, 0.0, -2.1)), size=Vector((0.35, 12.0, 0.25)), mat_idx=6)


def add_anaconda_details(verts, face_entries):
    """Batch 2: Sleek Heavy Cruiser detailing for Anaconda."""
    # Rear twin heavy propulsion thruster nozzles flush at the rearmost transom (Y = -14.2)
    for x_off in [-3.6, 3.6]:
        add_thruster_nozzle(verts, face_entries, base_center=Vector((x_off, -14.2, 3.2)), axis=Vector((0.0, -1.0, 0.0)), outer_radius=2.2, inner_radius=1.7, depth=1.8, segments=10, mat_casing=6, mat_glow=2)



def add_python_details(verts, face_entries, ship_id: str):
    """Batch 2: Medium-Heavy Freighter detailing for Python & Python Pirate."""
    # Rear twin thruster nozzles inside the rear diamond face at Y = -28.0
    for x_off in [-3.5, 3.5]:
        add_thruster_nozzle(verts, face_entries, base_center=Vector((x_off, -28.0, 0.0)), axis=Vector((0.0, -1.0, 0.0)), outer_radius=1.8, inner_radius=1.35, depth=1.6, segments=8, mat_casing=6, mat_glow=2)


def add_boa_details(verts, face_entries):
    """Batch 2: Lakon Spaceways Heavy Freighter detailing for Boa."""
    # Single heavy industrial thruster nozzle flush within rear transom triangle at Y = -26.75
    add_thruster_nozzle(verts, face_entries, base_center=Vector((0.0, -26.75, -0.92)), axis=Vector((0.0, -1.0, 0.0)), outer_radius=1.6, inner_radius=1.2, depth=1.4, segments=8, mat_casing=6, mat_glow=2)


def add_transporter_details(verts, face_entries):
    """Batch 2: Utility transport detailing for Transporter."""
    # Rear Propulsion Bells at Y = -6.5
    for x_off in [-3.5, 3.5]:
        add_thruster_nozzle(verts, face_entries, base_center=Vector((x_off, -6.5, 0.2)), axis=Vector((0.0, -1.0, 0.0)), outer_radius=1.3, inner_radius=1.0, depth=1.2, segments=6, mat_casing=6, mat_glow=2)


def add_rock_hermit_details(verts, face_entries):
    """Batch 2: Excavated Pirate Asteroid Station detailing for Rock Hermit."""
    # 1. Front Excavated Docking Cavern Mouth & Chamber
    add_box(verts, face_entries, center=Vector((0.0, 17.2, 0.0)), size=Vector((12.0, 1.2, 7.0)), mat_idx=6)
    add_box(verts, face_entries, center=Vector((0.0, 14.0, 0.0)), size=Vector((11.0, 6.0, 6.0)), mat_idx=1)

    # 2. Runway landing light guides flanking entrance
    add_cylinder(verts, face_entries, Vector((-6.0, 17.0, -3.2)), Vector((-6.0, 17.0, 3.2)), radius=0.2, segments=4, mat_idx=4)
    add_cylinder(verts, face_entries, Vector((6.0, 17.0, -3.2)), Vector((6.0, 17.0, 3.2)), radius=0.2, segments=4, mat_idx=4)


def add_fer_de_lance_details(verts, face_entries):
    """Batch 3: Zorgon Peterson Executive Racer detailing for Fer-de-Lance."""
    # 1. Twin Rear Ion Drive Nozzles at Y = -13.0, lowered to middle of rear transom (Z = -1.5)
    for x_off in [-1.4, 1.4]:
        add_thruster_nozzle(verts, face_entries, base_center=Vector((x_off, -13.0, -1.5)), axis=Vector((0.0, -1.0, 0.0)), outer_radius=1.1, inner_radius=0.85, depth=1.2, segments=8, mat_casing=6, mat_glow=2)

    # 2. Dorsal Telemetry Fin along Spine
    add_antenna_fin(verts, face_entries, root_p=Vector((0.0, -2.0, 4.2)), tip_p=Vector((0.0, -6.5, 6.2)), fin_width=2.4, thickness=0.18, mat_idx=6)

    # 3. Under-Nose Heavy Weapon Gimbal Mount
    add_box(verts, face_entries, center=Vector((0.0, 16.0, -2.8)), size=Vector((1.8, 4.0, 0.6)), mat_idx=6)
    add_cylinder(verts, face_entries, Vector((0.0, 14.5, -2.8)), Vector((0.0, 18.5, -2.8)), radius=0.22, segments=6, mat_idx=6)


def add_mamba_details(verts, face_entries):
    """Batch 3: High-speed racer detailing for Mamba."""
    # Rectangular Racing Engine Exhaust Cowl over the glowing engine rectangle [15, 16, 17, 18] at Y = -8.0
    add_quad_exhaust_cowl(verts, face_entries, [15, 16, 17, 18], depth=0.8, scale_outer=1.14, scale_inner=0.88)


def add_cougar_details(verts, face_entries):
    """Batch 3: Imperial Strike Craft detailing for Cougar."""
    # Twin Rectangular Rear Thruster Housing at Y = -10.0
    for x_off in [-4.5, 4.5]:
        add_thruster_nozzle(verts, face_entries, base_center=Vector((x_off, -10.0, 0.0)), axis=Vector((0.0, -1.0, 0.0)), outer_radius=1.8, inner_radius=1.4, depth=1.4, segments=8, mat_casing=6, mat_glow=2)


def add_moray_details(verts, face_entries):
    """Batch 3: Luxury Sub-Orbital Star Boat detailing for Moray."""
    pass


def add_asp_mk_2_details(verts, face_entries):
    """Batch 3: Tactical Mil-Spec Gunship detailing for Asp Mk II."""
    # 1. Single Central Heavy Thruster Nozzle at Y = -11.25 over the central glowing engine
    add_thruster_nozzle(verts, face_entries, base_center=Vector((0.0, -11.25, 0.0)), axis=Vector((0.0, -1.0, 0.0)), outer_radius=2.6, inner_radius=2.1, depth=1.5, segments=12, mat_casing=6, mat_glow=2)

    # 2. Dorsal Armored Turret & Avionics Dome
    add_cylinder(verts, face_entries, Vector((0.0, 3.0, 3.2)), Vector((0.0, 3.0, 4.2)), radius=1.6, segments=8, mat_idx=6)

    # 3. Outer Wing Hardpoint Ordnance Pylons
    for x_off in [-12.0, 12.0]:
        add_box(verts, face_entries, center=Vector((x_off, 0.0, -2.2)), size=Vector((0.5, 4.0, 0.4)), mat_idx=6)


def add_constrictor_details(verts, face_entries):
    """Batch 3: The Dark Wheel Prototype Stealth Fighter detailing for Constrictor."""
    # Rear Stealth Drive Nozzle with Crimson/Violet Glow at Y = -10.0
    add_thruster_nozzle(verts, face_entries, base_center=Vector((0.0, -10.0, 0.0)), axis=Vector((0.0, -1.0, 0.0)), outer_radius=2.6, inner_radius=2.1, depth=1.6, segments=10, mat_casing=6, mat_glow=2)


def add_sidewinder_details(verts, face_entries):
    """Batch 4: Classic Starter Scout detailing for Sidewinder."""
    # Single Square Exhaust Cowl over the central glowing engine square [6, 7, 8, 9] at Y = -7.0
    add_quad_exhaust_cowl(verts, face_entries, [6, 7, 8, 9], depth=1.0, scale_outer=1.14, scale_inner=0.88)


def add_adder_details(verts, face_entries):
    """Batch 4: Light Utility Transport detailing for Adder."""
    # 1. Rear Twin Thruster Bells at Y = -10.0
    for x_off in [-2.8, 2.8]:
        add_thruster_nozzle(verts, face_entries, base_center=Vector((x_off, -10.0, 0.0)), axis=Vector((0.0, -1.0, 0.0)), outer_radius=1.4, inner_radius=1.05, depth=1.2, segments=8, mat_casing=6, mat_glow=2)

    # 2. Top Communications Blade Antenna
    add_antenna_fin(verts, face_entries, root_p=Vector((0.0, 0.0, 1.75)), tip_p=Vector((0.0, -3.0, 2.8)), fin_width=1.8, thickness=0.12, mat_idx=6)

    # 3. Underside Utility Boarding Hatch
    add_box(verts, face_entries, center=Vector((0.0, 1.0, -1.75)), size=Vector((2.2, 3.0, 0.15)), mat_idx=6)


def add_krait_details(verts, face_entries):
    """Batch 4: Interceptor detailing for Krait."""
    # 1. Triangular Exhaust Cowls over the twin glowing engine triangles (right: 11, 12, 13; left: 14, 15, 16)
    add_triangular_exhaust_cowl(verts, face_entries, [11, 12, 13], depth=0.6, scale_outer=1.15, scale_inner=0.88)
    add_triangular_exhaust_cowl(verts, face_entries, [14, 15, 16], depth=0.6, scale_outer=1.15, scale_inner=0.88)

    # 2. Under-Wing Weapon Rails
    for x_off in [-9.0, 9.0]:
        add_box(verts, face_entries, center=Vector((x_off, 0.0, -1.2)), size=Vector((0.4, 3.5, 0.3)), mat_idx=6)


def add_gecko_details(verts, face_entries):
    """Batch 4: Light Fighter detailing for Gecko."""
    # Rear Twin Engine Nozzles at Y = -5.8
    for x_off in [-3.2, 3.2]:
        add_thruster_nozzle(verts, face_entries, base_center=Vector((x_off, -5.8, -0.5)), axis=Vector((0.0, -1.0, 0.0)), outer_radius=1.5, inner_radius=1.1, depth=1.2, segments=8, mat_casing=6, mat_glow=2)


def add_cobra_mk_1_details(verts, face_entries):
    """Batch 4: Classic Predecessor Fighter detailing for Cobra Mk I."""
    # Rear Twin Engine Nozzles at Y = -9.5
    for x_off in [-4.0, 4.0]:
        add_thruster_nozzle(verts, face_entries, base_center=Vector((x_off, -9.5, 0.0)), axis=Vector((0.0, -1.0, 0.0)), outer_radius=2.0, inner_radius=1.55, depth=1.4, segments=8, mat_casing=6, mat_glow=2)


def add_shuttle_details(verts, face_entries):
    """Batch 4: Orbital Transport detailing for Shuttle."""
    # 1. Twin Vertical Tail Stabilizers
    for x_off in [-3.0, 3.0]:
        add_antenna_fin(verts, face_entries, root_p=Vector((x_off, -2.0, 2.5)), tip_p=Vector((x_off, -6.5, 5.5)), fin_width=2.2, thickness=0.18, mat_idx=6)

    # 2. Rear Propulsion Bells
    add_thruster_nozzle(verts, face_entries, base_center=Vector((0.0, -6.8, 0.0)), axis=Vector((0.0, -1.0, 0.0)), outer_radius=1.8, inner_radius=1.4, depth=1.4, segments=8, mat_casing=6, mat_glow=2)
    for x_off in [-2.2, 2.2]:
        add_thruster_nozzle(verts, face_entries, base_center=Vector((x_off, -6.8, -1.5)), axis=Vector((0.0, -1.0, 0.0)), outer_radius=0.7, inner_radius=0.5, depth=0.8, segments=6, mat_casing=6, mat_glow=2)


def add_worm_details(verts, face_entries):
    """Batch 4: Heavy Mining Tug detailing for Worm."""
    # Rear Industrial Propulsion Bell at Y = -6.2
    add_thruster_nozzle(verts, face_entries, base_center=Vector((0.0, -6.2, 0.0)), axis=Vector((0.0, -1.0, 0.0)), outer_radius=2.2, inner_radius=1.75, depth=1.6, segments=8, mat_casing=6, mat_glow=2)


def add_escape_pod_details(verts, face_entries):
    """Batch 4: Emergency Life Pod detailing for Escape Pod."""
    # 1. Flashing Emergency Beacon Mast mounted directly on dorsal apex vertex 2 (-1.75, -3.0, 3.5)
    add_cylinder(verts, face_entries, Vector((-1.75, -3.0, 3.5)), Vector((-1.75, -3.0, 4.3)), radius=0.10, segments=6, mat_idx=6)
    add_cylinder(verts, face_entries, Vector((-1.75, -3.0, 4.3)), Vector((-1.75, -3.0, 4.7)), radius=0.18, segments=6, mat_idx=4)

    # 2. Rear Maneuvering Thruster mounted flush on Face 0 (centroid ~ (0.58, -2.0, 0.0))
    # Normal of Face 0 points roughly (0.39, -0.92, 0.0)
    add_cylinder(verts, face_entries, Vector((0.58, -2.0, 0.0)), Vector((0.58 + 0.39 * 0.6, -2.0 - 0.92 * 0.6, 0.0)), radius=0.45, segments=6, mat_idx=6)
    add_cylinder(verts, face_entries, Vector((0.58 + 0.39 * 0.5, -2.0 - 0.92 * 0.5, 0.0)), Vector((0.58 + 0.39 * 0.65, -2.0 - 0.92 * 0.65, 0.0)), radius=0.35, segments=6, mat_idx=2)


def add_thargoid_details(verts, face_entries):
    """Batch 4: Biomechanical Alien Mothership detailing for Thargoid."""
    # Central Swirling Crystalline Core / Hyperdrive focal node (Front and Rear)
    add_cylinder(verts, face_entries, Vector((7.5, 0.0, 0.0)), Vector((8.6, 0.0, 0.0)), radius=6.0, segments=8, mat_idx=4)
    add_cylinder(verts, face_entries, Vector((-5.5, 0.0, 0.0)), Vector((-6.6, 0.0, 0.0)), radius=6.0, segments=8, mat_idx=2)


def add_thargon_details(verts, face_entries):
    """Batch 4: Biomechanical Alien Drone detailing for Thargon."""
    # Rear Bioluminescent Bio-Thruster Slit
    add_box(verts, face_entries, center=Vector((0.0, -8.0, 0.0)), size=Vector((1.2, 0.4, 3.0)), mat_idx=2)


def add_mineral_details(verts, face_entries, ship_id: str):
    """Batch 4: Celestial Silicate Rock detailing for Asteroid, Boulder, Splinter."""
    pass


def add_plate_details(verts, face_entries):
    """Batch 4: Polished Ingot detailing for Alloy Plate."""
    pass



def build_ship_glb(json_path: Path):
    with open(json_path, "r", encoding="utf-8") as f:
        ship = json.load(f)

    ship_id = ship["id"]
    ship_name = ship["name"]
    out_glb_path = ASSETS_SHIPS_DIR / f"{ship_id}.glb"

    # Reset Blender Scene
    bpy.ops.wm.read_factory_settings(use_empty=True)

    # Resolve Shipyard Theme & PBR Textures
    theme_key = SHIP_THEMES.get(ship_id, "faulcon_delacy")
    theme = THEME_PALETTES.get(theme_key, THEME_PALETTES["faulcon_delacy"])
    tex_info = THEME_TEXTURES.get(theme_key, {})

    # Materials Construction
    mat_hull = create_pbr_material(
        f"Mat_{ship_id}_Hull",
        theme["hull"],
        theme["metallic"],
        theme["roughness"],
        albedo_path=tex_info.get("albedo"),
        normal_path=tex_info.get("normal"),
        roughness_path=tex_info.get("roughness"),
        emission_path=tex_info.get("emission")
    )
    mat_docking = create_pbr_material(f"Mat_{ship_id}_DockingBay", (0.015, 0.02, 0.04, 1.0), metallic=0.1, roughness=0.95)
    mat_engine = create_emission_material(f"Mat_{ship_id}_Engine", theme["engine"], strength=4.0)
    mat_canopy = create_pbr_material(f"Mat_{ship_id}_Canopy", theme.get("canopy", (0.06, 0.09, 0.14, 1.0)), metallic=0.85, roughness=0.08)
    mat_lights = create_emission_material(f"Mat_{ship_id}_LandingLights", (1.0, 0.8, 0.1, 1.0), strength=4.0)
    if ship_id == "logo":
        mat_letters = create_emission_material(f"Mat_{ship_id}_Lettering", (1.0, 0.86, 0.30, 1.0), strength=1.35)
    else:
        mat_letters = create_pbr_material(f"Mat_{ship_id}_Lettering", theme.get("lettering", (0.95, 0.85, 0.35, 1.0)), metallic=0.95, roughness=0.15)
    mat_detail = create_pbr_material(f"Mat_{ship_id}_Detail", theme["detail"], theme.get("detail_metallic", 0.40), theme.get("detail_roughness", 0.35), normal_path=tex_info.get("normal"))
    mat_wireframe = create_emission_material(f"Mat_{ship_id}_Wireframe", (0.0, 1.0, 0.4, 1.0), strength=2.0)

    scale = 0.25
    verts = []

    # Coordinate mapping:
    # Ships: BBC X -> Blender X, BBC Z -> Blender Y (Forward), BBC Y -> Blender Z (Up)
    # Elite Logo: Stands upright as an emblem: BBC X -> Blender X, BBC -Y -> Blender Y (Depth), BBC Z -> Blender Z (Height)
    is_logo = (ship_id == "logo")
    for v in ship["vertices"]:
        if is_logo:
            verts.append((v["x"] * scale, -v["y"] * scale, v["z"] * scale))
        else:
            verts.append((v["x"] * scale, v["z"] * scale, v["y"] * scale))

    # Face classification and material assignment
    # face_entries: list of (vertex_indices, material_index)
    # Slots on Hull Mesh:
    #   0: Mat_Hull
    #   1: Mat_DockingBay
    #   2: Mat_EngineGlow
    #   3: Mat_Canopy
    #   4: Mat_LandingLights
    #   5: Mat_Lettering
    #   6: Mat_Detail
    face_entries = []

    # 1. SPECIAL CASE: Elite Logo
    if is_logo:
        # Wings: loop 0..11
        wings_front = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11]
        back_offset = 1.5
        back_v_indices = []
        for i in range(12):
            v = verts[i]
            back_v_indices.append(len(verts))
            verts.append((v[0], v[1] + back_offset, v[2]))
        wings_back = list(reversed(back_v_indices))

        face_entries.append((wings_front, 0)) # Polished Gold Wings
        face_entries.append((wings_back, 0))
        for i in range(12):
            i_next = (i + 1) % 12
            face_entries.append(([i, i_next, back_v_indices[i_next], back_v_indices[i]], 0))

        # Central 3D Plaque (Midnight Blue / Navy)
        face_entries.append(([14, 15, 16, 17], 6)) # top
        face_entries.append(([14, 4, 8, 17], 6))   # front slope
        face_entries.append(([15, 16, 13, 12], 6)) # back slope
        face_entries.append(([14, 15, 12, 4], 6))  # left slope
        face_entries.append(([17, 8, 13, 16], 6))  # right slope

        # Raised 3D "ELITE" + "REIMAGINED" Letters on Plaque (edges 24..end)
        for e_idx in range(24, len(ship["edges"])):
            e = ship["edges"][e_idx]
            v1_vec = Vector(verts[e["vertex1"]])
            v2_vec = Vector(verts[e["vertex2"]])
            is_top_line = (v1_vec.z > -3.2 and v2_vec.z > -3.2)
            add_logo_letter_stroke(
                verts,
                face_entries,
                v1_vec,
                v2_vec,
                5,
                thickness=0.38 if is_top_line else 0.28,
                depth=0.25 if is_top_line else 0.22,
            )

    # 2. SPECIAL CASE: Alloy Plate (solid extruded ingot)
    elif ship_id == "plate":
        t_offset = 0.5
        top_indices = [0, 1, 2, 3]
        bot_indices = []
        for i in range(4):
            v = verts[i]
            bot_indices.append(len(verts))
            verts.append((v[0], v[1], v[2] - t_offset))
        face_entries.append((top_indices, 0))
        face_entries.append((list(reversed(bot_indices)), 0))
        for i in range(4):
            i_next = (i + 1) % 4
            face_entries.append(([top_indices[i], top_indices[i_next], bot_indices[i_next], bot_indices[i]], 0))
        add_plate_details(verts, face_entries)

    # 3. SPECIAL CASE: Space Stations (Coriolis & Dodecahedron)
    elif ship_id in ["coriolis", "dodo"]:
        # Outer hull faces (1 .. face_count - 1)
        for f_idx in range(1, ship["face_count"]):
            b_edges = [(e["vertex1"], e["vertex2"]) for e in ship["edges"] if (e["face1"] == f_idx or e["face2"] == f_idx) and e["face1"] != e["face2"]]
            cycs = get_cycles_from_edges(b_edges)
            for c in cycs:
                face_entries.append((c, 0))

        # Face 0: Annular front face with docking slot
        f0_b_edges = [(e["vertex1"], e["vertex2"]) for e in ship["edges"] if (e["face1"] == 0 or e["face2"] == 0) and e["face1"] != e["face2"]]
        f0_i_edges = [(e["vertex1"], e["vertex2"]) for e in ship["edges"] if e["face1"] == 0 and e["face2"] == 0]
        f0_inner = get_cycles_from_edges(f0_i_edges)

        # Planar annular triangulation via BMesh
        bm_temp = bmesh.new()
        bm_verts = [bm_temp.verts.new(v) for v in verts[:ship["vertex_count"]]]
        bm_vert_map = {bm_v: i for i, bm_v in enumerate(bm_verts)}
        outer_bm_edges = [bm_temp.edges.new((bm_verts[e[0]], bm_verts[e[1]])) for e in f0_b_edges]
        inner_bm_edges = [bm_temp.edges.new((bm_verts[e[0]], bm_verts[e[1]])) for e in f0_i_edges]

        fill_res = bmesh.ops.triangle_fill(bm_temp, use_beauty=True, edges=outer_bm_edges + inner_bm_edges)
        for g in fill_res.get("geom", []):
            if isinstance(g, bmesh.types.BMFace):
                poly = [bm_vert_map[v] for v in g.verts]
                if g.normal.y < 0: # Ensure outward normal along +Y
                    poly = list(reversed(poly))
                face_entries.append((poly, 0))
        bm_temp.free()

        if f0_inner:
            in_c = f0_inner[0]
            # Recessed Docking Tunnel (25m into the station along -Y)
            tunnel_depth = 25.0
            tb_indices = []
            for vi in in_c:
                v = verts[vi]
                tb_indices.append(len(verts))
                verts.append((v[0], v[1] - tunnel_depth, v[2]))

            # Tunnel walls and back portal (Mat_DockingBay, slot 1)
            for i in range(len(in_c)):
                i_next = (i + 1) % len(in_c)
                face_entries.append(([in_c[i], in_c[i_next], tb_indices[i_next], tb_indices[i]], 1))
            face_entries.append((tb_indices, 1))

            # Pulsing Landing Lights Border Frame around Entrance (Mat_LandingLights, slot 4)
            light_indices = []
            for vi in in_c:
                v = verts[vi]
                dx = 0.5 if v[0] >= 0 else -0.5
                dz = 0.5 if v[2] >= 0 else -0.5
                light_indices.append(len(verts))
                verts.append((v[0] + dx, v[1] + 0.05, v[2] + dz))

            for i in range(len(in_c)):
                i_next = (i + 1) % len(in_c)
                face_entries.append(([in_c[i], light_indices[i], light_indices[i_next], in_c[i_next]], 4))

            # --- BATCH 1 ENHANCEMENT: Station Docking Tunnel Internal Ribs & Lights ---
            y_front = verts[in_c[0]][1]
            y_back = y_front - tunnel_depth

            # 3 Internal structural ring bulkheads along 25m tunnel depth (Mat_Detail, slot 6)
            for d_offset in [6.0, 13.0, 20.0]:
                rib_outer = []
                rib_inner = []
                for vi in in_c:
                    v = verts[vi]
                    rib_outer.append(len(verts))
                    verts.append((v[0], v[1] - d_offset, v[2]))
                    cx = v[0] * 0.82
                    cz = v[2] * 0.82
                    rib_inner.append(len(verts))
                    verts.append((cx, v[1] - d_offset, cz))

                rib_outer_t = []
                rib_inner_t = []
                for vi in in_c:
                    v = verts[vi]
                    rib_outer_t.append(len(verts))
                    verts.append((v[0], v[1] - d_offset - 0.8, v[2]))
                    cx = v[0] * 0.82
                    cz = v[2] * 0.82
                    rib_inner_t.append(len(verts))
                    verts.append((cx, v[1] - d_offset - 0.8, cz))

                for i in range(len(in_c)):
                    i_next = (i + 1) % len(in_c)
                    face_entries.append(([rib_outer[i], rib_outer[i_next], rib_inner[i_next], rib_inner[i]], 6))
                    face_entries.append(([rib_inner[i], rib_inner[i_next], rib_inner_t[i_next], rib_inner_t[i]], 6))
                    face_entries.append(([rib_inner_t[i], rib_inner_t[i_next], rib_outer_t[i_next], rib_outer_t[i]], 6))

            # Runway approach landing light lines along tunnel ceiling and floor (Mat_LandingLights, slot 4)
            z_top = max(verts[vi][2] for vi in in_c)
            z_bot = min(verts[vi][2] for vi in in_c)
            add_cylinder(verts, face_entries, Vector((0.0, y_front, z_top - 0.1)), Vector((0.0, y_back, z_top - 0.1)), radius=0.15, segments=4, mat_idx=4)
            add_cylinder(verts, face_entries, Vector((0.0, y_front, z_bot + 0.1)), Vector((0.0, y_back, z_bot + 0.1)), radius=0.15, segments=4, mat_idx=4)

            # 4 entrance defensive turret housings with twin defense barrels (Mat_Detail, slot 6)
            x_span = max(abs(verts[vi][0]) for vi in in_c) + 3.0
            z_span = max(abs(verts[vi][2]) for vi in in_c) + 3.0
            for tx in [-x_span, x_span]:
                for tz in [-z_span, z_span]:
                    add_box(verts, face_entries, Vector((tx, y_front + 0.5, tz)), Vector((2.4, 1.2, 2.4)), mat_idx=6)
                    add_cylinder(verts, face_entries, Vector((tx - 0.5, y_front + 1.0, tz)), Vector((tx - 0.5, y_front + 3.2, tz)), radius=0.22, segments=6, mat_idx=6)
                    add_cylinder(verts, face_entries, Vector((tx + 0.5, y_front + 1.0, tz)), Vector((tx + 0.5, y_front + 3.2, tz)), radius=0.22, segments=6, mat_idx=6)

            # 4 perimeter communication antenna spires extending from outer corner vertices
            outer_corners = [0, 1, 2, 3] if ship_id == "coriolis" else [0, 1, 2, 3, 4]
            for vi in outer_corners[:4]:
                vp = Vector(verts[vi])
                v_dir = vp.normalized()
                add_cylinder(verts, face_entries, vp, vp + v_dir * 12.0, radius=0.35, segments=6, mat_idx=6)
                cross_p = vp + v_dir * 8.0
                cross_v = v_dir.cross(Vector((0, 1, 0))).normalized() * 3.0
                add_cylinder(verts, face_entries, cross_p - cross_v, cross_p + cross_v, radius=0.15, segments=4, mat_idx=6)

            # Docking entrance navigation hazard guide pylons flanking left and right
            pylon_offset_x = x_span - 0.8
            for px in [-pylon_offset_x, pylon_offset_x]:
                add_cylinder(verts, face_entries, Vector((px, y_front, 0.0)), Vector((px, y_front + 3.5, 0.0)), radius=0.20, segments=6, mat_idx=6)
                add_cylinder(verts, face_entries, Vector((px, y_front + 3.5, 0.0)), Vector((px, y_front + 4.2, 0.0)), radius=0.30, segments=6, mat_idx=4)

    # 4. STANDARD SHIPS & OBJECTS
    else:
        is_adder = (ship_id == "adder")

        for f_idx in range(ship["face_count"]):
            # Adder: rear faces 6, 7, 8 are fused into 3 canonical Archimedes polygons below
            if is_adder and f_idx in [6, 7, 8]:
                continue
            b_edges = [(e["vertex1"], e["vertex2"]) for e in ship["edges"] if (e["face1"] == f_idx or e["face2"] == f_idx) and e["face1"] != e["face2"]]
            cycs = get_cycles_from_edges(b_edges)
            for c in cycs:
                face_entries.append((c, 0))

        # Adder canonical sealed solid rear hull (Archimedes facets at z=-40)
        if is_adder:
            face_entries.append(([3, 4, 9], 0))
            face_entries.append(([4, 5, 8, 9], 0))
            face_entries.append(([5, 6, 8], 0))

        # Interior Feature Cycles (Canopies, Engines, Windows, Trim)
        for f_idx in range(ship["face_count"]):
            i_edges = [(e["vertex1"], e["vertex2"]) for e in ship["edges"] if e["face1"] == f_idx and e["face2"] == f_idx]
            if not i_edges:
                continue
            cycs = get_cycles_from_edges(i_edges)
            for c in cycs:
                fn = ship["faces"][f_idx]
                nz = fn.get("normal_z", 0) # In BBC, nz < 0 is rear
                ny = fn.get("normal_y", 0) # In BBC, ny > 0 is top

                # Mamba twin outer rear thruster triangles (Face 4, outward normal is -Y in Blender)
                if ship_id == "mamba" and f_idx == 4 and c in [[19, 22, 23], [20, 21, 24]]:
                    detail_indices = []
                    for vi in c:
                        v = verts[vi]
                        detail_indices.append(len(verts))
                        verts.append((v[0], v[1] - 0.14, v[2]))
                    face_entries.append((detail_indices, 6)) # Mat_Detail
                    for i in range(len(c)):
                        i_next = (i + 1) % len(c)
                        face_entries.append(([c[i], c[i_next], detail_indices[i_next], detail_indices[i]], 6))

                # Cockpit Canopies / Windows (Adder, Shuttle, Fer-de-Lance, Transporter, Cougar)
                elif (ny > 8 and nz >= -10) or (ship_id == "adder" and f_idx == 0) or (ship_id == "transporter" and f_idx in [0, 6, 7]):
                    canopy_indices = []
                    offset_z = 0.18 if ship_id == "transporter" else 0.08
                    for vi in c:
                        v = verts[vi]
                        canopy_indices.append(len(verts))
                        # Offset outward along face normal to ensure it clears the hull slope
                        verts.append((v[0] + (0.05 if v[0] > 0 else -0.05), v[1] + 0.04, v[2] + offset_z))
                    face_entries.append((canopy_indices, 3)) # Mat_Canopy

                # Underside Glowing Panels on Fer-de-Lance & Constrictor (Face 9 is flat bottom hull)
                elif ship_id in ["constrictor", "fer_de_lance"] and f_idx == 9:
                    glow_indices = []
                    for vi in c:
                        v = verts[vi]
                        glow_indices.append(len(verts))
                        # Offset outward along downward normal (-Z in Blender) so it never z-fights with bottom hull
                        verts.append((v[0], v[1], v[2] - 0.05))
                    face_entries.append((glow_indices, 2)) # Mat_EngineGlow
                    for i in range(len(c)):
                        i_next = (i + 1) % len(c)
                        face_entries.append(([c[i], c[i_next], glow_indices[i_next], glow_indices[i]], 6))

                # Mamba Underside Glowing Triangles (Face 0 is sloped bottom hull, normal points -Z)
                elif ship_id == "mamba" and f_idx == 0:
                    glow_indices = []
                    for vi in c:
                        v = verts[vi]
                        glow_indices.append(len(verts))
                        # Extrude proud of the sloped underside so glowing triangles never clip or z-fight
                        verts.append((v[0], v[1], v[2] - 0.08))
                    face_entries.append((glow_indices, 4)) # Mat_LandingLights (glowing white)
                    for i in range(len(c)):
                        i_next = (i + 1) % len(c)
                        face_entries.append(([c[i], c[i_next], glow_indices[i_next], glow_indices[i]], 6))

                # Rear-facing Engine Exhausts
                elif (nz < -10 and ship_id != "asp_mk_2") or (ship_id in ["cobra_mk_3", "cobra_mk_3_p"] and f_idx == 9):
                    recess_indices = []
                    for vi in c:
                        v = verts[vi]
                        recess_indices.append(len(verts))
                        verts.append((v[0], v[1] - 0.3, v[2]))
                    face_entries.append((recess_indices, 2)) # Mat_EngineGlow
                    for i in range(len(c)):
                        i_next = (i + 1) % len(c)
                        face_entries.append(([c[i], c[i_next], recess_indices[i_next], recess_indices[i]], 0))

                else:
                    face_entries.append((c, 0))

        # SPECIAL SHIP FEATURES:

        # 1. Cobra Mk III & Cobra Mk III Prototype
        if ship_id in ["cobra_mk_3", "cobra_mk_3_p"]:
            add_spike(verts, face_entries, 20, 21, 6, radius=0.22)
            add_cobra_details(verts, face_entries, ship_id)

        # 2. Cobra Mk I
        elif ship_id == "cobra_mk_1":
            add_spike(verts, face_entries, 9, 10, 6, radius=0.20)
            add_cobra_mk_1_details(verts, face_entries)

        # 3. Anaconda
        elif ship_id == "anaconda":
            add_anaconda_details(verts, face_entries)

        # 4. Python & Python Pirate
        elif ship_id in ["python", "python_p"]:
            add_python_details(verts, face_entries, ship_id)

        # 5. Boa
        elif ship_id == "boa":
            add_boa_details(verts, face_entries)

        # 6. Transporter
        elif ship_id == "transporter":
            tr_indices = []
            for vi in [16, 17, 21]:
                v = verts[vi]
                tr_indices.append(len(verts))
                verts.append((v[0] - 0.05, v[1] + 0.04, v[2] + 0.18))
            face_entries.append(([tr_indices[0], tr_indices[1], tr_indices[2]], 3))
            n_bot = Vector((0.0, 0.0, -1.0))
            add_strake_rib(verts, face_entries, 29, 30, n_bot, 6, width=0.30, height=0.08)
            add_strake_rib(verts, face_entries, 31, 32, n_bot, 6, width=0.30, height=0.08)
            add_transporter_details(verts, face_entries)

        # 7. Viper
        elif ship_id == "viper":
            add_viper_details(verts, face_entries)

        # 8. Fer-de-Lance
        elif ship_id == "fer_de_lance":
            add_fer_de_lance_details(verts, face_entries)

        # 9. Mamba
        elif ship_id == "mamba":
            n_bot = Vector((0.0, 0.0, -1.0))
            add_strake_rib(verts, face_entries, 9, 11, n_bot, 6, width=0.18, height=0.05)
            add_strake_rib(verts, face_entries, 10, 14, n_bot, 6, width=0.18, height=0.05)
            add_mamba_details(verts, face_entries)

        # 10. Cougar
        elif ship_id == "cougar":
            c_indices = []
            for vi in [11, 12, 13, 14]:
                v = verts[vi]
                c_indices.append(len(verts))
                verts.append((v[0], v[1] + 0.04, v[2] + 0.32))
            face_entries.append(([c_indices[0], c_indices[2], c_indices[1]], 3))
            face_entries.append(([c_indices[0], c_indices[1], c_indices[3]], 3))
            add_cougar_details(verts, face_entries)

        # 11. Moray Star Boat
        elif ship_id == "moray":
            for tri in ([0, 10, 11], [1, 13, 12]):
                p0, p1, p2 = Vector(verts[tri[0]]), Vector(verts[tri[1]]), Vector(verts[tri[2]])
                fn = (p1 - p0).cross(p2 - p0)
                if fn.length > 1e-5:
                    fn.normalize()
                    if fn.z < 0:
                        fn = -fn
                else:
                    fn = Vector((0.0, 0.0, 1.0))
                m_idx = []
                for vi in tri:
                    v = Vector(verts[vi]) + fn * 0.08
                    m_idx.append(len(verts))
                    verts.append((v.x, v.y, v.z))
                face_entries.append((m_idx, 3))
            add_moray_details(verts, face_entries)

        # 12. Asp Mk II
        elif ship_id == "asp_mk_2":
            add_spike(verts, face_entries, 17, 18, 6, radius=0.20)
            add_asp_mk_2_details(verts, face_entries)

        # 13. Constrictor
        elif ship_id == "constrictor":
            add_constrictor_details(verts, face_entries)

        # 14. Sidewinder
        elif ship_id == "sidewinder":
            add_sidewinder_details(verts, face_entries)

        # 15. Adder
        elif ship_id == "adder":
            add_adder_details(verts, face_entries)

        # 16. Krait
        elif ship_id == "krait":
            face_entries.append(([3, 5, 1], 0))
            face_entries.append(([5, 3, 2], 0))
            face_entries.append(([4, 6, 2], 0))
            face_entries.append(([6, 4, 1], 0))
            add_spike(verts, face_entries, 3, 5, 6, radius=0.18)
            add_spike(verts, face_entries, 4, 6, 6, radius=0.18)
            ck_indices = []
            for vi in [7, 8, 9, 10]:
                v = verts[vi]
                ck_indices.append(len(verts))
                verts.append((v[0], v[1] + 0.04, v[2] + 0.32))
            face_entries.append(([ck_indices[0], ck_indices[1], ck_indices[3]], 3))
            face_entries.append(([ck_indices[0], ck_indices[2], ck_indices[1]], 3))
            add_krait_details(verts, face_entries)

        # 17. Gecko
        elif ship_id == "gecko":
            n_bot = Vector((0.0, 0.0, -1.0))
            add_strake_rib(verts, face_entries, 8, 10, n_bot, 6, width=0.22, height=0.06)
            add_strake_rib(verts, face_entries, 9, 11, n_bot, 6, width=0.22, height=0.06)
            add_gecko_details(verts, face_entries)

        # 18. Shuttle
        elif ship_id == "shuttle":
            add_shuttle_details(verts, face_entries)

        # 19. Worm
        elif ship_id == "worm":
            add_worm_details(verts, face_entries)

        # 20. Escape Pod
        elif ship_id == "escape_pod":
            add_escape_pod_details(verts, face_entries)

        # 21. Thargoid
        elif ship_id == "thargoid":
            n_bot = Vector((0.0, 0.0, -1.0))
            add_strake_rib(verts, face_entries, 16, 17, n_bot, 6, width=0.30, height=0.08)
            add_strake_rib(verts, face_entries, 18, 19, n_bot, 6, width=0.30, height=0.08)
            add_thargoid_details(verts, face_entries)

        # 22. Thargon
        elif ship_id == "thargon":
            add_thargon_details(verts, face_entries)

        # 23. Rock Hermit
        elif ship_id == "rock_hermit":
            add_rock_hermit_details(verts, face_entries)

        # 24. Asteroid, Boulder, Splinter
        elif ship_id in ["asteroid", "boulder", "splinter"]:
            add_mineral_details(verts, face_entries, ship_id)

        # 25. Alloy Plate
        elif ship_id == "plate":
            add_plate_details(verts, face_entries)

        # 26. Cargo Canister
        elif ship_id == "canister":
            add_canister_details(verts, face_entries)

        # 27. Guided Missile
        elif ship_id == "missile":
            add_missile_details(verts, face_entries)

    # Build Blender Hull Mesh
    hull_mesh = bpy.data.meshes.new("HullMesh")
    hull_polys = [entry[0] for entry in face_entries]
    hull_mesh.from_pydata(verts, [], hull_polys)
    hull_mesh.update(calc_edges=True)

    # Assign Materials to Hull Mesh Slots:
    # 0: Mat_Hull, 1: Mat_DockingBay, 2: Mat_EngineGlow, 3: Mat_Canopy, 4: Mat_LandingLights, 5: Mat_Lettering, 6: Mat_Detail
    hull_mesh.materials.append(mat_hull)     # slot 0
    hull_mesh.materials.append(mat_docking)  # slot 1
    hull_mesh.materials.append(mat_engine)   # slot 2
    hull_mesh.materials.append(mat_canopy)   # slot 3
    hull_mesh.materials.append(mat_lights)   # slot 4
    hull_mesh.materials.append(mat_letters)  # slot 5
    hull_mesh.materials.append(mat_detail)   # slot 6

    # Set polygon material indices and flat shading
    for i, poly in enumerate(hull_mesh.polygons):
        poly.use_smooth = False
        if i < len(face_entries):
            poly.material_index = face_entries[i][1]

    hull_obj = bpy.data.objects.new("Hull", hull_mesh)
    bpy.context.collection.objects.link(hull_obj)

    # Ensure base Hull face normals point consistently outward (prevents backface-culled see-through faces)
    if ship_id not in ["logo", "plate"]:
        bm_norm = bmesh.new()
        bm_norm.from_mesh(hull_mesh)
        bmesh.ops.remove_doubles(bm_norm, verts=bm_norm.verts, dist=0.0005)
        bmesh.ops.recalc_face_normals(bm_norm, faces=bm_norm.faces)
        bm_norm.to_mesh(hull_mesh)
        bm_norm.free()

    # Generate UV coordinates: Uniform face-tangent district projection for stations,
    # Smart Project for logo plaque, and Symmetric Cylindrical Unwrap for all spacecraft/rocks.
    if ship_id in ["coriolis", "dodo"]:
        project_station_face_uvs(hull_obj, tile_meters=76.0)
    elif ship_id in ["rock_hermit", "asteroid", "boulder", "splinter", "thargon"]:
        project_organic_rock_uvs(hull_obj)
    elif ship_id == "logo":
        bpy.context.view_layer.objects.active = hull_obj
        bpy.ops.object.select_all(action='DESELECT')
        hull_obj.select_set(True)
        bpy.ops.object.mode_set(mode='EDIT')
        bpy.ops.mesh.select_all(action='SELECT')
        bpy.ops.uv.smart_project(angle_limit=66.0, island_margin=0.02)
        bpy.ops.object.mode_set(mode='OBJECT')
    else:
        project_symmetric_hull_uvs(hull_obj)

    # Build High-Poly variant (HullHigh) sharing Hull's materials, then project clean UVs onto it
    high_obj = build_high_poly_hull(hull_obj, ship_id)
    if high_obj is not None:
        if ship_id in ["coriolis", "dodo"]:
            project_station_face_uvs(high_obj, tile_meters=76.0)
        elif ship_id in ["rock_hermit", "asteroid", "boulder", "splinter", "thargon"]:
            project_organic_rock_uvs(high_obj)
        elif ship_id != "logo":
            project_symmetric_hull_uvs(high_obj)

    # Wireframe Line Mesh (GL_LINES)
    wire_edges = []
    for e in ship["edges"]:
        wire_edges.append((e["vertex1"], e["vertex2"]))

    wire_verts = []
    for v in ship["vertices"]:
        if is_logo:
            wire_verts.append((v["x"] * scale, -v["y"] * scale, v["z"] * scale))
        else:
            wire_verts.append((v["x"] * scale, v["z"] * scale, v["y"] * scale))

    wire_mesh = bpy.data.meshes.new("WireMesh")
    wire_mesh.from_pydata(wire_verts, wire_edges, [])
    wire_mesh.update(calc_edges=True)
    wire_mesh.materials.append(mat_wireframe)

    wire_obj = bpy.data.objects.new("Wireframe", wire_mesh)
    bpy.context.collection.objects.link(wire_obj)

    # Spatial Sockets
    gun_v_idx = ship.get("gun_vertex", 0)
    if gun_v_idx < len(wire_verts):
        gun_pos = wire_verts[gun_v_idx]
    else:
        gun_pos = (0.0, max(v[1] for v in wire_verts), 0.0)

    gun_empty = bpy.data.objects.new("LaserMuzzle", None)
    gun_empty.empty_display_type = "ARROWS"
    gun_empty.empty_display_size = 0.5
    gun_empty.location = gun_pos
    bpy.context.collection.objects.link(gun_empty)

    rear_y = min(v[1] for v in wire_verts)
    engine_empty = bpy.data.objects.new("EngineGlow", None)
    engine_empty.empty_display_type = "PLAIN_AXES"
    engine_empty.empty_display_size = 0.5
    engine_empty.location = (0.0, rear_y, 0.0)
    bpy.context.collection.objects.link(engine_empty)

    if ship_id in ["coriolis", "dodo", "rock_hermit"]:
        front_y = max(v[1] for v in wire_verts)
        slot_empty = bpy.data.objects.new("DockingSlot", None)
        slot_empty.empty_display_type = "SINGLE_ARROW"
        slot_empty.empty_display_size = 2.0
        slot_empty.location = (0.0, front_y, 0.0)
        bpy.context.collection.objects.link(slot_empty)

    # Export to GLB
    bpy.ops.export_scene.gltf(
        filepath=str(out_glb_path),
        export_format="GLB",
        export_apply=True,
        export_yup=True,
        use_mesh_edges=True
    )
    print(f"Exported {ship_name:22} -> {out_glb_path.name} (Polys: {len(hull_mesh.polygons):2}, WireEdges: {len(wire_edges):2}, Theme: {theme_key})")


def main():
    filter_ships = set()
    if "--" in sys.argv:
        filter_ships = set(sys.argv[sys.argv.index("--") + 1:])

    json_files = sorted(DATA_SHIPS_DIR.glob("*.json"))
    json_files = [f for f in json_files if f.name != "ship_catalog.json"]
    if filter_ships:
        json_files = [f for f in json_files if f.stem in filter_ships]

    print(f"Building upgraded 3D GLB assets for {len(json_files)} ships in Blender...")

    for f in json_files:
        build_ship_glb(f)

    print(f"\n{len(json_files)} upgraded ship GLBs generated successfully!")


if __name__ == "__main__":
    main()
