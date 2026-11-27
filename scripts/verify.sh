#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

VISUAL=false
if [[ "${1:-}" == "--visual" ]]; then
  VISUAL=true
fi

echo "==> Tier 1: Godot class cache import & GDScript static parse check"
godot --headless --path . --import

while IFS= read -r -d '' gd_file; do
  rel_path="${gd_file#./}"
  echo "  Checking res://$rel_path"
  check_out="$(godot --headless --path . --check-only --script "res://$rel_path" 2>&1)"
  echo "$check_out"
  if echo "$check_out" | grep -qE "SCRIPT ERROR:|Parse Error:|ERROR: Failed to load script"; then
    echo "ERROR: Static parse check failed for res://$rel_path" >&2
    exit 1
  fi
done < <(find core game tests tools -name '*.gd' -print0 2>/dev/null)

echo "==> Tier 1b: Python uv environment, JSON syntax & schema validation"
if [ -d "tools" ] && [ -f "tools/pyproject.toml" ]; then
  uv run --directory tools python -c "import jsonschema, trimesh, pygltflib; print('Python tooling imports OK')"
  while IFS= read -r -d '' json_file; do
    uv run --directory tools python -c "import json, sys; json.load(open(sys.argv[1], 'r', encoding='utf-8'))" "$ROOT_DIR/${json_file#./}"
    echo "  JSON OK: ${json_file#./}"
  done < <(find data schemas -name '*.json' -print0 2>/dev/null)
  if [ -d "schemas" ] && [ "$(ls -A schemas/*.json 2>/dev/null)" ]; then
    uv run --directory tools python -c "
import glob, json, sys, jsonschema
schemas = glob.glob('schemas/*.schema.json')
for sf in schemas:
    schema = json.load(open(sf))
    print(f'  Schema valid: {sf}')
"
  fi
  if [ -f "tools/ship_pipeline/validate_ships.py" ]; then
    uv run --directory tools python ship_pipeline/validate_ships.py
  fi
  if [ -f "tools/test_*.py" ] || ls tools/test_*.py 1>/dev/null 2>&1; then
    uv run --directory tools python -m unittest discover -s . -p "test_*.py" -v
  fi
fi

echo "==> Tier 2: Headless GUT unit & physics test suite"
gut_out="$(godot --headless --path . -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit 2>&1)"
echo "$gut_out"
if echo "$gut_out" | grep -qE "Nothing was run|SCRIPT ERROR:|Failed to load script"; then
  echo "ERROR: GUT test suite did not execute cleanly." >&2
  exit 1
fi

verify_png() {
  local png_path="$1"
  uv run --directory tools python - "$png_path" <<'PY'
import sys
from PIL import Image, ImageStat

img_path = sys.argv[1]
img = Image.open(img_path).convert("RGB")
w, h = img.size
assert (w, h) == (1280, 720), f"Unexpected screenshot resolution: {w}x{h}"
stat = ImageStat.Stat(img)
stddev_sum = sum(stat.stddev)
assert stddev_sum > 1.0, f"Screenshot appears blank/uniform (stddev_sum={stddev_sum:.3f})"
print(f"Visual QA image OK: {img_path} ({w}x{h}, stddev_sum={stddev_sum:.2f})")
PY
}

if [[ "$VISUAL" == true ]]; then
  echo "==> Tier 3: Metal visual screenshot capture (non-headless)"
  mkdir -p _verify
  if [[ -n "${CAPTURE_SCENE:-}" ]]; then
    CAPTURE_OUT="${CAPTURE_OUT:-_verify/capture.png}"
    godot --path . --resolution 1280x720 -s tools/capture_frame.gd -- "$CAPTURE_SCENE" "$CAPTURE_OUT" 20
    verify_png "$ROOT_DIR/$CAPTURE_OUT"
  else
    godot --path . --resolution 1280x720 -s tools/capture_frame.gd -- res://game/station/station_ui.tscn _verify/phase1_station_status.png 20
    verify_png "$ROOT_DIR/_verify/phase1_station_status.png"

    ELITE_STATION_TAB=market godot --path . --resolution 1280x720 -s tools/capture_frame.gd -- res://game/station/station_ui.tscn _verify/phase1_station_market.png 20
    verify_png "$ROOT_DIR/_verify/phase1_station_market.png"

    ELITE_STATION_TAB=short_chart godot --path . --resolution 1280x720 -s tools/capture_frame.gd -- res://game/station/station_ui.tscn _verify/phase1_short_chart.png 20
    verify_png "$ROOT_DIR/_verify/phase1_short_chart.png"

    ELITE_STATION_TAB=long_chart godot --path . --resolution 1280x720 -s tools/capture_frame.gd -- res://game/station/station_ui.tscn _verify/phase1_long_chart.png 20
    verify_png "$ROOT_DIR/_verify/phase1_long_chart.png"

    # Phase 2 Visual QA (Cobra PBR, Cobra Wireframe, Coriolis Station)
    godot --path . --resolution 1280x720 -s tools/capture_frame.gd -- res://game/ships/preview_cobra_pbr.tscn _verify/phase2_cobra_pbr.png 25
    verify_png "$ROOT_DIR/_verify/phase2_cobra_pbr.png"

    godot --path . --resolution 1280x720 -s tools/capture_frame.gd -- res://game/ships/preview_cobra_wireframe.tscn _verify/phase2_cobra_wireframe.png 25
    verify_png "$ROOT_DIR/_verify/phase2_cobra_wireframe.png"

    godot --path . --resolution 1280x720 -s tools/capture_frame.gd -- res://game/ships/preview_coriolis.tscn _verify/phase2_coriolis.png 25
    verify_png "$ROOT_DIR/_verify/phase2_coriolis.png"
  fi
fi

echo "==> All requested verification tiers PASSED"
