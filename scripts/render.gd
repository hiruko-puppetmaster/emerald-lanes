extends RefCounted
## World-space rendering helpers. Every function receives the Game node as
## `ci` and must only be called from inside its _draw().

const Data = preload("res://scripts/data.gd")
const Art = preload("res://scripts/art.gd")


static func _ellipse(ci: CanvasItem, c: Vector2, rx: float, ry: float, col: Color, n: int = 14) -> void:
	var pts := PackedVector2Array()
	for i in range(n):
		var a: float = TAU * float(i) / float(n)
		pts.append(Vector2(c.x + cos(a) * rx, c.y + sin(a) * ry))
	ci.draw_colored_polygon(pts, col)


static func _shadow(ci: CanvasItem, pos: Vector2, rx: float, ry: float, alpha: float = 0.34) -> void:
	_ellipse(ci, pos + Vector2(0.0, 1.0), rx, ry, Color(0.04, 0.08, 0.1, alpha), 12)
	_ellipse(ci, pos + Vector2(0.0, 1.0), rx * 0.66, ry * 0.7, Color(0.04, 0.08, 0.1, alpha), 10)


static func _flip_rect(pos: Vector2, w: float, h: float, sign: int) -> Rect2:
	if sign < 0:
		# Godot 4.8 draws a negative-width texture rect starting at rect.position
		# and extending right by |w| while mirroring the UVs. Anchoring the
		# flipped rect at pos.x + w would shift the sprite a full width to the
		# right of its hitbox/shadow, so the negative rect starts at pos.x.
		return Rect2(pos.x, pos.y, -w, h)
	return Rect2(pos.x, pos.y, w, h)


static func _circle_pts(c: Vector2, r: float, n: int = 24, a0: float = 0.0, a1: float = TAU) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(n + 1):
		var a: float = lerpf(a0, a1, float(i) / float(n))
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts


static func _dashed_circle(ci: CanvasItem, c: Vector2, r: float, col: Color, width: float = 1.5, dashes: int = 28, frac: float = 0.55, phase: float = 0.0) -> void:
	for i in range(dashes):
		var a0: float = TAU * (float(i) + phase) / float(dashes)
		var a1: float = a0 + TAU / float(dashes) * frac
		ci.draw_line(c + Vector2(cos(a0), sin(a0)) * r, c + Vector2(cos(a1), sin(a1)) * r, col, width)


# ===========================================================================
# entry point
# ===========================================================================
static func draw_world(ci: CanvasItem, g) -> void:
	var bg := Art.tex("bg")
	if bg != null:
		ci.draw_texture(bg, Vector2.ZERO)
	_draw_water_shimmer(ci, g)
	_draw_ground_fx(ci, g)
	_draw_entities(ci, g)
	_draw_projectiles(ci, g)
	_draw_overhead_fx(ci, g)
	_draw_bars(ci, g)
	_draw_ftexts(ci, g)
	_draw_aim(ci, g)
	_draw_clouds(ci, g)
	if g.debug_overlay:
		_draw_debug(ci, g)


# ===========================================================================
# ground fx: zones, rings, bursts, slashes, flashes, ghosts
# ===========================================================================
static func _draw_ground_fx(ci: CanvasItem, g) -> void:
	# enemy tower range hints near the player
	if g.player != null and g.player.alive and g.state == g.State.PLAYING:
		for s in g.structures:
			if not s.alive or s.team == g.player.team:
				continue
			var d: float = s.pos.distance_to(g.player.pos)
			if d < float(s.range) + 46.0:
				var a: float = clampf(1.0 - (d - float(s.range)) / 46.0, 0.25, 1.0)
				var c: Color = Data.DANGER
				c.a = 0.55 * a
				_dashed_circle(ci, s.pos, float(s.range), c, 1.5, 34, 0.5, fmod(g.time * 0.15, 1.0))
	# basic-attack range circle: briefly shown around the player after a sword
	# tap, using the role-based basic reach with a translucent cyan fill and a
	# bright rim (MLBB-style range feedback).
	if g.player != null and g.player.alive and g.state == g.State.PLAYING and float(g.atk_range_t) > 0.0:
		var kf: float = clampf(float(g.atk_range_t) / float(g.ATK_RANGE_TIME), 0.0, 1.0)
		var af: float = clampf(kf / 0.4, 0.0, 1.0)
		var rr: float = Data.hero_reach(g.player.kind)
		var hp: Vector2 = g.player.pos
		_ellipse(ci, hp, rr, rr, Color(0.35, 0.85, 1.0, 0.14 * af), 40)
		_draw_ring_px(ci, hp, rr - 1.0, 8.0, Color(0.42, 0.9, 1.0, 0.16 * af), 40)
		_draw_ring_px(ci, hp, rr + 3.0, 5.0, Color(0.42, 0.9, 1.0, 0.14 * af), 40)
		_draw_ring_px(ci, hp, rr, 1.6, Color(0.72, 0.97, 1.0, 0.97 * af), 40)
	# zone telegraphs
	for z in g.zones:
		if z.done:
			continue
		var p: float = clampf(float(z.t) / maxf(0.01, float(z.delay)), 0.0, 1.0)
		var col: Color = z.color
		var rad: float = float(z.radius)
		var fill := col
		fill.a = 0.14 + 0.1 * p
		_ellipse(ci, z.pos, rad, rad, fill, 26)
		var inner := col.lightened(0.35)
		inner.a = 0.34
		_ellipse(ci, z.pos, rad * (0.25 + 0.75 * p), rad * (0.25 + 0.75 * p), inner, 22)
		var rim := col.lightened(0.2)
		rim.a = 0.9
		_dashed_circle(ci, z.pos, rad, rim, 2.0, 24, 0.6, g.time * 0.6)
		var rim2 := col
		rim2.a = 0.5
		_dashed_circle(ci, z.pos, rad + 2.0, rim2, 1.0, 24, 0.35, -g.time * 0.4)
	# fx (ground layer)
	for f in g.fx:
		var p: float = clampf(float(f.t) / maxf(0.01, float(f.dur)), 0.0, 1.0)
		match f.type:
			"ghost":
				if f.kind == "hero":
					pass
				_draw_ghost(ci, f, p)
			"ring":
				var r: float = lerpf(float(f.r0), float(f.r1), 1.0 - (1.0 - p) * (1.0 - p))
				var c: Color = f.color
				c.a = (1.0 - p) * 0.95
				_draw_ring_px(ci, f.pos, r, float(f.w), c, 20)
			"burst":
				var seed_f: float = float(f.seed)
				var n: int = int(f.n)
				for i in range(n):
					var ang: float = seed_f * 1.31 + float(i) * 2.39996
					var spd: float = float(f.spd) * (0.55 + 0.45 * fmod(float(i) * 0.618 + seed_f, 1.0))
					var dist: float = spd * (p * 0.55 + p * p * 0.25)
					var sz: float = maxf(0.6, float(f.size) * (1.0 - p * 0.7))
					var pp: Vector2 = f.pos + Vector2(cos(ang) * dist, sin(ang) * dist * (0.75 if f.get("up", false) else 0.9) - (dist * 0.35 if f.get("up", false) else 0.0))
					var c2: Color = f.color
					c2.a = 1.0 - p
					ci.draw_rect(Rect2(round(pp.x - sz), round(pp.y - sz), round(sz * 2.0), round(sz * 2.0)), c2, true)
					if sz > 1.3:
						var c3: Color = Color(1, 1, 1, (1.0 - p) * 0.7)
						ci.draw_rect(Rect2(round(pp.x - sz * 0.4), round(pp.y - sz * 0.4), maxf(1.0, round(sz * 0.8)), maxf(1.0, round(sz * 0.8))), c3, true)
			"slash":
				_draw_slash(ci, f, p)
			"flash":
				var c4: Color = f.color
				c4.a = (1.0 - p) * 0.55
				var rr: float = float(f.r) * (0.6 + 0.6 * p)
				_ellipse(ci, f.pos, rr, rr, c4, 18)
				var c5: Color = f.color.lightened(0.5)
				c5.a = (1.0 - p) * 0.85
				_draw_ring_px(ci, f.pos, rr, 1.5, c5, 16)


static func _draw_ring_px(ci: CanvasItem, c: Vector2, r: float, w: float, col: Color, segs: int = 20) -> void:
	if r <= 0.5:
		return
	var prev := c + Vector2(r, 0.0)
	for i in range(1, segs + 1):
		var a: float = TAU * float(i) / float(segs)
		var cur := c + Vector2(cos(a), sin(a)) * r
		ci.draw_line(prev, cur, col, w)
		prev = cur


static func _draw_ghost(ci: CanvasItem, f: Dictionary, p: float) -> void:
	var alpha: float = clampf(float(f.get("alpha", 0.45)) * (1.0 - p), 0.0, 1.0)
	if alpha <= 0.02:
		return
	var col: Color = f.color
	var tint := Color(lerpf(1.0, col.r, 0.55), lerpf(1.0, col.g, 0.55), lerpf(1.0, col.b, 0.55), alpha)
	var sign_i: int = int(f.get("face_sign", 1))
	var hd: Dictionary = Data.HEROES[f.kind]
	var tex := Art.tex("heroes")
	var src := Rect2(0.0, float(hd.row) * 48.0, 48.0, 48.0)
	var pos := Vector2(f.pos.x - 24.0, f.pos.y - 43.0)
	ci.draw_texture_rect_region(tex, _flip_rect(pos, 48.0, 48.0, sign_i), src, tint)


static func _draw_slash(ci: CanvasItem, f: Dictionary, p: float) -> void:
	var dir: Vector2 = f.dir
	var base_ang: float = dir.angle()
	var arc: float = deg_to_rad(float(f.arc))
	var rad: float = float(f.range)
	var col: Color = f.color
	# sweeping wedge
	var lead: float = lerpf(0.15, 1.0, minf(1.0, p * 1.8))
	var a0: float = base_ang - arc * 0.5
	var a1: float = base_ang - arc * 0.5 + arc * lead
	var n: int = 10
	var pts := PackedVector2Array()
	pts.append(f.pos)
	for i in range(n + 1):
		var a: float = lerpf(a0, a1, float(i) / float(n))
		var rr: float = rad * (0.82 + 0.18 * sin(float(i) / float(n) * PI))
		pts.append(f.pos + Vector2(cos(a), sin(a)) * rr)
	var fill := col
	fill.a = (1.0 - p) * 0.42
	ci.draw_colored_polygon(pts, fill)
	# bright outer edge of the sweep
	for i in range(n):
		var t0: float = float(i) / float(n)
		var t1: float = float(i + 1) / float(n)
		var aa: float = lerpf(a0, a1, t0)
		var ab: float = lerpf(a0, a1, t1)
		var c2 := col.lightened(0.45)
		c2.a = (1.0 - p * p) * 0.95
		ci.draw_line(f.pos + Vector2(cos(aa), sin(aa)) * rad, f.pos + Vector2(cos(ab), sin(ab)) * rad, c2, 3.0)
		var c3 := col.lightened(0.3)
		c3.a = (1.0 - p) * 0.7
		ci.draw_line(f.pos + Vector2(cos(aa), sin(aa)) * (rad - 4.0), f.pos + Vector2(cos(ab), sin(ab)) * (rad - 4.0), c3, 1.5)
	# inner trail
	var back_ang: float = a1
	var c4 := col.lightened(0.65)
	c4.a = (1.0 - p) * 0.9
	ci.draw_line(f.pos + Vector2(cos(back_ang), sin(back_ang)) * 8.0, f.pos + Vector2(cos(back_ang), sin(back_ang)) * rad, c4, 2.0)


# ===========================================================================
# entities (y-sorted)
# ===========================================================================
static func _draw_entities(ci: CanvasItem, g) -> void:
	var list: Array = []
	for s in g.structures:
		if s.alive:
			list.append([s.pos.y + 2.0, 0, s])
		else:
			_draw_tower_rubble(ci, s)
	for c in g.camps:
		if c.alive:
			list.append([c.pos.y, 3, c])
	for h in g.heroes:
		if h.alive:
			list.append([h.pos.y, 1, h])
	for m in g.minions:
		if m.alive:
			list.append([m.pos.y, 2, m])
	list.sort_custom(func(a, b): return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])
	for item in list:
		var e = item[2]
		if item[1] == 0:
			_draw_structure(ci, e)
		elif item[1] == 1:
			_draw_hero(ci, e, g)
		elif item[1] == 3:
			_draw_camp(ci, e, g)
		else:
			_draw_minion(ci, e)


static func _draw_structure(ci: CanvasItem, s: Dictionary) -> void:
	var tex := Art.tex("structures")
	_shadow(ci, s.pos + Vector2(0.0, 3.0), 31.0, 9.5, 0.36)
	var row: int = int(s.sprite_row)
	var src := Rect2(0.0, float(row) * 48.0, 48.0, 48.0)
	ci.draw_texture_rect_region(tex, Rect2(round(s.pos.x - 38.0), round(s.pos.y - 70.0), 76.0, 76.0), src)


static func _draw_hero(ci: CanvasItem, h, g) -> void:
	if g.player != null and not g.is_hero_visible_to(h, int(g.player.team)):
		return
	var hd: Dictionary = Data.HEROES[h.kind]
	var row: int = int(hd.row)
	var concealed: bool = int(h.get("in_bush", -1)) >= 0 and float(h.get("bush_reveal_t", 0.0)) <= 0.0
	var alpha: float = 0.58 if concealed else 1.0
	_shadow(ci, h.pos, 13.5, 5.2, 0.34 * alpha)
	if float(h.get("blue_buff_t", 0.0)) > 0.0:
		_dashed_circle(ci, h.pos, 16.5, Color(0.32, 0.85, 1.0, 0.72 * alpha), 1.4, 8, 0.55, float(g.time) * 0.45)
	if float(h.get("red_buff_t", 0.0)) > 0.0:
		_dashed_circle(ci, h.pos, 18.5, Color(1.0, 0.48, 0.18, 0.78 * alpha), 1.5, 8, 0.55, -float(g.time) * 0.55)
	if float(h.get("warden_buff_t", 0.0)) > 0.0:
		var wc := Color(1.0, 0.88, 0.34, (0.65 + 0.25 * sin(float(g.time) * 6.0)) * alpha)
		_draw_ring_px(ci, h.pos, 20.5, 1.8, wc, 20)
	if h.is_player:
		# soft gold foot ring so the player is easy to find in a mirrored scrum
		var pc: Color = Data.GOLD
		pc.a = (0.58 + 0.20 * sin(float(g.time) * 5.0)) * alpha
		_draw_ring_px(ci, h.pos, 14.5, 1.5, pc, 18)
	var frame := 0
	var lunge := Vector2.ZERO
	var is_acting: bool = h.attack_anim_t > 0.0 or h.cast_anim_t > 0.0
	if is_acting:
		frame = 2
		var ak: float = clampf(maxf(float(h.attack_anim_t) / 0.18, float(h.cast_anim_t) / 0.28), 0.0, 1.0)
		lunge = h.facing * (sin(ak * PI) * 5.0)
	elif h.moving and int(h.anim_t * 8.5) % 2 == 1:
		frame = 1
	var bob: float = -1.0 if (h.moving and frame == 1) else 0.0
	var tex := Art.tex("heroes")
	var src := Rect2(float(frame) * 48.0, float(row) * 48.0, 48.0, 48.0)
	var sz := 48.0
	var pos := Vector2(h.pos.x - sz * 0.5 + lunge.x, h.pos.y - 43.0 + bob + lunge.y)
	var recalling: bool = float(h.get("recall_t", 0.0)) > 0.0
	var rec_rp: float = clampf(1.0 - float(h.get("recall_t", 0.0)) / 3.2, 0.0, 1.0) if recalling else 0.0
	if recalling:
		_draw_recall_floor(ci, h.pos, rec_rp, float(g.time))
		if rec_rp > 0.72:
			pos.y -= (rec_rp - 0.72) / 0.28 * 7.0
	if h.slow_t > 0.0:
		var fc := Color(0.55, 0.82, 1.0, 0.55)
		_draw_ring_px(ci, h.pos, 13.0, 1.5, fc, 14)
	if float(h.get("stun_t", 0.0)) > 0.0:
		_draw_ring_px(ci, h.pos + Vector2(0.0, -40.0), 8.0, 1.5, Color(1.0, 0.88, 0.32, 0.9), 12)
	var mod := Color(1.0, 1.0, 1.0, alpha)
	ci.draw_texture_rect_region(tex, _flip_rect(pos, sz, sz, int(h.face_sign)), src, mod)
	if h.hit_flash_t > 0.0:
		var m := Color(1.45, 1.45, 1.45, 0.85 * alpha)
		ci.draw_texture_rect_region(tex, _flip_rect(pos, sz, sz, int(h.face_sign)), src, m)
	if recalling:
		_draw_recall_overlay(ci, h.pos, rec_rp, float(g.time))


static func _draw_minion(ci: CanvasItem, m) -> void:
	var team_row: int = 0 if m.team == Data.BLUE else 2
	if m.kind == "super":
		var tex_s := Art.tex("super")
		_shadow(ci, m.pos, 12.5, 5.2, 0.36)
		var frame_s: int = 1 if (m.moving and int(m.anim_t * 7.0) % 2 == 1) else 0
		var row_s: int = 0 if m.team == Data.BLUE else 1
		var src_s := Rect2(float(frame_s) * 24.0, float(row_s) * 24.0, 24.0, 24.0)
		var bob_s: float = -1.5 if (m.moving and frame_s == 1) else 0.0
		var pos_s := Vector2(round(m.pos.x - 18.0), round(m.pos.y - 34.0 + bob_s))
		ci.draw_texture_rect_region(tex_s, _flip_rect(pos_s, 36.0, 36.0, int(m.face_sign)), src_s)
		if m.hit_flash_t > 0.0:
			ci.draw_texture_rect_region(tex_s, _flip_rect(pos_s, 36.0, 36.0, int(m.face_sign)), src_s, Color(2.6, 2.6, 2.6, 0.85))
		return
	if m.kind == "siege":
		var tex := Art.tex("siege")
		_shadow(ci, m.pos, 15.0, 6.0, 0.34)
		var frame: int = 1 if (m.moving and int(m.anim_t * 7.0) % 2 == 1) else 0
		var row: int = 0 if m.team == Data.BLUE else 1
		var src := Rect2(float(frame) * 24.0, float(row) * 24.0, 24.0, 24.0)
		var bob: float = -1.0 if (m.moving and frame == 1) else 0.0
		var pos := Vector2(round(m.pos.x - 18.0), round(m.pos.y - 34.0 + bob))
		ci.draw_texture_rect_region(tex, _flip_rect(pos, 36.0, 36.0, int(m.face_sign)), src)
		return
	var tex2 := Art.tex("minions")
	_shadow(ci, m.pos, 8.0, 3.4, 0.32)
	var frame2: int = 1 if (m.moving and int(m.anim_t * 8.0) % 2 == 1) else 0
	var row2: int = team_row + int(m.sheet_row)
	var src2 := Rect2(float(frame2) * 16.0, float(row2) * 16.0, 16.0, 16.0)
	var bob2: float = -1.0 if (m.moving and frame2 == 1) else 0.0
	var pos2 := Vector2(round(m.pos.x - 12.0), round(m.pos.y - 22.0 + bob2))
	ci.draw_texture_rect_region(tex2, _flip_rect(pos2, 24.0, 24.0, int(m.face_sign)), src2)


# ===========================================================================
# projectiles
# ===========================================================================
static func _draw_projectiles(ci: CanvasItem, g) -> void:
	for p in g.projectiles:
		if p.dead:
			continue
		var pos: Vector2 = p.pos
		var col: Color = p.color
		var core: Color = p.core
		var k: String = p.kind
		if k == "arrow":
			var dir: Vector2 = p.dir
			var tail: Vector2 = pos - dir * 9.0
			ci.draw_line(tail, pos, col.darkened(0.2), 2.0)
			ci.draw_line(tail + dir * 3.0, pos, core, 1.0)
			ci.draw_rect(Rect2(round(pos.x) - 1.0, round(pos.y) - 1.0, 3.0, 3.0), core, true)
			var tip: Vector2 = pos + dir * 3.0
			ci.draw_line(pos + Vector2(-dir.y, dir.x) * 2.0, tip, Color(1, 1, 1, 0.95), 1.0)
			ci.draw_line(pos - Vector2(-dir.y, dir.x) * 2.0, tip, Color(1, 1, 1, 0.95), 1.0)
		elif k == "orb" or k == "minion_orb" or k == "siege_orb":
			var r: float = float(p.radius)
			var d2: Vector2 = p.dir
			for i in range(3, 0, -1):
				var tp: Vector2 = pos - d2 * float(i) * 3.5
				var tc := col
				tc.a = 0.12 + 0.08 * float(3 - i)
				ci.draw_circle(tp, r * (1.0 - 0.18 * float(i)), tc)
			ci.draw_circle(pos, r + 1.0, col.darkened(0.45))
			ci.draw_circle(pos, r, col)
			ci.draw_circle(pos + Vector2(-0.8, -0.8), r * 0.55, core)
			if k == "siege_orb":
				ci.draw_rect(Rect2(round(pos.x) - 1.0, round(pos.y) - 1.0, 2.0, 2.0), Color(1, 1, 1, 0.9), true)
		elif k == "tower_shot" or k == "core_shot":
			var r2: float = 6.0 if k == "tower_shot" else 7.5
			var d3: Vector2 = p.dir
			for i in range(5, 0, -1):
				var tp2: Vector2 = pos - d3 * float(i) * 5.0
				var tc2 := col
				tc2.a = 0.08 + 0.07 * float(5 - i)
				ci.draw_circle(tp2, r2 * (1.0 - 0.13 * float(i)), tc2)
			ci.draw_circle(pos, r2 + 1.5, col.darkened(0.5))
			ci.draw_circle(pos, r2, col)
			ci.draw_circle(pos + Vector2(-1.0, -1.0), r2 * 0.55, core)
			ci.draw_circle(pos + Vector2(-2.0, -2.0), r2 * 0.25, Color(1, 1, 1, 0.95))
		elif k == "skill_line":
			var dir2: Vector2 = p.dir
			var r3: float = float(p.radius)
			var col2: Color = p.color
			# comet-like trail + bright core
			for i in range(7, 0, -1):
				var tp3: Vector2 = pos - dir2 * float(i) * 6.0
				var tr := col2
				tr.a = 0.34 * (1.0 - float(i) / 8.0)
				ci.draw_circle(tp3, r3 * (1.15 - 0.09 * float(i)), tr)
			var glow := col2
			glow.a = 0.3
			ci.draw_circle(pos, r3 + 4.0, glow)
			ci.draw_circle(pos, r3 + 1.0, col2.darkened(0.35))
			ci.draw_circle(pos, r3, col2)
			ci.draw_circle(pos + dir2 * 1.5, r3 * 0.58, core)
			# two trailing sparks
			for s: float in [-1.0, 1.0]:
				var perp: Vector2 = Vector2(-dir2.y, dir2.x) * s
				ci.draw_rect(Rect2(round(pos.x + perp.x * (r3 + 2.0) - 1.0), round(pos.y + perp.y * (r3 + 2.0) - 1.0), 2.0, 2.0), core, true)


# ===========================================================================
# overhead fx, bars, ftexts
# ===========================================================================
static func _draw_overhead_fx(ci: CanvasItem, g) -> void:
	for f in g.fx:
		var p: float = clampf(float(f.t) / maxf(0.01, float(f.dur)), 0.0, 1.0)
		match f.type:
			"hit":
				var c: Color = f.color
				var r: float = (3.0 + 5.0 * float(f.size)) * (0.6 + 0.8 * p)
				c.a = 1.0 - p
				# 4-point pixel sparkle
				ci.draw_rect(Rect2(round(f.pos.x - r), round(f.pos.y - 1.0), round(r * 2.0), 2.0), c, true)
				ci.draw_rect(Rect2(round(f.pos.x - 1.0), round(f.pos.y - r), 2.0, round(r * 2.0)), c, true)
				var cw := Color(1, 1, 1, (1.0 - p) * 0.9)
				ci.draw_rect(Rect2(round(f.pos.x - 2.0), round(f.pos.y - 2.0), 4.0, 4.0), cw, true)
				var cd: Color = f.color
				cd.a = (1.0 - p) * 0.8
				for i in range(4):
					var a: float = PI * 0.25 + float(i) * PI * 0.5
					var d: Vector2 = Vector2(cos(a), sin(a)) * r * 0.8
					ci.draw_rect(Rect2(round(f.pos.x + d.x) - 1.0, round(f.pos.y + d.y) - 1.0, 2.0, 2.0), cd, true)
			"recall_beam":
				var rb_c: Color = f.color
				var bw: float = (18.0 + 10.0 * (1.0 - p)) * (1.0 - p * 0.65)
				var bh: float = 135.0
				ci.draw_rect(Rect2(f.pos.x - bw, f.pos.y - bh, bw * 2.0, bh), Color(rb_c.r, rb_c.g, rb_c.b, (1.0 - p) * 0.34), true)
				ci.draw_rect(Rect2(f.pos.x - bw * 0.45, f.pos.y - bh, bw * 0.9, bh), Color(1.0, 0.98, 0.86, (1.0 - p) * 0.68), true)
				_ellipse(ci, f.pos, bw * 1.4, bw * 0.55, Color(rb_c.r, rb_c.g, rb_c.b, (1.0 - p) * 0.5), 18)
			"cast":
				var c2: Color = f.color
				c2.a = (1.0 - p) * 0.9
				var r2: float = 9.0 + 16.0 * p
				_draw_ring_px(ci, f.pos, r2, 2.0, c2, 12)
				var c3: Color = f.color.lightened(0.5)
				c3.a = (1.0 - p) * 0.7
				for i in range(4):
					var a2: float = float(i) * PI * 0.5 + 0.4
					var d2: Vector2 = Vector2(cos(a2), sin(a2))
					ci.draw_line(f.pos + d2 * 4.0, f.pos + d2 * (r2 + 3.0), c3, 1.5)


static func _draw_bars(ci: CanvasItem, g) -> void:
	# structures
	for s in g.structures:
		if not s.alive:
			continue
		var w: float = 52.0 if s.cls == "tower" else 58.0
		var by: float = s.pos.y - (84.0 if s.cls == "tower" else 80.0)
		var r := Rect2(round(s.pos.x - w * 0.5), round(by), w, 4.0)
		var frac: float = float(s.hp) / float(s.max_hp)
		var col: Color = Data.TEAM_COLOR[s.team]
		if not s.vulnerable:
			col = Color(0.5, 0.54, 0.62)
		_bordered_bar(ci, r, frac, col, Data.TEAM_LIGHT[s.team] if s.vulnerable else Color(0.75, 0.78, 0.85))
		if not s.vulnerable:
			# striped shield overlay hint
			for i in range(0, int(w) - 2, 6):
				var sx: float = r.position.x + 2.0 + float(i)
				if sx < r.position.x + (w - 2.0) * frac:
					ci.draw_line(Vector2(sx, r.position.y), Vector2(sx + 2.0, r.position.y + 3.0), Color(0.1, 0.12, 0.18, 0.6), 1.0)
		elif s.cls == "core":
			# pulsing gem dot
			var tw: float = 0.5 + 0.5 * sin(g.time * 4.0)
			var gc: Color = Data.TEAM_LIGHT[s.team]
			gc.a = 0.55 + 0.45 * tw
			ci.draw_rect(Rect2(round(s.pos.x) - 1.0, round(by) - 4.0, 3.0, 2.0), gc, true)
	# neutral camps & boss
	for c in g.camps:
		if not c.alive:
			continue
		var td: Dictionary = Data.JUNGLE_TYPES[c.kind]
		var cw: float = 54.0 if bool(c.is_boss) else 30.0
		var cby: float = round(c.pos.y - (44.0 if bool(c.is_boss) else 28.0))
		var cr := Rect2(round(c.pos.x - cw * 0.5), cby, cw, 5.0 if bool(c.is_boss) else 3.5)
		_bordered_bar(ci, cr, float(c.hp) / maxf(1.0, float(c.max_hp)), td.color, td.accent)
		if bool(c.is_boss):
			Art.text(ci, "ANCIENT WARDEN", Vector2(round(c.pos.x), cby - 9.0), td.accent, 1, 1, true)
	# heroes
	for h in g.heroes:
		if not h.alive:
			continue
		if g.player != null and not g.is_hero_visible_to(h, int(g.player.team)):
			continue
		var w2 := 34.0
		var bx: float = round(h.pos.x - w2 * 0.5) + 3.0
		var by2: float = round(h.pos.y - 50.0)
		if h.is_player:
			Art.text(ci, str(h.name), Vector2(round(h.pos.x), by2 - 9.0), Data.UI_TEXT, 1, 1, true)
		if float(h.get("mark_t", 0.0)) > 0.0:
			var mc := Vector2(round(h.pos.x), by2 - 9.0)
			var dia := PackedVector2Array([mc + Vector2(0, -4), mc + Vector2(6, 0), mc + Vector2(0, 4), mc + Vector2(-6, 0)])
			ci.draw_colored_polygon(dia, Color(0.06, 0.16, 0.24, 0.92))
			ci.draw_polyline(PackedVector2Array([dia[0], dia[1], dia[2], dia[3], dia[0]]), Color(0.28, 0.92, 1.0, 0.95), 1.2)
			ci.draw_circle(mc, 1.8, Color(0.75, 0.98, 1.0, 1.0))
		var frac2: float = float(h.hp) / float(h.max_hp)
		var fill: Color = Data.HP_GREEN
		if not h.is_player:
			fill = Color(0.35, 0.78, 1.0) if h.team == g.player.team else Data.HP_RED
		var rr := Rect2(bx, by2, w2, 4.0)
		_bordered_bar(ci, rr, frac2, fill, Data.GOLD if h.is_player else fill.lightened(0.35))
		# subtle 4-segment ticks across the hero HP bar
		for seg in range(1, 4):
			var sx2: float = round(bx + w2 * (float(seg) / 4.0))
			ci.draw_line(Vector2(sx2, by2), Vector2(sx2, by2 + 3.0), Color(0.06, 0.08, 0.13, 0.65), 1.0)
		if h.shield > 0.0:
			var sf: float = clampf(float(h.shield) / float(h.max_hp), 0.0, 1.0)
			var sw: float = maxf(1.0, round(w2 * sf))
			ci.draw_rect(Rect2(bx, by2, sw, 4.0), Color(0.6, 0.9, 1.0, 0.85), true)
		# circular level badge on the left of the HP bar
		var badge_c := Vector2(bx - 5.0, by2 + 2.0)
		ci.draw_circle(badge_c, 5.5, Data.UI_BORDER_DARK)
		ci.draw_circle(badge_c, 4.5, Color(0.12, 0.16, 0.24, 0.96))
		var lv_col: Color = Data.GOLD if h.is_player else Data.UI_TEXT
		Art.text(ci, str(int(h.level)), Vector2(badge_c.x + 1.0, badge_c.y - 3.0), lv_col, 1, 1, false)
		# slow indicator tick
		if h.slow_t > 0.0:
			ci.draw_rect(Rect2(bx, by2 + 5.0, w2 * 0.1, 1.0), Color(0.55, 0.82, 1.0, 0.9), true)
		if h.is_player and g.player != null and g.player.alive:
			var bounce: float = 2.0 + sin(g.time * 5.0) * 1.5
			var cx: float = h.pos.x
			var ty: float = by2 - 16.0 - bounce
			var tri := PackedVector2Array([Vector2(cx - 4.0, ty - 4.0), Vector2(cx + 4.0, ty - 4.0), Vector2(cx, ty + 1.0)])
			ci.draw_colored_polygon(tri, Data.UI_BORDER_DARK)
			var tri2 := PackedVector2Array([Vector2(cx - 3.0, ty - 3.0), Vector2(cx + 3.0, ty - 3.0), Vector2(cx, ty)])
			ci.draw_colored_polygon(tri2, Data.GOLD)
	# minions
	for m in g.minions:
		if not m.alive:
			continue
		var w3: float = 24.0 if m.kind == "super" else (22.0 if m.kind == "siege" else 16.0)
		var bx2: float = round(m.pos.x - w3 * 0.5)
		var by3: float = round(m.pos.y - (44.0 if m.kind == "super" else (42.0 if m.kind == "siege" else 28.0)))
		var frac3: float = clampf(float(m.hp) / float(m.max_hp), 0.0, 1.0)
		var col3: Color = Color(0.35, 0.72, 1.0) if m.team == Data.BLUE else Color(1.0, 0.4, 0.34)
		if m.team != g.player.team:
			col3 = Data.TEAM_COLOR[m.team].lightened(0.15)
		if float(m.get("mark_t", 0.0)) > 0.0:
			var mmc := Vector2(round(m.pos.x), by3 - 6.0)
			var mdia := PackedVector2Array([mmc + Vector2(0, -3), mmc + Vector2(5, 0), mmc + Vector2(0, 3), mmc + Vector2(-5, 0)])
			ci.draw_colored_polygon(mdia, Color(0.06, 0.16, 0.24, 0.9))
			ci.draw_polyline(PackedVector2Array([mdia[0], mdia[1], mdia[2], mdia[3], mdia[0]]), Color(0.28, 0.92, 1.0, 0.95), 1.0)
			ci.draw_circle(mmc, 1.3, Color(0.8, 0.98, 1.0, 1.0))
		if frac3 < 0.999:
			ci.draw_rect(Rect2(bx2 - 1.0, by3 - 1.0, w3 + 2.0, 4.0), Data.UI_BORDER_DARK, true)
			ci.draw_rect(Rect2(bx2, by3, w3, 2.0), Color(0.06, 0.08, 0.13, 0.95), true)
			ci.draw_rect(Rect2(bx2, by3, maxf(1.0, round(w3 * frac3)), 2.0), col3, true)
		else:
			ci.draw_rect(Rect2(bx2, by3 + 1.0, w3, 1.0), Color(0.05, 0.08, 0.12, 0.55), true)
			ci.draw_rect(Rect2(bx2, by3 + 1.0, w3, 1.0), Color(col3.r, col3.g, col3.b, 0.85), true)


static func _bordered_bar(ci: CanvasItem, r: Rect2, frac: float, fill: Color, edge: Color) -> void:
	ci.draw_rect(Rect2(r.position.x - 1.0, r.position.y - 1.0, r.size.x + 2.0, r.size.y + 2.0), Data.UI_BORDER_DARK, true)
	ci.draw_rect(Rect2(r.position.x - 1.0, r.position.y - 1.0, r.size.x + 2.0, 1.0), edge.darkened(0.25), true)
	ci.draw_rect(r, Color(0.05, 0.07, 0.12, 0.96), true)
	var f: float = clampf(frac, 0.0, 1.0)
	if f > 0.0:
		var fw: float = maxf(1.0, round(r.size.x * f))
		ci.draw_rect(Rect2(r.position.x, r.position.y, fw, r.size.y), fill, true)
		ci.draw_rect(Rect2(r.position.x, r.position.y, fw, 1.0), fill.lightened(0.35), true)
		ci.draw_rect(Rect2(r.position.x, r.position.y + r.size.y - 1.0, fw, 1.0), fill.darkened(0.35), true)
		# segment ticks
		var seg: float = 20.0 if r.size.x >= 24.0 else 10.0
		var lvl_hp: float = float(f * seg)
		var k: float = 1.0
		while k < lvl_hp:
			ci.draw_rect(Rect2(r.position.x + round(r.size.x * k / seg), r.position.y + 1.0, 1.0, r.size.y - 2.0), Color(0.04, 0.06, 0.1, 0.45), true)
			k += 1.0


static func _draw_ftexts(ci: CanvasItem, g) -> void:
	for t in g.ftexts:
		var p: float = clampf(float(t.t) / maxf(0.01, float(t.dur)), 0.0, 1.0)
		var c: Color = t.color
		c.a = 1.0 - p * p * p
		var rise: float = 16.0 * (1.0 - (1.0 - p) * (1.0 - p))
		var pos: Vector2 = t.pos + Vector2(0.0, -rise)
		var sc: int = int(t.scale)
		var s: String = t.text
		# dark backing for readability
		var tw: float = float(Art.text_width(s, sc))
		if sc >= 1 and s.length() <= 8:
			ci.draw_rect(Rect2(round(pos.x - tw * 0.5) - 1.0, round(pos.y) - 1.0, tw + 2.0, 7.0 * sc + 2.0), Color(0.03, 0.05, 0.09, 0.55 * c.a), true)
		Art.text(ci, s, pos, c, sc, 1, true)


# ===========================================================================
# aim indicator
# ===========================================================================
static func _draw_aim(ci: CanvasItem, g) -> void:
	if g.aim_skill < 0 or g.player == null or not g.player.alive:
		return
	var h = g.player
	var k: int = g.aim_skill
	var sk: Dictionary = Data.HEROES[h.kind].skills[k]
	var sol: Dictionary = g._compute_aim(k, g.aim_vec)
	var dir: Vector2 = sol.dir
	var tp: Vector2 = sol.tp
	var cancel_hover: bool = g._cancel_hovered()
	var col: Color = Data.DANGER if cancel_hover else Color(0.28, 0.78, 1.0).lerp(sk.color, 0.35)
	var hi: Color = Color(1.0, 0.58, 0.52) if cancel_hover else col.lightened(0.45)
	var stype: String = sk.type
	# MLBB-style outer max-range circle centered on the hero
	var max_r: float = float(sk.get("range", 0.0))
	if stype == "slash":
		max_r += float(h.radius)
	elif stype == "self_aoe" or stype == "heal":
		max_r = float(sk.get("radius", 60.0))
	if max_r > 8.0 and stype != "self_aoe" and stype != "heal":
		_ellipse(ci, h.pos, max_r, max_r, Color(col.r, col.g, col.b, 0.075), 36)
		_draw_ring_px(ci, h.pos, max_r, 1.4, Color(hi.r, hi.g, hi.b, 0.52), 36)
		_dashed_circle(ci, h.pos, max_r - 2.5, Color(col.r, col.g, col.b, 0.28), 1.0, 28, 0.5, g.time * 0.12)
	# Target lock reticle while auto-aim has a lock
	if not cancel_hover and g.assist_target != null and not g.aim_manual and not g.aim_manual_mouse and (stype == "line" or stype == "dash" or stype == "slash" or stype == "aoe"):
		var tgt = g.assist_target
		if tgt != null and tgt.alive:
			var tc0: Vector2 = tgt.pos + g._aim_offset(tgt)
			var pulse: float = 0.5 + 0.5 * sin(g.time * 9.0)
			var rr: float = float(tgt.radius) + 10.0 + pulse * 1.8
			var rot: float = g.time * 1.8
			for i in range(4):
				var a0: float = rot + float(i) * PI * 0.5 - 0.38
				ci.draw_arc(tc0, rr, a0, a0 + 0.76, 7, Color(1.0, 0.88, 0.38, 0.95), 2.0)
	if stype == "line" or stype == "dash":
		var length: float = float(sk.range)
		var half_w: float = float(sk.width) * 0.5
		var endp: Vector2 = h.pos + dir * length
		var perp := Vector2(-dir.y, dir.x)
		# Outer soft beam + brighter inner core beam (MLBB linear indicator)
		var poly := PackedVector2Array([h.pos + perp * half_w, endp + perp * half_w, endp - perp * half_w, h.pos - perp * half_w])
		ci.draw_colored_polygon(poly, Color(col.r, col.g, col.b, 0.18))
		var core_w: float = half_w * 0.45
		var poly_c := PackedVector2Array([h.pos + perp * core_w, endp + perp * core_w, endp - perp * core_w, h.pos - perp * core_w])
		ci.draw_colored_polygon(poly_c, Color(hi.r, hi.g, hi.b, 0.14))
		# Crisp glowing side rails
		ci.draw_line(poly[0], poly[1], Color(hi.r, hi.g, hi.b, 0.85), 1.5)
		ci.draw_line(poly[3], poly[2], Color(hi.r, hi.g, hi.b, 0.85), 1.5)
		# Smoothly scrolling forward chevrons
		for i in range(4):
			var d: float = fmod(g.time * 135.0 + float(i) * length * 0.25, maxf(1.0, length - 8.0))
			var cpos: Vector2 = h.pos + dir * d
			var fade: float = sin(clampf(d / maxf(1.0, length), 0.0, 1.0) * PI)
			var cc := Color(hi.r, hi.g, hi.b, 0.85 * fade)
			ci.draw_line(cpos + perp * (half_w * 0.65), cpos + dir * 6.0, cc, 1.6)
			ci.draw_line(cpos - perp * (half_w * 0.65), cpos + dir * 6.0, cc, 1.6)
		# Glowing arrowhead at the tip
		var tip_poly := PackedVector2Array([endp + dir * 9.0, endp + perp * (half_w + 3.0), endp + dir * 2.0, endp - perp * (half_w + 3.0)])
		ci.draw_colored_polygon(tip_poly, Color(hi.r, hi.g, hi.b, 0.92))
		# For dash skills, show exact walkable landing ring (including wall-leap spot)
		if stype == "dash":
			var land: Vector2 = h.pos
			var dist_p: float = 0.0
			while dist_p + 4.0 <= length:
				var probe: Vector2 = h.pos + dir * (dist_p + 4.0)
				if probe.x < Data.WALK_X_MIN + float(h.radius) or probe.x > Data.WALK_X_MAX - float(h.radius) or probe.y < Data.WALK_Y_MIN + float(h.radius) or probe.y > Data.WALK_Y_MAX - float(h.radius):
					break
				dist_p += 4.0
				if g._is_walkable(probe, float(h.radius)):
					land = probe
			_ellipse(ci, land, float(h.radius) * 0.9, float(h.radius) * 0.9, Color(hi.r, hi.g, hi.b, 0.22), 18)
			_draw_ring_px(ci, land, float(h.radius), 1.6, Color(hi.r, hi.g, hi.b, 0.92), 18)
	elif stype == "slash":
		var a0: float = dir.angle() - deg_to_rad(float(sk.arc) * 0.5)
		var a1: float = dir.angle() + deg_to_rad(float(sk.arc) * 0.5)
		var rad: float = float(sk.range) + float(h.radius)
		var pts := PackedVector2Array([h.pos])
		for i in range(15):
			var a: float = lerpf(a0, a1, float(i) / 14.0)
			pts.append(h.pos + Vector2(cos(a), sin(a)) * rad)
		ci.draw_colored_polygon(pts, Color(col.r, col.g, col.b, 0.20))
		var pulse_r: float = rad * (0.4 + 0.6 * fmod(g.time * 1.4, 1.0))
		ci.draw_polyline(_arc_points(h.pos, pulse_r, a0, a1, 12), Color(hi.r, hi.g, hi.b, 0.45), 1.4)
		ci.draw_polyline(_arc_points(h.pos, rad, a0, a1, 14), Color(hi.r, hi.g, hi.b, 0.95), 2.2)
		ci.draw_line(h.pos, h.pos + Vector2(cos(a0), sin(a0)) * rad, Color(hi.r, hi.g, hi.b, 0.78), 1.4)
		ci.draw_line(h.pos, h.pos + Vector2(cos(a1), sin(a1)) * rad, Color(hi.r, hi.g, hi.b, 0.78), 1.4)
	elif stype == "aoe":
		var rad2: float = float(sk.radius)
		_ellipse(ci, tp, rad2, rad2, Color(col.r, col.g, col.b, 0.22), 26)
		_draw_ring_px(ci, tp, rad2, 2.0, Color(hi.r, hi.g, hi.b, 0.95), 26)
		_dashed_circle(ci, tp, rad2 * 0.65, Color(hi.r, hi.g, hi.b, 0.45), 1.2, 12, 0.5, g.time * 0.6)
		ci.draw_line(tp - Vector2(5, 0), tp + Vector2(5, 0), Color(hi.r, hi.g, hi.b, 0.95), 1.5)
		ci.draw_line(tp - Vector2(0, 5), tp + Vector2(0, 5), Color(hi.r, hi.g, hi.b, 0.95), 1.5)
	elif stype == "self_aoe" or stype == "heal":
		var rad3: float = float(sk.radius)
		_ellipse(ci, h.pos, rad3, rad3, Color(col.r, col.g, col.b, 0.18), 28)
		_draw_ring_px(ci, h.pos, rad3, 2.0, Color(hi.r, hi.g, hi.b, 0.95), 28)
		_dashed_circle(ci, h.pos, rad3 - 4.0, Color(hi.r, hi.g, hi.b, 0.55), 1.2, 16, 0.5, g.time * 0.5)


static func _arc_points(c: Vector2, r: float, a0: float, a1: float, n: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(n + 1):
		var a: float = lerpf(a0, a1, float(i) / float(n))
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts


# ===========================================================================
# clouds + debug
# ===========================================================================
static func _draw_clouds(_ci: CanvasItem, _g) -> void:
	# The v2 square map is a top-down arena without a sky strip, so the old
	# 480 px cloud overlay row is intentionally not drawn over the world.
	return


static func _draw_debug(ci: CanvasItem, g) -> void:
	# lane centre lines (yellow) for all three lanes
	for lane in range(g.lane_centers.size()):
		var lp := PackedVector2Array(g.lane_centers[lane])
		ci.draw_polyline(lp, Color(1.0, 1.0, 0.2, 0.85), 1.5)
		for i in range(lp.size()):
			ci.draw_rect(Rect2(lp[i].x - 2.0, lp[i].y - 2.0, 4.0, 4.0), Color(1.0, 0.4, 0.9, 0.9), true)
	# blue routes (cyan) and red routes (orange) for top / mid / bottom
	for lane in range(g.routes_blue.size()):
		var rtb: Array = g.routes_blue[lane]
		var rb := PackedVector2Array(rtb)
		ci.draw_polyline(rb, Color(0.3, 1.0, 1.0, 0.7), 1.0)
		for pt in rtb:
			ci.draw_circle(pt, 2.0, Color(0.5, 1.0, 1.0, 0.9))
	for lane in range(g.routes_red.size()):
		var rtr: Array = g.routes_red[lane]
		var rr := PackedVector2Array(rtr)
		ci.draw_polyline(rr, Color(1.0, 0.5, 0.3, 0.7), 1.0)
		for pt in rtr:
			ci.draw_circle(pt, 2.0, Color(1.0, 0.6, 0.4, 0.9))
	# structure ranges and aggro lines
	for s in g.structures:
		if not s.alive:
			continue
		var col: Color = Data.TEAM_COLOR[s.team]
		col.a = 0.55
		ci.draw_arc(s.pos, float(s.range), 0.0, TAU, 40, col, 1.0)
		_draw_ring_px(ci, s.pos, float(s.radius), 1.5, Color(1, 1, 1, 0.8), 16)
		if s.target != null and s.target.alive:
			ci.draw_line(s.pos, s.target.pos, Color(1.0, 0.3, 0.3, 0.7), 1.0)
		if s.aggro_target != null and s.aggro_target.alive and s.aggro_t > 0.0:
			ci.draw_line(s.pos, s.aggro_target.pos, Color(1.0, 0.9, 0.2, 0.85), 1.5)
	# heroes: collision, reach, AI state
	for h in g.heroes:
		if not h.alive:
			continue
		_draw_ring_px(ci, h.pos, float(h.radius), 1.0, Color(1, 1, 1, 0.65), 12)
		var basic_r: float = Data.hero_reach(h.kind)
		var enh_r: float = Data.hero_reach(h.kind, true)
		ci.draw_arc(h.pos, basic_r, 0.0, TAU, 36, Color(1, 1, 1, 0.32), 1.0)
		if enh_r > basic_r + 0.5:
			_dashed_circle(ci, h.pos, enh_r, Color(1.0, 0.86, 0.46, 0.26), 1.0, 36, 0.5)
		var s2: String = "%s %s %d%%" % ["P" if h.is_player else "B", str(h.ai_state).to_upper(), int(round(100.0 * float(h.hp) / float(h.max_hp)))]
		Art.text(ci, s2, h.pos + Vector2(0.0, -46.0), Color(0.85, 1.0, 0.85, 0.95), 1, 1, true)
		if h.target != null and h.target.alive:
			ci.draw_line(h.pos, h.target.pos, Color(0.4, 1.0, 0.5, 0.6), 1.0)
	# minions collision + target
	for m in g.minions:
		if not m.alive:
			continue
		_draw_ring_px(ci, m.pos, float(m.radius), 1.0, Color(1, 1, 1, 0.35), 8)
		if m.target != null and m.target.alive:
			ci.draw_line(m.pos, m.target.pos, Color(0.6, 0.85, 1.0, 0.35), 1.0)
	# fountains and zone radii
	for f in Data.FOUNTAINS:
		ci.draw_arc(f, Data.FOUNTAIN_RADIUS, 0.0, TAU, 44, Color(0.6, 1.0, 0.8, 0.6), 1.0)
	# camera view rect
	var vp: Vector2 = g._vp()
	ci.draw_rect(Rect2(g.cam_pos - vp * 0.5, vp), Color(1, 1, 1, 0.6), false, 1.0)


static func _draw_water_shimmer(ci: CanvasItem, g) -> void:
	var t: float = float(g.time)
	# Subtle drifting highlights along the diagonal river
	for i in range(14):
		var s: float = fmod(120.0 + float(i) * 90.0 + t * 18.0, 1240.0) + 84.0
		var k: float = sin(float(i) * 2.1) * 14.0
		var p: Vector2 = Data.river_point(s, Data.river_k(s) + k)
		var col := Color(0.75, 0.94, 1.0, 0.22 + 0.14 * sin(t * 2.6 + float(i)))
		ci.draw_line(p + Vector2(-7.0, -7.0), p + Vector2(7.0, 7.0), col, 1.4)
	# Gentle emerald pulse in the central boss arena
	for bp in Data.BOSS_PITS:
		var pulse: float = 0.5 + 0.5 * sin(t * 2.4)
		_draw_ring_px(ci, bp, 42.0 + pulse * 5.0, 1.4, Color(0.32, 0.95, 0.65, 0.22 + 0.16 * pulse), 26)


static func _draw_tower_rubble(ci: CanvasItem, s: Dictionary) -> void:
	var p: Vector2 = s.pos
	_ellipse(ci, p + Vector2(0.0, 2.0), 22.0, 11.0, Color(0.14, 0.16, 0.15, 0.72), 14)
	_ellipse(ci, p, 17.0, 8.5, Color(0.28, 0.30, 0.32, 0.92), 12)
	# Scattered broken stone blocks
	for off in [Vector2(-10, -2), Vector2(7, -4), Vector2(-3, 4), Vector2(11, 3), Vector2(-12, 4)]:
		ci.draw_rect(Rect2(round(p.x + off.x) - 3.0, round(p.y + off.y) - 2.0, 6.0, 4.0), Color(0.42, 0.45, 0.48, 0.95), true)
		ci.draw_rect(Rect2(round(p.x + off.x) - 3.0, round(p.y + off.y) - 2.0, 6.0, 1.5), Color(0.62, 0.66, 0.70, 0.85), true)


static func _draw_camp(ci: CanvasItem, c: Dictionary, g) -> void:
	var td: Dictionary = Data.JUNGLE_TYPES[c.kind]
	var t: float = float(c.anim_t)
	var bob: float = sin(t * 3.4) * (2.5 if bool(c.is_boss) else 1.8)
	var p: Vector2 = c.pos
	var r: float = float(c.radius)
	var col: Color = td.color
	var acc: Color = td.accent
	if float(c.hit_flash_t) > 0.0:
		col = Color(1.0, 1.0, 1.0)
		acc = Color(1.0, 1.0, 1.0)
	_shadow(ci, p + Vector2(0.0, 2.0), r * 1.15, r * 0.48, 0.40)
	var body_c := p + Vector2(0.0, -r * 0.85 + bob)
	if bool(c.is_boss):
		# Ancient Warden: armored emerald-gold colossus with floating rune crown
		_dashed_circle(ci, p, r + 6.0, Color(acc.r, acc.g, acc.b, 0.45), 1.5, 10, 0.5, t * 0.35)
		_ellipse(ci, body_c, r * 0.95, r * 0.92, col.darkened(0.48), 16)
		_ellipse(ci, body_c + Vector2(0.0, -1.5), r * 0.80, r * 0.76, col, 14)
		# Shoulder pauldrons
		_ellipse(ci, body_c + Vector2(-r * 0.78, -2.0), 7.5, 6.0, col.darkened(0.22), 10)
		_ellipse(ci, body_c + Vector2(r * 0.78, -2.0), 7.5, 6.0, col.darkened(0.22), 10)
		# Glowing rune chest core + eyes
		var dia := PackedVector2Array([body_c + Vector2(0, -6), body_c + Vector2(5, 0), body_c + Vector2(0, 6), body_c + Vector2(-5, 0)])
		ci.draw_colored_polygon(dia, acc)
		ci.draw_rect(Rect2(round(body_c.x - 6.0), round(body_c.y - 11.0), 4.0, 3.0), acc, true)
		ci.draw_rect(Rect2(round(body_c.x + 2.0), round(body_c.y - 11.0), 4.0, 3.0), acc, true)
		# Floating golden crown crystal
		var cr_y: float = body_c.y - r - 6.0 + sin(t * 5.0) * 2.0
		var crown := PackedVector2Array([Vector2(body_c.x, cr_y - 5.0), Vector2(body_c.x + 5.0, cr_y), Vector2(body_c.x, cr_y + 4.0), Vector2(body_c.x - 5.0, cr_y)])
		ci.draw_colored_polygon(crown, acc)
	else:
		# Azure Golem / Ember Drake guardian
		_ellipse(ci, body_c, r * 0.92, r * 0.86, col.darkened(0.45), 14)
		_ellipse(ci, body_c + Vector2(0.0, -1.0), r * 0.76, r * 0.70, col, 12)
		# Horns / crystal shards
		ci.draw_colored_polygon(PackedVector2Array([body_c + Vector2(-8, -6), body_c + Vector2(-12, -13), body_c + Vector2(-3, -9)]), acc)
		ci.draw_colored_polygon(PackedVector2Array([body_c + Vector2(8, -6), body_c + Vector2(12, -13), body_c + Vector2(3, -9)]), acc)
		# Glowing eyes
		ci.draw_rect(Rect2(round(body_c.x - 5.0), round(body_c.y - 3.0), 3.0, 3.0), acc, true)
		ci.draw_rect(Rect2(round(body_c.x + 2.0), round(body_c.y - 3.0), 3.0, 3.0), acc, true)


static func _draw_recall_floor(ci: CanvasItem, p: Vector2, rp: float, t: float) -> void:
	var surge: float = clampf((rp - 0.72) / 0.28, 0.0, 1.0)
	var cyan := Color(0.28, 0.88, 1.0)
	var gold := Data.GOLD
	# Soft glowing arcane floor disc
	_ellipse(ci, p, 24.0 + surge * 5.0, 12.0 + surge * 2.5, Color(cyan.r, cyan.g, cyan.b, 0.20 + 0.18 * surge), 24)
	_ellipse(ci, p, 16.0, 8.0, Color(gold.r, gold.g, gold.b, 0.16 + 0.22 * surge), 20)
	# Counter-rotating 6-point magic star (two triangles in isometric perspective)
	for tri_i in range(2):
		var rot: float = t * (2.2 if tri_i == 0 else -1.8) + float(tri_i) * PI / 3.0
		var tpts := PackedVector2Array()
		for v in range(4):
			var a: float = rot + float(v % 3) * TAU / 3.0
			tpts.append(p + Vector2(cos(a) * 20.0, sin(a) * 10.0))
		var sc: Color = gold if tri_i == 1 else cyan.lightened(0.25)
		ci.draw_polyline(tpts, Color(sc.r, sc.g, sc.b, 0.78 + 0.2 * surge), 1.4)
	# Outer spinning rune ring + 6 orbiting diamond sigils
	var ring_pts := PackedVector2Array()
	for i in range(25):
		var a: float = TAU * float(i) / 24.0
		ring_pts.append(p + Vector2(cos(a) * 24.0, sin(a) * 12.0))
	ci.draw_polyline(ring_pts, Color(cyan.r, cyan.g, cyan.b, 0.85), 1.6)
	for i in range(6):
		var a2: float = t * 2.8 + float(i) * TAU / 6.0
		var sp: Vector2 = p + Vector2(cos(a2) * 24.0, sin(a2) * 12.0)
		var d_col: Color = gold if i % 2 == 0 else Color(0.85, 0.98, 1.0)
		ci.draw_colored_polygon(PackedVector2Array([sp + Vector2(0, -2.6), sp + Vector2(2.6, 0), sp + Vector2(0, 2.6), sp + Vector2(-2.6, 0)]), d_col)
	# Golden progress sweep arc
	var segs: int = maxi(2, int(24.0 * rp))
	var arc_pts := PackedVector2Array()
	for i in range(segs + 1):
		var a3: float = -PI * 0.5 + TAU * rp * float(i) / float(segs)
		arc_pts.append(p + Vector2(cos(a3) * 26.5, sin(a3) * 13.2))
	ci.draw_polyline(arc_pts, Color(gold.r, gold.g, gold.b, 0.95), 2.2)


static func _draw_recall_overlay(ci: CanvasItem, p: Vector2, rp: float, t: float) -> void:
	var surge: float = clampf((rp - 0.72) / 0.28, 0.0, 1.0)
	var cyan := Color(0.32, 0.92, 1.0)
	var gold := Data.GOLD
	# Rising translucent warp pillar enveloping the hero
	var beam_h: float = 54.0 + rp * 48.0 + surge * 36.0
	var beam_w: float = 16.0 - surge * 5.0
	ci.draw_rect(Rect2(p.x - beam_w, p.y - beam_h, beam_w * 2.0, beam_h), Color(cyan.r, cyan.g, cyan.b, 0.12 + 0.18 * rp), true)
	ci.draw_rect(Rect2(p.x - beam_w * 0.42, p.y - beam_h, beam_w * 0.84, beam_h), Color(1.0, 0.96, 0.78, 0.10 + 0.28 * surge), true)
	# Vertical shimmering light streaks
	for i in range(4):
		var sx: float = p.x + sin(t * 3.5 + float(i) * 1.57) * 15.0
		var sy0: float = p.y - fmod(t * 58.0 + float(i) * 22.0, beam_h)
		var sc: Color = gold if i % 2 == 0 else Color(0.75, 0.98, 1.0)
		ci.draw_line(Vector2(sx, sy0), Vector2(sx, sy0 - 11.0), Color(sc.r, sc.g, sc.b, 0.78), 1.4)
	# 10 spiraling upward starlight motes
	for i in range(10):
		var phase: float = fmod(t * 1.15 + float(i) * 0.1, 1.0)
		var ang: float = t * 5.0 + float(i) * 0.628
		var rad: float = lerpf(21.0, 6.0, phase)
		var mp := Vector2(p.x + cos(ang) * rad, p.y - phase * (58.0 + rp * 26.0) + sin(ang) * 4.5)
		var sz: float = 2.6 if i % 3 == 0 else 1.8
		var mc: Color = gold if i % 2 == 0 else Color(0.72, 0.98, 1.0)
		ci.draw_rect(Rect2(round(mp.x - sz * 0.5), round(mp.y - sz * 0.5), sz, sz), Color(mc.r, mc.g, mc.b, (1.0 - phase) * 0.95), true)
