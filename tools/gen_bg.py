"""Procedural 1408x1408 2-lane Legendary Heroes-style pixel-art map generator.

Compact 180-degree rotationally symmetric twin-lane arena:
  - 2 wide paved/sand lanes (Top & Bottom) connecting Blue base (bottom-left)
    and Red base (top-right), 2 towers per lane + 1 core per side (10 total)
  - Compact central jungle with 4 camp pads, 1 central boss rune arena,
    6 mossy 3/4 stone divider walls, 16 ambush bush clusters, and winding dirt trails
  - Shallow walkable diagonal stream with 2 corner stone bridges

Outputs a Pillow-free 1408x1408 RGBA Img via build_bg().
"""
import math
import os
import random
from pixlib import Img, hexc

W = 1408
H = 1408

# Lane geometry (must match scripts/data.gd)
LANE_X0 = 226.0
LANE_Y0 = 226.0
LANE_X1 = 1182.0
LANE_Y1 = 1182.0
CORNER_R = 100.0
CORNER_TL = (LANE_X0 + CORNER_R, LANE_Y0 + CORNER_R)  # (326, 326)
CORNER_BR = (LANE_X1 - CORNER_R, LANE_Y1 - CORNER_R)  # (1082, 1082)
LANE_HALF = 54.0

BLUE_BASE = (226.0, 1182.0)
RED_BASE = (1182.0, 226.0)
BLUE_FOUNTAIN = (150.0, 1258.0)
RED_FOUNTAIN = (1258.0, 150.0)
BASE_R = 124.0

# 6 symmetric jungle stone walls (3 per side), well clear of both lanes
JUNGLE_WALLS = [
    (375.0, 555.0, 445.0, 595.0),
    (1408.0 - 375.0, 1408.0 - 555.0, 1408.0 - 445.0, 1408.0 - 595.0),
    (520.0, 825.0, 595.0, 855.0),
    (1408.0 - 520.0, 1408.0 - 825.0, 1408.0 - 595.0, 1408.0 - 855.0),
    (740.0, 960.0, 820.0, 940.0),
    (1408.0 - 740.0, 1408.0 - 960.0, 1408.0 - 820.0, 1408.0 - 940.0),
]

# 16 symmetric ambush bush clusters (cx, cy, rx, ry)
BUSHES = [
    # Top lane & jungle edges (blue side) + mirrors
    (315.0, 745.0, 22, 13), (1408.0 - 315.0, 1408.0 - 745.0, 22, 13),
    (315.0, 480.0, 20, 13), (1408.0 - 315.0, 1408.0 - 480.0, 20, 13),
    # Bot lane & jungle edges (blue side) + mirrors
    (660.0, 1092.0, 22, 13), (1408.0 - 660.0, 1408.0 - 1092.0, 22, 13),
    (925.0, 1092.0, 20, 13), (1408.0 - 925.0, 1408.0 - 1092.0, 20, 13),
    # Central jungle & stream flanks
    (545.0, 680.0, 23, 14), (1408.0 - 545.0, 1408.0 - 680.0, 23, 14),
    (680.0, 845.0, 23, 14), (1408.0 - 680.0, 1408.0 - 845.0, 23, 14),
    # Outer lane side-bushes (classic ambush spots)
    (142.0, 760.0, 18, 26), (1408.0 - 142.0, 1408.0 - 760.0, 18, 26),
    (648.0, 1266.0, 26, 18), (1408.0 - 648.0, 1408.0 - 1266.0, 26, 18),
]

# 4 jungle camp pads + 1 central boss rune arena
CAMPS = [
    (470.0, 645.0, 32.0),
    (630.0, 940.0, 32.0),
    (1408.0 - 470.0, 1408.0 - 645.0, 32.0),
    (1408.0 - 630.0, 1408.0 - 940.0, 32.0),
    (704.0, 704.0, 46.0),
]

# Jungle dirt trails connecting camps and lanes
TRAILS = [
    ((260.0, 720.0), (470.0, 645.0)),
    ((470.0, 645.0), (704.0, 704.0)),
    ((630.0, 940.0), (704.0, 704.0)),
    ((630.0, 940.0), (690.0, 1140.0)),
    ((1408.0 - 260.0, 1408.0 - 720.0), (1408.0 - 470.0, 1408.0 - 645.0)),
    ((1408.0 - 470.0, 1408.0 - 645.0), (704.0, 704.0)),
    ((1408.0 - 630.0, 1408.0 - 940.0), (704.0, 704.0)),
    ((1408.0 - 630.0, 1408.0 - 940.0), (1408.0 - 690.0, 1408.0 - 1140.0)),
]

# Palette (lush Legendary Heroes / classic emerald pixel-art MOBA)
GRASS_0 = hexc("#2d6f3f")
GRASS_1 = hexc("#357e46")
GRASS_2 = hexc("#3e8c4d")
GRASS_3 = hexc("#4b9b56")
GRASS_DARK = hexc("#235a33")

SAND_0 = hexc("#b59862")
SAND_1 = hexc("#c6a971")
SAND_2 = hexc("#d4ba84")
SAND_CURB = hexc("#7a6b52")
SAND_EDGE = hexc("#8b7854")

TRAIL_0 = hexc("#8b7a52")
TRAIL_1 = hexc("#9c8a5e")

WATER_DEEP = hexc("#246894")
WATER_MID = hexc("#3182b2")
WATER_SHALLOW = hexc("#49a0cc")
WATER_FOAM = hexc("#8cd4eb")
BANK_COL = hexc("#7d7858")

STONE_D = hexc("#414a54")
STONE_M = hexc("#5a6672")
STONE_L = hexc("#778592")
STONE_H = hexc("#98a8b5")
MOSS_1 = hexc("#3a7c45")
MOSS_2 = hexc("#56a25a")

BLUE_PLAZA_0 = hexc("#324c68")
BLUE_PLAZA_1 = hexc("#426486")
BLUE_TRIM = hexc("#4ea0e8")
RED_PLAZA_0 = hexc("#66343c")
RED_PLAZA_1 = hexc("#82444d")
RED_TRIM = hexc("#e85858")

BUSH_D = hexc("#1b4d2b")
BUSH_M = hexc("#296d3a")
BUSH_L = hexc("#3e924c")
BUSH_H = hexc("#68ba66")


def _hash2(x, y):
    n = (x * 374761393 + y * 668265263) ^ (x * 1274126177)
    n = (n ^ (n >> 13)) * 1274126177
    return (n ^ (n >> 16)) & 0xFFFF


def _seg_dist(px, py, ax, ay, bx, by):
    vx, vy = bx - ax, by - ay
    l2 = vx * vx + vy * vy
    if l2 <= 1e-6:
        return math.hypot(px - ax, py - ay)
    t = max(0.0, min(1.0, ((px - ax) * vx + (py - ay) * vy) / l2))
    return math.hypot(px - (ax + t * vx), py - (ay + t * vy))


def _dist_to_lane(px, py):
    # Top lane: left vertical (x=226, y 326..1182), TL arc around (326,326) r=100, top horiz (y=226, x 326..1182)
    d = 1e9
    if py >= CORNER_TL[1] and py <= LANE_Y1:
        d = min(d, abs(px - LANE_X0))
    if px >= CORNER_TL[0] and px <= LANE_X1:
        d = min(d, abs(py - LANE_Y0))
    if px <= CORNER_TL[0] and py <= CORNER_TL[1]:
        d = min(d, abs(math.hypot(px - CORNER_TL[0], py - CORNER_TL[1]) - CORNER_R))
    # Bot lane: bottom horiz (y=1182, x 226..1082), BR arc around (1082,1082) r=100, right vertical (x=1182, y 226..1082)
    if px >= LANE_X0 and px <= CORNER_BR[0]:
        d = min(d, abs(py - LANE_Y1))
    if py >= LANE_Y0 and py <= CORNER_BR[1]:
        d = min(d, abs(px - LANE_X1))
    if px >= CORNER_BR[0] and py >= CORNER_BR[1]:
        d = min(d, abs(math.hypot(px - CORNER_BR[0], py - CORNER_BR[1]) - CORNER_R))
    return d


def _river_dist(px, py):
    # Shallow diagonal stream along x - y = 0 with a gentle sine meander & central pool
    s = (px + py) * 0.5
    k = (px - py) * 0.70710678
    wave = math.sin(s * 0.011) * 18.0
    hw = 34.0 + 4.0 * math.sin(s * 0.018)
    d_band = abs(k - wave) - hw
    # Central boss pool widening around (704, 704)
    d_pool = math.hypot((px - 704.0) / 86.0, (py - 704.0) / 72.0) * 72.0 - 72.0
    return min(d_band, d_pool)


def _on_bridge(px, py):
    # Two stone bridges at TL corner (s ~ 256) and BR corner (s ~ 1152)
    s = (px + py) * 0.5
    k = (px - py) * 0.70710678
    if abs(s - 256.0) <= 36.0 and abs(k) <= 78.0:
        return True
    if abs(s - 1152.0) <= 36.0 and abs(k) <= 78.0:
        return True
    return False


def _draw_stone_wall(img, ax, ay, bx, by, r=13.0):
    minx = max(0, int(min(ax, bx) - r - 8))
    maxx = min(W - 1, int(max(ax, bx) + r + 8))
    miny = max(0, int(min(ay, by) - r - 14))
    maxy = min(H - 1, int(max(ay, by) + r + 10))
    for y in range(miny, maxy + 1):
        for x in range(minx, maxx + 1):
            # Ground shadow slightly down-right
            ds = _seg_dist(x - 3, y - 5, ax, ay, bx, by)
            if ds < r + 2.0:
                p = img.get(x, y)
                img.set(x, y, (int(p[0] * 0.72), int(p[1] * 0.72), int(p[2] * 0.74), 255))
            # Lower dark stone cliff face
            d_base = _seg_dist(x, y - 3, ax, ay, bx, by)
            d_top = _seg_dist(x, y + 4, ax, ay, bx, by)
            if d_top < r:
                h = _hash2(x // 4, y // 4)
                if d_top > r - 2.2:
                    col = STONE_D
                elif h % 7 == 0:
                    col = MOSS_2 if (h % 14 == 0) else MOSS_1
                elif h % 5 == 0:
                    col = STONE_H
                else:
                    col = STONE_L if (y < (ay + by) * 0.5) else STONE_M
                img.set(x, y, col)
            elif d_base < r:
                h = _hash2(x // 3, y // 3)
                col = STONE_D if (d_base > r - 2.0 or h % 3 == 0) else STONE_M
                img.set(x, y, col)


def _draw_bush(img, cx, cy, rx, ry):
    minx = max(0, int(cx - rx - 4))
    maxx = min(W - 1, int(cx + rx + 4))
    miny = max(0, int(cy - ry - 4))
    maxy = min(H - 1, int(cy + ry + 6))
    for y in range(miny, maxy + 1):
        for x in range(minx, maxx + 1):
            nx = (x - cx) / rx
            ny = (y - cy) / ry
            d2 = nx * nx + ny * ny
            if d2 <= 1.0:
                h = _hash2(x // 2, y // 2)
                if ny > 0.45 or d2 > 0.80:
                    col = BUSH_D
                elif ny < -0.25 and h % 3 == 0:
                    col = BUSH_H
                elif h % 2 == 0:
                    col = BUSH_L
                else:
                    col = BUSH_M
                img.set(x, y, col)
            elif d2 <= 1.22 and y > cy:
                p = img.get(x, y)
                img.set(x, y, (int(p[0] * 0.78), int(p[1] * 0.78), int(p[2] * 0.80), 255))


def _draw_camp_pad(img, cx, cy, rad):
    minx = max(0, int(cx - rad - 4))
    maxx = min(W - 1, int(cx + rad + 4))
    miny = max(0, int(cy - rad - 4))
    maxy = min(H - 1, int(cy + rad + 4))
    for y in range(miny, maxy + 1):
        for x in range(minx, maxx + 1):
            d = math.hypot(x - cx, y - cy)
            if d <= rad:
                h = _hash2(x // 4, y // 4)
                if abs(d - rad + 2.5) < 2.2:
                    col = STONE_M if (h % 3 != 0) else STONE_L
                elif abs(d - rad * 0.55) < 1.6:
                    col = hexc("#5aa8c4") if rad > 40 else SAND_EDGE
                else:
                    col = TRAIL_1 if (h % 2 == 0) else TRAIL_0
                img.set(x, y, col)


def _draw_border_trees(img):
    # Lush forested outer perimeter outside walkable bounds (0..72 and 1336..1408)
    for y in range(0, H, 16):
        for x in range(0, W, 16):
            if 78 < x < W - 78 and 78 < y < H - 78:
                continue
            h = _hash2(x, y)
            cx = x + (h % 9) - 4
            cy = y + ((h >> 4) % 9) - 4
            r = 12 + (h % 7)
            for ty in range(max(0, cy - r), min(H, cy + r + 1)):
                for tx in range(max(0, cx - r), min(W, cx + r + 1)):
                    d = math.hypot(tx - cx, ty - cy)
                    if d <= r:
                        if d > r - 2.0 or ty > cy + r * 0.35:
                            col = hexc("#143822")
                        elif ty < cy - r * 0.25 and _hash2(tx // 2, ty // 2) % 3 == 0:
                            col = hexc("#3b8a4b")
                        else:
                            col = hexc("#215831")
                        img.set(tx, ty, col)


def build_bg():
    img = Img(W, H, GRASS_1)
    # 1. Base grass + trails + lanes + river + bases in a single clean pass (4px tile grain)
    for y in range(H):
        ty = y // 4
        for x in range(W):
            tx = x // 4
            h = _hash2(tx, ty)
            # Base lush grass
            if h % 11 == 0:
                col = GRASS_3
            elif h % 5 == 0:
                col = GRASS_2
            elif h % 7 == 0:
                col = GRASS_0
            else:
                col = GRASS_1

            # Dirt jungle trails
            for (a, b) in TRAILS:
                dt = _seg_dist(x, y, a[0], a[1], b[0], b[1])
                if dt < 16.0:
                    col = TRAIL_1 if (h % 3 == 0) else TRAIL_0
                    break

            # Shallow diagonal stream (drawn under bridges & bases)
            rd = _river_dist(x, y)
            if rd < 6.0 and not _on_bridge(x, y):
                if rd > 0.0:
                    col = BANK_COL
                elif rd > -6.0:
                    col = WATER_SHALLOW
                elif (x + y + int(math.sin(x * 0.06) * 4)) % 18 < 2:
                    col = WATER_FOAM
                elif rd > -20.0:
                    col = WATER_MID
                else:
                    col = WATER_DEEP

            # Wide twin lanes (minimum distance field -> zero seam artifacts)
            dl = _dist_to_lane(x, y)
            if dl <= LANE_HALF + 3.0:
                if dl > LANE_HALF - 2.0:
                    col = SAND_CURB if (h % 4 == 0) else SAND_EDGE
                elif dl < 6.0 and ((tx + ty) % 3 == 0):
                    col = SAND_2
                else:
                    col = SAND_2 if (h % 5 == 0) else (SAND_0 if (h % 7 == 0) else SAND_1)

            # Stone bridges over the stream at TL and BR corners
            if _on_bridge(x, y) and dl <= LANE_HALF + 6.0:
                brick = ((x // 8) + (y // 6)) % 2
                if dl > LANE_HALF - 2.0:
                    col = STONE_D
                elif (x % 8 == 0) or (y % 6 == 0):
                    col = STONE_D
                else:
                    col = STONE_L if brick == 0 else STONE_M

            # Blue & Red base plazas
            db = math.hypot(x - BLUE_BASE[0], y - BLUE_BASE[1])
            dr = math.hypot(x - RED_BASE[0], y - RED_BASE[1])
            if db <= BASE_R:
                if db > BASE_R - 4.0:
                    col = BLUE_TRIM
                elif abs(db - 62.0) < 2.5:
                    col = BLUE_TRIM
                else:
                    col = BLUE_PLAZA_1 if ((tx + ty) % 2 == 0) else BLUE_PLAZA_0
            elif dr <= BASE_R:
                if dr > BASE_R - 4.0:
                    col = RED_TRIM
                elif abs(dr - 62.0) < 2.5:
                    col = RED_TRIM
                else:
                    col = RED_PLAZA_1 if ((tx + ty) % 2 == 0) else RED_PLAZA_0

            img.set(x, y, col)

    # 2. Camp pads & center boss rune ring
    for (cx, cy, rad) in CAMPS:
        _draw_camp_pad(img, cx, cy, rad)

    # 3. 6 symmetric mossy jungle stone walls
    for (ax, ay, bx, by) in JUNGLE_WALLS:
        _draw_stone_wall(img, ax, ay, bx, by, r=13.0)

    # 4. 16 symmetric ambush bush clusters
    for (cx, cy, rx, ry) in BUSHES:
        _draw_bush(img, cx, cy, rx, ry)

    # 5. Forested outer border
    _draw_border_trees(img)
    return img


if __name__ == "__main__":
    out = os.path.join(os.path.dirname(__file__), "preview")
    os.makedirs(out, exist_ok=True)
    bg = build_bg()
    bg.save(os.path.join(out, "bg.png"))
    print("saved 1408x1408 2-lane bg.png")
