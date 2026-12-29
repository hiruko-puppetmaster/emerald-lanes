"""Original sprite art: minions, siege, structures, clouds, icons."""
import math
from pixlib import Img, from_ascii, hexc, outline, recolor, mix

OUT = hexc("#1a1c2c")
COMMON = {"o": OUT, "w": (255, 255, 255, 255)}

TEAMS = {
    "blue": {"u": hexc("#1c3f8f"), "U": hexc("#2c6be0"), "c": hexc("#54a8ff"), "C": hexc("#b0e8ff")},
    "red": {"u": hexc("#7a1f2b"), "U": hexc("#d63b34"), "c": hexc("#ff6b4a"), "C": hexc("#ffd08a")},
}

METAL = {"m": hexc("#8c96b0"), "M": hexc("#d0d8ec"), "k": hexc("#4a5268"), "n": hexc("#2c3248")}
SKIN = {"s": hexc("#ffe0b8"), "S": hexc("#e0a878")}

# 16x16 melee minion (rows: frame A, then frame B feet variant)
MELEE = [
    "......oooo......",
    "....ooUUUUoo....",
    "...oUUUccUUUo...",
    "..oUUcCCCCcUUo..",
    "..oUUUccccUUUo..",
    "..oUUUUUUUUUUo..",
    "..ouuuuuuuuuuo..",
    "..ouoUoUUoUouo..",
    "..oUUUUUUUUUUo..",
    "..oUUUccccUUUo..",
    "..oUUUUccUUUUo..",
    "...oUUUUUUUUo.M.",
    "...oUUo..oUUo.M.",
    "...oMMo..oMMo.M.",
    "....oo....oo..o.",
    "................",
]
MELEE_B_BOTTOM = [
    "...oUUo..oUUo.M.",
    "..oMMo....oMMoM.",
    "..ooo......ooo..",
    "................",
]

CASTER = [
    ".......oo.......",
    "......oUUo......",
    ".....oUccUo.....",
    "....oUUccUUo....",
    "....oUUccUUo....",
    "...oUUUccUUUo...",
    "...oUssssssUo...",
    "...oUssoosssUo..",
    "...oUssssssUo...",
    "....oUUUUUUo....",
    "...oUUUccUUUo...",
    "..oUUUcCCcUUUo..",
    "..oUUUccccUUUo.c",
    "...oUUUUUUUUo.CC",
    "...oUUo..oUUo.c.",
    "....oo....oo....",
]
CASTER_B_BOTTOM = [
    "...oUUo..oUUo.c.",
    "..oUUMo..oMUo.CC",
    "..oooo....oooo..",
    "................",
]

# 24x24 siege minion: little armoured cannon golem
SIEGE = [
    "........................",
    ".........oooo...........",
    "........oUUUUo..........",
    ".......oUUccUUo.........",
    "......oUUcCCcUUo........",
    "......oUUUccUUUo........",
    ".....ooUUUUUUUUoo.......",
    "....oUUUUUUUUUUUUo......",
    "....ouuuuuuuuuuuuo......",
    "....ouUoUUUUUUoUuo......",
    "....ooUUUUUUUUUUoo......",
    "...oUUUUUccccUUUUUo.....",
    "...oUUUUcCCCCcUUUUo.....",
    "...oUUUUUccccUUUUUo.....",
    "...oUUUUUUUUUUUUUUo.....",
    "..oUUUUUUkMMMMkUUUUo....",
    "..oUUUUUUommmmoUUUUo....",
    "..oUkUUkUUooooUUUkUko...",
    "..oknknnkno..onknknko...",
    "..okMknnkko..okknnkMko..",
    "..okkkkkkko..okkkkkkko..",
    "...ooooooo....ooooooo...",
    "........................",
    "........................",
]
SIEGE_B_BOTTOM = [
    "..oknknnkno..onknknko...",
    "..okMknnkko..okknnkMko..",
    "..okkkkkkko..okkkkkkko..",
    "...ooooooo....ooooooo...",
    "........................",
    "........................",
]

# 24x24 super minion: horned, caped heavy infantry with a big blade
SUPER = [
    "........................",
    "..o..................o..",
    "..oUo....oooooo....oUo..",
    "..oUUo..oUUUUUUo..oUUo..",
    "...oUUooUcCCCCcUooUUo...",
    "....oUoUcUssssUcUoUo....",
    "....oUUUsssossssUUUo....",
    ".....oUssssssssssUo.....",
    ".....oUUssssssssUUo.....",
    "......oUUUUUUUUUUo......",
    "....ooUUUUUccUUUUUoo....",
    "...oUUUUUUcCCcUUUUUUo...",
    "..oUUcUUUUccccUUUUcUUo..",
    "..oUUcUUUUUUUUUUUUcUUo..",
    "..oUucUUUcCCCCcUUUcUuo..",
    "..oUUcUUUcCCCCcUUUcUUo..",
    "...oUUuUUUUUUUUUUuUUo...",
    "....oUUuuUUUUUUuuUUo....",
    "....oUUUoUUUUUUoUUUo.M..",
    "....oUUo.oUUUUo.oUUo.MM.",
    "....oUo..oUUUUo..oUo.MM.",
    "....oMo..oMMMMo..oMo..M.",
    ".....o...oMMMMo...o...M.",
    ".........oo..oo.........",
]
SUPER_B_BOTTOM = [
    "....oMo..oMMMMo..oMo.MM.",
    ".....o...oMMMMo...o..M..",
    ".........oo..oo.........",
]

# ----------------------------------------------------------------------------
# STRUCTURES 48x48 cells. Rows: blue tower, blue core, red tower, red core.
# ----------------------------------------------------------------------------
STONE = {
    "d": hexc("#3a4560"), "s": hexc("#5a6a8a"), "m": hexc("#8ca0c0"), "l": hexc("#c0d0e8"),
    "w": hexc("#eef4ff"), "k": hexc("#2a3248"),
    "g": hexc("#c98a1e"), "G": hexc("#ffd84a"), "y": hexc("#fff4b0"),
    "mo": hexc("#2f7a4a"), "mO": hexc("#57c85a"),
}


def team_cols(team):
    if team == "blue":
        return (hexc("#1c3f8f"), hexc("#2c6be0"), hexc("#54a8ff"), hexc("#b0e8ff"))
    return (hexc("#7a1f2b"), hexc("#d63b34"), hexc("#ff6b4a"), hexc("#ffd08a"))


def draw_tower(team):
    d, m, l, hi = team_cols(team)
    img = Img(48, 48)
    P = lambda x, y, w, h, c: img.rect(x, y, w, h, c)
    # plinth / steps
    P(5, 44, 38, 3, STONE["k"])
    P(8, 41, 32, 3, STONE["d"])
    P(10, 39, 28, 2, STONE["m"])
    P(12, 37, 24, 2, STONE["s"])
    # moss on plinth
    P(9, 41, 4, 1, STONE["mo"]); P(34, 40, 4, 2, STONE["mo"]); P(33, 40, 2, 1, STONE["mO"])
    P(13, 39, 3, 1, STONE["mo"]); P(31, 42, 5, 1, STONE["mo"])
    # pillar
    P(14, 21, 20, 17, STONE["k"])
    P(15, 21, 18, 16, STONE["s"])
    P(15, 21, 5, 16, STONE["m"])     # lit left face
    P(29, 21, 4, 16, STONE["d"])     # shaded right face
    # bricks
    for by in (24, 28, 32, 36):
        P(15, by, 18, 1, STONE["d"])
    for bx, by in ((19, 25), (25, 25), (17, 29), (22, 29), (27, 29), (19, 33), (25, 33), (17, 37), (23, 37)):
        P(bx, by, 1, 2, STONE["d"])
    P(15, 21, 5, 1, STONE["l"])
    # gold trim bands
    P(13, 20, 22, 2, STONE["g"])
    P(13, 20, 22, 1, STONE["G"])
    P(14, 35, 20, 2, STONE["g"])
    P(14, 35, 20, 1, STONE["G"])
    # team banner hanging from trim
    P(20, 22, 8, 13, OUT)
    P(21, 22, 6, 11, m)
    P(21, 22, 2, 11, l)
    P(26, 22, 1, 11, d)
    P(22, 31, 2, 1, d); P(24, 31, 2, 1, d)   # swallow-tail hint
    P(23, 26, 2, 4, hi); P(22, 27, 4, 2, hi)  # emblem sparkle
    # battlements
    P(11, 17, 26, 4, STONE["k"])
    P(11, 17, 26, 2, STONE["m"])
    P(13, 14, 5, 4, STONE["m"]); P(21, 14, 6, 4, STONE["m"]); P(30, 14, 5, 4, STONE["m"])
    P(13, 14, 2, 3, STONE["l"]); P(21, 14, 2, 3, STONE["l"]); P(30, 14, 2, 3, STONE["l"])
    P(18, 16, 2, 2, STONE["m"]); P(28, 16, 2, 2, STONE["m"])
    # floating crystal
    cx, top = 24, 1
    gem = [
        "......oooo......",
        ".....oddmmo.....",
        "....oddmmmlo....",
        "...oddmmmlllo...",
        "..oddmmmllllmo..",
        "..odmmmllllhmo..",
        "..odmmllllhhmo..",
        "..odmmlllhhhmo..",
        "..oddmlllhhhmo..",
        "...oddmllhhmo...",
        "....oddmlhmo....",
        ".....oddmmo.....",
        "......oooo......",
    ]
    gp = {"o": OUT, "d": d, "m": m, "l": l, "h": hi}
    gimg = from_ascii(gem, gp, 16, 13)
    img.blit(gimg, cx - 8, top)
    # sparkles
    P(cx - 10, 5, 1, 1, hi); P(cx + 9, 9, 1, 1, hi); P(cx + 8, 3, 1, 1, STONE["w"])
    return img


def draw_core(team):
    d, m, l, hi = team_cols(team)
    img = Img(48, 48)
    P = lambda x, y, w, h, c: img.rect(x, y, w, h, c)
    # pedestal
    P(4, 43, 40, 4, STONE["k"])
    P(6, 40, 36, 3, STONE["d"])
    P(8, 37, 32, 3, STONE["s"])
    P(8, 37, 32, 1, STONE["m"])
    P(8, 37, 3, 3, STONE["m"]); P(37, 37, 3, 3, STONE["d"])
    P(5, 42, 6, 1, STONE["mo"]); P(37, 42, 6, 1, STONE["mo"]); P(12, 41, 4, 1, STONE["mo"])
    # gold trim + team inlay
    P(9, 36, 30, 1, STONE["G"])
    P(12, 39, 24, 1, STONE["g"])
    for x in range(14, 35, 4):
        P(x, 41, 2, 1, l)
    P(22, 41, 4, 1, hi)
    # main crystal (22 wide, 30 tall) centered at 24
    gem = [
        "..........oooooo..........",
        ".........oddmmmlo.........",
        "........oddmmmlllo........",
        ".......oddmmmmllllo.......",
        "......oddmmmmmlllllo......",
        ".....oddmmmmmlllllllo.....",
        "....oddmmmmmllllllhhlo....",
        "...oddmmmmmmllllllhhhlo...",
        "...odmmmmmmmlllllhhhhmo...",
        "..oddmmmmmmmlllllhhhhhmo..",
        "..odmmmmmmmmlllllhhhhhmo..",
        "..odmmmmmmmmllllhhhhhhmo..",
        "..odmmmmmmmmllllhhhhhhmo..",
        "..odmmmmmmmmlllhhhhhhhmo..",
        "..odmmmmmmmmlllhhhhhhlmo..",
        "..oddmmmmmmmlllhhhhhllmo..",
        "...odmmmmmmmlllhhhhllmo...",
        "...oddmmmmmmlllhhhlllmo...",
        "....oddmmmmmlllhhlllmo....",
        ".....oddmmmmlllhlllmo.....",
        "......oddmmmllllllmo......",
        ".......oddmmlllllmo.......",
        "........oddmllllmo........",
        ".........oddmllmo.........",
        "..........oddmmo..........",
        "...........odmo...........",
        "............oo............",
    ]
    gp = {"o": OUT, "d": d, "m": m, "l": l, "h": hi}
    gimg = from_ascii(gem, gp, 26, 27)
    img.blit(gimg, 11, 8)
    # white shine
    P(20, 14, 2, 2, (255, 255, 255, 255)); P(18, 17, 2, 3, (255, 255, 255, 230)); P(22, 13, 1, 1, (255, 255, 255, 255))
    # side floating shards
    for (sx, sy) in ((7, 22), (37, 19)):
        P(sx, sy, 3, 5, OUT); P(sx + 1, sy + 1, 1, 3, l); P(sx + 1, sy + 2, 1, 1, hi)
    # gold ring accents on base
    P(10, 31, 2, 2, STONE["G"]); P(36, 31, 2, 2, STONE["G"])
    return img


def build_structures_sheet():
    sheet = Img(48, 192)
    sheet.blit(draw_tower("blue"), 0, 0)
    sheet.blit(draw_core("blue"), 0, 48)
    sheet.blit(draw_tower("red"), 0, 96)
    sheet.blit(draw_core("red"), 0, 144)
    return sheet


# ----------------------------------------------------------------------------
# CLOUD SHADOWS (480x360, transparent dark blobs)
# ----------------------------------------------------------------------------
def build_clouds():
    import random
    rnd = random.Random(77)
    img = Img(480, 360)
    for _ in range(10):
        cx = rnd.randint(0, 479); cy = rnd.randint(-20, 379)
        rx = rnd.randint(55, 115); ry = rnd.randint(26, 54)
        # two overlapping lobes so blobs read as clouds, with soft alpha rings
        lobes = [(cx, cy, rx, ry), (cx + rnd.randint(-40, 40), cy + rnd.randint(-10, 10), int(rx * 0.7), int(ry * 0.8))]
        for (lx, ly, lrx, lry) in lobes:
            for y in range(max(0, ly - lry), min(360, ly + lry + 1)):
                for x in range(max(0, lx - lrx), min(480, lx + lrx + 1)):
                    nx = (x - lx) / lrx; ny = (y - ly) / lry
                    d = nx * nx + ny * ny
                    if d < 1.0:
                        a = 255 if d < 0.55 else (150 if d < 0.8 else 70)
                        if a >= img.p[y][x][3]:
                            img.p[y][x] = (6, 18, 40, a)
    return img


# ----------------------------------------------------------------------------
# ICONS (pixel art grids scaled with nearest neighbour)
# ----------------------------------------------------------------------------
ICON_ART = [
    "................................",
    "...........ooooooooo............",
    "..........oGGGGGGGGGo...........",
    ".........oGGyyyGGGGGGo..........",
    "........oGGyGGGgGGGGGGGo........",
    ".......oGGyGGggggGGGGGGGo.......",
    "......oGGyGGggGgggGGGGGGGo......",
    ".....oGGyGGgggGggggGGGGGGGo.....",
    ".....oGyGGggggGgggggGGhGGGo.....",
    "....oGGyGGgggggGggggGGhhGGGo....",
    "....oGyGGggggggggggggGhhhGGo....",
    "....ooGGgggggggggggggGhhhhGo....",
    "....oGGggggggggggggggGhhhhGGo...",
    "...oGGyggggggggggggggGhhhhhGo...",
    "...oGyyggggggggggggggGhhhhhGo...",
    "...ooGGggggggggggggggGhhhhhGo...",
    "....oGGggggggggggggggGhhhhhGo...",
    "....oGGggggggggggggggGhhhhGGo...",
    "....oGGgggggggggggggGGhhhGGo....",
    "....oGGggggggggggggGGGhhGGGo....",
    ".....oGGgggggggggggGGGhhGGo.....",
    ".....oGGggggggggggGGGGhGGGo.....",
    "......oGGgggggggggGGGGGGGo......",
    ".......oGGggggggGGGGGGGGo.......",
    "........oGGggggGGGGGGGGo........",
    ".........oGGgGGGGGGGGo..........",
    "..........oooGGGGGoo............",
    "............ooooo...............",
    "................................",
    "................................",
    "................................",
    "................................",
]
ICON_PAL = {
    ".": (0, 0, 0, 0),
    "o": hexc("#14241c"),
    "G": hexc("#1e7a4a"), "g": hexc("#2fb05a"), "h": hexc("#8fe86a"),
    "y": hexc("#ffd84a"),
}


def build_icon_32():
    # 32x32 art with a dark rounded tile backdrop, crystal outlined in gold
    art = Img(32, 32)
    bg_d = hexc("#0d2b2e"); bg_m = hexc("#134a44"); bg_l = hexc("#1d6b55")
    for y in range(32):
        for x in range(32):
            # rounded square mask
            if (x in (0, 31) and y in (0, 1, 2, 29, 30, 31)) or (y in (0, 31) and x in (0, 1, 2, 29, 30, 31)):
                continue
            if (x in (0, 1) and y in (0, 1, 30, 31)) or (x in (30, 31) and y in (0, 1, 30, 31)):
                continue
            t = (x + y) / 62.0
            c = mix(bg_d, bg_l, 0.25 + 0.6 * t)
            # diagonal pixel rays
            if (x - y) % 16 in (0, 1, 2) and 2 < x < 29 and 2 < y < 29:
                c = mix(c, bg_m, 0.6)
            art.p[y][x] = (c[0], c[1], c[2], 255)
    # border gold pixels
    border = hexc("#c98a1e"); border2 = hexc("#ffd84a")
    for i in range(3, 29):
        art.p[2][i] = border; art.p[29][i] = border
        art.p[i][2] = border; art.p[i][29] = border
    for i in range(4, 28):
        art.p[3][i] = mix(art.p[3][i], border2, 0.25)
    # gem drawn on top, centered
    gem = [
        "....oooooooooo....",
        "...oGGGGGGGGGGo...",
        "..oGGyyyGGGGGGGo..",
        ".oGGyGGGGgGGGGGGo.",
        ".oGyGGGgggggGGGGGo",
        "oGGyGGggGgggggGGGGo",
        "oGyGGgggGgggggGGGGo",
        "oGGyGggggggggggGGGo",
        "ooGGggggggggggggGGo",
        ".oGGggggggggggggGo.",
        ".oGGgggggggggggGGo.",
        ".oGGgggggggggggGGo.",
        "..oGGgggggggggGGo..",
        "..oGGgggggggggGo...",
        "...oGGgggggggGo....",
        "....oGGgggggGo.....",
        ".....oGGggGGo......",
        "......oGGGGo.......",
        ".......oGGo........",
        "........oo.........",
    ]
    gp = {"o": hexc("#14241c"), "G": hexc("#1e7a4a"), "g": hexc("#2fb05a"), "h": hexc("#8fe86a"), "y": hexc("#ffd84a"), ".": (0, 0, 0, 0)}
    gimg = from_ascii(gem, gp, 20, 20)
    art.blit(gimg, 6, 6)
    # white sparkles
    for (x, y) in ((23, 7), (24, 8), (9, 22), (26, 21)):
        art.p[y][x] = hexc("#eaffe0")
    return art


def build_adaptive_icons():
    # Background 432x432 (24x24 art @18): dark teal gradient + pixel motif
    bg = Img(24, 24)
    c1, c2 = hexc("#0d2b2e"), hexc("#1d6b55")
    for y in range(24):
        for x in range(24):
            t = (x + y) / 46.0
            c = mix(c1, c2, t)
            if (x - y) % 8 == 0 and 1 < x < 22 and 1 < y < 22:
                c = mix(c, hexc("#134a44"), 0.5)
            bg.p[y][x] = (c[0], c[1], c[2], 255)
    # foreground 432x432 (24x24 art @18), transparent, gem inside safe zone
    fg_art = [
        "........................",
        "........................",
        "........................",
        ".........oooooooo.......",
        "........oGGGGGGGGo......",
        ".......oGGyyyGGGGGo.....",
        "......oGGyGGGgGGGGGo....",
        ".....oGGyGGgggggGGGGo...",
        ".....oGyGGgGgggggGGGo...",
        "....oGGyGgggGggggGGGGo..",
        "....oGGygggggggggggGGo..",
        "....ooGGggggggggggggGo..",
        ".....oGGggggggggggggGo..",
        ".....oGGgggggggggggGGo..",
        ".....oGGgggggggggggGGo..",
        "......oGGgggggggggGGo...",
        "......oGGggggggggGGGo...",
        ".......oGGggggggGGGo....",
        "........oGGggggGGGo.....",
        ".........oGGGGGGGo......",
        "..........ooooooo.......",
        "........................",
        "........................",
        "........................",
    ]
    gp = {"o": hexc("#14241c"), "G": hexc("#1e7a4a"), "g": hexc("#2fb05a"), "h": hexc("#8fe86a"), "y": hexc("#ffd84a"), ".": (0, 0, 0, 0)}
    fg_art_img = from_ascii(fg_art, gp, 24, 24)
    # gold outline ring removed? keep gold top only. add sparkles
    for (x, y) in ((17, 6), (18, 7), (6, 17)):
        fg_art_img.p[y][x] = hexc("#eaffe0")
    return bg.scaled(18), fg_art_img.scaled(18)


# ----------------------------------------------------------------------------
# MINION SHEETS
# ----------------------------------------------------------------------------
def _team_minion_pal(team):
    p = {"o": OUT}
    p.update(TEAMS[team]); p.update(METAL); p.update(SKIN)
    return p


def _two_frame(rows, bottom, pal, w, h):
    a = from_ascii(rows, pal, w, h)
    full = rows[:h - len(bottom)] + bottom
    b = from_ascii(full, pal, w, h)
    return a, b


def build_minion_sheets():
    small = Img(32, 64)   # rows: blue melee, blue caster, red melee, red caster
    row = 0
    for team in ("blue", "red"):
        pal = _team_minion_pal(team)
        for rows, bottom in ((MELEE, MELEE_B_BOTTOM), (CASTER, CASTER_B_BOTTOM)):
            a, b = _two_frame(rows, bottom, pal, 16, 16)
            small.blit(a, 0, row * 16); small.blit(b, 16, row * 16)
            row += 1
    siege = Img(48, 48)    # rows: blue siege, red siege
    for i, team in enumerate(("blue", "red")):
        pal = _team_minion_pal(team)
        a, b = _two_frame(SIEGE, SIEGE_B_BOTTOM, pal, 24, 24)
        siege.blit(a, 0, i * 24); siege.blit(b, 24, i * 24)
    return small, siege


def build_super_sheet():
    sheet = Img(48, 48)    # rows: blue super, red super
    for i, team in enumerate(("blue", "red")):
        pal = _team_minion_pal(team)
        a, b = _two_frame(SUPER, SUPER_B_BOTTOM, pal, 24, 24)
        sheet.blit(a, 0, i * 24); sheet.blit(b, 24, i * 24)
    return sheet


if __name__ == "__main__":
    import os
    out = os.path.join(os.path.dirname(__file__), "preview")
    os.makedirs(out, exist_ok=True)
    # previews
    sheets = {
        "minions": build_minion_sheets()[0],
        "siege": build_minion_sheets()[1],
        "structures": build_structures_sheet(),
        "clouds": build_clouds(),
        "icon": build_icon_32(),
    }
    for name, img in sheets.items():
        img.save(os.path.join(out, name + ".png"))
    # sprite preview board
    board = Img(360, 470, hexc("#3a6b5a"))
    board.blit(build_minion_sheets()[0].scaled(6), 8, 8)
    board.blit(build_minion_sheets()[1].scaled(4), 220, 8)
    # structures over dark green
    st = build_structures_sheet()
    for i in range(4):
        cell = st.crop(0, i * 48, 48, 48)
        board.blit(cell.scaled(4), 8 + (i % 2) * 196, 240 + (i // 2) * 0 if False else 240)
    board.save(os.path.join(out, "sprites_board.png"))
    board2 = Img(4 * 48 * 4 + 40, 48 * 4 + 16, hexc("#3a6b5a"))
    for i in range(4):
        board2.blit(st.crop(0, i * 48, 48, 48).scaled(4), 8 + i * (48 * 4 + 8), 8)
    board2.save(os.path.join(out, "structures_board.png"))
    build_icon_32().scaled(12).save(os.path.join(out, "icon_preview.png"))
    print("sprites ok")
