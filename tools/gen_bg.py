"""Generate the 1920x360 Emerald Lanes battlefield background (pure Python)."""
import math
import random
from pixlib import Img, hexc, mix

W, H = 1920, 360
LANE = [(228, 190), (330, 180), (400, 180), (620, 180), (770, 166), (960, 198),
        (1150, 166), (1300, 180), (1520, 180), (1692, 180), (1744, 190)]
BRIDGE_X = 960
BRIDGE_Y = 198
PLAZA_L = (176, 180)
PLAZA_R = (1744, 180)
FOUNTAINS = [(96, 180), (1824, 180)]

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
WOOD_D = hexc("#4e3222")
WOOD = hexc("#8a5a32")
WOOD_L = hexc("#b8824a")
WOOD_HI = hexc("#d8a868")
STONE_D = hexc("#5a6a8a")
STONE = hexc("#8ca0c0")
STONE_L = hexc("#b8c8e0")
STONE_HI = hexc("#dbe6f4")
OUT = hexc("#1a2438")


def _segments(pts):
    segs = []
    for i in range(len(pts) - 1):
        x1, y1 = pts[i]
        x2, y2 = pts[i + 1]
        dx, dy = x2 - x1, y2 - y1
        segs.append((x1, y1, dx, dy, 1.0 / (dx * dx + dy * dy)))
    return segs


SEGS = _segments(LANE)


def lane_dist(x, y):
    best = 1e9
    for (x1, y1, dx, dy, inv) in SEGS:
        t = ((x - x1) * dx + (y - y1) * dy) * inv
        if t < 0.0:
            t = 0.0
        elif t > 1.0:
            t = 1.0
        px = x1 + dx * t - x
        py = y1 + dy * t - y
        d = px * px + py * py
        if d < best:
            best = d
    return math.sqrt(best)


def _h(x, y, s=0):
    n = (x * 374761393 + y * 668265263 + s * 982451653) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0


# ---------------------------------------------------------------------------
# grass
# ---------------------------------------------------------------------------
def draw_grass(img):
    for y in range(H):
        band = (y // 24) % 2
        for x in range(W):
            h = _h(x // 4, y // 4, 1)
            c = G_BASE
            if h < 0.15:
                c = mix(G_BASE, G_DARK, 0.75)
            elif h > 0.87:
                c = mix(G_BASE, G_LIGHT, 0.8)
            # soft horizontal light bands
            if (y + band * 6) % 48 < 3 and _h(x // 8, y // 24, 5) > 0.55:
                c = mix(c, G_LIGHT, 0.5)
            img.p[y][x] = c
    # scattered grass blade tufts
    rnd = random.Random(11)
    for _ in range(1500):
        x = rnd.randint(2, W - 8)
        y = rnd.randint(58, H - 40)
        col = G_HI if rnd.random() < 0.45 else G_DEEP
        img.set(x, y, col); img.set(x + 1, y + 1, col); img.set(x + 2, y, col)
        if rnd.random() < 0.4:
            img.set(x + 4, y - 1, col); img.set(x + 5, y, col)


def draw_flower(img, x, y, petal, center=None):
    center = center or hexc("#ffe070")
    img.set(x, y - 1, petal); img.set(x - 1, y, petal); img.set(x + 1, y, petal); img.set(x, y + 1, petal)
    img.set(x, y, center)


def draw_grass_decor(img):
    rnd = random.Random(23)
    petals = [hexc("#ffffff"), hexc("#ffe070"), hexc("#ff7a6a"), hexc("#ff9ad0"), hexc("#9ad0ff")]
    # flower clusters away from lane
    zones = [(30, 430, 70, 108), (450, 700, 236, 268), (690, 900, 70, 140), (1010, 1250, 236, 270),
             (1020, 1260, 70, 132), (1340, 1460, 70, 110), (1300, 1560, 236, 270), (1560, 1700, 236, 268),
             (1560, 1700, 70, 108)]
    for (x0, x1, y0, y1) in zones:
        for _ in range(rnd.randint(7, 12)):
            x = rnd.randint(x0, x1); y = rnd.randint(y0, y1)
            if lane_dist(x, y) < 56:
                continue
            col = rnd.choice(petals)
            draw_flower(img, x, y, col)
            if rnd.random() < 0.5:
                draw_flower(img, x + rnd.randint(5, 14), y + rnd.randint(-4, 4), col)


def draw_tall_grass(img, cx, cy, rx, ry, rnd):
    for y in range(cy - ry, cy + ry + 1):
        for x in range(cx - rx, cx + rx + 1):
            nx = (x - cx) / rx; ny = (y - cy) / ry
            if nx * nx + ny * ny <= 1.0 and 0 <= x < W and 0 <= y < H:
                h = _h(x, y, 9)
                c = G_DEEP if h < 0.65 else G_DARK
                img.p[y][x] = c
    # blades
    for _ in range(int(rx * ry / 5)):
        a = rnd.random() * math.tau
        r = math.sqrt(rnd.random()) * 0.92
        x = int(cx + math.cos(a) * rx * r); y = int(cy + math.sin(a) * ry * r)
        hgt = rnd.randint(3, 6)
        col = G_DEEP
        tip = rnd.choice([G_LIGHT, G_HI, G_LIGHT])
        for k in range(hgt):
            img.set(x, y - k, col)
        img.set(x, y - hgt, tip)
        if hgt > 4:
            img.set(x + 1, y - hgt + 1, tip)
            img.set(x - 1, y - hgt + 2, G_HI)


def draw_bush(img, cx, cy, r, rnd):
    # rounded shrub with highlights
    for y in range(cy - r, cy + r + 1):
        for x in range(cx - r, cx + r + 1):
            dx = (x - cx) / r; dy = (y - cy) / (r * 0.8)
            d = dx * dx + dy * dy
            if d <= 1.0:
                c = G_DEEP
                if d < 0.72:
                    c = hexc("#2c7a48")
                if dx + dy < -0.35 and d < 0.8:
                    c = G_LIGHT
                if dx + dy < -0.85 and d < 0.6:
                    c = G_HI
                img.p[y][x] = c
            elif d <= 1.0 + 2.4 / r:
                img.p[y][x] = hexc("#1c4f3c")
    img.set(cx - r // 2, cy - r // 2, G_HI)
    img.set(cx + r // 3, cy - r // 2 + 1, G_HI)


def draw_rock(img, cx, cy, r):
    for y in range(cy - r, cy + r + 1):
        for x in range(cx - r - 1, cx + r + 2):
            dx = (x - cx) / (r + 0.5); dy = (y - cy) / r
            d = dx * dx + dy * dy
            if d <= 1.0:
                c = STONE_D
                if dx + dy < -0.5:
                    c = STONE
                if dx + dy < -1.0:
                    c = STONE_L
                img.p[y][x] = c
            elif d <= 1.35:
                img.p[y][x] = OUT


def draw_props(img):
    rnd = random.Random(41)
    for (cx, cy, rx, ry) in [(560, 108, 46, 15), (700, 250, 52, 16), (1120, 262, 40, 13),
                             (1230, 104, 44, 14), (1410, 112, 36, 12), (520, 252, 34, 11)]:
        draw_tall_grass(img, cx, cy, rx, ry, rnd)
    for (cx, cy, r) in [(340, 112, 7), (1460, 244, 8), (860, 262, 6), (1080, 100, 7), (1330, 256, 6), (608, 244, 6)]:
        draw_bush(img, cx, cy, r, rnd)
    for (cx, cy, r) in [(480, 116, 5), (1190, 250, 5), (1500, 110, 5), (640, 250, 4), (1360, 108, 4)]:
        draw_rock(img, cx, cy, r)


# ---------------------------------------------------------------------------
# trees (top & bottom forest borders)
# ---------------------------------------------------------------------------
TREE_D = hexc("#0e3a30")
TREE_C1 = hexc("#17553c")
TREE_C2 = hexc("#227a4a")
TREE_C3 = hexc("#369a52")
TREE_C4 = hexc("#5cc262")


def draw_tree_canopy(img, cx, cy, r, rnd):
    blobs = [(cx, cy, r)]
    for i in range(3):
        a = rnd.random() * math.tau
        rr = r * rnd.uniform(0.45, 0.62)
        blobs.append((cx + math.cos(a) * r * 0.62, cy + math.sin(a) * r * 0.45, rr))
    # outline pass
    for (bx, by, br) in blobs:
        for y in range(int(by - br - 2), int(by + br + 3)):
            if y < 0 or y >= H:
                continue
            for x in range(int(bx - br - 2), int(bx + br + 3)):
                if 0 <= x < W:
                    dx = (x - bx) / (br + 1.6); dy = (y - by) / (br + 1.6)
                    if dx * dx + dy * dy <= 1.0:
                        img.p[y][x] = TREE_D
    # fill pass, light from top-left
    for (bx, by, br) in blobs:
        for y in range(int(by - br), int(by + br + 1)):
            if y < 0 or y >= H:
                continue
            for x in range(int(bx - br), int(bx + br + 1)):
                if 0 <= x < W:
                    dx = (x - bx) / br; dy = (y - by) / br
                    d = dx * dx + dy * dy
                    if d <= 1.0:
                        lit = -(dx * 0.75 + dy * 0.85)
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
                        img.p[y][x] = c


def draw_trunk(img, cx, top, bottom):
    img.rect(cx - 4, top, 9, bottom - top, OUT)
    img.rect(cx - 3, top, 7, bottom - top, WOOD)
    img.rect(cx - 3, top, 2, bottom - top, WOOD_L)
    img.rect(cx + 1, top, 2, bottom - top, WOOD_D)
    # roots flare
    img.rect(cx - 5, bottom - 4, 11, 4, WOOD_D)
    img.rect(cx - 5, bottom - 1, 11, 1, OUT)


def draw_forest(img):
    rnd = random.Random(5)
    clr_l = (40, 330)   # clearings (x ranges) on inner rows for bases
    clr_r = (1590, 1880)
    # TOP: far row first (higher up, drawn first), then mid, then near
    for row_y, r, step, inner in ((-4, 26, 42, False), (22, 25, 44, False), (52, 23, 46, True)):
        x = -10 + rnd.randint(0, 12)
        while x < W + 20:
            skip = inner and ((clr_l[0] < x < clr_l[1]) or (clr_r[0] < x < clr_r[1]))
            if not skip:
                cy = row_y + rnd.randint(-4, 4)
                jr = r + rnd.randint(-3, 4)
                if inner:
                    draw_trunk(img, x, cy + jr - 6, cy + jr + 16)
                draw_tree_canopy(img, x, cy, jr, rnd)
            x += step + rnd.randint(-5, 7)
    # BOTTOM: near row (center a bit lower), then mid, then far
    for row_y, r, step, inner in ((352, 30, 50, True), (330, 25, 44, True), (302, 20, 46, False), (286, 16, 60, False)):
        x = -10 + rnd.randint(0, 12)
        while x < W + 20:
            skip = inner and ((clr_l[0] + 10 < x < clr_l[1] - 30) or (clr_r[0] + 30 < x < clr_r[1] - 10))
            if not skip:
                cy = row_y + rnd.randint(-4, 4)
                jr = r + rnd.randint(-3, 4)
                if inner and row_y <= 330:
                    draw_trunk(img, x, cy - jr + 4, cy + 10)
                draw_tree_canopy(img, x, cy, jr, rnd)
            x += step + rnd.randint(-5, 7)


# ---------------------------------------------------------------------------
# base plazas + fountains
# ---------------------------------------------------------------------------
def draw_plaza(img, cx, cy, rx, ry, team):
    if team == 0:
        inlay_d, inlay, inlay_l, inlay_hi = hexc("#1c3f8f"), hexc("#2c6be0"), hexc("#54a8ff"), hexc("#b0e8ff")
    else:
        inlay_d, inlay, inlay_l, inlay_hi = hexc("#7a1f2b"), hexc("#d63b34"), hexc("#ff6b4a"), hexc("#ffd08a")
    for y in range(cy - ry, cy + ry + 1):
        for x in range(cx - rx, cx + rx + 1):
            nx = (x - cx) / rx; ny = (y - cy) / ry
            d = nx * nx + ny * ny
            if d > 1.0:
                continue
            # tile pattern
            tx = (x + 100) // 16; ty = (y + 100 + ((tx & 1) * 8)) // 16
            mortar = ((x + 100) % 16 == 0) or ((y + 100 + ((tx & 1) * 8)) % 16 == 0)
            tv = _h(tx, ty, 13)
            c = STONE
            if tv < 0.25:
                c = STONE_D
                c = mix(STONE, STONE_D, 0.35)
            elif tv > 0.8:
                c = mix(STONE, STONE_L, 0.45)
            if mortar:
                c = mix(c, STONE_D, 0.7)
            # rim
            if d > 0.90:
                c = STONE_L if (nx + ny) < 0 else STONE_D
            if d > 0.965:
                c = OUT if (nx + ny) < 0.25 else STONE_D
            # corner moss
            if d > 0.86 and _h(x // 3, y // 3, 17) > 0.86:
                c = G_DEEP
            img.p[y][x] = c
    # inner decorative ring
    for a in range(0, 720):
        ang = a * math.pi / 360.0
        nx = math.cos(ang); ny = math.sin(ang)
        for (r, col, skip) in ((0.74, inlay_d, 6), (0.70, inlay, 4), (0.66, inlay_l, 2)):
            if a % skip == 0:
                x = int(cx + nx * rx * r); y = int(cy + ny * ry * r)
                img.set(x, y, col)
                img.set(x, y + 1, col)
    # small team diamonds along the lane axis
    for dx in (-96, 96):
        px, py = cx + dx, cy
        for (ox, oy, col) in ((0, -3, inlay_d), (0, 3, inlay_d), (-3, 0, inlay_d), (3, 0, inlay_d),
                              (0, -2, inlay), (0, 2, inlay), (-2, 0, inlay), (2, 0, inlay),
                              (-1, -1, inlay_hi), (0, 0, inlay_hi)):
            img.set(px + ox, py + oy, col)
    # edge shadow line below plaza
    for x in range(cx - rx + 6, cx + rx - 6):
        nx = (x - cx) / rx
        if abs(nx) < 0.96:
            y = int(cy + math.sqrt(max(0.0, 1 - nx * nx)) * ry)
            if y + 1 < H:
                img.p[y + 1][x] = mix(img.p[y + 1][x], hexc("#1c3a34"), 0.55)


def draw_fountain(img, cx, cy, team):
    # basin: ellipse rx=22, ry=13
    for y in range(cy - 16, cy + 16):
        for x in range(cx - 25, cx + 26):
            nx = (x - cx) / 22.0; ny = (y - cy) / 13.0
            d = nx * nx + ny * ny
            if d <= 1.0:
                c = STONE_L if ny < -0.2 else STONE
                if d > 0.82:
                    c = STONE_D if ny > 0 else STONE_HI
                if d > 0.94:
                    c = OUT
                img.p[y][x] = c
            elif d <= 1.12:
                img.p[y][x] = OUT
    # rim highlight top-left
    for a in range(20, 160, 3):
        ang = a * math.pi / 180.0
        img.set(int(cx + math.cos(ang) * 20), int(cy + math.sin(ang) * 11), STONE_HI)
    # water
    for y in range(cy - 11, cy + 12):
        for x in range(cx - 20, cx + 21):
            nx = (x - cx) / 18.0; ny = (y - cy) / 10.0
            d = nx * nx + ny * ny
            if d <= 1.0:
                c = WATER_M
                if d > 0.72:
                    c = WATER_D
                if _h(x // 2, y, 4) > 0.86 and d < 0.8:
                    c = WATER_L
                if d < 0.38:
                    c = WATER_L
                img.p[y][x] = c
    # center pedestal + spout
    img.rect(cx - 4, cy - 5, 9, 11, OUT)
    img.rect(cx - 3, cy - 4, 7, 9, STONE_L)
    img.rect(cx - 3, cy - 4, 2, 9, STONE_HI)
    img.rect(cx + 1, cy - 4, 3, 9, STONE_D)
    img.rect(cx - 2, cy - 9, 5, 5, OUT)
    img.rect(cx - 1, cy - 8, 3, 4, WATER_HI)
    # team gem on pedestal
    gem = hexc("#2c6be0") if team == 0 else hexc("#d63b34")
    gem_hi = hexc("#b0e8ff") if team == 0 else hexc("#ffd08a")
    img.set(cx, cy, gem); img.set(cx, cy - 1, gem_hi); img.set(cx - 1, cy, gem); img.set(cx + 1, cy, gem)
    # spray droplets
    for (ox, oy) in ((0, -13), (-4, -11), (4, -11), (-7, -8), (7, -8), (-2, -7), (2, -7)):
        img.set(cx + ox, cy + oy, WATER_HI if (ox + oy) % 2 == 0 else WATER_L)
    # foam ring in water
    for a in range(0, 360, 12):
        ang = a * math.pi / 180.0
        img.set(int(cx + math.cos(ang) * 12), int(cy + 2 + math.sin(ang) * 6), WATER_HI if a % 24 == 0 else WATER_L)


# ---------------------------------------------------------------------------
# lane + river + bridge
# ---------------------------------------------------------------------------
def draw_lane(img):
    for y in range(110, 245):
        for x in range(150, 1790):
            d = lane_dist(x + 0.5, y + 0.5)
            hw = 43.0 + 1.8 * math.sin(x * 0.021) + 1.2 * math.sin(x * 0.053 + 1.0)
            if d <= hw:
                # base sand with subtle bands
                v = _h(x // 3, y // 3, 21)
                if d > hw - 3.5:
                    c = SAND_EDGE
                elif d > hw - 7:
                    c = SAND_MID if v < 0.6 else SAND
                else:
                    c = SAND
                    if v < 0.12:
                        c = SAND_MID
                    elif v > 0.9:
                        c = SAND_HI
                    # wheel ruts along lane center
                    if 12 < d < 15 and _h(x // 4, y // 4, 22) > 0.45:
                        c = SAND_MID
                img.p[y][x] = c
            elif d <= hw + 2.2:
                # grass lip blending into sand
                if _h(x, y, 31) > 0.42:
                    img.p[y][x] = mix(img.p[y][x], SAND_EDGE, 0.65)
                else:
                    img.p[y][x] = mix(img.p[y][x], G_DEEP, 0.5)
    # pebbles / speckles on sand
    rnd = random.Random(8)
    for _ in range(520):
        x = rnd.randint(170, 1770)
        y = rnd.randint(125, 236)
        d = lane_dist(x + 0.5, y + 0.5)
        hw = 43.0 + 1.8 * math.sin(x * 0.021) + 1.2 * math.sin(x * 0.053 + 1.0)
        if d < hw - 5:
            col = rnd.choice([SAND_EDGE, SAND_MID, SAND_HI, SAND_MID])
            img.set(x, y, col)
            if rnd.random() < 0.3:
                img.set(x + 1, y, col)


RIVER_R = 23.0


def river_center(y):
    return 958.0 + 9.0 * math.sin(y * 0.034) + 3.5 * math.sin(y * 0.085 + 1.0)


def draw_river(img):
    for y in range(H):
        cx = river_center(y)
        rw = RIVER_R + 2.2 * math.sin(y * 0.05 + 0.7)
        x0 = int(cx - rw - 9); x1 = int(cx + rw + 9)
        for x in range(x0, x1 + 1):
            if x < 0 or x >= W:
                continue
            ad = abs(x - cx)
            if ad <= rw:
                # water body
                t = ad / rw
                c = WATER_M
                if t > 0.72:
                    c = WATER_D
                if t < 0.35:
                    c = mix(WATER_M, WATER_L, 0.45)
                # ripples: wavy horizontal dashes
                rip = math.sin(y * 0.55 + math.sin(x * 0.21 + y * 0.07) * 2.2)
                if rip > 0.80 and 1.0 < t < 0.88:
                    c = WATER_L
                if rip > 0.965 and 1.0 < t < 0.7:
                    c = WATER_HI
                # edge foam
                if ad > rw - 2.2:
                    c = WATER_D
                    if _h(x, y, 6) > 0.72:
                        c = WATER_M
                img.p[y][x] = c
            elif ad <= rw + 1.4:
                img.p[y][x] = mix(img.p[y][x], hexc("#1b3a5c"), 0.6)  # bank shadow
            elif ad <= rw + 7.5:
                # muddy / sandy bank transition with dither
                h = _h(x, y, 15)
                if ad <= rw + 3.5:
                    img.p[y][x] = MUD if h > 0.25 else MUD_D
                elif h > 0.55:
                    img.p[y][x] = mix(img.p[y][x], MUD, 0.55)
                else:
                    img.p[y][x] = mix(img.p[y][x], MUD_D, 0.35)
    # bank reeds & stones
    rnd = random.Random(19)
    for _ in range(26):
        y = rnd.randint(30, H - 20)
        side = rnd.choice((-1, 1))
        cx = river_center(y)
        rw = RIVER_R + 2.2 * math.sin(y * 0.05 + 0.7)
        x = int(cx + side * (rw + rnd.randint(4, 8)))
        if 0 <= x < W - 1:
            if rnd.random() < 0.5:
                draw_rock(img, x, y, 3)
            else:
                for k in range(rnd.randint(4, 7)):
                    img.set(x, y - k, hexc("#2f7a44") if k < 3 else hexc("#5cc262"))
                    img.set(x + 1, y - k, hexc("#377a45"))


def draw_bridge(img):
    cx = int(river_center(BRIDGE_Y) + 0.0)
    hw = 44   # bridge half length in x
    top = BRIDGE_Y - 31
    bot = BRIDGE_Y + 31
    # drop shadow on water
    for dx in range(-hw - 5, hw + 6):
        x = cx + dx
        img.set(x, bot + 2, hexc("#16304e"))
        img.set(x, bot + 3, hexc("#16304e"))
    # deck base
    img.rect(cx - hw, top, hw * 2 + 1, bot - top + 1, OUT)
    img.rect(cx - hw + 2, top + 2, hw * 2 - 3, bot - top - 3, WOOD)
    # deck planks (vertical boards across the walk direction)
    for i, x in enumerate(range(cx - hw + 2, cx + hw - 1, 6)):
        img.rect(x, top + 2, 1, bot - top - 3, WOOD_D)
        img.rect(x + 1, top + 2, 1, bot - top - 3, WOOD_L if i % 2 == 0 else WOOD)
        # nail dots
        img.set(x + 2, top + 5, WOOD_D); img.set(x + 2, bot - 6, WOOD_D)
    # horizontal support beams
    for yy in (top + 13, bot - 15):
        img.rect(cx - hw + 2, yy, hw * 2 - 3, 2, WOOD_D)
        img.rect(cx - hw + 2, yy - 1, hw * 2 - 3, 1, WOOD_L)
    # railings (top and bottom edges)
    for (ry0, ry1) in ((top, top + 7), (bot - 7, bot)):
        img.rect(cx - hw - 2, ry0, hw * 2 + 5, ry1 - ry0 + 1, OUT)
        img.rect(cx - hw, ry0 + 1, hw * 2 + 1, ry1 - ry0 - 1, WOOD_L)
        img.rect(cx - hw, ry1 - 2, hw * 2 + 1, 2, WOOD_D)
        img.rect(cx - hw, ry0 + 1, hw * 2 + 1, 1, WOOD_HI)
    # posts
    for px in (cx - hw - 2, cx - hw // 2, cx + hw // 2, cx + hw - 4):
        for (py0, py1) in ((top - 6, top + 8), (bot - 8, bot + 6)):
            img.rect(px - 1, py0 - 1, 8, py1 - py0 + 3, OUT)
            img.rect(px, py0, 6, py1 - py0 + 1, WOOD_D)
            img.rect(px, py0, 2, py1 - py0 + 1, WOOD_L)
            img.rect(px + 1, py0 - 2, 4, 3, OUT)
            img.rect(px + 2, py0 - 1, 2, 2, WOOD_HI)
            # gold cap
            img.set(px + 2, py0, hexc("#ffd84a"))
    # lanterns on inner posts
    for px in (cx - hw // 2 + 2, cx + hw // 2 + 2):
        for py in (top - 4, bot - 6):
            img.rect(px - 2, py - 2, 5, 6, OUT)
            img.rect(px - 1, py - 1, 3, 4, hexc("#ffe070"))
            img.set(px, py, hexc("#fff8c0"))
    # end ramps blending into sand
    for dx in (-hw - 5, hw + 4):
        for k in range(5):
            x = cx + dx + (k if dx < 0 else -k)
            img.rect(x, top + 3 + (5 - k) // 2, 1, bot - top - 6 - (5 - k), SAND_MID)


def build_bg():
    img = Img(W, H, G_BASE)
    draw_grass(img)
    draw_grass_decor(img)
    draw_props(img)
    draw_forest(img)
    # plazas (left blue, right red)
    draw_plaza(img, PLAZA_L[0], PLAZA_L[1], 132, 86, 0)
    draw_plaza(img, PLAZA_R[0], PLAZA_R[1], 132, 86, 1)
    draw_fountain(img, FOUNTAINS[0][0], FOUNTAINS[0][1], 0)
    draw_fountain(img, FOUNTAINS[1][0], FOUNTAINS[1][1], 1)
    draw_lane(img)
    draw_river(img)
    draw_bridge(img)
    return img


if __name__ == "__main__":
    import os
    out = os.path.join(os.path.dirname(__file__), "preview")
    os.makedirs(out, exist_ok=True)
    bg = build_bg()
    bg.save(os.path.join(out, "bg_full.png"), rgb=True)
    # preview crops: left base, mid bridge, right base, plus half-size overview
    bg.crop(0, 45, 480, 270).save(os.path.join(out, "bg_crop_left.png"), rgb=True)
    bg.crop(720, 45, 480, 270).save(os.path.join(out, "bg_crop_mid.png"), rgb=True)
    bg.crop(1440, 45, 480, 270).save(os.path.join(out, "bg_crop_right.png"), rgb=True)
    print("bg ok", bg.w, bg.h)
