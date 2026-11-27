#!/usr/bin/env python3
"""
parse_blueprints.py - Canonical 6502 34-Ship Blueprint Parser for Elite Reimagined.
Extracts all 34 ships from tools/ship_sources/elite-source-6502sp.asm.
Outputs:
  data/ships/<ship_id>.json
  data/ships/ship_catalog.json
"""

import os
import sys
import json
import re
from pathlib import Path

# Paths
ROOT_DIR = Path(__file__).resolve().parent.parent.parent
SOURCE_ASM = ROOT_DIR / "tools" / "ship_sources" / "elite-source-6502sp.asm"
OUTPUT_DIR = ROOT_DIR / "data" / "ships"
OUTPUT_DIR.mkdir(parents=True, exist_ok=True)

# Canonical 34 Ships in XX21 Lookup Order
SHIP_SPECS = [
    {"key": "MISSILE", "id": "missile", "name": "Missile", "class": "missile"},
    {"key": "CORIOLIS", "id": "coriolis", "name": "Coriolis Station", "class": "station"},
    {"key": "ESCAPE_POD", "id": "escape_pod", "name": "Escape Pod", "class": "escape_pod"},
    {"key": "PLATE", "id": "plate", "name": "Alloy Plate", "class": "cargo"},
    {"key": "CANISTER", "id": "canister", "name": "Cargo Canister", "class": "cargo"},
    {"key": "BOULDER", "id": "boulder", "name": "Boulder", "class": "mineral"},
    {"key": "ASTEROID", "id": "asteroid", "name": "Asteroid", "class": "mineral"},
    {"key": "SPLINTER", "id": "splinter", "name": "Splinter", "class": "mineral"},
    {"key": "SHUTTLE", "id": "shuttle", "name": "Orbital Shuttle", "class": "civilian"},
    {"key": "TRANSPORTER", "id": "transporter", "name": "Transporter", "class": "trader"},
    {"key": "COBRA_MK_3", "id": "cobra_mk_3", "name": "Cobra Mk III", "class": "player"},
    {"key": "PYTHON", "id": "python", "name": "Python", "class": "trader"},
    {"key": "BOA", "id": "boa", "name": "Boa", "class": "trader"},
    {"key": "ANACONDA", "id": "anaconda", "name": "Anaconda", "class": "trader"},
    {"key": "ROCK_HERMIT", "id": "rock_hermit", "name": "Rock Hermit", "class": "station"},
    {"key": "VIPER", "id": "viper", "name": "Viper", "class": "police"},
    {"key": "SIDEWINDER", "id": "sidewinder", "name": "Sidewinder", "class": "pirate"},
    {"key": "MAMBA", "id": "mamba", "name": "Mamba", "class": "pirate"},
    {"key": "KRAIT", "id": "krait", "name": "Krait", "class": "pirate"},
    {"key": "ADDER", "id": "adder", "name": "Adder", "class": "pirate"},
    {"key": "GECKO", "id": "gecko", "name": "Gecko", "class": "pirate"},
    {"key": "COBRA_MK_1", "id": "cobra_mk_1", "name": "Cobra Mk I", "class": "pirate"},
    {"key": "WORM", "id": "worm", "name": "Worm", "class": "civilian"},
    {"key": "COBRA_MK_3_P", "id": "cobra_mk_3_p", "name": "Cobra Mk III (Pirate)", "class": "pirate"},
    {"key": "ASP_MK_2", "id": "asp_mk_2", "name": "Asp Mk II", "class": "hunter"},
    {"key": "PYTHON_P", "id": "python_p", "name": "Python (Pirate)", "class": "pirate"},
    {"key": "FER_DE_LANCE", "id": "fer_de_lance", "name": "Fer-de-Lance", "class": "hunter"},
    {"key": "MORAY", "id": "moray", "name": "Moray Star Boat", "class": "civilian"},
    {"key": "THARGOID", "id": "thargoid", "name": "Thargoid", "class": "alien"},
    {"key": "THARGON", "id": "thargon", "name": "Thargon", "class": "alien"},
    {"key": "CONSTRICTOR", "id": "constrictor", "name": "Constrictor", "class": "mission"},
    {"key": "LOGO", "id": "logo", "name": "Elite Logo", "class": "special"},
    {"key": "COUGAR", "id": "cougar", "name": "Cougar", "class": "hunter"},
    {"key": "DODO", "id": "dodo", "name": "Dodecahedron Station", "class": "station"}
]


def clean_comment(line: str) -> str:
    """Removes assembly comments starting with \\."""
    parts = line.split("\\")
    return parts[0].strip()


def parse_expression(expr: str) -> int:
    """Safely evaluates numeric assembly expressions like '%00010000', '65 * 65', or '0 + (11 << 4)'."""
    expr = expr.strip()
    if expr.startswith("%"):
        return int(expr[1:], 2)
    # Handle LO(...) or HI(...) if any
    if expr.startswith("LO(") or expr.startswith("HI("):
        return 0
    return int(eval(expr, {}, {}))


def parse_asm():
    print(f"Reading {SOURCE_ASM}...")
    with open(SOURCE_ASM, "r", encoding="utf-8", errors="replace") as f:
        asm_content = f.read()

    # Parse E% NEWB flags table (exactly 34 entries)
    e_pat = re.compile(r"\.E%\s*\n(.*?)(?=\n\.[A-Z0-9_%]|\Z)", re.DOTALL)
    e_m = e_pat.search(asm_content)
    newb_table = []
    if e_m:
        for line in e_m.group(1).splitlines():
            if len(newb_table) >= len(SHIP_SPECS):
                break
            cl = clean_comment(line)
            if cl.startswith("EQUB"):
                val_str = cl[4:].strip()
                newb_table.append(parse_expression(val_str))
    print(f"Parsed {len(newb_table)} entries in NEWB flags table (E%).")

    catalog_ships = []

    for idx, spec in enumerate(SHIP_SPECS):
        key = spec["key"]
        ship_id = spec["id"]
        name = spec["name"]
        ship_class = spec["class"]

        # 1. Header
        header_pat = re.compile(rf"\.SHIP_{key}\s*\n(.*?)(?=\.SHIP_{key}_VERTICES)", re.DOTALL)
        h_m = header_pat.search(asm_content)
        if not h_m:
            raise ValueError(f"Could not find header for SHIP_{key}")

        directives = []
        for line in h_m.group(1).splitlines():
            cl = clean_comment(line)
            if cl.startswith("EQUB") or cl.startswith("EQUW"):
                dtype = cl[:4]
                arg = cl[4:].strip()
                directives.append((dtype, arg))

        if len(directives) != 18:
            raise ValueError(f"Expected 18 directives in header for {key}, got {len(directives)}")

        # Unpack header
        canisters_raw = parse_expression(directives[0][1])
        canisters_max = canisters_raw & 0x0F
        scoop_item = (canisters_raw >> 4) if (canisters_raw >> 4) > 0 else None

        targetable_area = parse_expression(directives[1][1])

        # directive 4: max edge count raw
        max_edge_raw = parse_expression(directives[4][1])
        max_edge_count = (max_edge_raw - 1) // 4

        # directive 5: gun vertex raw
        gun_vertex_raw = parse_expression(directives[5][1])
        gun_vertex = gun_vertex_raw // 4 if gun_vertex_raw > 0 else 0

        # directive 6: explosion count raw
        explosion_count_raw = parse_expression(directives[6][1])
        explosion_count = (explosion_count_raw - 6) // 4 if explosion_count_raw >= 6 else explosion_count_raw

        # directive 7: vertices raw
        vertex_count_raw = parse_expression(directives[7][1])
        header_v_count = vertex_count_raw // 6

        # directive 8: edges raw
        edge_count_raw = parse_expression(directives[8][1])
        header_e_count = edge_count_raw

        # directive 9: bounty (EQUW)
        bounty = parse_expression(directives[9][1])

        # directive 10: faces raw
        face_count_raw = parse_expression(directives[10][1])
        header_f_count = face_count_raw // 4

        # directive 11: visibility distance
        visibility_distance = parse_expression(directives[11][1])

        # directive 12: max energy
        max_energy = parse_expression(directives[12][1])

        # directive 13: max speed
        max_speed = parse_expression(directives[13][1])

        # directive 16: normal scale
        normal_scale = parse_expression(directives[16][1])

        # directive 17: laser power & missiles
        laser_missiles = parse_expression(directives[17][1])
        laser_power = (laser_missiles >> 3) & 0x1F
        missiles = laser_missiles & 0x07

        # NEWB flags
        newb_raw = newb_table[idx] if idx < len(newb_table) else 0
        newb_flags = {
            "raw": newb_raw,
            "trader": bool(newb_raw & 0x01),
            "bounty_hunter": bool(newb_raw & 0x02),
            "hostile": bool(newb_raw & 0x04),
            "pirate": bool(newb_raw & 0x08),
            "docking": bool(newb_raw & 0x10),
            "innocent": bool(newb_raw & 0x20),
            "cop": bool(newb_raw & 0x40),
            "escape_pod": bool(newb_raw & 0x80)
        }

        # 2. Vertices
        v_pat = re.compile(rf"\.SHIP_{key}_VERTICES\s*\n(.*?)(?=\n\.[A-Z0-9_]|\Z)", re.DOTALL)
        v_m = v_pat.search(asm_content)
        if not v_m:
            raise ValueError(f"Could not find vertices for SHIP_{key}")

        vertices = []
        for line in v_m.group(1).splitlines():
            cl = clean_comment(line)
            if cl.startswith("VERTEX"):
                args = [parse_expression(a.strip()) for a in cl[6:].split(",")]
                # args: x, y, z, face1, face2, face3, face4, visibility
                v_entry = {
                    "index": len(vertices),
                    "x": args[0],
                    "y": args[1],
                    "z": args[2],
                    "faces": sorted(list(set(args[3:7]))),
                    "visibility": args[7]
                }
                vertices.append(v_entry)

        # 3. Edges (handle SPLINTER and THARGON borrowing)
        edge_key = key
        if key == "SPLINTER":
            edge_key = "ESCAPE_POD"
        elif key == "THARGON":
            edge_key = "CANISTER"

        e_pat = re.compile(rf"\.SHIP_{edge_key}_EDGES\s*\n(.*?)(?=\n\.[A-Z0-9_]|\Z)", re.DOTALL)
        e_m = e_pat.search(asm_content)
        if not e_m:
            raise ValueError(f"Could not find edges for SHIP_{edge_key}")

        edges = []
        for line in e_m.group(1).splitlines():
            cl = clean_comment(line)
            if cl.startswith("EDGE"):
                args = [parse_expression(a.strip()) for a in cl[4:].split(",")]
                # args: vertex1, vertex2, face1, face2, visibility
                e_entry = {
                    "index": len(edges),
                    "vertex1": args[0],
                    "vertex2": args[1],
                    "face1": args[2],
                    "face2": args[3],
                    "visibility": args[4]
                }
                edges.append(e_entry)

        # Truncate edges if borrowed count is less (e.g. SPLINTER takes first 6 edges)
        if len(edges) > header_e_count:
            edges = edges[:header_e_count]

        # 4. Faces
        f_pat = re.compile(rf"\.SHIP_{key}_FACES\s*\n(.*?)(?=\n\.[A-Z0-9_]|\Z)", re.DOTALL)
        f_m = f_pat.search(asm_content)
        if not f_m:
            raise ValueError(f"Could not find faces for SHIP_{key}")

        faces = []
        for line in f_m.group(1).splitlines():
            cl = clean_comment(line)
            if cl.startswith("FACE"):
                args = [parse_expression(a.strip()) for a in cl[4:].split(",")]
                f_entry = {
                    "index": len(faces),
                    "normal_x": args[0],
                    "normal_y": args[1],
                    "normal_z": args[2],
                    "visibility": args[3],
                    "vertices": []
                }
                faces.append(f_entry)

        # Associate vertices with faces
        for v in vertices:
            for f_idx in v["faces"]:
                if f_idx < len(faces):
                    if v["index"] not in faces[f_idx]["vertices"]:
                        faces[f_idx]["vertices"].append(v["index"])

        # Dimensions (AABB)
        xs = [v["x"] for v in vertices]
        ys = [v["y"] for v in vertices]
        zs = [v["z"] for v in vertices]
        dim_x = max(xs) - min(xs) if xs else 0
        dim_y = max(ys) - min(ys) if ys else 0
        dim_z = max(zs) - min(zs) if zs else 0

        mesh_path = f"res://assets/ships/{ship_id}.glb"

        blueprint_data = {
            "id": ship_id,
            "name": name,
            "ship_class": ship_class,
            "canisters_max": canisters_max,
            "scoop_item": scoop_item,
            "targetable_area": targetable_area,
            "gun_vertex": gun_vertex,
            "explosion_count": explosion_count,
            "vertex_count": len(vertices),
            "edge_count": len(edges),
            "bounty": bounty,
            "face_count": len(faces),
            "visibility_distance": visibility_distance,
            "max_energy": max_energy,
            "max_speed": max_speed,
            "normal_scale": normal_scale,
            "laser_power": laser_power,
            "missiles": missiles,
            "newb_flags": newb_flags,
            "dimensions": {
                "x": float(dim_x),
                "y": float(dim_y),
                "z": float(dim_z)
            },
            "vertices": vertices,
            "edges": edges,
            "faces": faces,
            "mesh_path": mesh_path
        }

        # Write individual ship json
        ship_file = OUTPUT_DIR / f"{ship_id}.json"
        with open(ship_file, "w", encoding="utf-8") as f:
            json.dump(blueprint_data, f, indent=2)

        # Summary entry for catalog
        catalog_ships.append({
            "id": ship_id,
            "name": name,
            "ship_class": ship_class,
            "canisters_max": canisters_max,
            "max_energy": max_energy,
            "max_speed": max_speed,
            "laser_power": laser_power,
            "missiles": missiles,
            "bounty": bounty,
            "vertex_count": len(vertices),
            "edge_count": len(edges),
            "face_count": len(faces),
            "data_path": f"res://data/ships/{ship_id}.json",
            "mesh_path": mesh_path
        })

        print(f"[{idx+1:2}/34] {name:22} -> V:{len(vertices):2} E:{len(edges):2} F:{len(faces):2} saved to {ship_file.name}")

    # Write ship catalog
    catalog = {
        "version": "1.0.0",
        "total_ships": len(catalog_ships),
        "ships": catalog_ships
    }
    catalog_path = OUTPUT_DIR / "ship_catalog.json"
    with open(catalog_path, "w", encoding="utf-8") as f:
        json.dump(catalog, f, indent=2)

    print(f"\nAll 34 ships parsed successfully! Catalog saved to {catalog_path}")


if __name__ == "__main__":
    parse_asm()
