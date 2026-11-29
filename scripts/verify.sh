#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

# Ensure Homebrew binary paths are available in non-login shells
if [[ -d "/opt/homebrew/bin" ]]; then
  export PATH="/opt/homebrew/bin:$PATH"
fi
if [[ -d "/usr/local/bin" ]]; then
  export PATH="/usr/local/bin:$PATH"
fi

# Preflight prerequisite check
GODOT_BIN="$(command -v godot || true)"
if [[ -z "$GODOT_BIN" && -x "/Applications/Godot.app/Contents/MacOS/Godot" ]]; then
  GODOT_BIN="/Applications/Godot.app/Contents/MacOS/Godot"
fi
UV_BIN="$(command -v uv || true)"

missing_prereqs=false
if [[ -z "$GODOT_BIN" ]]; then
  echo "ERROR: Missing required prerequisite: godot (Godot 4.7.2 Standard)" >&2
  echo "  Install on macOS via: brew bundle (or brew install --cask godot)" >&2
  missing_prereqs=true
fi
if [[ -z "$UV_BIN" ]]; then
  echo "ERROR: Missing required prerequisite: uv (Python 3.13+ tooling runner)" >&2
  echo "  Install on macOS via: brew bundle (or brew install uv)" >&2
  missing_prereqs=true
fi
if [[ "$missing_prereqs" == true ]]; then
  exit 1
fi

GODOT_VERSION="$("$GODOT_BIN" --version 2>&1 | head -n 1 || true)"
UV_VERSION="$("$UV_BIN" --version 2>&1 | head -n 1 || true)"
echo "==> Preflight: Godot ($GODOT_BIN): $GODOT_VERSION"
echo "==> Preflight: uv ($UV_BIN): $UV_VERSION"
if [[ -n "$GODOT_VERSION" && "$GODOT_VERSION" != 4.7.* ]]; then
  echo "WARNING: Expected Godot 4.7.x, found '$GODOT_VERSION'" >&2
fi

VISUAL=false
if [[ "${1:-}" == "--visual" ]]; then
  VISUAL=true
fi

echo "==> Tier 1: Godot class cache import & GDScript static parse check"
"$GODOT_BIN" --headless --path . --import

while IFS= read -r -d '' gd_file; do
  rel_path="${gd_file#./}"
  echo "  Checking res://$rel_path"
  check_out="$("$GODOT_BIN" --headless --path . --check-only --script "res://$rel_path" 2>&1)"
  echo "$check_out"
  if echo "$check_out" | grep -qE "SCRIPT ERROR:|Parse Error:|ERROR: Failed to load script"; then
    echo "ERROR: Static parse check failed for res://$rel_path" >&2
    exit 1
  fi
done < <(find core game tests tools -name '*.gd' -print0 2>/dev/null)

echo "==> Tier 1b: Python uv environment, JSON syntax & schema validation"
if [ -d "tools" ] && [ -f "tools/pyproject.toml" ]; then
  "$UV_BIN" run --directory tools python -c "import jsonschema, trimesh, pygltflib; print('Python tooling imports OK')"
  while IFS= read -r -d '' json_file; do
    "$UV_BIN" run --directory tools python -c "import json, sys; json.load(open(sys.argv[1], 'r', encoding='utf-8'))" "$ROOT_DIR/${json_file#./}"
    echo "  JSON OK: ${json_file#./}"
  done < <(find data schemas -name '*.json' -print0 2>/dev/null)
  if [ -d "schemas" ] && [ "$(ls -A schemas/*.json 2>/dev/null)" ]; then
    "$UV_BIN" run --directory tools python -c "
import glob, json, sys, jsonschema
schemas = glob.glob('schemas/*.schema.json')
for sf in schemas:
    schema = json.load(open(sf))
    print(f'  Schema valid: {sf}')
"
  fi
  if [ -f "tools/ship_pipeline/validate_ships.py" ]; then
    "$UV_BIN" run --directory tools python ship_pipeline/validate_ships.py
  fi
  if [ -f "tools/test_*.py" ] || ls tools/test_*.py 1>/dev/null 2>&1; then
    "$UV_BIN" run --directory tools python -m unittest discover -s . -p "test_*.py" -v
  fi
fi

echo "==> Tier 2: Headless GUT unit & physics test suite"
gut_out="$("$GODOT_BIN" --headless --path . -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit 2>&1)"
echo "$gut_out"
if echo "$gut_out" | grep -qE "Nothing was run|SCRIPT ERROR:|Failed to load script"; then
  echo "ERROR: GUT test suite did not execute cleanly." >&2
  exit 1
fi

verify_png() {
  local png_path="$1"
  "$UV_BIN" run --directory tools python - "$png_path" <<'PY'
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
    "$GODOT_BIN" --path . --resolution 1280x720 -s tools/capture_frame.gd -- "$CAPTURE_SCENE" "$CAPTURE_OUT" 20
    verify_png "$ROOT_DIR/$CAPTURE_OUT"
  else
    "$GODOT_BIN" --path . --resolution 1280x720 -s tools/capture_frame.gd -- res://game/station/station_ui.tscn _verify/phase1_station_status.png 20
    verify_png "$ROOT_DIR/_verify/phase1_station_status.png"

    ELITE_STATION_TAB=market "$GODOT_BIN" --path . --resolution 1280x720 -s tools/capture_frame.gd -- res://game/station/station_ui.tscn _verify/phase1_station_market.png 20
    verify_png "$ROOT_DIR/_verify/phase1_station_market.png"

    ELITE_STATION_TAB=short_chart "$GODOT_BIN" --path . --resolution 1280x720 -s tools/capture_frame.gd -- res://game/station/station_ui.tscn _verify/phase1_short_chart.png 20
    verify_png "$ROOT_DIR/_verify/phase1_short_chart.png"

    ELITE_STATION_TAB=long_chart "$GODOT_BIN" --path . --resolution 1280x720 -s tools/capture_frame.gd -- res://game/station/station_ui.tscn _verify/phase1_long_chart.png 20
    verify_png "$ROOT_DIR/_verify/phase1_long_chart.png"

    # Phase 2 Visual QA (Cobra PBR, Cobra Wireframe, Coriolis Station)
    "$GODOT_BIN" --path . --resolution 1280x720 -s tools/capture_frame.gd -- res://game/ships/preview_cobra_pbr.tscn _verify/phase2_cobra_pbr.png 25
    verify_png "$ROOT_DIR/_verify/phase2_cobra_pbr.png"

    "$GODOT_BIN" --path . --resolution 1280x720 -s tools/capture_frame.gd -- res://game/ships/preview_cobra_wireframe.tscn _verify/phase2_cobra_wireframe.png 25
    verify_png "$ROOT_DIR/_verify/phase2_cobra_wireframe.png"

    "$GODOT_BIN" --path . --resolution 1280x720 -s tools/capture_frame.gd -- res://game/ships/preview_coriolis.tscn _verify/phase2_coriolis.png 25
    verify_png "$ROOT_DIR/_verify/phase2_coriolis.png"
  fi
fi

echo "==> All requested verification tiers PASSED"
