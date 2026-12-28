"""Original pixel art sprites for Emerald Lanes (GBA-era palette discipline)."""
from pixlib import Img, from_ascii, hexc, outline, recolor

OUT = hexc("#1a1c2c")

COMMON = {
    "o": OUT, "w": (255, 255, 255, 255), "e": hexc("#2a3a6a"),
    "s": hexc("#ffe0b8"), "S": hexc("#e0a878"),
}

# ----------------------------------------------------------------------------
# HEROES 24x24, 2 walk frames each, facing RIGHT (flipped in-engine for left)
# ----------------------------------------------------------------------------
BRAMBLE = {
    **COMMON,
    "g": hexc("#1e6b45"), "G": hexc("#2f9e58"), "h": hexc("#6fd85a"), "H": hexc("#b8f070"),
    "y": hexc("#ffd84a"), "Y": hexc("#c98a1e"), "b": hexc("#7e4f2e"), "B": hexc("#4e3222"),
    "c": hexc("#fff4d0"),
}
BRAMBLE_A = [
    "........oo..oo",
    ".......oGGooGGo",
    "......oGGhGoGGGo",
    ".....oGGhhhGGhhGo",
    ".....oGGhhhhhhhGo",
    "....oGGhhssssshhGo",
    "....oGGhssoossoosGo",
    "....oGGhssoossoosGo",
    "....oGGhsssssssssGo",
    ".....oGGhsssssSSGo",
    ".....oGGGhhsssSGGo",
    "......ooGGGGGGGGoo",
    ".....oyyGGGGGGGyy",
    "....oGGhGGGyyyGGGhGo",
    "...oGGhhGGGyYyGGGhhGGo",
    "...oGGhGGGGGyGGGGGhGGo",
    "...oGGGGGGbbbbGGGGGGGo",
    "...oGGGoGGbybyGGGoGGo",
    "....ooGGoGGGGGGGoGGo",
    ".....oGGGGoGGGoGGGo",
    ".....oGGGo..oGGGoGo",
    ".....obBo....obBo",
    ".....oBBo....oBBo",
    "......oo......oo.",
]
BRAMBLE_B_BOTTOM = [
    ".....oGGGo..oGGGoGo",
    "....obBo......obBo",
    "....oBBo......oBBo",
    ".....oo........oo.",
]

EMBER = {
    **COMMON,
    "r": hexc("#e04a34"), "R": hexc("#ff8a4a"), "d": hexc("#7a1f2b"),
    "j": hexc("#333c57"), "J": hexc("#56658f"), "y": hexc("#ffd84a"), "Y": hexc("#c98a1e"),
    "p": hexc("#262b44"), "b": hexc("#8a5230"), "B": hexc("#4e3222"),
}
EMBER_A = [
    "......o...oo...o",
    ".....oRo.oRRo.oRo",
    "....oRRRoRRRRoRRRo",
    "...oRRRRRRRRRRRRRo",
    "...oRRrrRRRRrrRRRo",
    "...oRrsssssssssrRo",
    "...oRrssoossoossrRo",
    "...oRrssoossoossrRo",
    "...oRrssssssssssrRo",
    "....oRrssssSSssrRo",
    "....oRRrssSSSsrRRo",
    ".....oojjjjjjjoo",
    "....ojjJjjjjjJjjo",
    "...ojjJJjyYYyJJjjjo",
    "...ojjJjjjyYyjJjjjo",
    "...ojjjjjjyyjjjjjjo",
    "...ojjjYjjjjjjYjjjo",
    "...ojojjjjbbjjjjjo",
    "....oojjjjbbjjjjoo",
    ".....ojjjjojjjjo",
    ".....ojjjo.ojjjo",
    ".....obbo...obbo",
    ".....oBBo...oBBo",
    "......oo.....oo.",
]
EMBER_B_BOTTOM = [
    ".....ojjjo.ojjjo",
    "....obbo.....obbo",
    "....oBBo.....oBBo",
    ".....oo.......oo.",
]

TIDE = {
    **COMMON,
    "u": hexc("#1c3f8f"), "U": hexc("#2c6be0"), "c": hexc("#54c8f0"), "C": hexc("#b0f0ff"),
    "h": hexc("#7ab8ff"), "n": hexc("#232946"), "t": hexc("#2aa890"), "b": hexc("#8a5230"), "B": hexc("#4e3222"),
}
TIDE_A = [
    "........ooooo",
    ".......oUUUUUo",
    "......oUUUccUUo",
    ".....oUUUcCCcUUo",
    ".....oUUUccUUUUo",
    "....ooUUUUUUUUUoo",
    "....oUhhhsssshhUo",
    "....oUhssoossossUo",
    "....oUhssoossossUo",
    "....oUhsssssssssUo",
    ".....oUhssssSSsUo",
    "......ooUUUUUUoo",
    ".....oUUUccUUUUo",
    "....oUUUcCCcUUUUo",
    "...oUUUUcCCcUUUUUo",
    "...oUUUccUUUccUUUo",
    "...oUUUUUUUUUUUUUo",
    "...oUUUUnnnnnUUUUo",
    "...oUUUUnnCnnUUUUo",
    "....ooUUUUUUUUUoo",
    ".....oUUUo.oUUUo",
    ".....oUUUo.oUUUo",
    ".....oBBBooBBBoo",
    "......ooo..ooo.",
]
TIDE_B_BOTTOM = [
    ".....oUUUo.oUUUo",
    "....oUUUo...oUUUo",
    "....oBBBoo..oBBBoo",
    ".....ooo.....ooo.",
]


def _hero_sheets():
    heroes = {}
    for name, pal, rows_a, rows_b in [
        ("bramble", BRAMBLE, BRAMBLE_A, BRAMBLE_B_BOTTOM),
        ("ember", EMBER, EMBER_A, EMBER_B_BOTTOM),
        ("tide", TIDE, TIDE_A, TIDE_B_BOTTOM),
    ]:
        a = from_ascii(rows_a, pal, 24, 24)
        rows_b_full = rows_a[:24 - len(rows_b)] + rows_b
        b = from_ascii(rows_b_full, pal, 24, 24)
        heroes[name] = (a, b)
    return heroes


def build_heroes_sheet():
    heroes = _hero_sheets()
    sheet = Img(48, 72)
    for row, name in enumerate(["bramble", "ember", "tide"]):
        a, b = heroes[name]
        sheet.blit(a, 0, row * 24)
        sheet.blit(b, 24, row * 24)
    return sheet, heroes
