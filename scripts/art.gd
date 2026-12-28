extends RefCounted
## Texture loading (embedded base64 PNGs), a hand-built 5x7 bitmap font,
## and small pixel-art draw helpers. No imported resources are required at
## runtime, so the project also runs without a .godot import cache.

const ArtData = preload("res://scripts/art_data.gd")
const Data = preload("res://scripts/data.gd")

const GLYPH_H := 7
const GLYPH_GAP := 1
const SPACE_W := 4

const GLYPHS := {
	"A": [".###.", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"],
	"B": ["####.", "#...#", "#...#", "####.", "#...#", "#...#", "####."],
	"C": [".###.", "#...#", "#....", "#....", "#....", "#...#", ".###."],
	"D": ["####.", "#...#", "#...#", "#...#", "#...#", "#...#", "####."],
	"E": ["#####", "#....", "#....", "####.", "#....", "#....", "#####"],
	"F": ["#####", "#....", "#....", "####.", "#....", "#....", "#...."],
	"G": [".###.", "#...#", "#....", "#.###", "#...#", "#...#", ".###."],
	"H": ["#...#", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"],
	"I": ["###", ".#.", ".#.", ".#.", ".#.", ".#.", "###"],
	"J": ["..###", "....#", "....#", "....#", "....#", "#...#", ".###."],
	"K": ["#...#", "#..#.", "#.#..", "##...", "#.#..", "#..#.", "#...#"],
	"L": ["#....", "#....", "#....", "#....", "#....", "#....", "#####"],
	"M": ["#...#", "##.##", "#.#.#", "#.#.#", "#...#", "#...#", "#...#"],
	"N": ["#...#", "##..#", "#.#.#", "#..##", "#...#", "#...#", "#...#"],
	"O": [".###.", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."],
	"P": ["####.", "#...#", "#...#", "####.", "#....", "#....", "#...."],
	"Q": [".###.", "#...#", "#...#", "#...#", "#.#.#", "#..#.", ".##.#"],
	"R": ["####.", "#...#", "#...#", "####.", "#.#..", "#..#.", "#...#"],
	"S": [".####", "#....", "#....", ".###.", "....#", "....#", "####."],
	"T": ["#####", "..#..", "..#..", "..#..", "..#..", "..#..", "..#.."],
	"U": ["#...#", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."],
	"V": ["#...#", "#...#", "#...#", "#...#", "#...#", ".#.#.", "..#.."],
	"W": ["#...#", "#...#", "#...#", "#.#.#", "#.#.#", "##.##", "#...#"],
	"X": ["#...#", "#...#", ".#.#.", "..#..", ".#.#.", "#...#", "#...#"],
	"Y": ["#...#", "#...#", ".#.#.", "..#..", "..#..", "..#..", "..#.."],
	"Z": ["#####", "....#", "...#.", "..#..", ".#...", "#....", "#####"],
	"0": [".###.", "#...#", "#..##", "#.#.#", "##..#", "#...#", ".###."],
	"1": ["..#..", ".##..", "..#..", "..#..", "..#..", "..#..", ".###."],
	"2": [".###.", "#...#", "....#", "...#.", "..#..", ".#...", "#####"],
	"3": ["####.", "....#", "....#", ".###.", "....#", "....#", "####."],
	"4": ["...#.", "..##.", ".#.#.", "#..#.", "#####", "...#.", "...#."],
	"5": ["#####", "#....", "####.", "....#", "....#", "#...#", ".###."],
	"6": [".###.", "#....", "#....", "####.", "#...#", "#...#", ".###."],
	"7": ["#####", "....#", "...#.", "..#..", ".#...", ".#...", ".#..."],
	"8": [".###.", "#...#", "#...#", ".###.", "#...#", "#...#", ".###."],
	"9": [".###.", "#...#", "#...#", ".####", "....#", "....#", ".###."],
	".": [".", ".", ".", ".", ".", ".", "#"],
	":": [".", ".", "#", ".", ".", "#", "."],
	"!": ["#", "#", "#", "#", "#", ".", "#"],
	"'": ["#", "#", ".", ".", ".", ".", "."],
	"-": ["...", "...", "...", "###", "...", "...", "..."],
	"+": ["...", "...", ".#.", "###", ".#.", "...", "..."],
	"/": ["..#", "..#", ".#.", ".#.", ".#.", "#..", "#.."],
	">": ["...", "#..", ".#.", "..#", ".#.", "#..", "..."],
	"<": ["...", "..#", ".#.", "#..", ".#.", "..#", "..."],
	"?": ["###", "#.#", "..#", ".#.", "...", ".#.", "..."],
	"*": ["...", "#.#", ".#.", "#.#", "...", "...", "..."],
	"%": ["#.#", "#.#", "..#", ".#.", "#..", "#.#", "#.#"],
}

static var _tex: Dictionary = {}
static var _text_cache: Dictionary = {}
static var _shadow_col := Color(0.04, 0.055, 0.1, 0.92)


static func tex(name: String) -> Texture2D:
	if _tex.has(name):
		return _tex[name]
	var raw: PackedByteArray = Marshalls.base64_to_raw(ArtData.ART_B64[name])
	var img := Image.new()
	var err := img.load_png_from_buffer(raw)
	if err != OK:
		push_error("Failed to decode embedded art '%s' (err %d)" % [name, err])
		return null
	var t := ImageTexture.create_from_image(img)
	_tex[name] = t
	return t


static func text_width(s: String, scale: int = 1) -> int:
	var w := 0
	var up := s.to_upper()
	for i in range(up.length()):
		var ch := up[i]
		if ch == " ":
			w += SPACE_W * scale
		elif GLYPHS.has(ch):
			w += (GLYPHS[ch][0].length() + GLYPH_GAP) * scale
	return max(0, w - GLYPH_GAP * scale)


static func _text_texture(s: String, color: Color, scale: int, shadow: bool) -> ImageTexture:
	var key := "%s|%s|%d|%s" % [s, color.to_html(true), scale, str(shadow)]
	if _text_cache.has(key):
		return _text_cache[key]
	if _text_cache.size() > 700:
		_text_cache.clear()
	var up := s.to_upper()
	var w: int = text_width(s, scale)
	var h: int = GLYPH_H * scale
	var pad: int = 1 if shadow else 0
	var img := Image.create(max(1, w + pad), h + pad, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for pass_i in range(2):
		var is_shadow: bool = shadow and pass_i == 0
		var col: Color = _shadow_col if is_shadow else color
		var off: int = 1 if is_shadow else 0
		var cx := 0
		for i in range(up.length()):
			var ch := up[i]
			if ch == " ":
				cx += SPACE_W * scale
				continue
			if not GLYPHS.has(ch):
				continue
			var rows: Array = GLYPHS[ch]
			var gw: int = rows[0].length()
			for gy in range(GLYPH_H):
				var row: String = rows[gy]
				for gx in range(gw):
					if row[gx] == "#":
						for oy in range(scale):
							for ox in range(scale):
								img.set_pixel(cx + gx * scale + ox + off, gy * scale + oy + off, col)
			cx += (gw + GLYPH_GAP) * scale
	var t := ImageTexture.create_from_image(img)
	_text_cache[key] = t
	return t


## Draws text. pos is the top-left corner unless align is 1 (centered) or 2 (right).
static func text(ci: CanvasItem, s: String, pos: Vector2, color: Color = Color.WHITE, scale: int = 1, align: int = 0, shadow: bool = true) -> void:
	if s == "":
		return
	var w: float = float(text_width(s, scale))
	var x: float = pos.x
	if align == 1:
		x -= w * 0.5
	elif align == 2:
		x -= w
	var t := _text_texture(s, color, scale, shadow)
	ci.draw_texture(t, Vector2(round(x), round(pos.y)))


static func panel(ci: CanvasItem, r: Rect2, bg: Color = Data.UI_BG, border: Color = Data.UI_BORDER) -> void:
	var rr := Rect2(round(r.position.x), round(r.position.y), round(r.size.x), round(r.size.y))
	ci.draw_rect(rr.grow(1.0), Data.UI_BORDER_DARK, true)
	ci.draw_rect(rr, bg, true)
	ci.draw_rect(Rect2(rr.position.x, rr.position.y, rr.size.x, 1.0), Color(1, 1, 1, 0.09), true)
	ci.draw_rect(Rect2(rr.position.x, rr.position.y, 1.0, rr.size.y), border, true)
	ci.draw_rect(Rect2(rr.position.x + rr.size.x - 1.0, rr.position.y, 1.0, rr.size.y), border.darkened(0.45), true)
	ci.draw_rect(Rect2(rr.position.x, rr.position.y + rr.size.y - 1.0, rr.size.x, 1.0), border.darkened(0.55), true)


static func bar(ci: CanvasItem, r: Rect2, frac: float, fill: Color, back: Color = Color(0.055, 0.078, 0.125, 0.95)) -> void:
	var rr := Rect2(round(r.position.x), round(r.position.y), round(r.size.x), round(r.size.y))
	ci.draw_rect(rr.grow(1.0), Data.UI_BORDER_DARK, true)
	ci.draw_rect(rr, back, true)
	var f: float = clampf(frac, 0.0, 1.0)
	if f > 0.0:
		var fw: float = max(1.0, round(rr.size.x * f))
		ci.draw_rect(Rect2(rr.position.x, rr.position.y, fw, rr.size.y), fill, true)
		ci.draw_rect(Rect2(rr.position.x, rr.position.y, fw, 1.0), Color(1, 1, 1, 0.28), true)
		ci.draw_rect(Rect2(rr.position.x, rr.position.y + rr.size.y - 1.0, fw, 1.0), fill.darkened(0.28), true)


## Rounded pixel "coin" used for gold counters.
static func coin(ci: CanvasItem, pos: Vector2, color: Color = Data.GOLD) -> void:
	var x: float = round(pos.x)
	var y: float = round(pos.y)
	ci.draw_rect(Rect2(x - 3, y - 3, 7, 7), Data.UI_BORDER_DARK, true)
	ci.draw_rect(Rect2(x - 2, y - 2, 5, 5), color, true)
	ci.draw_rect(Rect2(x - 2, y - 2, 5, 1), color.lightened(0.4), true)
	ci.draw_rect(Rect2(x - 2, y + 2, 5, 1), color.darkened(0.35), true)
	ci.draw_rect(Rect2(x - 1, y - 1, 1, 3), color.lightened(0.55), true)
