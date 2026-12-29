"""Original pixel-art icons for the Emerald Lanes HUD.

Everything here is generated from primitives / hand-written pixel grids so the
HUD can use glossy, illustrated icons while staying 100% original and offline.

Sheets produced:
  ui_skills : 96x96, 3x3 grid of 32x32 skill icons (row = hero row, col = skill slot)
  ui_sword  : 40x40 attack button sword
  ui_misc   : 120x24, five 24x24 cells: helmet, tower, cancel, coin, pause
"""
import math

from pixlib import Img, hexc, mix

OUT = hexc("#080d18")
WHITE = (255, 255, 255, 255)


# ---------------------------------------------------------------------------
# tiny raster helpers (pixel centres at x+0.5 / y+0.5 for clean symmetry)
# ---------------------------------------------------------------------------
def _c(col, a=255):
    return (col[0], col[1], col[2], a) if len(col) == 3 else col


def _put(img, x, y, col, clip=None):
    if not (0 <= x < img.w and 0 <= y < img.h):
        return
    if clip is not None:
        cx, cy, cr = clip
        if (x + 0.5 - cx) ** 2 + (y + 0.5 - cy) ** 2 > cr * cr:
            return
    img.p[y][x] = _c(col)


def _seg_dist(x, y, ax, ay, bx, by):
    px, py = x + 0.5, y + 0.5
    vx, vy = bx - ax, by - ay
    wx, wy = px - ax, py - ay
    l2 = vx * vx + vy * vy
    t = 0.0 if l2 <= 1e-9 else max(0.0, min(1.0, (wx * vx + wy * vy) / l2))
    dx, dy = px - (ax + vx * t), py - (ay + vy * t)
    return math.hypot(dx, dy)


def seg(img, a, b, w, col, clip=None):
    ax, ay = a
    bx, by = b
    r = w * 0.5
    x0 = max(0, int(min(ax, bx) - r - 1))
    x1 = min(img.w - 1, int(max(ax, bx) + r + 1))
    y0 = max(0, int(min(ay, by) - r - 1))
    y1 = min(img.h - 1, int(max(ay, by) + r + 1))
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            if _seg_dist(x, y, ax, ay, bx, by) <= r:
                _put(img, x, y, col, clip)


def polyline(img, pts, widths, cols, clip=None):
    """Draw a polyline with per-segment widths/colours (same list lengths)."""
    for i in range(len(pts) - 1):
        seg(img, pts[i], pts[i + 1], widths[i], cols[i], clip)


def curve_pts(p0, p1, p2, n=8):
    out = []
    for i in range(n + 1):
        t = i / float(n)
        u = 1.0 - t
        out.append((u * u * p0[0] + 2 * u * t * p1[0] + t * t * p2[0],
                    u * u * p0[1] + 2 * u * t * p1[1] + t * t * p2[1]))
    return out


def disc(img, cx, cy, r, col, clip=None):
    for y in range(img.h):
        for x in range(img.w):
            if (x + 0.5 - cx) ** 2 + (y + 0.5 - cy) ** 2 <= r * r:
                _put(img, x, y, col, clip)


def ring(img, cx, cy, r0, r1, col, clip=None, a0=None, a1=None):
    for y in range(img.h):
        for x in range(img.w):
            dx, dy = x + 0.5 - cx, y + 0.5 - cy
            d = math.hypot(dx, dy)
            if r0 <= d <= r1:
                if a0 is not None:
                    a = math.atan2(dy, dx)
                    # normalise into [a0, a1] where a0 < a1
                    while a < a0:
                        a += math.tau
                    if a > a1:
                        continue
                _put(img, x, y, col, clip)


def ellipse(img, cx, cy, rx, ry, col, clip=None, rot=0.0):
    cr, sr = math.cos(rot), math.sin(rot)
    for y in range(img.h):
        for x in range(img.w):
            dx, dy = x + 0.5 - cx, y + 0.5 - cy
            u = dx * cr + dy * sr
            v = -dx * sr + dy * cr
            if (u / rx) ** 2 + (v / ry) ** 2 <= 1.0:
                _put(img, x, y, col, clip)


def poly(img, pts, col, clip=None):
    """Even-odd point-in-polygon fill at pixel centres."""
    n = len(pts)
    for y in range(img.h):
        py = y + 0.5
        for x in range(img.w):
            px = x + 0.5
            inside = False
            j = n - 1
            for i in range(n):
                xi, yi = pts[i]
                xj, yj = pts[j]
                if (yi > py) != (yj > py):
                    xint = (xj - xi) * (py - yi) / (yj - yi) + xi
                    if px < xint:
                        inside = not inside
                j = i
            if inside:
                _put(img, x, y, col, clip)


def sparkle(img, x, y, size, col, glow=None, clip=None):
    """4-point pixel sparkle centred on pixel (x, y)."""
    if glow is not None:
        for dy in range(-size, size + 1):
            for dx in range(-size, size + 1):
                if abs(dx) + abs(dy) <= size + 1 and _c(glow)[3] > 0:
                    _put(img, x + dx, y + dy, glow, clip)
    for d in range(-size + 1, size):
        _put(img, x + d, y, col, clip)
        _put(img, x, y + d, col, clip)
    _put(img, x, y, WHITE, clip)


# ---------------------------------------------------------------------------
# icon discs
# ---------------------------------------------------------------------------
def _disc_bg(bg_dark, bg_light, rim, rim_dark=None):
    img = Img(32, 32)
    rim_dark = rim_dark or mix(rim, OUT, 0.45)
    for y in range(32):
        for x in range(32):
            dx, dy = x - 15.5, y - 15.5
            d = math.hypot(dx, dy)
            if d > 16.0:
                continue
            if d > 15.05:
                c = OUT
            elif d > 14.1:
                # coloured metallic rim, lit from the upper-left
                lit = max(0.0, min(1.0, 0.5 + (-dx - dy) / 30.0))
                c = mix(rim_dark, rim, 0.25 + lit * 0.75)
            else:
                lit = max(0.0, min(1.0, 0.5 + (-dx * 0.45 - dy * 0.65) / 18.0))
                c = mix(bg_dark, bg_light, lit * 0.9 + 0.05)
                # soft vignette toward the rim
                if d > 10.5:
                    c = mix(c, bg_dark, (d - 10.5) / 3.6 * 0.55)
                # faint magic rays behind the motif
                ang = math.atan2(dy, dx)
                if d < 12.5 and int((ang + math.pi) / (math.pi / 6.0)) % 2 == 0:
                    c = mix(c, bg_light, 0.10)
                # top-left gloss arc
                if 8.8 < d < 12.8 and -2.6 < math.atan2(dy, dx) < -0.7:
                    c = mix(c, WHITE, 0.16)
            img.p[y][x] = _c(c)
    return img


def _finish_icon(bg, motif, clip_r=13.4, glints=()):
    """Composite the motif (clipped to the inner disc) over the background."""
    clip = (15.5, 15.5, clip_r)
    out = Img(32, 32)
    for y in range(32):
        for x in range(32):
            m = motif.p[y][x]
            if m[3] > 0 and (x + 0.5 - 15.5) ** 2 + (y + 0.5 - 15.5) ** 2 <= clip_r * clip_r:
                out.p[y][x] = m
            else:
                out.p[y][x] = bg.p[y][x]
    for (gx, gy, gs, gc) in glints:
        sparkle(out, gx, gy, gs, gc, None, (15.5, 15.5, 13.6))
    return out


# ---------------------------------------------------------------------------
# 1. Bramble / THORN SHOT (line): emerald thorn arrow with leaves
# ---------------------------------------------------------------------------
def icon_thorn_shot():
    bg = _disc_bg(hexc("#08251f"), hexc("#1d6b45"), hexc("#9bea66"))
    m = Img(32, 32)
    body_dark = hexc("#0a2a18")
    g_dark = hexc("#1f7a3b")
    g_mid = hexc("#39b655")
    g_hi = hexc("#9cf06a")
    w_hi = hexc("#e8ffbe")
    gold = hexc("#ffd84a")
    # speed wisps lower-left
    seg(m, (5.5, 25.5), (11.5, 21.5), 2.2, g_dark)
    seg(m, (7.0, 27.2), (10.5, 24.0), 1.6, g_dark)
    seg(m, (4.5, 21.5), (8.5, 18.8), 1.6, g_dark)
    # main thorn shaft: dark outline -> coloured core -> highlight
    a, b = (8.5, 23.5), (23.5, 8.5)
    seg(m, a, b, 6.4, body_dark)
    seg(m, a, b, 4.4, g_dark)
    seg(m, a, b, 2.9, g_mid)
    seg(m, (a[0] - 0.5, a[1] - 1.2), (b[0] - 0.5, b[1] - 1.2), 1.2, g_hi)
    seg(m, (a[0] - 0.8, a[1] - 1.6), (b[0] - 3.0, b[1] - 1.6), 0.8, w_hi)
    # arrowhead / thorn tip
    tip_o = [(27.0, 5.0), (15.4, 8.6), (23.4, 16.6)]
    tip_c = [(25.6, 6.4), (17.6, 9.2), (23.8, 15.4)]
    poly(m, tip_o, body_dark)
    poly(m, tip_c, g_dark)
    poly(m, [(24.9, 7.1), (19.4, 9.2), (23.4, 13.2)], g_hi)
    seg(m, (24.5, 7.4), (21.0, 9.0), 1.0, w_hi)
    # two leaves near the fletching, one each side of the shaft
    l1 = [(5.2, 20.2), (10.2, 17.2), (13.6, 18.8), (8.4, 23.0)]
    l2 = [(12.0, 25.6), (17.0, 23.2), (17.6, 18.0), (12.2, 21.8)]
    for pts, vein_a, vein_b in ((l1, (7.2, 20.6), (11.6, 18.7)), (l2, (14.8, 22.6), (15.3, 20.4))):
        poly(m, [(x + (0.5 if x > 15 else -0.5), y + (0.5 if y > 21 else -0.5)) for x, y in pts], body_dark)
        poly(m, pts, g_dark)
        seg(m, vein_a, vein_b, 1.6, g_hi)
    # small golden thorns / pollen motes
    _put(m, 10, 8, gold)
    _put(m, 11, 8, g_hi)
    _put(m, 25, 24, gold)
    _put(m, 24, 23, g_hi)
    return _finish_icon(bg, m, 13.3, glints=[(8, 10, 2, g_hi), (26, 6, 1, w_hi)])


# ---------------------------------------------------------------------------
# 2. Bramble / VINE DASH (dash): curling vine + leaf comet
# ---------------------------------------------------------------------------
def icon_vine_dash():
    bg = _disc_bg(hexc("#08262b"), hexc("#18705f"), hexc("#69e6b0"))
    m = Img(32, 32)
    dark = hexc("#08251f")
    g_dark = hexc("#15734a")
    g_mid = hexc("#2fbc64")
    g_hi = hexc("#9df27a")
    w_hi = hexc("#e6ffd0")
    # speed streaks
    for (a, b, w) in (((4.5, 23.5), (11.0, 23.0), 2.0), ((5.5, 26.0), (13.0, 25.0), 1.8), ((7.0, 19.0), (11.5, 20.5), 1.6)):
        seg(m, a, b, w + 1.8, dark)
        seg(m, a, b, w, g_dark)
    # main S-curved vine surging from bottom-left to top-right
    pts = curve_pts((6.5, 25.0), (11.0, 12.0), (23.5, 13.5), 9) + curve_pts((23.5, 13.5), (27.5, 14.0), (25.5, 9.5), 3)[1:]
    for i in range(len(pts) - 1):
        seg(m, pts[i], pts[i + 1], 6.8, dark)
    for i in range(len(pts) - 1):
        seg(m, pts[i], pts[i + 1], 4.8, g_dark)
    for i in range(len(pts) - 1):
        seg(m, pts[i], pts[i + 1], 3.0, g_mid)
    hi = [(p[0] - 0.8, p[1] - 1.1) for p in pts]
    for i in range(len(hi) - 1):
        seg(m, hi[i], hi[i + 1], 1.2, g_hi)
    # leaves bursting off the vine
    leaves = [
        ([(10.0, 18.0), (7.0, 12.5), (12.2, 12.5), (14.4, 16.8)], ((11.2, 16.5), (9.2, 13.5))),
        ([(14.0, 13.8), (16.0, 8.0), (20.0, 10.5), (18.4, 14.8)], ((16.8, 12.8), (18.2, 10.4))),
        ([(20.5, 14.2), (24.8, 17.2), (22.8, 21.5), (19.4, 18.2)], ((21.7, 16.4), (22.8, 19.2))),
    ]
    for pts_l, vein in leaves:
        poly(m, [(x + (0.7 if x > 16 else -0.7), y + 0.8) for x, y in pts_l], dark)
        poly(m, pts_l, g_dark)
        seg(m, vein[0], vein[1], 2.0, g_hi)
    # bright swirl head
    seg(m, (23.0, 10.2), (26.5, 11.8), 2.8, g_hi)
    _put(m, 26, 9, WHITE)
    _put(m, 27, 10, w_hi)
    return _finish_icon(bg, m, 13.4, glints=[(25, 7, 2, g_hi), (7, 13, 1, w_hi)])


# ---------------------------------------------------------------------------
# 3. Bramble / BLOOM BURST (aoe): golden blossom blast
# ---------------------------------------------------------------------------
def icon_bloom_burst():
    bg = _disc_bg(hexc("#122a1e"), hexc("#6f5717"), hexc("#ffd84a"))
    m = Img(32, 32)
    dark = hexc("#3a1f08")
    green_d = hexc("#1b6b3b")
    green_m = hexc("#35b455")
    green_h = hexc("#9cf06a")
    gold_d = hexc("#d9821a")
    gold_m = hexc("#ffc233")
    gold_h = hexc("#ffe978")
    cream = hexc("#fff6c8")
    cx = cy = 15.5
    # leaves peeking from behind the flower
    for ang in (2.55, 0.6):
        ex, ey = cx + math.cos(ang) * 9.4, cy + math.sin(ang) * 9.4
        ellipse(m, ex, ey, 5.0, 2.6, dark, rot=ang)
        ellipse(m, ex, ey, 3.9, 1.8, green_d, rot=ang)
        ellipse(m, ex, ey, 2.4, 1.0, green_m, rot=ang)
    _seg = math.cos
    # eight petals: dark silhouette, coloured body, bright inner band
    for i in range(8):
        ang = i * math.pi / 4.0 + math.pi / 8.0
        dist = 8.3 if i % 2 == 0 else 7.5
        px, py = cx + math.cos(ang) * dist, cy + math.sin(ang) * dist
        rx, ry = 5.2, 3.1
        ellipse(m, px, py, rx + 1.2, ry + 1.2, dark, rot=ang)
    for i in range(8):
        ang = i * math.pi / 4.0 + math.pi / 8.0
        dist = 8.3 if i % 2 == 0 else 7.5
        px, py = cx + math.cos(ang) * dist, cy + math.sin(ang) * dist
        ellipse(m, px, py, 5.0, 2.9, gold_d, rot=ang)
        ellipse(m, px - math.cos(ang) * 0.4, py - math.sin(ang) * 0.4, 4.0, 2.1, gold_m, rot=ang)
        ellipse(m, px - math.cos(ang) * 1.0, py - math.sin(ang) * 1.0, 2.3, 1.0, gold_h, rot=ang)
    # glowing core
    disc(m, cx, cy, 5.6, dark)
    disc(m, cx, cy, 4.6, gold_d)
    disc(m, cx, cy, 3.6, gold_m)
    disc(m, cx, cy, 2.4, cream)
    disc(m, cx - 0.4, cy - 0.4, 1.2, WHITE)
    # little pollen sparks
    for (sx, sy) in ((7, 8), (25, 8), (6, 22), (26, 23)):
        _put(m, sx, sy, gold_h)
    return _finish_icon(bg, m, 13.4, glints=[(8, 7, 2, gold_h), (25, 7, 1, cream), (24, 25, 2, gold_m)])


# ---------------------------------------------------------------------------
# 4. Ember / FLAME SLASH (slash): burning crescent slash
# ---------------------------------------------------------------------------
def icon_flame_slash():
    bg = _disc_bg(hexc("#350d12"), hexc("#8c2417"), hexc("#ff9a3d"))
    m = Img(32, 32)
    dark = hexc("#3a0b09")
    red = hexc("#c22c18")
    orange = hexc("#ff6a22")
    gold = hexc("#ffc83a")
    cream = hexc("#fff2b0")
    # crescent slash: circle centre (8.0, 24.0) radius ~19, -82..-16 degrees
    cxs, cys = 7.0, 26.0
    rad = 19.8
    for i in range(40):
        a = math.radians(-84.0 + i * (68.0 / 39.0))
        px, py = cxs + math.cos(a) * rad, cys + math.sin(a) * rad
        taper = math.sin(math.pi * (i / 39.0)) * 0.75 + 0.35
        disc(m, px, py, 1.4 * taper + 1.4, dark)
    for i in range(40):
        a = math.radians(-82.0 + i * (64.0 / 39.0))
        px, py = cxs + math.cos(a) * rad, cys + math.sin(a) * rad
        taper = math.sin(math.pi * (i / 39.0)) * 0.8 + 0.35
        disc(m, px, py, 1.2 * taper + 0.7, red)
        px2, py2 = cxs + math.cos(a) * (rad - 0.7), cys + math.sin(a) * (rad - 0.7)
        disc(m, px2, py2, 1.0 * taper + 0.2, orange)
    for i in range(24):
        a = math.radians(-72.0 + i * (44.0 / 23.0))
        px, py = cxs + math.cos(a) * (rad - 1.2), cys + math.sin(a) * (rad - 1.2)
        taper = math.sin(math.pi * (i / 23.0))
        if taper > 0.25:
            disc(m, px, py, 0.6 * taper + 0.15, gold)
    # flame tongues licking off the top of the arc
    tongues = [
        (((15.0, 8.2), (17.0, 12.0), (13.0, 12.4)), dark, red, orange),
        (((21.8, 8.8), (22.4, 13.0), (18.4, 13.0)), dark, red, orange),
    ]
    for pts, c_out, c_mid, c_in in tongues:
        poly(m, [(pts[0][0], pts[0][1] - 1.3), (pts[1][0] + 1.8, pts[1][1] + 0.8), (pts[2][0] - 1.4, pts[2][1] + 0.8)], c_out)
    for pts, c_out, c_mid, c_in in tongues:
        poly(m, pts, c_mid)
        poly(m, [((pts[0][0] + pts[2][0]) * 0.5, (pts[0][1] + pts[2][1]) * 0.5 - 0.2),
                 ((pts[1][0] + pts[2][0]) * 0.5 + 0.4, (pts[1][1] + pts[2][1]) * 0.5),
                 ((pts[1][0] + pts[2][0]) * 0.5 - 0.8, (pts[1][1] + pts[2][1]) * 0.5 + 0.2)], c_in)
    # diagonal blade flash striking through the arc
    a, b = (9.0, 22.0), (25.0, 8.5)
    seg(m, a, b, 5.8, dark)
    seg(m, a, b, 3.8, red)
    seg(m, a, b, 2.2, orange)
    seg(m, (a[0] - 0.6, a[1] - 1.0), (b[0] - 0.6, b[1] - 1.0), 1.1, cream)
    # embers
    _put(m, 24, 17, gold)
    _put(m, 25, 18, orange)
    _put(m, 9, 12, orange)
    _put(m, 10, 11, gold)
    return _finish_icon(bg, m, 13.4, glints=[(26, 6, 2, gold), (7, 15, 1, cream)])


# ---------------------------------------------------------------------------
# 5. Ember / BLAZE DASH (dash): blazing fire comet
# ---------------------------------------------------------------------------
def icon_blaze_dash():
    bg = _disc_bg(hexc("#360c0c"), hexc("#962713"), hexc("#ffbb45"))
    m = Img(32, 32)
    dark = hexc("#36100a")
    red = hexc("#a82414")
    orange = hexc("#ff6320")
    amber = hexc("#ffa52e")
    gold = hexc("#ffe15a")
    cream = hexc("#fff7cc")
    # trailing flame tongues from bottom-left
    for (pts, c) in (
        ([(3.8, 25.8), (11.0, 22.0), (15.5, 16.8), (12.0, 17.2), (9.0, 20.0)], red),
        ([(6.4, 27.2), (14.5, 22.6), (19.2, 16.0), (14.2, 18.2), (10.0, 22.2), (7.2, 24.2)], orange),
        ([(10.2, 10.2), (12.2, 14.0), (17.0, 12.5), (14.2, 10.8)], red),
        ([(11.2, 11.6), (13.0, 14.6), (16.2, 12.8), (13.8, 11.4)], orange),
    ):
        poly(m, pts, c)
    # dark outline layer around the comet
    disc(m, 18.2, 14.2, 8.8, dark)
    poly(m, [(6.0, 27.4), (12.8, 22.0), (20.6, 15.8), (14.6, 16.0), (8.8, 21.8)], dark)
    poly(m, [(9.5, 9.8), (12.4, 12.6), (16.6, 11.2), (13.0, 8.8)], dark)
    # body
    disc(m, 18.2, 14.2, 7.0, red)
    disc(m, 18.8, 13.6, 6.0, orange)
    poly(m, [(7.5, 25.8), (13.2, 21.4), (19.4, 16.6), (14.6, 17.4), (9.6, 21.8)], orange)
    poly(m, [(9.0, 23.6), (13.6, 20.0), (17.0, 17.2), (13.0, 19.0), (10.2, 21.4)], amber)
    disc(m, 19.4, 13.0, 4.6, amber)
    disc(m, 20.0, 12.4, 3.2, gold)
    disc(m, 20.6, 11.8, 1.8, cream)
    # top flame curl
    poly(m, [(12.6, 11.4), (14.4, 13.8), (16.4, 12.4), (14.4, 10.4)], amber)
    # speed streaks
    seg(m, (5.0, 20.0), (8.5, 18.8), 1.4, amber)
    seg(m, (5.6, 23.2), (8.8, 22.4), 1.2, orange)
    # sparks
    _put(m, 25, 7, gold)
    _put(m, 26, 8, amber)
    _put(m, 25, 21, amber)
    _put(m, 24, 22, red)
    return _finish_icon(bg, m, 13.4, glints=[(25, 6, 2, gold), (7, 10, 1, cream)])


# ---------------------------------------------------------------------------
# 6. Ember / CINDER RING (self_aoe): blazing ring around a hot core
# ---------------------------------------------------------------------------
def icon_cinder_ring():
    bg = _disc_bg(hexc("#32110e"), hexc("#8f3614"), hexc("#ffd05a"))
    m = Img(32, 32)
    dark = hexc("#35100a")
    red = hexc("#b62a14")
    orange = hexc("#ff6a22")
    amber = hexc("#ffb236")
    gold = hexc("#ffe15a")
    cream = hexc("#fff7cc")
    cx = cy = 15.5
    # outer dark silhouette + fire ring
    ring(m, cx, cy, 8.4, 12.6, dark)
    ring(m, cx, cy, 8.9, 11.2, red)
    ring(m, cx, cy, 9.1, 10.8, orange)
    # hot segments on the ring (lit upper-left)
    for segs in ((math.radians(190), math.radians(250)), (math.radians(300), math.radians(355)), (math.radians(40), math.radians(85))):
        ring(m, cx, cy, 9.0, 10.6, amber, a0=segs[0], a1=segs[1])
    for segs in ((math.radians(205), math.radians(238)), (math.radians(315), math.radians(345))):
        ring(m, cx, cy, 9.2, 10.2, gold, a0=segs[0], a1=segs[1])
    # 8 outward flame tongues
    for i in range(8):
        ang = i * math.pi / 4.0 + math.pi / 8.0
        c, s = math.cos(ang), math.sin(ang)
        px, py = cx + c * 9.8, cy + s * 9.8
        tipx, tipy = cx + c * 13.4, cy + s * 13.4
        tx, ty = -s, c
        poly(m, [(tipx, tipy), (px + tx * 2.4, py + ty * 2.4), (px + c * 1.2, py + s * 1.2), (px - tx * 2.4, py - ty * 2.4)], dark)
    for i in range(8):
        ang = i * math.pi / 4.0 + math.pi / 8.0
        c, s = math.cos(ang), math.sin(ang)
        px, py = cx + c * 10.0, cy + s * 10.0
        tipx, tipy = cx + c * 12.6, cy + s * 12.6
        tx, ty = -s, c
        col = amber if i in (1, 4, 5, 6, 7) else orange
        poly(m, [(tipx, tipy), (px + tx * 1.8, py + ty * 1.8), (px + c * 0.9, py + s * 0.9), (px - tx * 1.8, py - ty * 1.8)], col)
        if i in (2, 3, 4):
            poly(m, [(cx + c * 12.2, cy + s * 12.2), (px + tx * 1.0, py + ty * 1.0), (px - tx * 1.0, py - ty * 1.0)], gold)
    # dark interior + white-hot core
    disc(m, cx, cy, 7.6, dark)
    disc(m, cx, cy, 6.6, hexc("#5e1a10"))
    disc(m, cx, cy, 5.0, red)
    disc(m, cx, cy, 3.8, orange)
    disc(m, cx, cy, 2.6, amber)
    disc(m, cx, cy, 1.6, gold)
    disc(m, cx - 0.3, cy - 0.3, 0.9, cream)
    # cinders
    _put(m, 8, 7, gold)
    _put(m, 24, 23, amber)
    _put(m, 25, 6, orange)
    return _finish_icon(bg, m, 13.5, glints=[(25, 5, 2, gold), (6, 14, 1, cream)])


# ---------------------------------------------------------------------------
# 7. Tide / TIDE BOLT (line): surging wave spear
# ---------------------------------------------------------------------------
def icon_tide_bolt():
    bg = _disc_bg(hexc("#081d3f"), hexc("#184d96"), hexc("#82e0ff"))
    m = Img(32, 32)
    dark = hexc("#081a36")
    blue_d = hexc("#1558b0")
    blue_m = hexc("#2f9bec")
    cyan = hexc("#72d8ff")
    foam = hexc("#d8f7ff")
    # diagonal main wave bolt
    pts = [(7.0, 25.0), (12.0, 21.5), (17.0, 16.5), (22.0, 11.0)]
    for i in range(len(pts) - 1):
        seg(m, pts[i], pts[i + 1], 7.4, dark)
    for i in range(len(pts) - 1):
        seg(m, pts[i], pts[i + 1], 5.4, blue_d)
    for i in range(len(pts) - 1):
        seg(m, pts[i], pts[i + 1], 3.6, blue_m)
    hpts = [(p[0] - 0.4, p[1] - 1.0) for p in pts]
    for i in range(len(hpts) - 1):
        seg(m, hpts[i], hpts[i + 1], 1.6, cyan)
    # trident / crest head
    head_o = [(27.5, 4.5), (15.8, 7.6), (20.2, 11.8), (24.0, 16.2), (24.8, 13.0)]
    poly(m, [(26.5, 3.6), (14.6, 7.2), (19.6, 11.6), (23.6, 17.0), (25.8, 12.2)], dark)
    poly(m, head_o, blue_d)
    poly(m, [(26.3, 5.7), (17.2, 8.2), (20.6, 11.2), (23.6, 14.8), (24.7, 11.2)], blue_m)
    seg(m, (25.4, 6.2), (19.4, 8.4), 1.3, foam)
    # curling foam crest above the shaft
    for pts_c, col in (
        ([(11.0, 11.0), (13.0, 7.6), (17.6, 6.6), (15.2, 9.4), (12.6, 12.2)], dark),
        ([(11.6, 11.0), (13.5, 8.2), (16.8, 7.4), (14.8, 9.6), (12.6, 11.8)], cyan),
    ):
        poly(m, pts_c, col)
    seg(m, (13.4, 8.7), (15.7, 8.1), 1.0, foam)
    # droplets & ripples
    disc(m, 8.4, 12.0, 1.5, dark)
    disc(m, 8.4, 12.0, 0.8, cyan)
    disc(m, 24.6, 23.2, 1.6, dark)
    disc(m, 24.6, 23.2, 0.8, blue_m)
    seg(m, (5.6, 22.0), (8.6, 19.4), 1.4, blue_d)
    seg(m, (8.0, 27.0), (11.2, 24.8), 1.4, blue_d)
    # wave curves at lower right
    seg(m, (18.6, 24.4), (24.0, 22.2), 1.2, blue_m)
    seg(m, (20.0, 26.2), (23.2, 25.0), 1.0, blue_d)
    return _finish_icon(bg, m, 13.3, glints=[(25, 6, 2, foam), (8, 10, 1, cyan)])


# ---------------------------------------------------------------------------
# 8. Tide / WAVE STEP (dash): curling wave crest
# ---------------------------------------------------------------------------
def icon_wave_step():
    bg = _disc_bg(hexc("#082641"), hexc("#176096"), hexc("#6fe8ff"))
    m = Img(32, 32)
    dark = hexc("#061a33")
    blue_d = hexc("#155ea8")
    blue_m = hexc("#2ea4e6")
    cyan = hexc("#7fe4ff")
    foam = hexc("#e6fbff")
    # speed lines
    for a, b, w in (((4.5, 23.0), (10.5, 23.0), 2.0), ((5.5, 26.0), (12.0, 26.0), 1.6), ((8.0, 19.5), (12.0, 20.5), 1.4)):
        seg(m, a, b, w + 1.6, dark)
        seg(m, a, b, w, blue_d)
    # big curling wave: body follows an arc from lower-left up and over to the right
    arc1 = curve_pts((7.0, 25.0), (8.0, 11.0), (21.0, 10.5), 9)
    arc2 = curve_pts((21.0, 10.5), (27.5, 11.5), (25.5, 17.5), 5)
    pts = arc1 + arc2[1:]
    widths_o = [7.5 - 2.6 * (i / float(len(pts) - 1)) for i in range(len(pts) - 1)]
    for i in range(len(pts) - 1):
        seg(m, pts[i], pts[i + 1], widths_o[i] + 2.0, dark)
    for i in range(len(pts) - 1):
        seg(m, pts[i], pts[i + 1], widths_o[i], blue_d)
    for i in range(len(pts) - 1):
        seg(m, pts[i], pts[i + 1], widths_o[i] * 0.68, blue_m)
    hi = [(p[0] - 0.7, p[1] - 0.8) for p in pts]
    for i in range(len(hi) - 1):
        seg(m, hi[i], hi[i + 1], max(0.7, widths_o[i] * 0.28), cyan)
    # foam lip curling forward (right side crest)
    foam_polys = [
        ([(22.5, 12.0), (26.8, 13.4), (27.4, 18.4), (24.2, 16.2), (22.0, 14.8)], dark),
        ([(23.0, 12.9), (26.0, 14.0), (26.3, 16.9), (24.2, 15.5), (22.9, 14.5)], foam),
    ]
    for p, col in foam_polys:
        poly(m, p, col)
    # foam claws along the top of the wave
    for (fx, fy, r) in ((11.0, 11.2, 1.7), (14.2, 9.6, 2.0), (17.8, 9.4, 1.8), (20.6, 10.4, 1.5)):
        disc(m, fx, fy, r + 1.3, dark)
    for (fx, fy, r) in ((11.0, 11.2, 1.6), (14.2, 9.6, 1.9), (17.8, 9.4, 1.7), (20.6, 10.4, 1.4)):
        disc(m, fx, fy, r, foam)
    # droplets / spray
    disc(m, 24.6, 8.4, 1.5, dark)
    disc(m, 24.6, 8.4, 0.8, cyan)
    disc(m, 8.0, 15.2, 1.4, dark)
    disc(m, 8.0, 15.2, 0.7, blue_m)
    _put(m, 26, 24, cyan)
    _put(m, 25, 24, blue_m)
    return _finish_icon(bg, m, 13.4, glints=[(24, 6, 2, foam), (6, 17, 1, cyan)])


# ---------------------------------------------------------------------------
# 9. Tide / EBB AND FLOW (heal): glowing restorative droplet
# ---------------------------------------------------------------------------
def icon_ebb_flow():
    bg = _disc_bg(hexc("#082f33"), hexc("#14736c"), hexc("#8bf2d2"))
    m = Img(32, 32)
    dark = hexc("#06242a")
    teal_d = hexc("#0f6d85")
    aqua_m = hexc("#2fbcd0")
    mint = hexc("#7ff2d6")
    foam = hexc("#e6fff6")
    plus_g = hexc("#caffb0")
    # ripple rings at the bottom
    ring(m, 15.5, 23.5, 7.4, 10.0, dark, a0=math.radians(22), a1=math.radians(158))
    ring(m, 15.5, 23.5, 7.8, 9.4, teal_d, a0=math.radians(32), a1=math.radians(148))
    ring(m, 15.5, 23.5, 8.1, 8.9, aqua_m, a0=math.radians(48), a1=math.radians(132))
    # big droplet: pointed top, round belly
    tip = (15.5, 3.2)
    for (grow, col) in ((1.6, dark), (0.6, dark), (0.0, teal_d)):
        poly(m, [tip, (8.2 - grow, 16.4), (8.8 - grow, 20.4), (11.2 - grow * 0.6, 23.4), (15.5, 24.2 + grow * 0.3),
                 (19.8 + grow * 0.6, 23.4), (22.2 + grow, 20.4), (22.8 + grow, 16.4)], col)
    disc(m, 15.5, 16.7, 6.4, teal_d)
    poly(m, [(15.5, 5.0), (9.6, 16.4), (10.2, 19.4), (12.4, 21.6), (15.5, 22.2), (18.6, 21.6), (20.8, 19.4), (21.4, 16.4)], teal_d)
    disc(m, 15.5, 16.5, 5.6, aqua_m)
    disc(m, 15.2, 16.2, 4.4, mint)
    # glossy highlight on upper-left belly
    seg(m, (11.0, 16.6), (11.4, 19.2), 1.7, foam)
    seg(m, (12.0, 15.0), (12.8, 14.4), 1.2, foam)
    _put(m, 16, 7, aqua_m)
    _put(m, 16, 8, mint)
    # life plus sign in the middle
    seg(m, (15.5, 13.4), (15.5, 19.4), 3.4, dark)
    seg(m, (12.5, 16.4), (18.5, 16.4), 3.4, dark)
    seg(m, (15.5, 13.8), (15.5, 19.0), 2.0, plus_g)
    seg(m, (12.9, 16.4), (18.1, 16.4), 2.0, plus_g)
    _put(m, 15, 14, WHITE)
    # sparkling droplets
    _put(m, 7, 10, mint)
    _put(m, 7, 11, aqua_m)
    _put(m, 25, 11, mint)
    _put(m, 25, 12, aqua_m)
    _put(m, 24, 6, foam)
    return _finish_icon(bg, m, 13.4, glints=[(24, 5, 2, foam), (7, 8, 1, mint), (24, 22, 2, plus_g)])


# ---------------------------------------------------------------------------
# attack sword 40x40
# ---------------------------------------------------------------------------
def build_sword_icon():
    img = Img(40, 40)
    dark = hexc("#070c18")
    steel_d = hexc("#5577a8")
    steel_m = hexc("#9cc0ea")
    steel_l = hexc("#d4ecff")
    white = hexc("#f6fcff")
    gold_d = hexc("#9a5b14")
    gold_m = hexc("#e0a52c")
    gold_l = hexc("#ffe36a")
    gold_w = hexc("#fff5bc")
    grip_d = hexc("#4a2a1a")
    grip_m = hexc("#8a5430")
    grip_l = hexc("#c58a4a")
    gem_d = hexc("#0e4c8c")
    gem_m = hexc("#2fa8ff")
    gem_l = hexc("#b8f0ff")

    # broad ornate blade, from lower-left base to upper-right tip
    base = (15.5, 24.5)
    tip = (35.8, 4.2)
    dx, dy = tip[0] - base[0], tip[1] - base[1]
    ln = math.hypot(dx, dy)
    ux, uy = dx / ln, dy / ln
    px_, py_ = -uy, ux

    def blade_poly(w0, w1, w2, trim=0.0):
        b = (base[0] + ux * trim, base[1] + uy * trim)
        t = (tip[0] - ux * trim, tip[1] - uy * trim)
        m = (b[0] + (t[0] - b[0]) * 0.62, b[1] + (t[1] - b[1]) * 0.62)
        return [
            (b[0] + px_ * w0, b[1] + py_ * w0),
            (m[0] + px_ * w1, m[1] + py_ * w1),
            t,
            (m[0] - px_ * w1, m[1] - py_ * w1),
            (b[0] - px_ * w0, b[1] - py_ * w0),
            (b[0] - px_ * w0 * 0.15 + ux * -2.6, b[1] - py_ * w0 * 0.15 + uy * -2.6),
        ]

    poly(img, blade_poly(6.0, 4.6, 3.2, -1.0), dark)
    poly(img, blade_poly(4.7, 3.5, 2.2), steel_d)
    # lit upper-left half of the blade
    poly(img, [(base[0] + px_ * 3.4, base[1] + py_ * 3.4),
               (base[0] + px_ * 0.4 + (tip[0] - base[0]) * 0.62, base[1] + py_ * 0.4 + (tip[1] - base[1]) * 0.62),
               (tip[0] - ux * 2.6, tip[1] - uy * 2.6),
               (tip[0] - ux * 3.2 - px_ * 1.1, tip[1] - uy * 3.2 - py_ * 1.1)], steel_m)
    # bright cutting edge (lower-right side) + white glint near tip
    poly(img, [(base[0] - px_ * 3.0, base[1] - py_ * 3.0),
               (tip[0] - ux * 3.0 - px_ * 0.2, tip[1] - uy * 3.0 - py_ * 0.2),
               (tip[0] - ux * 3.4 - px_ * 1.8, tip[1] - uy * 3.4 - py_ * 1.8)], steel_l)
    seg(img, (base[0] + ux * 4.0 + px_ * 1.4, base[1] + uy * 4.0 + py_ * 1.4),
        (tip[0] - ux * 5.0 + px_ * 0.8, tip[1] - uy * 5.0 + py_ * 0.8), 1.5, steel_l)
    seg(img, (base[0] + ux * 6.0 + px_ * 2.0, base[1] + uy * 6.0 + py_ * 2.0),
        (tip[0] - ux * 8.0 + px_ * 1.3, tip[1] - uy * 8.0 + py_ * 1.3), 0.9, white)
    # dark central fuller with a small gold rune
    seg(img, (base[0] + ux * 1.5 - px_ * 0.2, base[1] + uy * 1.5 - py_ * 0.2),
        (base[0] + ux * 10.0 - px_ * 0.2, base[1] + uy * 10.0 - py_ * 0.2), 1.6, steel_d)
    seg(img, (base[0] + ux * 3.2, base[1] + uy * 3.2),
        (base[0] + ux * 7.6, base[1] + uy * 7.6), 1.3, gold_l)
    _put(img, int(base[0] + ux * 5.4 + px_ * 1.0), int(base[1] + uy * 5.4 + py_ * 1.0), gold_w)

    # crossguard: curved golden wings, perpendicular to the blade
    guard_c = (base[0] - ux * 0.5, base[1] - uy * 0.5)
    g0 = (guard_c[0] + px_ * 10.5 + ux * 1.4, guard_c[1] + py_ * 10.5 + uy * 1.4)
    g1 = (guard_c[0] - px_ * 10.5 + ux * 1.4, guard_c[1] - py_ * 10.5 + uy * 1.4)
    gm = (guard_c[0] - ux * 1.2, guard_c[1] - uy * 1.2)
    seg(img, g0, gm, 8.6, dark)
    seg(img, gm, g1, 8.6, dark)
    seg(img, g0, gm, 6.2, gold_d)
    seg(img, gm, g1, 6.2, gold_d)
    seg(img, g0, gm, 4.2, gold_m)
    seg(img, gm, g1, 4.2, gold_m)
    seg(img, (g0[0] - ux * 0.9, g0[1] - uy * 0.9), (gm[0] - ux * 0.9, gm[1] - uy * 0.9), 1.4, gold_l)
    seg(img, (gm[0] - ux * 0.9, gm[1] - uy * 0.9), (g1[0] - ux * 0.9, g1[1] - uy * 0.9), 1.4, gold_l)
    # guard wing tips, flared
    for tipg, sgn in ((g0, 1.0), (g1, -1.0)):
        disc(img, tipg[0] + (px_ * sgn) * 1.2 + ux * 0.8, tipg[1] + (py_ * sgn) * 1.2 + uy * 0.8, 3.2, dark)
    for tipg, sgn in ((g0, 1.0), (g1, -1.0)):
        disc(img, tipg[0] + (px_ * sgn) * 1.2 + ux * 0.8, tipg[1] + (py_ * sgn) * 1.2 + uy * 0.8, 2.2, gold_m)
        _put(img, int(tipg[0] + (px_ * sgn) * 1.2), int(tipg[1] + (py_ * sgn) * 1.2), gold_w)

    # leather grip running toward the pommel
    grip_a = (base[0] - ux * 1.5, base[1] - uy * 1.5)
    grip_b = (base[0] - ux * 10.8, base[1] - uy * 10.8)
    seg(img, grip_a, grip_b, 7.2, dark)
    seg(img, grip_a, grip_b, 5.0, grip_d)
    seg(img, grip_a, grip_b, 3.4, grip_m)
    seg(img, (grip_a[0] + px_ * 1.1, grip_a[1] + py_ * 1.1), (grip_b[0] + px_ * 1.1, grip_b[1] + py_ * 1.1), 1.1, grip_l)
    for t in (0.28, 0.55, 0.8):
        wc = (grip_a[0] + (grip_b[0] - grip_a[0]) * t, grip_a[1] + (grip_b[1] - grip_a[1]) * t)
        seg(img, (wc[0] + px_ * 3.0, wc[1] + py_ * 3.0), (wc[0] - px_ * 3.0, wc[1] - py_ * 3.0), 1.3, grip_d)

    # pommel: round gold cap with an azure gem
    pcap = (grip_b[0] - ux * 1.6, grip_b[1] - uy * 1.6)
    disc(img, pcap[0], pcap[1], 4.4, dark)
    disc(img, pcap[0], pcap[1], 3.4, gold_d)
    disc(img, pcap[0], pcap[1], 2.5, gold_m)
    disc(img, pcap[0] - 0.3, pcap[1] - 0.4, 1.6, gold_l)
    disc(img, pcap[0], pcap[1], 1.0, gem_d)
    _put(img, int(pcap[0] - 0.4), int(pcap[1] - 0.6), gem_l)

    # blue gem set in the guard centre
    disc(img, guard_c[0], guard_c[1], 3.0, dark)
    disc(img, guard_c[0], guard_c[1], 2.2, gold_l)
    disc(img, guard_c[0], guard_c[1], 1.4, gem_d)
    disc(img, guard_c[0], guard_c[1], 0.9, gem_m)
    _put(img, int(guard_c[0] - 0.4), int(guard_c[1] - 0.4), gem_l)

    # glints
    sparkle(img, 33, 4, 2, gold_w)
    sparkle(img, 9, 14, 1, white)
    _put(img, 26, 23, gold_l)
    return img


# ---------------------------------------------------------------------------
# misc sheet 120x24: helmet, tower, cancel, coin, pause
# ---------------------------------------------------------------------------
MISC_PAL = {
    "o": OUT,
    "k": hexc("#060a12"),
    "d": hexc("#2c3a55"),
    "s": hexc("#52678c"),
    "m": hexc("#8ba2c6"),
    "l": hexc("#c2d6f0"),
    "w": hexc("#f2f8ff"),
    "g": hexc("#9a5b14"),
    "G": hexc("#e0a52c"),
    "y": hexc("#ffe36a"),
    "W": hexc("#fff5bc"),
    "b": hexc("#1b4f9c"),
    "B": hexc("#39a8ff"),
    "C": hexc("#bdf0ff"),
    "r": hexc("#8f1f1e"),
    "R": hexc("#e43d2e"),
    "h": hexc("#ff7a5a"),
    "p": hexc("#ffd9cf"),
    "q": hexc("#00ff9a"),  # unused marker
}


def _grid(rows, pal, w, h):
    img = Img(w, h)
    for y, row in enumerate(rows[:h]):
        for x, ch in enumerate(row[:w]):
            if ch in ". ":
                continue
            img.p[y][x] = _c(pal[ch])
    return img


def _helmet_icon():
    # stylised knight helm with a golden crest and a dark visor slit
    rows = [
        "........................",
        "........oooooooo........",
        "......ooWyyyyyyGoo......",
        ".....oyyGGGGGGGGGGo.....",
        "....oyGGllllllllGGGo....",
        "....oGoowwlmmmlllsGo....",
        "...oGoolmmllllllmssGo...",
        "...oGolllllllllllmssGo..",
        "...oyollllllllmmllsso...",
        "..oyyollllllmsoooossso..",
        "..oGGooolllmsokkkkkoso..",
        "..oGosoolmssookkkkkkso..",
        "..oyomsoosssokkkkkkkkso.",
        "..oGomloosssokkslllmsso.",
        "..oyomloosssokkslwllsso.",
        "..oGomloosssokkslllmsso.",
        "..oyomloosssokkkkkkmsso.",
        "..oGomsloosssokkkkkssso.",
        "..oGomsloossssskkksssso.",
        "..oGommsloossssssssssso.",
        "..oyommslooossssssssso..",
        "..oGoomssloooosssssso...",
        "..oo.oomsssloooooooo....",
        "......oooossso..........",
    ]
    # the last couple of rows are hand-tweaked into a clean rounded jaw
    rows[22] = "..oo.oommsssllooooo....."
    rows[23] = ".......oooooooo........."
    img = _grid(rows, MISC_PAL, 24, 24)
    # tidy stray pixels at edges for a compact silhouette
    for y in range(24):
        for x in (0, 23):
            img.p[y][x] = (0, 0, 0, 0)
    return img


def _tower_icon():
    rows = [
        "........................",
        "....oooooooooooooooo....",
        "...oyGGlGGGlGGGlGGGGo...",
        "...oGgGGgGGgGGgGGgGGo...",
        "...oyGGlGGGlGGGlGGGGo...",
        "....oooooooooooooooo....",
        ".....ollmlllmlllmso.....",
        ".....olmssoossmslso.....",
        "....oolmssoossmslsoo....",
        "....omlmssoossmsmllo....",
        "....omlmssoossmsmllo....",
        "....omlmsskkkkmsmllo....",
        "....omlmsskGgkmsmllo....",
        "....omlmssoGgomsmllo....",
        "....omlmssssssmsmllo....",
        "....omlmssssssmsmllo....",
        "....omlmssssssmsmllo....",
        "....omlmssssssmsmllo....",
        "....omlmssssssmsmllo....",
        "....omlmssssssmsmllo....",
        "....omlmmsssssmsmllo....",
        "...oomllmmssssmmllmoo...",
        "...ooollllmllmllllmoo...",
        "....oooooooooooooooo....",
    ]
    img = _grid(rows, MISC_PAL, 24, 24)
    for y in range(24):
        for x in (0, 23):
            img.p[y][x] = (0, 0, 0, 0)
    return img


def _cancel_icon():
    img = Img(24, 24)
    dark = hexc("#2a0608")
    red_d = hexc("#b32620")
    red_m = hexc("#f04a3e")
    light = hexc("#ffd6cc")
    # two diagonal strokes forming an X, dark outline -> red -> hot highlight
    for w, col in ((7.2, dark), (5.0, red_d), (3.2, red_m), (1.3, light)):
        seg(img, (6.2, 6.2), (17.8, 17.8), w, col)
        seg(img, (17.8, 6.2), (6.2, 17.8), w, col)
    # centre diamond glint
    for (x, y) in ((11, 11), (12, 11), (11, 12), (12, 12)):
        img.p[y][x] = _c(light)
    sparkle(img, 5, 5, 1, light)
    sparkle(img, 18, 18, 1, light)
    return img


def _coin_icon():
    # 14x14 golden coin centred in the 24x24 cell
    img = Img(24, 24)
    dark = hexc("#4a2a08")
    gold_d = hexc("#b67716")
    gold_m = hexc("#f0b62f")
    gold_l = hexc("#ffe266")
    gold_w = hexc("#fff6c4")
    cx, cy = 12.0, 12.0
    disc(img, cx, cy, 7.2, dark)
    disc(img, cx, cy, 6.2, gold_d)
    disc(img, cx, cy, 5.2, gold_m)
    ring(img, cx, cy, 4.2, 5.2, gold_l)
    disc(img, cx, cy, 4.0, gold_d)
    disc(img, cx, cy, 3.4, gold_m)
    # embossed four-point star / crown mark
    poly(img, [(12.0, 8.0), (13.4, 11.0), (16.2, 12.0), (13.4, 13.0), (12.0, 16.0), (10.6, 13.0), (7.8, 12.0), (10.6, 11.0)], gold_l)
    _put(img, 12, 11, gold_w)
    _put(img, 12, 12, gold_w)
    _put(img, 11, 12, gold_l)
    # rim highlight upper-left and shine dot
    seg(img, (8.2, 9.6), (10.4, 7.4), 1.2, gold_w)
    _put(img, 16, 8, gold_w)
    _put(img, 17, 9, gold_l)
    return img


def _pause_icon():
    img = Img(24, 24)
    dark = hexc("#070d1a")
    mid = hexc("#b8d8ff")
    hi = hexc("#f2f9ff")
    lo = hexc("#6f97cc")
    for bx in (7, 13):
        # rounded 4x12 bars
        for y in range(6, 18):
            for x in range(bx - 1, bx + 5):
                if (x in (bx - 1, bx + 4)) and (y in (6, 17)):
                    continue
                img.p[y][x] = _c(dark)
        for y in range(7, 17):
            for x in range(bx, bx + 4):
                img.p[y][x] = _c(mid)
        for y in range(8, 14):
            img.p[y][bx] = _c(hi)
            img.p[y][bx + 1] = _c(hi)
        for y in range(15, 17):
            for x in range(bx, bx + 4):
                img.p[y][x] = _c(lo)
    return img


def build_misc_sheet():
    sheet = Img(120, 24)
    for i, cell in enumerate((_helmet_icon(), _tower_icon(), _cancel_icon(), _coin_icon(), _pause_icon())):
        sheet.blit(cell, i * 24, 0)
    return sheet



# 10. Valen / DAUNTLESS SWEEP (slash): sweeping cyan/silver crescent blade
def icon_dauntless_sweep():
    bg = _disc_bg(hexc("#0e1c30"), hexc("#1b3556"), hexc("#3ac4e8"), hexc("#154b6e"))
    m = Img(32, 32)
    cyan_d = hexc("#186a94")
    cyan = hexc("#36c8f0")
    cyan_l = hexc("#a8f4ff")
    steel = hexc("#dce6f4")
    gold = hexc("#e8b848")
    # Sweeping crescent arc
    pts = curve_pts((13.0, 6.0), (26.0, 15.0), (14.0, 26.0), 14)
    polyline(m, pts, [2.0, 3.0, 4.2, 5.2, 5.8, 6.0, 5.8, 5.2, 4.4, 3.4, 2.4, 1.6, 1.0, 0.8, 0.6],
             [cyan_d] * 15)
    pts2 = curve_pts((14.0, 7.0), (24.5, 15.0), (14.5, 25.0), 14)
    polyline(m, pts2, [1.2, 2.0, 3.0, 3.8, 4.2, 4.2, 3.8, 3.2, 2.4, 1.8, 1.2, 0.9, 0.6, 0.5, 0.4],
             [cyan] * 15)
    pts3 = curve_pts((15.5, 8.5), (23.0, 15.0), (15.5, 23.5), 10)
    polyline(m, pts3, [0.8, 1.4, 2.0, 2.2, 2.2, 2.0, 1.5, 1.0, 0.7, 0.5, 0.4],
             [cyan_l] * 11)
    # Spear tip cutting into the sweep
    seg(m, (6.0, 11.0), (16.5, 17.5), 2.2, hexc("#5a3b28"))
    poly(m, [(14.5, 15.0), (23.5, 20.5), (13.0, 19.5)], steel)
    disc(m, 14.5, 16.5, 2.0, gold)
    return _finish_icon(bg, m, glints=((22, 11, 2, WHITE), (18, 22, 1, cyan_l)))


# 11. Valen / VENGEFUL DASH (dash_reset): diagonal cyan spear thrust with speed streaks
def icon_vengeful_dash():
    bg = _disc_bg(hexc("#0c1c2e"), hexc("#16395c"), hexc("#48e0ff"), hexc("#165078"))
    m = Img(32, 32)
    cyan = hexc("#36c8f0")
    cyan_l = hexc("#b8f8ff")
    steel = hexc("#d4e2f2")
    gold = hexc("#e8b848")
    # Speed streaks behind the thrust
    seg(m, (5.5, 21.5), (18.0, 9.0), 1.6, cyan)
    seg(m, (8.5, 26.0), (22.5, 12.0), 1.6, cyan)
    seg(m, (7.0, 17.0), (14.0, 10.0), 1.0, cyan_l)
    # Diagonal spear shaft & gleaming spearhead
    seg(m, (6.5, 25.5), (17.5, 14.5), 2.6, hexc("#5a3b28"))
    poly(m, [(15.0, 11.5), (26.0, 6.0), (20.5, 17.0)], steel)
    seg(m, (17.0, 14.0), (25.0, 7.0), 1.2, WHITE)
    disc(m, 16.5, 15.5, 2.2, gold)
    disc(m, 17.2, 14.8, 1.1, cyan_l)
    return _finish_icon(bg, m, glints=((23, 8, 2, WHITE), (12, 19, 1, cyan_l)))


# 12. Valen / FINAL HARVEST (ultimate): wide crimson + cyan crescent harvest sweep
def icon_final_harvest():
    bg = _disc_bg(hexc("#240b14"), hexc("#4a1424"), hexc("#ff465a"), hexc("#6e1424"))
    m = Img(32, 32)
    crim_d = hexc("#8a1424")
    crim = hexc("#f03448")
    cyan = hexc("#3ad4f8")
    cyan_l = hexc("#c8fbff")
    # Outer crimson harvest crescent
    pts = curve_pts((7.0, 11.0), (25.5, 10.0), (14.0, 26.0), 16)
    polyline(m, pts, [1.5, 2.6, 3.8, 4.8, 5.6, 6.0, 6.0, 5.6, 5.0, 4.2, 3.4, 2.6, 1.8, 1.2, 0.8, 0.6, 0.5],
             [crim_d] * 17)
    pts2 = curve_pts((8.5, 11.5), (24.0, 11.0), (14.5, 24.5), 16)
    polyline(m, pts2, [1.0, 2.0, 3.0, 3.8, 4.2, 4.4, 4.2, 3.8, 3.2, 2.6, 2.0, 1.4, 1.0, 0.7, 0.5, 0.4, 0.3],
             [crim] * 17)
    # Inner razor cyan arc
    pts3 = curve_pts((10.5, 12.5), (22.0, 12.0), (15.0, 22.5), 12)
    polyline(m, pts3, [0.8, 1.4, 2.0, 2.4, 2.4, 2.2, 1.8, 1.4, 1.0, 0.8, 0.6, 0.5, 0.4],
             [cyan] * 13)
    pts4 = curve_pts((12.0, 13.0), (20.8, 12.8), (15.8, 21.0), 8)
    polyline(m, pts4, [0.6, 1.0, 1.3, 1.4, 1.2, 0.9, 0.6, 0.5, 0.4], [cyan_l] * 9)
    # Dark crimson core slash streak
    seg(m, (6.0, 19.0), (18.0, 14.0), 1.6, WHITE)
    return _finish_icon(bg, m, glints=((22, 11, 2, WHITE), (15, 23, 2, crim)))


SKILL_BUILDERS = [
    [icon_thorn_shot, icon_vine_dash, icon_bloom_burst],
    [icon_flame_slash, icon_blaze_dash, icon_cinder_ring],
    [icon_tide_bolt, icon_wave_step, icon_ebb_flow],
    [icon_dauntless_sweep, icon_vengeful_dash, icon_final_harvest],
]


def build_skills_sheet():
    sheet = Img(96, 32 * len(SKILL_BUILDERS))
    for row in range(len(SKILL_BUILDERS)):
        for col in range(3):
            sheet.blit(SKILL_BUILDERS[row][col](), col * 32, row * 32)
    return sheet


def build_ui_icons():
    return {
        "ui_skills": (build_skills_sheet(), False),
        "ui_sword": (build_sword_icon(), False),
        "ui_misc": (build_misc_sheet(), False),
    }


if __name__ == "__main__":
    import os
    out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "preview")
    os.makedirs(out, exist_ok=True)
    ui = build_ui_icons()
    for name, (img, _rgb) in ui.items():
        img.save(os.path.join(out, name + ".png"))
        img.scaled(6).save(os.path.join(out, name + "_x6.png"))
        print(name, img.w, img.h)
