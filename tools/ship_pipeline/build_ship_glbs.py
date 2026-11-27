#!/usr/bin/env python3
"""
build_ship_glbs.py - Headless Blender Faceted PBR & Wireframe Pipeline for Elite Reimagined.
Reads all 34 canonical blueprints from data/ships/*.json.
Builds:
  1. Watertight faceted PBR hull meshes with sharp faceted retro-futuristic shading.
  2. Authentic BBC wireframe line meshes (GL_LINES) for toggleable Classic 1984 Wireframe mode.
  3. Spatial markers/sockets (LaserMuzzle, EngineGlow, DockingSlot).
Exports to assets/ships/<ship_id>.glb.
"""

import sys
import os
import json
import math
from pathlib import Path

# Paths
ROOT_DIR = Path(__file__).resolve().parent.parent.parent
DATA_SHIPS_DIR = ROOT_DIR / "data" / "ships"
ASSETS_SHIPS_DIR = ROOT_DIR / "assets" / "ships"
ASSETS_SHIPS_DIR.mkdir(parents=True, exist_ok=True)

try:
    import bpy
except ImportError:
    print("Error: build_ship_glbs.py must be run inside Blender via /opt/homebrew/bin/blender --background --python ...")
    sys.exit(1)


# Material Palette Definitions by Ship Class
PALETTE = {
    "player": {
        "hull": (0.86, 0.88, 0.92, 1.0),      # Crisp off-white / light slate
        "metallic": 0.25,
        "roughness": 0.45,
        "engine": (0.2, 0.65, 1.0, 1.0),       # Cyan ion drive
    },
    "trader": {
        "hull": (0.75, 0.77, 0.80, 1.0),      # Industrial light grey
        "metallic": 0.20,
        "roughness": 0.50,
        "engine": (1.0, 0.55, 0.15, 1.0),      # Amber drive
    },
    "civilian": {
        "hull": (0.80, 0.82, 0.85, 1.0),      # Neutral transport grey
        "metallic": 0.15,
        "roughness": 0.55,
        "engine": (1.0, 0.5, 0.1, 1.0),
    },
    "police": {
        "hull": (0.92, 0.94, 0.98, 1.0),      # Patrol white
        "metallic": 0.35,
        "roughness": 0.30,
        "engine": (0.1, 0.5, 1.0, 1.0),        # High-power blue
    },
    "pirate": {
        "hull": (0.16, 0.18, 0.22, 1.0),      # Dark stealth charcoal
        "metallic": 0.40,
        "roughness": 0.38,
        "engine": (1.0, 0.25, 0.05, 1.0),      # Aggressive red-orange
    },
    "hunter": {
        "hull": (0.22, 0.24, 0.28, 1.0),      # Dark graphite
        "metallic": 0.45,
        "roughness": 0.32,
        "engine": (0.3, 0.8, 1.0, 1.0),        # Precision cyan
    },
    "alien": {
        "hull": (0.78, 0.64, 0.22, 1.0),      # Bio-organic iridescent gold/brass
        "metallic": 0.70,
        "roughness": 0.28,
        "engine": (0.1, 1.0, 0.4, 1.0),        # Alien emerald glow
    },
    "station": {
        "hull": (0.55, 0.58, 0.64, 1.0),      # Industrial titanium / structural alloy
        "metallic": 0.35,
        "roughness": 0.60,
        "engine": (0.9, 0.8, 0.4, 1.0),
    },
    "mineral": {
        "hull": (0.38, 0.35, 0.32, 1.0),      # Silicate asteroid stone
        "metallic": 0.05,
        "roughness": 0.85,
        "engine": (0.0, 0.0, 0.0, 1.0),
    },
    "cargo": {
        "hull": (0.88, 0.65, 0.15, 1.0),      # Safety cargo amber
        "metallic": 0.25,
        "roughness": 0.40,
        "engine": (0.0, 0.0, 0.0, 1.0),
    },
    "missile": {
        "hull": (0.85, 0.85, 0.85, 1.0),      # Matte missile body
        "metallic": 0.30,
        "roughness": 0.40,
        "engine": (1.0, 0.3, 0.05, 1.0),
    },
    "escape_pod": {
        "hull": (0.95, 0.85, 0.20, 1.0),      # High-visibility survival gold
        "metallic": 0.40,
        "roughness": 0.35,
        "engine": (0.2, 0.7, 1.0, 1.0),
    },
    "mission": {
        "hull": (0.12, 0.14, 0.18, 1.0),      # Prototype cloaked obsidian
        "metallic": 0.60,
        "roughness": 0.25,
        "engine": (1.0, 0.1, 0.1, 1.0),        # Crimson prototype exhaust
    },
    "special": {
        "hull": (0.95, 0.80, 0.25, 1.0),      # Elite gold
        "metallic": 0.60,
        "roughness": 0.30,
        "engine": (0.0, 1.0, 0.5, 1.0),
    }
}


def create_pbr_material(name: str, base_color, metallic: float, roughness: float) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    nodes = mat.node_tree.nodes
    nodes.clear()
    
    bsdf = nodes.new(type="ShaderNodeBsdfPrincipled")
    bsdf.location = (0, 0)
    bsdf.inputs["Base Color"].default_value = base_color
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    
    out = nodes.new(type="ShaderNodeOutputMaterial")
    out.location = (300, 0)
    mat.node_tree.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


def create_emission_material(name: str, color, strength: float = 2.0) -> bpy.types.Material:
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


def build_ship_glb(json_path: Path):
    with open(json_path, "r", encoding="utf-8") as f:
        ship = json.load(f)

    ship_id = ship["id"]
    ship_name = ship["name"]
    ship_class = ship.get("ship_class", "trader")
    out_glb_path = ASSETS_SHIPS_DIR / f"{ship_id}.glb"

    # Reset Blender scene
    bpy.ops.wm.read_factory_settings(use_empty=True)

    # Palette
    theme = PALETTE.get(ship_class, PALETTE["trader"])
    mat_hull = create_pbr_material(f"Mat_{ship_id}_Hull", theme["hull"], theme["metallic"], theme["roughness"])
    mat_engine = create_emission_material(f"Mat_{ship_id}_Engine", theme["engine"], strength=3.0)
    # Phosphor green for wireframes (#00FF66)
    mat_wireframe = create_emission_material(f"Mat_{ship_id}_Wireframe", (0.0, 1.0, 0.4, 1.0), strength=2.0)

    # 1. Vertices (Convert BBC: X=Right, Y=Up, Z=Fwd -> Blender: X=Right, Y=Fwd, Z=Up)
    # Scale: 0.25 (1 unit = 0.25m, Cobra Mk III width = 64m)
    scale = 0.25
    verts = []
    for v in ship["vertices"]:
        bx = v["x"] * scale
        by = v["z"] * scale   # Forward
        bz = v["y"] * scale   # Up
        verts.append((bx, by, bz))

    # 2. Hull Mesh: Extract boundary edge cycles for each face
    poly_faces = []
    for f_idx in range(ship["face_count"]):
        b_edges = []
        for e in ship["edges"]:
            if (e["face1"] == f_idx or e["face2"] == f_idx) and e["face1"] != e["face2"]:
                b_edges.append((e["vertex1"], e["vertex2"]))
        
        # If no boundary edges found (e.g. Plate or non-manifold detail), try all face edges or vertices
        if not b_edges:
            f_data = ship["faces"][f_idx]
            if len(f_data["vertices"]) >= 3:
                poly_faces.append(f_data["vertices"])
            continue

        # Chain boundary edges into closed cycle(s)
        rem = list(b_edges)
        while rem:
            cycle = [rem[0][0], rem[0][1]]
            rem.pop(0)
            while rem:
                curr = cycle[-1]
                found = False
                for i, (v1, v2) in enumerate(rem):
                    if v1 == curr:
                        cycle.append(v2)
                        rem.pop(i)
                        found = True
                        break
                    elif v2 == curr:
                        cycle.append(v1)
                        rem.pop(i)
                        found = True
                        break
                if not found:
                    break
            if len(cycle) > 2:
                if cycle[0] == cycle[-1]:
                    poly_faces.append(cycle[:-1])
                else:
                    poly_faces.append(cycle)

    # Special handling for Alloy Plate (double-sided flat quad)
    if ship_id == "plate" and not poly_faces:
        poly_faces = [[0, 1, 2, 3], [3, 2, 1, 0]]

    # Create Hull Mesh Object
    hull_mesh = bpy.data.meshes.new("HullMesh")
    hull_mesh.from_pydata(verts, [], poly_faces)
    hull_mesh.update(calc_edges=True)

    # Flat faceted shading
    for poly in hull_mesh.polygons:
        poly.use_smooth = False

    hull_mesh.materials.append(mat_hull)

    hull_obj = bpy.data.objects.new("Hull", hull_mesh)
    bpy.context.collection.objects.link(hull_obj)

    # 3. Authentic BBC Wireframe Line Mesh (GL_LINES)
    wire_edges = []
    for e in ship["edges"]:
        wire_edges.append((e["vertex1"], e["vertex2"]))

    wire_mesh = bpy.data.meshes.new("WireMesh")
    wire_mesh.from_pydata(verts, wire_edges, [])
    wire_mesh.update(calc_edges=True)
    wire_mesh.materials.append(mat_wireframe)

    wire_obj = bpy.data.objects.new("Wireframe", wire_mesh)
    bpy.context.collection.objects.link(wire_obj)

    # 4. Sockets / Markers
    # Gun vertex -> LaserMuzzle
    gun_v_idx = ship.get("gun_vertex", 0)
    if gun_v_idx < len(verts):
        gun_pos = verts[gun_v_idx]
    else:
        gun_pos = (0.0, max(v[1] for v in verts), 0.0)

    gun_empty = bpy.data.objects.new("LaserMuzzle", None)
    gun_empty.empty_display_type = "ARROWS"
    gun_empty.empty_display_size = 0.5
    gun_empty.location = gun_pos
    bpy.context.collection.objects.link(gun_empty)

    # Engine exhaust -> EngineGlow
    rear_y = min(v[1] for v in verts)
    engine_pos = (0.0, rear_y, 0.0)
    engine_empty = bpy.data.objects.new("EngineGlow", None)
    engine_empty.empty_display_type = "PLAIN_AXES"
    engine_empty.empty_display_size = 0.5
    engine_empty.location = engine_pos
    bpy.context.collection.objects.link(engine_empty)

    # DockingSlot (for space stations)
    if ship_class == "station" or ship_id in ["coriolis", "dodo"]:
        front_y = max(v[1] for v in verts)
        slot_empty = bpy.data.objects.new("DockingSlot", None)
        slot_empty.empty_display_type = "SINGLE_ARROW"
        slot_empty.empty_display_size = 2.0
        slot_empty.location = (0.0, front_y, 0.0)
        bpy.context.collection.objects.link(slot_empty)

    # 5. Export Scene to GLB with loose edges enabled for wireframe
    bpy.ops.export_scene.gltf(
        filepath=str(out_glb_path),
        export_format="GLB",
        export_apply=True,
        export_yup=True,
        use_mesh_edges=True
    )
    print(f"Exported {ship_name:22} -> {out_glb_path.name} (Polys: {len(hull_mesh.polygons):2}, WireEdges: {len(wire_edges):2})")


def main():
    json_files = sorted(DATA_SHIPS_DIR.glob("*.json"))
    json_files = [f for f in json_files if f.name != "ship_catalog.json"]
    print(f"Building GLB assets for {len(json_files)} ships in Blender...")

    for f in json_files:
        build_ship_glb(f)

    print("\nAll 34 ship GLBs generated successfully!")


if __name__ == "__main__":
    main()
