"""Original 48x48 pixel art hero sprites for Emerald Lanes.

Draws 4 heroes x 2 frames (idle/run A and stride/action B), facing RIGHT,
packed into a 96x192 RGBA sheet (row 0=Bramble, 1=Ember, 2=Tide, 3=Valen).
All art is original procedural pixel art built with pure Python + pixlib.
"""
import math
from pixlib import Img, hexc, mix, outline

OUT = hexc("#161928")
SKIN = hexc("#ffe0bd")
SKIN_S = hexc("#e2aa80")
WHITE = (255, 255, 255, 255)


def _disc(img, cx, cy, r, col):
    r2 = r * r
    x0, x1 = max(0, int(cx - r - 1)), min(img.w - 1, int(cx + r + 1))
    y0, y1 = max(0, int(cy - r - 1)), min(img.h - 1, int(cy + r + 1))
    for y in range(y0, y1 + 1):
        dy = y + 0.5 - cy
        for x in range(x0, x1 + 1):
            dx = x + 0.5 - cx
            if dx * dx + dy * dy <= r2:
                img.set(x, y, col)


def _ellipse(img, cx, cy, rx, ry, col):
    x0, x1 = max(0, int(cx - rx - 1)), min(img.w - 1, int(cx + rx + 1))
    y0, y1 = max(0, int(cy - ry - 1)), min(img.h - 1, int(cy + ry + 1))
    for y in range(y0, y1 + 1):
        ny = (y + 0.5 - cy) / max(0.5, ry)
        for x in range(x0, x1 + 1):
            nx = (x + 0.5 - cx) / max(0.5, rx)
            if nx * nx + ny * ny <= 1.0:
                img.set(x, y, col)


def _line(img, x0, y0, x1, y1, w, col):
    steps = max(1, int(math.hypot(x1 - x0, y1 - y0) * 2.5))
    r = w * 0.5
    for i in range(steps + 1):
        t = i / steps
        px = x0 + (x1 - x0) * t
        py = y0 + (y1 - y0) * t
        if r <= 0.65:
            img.set(int(round(px)), int(round(py)), col)
        else:
            _disc(img, px, py, r, col)


def _poly(img, pts, col):
    if len(pts) < 3:
        return
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    x0, x1 = max(0, int(min(xs)) - 1), min(img.w - 1, int(max(xs)) + 1)
    y0, y1 = max(0, int(min(ys)) - 1), min(img.h - 1, int(max(ys)) + 1)
    n = len(pts)
    for y in range(y0, y1 + 1):
        py = y + 0.5
        for x in range(x0, x1 + 1):
            px = x + 0.5
            inside = False
            j = n - 1
            for i in range(n):
                xi, yi = pts[i]
                xj, yj = pts[j]
                if ((yi > py) != (yj > py)) and (px < (xj - xi) * (py - yi) / ((yj - yi) or 1e-9) + xi):
                    inside = not inside
                j = i
            if inside:
                img.set(x, y, col)


def _draw_boots_and_legs(img, stride, leg_col, boot_d, boot_l, dy=0):
    # Left (back) leg and right (front) leg with crisp 3/4 stance
    lx = 18 - stride * 2
    rx = 26 + stride * 2
    ly = 36 + dy - (1 if stride else 0)
    ry = 36 + dy
    # thighs / greaves
    img.rect(lx, 31 + dy, 4, 6, leg_col)
    img.rect(rx, 31 + dy, 4, 6, leg_col)
    # boots
    img.rect(lx - 1, ly, 6, 6, boot_d)
    img.rect(lx, ly, 4, 3, boot_l)
    img.rect(rx - 1, ry, 6, 6, boot_d)
    img.rect(rx, ry, 4, 3, boot_l)


def _draw_face(img, cx, cy, eye_col, eye_hi=None, serious=False):
    # 3/4 hero head facing slightly right
    _ellipse(img, cx, cy, 6.2, 6.0, SKIN)
    # chin shading on left/bottom
    _ellipse(img, cx - 2.5, cy + 2.5, 3.2, 3.0, SKIN_S)
    _ellipse(img, cx + 0.8, cy - 0.5, 5.2, 4.8, SKIN)
    # eyes (facing right: left eye at cx+0, right eye at cx+4)
    for ex in (int(cx) - 1, int(cx) + 3):
        img.rect(ex, int(cy) - 1, 2, 3, OUT)
        img.set(ex + 1, int(cy), eye_col)
        if eye_hi:
            img.set(ex, int(cy) - 1, eye_hi)
    if serious:
        img.set(int(cx) + 1, int(cy) + 3, SKIN_S)


# ----------------------------------------------------------------------------
# 0. BRAMBLE — Leaf Archer (Marksman)
# ----------------------------------------------------------------------------
def draw_bramble(stride=0, attack=False):
    img = Img(48, 48)
    dy = -1 if stride else 0
    g_d = hexc("#1a5c3c")
    g_m = hexc("#2d9454")
    g_l = hexc("#6ad65a")
    g_h = hexc("#b6f274")
    gold = hexc("#ffd84a")
    gold_d = hexc("#c4861e")
    wood = hexc("#7e4f2e")
    wood_l = hexc("#b27946")
    boot_d = hexc("#462c1e")

    # Back cape flutter
    _poly(img, [(13 - stride, 22 + dy), (20, 21 + dy), (19, 34 + dy), (11 - stride, 33 + dy)], g_d)
    _draw_boots_and_legs(img, stride, g_d, boot_d, wood, dy)

    # Tunic torso + forest cloak shoulders
    _poly(img, [(16, 21 + dy), (30, 21 + dy), (32, 33 + dy), (14, 33 + dy)], g_m)
    _poly(img, [(15, 21 + dy), (31, 21 + dy), (30, 26 + dy), (16, 26 + dy)], g_l)
    # Leather belt + gold buckle
    img.rect(16, 29 + dy, 15, 3, boot_d)
    img.rect(22, 29 + dy, 4, 3, gold)
    img.set(23, 30 + dy, gold_d)
    # Gold leaf clasp at collar
    img.rect(22, 21 + dy, 4, 3, gold)

    # Face + emerald hood with twin leaf ears
    _draw_face(img, 23.0, 15.0 + dy, hexc("#244c36"), WHITE)
    # Hood crown & ears
    _poly(img, [(16, 10 + dy), (19, 4 + dy), (22, 9 + dy)], g_m)
    _poly(img, [(24, 9 + dy), (27, 4 + dy), (30, 10 + dy)], g_m)
    img.set(19, 6 + dy, g_h)
    img.set(27, 6 + dy, g_h)
    _ellipse(img, 23.0, 10.5 + dy, 8.2, 4.2, g_m)
    _ellipse(img, 23.0, 9.2 + dy, 6.5, 2.4, g_l)
    # Side hood flaps
    img.rect(15, 11 + dy, 3, 9, g_d)
    img.rect(29, 11 + dy, 2, 7, g_m)

    # Recurve bow held forward on the right (drawn & loosing glowing arrow on attack)
    bx = (37 if attack else 34 + stride)
    if attack:
        _line(img, bx - 4, 13 + dy, bx + 3, 23 + dy, 2.4, wood)
        _line(img, bx + 3, 23 + dy, bx - 4, 34 + dy, 2.4, wood)
        _line(img, bx - 3, 14 + dy, bx + 2, 23 + dy, 1.0, wood_l)
        # Pulled bowstring + glowing emerald release streak
        _line(img, bx - 4, 14 + dy, bx - 9, 23 + dy, 0.9, hexc("#e8f0d8"))
        _line(img, bx - 9, 23 + dy, bx - 4, 33 + dy, 0.9, hexc("#e8f0d8"))
        _line(img, bx - 8, 23 + dy, 46, 23 + dy, 1.8, g_h)
        _line(img, bx + 2, 23 + dy, 46, 23 + dy, 1.0, WHITE)
        _poly(img, [(41, 20 + dy), (47, 23 + dy), (41, 26 + dy)], g_h)
    else:
        _line(img, bx - 3, 14 + dy, bx + 2, 24 + dy, 2.2, wood)
        _line(img, bx + 2, 24 + dy, bx - 3, 34 + dy, 2.2, wood)
        _line(img, bx - 2, 15 + dy, bx + 1, 24 + dy, 1.0, wood_l)
        _line(img, bx - 3, 15 + dy, bx - 3, 33 + dy, 0.8, hexc("#e8f0d8"))
        _line(img, 24, 24 + dy, bx + 6, 24 + dy, 1.2, wood_l)
        _poly(img, [(bx + 4, 22 + dy), (bx + 9, 24 + dy), (bx + 4, 26 + dy)], g_h)

    return outline(img, OUT)


# ----------------------------------------------------------------------------
# 1. EMBER — Flame Brawler (Fighter)
# ----------------------------------------------------------------------------
def draw_ember(stride=0, attack=False):
    img = Img(48, 48)
    dy = -1 if stride else 0
    f_d = hexc("#8a1e28")
    f_m = hexc("#e84c30")
    f_l = hexc("#ff923c")
    f_h = hexc("#ffe45e")
    coat_d = hexc("#242a40")
    coat_m = hexc("#3a4466")
    coat_l = hexc("#5a6994")
    gold = hexc("#ffd84a")

    _draw_boots_and_legs(img, stride, coat_d, hexc("#3a221c"), hexc("#7a462a"), dy)

    # Broad brawler jacket + flame sash
    _poly(img, [(14, 20 + dy), (32, 20 + dy), (31, 33 + dy), (15, 33 + dy)], coat_m)
    img.rect(20, 21 + dy, 6, 11, f_d)
    img.rect(21, 22 + dy, 4, 8, f_m)
    img.rect(22, 23 + dy, 2, 3, gold)
    # Shoulder pads
    _ellipse(img, 15.5, 22.0 + dy, 4.0, 3.2, coat_l)
    _ellipse(img, 30.5, 22.0 + dy, 4.0, 3.2, coat_l)

    # Face + blazing flame hair
    _draw_face(img, 23.0, 15.5 + dy, hexc("#d43824"), f_h, serious=True)
    # Flame spikes
    _poly(img, [(14, 14 + dy), (16, 6 + dy), (20, 10 + dy), (23, 3 + dy), (27, 9 + dy), (31, 5 + dy), (32, 13 + dy)], f_m)
    _poly(img, [(17, 11 + dy), (20, 6 + dy), (23, 9 + dy), (26, 5 + dy), (29, 11 + dy)], f_l)
    _poly(img, [(21, 10 + dy), (23, 6 + dy), (25, 10 + dy)], f_h)

    # Fiery brawler gauntlets (heavy forward flame punch + arc on attack)
    if attack:
        _disc(img, 14, 28 + dy, 3.8, f_m)
        _disc(img, 14, 27 + dy, 2.0, f_l)
        _line(img, 26, 24 + dy, 40, 22 + dy, 4.2, f_m)
        _disc(img, 40, 22 + dy, 6.2, f_m)
        _disc(img, 41, 21 + dy, 4.2, f_l)
        _disc(img, 42, 20 + dy, 2.2, f_h)
        _line(img, 36, 13 + dy, 45, 22 + dy, 1.6, f_h)
        _line(img, 45, 22 + dy, 37, 31 + dy, 1.6, f_l)
    else:
        gx_l = 12 - stride
        gx_r = 33 + stride * 2
        _disc(img, gx_l, 28 + dy, 4.2, f_m)
        _disc(img, gx_l, 27 + dy, 2.4, f_l)
        _disc(img, gx_r, 26 + dy, 5.0, f_m)
        _disc(img, gx_r + 1, 25 + dy, 3.2, f_l)
        _disc(img, gx_r + 2, 24 + dy, 1.6, f_h)

    return outline(img, OUT)


# ----------------------------------------------------------------------------
# 2. TIDE — Tide Mage (Mage)
# ----------------------------------------------------------------------------
def draw_tide(stride=0, attack=False):
    img = Img(48, 48)
    dy = -1 if stride else 0
    b_d = hexc("#1b427a")
    b_m = hexc("#2e74cc")
    b_l = hexc("#5cc2f5")
    b_h = hexc("#c4f4ff")
    trim = hexc("#ffd866")

    # Flowing mage robe skirt
    _poly(img, [(15 - stride, 39 + dy), (31 + stride, 39 + dy), (29, 21 + dy), (17, 21 + dy)], b_m)
    _poly(img, [(16 - stride, 39 + dy), (22, 39 + dy), (21, 22 + dy), (17, 22 + dy)], b_d)
    # Gold hem & centre stole
    img.rect(16 - stride, 37 + dy, 15 + stride * 2, 2, trim)
    img.rect(22, 22 + dy, 3, 15, b_l)
    img.rect(23, 23 + dy, 1, 13, b_h)
    # Mantle
    _ellipse(img, 23.0, 22.5 + dy, 8.5, 3.5, b_l)
    _ellipse(img, 23.0, 21.5 + dy, 7.0, 2.2, b_m)

    # Face + wave hood with pearl gem
    _draw_face(img, 23.0, 15.0 + dy, hexc("#1a66a8"), b_h)
    _ellipse(img, 23.0, 10.5 + dy, 8.0, 4.8, b_m)
    _ellipse(img, 23.0, 9.0 + dy, 6.2, 2.6, b_l)
    _disc(img, 23.0, 9.5 + dy, 2.0, b_h)
    img.rect(15, 11 + dy, 3, 9, b_d)

    # Hydro staff with glowing orb (thrust forward with bright surge on attack)
    if attack:
        _line(img, 24, 30 + dy, 41, 17 + dy, 2.4, hexc("#6e4a2e"))
        _disc(img, 41, 16 + dy, 5.6, b_l)
        _disc(img, 41, 15 + dy, 3.6, b_h)
        _disc(img, 41, 14 + dy, 1.8, WHITE)
        _line(img, 38, 9 + dy, 46, 16 + dy, 1.4, b_h)
        _line(img, 46, 16 + dy, 39, 23 + dy, 1.4, b_l)
    else:
        sx = 34 + stride
        _line(img, sx, 13 + dy, sx - 2, 40 + dy, 2.2, hexc("#6e4a2e"))
        _disc(img, sx, 12 + dy, 4.4, b_l)
        _disc(img, sx - 0.5, 11 + dy, 2.6, b_h)
        img.set(sx - 1, 10 + dy, WHITE)

    return outline(img, OUT)


# ----------------------------------------------------------------------------
# 3. VALEN — The Crimson Spear (Assassin / Fighter) — modeled after 128401.jpg
# ----------------------------------------------------------------------------
def draw_valen(stride=0, attack=False):
    img = Img(48, 48)
    dy = -1 if stride else 0
    hair_d = hexc("#9cb0c8")
    hair_m = hexc("#dce6f2")
    hair_h = hexc("#ffffff")
    eye_c = hexc("#38d4ff")
    scarf_d = hexc("#7a1420")
    scarf_m = hexc("#cf2638")
    scarf_l = hexc("#f2505c")
    tunic_d = hexc("#4a1822")
    tunic_m = hexc("#882634")
    steel_d = hexc("#4a5568")
    steel_m = hexc("#8898b0")
    steel_l = hexc("#cbd6e6")
    leather = hexc("#5a3624")
    gold = hexc("#e8b848")
    cyan_g = hexc("#48e4ff")

    # Flowing crimson scarf tails trailing to the left
    tail_y = 19 + dy + (1 if stride else 0)
    _poly(img, [(18, 19 + dy), (9 - stride, tail_y - 3), (4 - stride, tail_y - 1), (11, tail_y + 2)], scarf_m)
    _poly(img, [(17, 21 + dy), (7 - stride, tail_y + 2), (5 - stride, tail_y + 5), (14, tail_y + 4)], scarf_d)
    _line(img, 17, 19 + dy, 8 - stride, tail_y - 2, 1.2, scarf_l)

    # Legs & dark greaves/boots
    _draw_boots_and_legs(img, stride, hexc("#262834"), hexc("#2c2224"), steel_d, dy)

    # Coat tails + dark crimson tunic
    _poly(img, [(15, 29 + dy), (29, 29 + dy), (31, 36 + dy), (13, 36 + dy)], tunic_d)
    _poly(img, [(17, 21 + dy), (29, 21 + dy), (29, 32 + dy), (17, 32 + dy)], tunic_m)
    # Crossed leather chest strap & belt with pouch
    _line(img, 18, 22 + dy, 28, 30 + dy, 1.8, leather)
    img.rect(17, 29 + dy, 12, 3, leather)
    img.rect(22, 29 + dy, 3, 3, gold)
    img.rect(26, 30 + dy, 4, 4, hexc("#7a4628"))

    # Steel shoulder pauldron (left/back) and wrapped forearm
    _ellipse(img, 17.0, 22.5 + dy, 4.2, 3.2, steel_m)
    _ellipse(img, 17.0, 21.3 + dy, 3.0, 1.6, steel_l)
    # Crimson scarf wrap around neck
    _ellipse(img, 23.0, 20.8 + dy, 6.8, 2.8, scarf_m)
    _ellipse(img, 23.5, 20.0 + dy, 5.2, 1.4, scarf_l)

    # Face (serious cyan eyes)
    _draw_face(img, 23.5, 14.5 + dy, eye_c, WHITE, serious=True)

    # Spiky white hair (characteristic silhouette from Valen design sheet)
    _poly(img, [
        (14, 15 + dy), (13, 10 + dy), (17, 11 + dy), (16, 6 + dy),
        (21, 8 + dy), (23, 3 + dy), (26, 8 + dy), (31, 6 + dy),
        (30, 10 + dy), (33, 12 + dy), (29, 14 + dy), (27, 11 + dy),
        (24, 14 + dy), (22, 11 + dy), (19, 14 + dy), (17, 12 + dy),
    ], hair_m)
    # Hair shadow & highlights
    _poly(img, [(15, 13 + dy), (18, 9 + dy), (22, 10 + dy), (18, 14 + dy)], hair_d)
    _poly(img, [(21, 8 + dy), (23, 4 + dy), (26, 8 + dy), (29, 7 + dy), (25, 10 + dy)], hair_h)
    img.set(23, 6 + dy, hair_h)
    img.set(28, 8 + dy, hair_h)

    # Long Crimson-Gemmed Spear (full horizontal lunge thrust + cyan-silver flash on attack)
    if attack:
        sx0, sy0 = 16, 26 + dy
        sx1, sy1 = 41, 22 + dy
        _line(img, sx0, sy0, sx1, sy1, 2.2, hexc("#5a3b28"))
        _line(img, sx0 + 2, sy0 - 1, sx1 - 2, sy1 + 1, 1.0, hexc("#8e6242"))
        _disc(img, sx1 - 2, sy1, 2.6, gold)
        _disc(img, sx1 - 1, sy1, 1.6, cyan_g)
        _poly(img, [(sx1 - 1, sy1 - 3), (47, sy1 - 1), (sx1, sy1 + 3)], steel_l)
        _line(img, sx1, sy1, 47, sy1 - 1, 1.4, WHITE)
        # Cyan speed-slash gleam along spear thrust
        _line(img, 34, sy1 - 6, 46, sy1 - 1, 1.4, cyan_g)
        _line(img, 35, sy1 + 5, 46, sy1, 1.2, hexc("#c8f8ff"))
        _disc(img, 30, 24 + dy, 2.5, steel_m)
        _disc(img, 22, 26 + dy, 2.2, leather)
    else:
        sx0 = 10 + stride * 2
        sy0 = 33 + dy
        sx1 = 38 + stride * 3
        sy1 = 23 + dy
        _line(img, sx0, sy0, sx1, sy1, 2.0, hexc("#5a3b28"))
        _line(img, sx0 + 2, sy0 - 1, sx1 - 2, sy1 + 1, 0.9, hexc("#8e6242"))
        gx, gy = sx1 - 2, sy1 + 1
        _disc(img, gx, gy, 2.6, gold)
        _disc(img, gx + 1, gy, 1.5, cyan_g)
        _poly(img, [
            (sx1 - 1, sy1 - 3),
            (min(46, sx1 + 8), sy1 - 2),
            (sx1 + 1, sy1 + 3),
        ], steel_l)
        _line(img, sx1, sy1, min(46, sx1 + 7), sy1 - 2, 1.0, WHITE)
        _disc(img, 26 + stride, 27 + dy, 2.5, steel_m)
        _disc(img, 20 + stride, 29 + dy, 2.2, leather)

    return outline(img, OUT)


HERO_BUILDERS = [
    ("bramble", draw_bramble),
    ("ember", draw_ember),
    ("tide", draw_tide),
    ("valen", draw_valen),
]


def build_heroes_sheet():
    sheet = Img(144, 48 * len(HERO_BUILDERS))
    out = {}
    for row, (name, fn) in enumerate(HERO_BUILDERS):
        a = fn(0, False)
        b = fn(1, False)
        c = fn(1, True)
        sheet.blit(a, 0, row * 48)
        sheet.blit(b, 48, row * 48)
        sheet.blit(c, 96, row * 48)
        out[name] = (a, b, c)
    return sheet, out


if __name__ == "__main__":
    import os
    out = os.path.join(os.path.dirname(__file__), "preview")
    os.makedirs(out, exist_ok=True)
    sheet, _ = build_heroes_sheet()
    sheet.save(os.path.join(out, "heroes.png"))
    sheet.scaled(3).save(os.path.join(out, "heroes_x3.png"))
    print("heroes sheet:", sheet.w, sheet.h)
