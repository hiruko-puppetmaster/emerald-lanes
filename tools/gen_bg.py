"""Generate the 2208x2208 Emerald Lanes 3-lane map background (pure Python).

Geometry mirrors scripts/data.gd (v2 map pack layout): square arena, three
118-px sand lanes (left/top with the TL corner arc, diagonal mid, bottom/right
with the BR corner arc), a diagonal S-curve river with two oval boss pools,
three stone bridges, two base plazas, ten jungle camps and a forest + stone
border frame. All art is original procedural pixel art in the Emerald Lanes
palette.
"""
import math
import random
from pixlib import Img, hexc, mix

W, H = 2208, 2208
SQ2 = 0.7071067811865476

# --- geometry (keep in sync with scripts/data.gd) --------------------------
LANE_HALF = 59.0
LANE_CORNER_R = 135.0
CORNER_TL = (420.0, 420.0)
CORNER_BR = (1788.0, 1788.0)
TOP_LANE_X = 285.0
TOP_LANE_Y = 285.0
BOT_LANE_Y = 1923.0
RIGHT_LANE_X = 1923.0
PLAZA_RX = 184.0
PLAZA_RY = 142.0
PLAZA_CENTERS = [(290.0, 1918.0), (1918.0, 290.0)]
FOUNTAINS = [(190.0, 2000.0), (2018.0, 208.0)]
CAMP_SITES = [
    (540.0, 880.0), (480.0, 1360.0), (680.0, 1260.0), (860.0, 1660.0), (1260.0, 1680.0),
    (1668.0, 1328.0), (1728.0, 848.0), (1528.0, 948.0), (1348.0, 548.0), (948.0, 528.0),
]
CAMP_COLORS = ["blue", "green", "purple", "red", "yellow", "blue", "yellow", "green", "purple", "red"]
BOSS_PITS = [(770.0, 770.0), (1438.0, 1438.0)]
RIVER_HALF = 62.0
# pools include the +5 px bank margin that Data.river_water_at adds at r = 0
POOL_RX = 157.0 + 5.0
POOL_RY = 124.0 + 5.0
BRIDGES = [(350.0, 44.0, 108.0), (1104.0, 44.0, 108.0), (1858.0, 44.0, 108.0)]
WALK_MIN = 92.0
WALK_MAX = 2116.0
FRAME_IN = 93            # interior pixels start here (frame covers 85..92)
RIVER_TABLE = [
    (0.0, 0.0), (200.0, 0.0), (280.0, 0.0), (400.0, 0.0), (450.0, 45.0),
    (500.0, -35.0), (560.0, -25.0), (610.0, -10.0), (660.0, 18.0),
    (710.0, -10.0), (770.0, 0.0), (830.0, 12.0), (880.0, -50.0),
    (920.0, -90.0), (970.0, -72.0), (1020.0, -38.0), (1065.0, -12.0),
    (1104.0, 0.0),
]

# palette
G_BASE = hexc("#4c9a52")
G_DARK = hexc("#428b4b")
G_DEEP = hexc("#377a45")
G_LIGHT = hexc("#5aad5a")
G_HI = hexc("#78c468")
SAND_HI = hexc("#ecd896")
SAND = hexc("#d9bd77")
SAND_MID = hexc("#c4a45c")
SAND_EDGE = hexc("#9a7c42")
WATER_D = hexc("#255fae")
WATER_M = hexc("#3480d0")
WATER_L = hexc("#59a8e8")
WATER_HI = hexc("#a8e0f8")
MUD = hexc("#8a7a4c")
MUD_D = hexc("#6f6a40")
DIRT = hexc("#b3925e")
DIRT_D = hexc("#9a7a4c")
DIRT_RIM = hexc("#6f5636")
WOOD_D = hexc("#4e3222")
WOOD = hexc("#8a5a32")
WOOD_L = hexc("#b8824a")
STONE_D = hexc("#5a6a8a")
STONE = hexc("#8ca0c0")
STONE_L = hexc("#b8c8e0")
STONE_HI = hexc("#dbe6f4")
OUT = hexc("#1a2438")
TREE_D = hexc("#0e3a30")
TREE_C1 = hexc("#17553c")
TREE_C2 = hexc("#227a4a")
TREE_C3 = hexc("#369a52")
TREE_C4 = hexc("#5cc262")
BANK_SHADOW = hexc("#1b3a5c")
CAMP_GEMS = {
    "blue": (hexc("#2c6be0"), hexc("#b0e8ff"), hexc("#1c3f8f")),
    "green": (hexc("#4cc85a"), hexc("#d8ffb0"), hexc("#26753c")),
    "purple": (hexc("#a05cd8"), hexc("#f0c8ff"), hexc("#5c2c8f")),
    "red": (hexc("#d63b34"), hexc("#ffd08a"), hexc("#7a1f2b")),
    "yellow": (hexc("#ffd23e"), hexc("#fff8c0"), hexc("#a87a1c")),
}


def _h(x, y, s=0):
    n = (x * 374761393 + y * 668265263 + s * 982451653) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0


def _k_base(s):
    if s <= 0.0:
        return 0.0
    if s >= 1104.0:
        s = 1104.0
    for i in range(len(RIVER_TABLE) - 1):
        a0, av = RIVER_TABLE[i]
        b0, bv = RIVER_TABLE[i + 1]
        if a0 <= s <= b0:
            t = (s - a0) / max(0.001, b0 - a0)
            t = t * t * (3.0 - 2.0 * t)
            return av + (bv - av) * t
    return 0.0


def river_k(s):
    if s < 0.0:
        s = 0.0
    elif s > 2208.0:
        s = 2208.0
    if s > 1104.0:
        return -_k_base(2208.0 - s)
    return _k_base(s)


# tables indexed by x + y (integer s = idx / 2): centreline k and water half width
K_TAB = [river_k(i * 0.5) for i in range(2 * W + 1)]
WB_TAB = [RIVER_HALF + 3.0 * math.sin((i * 0.5) * 0.018) + 5.0 for i in range(2 * W + 1)]


def river_point(s, k):
    return (s + k * SQ2, s - k * SQ2)


# --- lane geometry ---------------------------------------------------------
def _line(pts, a, b, step):
    dx = b[0] - a[0]
    dy = b[1] - a[1]
    n = max(1, int(math.ceil(math.hypot(dx, dy) / max(1.0, step))))
    for i in range(1, n + 1):
        pts.append((a[0] + dx * i / n, a[1] + dy * i / n))


def _arc(pts, c, r, a0, a1, steps):
    for i in range(1, steps + 1):
        a = a0 + (a1 - a0) * i / steps
        pts.append((c[0] + math.cos(a) * r, c[1] + math.sin(a) * r))


def _lane_centerline(lane):
    pts = []
    if lane == 0:  # top: blue base -> left edge -> TL arc -> top edge -> red base
        pts.append((286.0, 1840.0))     # connector inside the blue plaza
        pts.append((286.0, 1720.0))
        pts.append((TOP_LANE_X, 1720.0))
        pts.append((TOP_LANE_X, 420.0))
        _arc(pts, CORNER_TL, LANE_CORNER_R, math.pi, math.pi * 1.5, 16)
        _line(pts, (420.0, TOP_LANE_Y), (1640.0, TOP_LANE_Y), 110.0)
        _line(pts, (1640.0, TOP_LANE_Y), (1918.0, 290.0), 130.0)
    elif lane == 1:  # mid diagonal
        pts.append((380.0, 1828.0))     # connector inside the blue plaza
        pts.append((470.0, 1738.0))
        _line(pts, (470.0, 1738.0), (1738.0, 470.0), 110.0)
        _line(pts, (1738.0, 470.0), (1918.0, 290.0), 130.0)
    else:  # bottom: blue base -> bottom edge -> BR arc -> right edge -> red base
        pts.append((410.0, 1920.0))     # connector inside the blue plaza
        pts.append((540.0, 1920.0))
        pts.append((540.0, BOT_LANE_Y))
        pts.append((CORNER_BR[0], BOT_LANE_Y))
        _arc(pts, CORNER_BR, LANE_CORNER_R, math.pi * 0.5, 0.0, 16)
        _line(pts, (RIGHT_LANE_X, CORNER_BR[1]), (RIGHT_LANE_X, 488.0), 110.0)
        _line(pts, (RIGHT_LANE_X, 488.0), (1918.0, 290.0), 130.0)
    return pts


LANE_POLYS = [_lane_centerline(0), _lane_centerline(1), _lane_centerline(2)]


def _build_segs(polys):
    segs = []
    for lane, pts in enumerate(polys):
        base = 0.0
        for i in range(len(pts) - 1):
            x1, y1 = pts[i]
            x2, y2 = pts[i + 1]
            dx = x2 - x1
            dy = y2 - y1
            ln = math.hypot(dx, dy)
            if ln < 0.0001:
                continue
            segs.append((x1, y1, dx, dy, 1.0 / (dx * dx + dy * dy), ln, base, lane))
            base += ln
    return segs


LANE_SEGS = _build_segs(LANE_POLYS)


def lane_field(x, y):
    """Nearest lane point. Returns (dist, along, lane, qx, qy)."""
    best = 1e18
    bi = 0
    bt = 0.0
    for i, (x1, y1, dx, dy, inv, ln, base, lane) in enumerate(LANE_SEGS):
        t = ((x - x1) * dx + (y - y1) * dy) * inv
        if t < 0.0:
            t = 0.0
        elif t > 1.0:
            t = 1.0
        qx = x1 + dx * t - x
        qy = y1 + dy * t - y
        d2 = qx * qx + qy * qy
        if d2 < best:
            best = d2
            bi = i
            bt = t
    x1, y1, dx, dy, inv, ln, base, lane = LANE_SEGS[bi]
    qx = x1 + dx * bt
    qy = y1 + dy * bt
    return math.sqrt(best), base + bt * ln, lane, qx, qy


def _lane_hw(along):
    return LANE_HALF + 1.8 * math.sin(along * 0.021) + 1.2 * math.sin(along * 0.053 + 1.0)


# ---------------------------------------------------------------------------
# grass
# ---------------------------------------------------------------------------
def draw_grass(img):
    p = img.p
    c_base = G_BASE
    c_dark = mix(G_BASE, G_DARK, 0.75)
    c_light = mix(G_BASE, G_LIGHT, 0.8)
    c_band = mix(G_BASE, G_LIGHT, 0.5)
    hfun = _h
    for by in range(0, H, 4):
        band = (by // 24) % 2
        band_row = ((by + band * 6) % 48) < 4
        r0 = p[by]
        r1 = p[by + 1]
        r2 = p[by + 2]
        r3 = p[by + 3]
        byb = by >> 2
        for bx in range(0, W, 4):
            h = hfun(bx >> 2, byb, 1)
            if h < 0.15:
                c = c_dark
            elif h > 0.87:
                c = c_light
            else:
                c = c_base
            if band_row and hfun(bx >> 3, by // 24, 5) > 0.55:
                c = c_band
            cell = (c, c, c, c)
            r0[bx:bx + 4] = cell
            r1[bx:bx + 4] = cell
            r2[bx:bx + 4] = cell
            r3[bx:bx + 4] = cell


def draw_flower(img, x, y, petal, center=None):
    center = center or hexc("#ffe070")
    img.set(x, y - 1, petal)
    img.set(x - 1, y, petal)
    img.set(x + 1, y, petal)
    img.set(x, y + 1, petal)
    img.set(x, y, center)


def draw_rock(img, cx, cy, r):
    p = img.p
    for y in range(max(0, cy - r), min(H, cy + r + 1)):
        row = p[y]
        dy = (y - cy) / float(r)
        for x in range(max(0, cx - r - 1), min(W, cx + r + 2)):
            dx = (x - cx) / float(r + 0.5)
            d = dx * dx + dy * dy
            if d <= 1.0:
                c = STONE_D
                if dx + dy < -0.5:
                    c = STONE
                if dx + dy < -1.0:
                    c = STONE_L
                row[x] = c
            elif d <= 1.35:
                row[x] = OUT


def draw_bush(img, cx, cy, r, rnd):
    p = img.p
    for y in range(max(0, cy - r), min(H, cy + r + 1)):
        row = p[y]
        dy = (y - cy) / (r * 0.8)
        for x in range(max(0, cx - r), min(W, cx + r + 1)):
            dx = (x - cx) / float(r)
            d = dx * dx + dy * dy
            if d <= 1.0:
                c = G_DEEP
                if d < 0.72:
                    c = hexc("#2c7a48")
                if dx + dy < -0.35 and d < 0.8:
                    c = G_LIGHT
                if dx + dy < -0.85 and d < 0.6:
                    c = G_HI
                row[x] = c
            elif d <= 1.0 + 2.4 / r:
                row[x] = hexc("#1c4f3c")
    img.set(cx - r // 2, cy - r // 2, G_HI)
    img.set(cx + r // 3, cy - r // 2 + 1, G_HI)


def draw_tall_grass(img, cx, cy, rx, ry, rnd):
    p = img.p
    for y in range(max(0, cy - ry), min(H, cy + ry + 1)):
        row = p[y]
        ny = (y - cy) / float(ry)
        ny2 = ny * ny
        if ny2 > 1.0:
            continue
        for x in range(max(0, cx - rx), min(W, cx + rx + 1)):
            nx = (x - cx) / float(rx)
            if nx * nx + ny2 <= 1.0:
                row[x] = G_DEEP if _h(x, y, 9) < 0.65 else G_DARK
    for _ in range(int(rx * ry / 5)):
        a = rnd.random() * math.tau
        r = math.sqrt(rnd.random()) * 0.92
        x = int(cx + math.cos(a) * rx * r)
        y = int(cy + math.sin(a) * ry * r)
        hgt = rnd.randint(3, 6)
        col = G_DEEP
        tip = rnd.choice([G_LIGHT, G_HI, G_LIGHT])
        for k in range(hgt):
            img.set(x, y - k, col)
        img.set(x, y - hgt, tip)
        if hgt > 4:
            img.set(x + 1, y - hgt + 1, tip)
            img.set(x - 1, y - hgt + 2, G_HI)


# ---------------------------------------------------------------------------
# trees + forest border
# ---------------------------------------------------------------------------
def draw_trunk(img, cx, top, bottom):
    if top < 0:
        top = 0
    if bottom > H:
        bottom = H
    if bottom <= top:
        return
    img.rect(cx - 4, top, 9, bottom - top, OUT)
    img.rect(cx - 3, top, 7, bottom - top, WOOD)
    img.rect(cx - 3, top, 2, bottom - top, WOOD_L)
    img.rect(cx + 1, top, 2, bottom - top, WOOD_D)
    if bottom + 3 <= H:
        img.rect(cx - 5, bottom - 4, 11, 4, WOOD_D)
        img.rect(cx - 5, bottom - 1, 11, 1, OUT)


def draw_tree_canopy(img, cx, cy, r, rnd):
    p = img.p
    blobs = [(cx, cy, r)]
    for _ in range(3):
        a = rnd.random() * math.tau
        rr = r * rnd.uniform(0.45, 0.62)
        blobs.append((cx + math.cos(a) * r * 0.62, cy + math.sin(a) * r * 0.45, rr))
    # outline pass
    for bx, by, br in blobs:
        ext = br + 1.6
        inv = 1.0 / ext
        xa = max(0, int(bx - ext))
        xb = min(W - 1, int(bx + ext))
        ya = max(0, int(by - ext))
        yb = min(H - 1, int(by + ext))
        for y in range(ya, yb + 1):
            ny = (y - by) * inv
            ny2 = ny * ny
            if ny2 > 1.0:
                continue
            row = p[y]
            for x in range(xa, xb + 1):
                nx = (x - bx) * inv
                if nx * nx + ny2 <= 1.0:
                    row[x] = TREE_D
    # fill pass, lit from the top-left
    for bx, by, br in blobs:
        inv = 1.0 / br
        inv2 = 1.0 / (br * br)
        xa = max(0, int(bx - br))
        xb = min(W - 1, int(bx + br))
        ya = max(0, int(by - br))
        yb = min(H - 1, int(by + br))
        for y in range(ya, yb + 1):
            ny = (y - by) * inv
            ny2 = ny * ny
            if ny2 > 1.0:
                continue
            row = p[y]
            for x in range(xa, xb + 1):
                nx = (x - bx) * inv
                d = nx * nx + ny2
                if d > 1.0:
                    continue
                lit = -(nx * 0.75 + ny * 0.85)
                c = TREE_C1
                if lit > 0.15:
                    c = TREE_C2
                if lit > 0.55:
                    c = TREE_C3
                if lit > 0.9 and _h(x, y, 3) > 0.35:
                    c = TREE_C4
                elif lit > 0.4 and _h(x, y, 7) < 0.26:
                    c = TREE_C1
                if d > 0.8:
                    c = mix(c, TREE_C1, 0.55)
                row[x] = c


def draw_forest(img):
    # dark forest floor under the canopy rows
    p = img.p
    floor = hexc("#123a2c")
    for y in range(0, 86):
        r = p[y]
        r[0:86] = [floor] * 86
        r[W - 86:W] = [floor] * 86
        r[86:W - 86] = [floor] * (W - 172)
    for y in range(H - 86, H):
        r = p[y]
        r[0:86] = [floor] * 86
        r[W - 86:W] = [floor] * 86
        r[86:W - 86] = [floor] * (W - 172)
    rnd = random.Random(5)

    def row_h(y, r, step, jitter=4):
        x = -10 + rnd.randint(0, 12)
        while x < W + 20:
            cy = y + rnd.randint(-jitter, jitter)
            jr = r + rnd.randint(-3, 4)
            draw_tree_canopy(img, x, cy, jr, rnd)
            x += step + rnd.randint(-5, 7)

    def row_v(x, r, step, jitter=4):
        y = 40 + rnd.randint(0, 12)
        while y < H - 20:
            cx = x + rnd.randint(-jitter, jitter)
            jr = r + rnd.randint(-3, 4)
            draw_tree_canopy(img, cx, y, jr, rnd)
            y += step + rnd.randint(-5, 7)

    # top & bottom rows: far -> near, sparse inner row
    for y, r, step in ((-6, 26, 44), (20, 24, 46), (46, 21, 50)):
        row_h(y, r, step)
    row_h(68, 17, 84)
    for y, r, step in ((H + 6, 26, 46), (H - 20, 24, 46), (H - 46, 21, 50)):
        row_h(y, r, step)
    row_h(H - 68, 17, 84)
    # left & right sides (skip the corners already covered)
    floor_x = [-6, 20, 46]
    for x, r, step in ((-6, 26, 44), (20, 24, 46), (46, 21, 50)):
        row_v(x, r, step)
    row_v(68, 17, 84)
    for x, r, step in ((W + 6, 26, 44), (W - 20, 24, 46), (W - 46, 21, 50)):
        row_v(x, r, step)
    row_v(W - 68, 17, 84)


def draw_frame(img):
    p = img.p

    def band_h(y0, y1):
        for y in range(y0, y1):
            row = p[y]
            for x in range(84, W - 84):
                if x < 86 or x >= W - 86:
                    continue
                if y == y0:
                    c = OUT
                elif y == y0 + 1:
                    c = STONE_HI
                elif y == y1 - 1:
                    c = OUT
                elif y == y1 - 2:
                    c = STONE_D
                else:
                    c = STONE if ((x // 30) % 2 == 0) else mix(STONE, STONE_L, 0.18)
                row[x] = c

    # top band y 84..92 and bottom band
    for x in range(84, W - 84):
        for y in range(84, 93):
            if y == 84 or y == 92:
                c = OUT
            elif y == 85 or y == 86:
                c = STONE_HI if ((x // 30) % 2 == 0) else STONE_L
            elif y == 91:
                c = STONE_D
            else:
                c = STONE if ((x // 30) % 2 == 0) else mix(STONE, STONE_L, 0.18)
            p[y][x] = c
            p[H - 1 - y][x] = c
    for y in range(84, H - 84):
        for x in range(84, 93):
            if x == 84 or x == 92:
                c = OUT
            elif x == 85 or x == 86:
                c = STONE_HI if ((y // 30) % 2 == 0) else STONE_L
            elif x == 91:
                c = STONE_D
            else:
                c = STONE if ((y // 30) % 2 == 0) else mix(STONE, STONE_L, 0.18)
            p[y][x] = c
            p[y][W - 1 - x] = c


# ---------------------------------------------------------------------------
# base plazas + fountains
# ---------------------------------------------------------------------------
TEAM_INLAY = [
    (hexc("#1c3f8f"), hexc("#2c6be0"), hexc("#54a8ff"), hexc("#b0e8ff")),
    (hexc("#7a1f2b"), hexc("#d63b34"), hexc("#ff6b4a"), hexc("#ffd08a")),
]


def draw_stripe(img, x0, y0, x1, y1, cols):
    """Team-coloured inlaid stone stripe (5 px wide) from (x0,y0) to (x1,y1)."""
    dark, mid, lite, hi = cols
    dx = x1 - x0
    dy = y1 - y0
    ln = math.hypot(dx, dy)
    if ln < 1.0:
        return
    ux = dx / ln
    uy = dy / ln
    px = -uy
    py = ux
    steps = int(ln)
    p = img.p
    for i in range(steps + 1):
        cx = x0 + ux * i
        cy = y0 + uy * i
        for k in range(-2, 3):
            x = int(round(cx + px * k))
            y = int(round(cy + py * k))
            if x < 0 or x >= W or y < 0 or y >= H:
                continue
            if abs(k) == 2:
                c = dark
            elif abs(k) == 1:
                c = mid
            else:
                c = hi if (i % 14) < 3 else lite
            p[y][x] = c


def draw_plaza(img, cx, cy, team):
    inlay_d, inlay, inlay_l, inlay_hi = TEAM_INLAY[team]
    rx = PLAZA_RX
    ry = PLAZA_RY
    p = img.p
    xa = int(cx - rx) - 2
    xb = int(cx + rx) + 2
    ya = int(cy - ry) - 2
    yb = int(cy + ry) + 2
    for y in range(ya, yb + 1):
        row = p[y]
        ny = (y - cy) / ry
        ny2 = ny * ny
        for x in range(xa, xb + 1):
            nx = (x - cx) / rx
            d = nx * nx + ny2
            if d > 1.0:
                continue
            tx = (x + 100) // 16
            ty = (y + 100 + ((tx & 1) * 8)) // 16
            mortar = ((x + 100) % 16 == 0) or ((y + 100 + ((tx & 1) * 8)) % 16 == 0)
            tv = _h(tx, ty, 13)
            c = STONE
            if tv < 0.25:
                c = mix(STONE, STONE_D, 0.35)
            elif tv > 0.8:
                c = mix(STONE, STONE_L, 0.45)
            if mortar:
                c = mix(c, STONE_D, 0.7)
            if d > 0.90:
                c = STONE_L if (nx + ny) < 0 else STONE_D
            if d > 0.965:
                c = OUT if (nx + ny) < 0.25 else STONE_D
            if d > 0.84 and _h(x // 3, y // 3, 17) > 0.86:
                c = G_DEEP
            row[x] = c
    # inner decorative ring
    for a in range(0, 720):
        ang = a * math.pi / 360.0
        nx = math.cos(ang)
        ny = math.sin(ang)
        for (r, col, skip) in ((0.80, inlay_d, 6), (0.76, inlay, 4), (0.72, inlay_l, 2)):
            if a % skip == 0:
                x = int(cx + nx * rx * r)
                y = int(cy + ny * ry * r)
                img.set(x, y, col)
                img.set(x, y + 1, col)
    # radial team stripes toward the three lane entrances
    if team == 0:
        dirs = [(0.0, -1.0), (SQ2, -SQ2), (1.0, 0.0)]
    else:
        dirs = [(0.0, 1.0), (-SQ2, SQ2), (-1.0, 0.0)]
    cols = (inlay_d, inlay, inlay_l, inlay_hi)
    for ux, uy in dirs:
        r0, r1 = 0.36, 0.93
        draw_stripe(img, cx + ux * rx * r0, cy + uy * ry * r0, cx + ux * rx * r1, cy + uy * ry * r1, cols)
    # centre emblem diamond
    for (ox, oy, col) in ((0, -8, inlay_d), (0, 8, inlay_d), (-9, 0, inlay_d), (9, 0, inlay_d),
                          (0, -6, inlay), (0, 6, inlay), (-6, -2, inlay), (6, 2, inlay),
                          (-2, -6, inlay), (2, 6, inlay), (-6, 2, inlay), (6, -2, inlay),
                          (-3, -3, inlay_l), (3, -3, inlay_l), (-3, 3, inlay_l), (3, 3, inlay_l),
                          (-1, -1, inlay_hi), (1, -1, inlay_hi), (-1, 1, inlay_hi), (1, 1, inlay_hi),
                          (0, -4, inlay_l), (0, 4, inlay_l), (-4, 0, inlay_l), (4, 0, inlay_l)):
        img.set(int(cx) + ox, int(cy) + oy, col)
    # soft shadow line under the lower rim
    for x in range(int(cx - rx) + 6, int(cx + rx) - 6):
        nx = (x - cx) / rx
        if abs(nx) < 0.96:
            y = int(cy + math.sqrt(max(0.0, 1.0 - nx * nx)) * ry)
            if 1 <= y + 1 < H - 1:
                p[y + 1][x] = mix(p[y + 1][x], hexc("#1c3a34"), 0.55)


def draw_fountain(img, cx, cy, team):
    cx = int(round(cx))
    cy = int(round(cy))
    p = img.p
    # basin: ellipse rx=22, ry=13
    for y in range(max(0, cy - 16), min(H, cy + 17)):
        row = p[y]
        ny = (y - cy) / 13.0
        for x in range(max(0, cx - 25), min(W, cx + 26)):
            nx = (x - cx) / 22.0
            d = nx * nx + ny * ny
            if d <= 1.0:
                c = STONE_L if ny < -0.2 else STONE
                if d > 0.82:
                    c = STONE_D if ny > 0 else STONE_HI
                if d > 0.94:
                    c = OUT
                row[x] = c
            elif d <= 1.12:
                row[x] = OUT
    for a in range(20, 160, 3):
        ang = a * math.pi / 180.0
        img.set(int(cx + math.cos(ang) * 20), int(cy + math.sin(ang) * 11), STONE_HI)
    # water
    for y in range(max(0, cy - 11), min(H, cy + 12)):
        row = p[y]
        ny = (y - cy) / 10.0
        for x in range(max(0, cx - 20), min(W, cx + 21)):
            nx = (x - cx) / 18.0
            d = nx * nx + ny * ny
            if d <= 1.0:
                c = WATER_M
                if d > 0.72:
                    c = WATER_D
                if _h(x // 2, y, 4) > 0.86 and d < 0.8:
                    c = WATER_L
                if d < 0.38:
                    c = WATER_L
                row[x] = c
    # centre pedestal + spout
    img.rect(cx - 4, cy - 5, 9, 11, OUT)
    img.rect(cx - 3, cy - 4, 7, 9, STONE_L)
    img.rect(cx - 3, cy - 4, 2, 9, STONE_HI)
    img.rect(cx + 1, cy - 4, 3, 9, STONE_D)
    img.rect(cx - 2, cy - 9, 5, 5, OUT)
    img.rect(cx - 1, cy - 8, 3, 4, WATER_HI)
    gem = hexc("#2c6be0") if team == 0 else hexc("#d63b34")
    gem_hi = hexc("#b0e8ff") if team == 0 else hexc("#ffd08a")
    img.set(cx, cy, gem)
    img.set(cx, cy - 1, gem_hi)
    img.set(cx - 1, cy, gem)
    img.set(cx + 1, cy, gem)
    for ox, oy in ((0, -13), (-4, -11), (4, -11), (-7, -8), (7, -8), (-2, -7), (2, -7)):
        img.set(cx + ox, cy + oy, WATER_HI if (ox + oy) % 2 == 0 else WATER_L)
    for a in range(0, 360, 12):
        ang = a * math.pi / 180.0
        img.set(int(cx + math.cos(ang) * 12), int(cy + 2 + math.sin(ang) * 6), WATER_HI if a % 24 == 0 else WATER_L)


# ---------------------------------------------------------------------------
# jungle camps, trails and props
# ---------------------------------------------------------------------------
TRAILS = []      # (x1, y1, x2, y2) dirt paths from camp to nearest lane


def _seg_dist2(x, y, x1, y1, x2, y2):
    dx = x2 - x1
    dy = y2 - y1
    inv = 1.0 / max(0.0001, dx * dx + dy * dy)
    t = ((x - x1) * dx + (y - y1) * dy) * inv
    if t < 0.0:
        t = 0.0
    elif t > 1.0:
        t = 1.0
    qx = x1 + dx * t - x
    qy = y1 + dy * t - y
    return qx * qx + qy * qy


def _trail_dist(x, y):
    best = 1e9
    for (x1, y1, x2, y2) in TRAILS:
        d2 = _seg_dist2(x, y, x1, y1, x2, y2)
        if d2 < best:
            best = d2
    return math.sqrt(best)


def build_trails():
    TRAILS.clear()
    for (cx, cy) in CAMP_SITES:
        d, along, lane, qx, qy = lane_field(cx, cy)
        # start the trail at the pad rim, end at the lane centre point
        vx = qx - cx
        vy = qy - cy
        ln = math.hypot(vx, vy)
        if ln < 1.0:
            continue
        sx = cx + vx / ln * 30.0
        sy = cy + vy / ln * 30.0
        TRAILS.append((sx, sy, qx, qy))


def draw_trail(img, x1, y1, x2, y2, rnd):
    p = img.p
    dx = x2 - x1
    dy = y2 - y1
    ln = math.hypot(dx, dy)
    if ln < 1.0:
        return
    ux = dx / ln
    uy = dy / ln
    px = -uy
    py = ux
    hw = 9.0
    # capsule walk with wobbling edges
    steps = int(ln / 0.75)
    for i in range(steps + 1):
        t = i / float(max(1, steps))
        cxp = x1 + dx * t
        cyp = y1 + dy * t
        wob = 1.2 * math.sin(t * ln * 0.07 + 0.5)
        for k in range(-12, 13):
            off = k + 0.0
            if abs(off) > hw + 1.0 + wob:
                continue
            x = int(round(cxp + px * off))
            y = int(round(cyp + py * off))
            if x < 0 or x >= W or y < 0 or y >= H:
                continue
            if abs(off) > hw - 1.5 + wob:
                c = DIRT_RIM
            elif _h(x // 2, y // 2, 27) > 0.82:
                c = DIRT_D
            else:
                c = DIRT
            row = p[y]
            # feather edge into grass with dither
            if c == DIRT_RIM and _h(x, y, 28) > 0.45:
                continue
            row[x] = c


def draw_camp_pad(img, cx, cy, color_key, rnd):
    p = img.p
    rx = 40.0
    ry = 31.0
    xa = int(cx - rx) - 3
    xb = int(cx + rx) + 3
    ya = int(cy - ry) - 3
    yb = int(cy + ry) + 3
    for y in range(max(0, ya), min(H, yb + 1)):
        row = p[y]
        ny = (y - cy) / ry
        ny2 = ny * ny
        for x in range(max(0, xa), min(W, xb + 1)):
            nx = (x - cx) / rx
            d = nx * nx + ny2
            if d <= 0.84:
                c = DIRT
                if _h(x // 2, y // 2, 29) > 0.80:
                    c = DIRT_D
                if nx * 0.7 + ny * 0.9 > 0.25:
                    c = mix(c, DIRT_D, 0.35)
                row[x] = c
            elif d <= 1.0:
                c = DIRT_RIM
                if _h(x, y, 30) > 0.5 and d > 0.96:
                    c = OUT
                row[x] = c
            elif d <= 1.10:
                h = _h(x, y, 31)
                if h > 0.45:
                    row[x] = mix(row[x], G_DEEP, 0.6)
    # carved stone rune ring (sanctuary buff arena)
    gem_c, hi_c, dark_c = CAMP_GEMS[color_key]
    for a in range(0, 360, 6):
        ang = a * math.pi / 180.0
        ox = int(cx + math.cos(ang) * 35)
        oy = int(cy + math.sin(ang) * 27)
        if a % 30 == 0:
            img.rect(ox - 2, oy - 2, 4, 4, STONE_D)
            img.set(ox, oy, gem_c)
        else:
            img.set(ox, oy, STONE if (a // 6) % 2 == 0 else DIRT_RIM)
    # inner rune circle
    for a in range(0, 360, 8):
        ang = a * math.pi / 180.0
        x = int(cx + math.cos(ang) * 25)
        y = int(cy + math.sin(ang) * 18)
        img.set(x, y, mix(gem_c, DIRT_D, 0.55) if a % 24 == 0 else DIRT_D)
    # coloured monster gem
    gem, hi, dark = CAMP_GEMS[color_key]
    for y in range(int(cy) - 14, int(cy) + 15):
        for x in range(int(cx) - 14, int(cx) + 15):
            dx = x - cx
            dy = y - cy
            if dx * dx + dy * dy <= 13.5 * 13.5:
                # little horned blob silhouette inside the gem disc
                c = gem
                if dx + dy < -6.0:
                    c = hi
                if dx * dx + dy * dy > 11.0 * 11.0:
                    c = OUT
                elif dx * dx + dy * dy > 9.0 * 9.0:
                    c = dark
                img.set(x, y, c)
    # two horns + eyes
    for (ox, oy) in ((-8, -13), (-7, -14), (-6, -13), (4, -14), (5, -13), (6, -14)):
        img.set(int(cx) + ox, int(cy) + oy, OUT)
    img.set(int(cx) - 4, int(cy) - 1, hexc("#fff8d8"))
    img.set(int(cx) + 3, int(cy) - 1, hexc("#fff8d0"))
    img.set(int(cx) - 4, int(cy), hexc("#fff8d8"))
    img.set(int(cx) + 3, int(cy), hexc("#fff8d0"))


def free_spot(x, y, lane_clear=92.0, river_extra=16.0, camp_clear=60.0, plaza_clear=1.12, trail_clear=17.0):
    if x < WALK_MIN + 40 or x > WALK_MAX - 40 or y < WALK_MIN + 40 or y > WALK_MAX - 40:
        return False
    idx = x + y
    k = (x - y) * SQ2
    if abs(k - K_TAB[idx]) < WB_TAB[idx] + river_extra:
        return False
    for (px, py) in BOSS_PITS:
        dx = (x - px) / (POOL_RX + river_extra)
        dy = (y - py) / (POOL_RY + river_extra)
        if dx * dx + dy * dy < 1.0:
            return False
    for (px, py) in PLAZA_CENTERS:
        dx = (x - px) / (PLAZA_RX * plaza_clear)
        dy = (y - py) / (PLAZA_RY * plaza_clear)
        if dx * dx + dy * dy < 1.0:
            return False
    if camp_clear > 0.0:
        for (px, py) in CAMP_SITES:
            if (x - px) * (x - px) + (y - py) * (y - py) < camp_clear * camp_clear:
                return False
    if trail_clear > 0.0 and _trail_dist(x, y) < trail_clear:
        return False
    d, along, lane, qx, qy = lane_field(x, y)
    if d < lane_clear:
        return False
    return True



def _draw_stone_wall_segment(img, x1, y1, x2, y2, thickness=15.0):
    """Draw a 3/4 top-down mossy stone ruin wall capsule with shadow, bevelled
    top cap, dark vertical face and ink outline (100% original pixel art)."""
    dx = x2 - x1
    dy = y2 - y1
    ln = math.hypot(dx, dy)
    if ln < 1.0:
        return
    inv = 1.0 / (dx * dx + dy * dy)
    r = thickness * 0.5
    wall_h = 6
    p = img.p
    xa = max(FRAME_IN, int(min(x1, x2) - r - 5))
    xb = min(W - FRAME_IN - 1, int(max(x1, x2) + r + 5))
    ya = max(FRAME_IN, int(min(y1, y2) - r - wall_h - 4))
    yb = min(H - FRAME_IN - 1, int(max(y1, y2) + r + 10))
    # Soft drop shadow south-east of the wall base
    for y in range(ya, yb + 1):
        row = p[y]
        for x in range(xa, xb + 1):
            lx = (x - 3.0) - x1
            ly = (y - 5.0) - y1
            t = max(0.0, min(1.0, (lx * dx + ly * dy) * inv))
            d = math.hypot(lx - dx * t, ly - dy * t)
            if d <= r + 1.5:
                row[x] = mix(row[x], OUT, 0.28)
    # Vertical dark stone face (extruded below the cap)
    for y in range(ya, yb + 1):
        row = p[y]
        for x in range(xa, xb + 1):
            d = 999.0
            for step in range(wall_h + 1):
                lx = x - x1
                ly = (y + step) - y1
                t = max(0.0, min(1.0, (lx * dx + ly * dy) * inv))
                ds = math.hypot(lx - dx * t, ly - dy * t)
                if ds < d:
                    d = ds
            if d <= r + 1.0:
                if d > r - 0.8:
                    row[x] = OUT
                else:
                    v = _h(x // 4, y // 4, 71)
                    c = mix(STONE_D, OUT, 0.35) if v < 0.4 else STONE_D
                    # Vertical brick seams
                    if (x + y // 3) % 12 == 0:
                        c = mix(c, OUT, 0.45)
                    # Moss creep near bottom edge
                    if _h(x // 3, y // 3, 73) > 0.72:
                        c = mix(c, TREE_C1, 0.65)
                    row[x] = c
    # Raised bevelled stone cap (shifted up by wall_h)
    for y in range(ya, yb + 1):
        row = p[y]
        for x in range(xa, xb + 1):
            lx = x - x1
            ly = (y + wall_h) - y1
            t = max(0.0, min(1.0, (lx * dx + ly * dy) * inv))
            d = math.hypot(lx - dx * t, ly - dy * t)
            if d <= r + 1.0:
                if d > r - 0.7:
                    row[x] = OUT
                elif d > r - 2.8:
                    row[x] = STONE_HI if (y + wall_h) < (y1 + dy * t) else STONE_D
                else:
                    v = _h(x // 5, y // 5, 75)
                    c = STONE
                    if v < 0.25:
                        c = mix(STONE, STONE_D, 0.35)
                    elif v > 0.78:
                        c = STONE_L
                    # Flagstone seams on cap
                    if (x % 14 == 0 or (y + wall_h) % 14 == 0) and _h(x // 2, y // 2, 77) > 0.35:
                        c = mix(c, STONE_D, 0.55)
                    # Moss patches on top
                    if _h(x // 3, y // 3, 79) > 0.80:
                        c = mix(c, G_DARK, 0.72)
                    row[x] = c


def draw_jungle_walls(img):
    """Place 8 rotationally-symmetric sculpted stone wall clusters separating
    the jungle lanes (layout rhythm inspired by classic 3-lane MOBA arenas)."""
    blue_walls = [
        # Upper-left jungle divider between top lane and blue buff
        (430.0, 690.0, 495.0, 760.0),
        (560.0, 995.0, 650.0, 1020.0),
        # Mid-left jungle wall flanking blue side mid & camp
        (780.0, 1140.0, 825.0, 1210.0),
        # Lower-left jungle divider above bottom lane
        (720.0, 1525.0, 795.0, 1560.0),
        (1060.0, 1690.0, 1155.0, 1665.0),
        # Outer flank ruin pillar wall near blue base jungle mouth
        (470.0, 1515.0, 520.0, 1475.0),
    ]
    all_walls = []
    for (x1, y1, x2, y2) in blue_walls:
        all_walls.append((x1, y1, x2, y2))
        all_walls.append((W - x1, H - y1, W - x2, H - y2))
    for (x1, y1, x2, y2) in all_walls:
        mx = (x1 + x2) * 0.5
        my = (y1 + y2) * 0.5
        if not free_spot(int(mx), int(my), lane_clear=76.0, river_extra=18.0, camp_clear=54.0, plaza_clear=1.18, trail_clear=0.0):
            continue
        _draw_stone_wall_segment(img, x1, y1, x2, y2, thickness=15.0)


def draw_bush_clusters(img, rnd):
    """Place 180-deg symmetric tall-grass ambush bush clusters around river
    entrances, mid-lane flanks, boss pits and jungle buff arenas (36 total)."""
    blue_bushes = [
        # Mid lane river mouth & flanks
        (865.0, 1185.0, 22, 13), (995.0, 1355.0, 24, 13),
        (960.0, 1135.0, 20, 12), (765.0, 1315.0, 22, 13),
        # Top lane river & jungle entrances
        (400.0, 610.0, 22, 13), (400.0, 960.0, 24, 14),
        (410.0, 1190.0, 22, 13), (620.0, 825.0, 20, 12),
        # Bottom lane river & jungle entrances
        (960.0, 1795.0, 24, 14), (1185.0, 1795.0, 22, 13),
        (1410.0, 1795.0, 24, 14), (1320.0, 1595.0, 20, 12),
        # Blue buff & camp ambush bushes
        (615.0, 935.0, 20, 12), (565.0, 1330.0, 22, 13),
        (735.0, 1195.0, 20, 12), (935.0, 1585.0, 20, 12),
        # Boss pit flanking bushes (blue-facing upper pit & lower edge)
        (610.0, 675.0, 22, 13), (885.0, 920.0, 20, 12),
    ]
    for (cx, cy, rx, ry) in blue_bushes:
        draw_tall_grass(img, int(cx), int(cy), int(rx), int(ry), rnd)
        draw_tall_grass(img, int(W - cx), int(H - cy), int(rx), int(ry), rnd)


def draw_jungle_props(img, rnd):
    placed = []

    def far_enough(x, y, mind):
        for (px, py, pr) in placed:
            if (x - px) * (x - px) + (y - py) * (y - py) < (mind + pr) * (mind + pr):
                return False
        return True

    # tall grass patches (in 180-degree symmetric pairs)
    tries = 0
    count = 0
    while count < 26 and tries < 4000:
        tries += 1
        x = rnd.randint(150, W - 150)
        y = rnd.randint(150, H - 150)
        mx, my = W - x, H - y
        if not free_spot(x, y, lane_clear=96.0, camp_clear=66.0, trail_clear=20.0):
            continue
        if not free_spot(mx, my, lane_clear=96.0, camp_clear=66.0, trail_clear=20.0):
            continue
        if not far_enough(x, y, 52.0) or not far_enough(mx, my, 52.0):
            continue
        rx = rnd.randint(32, 46)
        ry = rnd.randint(12, 17)
        for (px, py) in ((x, y), (mx, my)):
            draw_tall_grass(img, px, py, rx, ry, rnd)
            placed.append((px, py, 24))
        count += 1
    # bushes
    count = 0
    tries = 0
    while count < 12 and tries < 3000:
        tries += 1
        x = rnd.randint(150, W - 150)
        y = rnd.randint(150, H - 150)
        mx, my = W - x, H - y
        if not free_spot(x, y, lane_clear=92.0, camp_clear=62.0, trail_clear=18.0):
            continue
        if not free_spot(mx, my, lane_clear=92.0, camp_clear=62.0, trail_clear=18.0):
            continue
        if not far_enough(x, y, 46.0) or not far_enough(mx, my, 46.0):
            continue
        r = rnd.randint(12, 17)
        for (px, py) in ((x, y), (mx, my)):
            draw_bush(img, px, py, r, rnd)
            placed.append((px, py, 22))
        count += 1
    # rock clusters
    count = 0
    tries = 0
    while count < 9 and tries < 3000:
        tries += 1
        x = rnd.randint(150, W - 150)
        y = rnd.randint(150, H - 150)
        mx, my = W - x, H - y
        if not free_spot(x, y, lane_clear=92.0, camp_clear=58.0, trail_clear=16.0):
            continue
        if not free_spot(mx, my, lane_clear=92.0, camp_clear=58.0, trail_clear=16.0):
            continue
        if not far_enough(x, y, 42.0) or not far_enough(mx, my, 42.0):
            continue
        for (px, py) in ((x, y), (mx, my)):
            draw_rock(img, px, py, rnd.randint(7, 10))
            if rnd.random() < 0.7:
                ox = rnd.randint(10, 16)
                oy = rnd.randint(-8, 8)
                if free_spot(px + ox, py + oy, lane_clear=90.0):
                    draw_rock(img, px + ox, py + oy, rnd.randint(4, 6))
            placed.append((px, py, 18))
        count += 1
    # small tree clumps in the jungle interior
    count = 0
    tries = 0
    while count < 6 and tries < 3000:
        tries += 1
        x = rnd.randint(220, W - 220)
        y = rnd.randint(220, H - 220)
        mx, my = W - x, H - y
        if not free_spot(x, y, lane_clear=112.0, river_extra=22.0, camp_clear=74.0, trail_clear=24.0):
            continue
        if not free_spot(mx, my, lane_clear=112.0, river_extra=22.0, camp_clear=74.0, trail_clear=24.0):
            continue
        if not far_enough(x, y, 70.0) or not far_enough(mx, my, 70.0):
            continue
        r = rnd.randint(17, 21)
        for (px, py) in ((x, y), (mx, my)):
            draw_trunk(img, px, py - 4, py + 12)
            draw_tree_canopy(img, px, py - r * 0.7, r, rnd)
            placed.append((px, py, 26))
        count += 1


# ---------------------------------------------------------------------------
# lanes (sand) painted as capsules along the centre lines
# ---------------------------------------------------------------------------
def paint_lanes(img):
    """Render all three lanes using a true minimum-distance field so segments
    blend seamlessly with zero overlapping rounded-cap arcs."""
    p = img.p
    INF = 9999.0
    R_PAD = 68.0
    R2 = R_PAD * R_PAD
    segs = []
    for lane in range(3):
        base = 0.0
        pts = LANE_POLYS[lane]
        for i in range(len(pts) - 1):
            x1, y1 = pts[i]
            x2, y2 = pts[i + 1]
            dx = x2 - x1
            dy = y2 - y1
            ln = math.hypot(dx, dy)
            if ln < 0.0001:
                continue
            segs.append((x1, y1, dx, dy, 1.0 / (dx * dx + dy * dy), ln, base))
            base += ln

    # Accumulate true min distance and matching `along` coordinate per pixel
    dist_buf = [INF] * (W * H)
    along_buf = [0.0] * (W * H)
    for (x1, y1, dx, dy, inv, ln, base) in segs:
        xa = max(0, int(min(x1, x1 + dx)) - 68)
        xb = min(W - 1, int(max(x1, x1 + dx)) + 69)
        ya = max(0, int(min(y1, y1 + dy)) - 68)
        yb = min(H - 1, int(max(y1, y1 + dy)) + 69)
        for y in range(ya, yb + 1):
            ly = y + 0.5 - y1
            moff = y * W
            for x in range(xa, xb + 1):
                lx = x + 0.5 - x1
                t = (lx * dx + ly * dy) * inv
                if t < 0.0:
                    t = 0.0
                elif t > 1.0:
                    t = 1.0
                qx = lx - dx * t
                qy = ly - dy * t
                d2 = qx * qx + qy * qy
                if d2 > R2:
                    continue
                idx = moff + x
                if d2 < dist_buf[idx]:
                    dist_buf[idx] = d2
                    along_buf[idx] = base + t * ln

    # Single-pass paint from the seamless distance field
    for y in range(H):
        row = p[y]
        moff = y * W
        for x in range(W):
            d2 = dist_buf[moff + x]
            if d2 >= R2:
                continue
            d = math.sqrt(d2)
            along = along_buf[moff + x]
            hw = LANE_HALF + 1.8 * math.sin(along * 0.021) + 1.2 * math.sin(along * 0.053 + 1.0)
            if d <= hw:
                if d > hw - 3.5:
                    # Subtle stone curb blocks along outer edge of lane
                    seg_mod = int(along) % 18
                    if seg_mod == 0:
                        c = mix(SAND_EDGE, OUT, 0.25)
                    elif d > hw - 2.0:
                        c = mix(SAND_EDGE, STONE_D, 0.35) if _h(int(along) // 18, y // 6, 41) > 0.38 else SAND_EDGE
                    else:
                        c = SAND_EDGE
                else:
                    v = _h(x // 3, y // 3, 21)
                    if d > hw - 7.5:
                        c = SAND_MID if v < 0.58 else SAND
                    else:
                        c = SAND
                        # Faint worn stone pavers down the centre strip
                        if abs(d) < 22.0 and ((int(along) % 24 == 0) or (int(d) % 14 == 0)) and _h(x // 4, y // 4, 24) > 0.55:
                            c = SAND_MID
                        elif v < 0.11:
                            c = SAND_MID
                        elif v > 0.90:
                            c = SAND_HI
                        elif 13.0 < d < 16.0 and _h(x // 4, y // 4, 22) > 0.50:
                            c = SAND_MID
                row[x] = c
            elif d <= hw + 2.4:
                if _h(x, y, 31) > 0.42:
                    row[x] = mix(row[x], SAND_EDGE, 0.62)
                else:
                    row[x] = mix(row[x], G_DEEP, 0.52)
    return segs


def draw_lane_pebbles(img, rnd):
    p = img.p
    for _ in range(1500):
        x = rnd.randint(200, W - 200)
        y = rnd.randint(200, H - 200)
        d, along, lane, qx, qy = lane_field(x, y)
        hw = _lane_hw(along)
        if d >= hw - 5.0:
            continue
        col = rnd.choice([SAND_EDGE, SAND_MID, SAND_HI, SAND_MID])
        p[y][x] = col
        if rnd.random() < 0.3 and x + 1 < W:
            p[y][x + 1] = col


# ---------------------------------------------------------------------------
# river (diagonal band + two oval boss pools) with muddy banks
# ---------------------------------------------------------------------------
def paint_river(img):
    p = img.p
    lo = FRAME_IN
    hi = W - 1 - FRAME_IN
    pools = [(BOSS_PITS[0][0], BOSS_PITS[0][1]), (BOSS_PITS[1][0], BOSS_PITS[1][1])]
    for y in range(lo, hi + 1):
        row = p[y]
        xa = max(lo, y - 252)
        xb = min(hi, y + 252)
        yc = y + 0.5
        for x in range(xa, xb + 1):
            idx = x + y
            k = (x - y) * SQ2
            wb = WB_TAB[idx]
            e = abs(k - K_TAB[idx]) - wb
            mode = 0
            tval = 0.0
            best_e = e
            if e > 0.0:
                # pool tests (only when the pixel is inside a pool bounding box)
                xc = x + 0.5
                for (px, py) in pools:
                    dx = xc - px
                    dy = yc - py
                    if -166.0 < dx < 166.0 and -133.0 < dy < 133.0:
                        ux = dx / POOL_RX
                        uy = dy / POOL_RY
                        uu = ux * ux + uy * uy
                        if uu < 1.42:
                            rho = math.sqrt(uu)
                            ep = (rho - 1.0) * POOL_RY
                            if ep < best_e:
                                best_e = ep
                                mode = 1
                                tval = rho
            if best_e > 7.5:
                continue
            if best_e <= 0.0:
                if mode == 0:
                    t = abs(k - K_TAB[idx]) / wb
                else:
                    t = tval
                c = WATER_M
                if t > 0.72:
                    c = WATER_D
                if t < 0.35:
                    c = mix(WATER_M, WATER_L, 0.45)
                rip = math.sin(y * 0.55 + math.sin(x * 0.21 + y * 0.07) * 2.2)
                if rip > 0.80 and 0.14 < t < 0.86:
                    c = WATER_L
                elif rip > 0.962 and 0.14 < t < 0.66:
                    c = WATER_HI
                if t > 0.90:
                    c = WATER_D
                    if _h(x, y, 6) > 0.72:
                        c = WATER_M
                row[x] = c
            elif best_e <= 1.4:
                row[x] = mix(row[x], BANK_SHADOW, 0.6)
            else:
                h = _h(x, y, 15)
                if best_e <= 3.5:
                    row[x] = MUD if h > 0.25 else MUD_D
                elif h > 0.55:
                    row[x] = mix(row[x], MUD, 0.55)
                else:
                    row[x] = mix(row[x], MUD_D, 0.35)
    # bank stones and reeds along the river (deterministic samples)
    rnd = random.Random(19)
    for _ in range(150):
        s = rnd.uniform(140.0, 2068.0)
        side = rnd.choice((-1.0, 1.0))
        idx = int(s * 2.0)
        wb = WB_TAB[min(len(WB_TAB) - 1, max(0, idx))]
        k = K_TAB[min(len(K_TAB) - 1, max(0, idx))] + side * (wb + rnd.randint(4, 7))
        px, py = river_point(s, k)
        x = int(px)
        y = int(py)
        if x < lo + 4 or x > hi - 4 or y < lo + 4 or y > hi - 4:
            continue
        # skip reeds/stones on lanes
        d, along, lane, qx, qy = lane_field(x, y)
        if d < 70.0:
            continue
        if rnd.random() < 0.45:
            draw_rock(img, x, y, rnd.randint(3, 5))
        else:
            for kk in range(rnd.randint(4, 7)):
                img.set(x, y - kk, hexc("#2f7a44") if kk < 3 else hexc("#5cc262"))
                img.set(x + 1, y - kk, hexc("#377a45"))
    # reeds around the boss pools
    for (pcx, pcy) in pools:
        for a in range(0, 360, 15):
            if rnd.random() < 0.45:
                continue
            ang = a * math.pi / 180.0
            x = int(pcx + math.cos(ang) * (POOL_RX + rnd.randint(4, 8)))
            y = int(pcy + math.sin(ang) * (POOL_RY + rnd.randint(3, 6)))
            if rnd.random() < 0.4:
                draw_rock(img, x, y, rnd.randint(3, 4))
            else:
                for kk in range(rnd.randint(4, 6)):
                    img.set(x, y - kk, hexc("#2f7a44") if kk < 3 else hexc("#5cc262"))
                    img.set(x + 1, y - kk, hexc("#377a45"))


BOSS_STYLE = [
    (hexc("#a05cd8"), hexc("#f0c8ff"), hexc("#5c2c8f")),
    (hexc("#3a8ce0"), hexc("#b0e8ff"), hexc("#1c4a8f")),
]


def draw_boss_dais(img):
    p = img.p
    for i, (cx, cy) in enumerate(BOSS_PITS):
        gem, hi, dark = BOSS_STYLE[i]
        icx = int(round(cx))
        icy = int(round(cy))
        # dashed rune ring around the pit
        for a in range(0, 720):
            ang = a * math.pi / 360.0
            x = int(round(cx + math.cos(ang) * 62.0))
            y = int(round(cy + math.sin(ang) * 46.0))
            if a % 10 < 6:
                img.set(x, y + 1, STONE_D)
                img.set(x, y, STONE_L if (math.cos(ang) + math.sin(ang)) < 0.0 else STONE)
            elif a % 10 == 7:
                img.set(x, y, STONE_HI)
        # slightly deeper water inside the ring
        for y in range(icy - 40, icy + 41):
            row = p[y]
            ny = (y - cy) / 38.0
            ny2 = ny * ny
            for x in range(icx - 54, icx + 55):
                nx = (x - cx) / 52.0
                if nx * nx + ny2 <= 1.0:
                    row[x] = mix(row[x], hexc("#14335f"), 0.34)
        # boss emblem blob
        for y in range(icy - 26, icy + 27):
            row = p[y]
            dy = y - cy
            for x in range(icx - 26, icx + 27):
                dx = x - cx
                dd = dx * dx + dy * dy
                if dd <= 22.0 * 22.0:
                    c = gem
                    if dx + dy < -8.0:
                        c = hi
                    elif dx + dy > 9.0 and dd < 300.0:
                        c = dark
                    if dd > 19.0 * 19.0:
                        c = OUT
                    row[x] = c
        # horns
        for ox, oy in ((-16, -19), (-15, -21), (-14, -22), (-13, -21), (-12, -19),
                       (-10, -20), (-9, -22), (-8, -23), (-7, -22), (-6, -20),
                       (4, -20), (5, -22), (6, -23), (7, -22), (8, -20),
                       (10, -19), (11, -21), (12, -22), (13, -21), (14, -19)):
            img.set(icx + ox, icy + oy, OUT)
        # eyes + mouth
        for ox, oy in ((-8, -5), (-7, -5), (-6, -5), (-8, -4), (-7, -4), (-6, -4),
                       (4, -5), (5, -5), (6, -5), (4, -4), (5, -4), (6, -4),
                       (-5, -3), (-4, -3), (3, -3), (4, -3)):
            img.set(icx + ox, icy + oy, hexc("#fff8d8"))
        img.set(icx - 3, icy + 7, dark)
        img.set(icx - 2, icy + 8, dark)
        img.set(icx - 1, icy + 8, dark)
        img.set(icx, icy + 8, dark)
        img.set(icx + 1, icy + 8, dark)
        img.set(icx + 2, icy + 7, dark)


# ---------------------------------------------------------------------------
# three stone bridges (oriented rectangles in river (s, k) space)
# ---------------------------------------------------------------------------
def draw_bridge(img, bs, half_s, half_k):
    p = img.p
    kc = river_k(bs)
    ccx, ccy = river_point(bs, kc)
    ext = (half_s + 6.0 + half_k + 5.0) * SQ2 + 3.0
    xa = max(0, int(ccx - ext))
    xb = min(W - 1, int(ccx + ext))
    ya = max(0, int(ccy - ext))
    yb = min(H - 1, int(ccy + ext))
    for y in range(ya, yb + 1):
        row = p[y]
        yc = y + 0.5
        for x in range(xa, xb + 1):
            xc = x + 0.5
            s = (xc + yc) * 0.5 - bs
            k = (xc - yc) * SQ2 - kc
            as_ = abs(s)
            ak = abs(k)
            if as_ > half_s + 5.0 or ak > half_k + 4.0:
                continue
            if as_ > half_s + 1.0 or ak > half_k + 1.0:
                row[x] = OUT
                continue
            if as_ > half_s - 1.0 or ak > half_k - 1.0:
                row[x] = STONE_D
                continue
            if as_ > half_s - 7.0:
                # parapet wall with crenel posts along the two long sides
                kk = k + half_k
                block = int((kk + 4.0) // 26.0)
                within = (kk + 4.0) - block * 26.0
                post = within < 9.0
                if post and as_ > half_s - 4.0:
                    row[x] = STONE_L if as_ > half_s - 2.0 else STONE
                elif as_ > half_s - 2.0:
                    row[x] = STONE_HI if (block & 1) == 0 else STONE_L
                elif as_ > half_s - 4.0:
                    row[x] = STONE
                else:
                    row[x] = STONE_D if (block & 1) == 0 else mix(STONE, STONE_D, 0.4)
                continue
            if ak > half_k - 6.0:
                # ramp steps at the two short ends
                stepped = int((ak - (half_k - 6.0)) / 2.0)
                if stepped == 0:
                    c = STONE_L
                elif stepped == 1:
                    c = STONE
                else:
                    c = STONE_D
                if (s + half_s) % 11.0 < 1.2:
                    c = mix(c, STONE_D, 0.5)
                row[x] = c
                continue
            # cobbled deck aligned to the bridge axis
            u = s + half_s - 7.0
            v = k + half_k - 6.0
            ci = int(u // 9.0)
            stag = 5.5 if (ci & 1) else 0.0
            vv = v + stag
            cj = int(vv // 11.0)
            lu = u - ci * 9.0
            lv = vv - cj * 11.0
            if lu < 1.0 or lv < 1.0:
                c = mix(STONE_D, OUT, 0.25)
            else:
                h = _h(ci, cj, 43)
                if h < 0.22:
                    c = mix(STONE, STONE_D, 0.45)
                elif h > 0.80:
                    c = mix(STONE, STONE_L, 0.55)
                else:
                    c = STONE
                if lu < 3.2 and lv < 2.6:
                    c = mix(c, STONE_HI, 0.45)
            row[x] = c


# ---------------------------------------------------------------------------
# interior decor (tufts + flowers on open grass, avoiding water/lanes/etc.)
# ---------------------------------------------------------------------------
def draw_decor(img, rnd):
    p = img.p
    petals = [hexc("#ffffff"), hexc("#ffe070"), hexc("#ff7a6a"), hexc("#ff9ad0"), hexc("#9ad0ff")]
    n = 0
    tries = 0
    while n < 2600 and tries < 30000:
        tries += 1
        x = rnd.randint(120, W - 126)
        y = rnd.randint(120, H - 120)
        if not free_spot(x, y, lane_clear=68.0, river_extra=13.0, camp_clear=44.0, plaza_clear=1.05, trail_clear=12.0):
            continue
        col = G_HI if rnd.random() < 0.45 else G_DEEP
        p[y][x] = col
        if x + 5 < W - 1:
            img.set(x + 1, y + 1, col)
            img.set(x + 2, y, col)
            if rnd.random() < 0.4:
                img.set(x + 4, y - 1, col)
                img.set(x + 5, y, col)
        n += 1
    n = 0
    tries = 0
    while n < 90 and tries < 6000:
        tries += 1
        x = rnd.randint(130, W - 140)
        y = rnd.randint(130, H - 130)
        if not free_spot(x, y, lane_clear=76.0, river_extra=14.0, camp_clear=48.0, plaza_clear=1.06, trail_clear=13.0):
            continue
        col = rnd.choice(petals)
        draw_flower(img, x, y, col)
        if rnd.random() < 0.5:
            draw_flower(img, x + rnd.randint(5, 14), y + rnd.randint(-4, 4), col)
        n += 1


# ---------------------------------------------------------------------------
# assembly
# ---------------------------------------------------------------------------
def build_bg():
    rnd = random.Random(77)
    img = Img(W, H, G_BASE)
    draw_grass(img)
    build_trails()
    for (x1, y1, x2, y2) in TRAILS:
        draw_trail(img, x1, y1, x2, y2, rnd)
    for i, (cx, cy) in enumerate(CAMP_SITES):
        draw_camp_pad(img, cx, cy, CAMP_COLORS[i], rnd)
    draw_jungle_props(img, random.Random(101))
    draw_jungle_walls(img)
    paint_lanes(img)
    draw_lane_pebbles(img, random.Random(8))
    draw_plaza(img, PLAZA_CENTERS[0][0], PLAZA_CENTERS[0][1], 0)
    draw_plaza(img, PLAZA_CENTERS[1][0], PLAZA_CENTERS[1][1], 1)
    draw_fountain(img, FOUNTAINS[0][0], FOUNTAINS[0][1], 0)
    draw_fountain(img, FOUNTAINS[1][0], FOUNTAINS[1][1], 1)
    paint_river(img)
    draw_boss_dais(img)
    for (bs, hs, hk) in BRIDGES:
        draw_bridge(img, bs, hs, hk)
    draw_bush_clusters(img, random.Random(303))
    draw_decor(img, random.Random(23))
    draw_forest(img)
    draw_frame(img)
    return img


if __name__ == "__main__":
    import os
    import time
    t0 = time.time()
    out = os.path.join(os.path.dirname(__file__), "preview")
    os.makedirs(out, exist_ok=True)
    bg = build_bg()
    print("built in %.1fs" % (time.time() - t0))
    bg.save(os.path.join(out, "bg_full.png"), rgb=True)
    # preview crops: blue base, river pool + left jungle, mid bridge, top-left
    # corner bridge, red base (each 480x480, native 480x270-friendly scale)
    bg.crop(92, 1600, 480, 480).save(os.path.join(out, "bg_crop_blue.png"), rgb=True)
    bg.crop(560, 560, 480, 480).save(os.path.join(out, "bg_crop_pool.png"), rgb=True)
    bg.crop(864, 864, 480, 480).save(os.path.join(out, "bg_crop_mid.png"), rgb=True)
    bg.crop(150, 150, 480, 480).save(os.path.join(out, "bg_crop_tl.png"), rgb=True)
    bg.crop(1636, 92, 480, 480).save(os.path.join(out, "bg_crop_red.png"), rgb=True)
    print("bg ok", bg.w, bg.h, "%.1fs" % (time.time() - t0))
