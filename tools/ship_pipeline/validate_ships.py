#!/usr/bin/env python3
"""
validate_ships.py - Comprehensive Schema & Topology Validator for 34 Ship Blueprints and GLBs.
Validates:
  1. data/ships/*.json against schemas/ship_blueprint.schema.json
  2. data/ships/ship_catalog.json against schemas/ship_catalog.schema.json
  3. assets/ships/*.glb for valid nodes, meshes, wireframes, and sockets.
"""

import sys
import json
from pathlib import Path
import jsonschema
import pygltflib

ROOT_DIR = Path(__file__).resolve().parent.parent.parent
DATA_SHIPS_DIR = ROOT_DIR / "data" / "ships"
SCHEMAS_DIR = ROOT_DIR / "schemas"
ASSETS_SHIPS_DIR = ROOT_DIR / "assets" / "ships"


def validate_schemas():
    print("--- 1. Validating Ship Blueprints and Catalog Schemas ---")
    
    # Load Blueprint Schema
    blueprint_schema_path = SCHEMAS_DIR / "ship_blueprint.schema.json"
    with open(blueprint_schema_path, "r", encoding="utf-8") as f:
        blueprint_schema = json.load(f)

    # Load Catalog Schema
    catalog_schema_path = SCHEMAS_DIR / "ship_catalog.schema.json"
    with open(catalog_schema_path, "r", encoding="utf-8") as f:
        catalog_schema = json.load(f)

    # Validate Catalog
    catalog_file = DATA_SHIPS_DIR / "ship_catalog.json"
    assert catalog_file.exists(), f"Missing {catalog_file}"
    with open(catalog_file, "r", encoding="utf-8") as f:
        catalog_data = json.load(f)
    jsonschema.validate(instance=catalog_data, schema=catalog_schema)
    print(f"✓ {catalog_file.name} successfully validated ({catalog_data['total_ships']} ships)")

    # Validate all 34 individual ship blueprints
    ship_files = sorted(DATA_SHIPS_DIR.glob("*.json"))
    ship_files = [f for f in ship_files if f.name != "ship_catalog.json"]
    assert len(ship_files) == 34, f"Expected 34 ship files, found {len(ship_files)}"

    for f in ship_files:
        with open(f, "r", encoding="utf-8") as fp:
            data = json.load(fp)
        jsonschema.validate(instance=data, schema=blueprint_schema)

    print(f"✓ All 34 ship blueprints passed schema validation against {blueprint_schema_path.name}")


def validate_glbs():
    print("\n--- 2. Validating 3D GLB Assets and Topology ---")
    glb_files = sorted(ASSETS_SHIPS_DIR.glob("*.glb"))
    assert len(glb_files) == 34, f"Expected 34 GLB files, found {len(glb_files)}"

    for glb_path in glb_files:
        ship_id = glb_path.stem
        glb = pygltflib.GLTF2().load(str(glb_path))

        # Check nodes
        node_names = [n.name for n in glb.nodes]
        assert "Hull" in node_names, f"{glb_path.name}: Missing 'Hull' node (found: {node_names})"
        assert "Wireframe" in node_names, f"{glb_path.name}: Missing 'Wireframe' node (found: {node_names})"
        assert "LaserMuzzle" in node_names, f"{glb_path.name}: Missing 'LaserMuzzle' socket"
        assert "EngineGlow" in node_names, f"{glb_path.name}: Missing 'EngineGlow' socket"

        if ship_id in ["coriolis", "dodo"]:
            assert "DockingSlot" in node_names, f"{glb_path.name}: Missing 'DockingSlot' socket"

        # Check primitives
        modes = []
        for m in glb.meshes:
            for p in m.primitives:
                modes.append(p.mode)

        # Mode 4 = TRIANGLES (Hull), Mode 1 = LINES (Wireframe)
        assert 4 in modes or 5 in modes, f"{glb_path.name}: Expected polygon primitive in mesh"
        assert 1 in modes, f"{glb_path.name}: Expected line primitive (mode 1) in Wireframe mesh"

        print(f"✓ {glb_path.name:20} Nodes: {len(node_names):2} | Modes: {modes} | Size: {glb_path.stat().st_size} bytes")

    print("\n✓ All 34 ship GLB assets passed structural and topological validation!")


def main():
    validate_schemas()
    validate_glbs()
    print("\n[ALL VALIDATIONS PASSED] Phase 2 blueprints and 3D assets are 100% compliant.")


if __name__ == "__main__":
    main()
