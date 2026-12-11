#!/usr/bin/env python3
"""
texture_generator.py - Procedural PBR Texture Generator for Elite Reimagined Ships and Stations.

Generates 1024x1024 PBR texture maps (Albedo, Normal, Roughness, Emission):
  1. Station Modular Districts & Illuminated Habitat Windows (Coriolis, Dodecahedron)
  2. Faulcon DeLacy Weathered Plating, Rivets & Cargo Scoop Hazard Stripes (Cobra Mk III)
  3. System Authority High-Contrast Police Navy & Chevron Livery (Viper)
  4. Cargo Safety Hazard Stripes & Grapple Targets (Canister)
  5. Tactical Mil-Spec Markings & Rocket Bands (Missile)
"""

import math
from pathlib import Path
import numpy as np
import scipy.ndimage
from PIL import Image, ImageDraw, ImageFilter

TEXTURES_DIR = Path(__file__).resolve().parent.parent.parent / "assets" / "textures" / "ships"
TEXTURES_DIR.mkdir(parents=True, exist_ok=True)


def height_to_normal_map(height_img: Image.Image, strength: float = 6.0) -> Image.Image:
    """Converts a grayscale height map to a tangent-space PBR normal map (RGB)."""
    h_arr = np.array(height_img, dtype=np.float32) / 255.0
    dy, dx = np.gradient(h_arr)
    dx *= strength
    dy *= -strength # Invert Y for standard OpenGL / Godot tangent space
    dz = np.ones_like(dx)

    norm = np.stack([-dx, -dy, dz], axis=-1)
    norm = norm / np.linalg.norm(norm, axis=-1, keepdims=True)
    rgb = ((norm * 0.5 + 0.5) * 255).clip(0, 255).astype(np.uint8)
    return Image.fromarray(rgb, "RGB")


def draw_hazard_stripes(draw: ImageDraw.ImageDraw, bbox, stripe_w: int = 16, color1=(240, 180, 20), color2=(25, 25, 28)):
    """Fills a bounding box with diagonal 45-degree hazard warning stripes."""
    x0, y0, x1, y1 = bbox
    w, h = x1 - x0, y1 - y0
    for offset in range(-h, w + h, stripe_w * 2):
        poly = [
            (x0 + offset, y0),
            (x0 + offset + stripe_w, y0),
            (x0 + offset + stripe_w - h, y1),
            (x0 + offset - h, y1),
        ]
        clipped = []
        for px, py in poly:
            clipped.append((max(x0, min(x1, px)), max(y0, min(y1, py))))
        draw.polygon(poly, fill=color1)


def generate_station_textures(size: int = 1024):
    """Generates irregular, multi-era PBR textures for Coriolis and Dodecahedron Stations:
    variable-sized merged blocks mixing structural hull armor, radiator farms,
    accommodation wings, retail concourses, orbital foundries, and transit bays."""
    albedo = Image.new("RGBA", (size, size), (88, 94, 106, 255))
    draw = ImageDraw.Draw(albedo)

    height = Image.new("L", (size, size), 120)
    h_draw = ImageDraw.Draw(height)

    rough = Image.new("L", (size, size), 160)
    r_draw = ImageDraw.Draw(rough)

    emission = Image.new("RGBA", (size, size), (0, 0, 0, 255))
    e_draw = ImageDraw.Draw(emission)

    grid = 8
    cell = size // grid
    rng = np.random.default_rng(1984)

    # Build irregular merged rectangular blocks (1x1, 2x1, 1x2, 2x2, 3x1)
    occupied = [[False] * grid for _ in range(grid)]
    blocks = []
    for r in range(grid):
        for c in range(grid):
            if occupied[r][c]:
                continue
            # Try irregular spans so blocks feel added over different construction eras
            candidates = [(1, 1)]
            if c + 1 < grid and not occupied[r][c + 1]:
                candidates.extend([(2, 1), (2, 1)])
            if r + 1 < grid and not occupied[r + 1][c]:
                candidates.extend([(1, 2), (1, 2)])
            if c + 1 < grid and r + 1 < grid and not any(occupied[r + dr][c + dc] for dr in range(2) for dc in range(2)):
                candidates.extend([(2, 2), (2, 2)])
            if c + 2 < grid and not any(occupied[r][c + dc] for dc in range(3)):
                candidates.append((3, 1))
            w_cells, h_cells = candidates[int(rng.integers(0, len(candidates)))]
            for dr in range(h_cells):
                for dc in range(w_cells):
                    occupied[r + dr][c + dc] = True
            blocks.append((c, r, w_cells, h_cells))

    # District weights: ~40% unlit/structural hull & radiators, ~25% accommodation,
    # ~15% factories/foundries, ~10% retail concourse, ~10% transit/cargo bay
    district_pool = (
        ["hull_armor"] * 5
        + ["radiator_farm"] * 3
        + ["accommodation"] * 5
        + ["factory"] * 3
        + ["retail"] * 2
        + ["transit"] * 2
    )

    for (c, r, wc, hc) in blocks:
        x0, y0 = c * cell, r * cell
        x1, y1 = x0 + wc * cell, y0 + hc * cell
        bw, bh = x1 - x0, y1 - y0

        # Multi-era hull metal tone variation (older dark steel vs newer titanium refits)
        era_shift = int(rng.integers(-26, 26))
        hull_rgb = (
            max(48, min(175, 96 + era_shift)),
            max(52, min(182, 102 + era_shift)),
            max(60, min(192, 114 + era_shift)),
            255,
        )
        margin = int(rng.integers(3, 7))
        px0, py0, px1, py1 = x0 + margin, y0 + margin, x1 - margin, y1 - margin
        draw.rectangle([px0, py0, px1, py1], fill=hull_rgb, outline=(34, 38, 46), width=3)
        h_draw.rectangle([px0, py0, px1, py1], fill=int(rng.integers(125, 165)), outline=60, width=3)
        r_draw.rectangle([px0, py0, px1, py1], fill=int(rng.integers(120, 175)))

        # Choose district type biased by block size
        if wc >= 2 and hc >= 2:
            kind = str(rng.choice(["hull_armor", "factory", "radiator_farm", "accommodation"], p=[0.35, 0.30, 0.20, 0.15]))
        else:
            kind = str(rng.choice(district_pool))

        if kind == "hull_armor":
            # Patched structural armor plates, rivet seams, and occasional maintenance hatch
            sub_cols = max(1, int(rng.integers(1, 3)) * wc)
            sub_rows = max(1, int(rng.integers(1, 3)) * hc)
            sw = max(16, (px1 - px0 - 8) // sub_cols)
            sh = max(16, (py1 - py0 - 8) // sub_rows)
            for sr in range(sub_rows):
                for sc in range(sub_cols):
                    sx0 = px0 + 4 + sc * sw
                    sy0 = py0 + 4 + sr * sh
                    sx1 = min(px1 - 4, sx0 + sw - 3)
                    sy1 = min(py1 - 4, sy0 + sh - 3)
                    if sx1 <= sx0 + 6 or sy1 <= sy0 + 6:
                        continue
                    dt = int(rng.integers(-14, 14))
                    pcol = (
                        max(42, min(180, hull_rgb[0] + dt)),
                        max(46, min(186, hull_rgb[1] + dt)),
                        max(54, min(196, hull_rgb[2] + dt)),
                        255,
                    )
                    draw.rectangle([sx0, sy0, sx1, sy1], fill=pcol, outline=(40, 44, 52))
                    h_draw.rectangle([sx0, sy0, sx1, sy1], fill=int(rng.integers(130, 160)), outline=80)
                    # Occasional tiny amber/red navigation marker
                    if rng.random() < 0.12:
                        lx, ly = sx0 + 5, sy0 + 5
                        mcol = (255, 160, 60, 255) if rng.random() < 0.7 else (220, 70, 60, 255)
                        draw.rectangle([lx, ly, lx + 4, ly + 4], fill=mcol)
                        e_draw.rectangle([lx, ly, lx + 4, ly + 4], fill=mcol)

        elif kind == "radiator_farm":
            # Dark thermal radiator louvers & coolant manifolds
            draw.rectangle([px0 + 6, py0 + 6, px1 - 6, py1 - 6], fill=(46, 52, 62), outline=(28, 32, 38))
            h_draw.rectangle([px0 + 6, py0 + 6, px1 - 6, py1 - 6], fill=95)
            horizontal = (bw >= bh)
            if horizontal:
                for ly in range(py0 + 12, py1 - 12, 9):
                    draw.rectangle([px0 + 10, ly, px1 - 10, ly + 4], fill=(28, 34, 44))
                    h_draw.rectangle([px0 + 10, ly, px1 - 10, ly + 4], fill=65)
            else:
                for lx in range(px0 + 12, px1 - 12, 9):
                    draw.rectangle([lx, py0 + 10, lx + 4, py1 - 10], fill=(28, 34, 44))
                    h_draw.rectangle([lx, py0 + 10, lx + 4, py1 - 10], fill=65)
            r_draw.rectangle([px0 + 8, py0 + 8, px1 - 8, py1 - 8], fill=80)

        elif kind == "accommodation":
            # Irregular terraced habitat wings with patchy lit/dark apartment clusters
            num_wings = max(1, hc * 2 - int(rng.integers(0, 2)))
            wing_h = max(24, (py1 - py0 - 12) // num_wings)
            for wi in range(num_wings):
                wy0 = py0 + 6 + wi * wing_h
                wy1 = min(py1 - 6, wy0 + wing_h - 4)
                if wy1 <= wy0 + 14:
                    continue
                draw.rectangle([px0 + 6, wy0, px1 - 6, wy1], fill=(74, 82, 96), outline=(42, 46, 54))
                h_draw.rectangle([px0 + 6, wy0, px1 - 6, wy1], fill=165, outline=95)
                lit_prob = float(rng.uniform(0.25, 0.65))
                for wy in range(wy0 + 5, wy1 - 6, 10):
                    for wx in range(px0 + 10, px1 - 12, 9):
                        if rng.random() < lit_prob:
                            w_col = (255, 212, 130, 255) if rng.random() < 0.78 else (185, 232, 255, 255)
                            draw.rectangle([wx, wy, wx + 4, wy + 4], fill=w_col)
                            e_draw.rectangle([wx, wy, wx + 4, wy + 4], fill=w_col)
                            r_draw.rectangle([wx, wy, wx + 4, wy + 4], fill=25)
            # Occasional hydroponic green strip
            if rng.random() < 0.45:
                my = (py0 + py1) // 2
                draw.rectangle([px0 + 10, my - 2, px1 - 10, my + 2], fill=(55, 165, 120, 255))
                e_draw.rectangle([px0 + 10, my - 2, px1 - 10, my + 2], fill=(35, 115, 80, 255))

        elif kind == "factory":
            # Orbital foundry / refinery with silos, pipes, and furnace exhaust grates
            draw.rectangle([px0 + 6, py0 + 6, px1 - 6, py1 - 6], fill=(64, 66, 74), outline=(28, 30, 36), width=2)
            h_draw.rectangle([px0 + 6, py0 + 6, px1 - 6, py1 - 6], fill=175, outline=85, width=2)
            draw_hazard_stripes(draw, [px0 + 8, py0 + 8, px1 - 8, py0 + 16], stripe_w=8)
            # Furnace grates (sparse, scaled to block)
            step_x = max(46, (px1 - px0) // max(1, wc))
            step_y = max(46, (py1 - py0) // max(1, hc))
            for fy in range(py0 + 24, py1 - 28, step_y):
                for fx in range(px0 + 14, px1 - 36, step_x):
                    if rng.random() < 0.7:
                        draw.rectangle([fx, fy, fx + 26, fy + 20], fill=(36, 38, 44), outline=(20, 22, 26))
                        h_draw.rectangle([fx, fy, fx + 26, fy + 20], fill=65)
                        for slot in range(3):
                            sy = fy + 4 + slot * 5
                            draw.rectangle([fx + 4, sy, fx + 22, sy + 2], fill=(255, 125, 35, 255))
                            e_draw.rectangle([fx + 4, sy, fx + 22, sy + 2], fill=(235, 100, 20, 255))
            # Storage tanks / silos
            for _ in range(wc + hc):
                sx = int(rng.integers(px0 + 18, max(px0 + 20, px1 - 18)))
                sy = int(rng.integers(py0 + 24, max(py0 + 26, py1 - 18)))
                sr = int(rng.integers(6, 12))
                draw.ellipse([sx - sr, sy - sr, sx + sr, sy + sr], fill=(132, 138, 148), outline=(44, 46, 52))
                h_draw.ellipse([sx - sr, sy - sr, sx + sr, sy + sr], fill=215)

        elif kind == "retail":
            # Commercial promenade with localized neon awnings
            draw.rectangle([px0 + 6, py0 + 6, px1 - 6, py1 - 6], fill=(54, 60, 74), outline=(28, 32, 40))
            h_draw.rectangle([px0 + 6, py0 + 6, px1 - 6, py1 - 6], fill=150)
            neon_palette = [(64, 224, 255, 255), (255, 190, 64, 255), (255, 95, 185, 255)]
            for sy in range(py0 + 14, py1 - 24, 30):
                s_col = neon_palette[int(rng.integers(0, len(neon_palette)))]
                draw.rectangle([px0 + 10, sy, px1 - 10, sy + 16], fill=(34, 38, 48), outline=(20, 22, 28))
                draw.rectangle([px0 + 12, sy + 2, px1 - 12, sy + 5], fill=s_col)
                e_draw.rectangle([px0 + 12, sy + 2, px1 - 12, sy + 5], fill=s_col)
                for sx in range(px0 + 14, px1 - 18, 14):
                    if rng.random() < 0.75:
                        draw.rectangle([sx, sy + 8, sx + 8, sy + 13], fill=(215, 238, 255, 255))
                        e_draw.rectangle([sx, sy + 8, sx + 8, sy + 13], fill=(140, 195, 235, 255))

        else:  # transit
            # Cargo hangar bay with recessed freight door & pad beacons
            draw.rectangle([px0 + 8, py0 + 8, px1 - 8, py1 - 8], fill=(76, 82, 92), outline=(36, 40, 46), width=2)
            h_draw.rectangle([px0 + 8, py0 + 8, px1 - 8, py1 - 8], fill=150)
            door_x0, door_y0 = px0 + 18, py0 + 16
            door_x1, door_y1 = max(door_x0 + 24, px1 - 18), max(door_y0 + 22, py1 - 28)
            draw.rectangle([door_x0, door_y0, door_x1, door_y1], fill=(30, 34, 42), outline=(170, 138, 48), width=2)
            h_draw.rectangle([door_x0, door_y0, door_x1, door_y1], fill=55)
            for bx in [px0 + 20, px1 - 22]:
                draw.ellipse([bx - 3, py1 - 18, bx + 3, py1 - 12], fill=(75, 225, 150, 255))
                e_draw.ellipse([bx - 3, py1 - 18, bx + 3, py1 - 12], fill=(75, 225, 150, 255))

    # Overlay exterior pipe / conduit runs bridging across eras
    for _ in range(10):
        if rng.random() < 0.5:
            py = int(rng.integers(24, size - 24))
            x_a = int(rng.integers(0, size // 2))
            x_b = min(size, x_a + int(rng.integers(120, 420)))
            draw.rectangle([x_a, py - 3, x_b, py + 3], fill=(138, 146, 158, 255), outline=(42, 46, 54))
            h_draw.rectangle([x_a, py - 3, x_b, py + 3], fill=210)
        else:
            px = int(rng.integers(24, size - 24))
            y_a = int(rng.integers(0, size // 2))
            y_b = min(size, y_a + int(rng.integers(120, 420)))
            draw.rectangle([px - 3, y_a, px + 3, y_b], fill=(138, 146, 158, 255), outline=(42, 46, 54))
            h_draw.rectangle([px - 3, y_a, px + 3, y_b], fill=210)

    normal = height_to_normal_map(height, strength=8.0)

    albedo.save(TEXTURES_DIR / "station_albedo.png")
    normal.save(TEXTURES_DIR / "station_normal.png")
    rough.save(TEXTURES_DIR / "station_roughness.png")
    emission.save(TEXTURES_DIR / "station_emission.png")
    print(f"✓ Generated Station PBR textures in {TEXTURES_DIR}")


def generate_faulcon_delacy_textures(size: int = 1024, is_pirate: bool = False):
    """Generates procedural PBR textures for Faulcon DeLacy ships (Cobra Mk III, Viper, etc.)."""
    prefix = "faulcon_delacy_pirate" if is_pirate else "faulcon_delacy"
    base_rgb = (55, 60, 65, 255) if is_pirate else (172, 182, 192, 255)
    accent_rgb = (210, 80, 20, 255) if is_pirate else (220, 85, 25, 255)

    albedo = Image.new("RGBA", (size, size), base_rgb)
    draw = ImageDraw.Draw(albedo)

    height = Image.new("L", (size, size), 128)
    h_draw = ImageDraw.Draw(height)

    rough = Image.new("L", (size, size), 125 if not is_pirate else 140)
    r_draw = ImageDraw.Draw(rough)

    np.random.seed(42 if not is_pirate else 666)

    # Interlocking armor plates (Voronoi/Grid panel cuts)
    cols = 6
    rows = 6
    cw, ch = size // cols, size // rows
    for r in range(rows):
        for c in range(cols):
            x0 = c * cw
            y0 = r * ch
            x1 = x0 + cw
            y1 = y0 + ch
            # Staggered offsets
            ox = (r % 2) * (cw // 3)
            x0 = (x0 + ox) % size
            x1 = x0 + cw - 8
            y1 = y0 + ch - 8

            tone = np.random.randint(-18, 18)
            col = tuple(max(30, min(230, base_rgb[i] + tone)) for i in range(3)) + (255,)
            draw.rectangle([x0, y0, x1, y1], fill=col, outline=(40, 44, 50, 255), width=2)
            h_draw.rectangle([x0, y0, x1, y1], fill=140, outline=70, width=2)

            # Rivets along plate borders
            for rx in range(x0 + 8, x1 - 8, 24):
                draw.ellipse([rx - 2, y0 + 3, rx + 2, y0 + 7], fill=(80, 85, 90, 255))
                h_draw.ellipse([rx - 2, y0 + 3, rx + 2, y0 + 7], fill=210)
                draw.ellipse([rx - 2, y1 - 7, rx + 2, y1 - 3], fill=(80, 85, 90, 255))
                h_draw.ellipse([rx - 2, y1 - 7, rx + 2, y1 - 3], fill=210)

    # Accent warning stripes across dorsal surface
    draw.polygon([(120, 40), (280, 40), (380, 200), (220, 200)], fill=accent_rgb)
    draw.polygon([(size - 120, 40), (size - 280, 40), (size - 380, 200), (size - 220, 200)], fill=accent_rgb)
    h_draw.polygon([(120, 40), (280, 40), (380, 200), (220, 200)], fill=150)
    h_draw.polygon([(size - 120, 40), (size - 280, 40), (size - 380, 200), (size - 220, 200)], fill=150)

    # Ventral Cargo Scoop Hazard Doors (Bottom center quadrant: x: 300..724, y: 550..950)
    cs_bbox = [320, 560, 704, 940]
    draw.rectangle(cs_bbox, fill=(35, 38, 44, 255), outline=(15, 18, 22, 255), width=4)
    h_draw.rectangle(cs_bbox, fill=50, outline=20, width=4)
    # Hazard border stripes on cargo doors
    draw_hazard_stripes(draw, [330, 570, 694, 610], stripe_w=14)
    draw_hazard_stripes(draw, [330, 890, 694, 930], stripe_w=14)
    draw_hazard_stripes(draw, [330, 610, 370, 890], stripe_w=14)
    draw_hazard_stripes(draw, [654, 610, 694, 890], stripe_w=14)
    # Center scoop door split line & hydraulic tracks
    draw.line([(512, 570), (512, 930)], fill=(20, 22, 26, 255), width=6)
    h_draw.line([(512, 570), (512, 930)], fill=15, width=6)

    # Access hatches and circular servicing ports
    for port_pos in [(220, 400), (804, 400), (350, 320), (674, 320)]:
        px, py = port_pos
        draw.ellipse([px - 22, py - 22, px + 22, py + 22], fill=(60, 65, 72, 255), outline=(30, 32, 36, 255), width=3)
        h_draw.ellipse([px - 22, py - 22, px + 22, py + 22], fill=175, outline=60, width=3)
        r_draw.ellipse([px - 22, py - 22, px + 22, py + 22], fill=65) # Metallic polish

    normal = height_to_normal_map(height, strength=6.0)

    albedo.save(TEXTURES_DIR / f"{prefix}_albedo.png")
    normal.save(TEXTURES_DIR / f"{prefix}_normal.png")
    rough.save(TEXTURES_DIR / f"{prefix}_roughness.png")
    print(f"✓ Generated {prefix} PBR textures in {TEXTURES_DIR}")


def generate_system_authority_textures(size: int = 1024):
    """Generates procedural PBR textures for Viper (System Authority Police Interceptor)."""
    # High-contrast police midnight navy/black
    navy_rgb = (25, 32, 45, 255)
    yellow_rgb = (245, 195, 25, 255)
    white_rgb = (235, 240, 250, 255)

    albedo = Image.new("RGBA", (size, size), navy_rgb)
    draw = ImageDraw.Draw(albedo)

    height = Image.new("L", (size, size), 128)
    h_draw = ImageDraw.Draw(height)

    rough = Image.new("L", (size, size), 85) # High-gloss patrol finish ~0.30
    r_draw = ImageDraw.Draw(rough)

    # Police Chevron Hazard Stripes across the main forward delta (X: 180..844, Y: 150..650)
    for i in range(4):
        cy = 180 + i * 90
        # Forward V-chevron
        chevron = [
            (512, cy - 40),
            (260 + i * 40, cy + 90),
            (320 + i * 40, cy + 90),
            (512, cy),
            (704 - i * 40, cy + 90),
            (764 - i * 40, cy + 90),
        ]
        draw.polygon(chevron, fill=yellow_rgb)
        h_draw.polygon(chevron, fill=160)
        r_draw.polygon(chevron, fill=110)

    # Stark white "POLICE / PATROL" side stripes
    draw.rectangle([60, 480, 200, 520], fill=white_rgb)
    draw.rectangle([size - 200, 480, size - 60, 520], fill=white_rgb)
    h_draw.rectangle([60, 480, 200, 520], fill=150)
    h_draw.rectangle([size - 200, 480, size - 60, 520], fill=150)

    # Integrated flush cockpit combat visor texture on forward dorsal nose (X: 420..604, Y: 120..320)
    visor_poly = [
        (430, 290),
        (460, 150),
        (564, 150),
        (594, 290),
    ]
    # Tinted reflective glass
    draw.polygon(visor_poly, fill=(15, 22, 35, 255), outline=yellow_rgb, width=4)
    h_draw.polygon(visor_poly, fill=70, outline=190, width=4)
    r_draw.polygon(visor_poly, fill=20) # Mirror glass roughness 0.08
    # Centerline visor divider
    draw.line([(512, 150), (512, 290)], fill=yellow_rgb, width=4)
    h_draw.line([(512, 150), (512, 290)], fill=190, width=4)

    # Perimeter panel lines and rivets
    for py in [360, 580, 780]:
        draw.line([(80, py), (size - 80, py)], fill=(15, 18, 25, 255), width=3)
        h_draw.line([(80, py), (size - 80, py)], fill=50, width=3)
        for rx in range(120, size - 120, 36):
            draw.ellipse([rx - 2, py - 2, rx + 2, py + 2], fill=(180, 190, 205, 255))
            h_draw.ellipse([rx - 2, py - 2, rx + 2, py + 2], fill=210)

    normal = height_to_normal_map(height, strength=7.0)

    albedo.save(TEXTURES_DIR / "system_authority_albedo.png")
    normal.save(TEXTURES_DIR / "system_authority_normal.png")
    rough.save(TEXTURES_DIR / "system_authority_roughness.png")
    print(f"✓ Generated system_authority PBR textures in {TEXTURES_DIR}")


def generate_cargo_textures(size: int = 1024):
    """Generates procedural PBR textures for Cargo Canister."""
    yellow_rgb = (235, 175, 25, 255)
    dark_rgb = (28, 30, 34, 255)

    albedo = Image.new("RGBA", (size, size), yellow_rgb)
    draw = ImageDraw.Draw(albedo)

    height = Image.new("L", (size, size), 128)
    h_draw = ImageDraw.Draw(height)

    rough = Image.new("L", (size, size), 110)
    r_draw = ImageDraw.Draw(rough)

    # Diagonal hazard bands on top and bottom quadrants
    draw_hazard_stripes(draw, [40, 40, size - 40, 180], stripe_w=20)
    draw_hazard_stripes(draw, [40, size - 180, size - 40, size - 40], stripe_w=20)
    h_draw.rectangle([40, 40, size - 40, 180], fill=160, outline=60, width=3)
    h_draw.rectangle([40, size - 180, size - 40, size - 40], fill=160, outline=60, width=3)

    # Center magnetic grapple docking target (X: 384..640, Y: 384..640)
    cx, cy = size // 2, size // 2
    draw.rectangle([cx - 120, cy - 120, cx + 120, cy + 120], fill=dark_rgb, outline=(180, 190, 200, 255), width=6)
    h_draw.rectangle([cx - 120, cy - 120, cx + 120, cy + 120], fill=60, outline=210, width=6)
    r_draw.rectangle([cx - 120, cy - 120, cx + 120, cy + 120], fill=50)

    # Concentric target rings
    draw.ellipse([cx - 80, cy - 80, cx + 80, cy + 80], fill=yellow_rgb, outline=dark_rgb, width=4)
    draw.ellipse([cx - 40, cy - 40, cx + 40, cy + 40], fill=dark_rgb)
    h_draw.ellipse([cx - 80, cy - 80, cx + 80, cy + 80], fill=170)
    h_draw.ellipse([cx - 40, cy - 40, cx + 40, cy + 40], fill=90)

    # Hexagonal reinforcing seams
    for y_seam in [280, 740]:
        draw.line([(40, y_seam), (size - 40, y_seam)], fill=dark_rgb, width=4)
        h_draw.line([(40, y_seam), (size - 40, y_seam)], fill=40, width=4)

    normal = height_to_normal_map(height, strength=6.0)

    albedo.save(TEXTURES_DIR / "cargo_albedo.png")
    normal.save(TEXTURES_DIR / "cargo_normal.png")
    rough.save(TEXTURES_DIR / "cargo_roughness.png")
    print(f"✓ Generated cargo PBR textures in {TEXTURES_DIR}")


def generate_missile_textures(size: int = 1024):
    """Generates procedural PBR textures for Guided Missile."""
    grey_rgb = (215, 218, 224, 255)
    orange_rgb = (245, 95, 20, 255)
    black_rgb = (25, 28, 32, 255)

    albedo = Image.new("RGBA", (size, size), grey_rgb)
    draw = ImageDraw.Draw(albedo)

    height = Image.new("L", (size, size), 128)
    h_draw = ImageDraw.Draw(height)

    rough = Image.new("L", (size, size), 105)
    r_draw = ImageDraw.Draw(rough)

    # Orange high-visibility warhead and stabilizer bands
    draw.rectangle([40, 60, size - 40, 160], fill=orange_rgb, outline=black_rgb, width=3)
    draw.rectangle([40, size - 220, size - 40, size - 140], fill=orange_rgb, outline=black_rgb, width=3)
    h_draw.rectangle([40, 60, size - 40, 160], fill=155, outline=70, width=3)
    h_draw.rectangle([40, size - 220, size - 40, size - 140], fill=155, outline=70, width=3)

    # Interstage black rings and weld seams
    for y in [240, 480, 680]:
        draw.line([(40, y), (size - 40, y)], fill=black_rgb, width=6)
        h_draw.line([(40, y), (size - 40, y)], fill=35, width=6)

    # "DANGER / ROCKET MOTOR" caution stencils
    draw_hazard_stripes(draw, [80, 260, size - 80, 310], stripe_w=12, color1=(245, 185, 25), color2=black_rgb)

    normal = height_to_normal_map(height, strength=6.0)

    albedo.save(TEXTURES_DIR / "missile_albedo.png")
    normal.save(TEXTURES_DIR / "missile_normal.png")
    rough.save(TEXTURES_DIR / "missile_roughness.png")
    print(f"✓ Generated missile PBR textures in {TEXTURES_DIR}")


def generate_lakon_textures(size: int = 1024):
    """Generates procedural PBR textures for Lakon Spaceways freighters (Transporter, Worm, Boa)."""
    base_rgb = (215, 130, 25, 255) # Industrial Lakon orange
    slate_rgb = (50, 56, 66, 255)

    albedo = Image.new("RGBA", (size, size), base_rgb)
    draw = ImageDraw.Draw(albedo)
    height = Image.new("L", (size, size), 128)
    h_draw = ImageDraw.Draw(height)
    rough = Image.new("L", (size, size), 130) # Rough industrial finish
    r_draw = ImageDraw.Draw(rough)

    # Heavy cargo container gridlines and structural trusses
    for y in range(0, size, 128):
        draw.line([(0, y), (size, y)], fill=slate_rgb, width=8)
        h_draw.line([(0, y), (size, y)], fill=45, width=8)
    for x in range(0, size, 128):
        draw.line([(x, 0), (x, size)], fill=slate_rgb, width=8)
        h_draw.line([(x, 0), (x, size)], fill=45, width=8)

    # Alternating heavy slate panel insets
    for r in range(8):
        for c in range(8):
            if (r + c) % 3 == 0:
                px0, py0 = c * 128 + 12, r * 128 + 12
                px1, py1 = px0 + 104, py0 + 104
                draw.rectangle([px0, py0, px1, py1], fill=slate_rgb)
                h_draw.rectangle([px0, py0, px1, py1], fill=160)
                r_draw.rectangle([px0, py0, px1, py1], fill=95)

    # Yellow/black hazard caution borders on dorsal loading zones
    draw_hazard_stripes(draw, [40, 40, size - 40, 100], stripe_w=16)
    draw_hazard_stripes(draw, [40, size - 100, size - 40, size - 40], stripe_w=16)

    normal = height_to_normal_map(height, strength=7.0)
    albedo.save(TEXTURES_DIR / "lakon_spaceways_albedo.png")
    normal.save(TEXTURES_DIR / "lakon_spaceways_normal.png")
    rough.save(TEXTURES_DIR / "lakon_spaceways_roughness.png")
    print(f"✓ Generated lakon_spaceways PBR textures in {TEXTURES_DIR}")


def generate_zorgon_peterson_textures(size: int = 1024):
    """Generates procedural PBR textures for Zorgon Peterson (Fer-de-Lance, Mamba)."""
    crimson_rgb = (185, 18, 25, 255)
    silver_rgb = (220, 225, 232, 255)
    dark_rgb = (25, 26, 30, 255)

    albedo = Image.new("RGBA", (size, size), crimson_rgb)
    draw = ImageDraw.Draw(albedo)
    height = Image.new("L", (size, size), 128)
    h_draw = ImageDraw.Draw(height)
    rough = Image.new("L", (size, size), 65) # High-polish gloss roughness ~0.25
    r_draw = ImageDraw.Draw(rough)

    # Sleek central silver racing spine and sweeping wing accents
    draw.polygon([(460, 0), (564, 0), (564, size), (460, size)], fill=silver_rgb)
    h_draw.polygon([(460, 0), (564, 0), (564, size), (460, size)], fill=155)
    r_draw.polygon([(460, 0), (564, 0), (564, size), (460, size)], fill=45)

    # Sweeping dark carbon contrast panels along flanks
    draw.polygon([(40, 200), (320, 400), (320, size - 100), (40, size - 100)], fill=dark_rgb)
    draw.polygon([(size - 40, 200), (size - 320, 400), (size - 320, size - 100), (size - 40, size - 100)], fill=dark_rgb)
    h_draw.polygon([(40, 200), (320, 400), (320, size - 100), (40, size - 100)], fill=140)
    h_draw.polygon([(size - 40, 200), (size - 320, 400), (size - 320, size - 100), (size - 40, size - 100)], fill=140)

    # Fine micro-panel seams
    for y in range(160, size, 160):
        draw.line([(40, y), (size - 40, y)], fill=(30, 10, 12, 255), width=2)
        h_draw.line([(40, y), (size - 40, y)], fill=70, width=2)

    normal = height_to_normal_map(height, strength=6.0)
    albedo.save(TEXTURES_DIR / "zorgon_peterson_albedo.png")
    normal.save(TEXTURES_DIR / "zorgon_peterson_normal.png")
    rough.save(TEXTURES_DIR / "zorgon_peterson_roughness.png")
    print(f"✓ Generated zorgon_peterson PBR textures in {TEXTURES_DIR}")


def generate_gutamaya_textures(size: int = 1024):
    """Generates procedural PBR textures for Imperial Gutamaya (Cougar)."""
    pearl_rgb = (245, 246, 250, 255)
    chrome_rgb = (35, 38, 48, 255)

    albedo = Image.new("RGBA", (size, size), pearl_rgb)
    draw = ImageDraw.Draw(albedo)
    height = Image.new("L", (size, size), 128)
    h_draw = ImageDraw.Draw(height)
    rough = Image.new("L", (size, size), 50) # High-specular pearlescent
    r_draw = ImageDraw.Draw(rough)

    # Sweeping chrome accent arcs
    for offset in [-180, 180]:
        cx = size // 2 + offset
        draw.arc([cx - 300, 100, cx + 300, 900], start=30, end=150, fill=chrome_rgb, width=12)
        h_draw.arc([cx - 300, 100, cx + 300, 900], start=30, end=150, fill=165, width=12)

    normal = height_to_normal_map(height, strength=5.0)
    albedo.save(TEXTURES_DIR / "gutamaya_albedo.png")
    normal.save(TEXTURES_DIR / "gutamaya_normal.png")
    rough.save(TEXTURES_DIR / "gutamaya_roughness.png")
    print(f"✓ Generated gutamaya PBR textures in {TEXTURES_DIR}")


def generate_saud_kruger_textures(size: int = 1024):
    """Generates procedural PBR textures for Saud Kruger luxury yachts (Moray, Shuttle)."""
    white_rgb = (235, 238, 244, 255)
    aqua_rgb = (30, 180, 205, 255)
    dark_glass = (15, 22, 32, 255)

    albedo = Image.new("RGBA", (size, size), white_rgb)
    draw = ImageDraw.Draw(albedo)
    height = Image.new("L", (size, size), 128)
    h_draw = ImageDraw.Draw(height)
    rough = Image.new("L", (size, size), 60)
    r_draw = ImageDraw.Draw(rough)

    # Flowing aquatic turquoise accent ribbons
    draw.polygon([(100, 80), (size - 100, 80), (size - 220, 160), (220, 160)], fill=aqua_rgb)
    h_draw.polygon([(100, 80), (size - 100, 80), (size - 220, 160), (220, 160)], fill=150)

    # Panoramic luxury passenger viewport strips
    for y_win in [340, 580]:
        for x_win in range(120, size - 120, 48):
            draw.rectangle([x_win, y_win, x_win + 28, y_win + 22], fill=dark_glass, outline=aqua_rgb, width=2)
            h_draw.rectangle([x_win, y_win, x_win + 28, y_win + 22], fill=65)
            r_draw.rectangle([x_win, y_win, x_win + 28, y_win + 22], fill=15) # Mirror glass

    normal = height_to_normal_map(height, strength=5.5)
    albedo.save(TEXTURES_DIR / "saud_kruger_albedo.png")
    normal.save(TEXTURES_DIR / "saud_kruger_normal.png")
    rough.save(TEXTURES_DIR / "saud_kruger_roughness.png")
    print(f"✓ Generated saud_kruger PBR textures in {TEXTURES_DIR}")


def generate_core_dynamics_textures(size: int = 1024):
    """Generates procedural PBR textures for Core Dynamics tactical craft (Asp Mk II)."""
    grey_rgb = (90, 96, 105, 255)
    olive_rgb = (60, 68, 54, 255)

    albedo = Image.new("RGBA", (size, size), grey_rgb)
    draw = ImageDraw.Draw(albedo)
    height = Image.new("L", (size, size), 128)
    h_draw = ImageDraw.Draw(height)
    rough = Image.new("L", (size, size), 135)
    r_draw = ImageDraw.Draw(rough)

    # Heavy faceted mil-spec ballistic armor slabs with dense rivets
    for r in range(4):
        for c in range(4):
            x0, y0 = c * 256 + 10, r * 256 + 10
            x1, y1 = x0 + 236, y0 + 236
            col = olive_rgb if (r + c) % 2 == 1 else grey_rgb
            draw.rectangle([x0, y0, x1, y1], fill=col, outline=(30, 32, 36, 255), width=3)
            h_draw.rectangle([x0, y0, x1, y1], fill=165, outline=60, width=3)
            # Rivets
            for rx in range(x0 + 12, x1 - 12, 32):
                draw.ellipse([rx - 3, y0 + 4, rx + 3, y0 + 10], fill=(45, 48, 52, 255))
                h_draw.ellipse([rx - 3, y0 + 4, rx + 3, y0 + 10], fill=215)
                draw.ellipse([rx - 3, y1 - 10, rx + 3, y1 - 4], fill=(45, 48, 52, 255))
                h_draw.ellipse([rx - 3, y1 - 10, rx + 3, y1 - 4], fill=215)

    normal = height_to_normal_map(height, strength=7.5)
    albedo.save(TEXTURES_DIR / "core_dynamics_albedo.png")
    normal.save(TEXTURES_DIR / "core_dynamics_normal.png")
    rough.save(TEXTURES_DIR / "core_dynamics_roughness.png")
    print(f"✓ Generated core_dynamics PBR textures in {TEXTURES_DIR}")


def generate_dark_wheel_textures(size: int = 1024):
    """Generates procedural PBR textures for Dark Wheel / Prototype craft (Constrictor, Logo)."""
    obsidian_rgb = (18, 19, 22, 255)
    crimson_rgb = (175, 15, 18, 255)

    albedo = Image.new("RGBA", (size, size), obsidian_rgb)
    draw = ImageDraw.Draw(albedo)
    height = Image.new("L", (size, size), 128)
    h_draw = ImageDraw.Draw(height)
    rough = Image.new("L", (size, size), 75)
    r_draw = ImageDraw.Draw(rough)

    # Angular stealth carbon facet cuts with crimson energy seams
    for offset in [180, 420, 660, 880]:
        draw.line([(0, offset), (size, offset)], fill=(10, 11, 14, 255), width=4)
        h_draw.line([(0, offset), (size, offset)], fill=50, width=4)
    # Crimson stealth accent lines
    draw.polygon([(480, 80), (544, 80), (size - 120, 800), (size - 180, 800)], fill=crimson_rgb)
    draw.polygon([(544, 80), (480, 80), (180, 800), (120, 800)], fill=crimson_rgb)
    h_draw.polygon([(480, 80), (544, 80), (size - 120, 800), (size - 180, 800)], fill=155)
    h_draw.polygon([(544, 80), (480, 80), (180, 800), (120, 800)], fill=155)

    normal = height_to_normal_map(height, strength=6.5)
    albedo.save(TEXTURES_DIR / "dark_wheel_albedo.png")
    normal.save(TEXTURES_DIR / "dark_wheel_normal.png")
    rough.save(TEXTURES_DIR / "dark_wheel_roughness.png")
    print(f"✓ Generated dark_wheel PBR textures in {TEXTURES_DIR}")


def generate_thargoid_textures(size: int = 1024):
    """Generates procedural PBR textures for alien Thargoids (Thargoid, Thargon)."""
    carapace_rgb = (65, 78, 48, 255)
    vein_rgb = (25, 34, 18, 255)
    emerald_glow = (35, 245, 95, 255)

    albedo = Image.new("RGBA", (size, size), carapace_rgb)
    draw = ImageDraw.Draw(albedo)
    height = Image.new("L", (size, size), 128)
    h_draw = ImageDraw.Draw(height)
    rough = Image.new("L", (size, size), 85)
    r_draw = ImageDraw.Draw(rough)
    emission = Image.new("RGBA", (size, size), (0, 0, 0, 255))
    e_draw = ImageDraw.Draw(emission)

    # Concentric octagonal chitinous plates
    cx, cy = size // 2, size // 2
    for rad in range(480, 60, -70):
        poly = []
        for a in range(8):
            ang = a * (math.pi / 4.0)
            poly.append((cx + int(math.cos(ang) * rad), cy + int(math.sin(ang) * rad)))
        draw.polygon(poly, outline=vein_rgb, width=5)
        h_draw.polygon(poly, outline=60, width=5)

    # Bioluminescent organic sensory veins
    for a in range(8):
        ang = a * (math.pi / 4.0)
        ex = cx + int(math.cos(ang) * 440)
        ey = cy + int(math.sin(ang) * 440)
        draw.line([(cx, cy), (ex, ey)], fill=emerald_glow, width=3)
        e_draw.line([(cx, cy), (ex, ey)], fill=emerald_glow, width=3)
        h_draw.line([(cx, cy), (ex, ey)], fill=190, width=3)

    normal = height_to_normal_map(height, strength=8.0)
    albedo.save(TEXTURES_DIR / "thargoid_albedo.png")
    normal.save(TEXTURES_DIR / "thargoid_normal.png")
    rough.save(TEXTURES_DIR / "thargoid_roughness.png")
    emission.save(TEXTURES_DIR / "thargoid_emission.png")
    print(f"✓ Generated thargoid PBR textures in {TEXTURES_DIR}")


def _generate_natural_rock_maps(size: int = 1024, seed: int = 1984, variant: str = "asteroid"):
    """Generates procedural organic PBR rock textures using multi-octave fBm and ridged multifractals."""
    rng = np.random.RandomState(seed)

    # 1. Multi-octave fractal Brownian motion (fBm) noise
    fbm = np.zeros((size, size), dtype=np.float32)
    octaves = [
        (128, 0.45), # Broad geological formations & crags
        (64,  0.25), # Meso rock strata & ridges
        (32,  0.15), # Outcrops & hollows
        (16,  0.08), # Gravel & pebble contours
        (8,   0.04), # Fine rock grain
        (4,   0.02), # Micro crystalline texture
        (2,   0.01)  # High-frequency regolith dust
    ]
    for sigma, weight in octaves:
        raw = rng.randn(size, size).astype(np.float32)
        filtered = scipy.ndimage.gaussian_filter(raw, sigma=sigma, mode="wrap")
        std = filtered.std()
        if std > 1e-6:
            filtered /= std
        fbm += filtered * weight

    # 2. Domain-warping for natural geological shear and organic flow
    warp_x = scipy.ndimage.gaussian_filter(rng.randn(size, size).astype(np.float32), sigma=48, mode="wrap") * 24.0
    warp_y = scipy.ndimage.gaussian_filter(rng.randn(size, size).astype(np.float32), sigma=48, mode="wrap") * 24.0

    y_coords, x_coords = np.indices((size, size))
    warped_x = np.mod(x_coords + warp_x, size)
    warped_y = np.mod(y_coords + warp_y, size)

    fbm_warped = scipy.ndimage.map_coordinates(fbm, [warped_y, warped_x], mode="wrap", order=1)

    # 3. Ridged multifractal for crags, fissures, and fractures
    ridge_raw = scipy.ndimage.gaussian_filter(rng.randn(size, size).astype(np.float32), sigma=32, mode="wrap")
    ridge_raw /= (ridge_raw.std() + 1e-6)
    fissures = np.exp(-np.abs(ridge_raw) * 3.5) # Natural deep fissure cracks

    # Combine into height field
    height_norm = fbm_warped - fissures * 0.4
    h_min, h_max = height_norm.min(), height_norm.max()
    height_01 = (height_norm - h_min) / (h_max - h_min + 1e-6)

    # Tangent-space normal map
    dy, dx = np.gradient(height_01)
    strength = 7.0 if variant == "asteroid" else 8.5
    dx *= strength
    dy *= -strength # OpenGL tangent space
    dz = np.ones_like(dx)
    norm = np.stack([-dx, -dy, dz], axis=-1)
    norm = norm / np.linalg.norm(norm, axis=-1, keepdims=True)
    normal_rgb = ((norm * 0.5 + 0.5) * 255).clip(0, 255).astype(np.uint8)
    normal_img = Image.fromarray(normal_rgb, "RGB")

    # 4. Albedo Color generation: natural silicate/chondrite rock gradients
    if variant == "asteroid":
        c_shadow = np.array([48, 45, 42], dtype=np.float32)
        c_mid    = np.array([88, 82, 76], dtype=np.float32)
        c_dust   = np.array([125, 118, 110], dtype=np.float32)
        c_high   = np.array([150, 142, 132], dtype=np.float32)
    else: # rock_hermit: darker, weathered excavated pirate asteroid
        c_shadow = np.array([36, 33, 30], dtype=np.float32)
        c_mid    = np.array([76, 70, 64], dtype=np.float32)
        c_dust   = np.array([110, 104, 96], dtype=np.float32)
        c_high   = np.array([135, 128, 118], dtype=np.float32)

    # Micro-grain speckling (granite / chondrules)
    speckle = rng.randn(size, size).astype(np.float32) * 0.04
    t = np.clip(height_01 + speckle, 0.0, 1.0)

    albedo_arr = np.zeros((size, size, 4), dtype=np.uint8)
    rgb = np.zeros((size, size, 3), dtype=np.float32)

    # Lower half: shadow -> mid
    mask_low = t < 0.45
    w_low = t[mask_low, None] / 0.45
    rgb[mask_low] = c_shadow * (1.0 - w_low) + c_mid * w_low

    # Upper half: mid -> dust -> high
    mask_high = ~mask_low
    w_high = (t[mask_high, None] - 0.45) / 0.55
    rgb[mask_high] = c_mid * (1.0 - w_high) + c_dust * (w_high * 0.7) + c_high * (w_high * 0.3)

    # Add subtle mineral flecks (olivine / metallic inclusions)
    fleck_mask = rng.rand(size, size) > 0.993
    rgb[fleck_mask] = np.clip(rgb[fleck_mask] + np.array([30, 26, 12], dtype=np.float32), 0, 255)

    albedo_arr[..., :3] = np.clip(rgb, 0, 255).astype(np.uint8)
    albedo_arr[..., 3] = 255
    albedo_img = Image.fromarray(albedo_arr, "RGBA")

    # 5. Roughness: rocks have high regolith roughness (0.75 to 0.96)
    rough_arr = np.clip(210 + (1.0 - height_01) * 35 - speckle * 100, 180, 250).astype(np.uint8)
    rough_img = Image.fromarray(rough_arr, "L")

    return albedo_img, normal_img, rough_img


def generate_mineral_textures(size: int = 1024):
    """Generates procedural natural rock PBR textures for Asteroids, Boulders, Splinters, and Rock Hermit."""
    # 1. Natural Silicate / Carbonaceous Chondrite Asteroid & Boulder
    albedo_ast, norm_ast, rough_ast = _generate_natural_rock_maps(size, seed=1984, variant="asteroid")
    albedo_ast.save(TEXTURES_DIR / "mineral_albedo.png")
    norm_ast.save(TEXTURES_DIR / "mineral_normal.png")
    rough_ast.save(TEXTURES_DIR / "mineral_roughness.png")

    # 2. Rock Hermit: Excavated pirate asteroid station
    albedo_rh, norm_rh, rough_rh = _generate_natural_rock_maps(size, seed=777, variant="rock_hermit")
    albedo_rh.save(TEXTURES_DIR / "rock_hermit_albedo.png")
    norm_rh.save(TEXTURES_DIR / "rock_hermit_normal.png")
    rough_rh.save(TEXTURES_DIR / "rock_hermit_roughness.png")

    print(f"✓ Generated organic natural mineral & rock_hermit PBR textures in {TEXTURES_DIR}")


def generate_escape_pod_textures(size: int = 1024):
    """Generates procedural PBR textures for Escape Pod."""
    orange_rgb = (244, 140, 24, 255)
    albedo = Image.new("RGBA", (size, size), orange_rgb)
    draw = ImageDraw.Draw(albedo)
    height = Image.new("L", (size, size), 128)
    h_draw = ImageDraw.Draw(height)
    rough = Image.new("L", (size, size), 90)

    # Ventral ablative heat-shield tile grid (bottom half)
    tile_size = 64
    for y in range(size // 2, size, tile_size):
        for x in range(0, size, tile_size):
            draw.rectangle([x + 2, y + 2, x + tile_size - 2, y + tile_size - 2], fill=(32, 34, 38, 255), outline=(15, 16, 18, 255), width=2)
            h_draw.rectangle([x + 2, y + 2, x + tile_size - 2, y + tile_size - 2], fill=165, outline=50, width=2)

    # High-visibility retro-reflective white bands
    draw.rectangle([40, 80, size - 40, 140], fill=(245, 248, 255, 255))
    h_draw.rectangle([40, 80, size - 40, 140], fill=150)

    normal = height_to_normal_map(height, strength=6.0)
    albedo.save(TEXTURES_DIR / "escape_pod_albedo.png")
    normal.save(TEXTURES_DIR / "escape_pod_normal.png")
    rough.save(TEXTURES_DIR / "escape_pod_roughness.png")
    print(f"✓ Generated escape_pod PBR textures in {TEXTURES_DIR}")


def generate_plate_textures(size: int = 1024):
    """Generates procedural PBR textures for Alloy Plate ingot."""
    gold_rgb = (235, 195, 75, 255)
    albedo = Image.new("RGBA", (size, size), gold_rgb)
    draw = ImageDraw.Draw(albedo)
    height = Image.new("L", (size, size), 128)
    h_draw = ImageDraw.Draw(height)
    rough = Image.new("L", (size, size), 40) # Highly reflective bullion ~0.15

    # Beveled perimeter border and embossed assay stamp
    draw.rectangle([40, 40, size - 40, size - 40], outline=(180, 145, 45, 255), width=8)
    h_draw.rectangle([40, 40, size - 40, size - 40], outline=210, width=8)

    # Central assay seal
    cx, cy = size // 2, size // 2
    draw.ellipse([cx - 180, cy - 180, cx + 180, cy + 180], outline=(180, 145, 45, 255), width=6)
    h_draw.ellipse([cx - 180, cy - 180, cx + 180, cy + 180], outline=220, width=6)

    normal = height_to_normal_map(height, strength=6.0)
    albedo.save(TEXTURES_DIR / "plate_albedo.png")
    normal.save(TEXTURES_DIR / "plate_normal.png")
    rough.save(TEXTURES_DIR / "plate_roughness.png")
    print(f"✓ Generated plate PBR textures in {TEXTURES_DIR}")


def generate_all_textures():
    print("Generating comprehensive procedural PBR texture suites for all Elite shipyards...")
    generate_station_textures()
    generate_faulcon_delacy_textures(is_pirate=False)
    generate_faulcon_delacy_textures(is_pirate=True)
    generate_system_authority_textures()
    generate_cargo_textures()
    generate_missile_textures()
    generate_lakon_textures()
    generate_zorgon_peterson_textures()
    generate_gutamaya_textures()
    generate_saud_kruger_textures()
    generate_core_dynamics_textures()
    generate_dark_wheel_textures()
    generate_thargoid_textures()
    generate_mineral_textures()
    generate_escape_pod_textures()
    generate_plate_textures()
    print("\nAll 16 shipyard & asset PBR texture suites generated successfully!")


if __name__ == "__main__":
    generate_all_textures()
