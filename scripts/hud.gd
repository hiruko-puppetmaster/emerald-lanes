extends Control
## Screen-space HUD and menu / pause / result overlays, drawn with the
## custom pixel font, simple shapes and the original pixel-art icon sheets
## (ui_skills / ui_sword / ui_misc). Touch hit-testing lives in game.gd and
## shares Data.hud_layout().

const Data = preload("res://scripts/data.gd")
const Art = preload("res://scripts/art.gd")

var game = null


func _draw() -> void:
	if game == null:
		return
	var vp: Vector2 = game._vp()
	var l: Dictionary = Data.hud_layout(vp)
	match game.state:
		game.State.MENU:
			_draw_menu(vp, l)
		game.State.PLAYING:
			_draw_play_hud(vp, l, true)
		game.State.PAUSED:
			_draw_play_hud(vp, l, false)
			_draw_pause(vp, l)
		game.State.ENDED:
			_draw_end(vp, l)
	if game.debug_overlay:
		_draw_debug_panel(vp)


# ===========================================================================
# small drawing helpers
# ===========================================================================
func _ring(c: Vector2, r: float, w: float, col: Color, segs: int = 28) -> void:
	draw_arc(c, r, 0.0, TAU, segs, col, w, false)


func _ellipse_fill(c: Vector2, rx: float, ry: float, col: Color, n: int = 24) -> void:
	var pts := PackedVector2Array()
	for i in range(n):
		var a: float = TAU * float(i) / float(n)
		pts.append(Vector2(c.x + cos(a) * rx, c.y + sin(a) * ry))
	draw_colored_polygon(pts, col)


func ColOr(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, clampf(a, 0.0, 1.0))


func _alpha(c: Color, k: float) -> Color:
	return Color(c.r, c.g, c.b, clampf(c.a * k, 0.0, 1.0))


func _fmt_time(t: float) -> String:
	var s: int = maxi(0, int(t))
	return "%d:%02d" % [s / 60, s % 60]


func _cut_rect(r: Rect2, cut: float) -> PackedVector2Array:
	var x0: float = r.position.x
	var y0: float = r.position.y
	var x1: float = r.position.x + r.size.x
	var y1: float = r.position.y + r.size.y
	return PackedVector2Array([
		Vector2(x0 + cut, y0), Vector2(x1 - cut, y0), Vector2(x1, y0 + cut), Vector2(x1, y1 - cut),
		Vector2(x1 - cut, y1), Vector2(x0 + cut, y1), Vector2(x0, y1 - cut), Vector2(x0, y0 + cut),
	])


## Beveled dark panel with a 1px steel outline and gold corner brackets.
func _panel(r: Rect2, accent: Color = Data.GOLD, cut: float = 3.0, accent_a: float = 0.85, bg: Color = Color(0.055, 0.09, 0.16, 0.9)) -> void:
	var rr := Rect2(round(r.position.x), round(r.position.y), round(r.size.x), round(r.size.y))
	var x0: float = rr.position.x
	var y0: float = rr.position.y
	var x1: float = x0 + rr.size.x
	var y1: float = y0 + rr.size.y
	# soft drop shadow
	draw_colored_polygon(_cut_rect(Rect2(x0 + 1.0, y0 + 2.0, rr.size.x, rr.size.y), cut + 1.0), Color(0.0, 0.0, 0.0, 0.26))
	# outer dark rim + body
	draw_colored_polygon(_cut_rect(rr.grow(1.5), cut + 1.5), Data.UI_BORDER_DARK)
	draw_colored_polygon(_cut_rect(rr, cut), bg)
	# top gloss + bottom shade
	draw_line(Vector2(x0 + cut + 2.0, y0 + 1.0), Vector2(x1 - cut - 2.0, y0 + 1.0), Color(1.0, 1.0, 1.0, 0.10), 1.0)
	draw_line(Vector2(x0 + cut + 2.0, y0 + 2.0), Vector2(x1 - cut - 2.0, y0 + 2.0), Color(1.0, 1.0, 1.0, 0.04), 1.0)
	draw_line(Vector2(x0 + cut + 2.0, y1 - 1.0), Vector2(x1 - cut - 2.0, y1 - 1.0), Color(0.0, 0.0, 0.0, 0.30), 1.0)
	# outline
	var poly := _cut_rect(rr, cut)
	poly.append(poly[0])
	draw_polyline(poly, Data.UI_BORDER, 1.0)
	# accent brackets: top-left and bottom-right
	var ac := ColOr(accent, accent_a)
	draw_polyline(PackedVector2Array([
		Vector2(x0, y0 + cut + 6.0), Vector2(x0, y0 + cut), Vector2(x0 + cut, y0), Vector2(x0 + cut + 7.0, y0),
	]), ac, 1.5)
	draw_polyline(PackedVector2Array([
		Vector2(x1, y1 - cut - 6.0), Vector2(x1, y1 - cut), Vector2(x1 - cut, y1), Vector2(x1 - cut - 7.0, y1),
	]), ac, 1.5)
	# faint opposite-corner ticks
	var tick := ColOr(Data.UI_BORDER, 0.55)
	draw_line(Vector2(x1 - cut - 5.0, y0), Vector2(x1 - cut, y0), tick, 1.0)
	draw_line(Vector2(x0 + cut, y1), Vector2(x0 + cut + 5.0, y1), tick, 1.0)


## Small cut-corner label pill. `c` is the centre.
func _pill(c: Vector2, w: float, h: float, bg: Color, border: Color) -> void:
	var r := Rect2(round(c.x - w * 0.5), round(c.y - h * 0.5), round(w), round(h))
	draw_colored_polygon(_cut_rect(r.grow(1.0), 3.5), Color(0.015, 0.03, 0.055, 0.9 * bg.a))
	draw_colored_polygon(_cut_rect(r, 2.5), bg)
	var poly := _cut_rect(r, 2.5)
	poly.append(poly[0])
	draw_polyline(poly, border, 1.0)


## Circular button base: shadow, optional halo, dark rim, metallic ring with
## top-left highlight / bottom-right shade, dark inner bevel and core fill.
func _button_base(c: Vector2, r: float, ring: Color, ring_hi: Color, core: Color, alpha_k: float = 1.0, glow: float = 0.0, glow_col: Color = Data.GOLD) -> void:
	if glow > 0.0:
		draw_circle(c, r + 4.0 + glow, Color(glow_col.r, glow_col.g, glow_col.b, 0.16 * alpha_k))
		_ring(c, r + 3.6 + glow, 1.6, Color(glow_col.r, glow_col.g, glow_col.b, 0.55 * alpha_k), 32)
	draw_circle(c + Vector2(0.0, 2.5), r + 4.5, Color(0.0, 0.0, 0.0, 0.36 * alpha_k))
	draw_circle(c, r + 3.5, Color(0.03, 0.045, 0.08, 0.96 * alpha_k))
	draw_circle(c, r + 2.0, _alpha(ring.darkened(0.55), alpha_k))
	draw_circle(c, r + 1.0, _alpha(ring, alpha_k))
	draw_arc(c, r + 0.2, deg_to_rad(-165.0), deg_to_rad(-35.0), 16, _alpha(ring_hi, 0.9 * alpha_k), 1.8)
	draw_arc(c, r + 0.2, deg_to_rad(20.0), deg_to_rad(150.0), 16, _alpha(ring.darkened(0.42), 0.85 * alpha_k), 1.8)
	draw_circle(c, r - 1.6, Color(0.025, 0.04, 0.07, alpha_k))
	draw_circle(c, r - 2.8, _alpha(core, alpha_k))
	draw_arc(c, r - 5.0, deg_to_rad(-150.0), deg_to_rad(-60.0), 12, Color(1.0, 1.0, 1.0, 0.10 * alpha_k), 2.0)


func _button(rect: Rect2, label: String, pulse: bool = false, hot: bool = true, scale: int = 2) -> void:
	var rr := Rect2(round(rect.position.x), round(rect.position.y), round(rect.size.x), round(rect.size.y))
	var bg := Color(0.11, 0.24, 0.2, 0.96) if hot else Data.UI_BG_LIGHT
	var border := Data.GOLD if (pulse or hot) else Data.UI_BORDER
	if pulse:
		var k: float = 0.5 + 0.5 * sin(game.time * 4.0 + game.menu_t * 3.0)
		bg = bg.lerp(Color(0.2, 0.43, 0.3, 0.98), k * 0.6)
	_panel(rr, border, 3.0, 0.95, bg)
	var th: float = float(Art.GLYPH_H * scale)
	Art.text(self, label, Vector2(rr.position.x + rr.size.x * 0.5, rr.position.y + round((rr.size.y - th) * 0.5) + 1.0), Data.GOLD if pulse else Data.UI_TEXT, scale, 1, true)


func _hero_portrait(pos: Vector2, kind: String, scale: float, frame: int = 0) -> void:
	var hd: Dictionary = Data.HEROES[kind]
	var tex: Texture2D = Art.tex("heroes")
	if tex == null:
		return
	var src := Rect2(float(frame) * 48.0, float(hd.row) * 48.0, 48.0, 48.0)
	draw_texture_rect_region(tex, Rect2(pos.x, pos.y, 24.0 * float(scale), 24.0 * float(scale)), src)


# --- original icon sheet helpers (see tools/ui_icons.py) -------------------
func _icon_skill(row: int, col: int, c: Vector2, size: float = 32.0, mod: Color = Color.WHITE) -> void:
	var tex: Texture2D = Art.tex("ui_skills")
	if tex == null:
		return
	var src := Rect2(float(col) * 32.0, float(row) * 32.0, 32.0, 32.0)
	draw_texture_rect_region(tex, Rect2(round(c.x - size * 0.5), round(c.y - size * 0.5), size, size), src, mod)


func _icon_sword(c: Vector2, size: float = 40.0, mod: Color = Color.WHITE) -> void:
	var tex: Texture2D = Art.tex("ui_sword")
	if tex == null:
		return
	draw_texture_rect(tex, Rect2(round(c.x - size * 0.5), round(c.y - size * 0.5), size, size), false, mod)


func _icon_misc(cell: int, c: Vector2, size: float = 24.0, mod: Color = Color.WHITE) -> void:
	var tex: Texture2D = Art.tex("ui_misc")
	if tex == null:
		return
	var src := Rect2(float(cell) * 24.0, 0.0, 24.0, 24.0)
	draw_texture_rect_region(tex, Rect2(round(c.x - size * 0.5), round(c.y - size * 0.5), size, size), src, mod)


## Cropped 16x16 coin from the misc sheet (native 1:1 pixels).
func _icon_coin(c: Vector2) -> void:
	var tex: Texture2D = Art.tex("ui_misc")
	if tex == null:
		return
	var src := Rect2(3.0 * 24.0 + 4.0, 4.0, 16.0, 16.0)
	draw_texture_rect_region(tex, Rect2(round(c.x - 8.0), round(c.y - 8.0), 16.0, 16.0), src)


## Crisp 2x pause glyph cropped from the misc sheet (the 12x12 bars).
func _icon_pause(c: Vector2) -> void:
	var tex: Texture2D = Art.tex("ui_misc")
	if tex == null:
		return
	var src := Rect2(4.0 * 24.0 + 6.0, 6.0, 12.0, 12.0)
	draw_texture_rect_region(tex, Rect2(round(c.x - 12.0), round(c.y - 12.0), 24.0, 24.0), src)


# ===========================================================================
# PLAYING HUD
# ===========================================================================
func _draw_play_hud(vp: Vector2, l: Dictionary, live: bool) -> void:
	var p = game.player
	if p == null:
		return
	_draw_minimap(l)
	_draw_score(l)
	_draw_info(l, p, live)
	_draw_quick_buy(l, p, live)
	if live:
		_draw_messages(vp)
		_draw_vignette(vp, p)
	_draw_joystick(l, p, live)
	_draw_recall_btn(l, p, live)
	_draw_heal_btn(l)
	_draw_skill_buttons(l, p, live)
	_draw_attack_button(l, p, live)
	_draw_helper_buttons(l, p, live)
	if live:
		_draw_aim_guide(vp, l, p, live)
		_draw_pref_banner(vp, l, p)
		_draw_tutorial(vp, l, p)
		_draw_cancel_feedback(l)
	_draw_cancel(vp, l, p, live)
	if live and not p.alive:
		_draw_respawn(vp, p)


func _draw_vignette(vp: Vector2, p) -> void:
	if not p.alive:
		return
	var frac: float = float(p.hp) / float(p.max_hp)
	if frac < 0.32:
		var k: float = (0.32 - frac) / 0.32
		var pulse: float = 0.5 + 0.5 * sin(game.time * 7.0)
		var a: float = (0.16 + 0.2 * pulse) * k
		var red := Color(0.85, 0.1, 0.12, a)
		var t: float = 7.0 + 5.0 * k
		draw_rect(Rect2(0, 0, vp.x, t), red, true)
		draw_rect(Rect2(0, vp.y - t, vp.x, t), red, true)
		draw_rect(Rect2(0, 0, t, vp.y), red, true)
		draw_rect(Rect2(vp.x - t, 0, t, vp.y), red, true)


# --- top-left: minimap + hero card -----------------------------------------
func _draw_minimap(l: Dictionary) -> void:
	var r: Rect2 = l.minimap
	_panel(r, Data.GOLD, 3.0, 0.8, Color(0.045, 0.07, 0.12, 0.92))
	var x0: float = r.position.x + 3.0
	var y0: float = r.position.y + 3.0
	var mw: float = r.size.x - 6.0
	var mh: float = r.size.y - 6.0
	var sc: float = mw / Data.WORLD.x
	# grass backdrop + darker forest edges
	draw_rect(Rect2(x0, y0, mw, mh), Color(0.075, 0.165, 0.115, 0.97), true)
	draw_rect(Rect2(x0, y0, mw, 4.0), Color(0.05, 0.12, 0.085, 0.9), true)
	draw_rect(Rect2(x0, y0 + mh - 4.0, mw, 4.0), Color(0.05, 0.12, 0.085, 0.9), true)
	# river: diagonal S-curve + central boss pool (clamped inside minimap)
	var rv_pts := PackedVector2Array()
	var s_min: float = 72.0
	var s_max: float = Data.WORLD.x - 72.0
	for i in range(29):
		var s: float = lerpf(s_min, s_max, float(i) / 28.0)
		var rp: Vector2 = Data.river_point(s, Data.river_k(s))
		rv_pts.append(Vector2(x0 + clampf(rp.x * sc, 2.0, mw - 2.0), y0 + clampf(rp.y * sc, 2.0, mh - 2.0)))
	draw_polyline(rv_pts, Color(0.11, 0.33, 0.6, 0.9), 5.5)
	draw_polyline(rv_pts, Color(0.25, 0.56, 0.9, 0.9), 2.8)
	for c in Data.RIVER_POOLS:
		var cp := Vector2(x0 + float(c.x) * sc, y0 + float(c.y) * sc)
		_ellipse_fill(cp, Data.RIVER_POOL_RX * sc + 1.0, Data.RIVER_POOL_RY * sc + 1.0, Color(0.11, 0.33, 0.6, 0.92))
		_ellipse_fill(cp, Data.RIVER_POOL_RX * sc, Data.RIVER_POOL_RY * sc, Color(0.24, 0.54, 0.89, 0.92))
	# base plazas + three sand lanes
	for c in Data.PLAZA_CENTERS:
		var pc := Vector2(x0 + float(c.x) * sc, y0 + float(c.y) * sc)
		_ellipse_fill(pc, Data.PLAZA_RX * sc, Data.PLAZA_RY * sc, Color(0.58, 0.52, 0.35, 0.62))
	for lane in range(Data.LANE_COUNT):
		var pts := PackedVector2Array()
		for pt in Data.lane_centerline(lane):
			pts.append(Vector2(x0 + float(pt.x) * sc, y0 + float(pt.y) * sc))
		draw_polyline(pts, Color(0.04, 0.07, 0.09, 0.8), 4.0)
		draw_polyline(pts, Color(0.76, 0.66, 0.43, 0.95), 2.2)
	# three stone bridges
	for b in Data.BRIDGES:
		var bs: float = float(b.s)
		var kc: float = Data.river_k(bs)
		var hk: float = float(b.half_k) * 0.74
		var ba: Vector2 = Data.river_point(bs, kc - hk)
		var bb: Vector2 = Data.river_point(bs, kc + hk)
		draw_line(Vector2(x0 + ba.x * sc, y0 + ba.y * sc), Vector2(x0 + bb.x * sc, y0 + bb.y * sc), Color(0.74, 0.78, 0.82, 0.95), 2.6)
	# fountains
	for f in Data.FOUNTAINS:
		var fp: Vector2 = Vector2(x0 + f.x * sc, y0 + f.y * sc)
		draw_rect(Rect2(round(fp.x) - 1.0, round(fp.y) - 1.0, 3.0, 3.0), Color(0.42, 0.84, 1.0, 0.85), true)
	# neutral camps & central boss
	for c in game.camps:
		if not c.alive:
			continue
		var td: Dictionary = Data.JUNGLE_TYPES[c.kind]
		var cp2 := Vector2(x0 + float(c.pos.x) * sc, y0 + float(c.pos.y) * sc)
		var cr_s: float = 3.2 if bool(c.is_boss) else 2.0
		var dia := PackedVector2Array([cp2 + Vector2(0, -cr_s), cp2 + Vector2(cr_s, 0), cp2 + Vector2(0, cr_s), cp2 + Vector2(-cr_s, 0)])
		draw_colored_polygon(dia, td.accent if bool(c.is_boss) else td.color)
	# structures
	for s in game.structures:
		if not s.alive:
			continue
		var sp: Vector2 = Vector2(x0 + s.pos.x * sc, y0 + s.pos.y * sc)
		var sz: float = 5.0 if s.cls == "core" else 4.0
		draw_rect(Rect2(round(sp.x - sz * 0.5) - 1.0, round(sp.y - sz * 0.5) - 1.0, sz + 2.0, sz + 2.0), Color(0.03, 0.05, 0.08, 0.95), true)
		var stc: Color = Color(0.55, 0.58, 0.66)
		if s.vulnerable:
			stc = Data.TEAM_COLOR[int(s.team)]
		draw_rect(Rect2(round(sp.x - sz * 0.5), round(sp.y - sz * 0.5), sz, sz), stc, true)
		if s.vulnerable and s.cls == "core":
			draw_rect(Rect2(round(sp.x - sz * 0.5) + 1.0, round(sp.y - sz * 0.5) + 1.0, sz - 2.0, sz - 2.0), stc.lightened(0.45), true)
	# minions
	for m in game.minions:
		if not m.alive:
			continue
		var mp: Vector2 = Vector2(x0 + m.pos.x * sc, y0 + m.pos.y * sc)
		var mc: Color = Data.TEAM_COLOR[int(m.team)].lightened(0.28)
		if m.kind == "super":
			draw_rect(Rect2(round(mp.x) - 2.0, round(mp.y) - 2.0, 4.0, 4.0), mc, true)
		else:
			draw_rect(Rect2(round(mp.x) - 1.0, round(mp.y) - 1.0, 2.0, 2.0), mc, true)
	# heroes
	for hh in game.heroes:
		if not hh.alive:
			continue
		if game.player != null and not game.is_hero_visible_to(hh, int(game.player.team)):
			continue
		var hp: Vector2 = Vector2(x0 + hh.pos.x * sc, y0 + hh.pos.y * sc)
		if hh.is_player:
			var pulse: float = 0.6 + 0.4 * sin(game.menu_t * 8.0)
			_ring(hp, 3.4 + pulse, 1.0, ColOr(Data.GOLD, 0.5 + 0.4 * pulse), 10)
			draw_rect(Rect2(round(hp.x) - 1.0, round(hp.y) - 1.0, 3.0, 3.0), Data.GOLD, true)
		else:
			draw_rect(Rect2(round(hp.x) - 2.0, round(hp.y) - 2.0, 4.0, 4.0), Color(0.03, 0.05, 0.08, 0.9), true)
			draw_rect(Rect2(round(hp.x) - 1.0, round(hp.y) - 1.0, 2.0, 2.0), Data.TEAM_COLOR[int(hh.team)].lightened(0.4), true)
	# camera view rect
	var vp: Vector2 = game._vp()
	var vx: float = x0 + (float(game.cam_pos.x) - vp.x * 0.5) * sc
	var vy: float = y0 + (float(game.cam_pos.y) - vp.y * 0.5) * sc
	var vr := Rect2(vx, vy, vp.x * sc, vp.y * sc)
	vr.position.x = clampf(vr.position.x, x0, x0 + mw)
	vr.size.x = minf(vr.size.x, x0 + mw - vr.position.x)
	vr.position.y = clampf(vr.position.y, y0, y0 + mh)
	vr.size.y = minf(vr.size.y, y0 + mh - vr.position.y)
	draw_rect(vr, Color(1.0, 1.0, 1.0, 0.38), false, 1.0)


func _draw_hp_bar(bar_r: Rect2, frac: float, shield_frac: float) -> void:
	draw_rect(bar_r.grow(1.0), Data.UI_BORDER_DARK, true)
	draw_rect(bar_r, Color(0.055, 0.078, 0.125, 0.97), true)
	var fill_col: Color = Data.HP_GREEN if frac > 0.3 else Data.HP_RED
	if frac > 0.0:
		var fw: float = maxf(1.0, round(bar_r.size.x * clampf(frac, 0.0, 1.0)))
		draw_rect(Rect2(bar_r.position.x, bar_r.position.y, fw, bar_r.size.y), fill_col, true)
		draw_rect(Rect2(bar_r.position.x, bar_r.position.y, fw, 1.0), fill_col.lightened(0.38), true)
		draw_rect(Rect2(bar_r.position.x, bar_r.position.y + 1.0, fw, 1.0), fill_col.lightened(0.18), true)
		draw_rect(Rect2(bar_r.position.x, bar_r.position.y + bar_r.size.y - 1.0, fw, 1.0), fill_col.darkened(0.32), true)
		if shield_frac > 0.0:
			var sx: float = bar_r.position.x + fw
			var sw: float = minf(bar_r.size.x - fw, round(bar_r.size.x * shield_frac))
			if sw >= 1.0:
				draw_rect(Rect2(sx, bar_r.position.y, sw, bar_r.size.y), Data.SHIELD, true)
				draw_rect(Rect2(sx, bar_r.position.y, sw, 1.0), Data.SHIELD.lightened(0.4), true)
	# segment notches for a game-HUD feel
	var seg: float = 10.0
	var xx: float = bar_r.position.x + seg
	while xx < bar_r.position.x + bar_r.size.x - 1.0:
		draw_rect(Rect2(round(xx), bar_r.position.y, 1.0, bar_r.size.y), Color(0.02, 0.035, 0.07, 0.36), true)
		xx += seg


func _draw_hero_card(l: Dictionary, p, live: bool) -> void:
	var r: Rect2 = l.hero_card
	var x: float = r.position.x
	var y: float = r.position.y
	_panel(r, Data.GOLD, 3.0, 0.85, Color(0.05, 0.08, 0.145, 0.92))
	var hd: Dictionary = Data.HEROES[p.kind]
	var hcol: Color = hd.color
	# portrait box
	var pb := Rect2(x + 4.0, y + 4.0, 31.0, 31.0)
	draw_rect(pb.grow(1.0), Data.UI_BORDER_DARK, true)
	draw_rect(pb, Color(0.04, 0.065, 0.11, 0.98), true)
	draw_rect(Rect2(pb.position.x, pb.position.y, pb.size.x, 13.0), ColOr(hcol, 0.16), true)
	draw_rect(Rect2(pb.position.x, pb.position.y + 18.0, pb.size.x, 13.0), ColOr(hcol.darkened(0.4), 0.22), true)
	_hero_portrait(Vector2(x + 8.0, y + 8.0), str(p.kind), 1, 0)
	draw_rect(pb, ColOr(hcol.lightened(0.2), 0.78), false, 1.0)
	draw_rect(Rect2(pb.position.x, pb.position.y, pb.size.x, 1.0), ColOr(hcol.lightened(0.55), 0.65), true)
	# text column
	var tx: float = x + 40.0
	var tr: float = x + 121.0
	var bw: float = tr - tx
	Art.text(self, str(hd.name), Vector2(tx, y + 4.0), Data.UI_TEXT, 1, 0, true)
	Art.text(self, "LV %d" % int(p.level), Vector2(tr, y + 4.0), Data.GOLD, 1, 2, true)
	# hp bar
	var frac: float = clampf(float(p.hp) / float(p.max_hp), 0.0, 1.0)
	var shield_frac: float = 0.0
	if float(p.shield) > 0.0:
		shield_frac = clampf(float(p.shield) / float(p.max_hp), 0.0, 1.0 - frac)
	_draw_hp_bar(Rect2(tx, y + 14.0, bw, 7.0), frac, shield_frac)
	# hp numbers + percent
	var hp_val: int = int(ceil(float(p.hp)))
	var hp_max: int = int(p.max_hp)
	var hp_s: String = "HP %d/%d" % [hp_val, hp_max]
	var pct_s: String = "%d%%" % int(round(100.0 * frac))
	if float(Art.text_width(hp_s, 1) + Art.text_width(pct_s, 1) + 4) > bw:
		hp_s = "HP%d/%d" % [hp_val, hp_max]
	if float(Art.text_width(hp_s, 1) + Art.text_width(pct_s, 1) + 3) > bw:
		hp_s = "%d/%d" % [hp_val, hp_max]
	Art.text(self, hp_s, Vector2(tx, y + 23.0), Data.UI_TEXT, 1, 0, true)
	var pct_col: Color = Data.HP_GREEN if frac > 0.3 else Data.HP_RED
	Art.text(self, pct_s, Vector2(tr, y + 23.0), pct_col, 1, 2, true)
	# thin xp bar
	var xp_need: float = Data.xp_needed(int(p.level)) if int(p.level) < Data.MAX_LEVEL else 1.0
	var xf: float = clampf(float(p.xp) / xp_need, 0.0, 1.0)
	var xr := Rect2(tx, y + 34.0, bw, 3.0)
	draw_rect(xr.grow(1.0), Data.UI_BORDER_DARK, true)
	draw_rect(xr, Color(0.055, 0.078, 0.125, 0.95), true)
	if xf > 0.0:
		var xw: float = maxf(1.0, round(bw * xf))
		draw_rect(Rect2(tx, y + 34.0, xw, 3.0), Data.XP_COLOR, true)
		draw_rect(Rect2(tx, y + 34.0, xw, 1.0), Data.XP_COLOR.lightened(0.4), true)


# --- skill level strip: POINTS pill + AUTO toggle under the hero card ------
func _draw_level_strip(l: Dictionary, p, live: bool) -> void:
	if p == null:
		return
	var dim_k: float = 1.0 if live else 0.6
	var pulse: float = 0.5 + 0.5 * sin(game.menu_t * 7.0)
	# banked skill points (tap a "+" badge or press 4/5/6 to spend them)
	var sr: Rect2 = l.sp
	var sc: Vector2 = sr.get_center()
	var pts: int = int(p.skill_points)
	var p_txt: String = "POINTS %d" % pts
	var p_border: Color = ColOr(Data.GOLD, (0.55 + 0.4 * pulse) * dim_k) if pts > 0 else ColOr(Data.UI_BORDER, 0.7 * dim_k)
	var p_bg: Color = Color(0.17, 0.13, 0.04, 0.94 * dim_k) if pts > 0 else Color(0.055, 0.09, 0.16, 0.9 * dim_k)
	if pts > 0:
		draw_rect(sr.grow(2.0 + pulse * 1.2), ColOr(Data.GOLD, (0.10 + 0.12 * pulse) * dim_k), false, 1.0)
	_pill(sc, sr.size.x, sr.size.y, p_bg, p_border)
	Art.text(self, p_txt, Vector2(round(sc.x), round(sc.y - 3.5)), ColOr(Data.GOLD if pts > 0 else Data.UI_DIM, dim_k), 1, 1, true)
	# AUTO toggle (default OFF so the "+" badges are shown; T or tap toggles)
	var ar: Rect2 = l.auto
	var ac: Vector2 = ar.get_center()
	var auto_on: bool = bool(game.auto_level) or bool(game.debug_autoplay)
	var a_txt: String = "AUTO ON" if auto_on else "AUTO OFF"
	var af: float = clampf(float(game.auto_flash) / 0.3, 0.0, 1.0)
	var a_border: Color = ColOr(Data.GOLD if auto_on else Data.UI_BORDER, (0.95 if auto_on else 0.75) * dim_k)
	if af > 0.0:
		a_border = a_border.lerp(Color(1.0, 0.97, 0.78, dim_k), af)
	var a_bg: Color = Color(0.10, 0.2, 0.13, 0.94 * dim_k) if auto_on else Color(0.055, 0.09, 0.16, 0.9 * dim_k)
	_pill(ac, ar.size.x, ar.size.y, a_bg, a_border)
	var dot_col: Color = ColOr(Data.HP_GREEN if auto_on else Data.UI_DIM, dim_k)
	var tw: float = float(Art.text_width(a_txt, 1))
	var x0: float = round(ac.x - (tw + 9.0) * 0.5)
	if auto_on:
		draw_circle(Vector2(x0 + 3.0, ac.y), 3.6, ColOr(Data.HP_GREEN, 0.25 * dim_k))
	draw_circle(Vector2(x0 + 3.0, ac.y), 2.0, dot_col)
	Art.text(self, a_txt, Vector2(x0 + 9.0, round(ac.y - 3.5)), ColOr(Data.UI_TEXT if auto_on else Data.UI_DIM, dim_k), 1, 0, true)


# --- top-centre: clock + team kills ----------------------------------------
func _draw_score(l: Dictionary) -> void:
	var r: Rect2 = l.score
	var x: float = r.position.x
	var y: float = r.position.y
	var w: float = r.size.x
	var h: float = r.size.y
	var cx: float = round(x + w * 0.5)
	# Sleek MLBB-style translucent angled top strip: [Blue Kills | MM:SS | Red Kills]
	var body := PackedVector2Array([
		Vector2(x, y),
		Vector2(x + w, y),
		Vector2(x + w - 5.0, y + h),
		Vector2(x + 5.0, y + h),
	])
	draw_colored_polygon(body, Color(0.05, 0.08, 0.13, 0.56))
	var blue_wing := PackedVector2Array([
		Vector2(x, y),
		Vector2(cx - 21.0, y),
		Vector2(cx - 17.0, y + h),
		Vector2(x + 5.0, y + h),
	])
	draw_colored_polygon(blue_wing, Color(0.10, 0.36, 0.48, 0.24))
	var red_wing := PackedVector2Array([
		Vector2(cx + 21.0, y),
		Vector2(x + w, y),
		Vector2(x + w - 5.0, y + h),
		Vector2(cx + 17.0, y + h),
	])
	draw_colored_polygon(red_wing, Color(0.55, 0.16, 0.16, 0.24))
	# Subtle thin edge borders & diagonal separators
	draw_line(Vector2(x + 5.0, y + h), Vector2(x + w - 5.0, y + h), Color(0.85, 0.92, 1.0, 0.22), 1.0)
	draw_line(Vector2(cx - 21.0, y + 1.0), Vector2(cx - 17.0, y + h - 1.0), Color(0.85, 0.92, 1.0, 0.20), 1.0)
	draw_line(Vector2(cx + 21.0, y + 1.0), Vector2(cx + 17.0, y + h - 1.0), Color(0.85, 0.92, 1.0, 0.20), 1.0)
	# Kill counts & match timer
	var ty: float = round(y + h * 0.5 - 3.5)
	Art.text(self, str(int(game.team_kills[0])), Vector2(round(x + 15.0), ty), Color(0.32, 0.90, 1.0, 0.98), 1, 1, true)
	Art.text(self, _fmt_time(game.time), Vector2(cx, ty), Color(0.94, 0.96, 0.98, 0.95), 1, 1, true)
	Art.text(self, str(int(game.team_kills[1])), Vector2(round(x + w - 15.0), ty), Color(1.0, 0.48, 0.42, 0.98), 1, 1, true)
	# Compact allied teammate portraits with thin HP bars directly to the left (MLBB-style)
	var allies: Array = []
	for hh in game.heroes:
		if int(hh.team) == 0 and not hh.is_player:
			allies.append(hh)
	var ps: float = 15.0
	var gap: float = 3.0
	var tex := Art.tex("heroes")
	for i in range(allies.size()):
		var ah = allies[i]
		var px: float = round(x - float(allies.size() - i) * (ps + gap) - 2.0)
		var py: float = y
		var box := Rect2(px, py, ps, ps)
		draw_rect(box, Color(0.06, 0.09, 0.14, 0.72), true)
		var hd: Dictionary = Data.HEROES[ah.kind]
		# Crop upper head/shoulders of the 48x48 hero sprite into the tiny square frame
		var src := Rect2(8.0, float(hd.row) * 48.0 + 2.0, 32.0, 32.0)
		var mod := Color(1.0, 1.0, 1.0, 0.96) if ah.alive else Color(0.42, 0.45, 0.52, 0.85)
		draw_texture_rect_region(tex, Rect2(px + 1.0, py + 1.0, ps - 2.0, ps - 2.0), src, mod)
		draw_rect(box, Color(0.32, 0.82, 0.96, 0.55) if ah.alive else Color(0.45, 0.48, 0.55, 0.45), false, 1.0)
		# Thin green HP bar right below the portrait
		var bar_r := Rect2(px, py + ps + 1.0, ps, 2.0)
		draw_rect(bar_r, Color(0.05, 0.07, 0.1, 0.85), true)
		if ah.alive:
			var frac: float = clampf(float(ah.hp) / maxf(1.0, float(ah.max_hp)), 0.0, 1.0)
			draw_rect(Rect2(bar_r.position.x, bar_r.position.y, bar_r.size.x * frac, bar_r.size.y), Color(0.28, 0.88, 0.36, 0.95), true)
		else:
			var rt: String = str(int(ceil(float(ah.respawn_t))))
			Art.text(self, rt, Vector2(round(px + ps * 0.5), round(py + 4.0)), Color(1.0, 0.85, 0.4, 0.95), 1, 1, true)


# --- top-right: gold + KDA panel fused with the pause button ---------------
func _draw_info(l: Dictionary, p, _live: bool) -> void:
	var ir: Rect2 = l.info
	var pr: Rect2 = l.pause
	var x0: float = ir.position.x
	var y0: float = ir.position.y
	var x1: float = pr.position.x + pr.size.x
	var h: float = ir.size.y
	var r := Rect2(x0, y0, x1 - x0, h)
	_panel(r, Data.GOLD, 3.0, 0.8, Color(0.05, 0.08, 0.145, 0.92))
	# pause sub-button inset
	var pr_in := Rect2(pr.position.x, y0 + 2.0, pr.size.x - 1.0, h - 4.0)
	draw_colored_polygon(_cut_rect(pr_in, 2.0), Color(0.16, 0.225, 0.35, 0.72))
	var pcut := _cut_rect(pr_in, 2.0)
	pcut.append(pcut[0])
	draw_polyline(pcut, ColOr(Data.UI_BORDER, 0.55), 1.0)
	draw_line(Vector2(pr.position.x - 0.5, y0 + 4.0), Vector2(pr.position.x - 0.5, y0 + h - 4.0), Color(0.02, 0.035, 0.065, 0.85), 1.0)
	_icon_pause(Vector2(pr.position.x + pr_in.size.x * 0.5 + 0.5, y0 + h * 0.5 + 0.5))
	# info rows
	var ix0: float = x0 + 4.0
	var ix1: float = x0 + ir.size.x - 6.0
	_icon_coin(Vector2(ix0 + 8.0, y0 + 10.0))
	Art.text(self, str(int(p.gold)), Vector2(ix1, y0 + 6.0), Data.GOLD, 1, 2, true)
	draw_line(Vector2(ix0 + 1.0, y0 + 16.5), Vector2(ix1, y0 + 16.5), Color(1.0, 1.0, 1.0, 0.10), 1.0)
	Art.text(self, "KDA %d/%d/%d" % [int(p.kills), int(p.deaths), int(p.assists)], Vector2(ix0, y0 + 19.0), Data.UI_TEXT, 1, 0, true)

func _draw_quick_buy(l: Dictionary, p, live: bool) -> void:
	if p == null:
		return
	var qb: Rect2 = l.quick_buy
	# Owned item pips tucked along the top-right below the info panel
	var owned: Array = p.get("items", [])
	for i in range(Data.MAX_ITEMS):
		var px: float = qb.position.x + float(i) * 10.0
		var py: float = qb.position.y - 4.0
		var fill_c: Color = Color(0.10, 0.14, 0.22, 0.85)
		if i < owned.size() and Data.ITEMS.has(owned[i]):
			fill_c = Data.ITEMS[owned[i]].color
		draw_rect(Rect2(px, py, 8.0, 2.5), fill_c, true)
	if not live or not p.alive or game.debug_autoplay:
		return
	var next_id: String = Data.next_build_item(p.kind, owned)
	if next_id == "" or not Data.ITEMS.has(next_id):
		return
	var it: Dictionary = Data.ITEMS[next_id]
	if int(p.gold) < int(it.cost):
		return
	var pulse: float = 0.5 + 0.5 * sin(game.menu_t * 6.5)
	var r := Rect2(qb.position.x, qb.position.y + 1.0, qb.size.x, qb.size.y)
	_panel(r, Data.GOLD.lerp(it.color, 0.35), 2.5, 0.85 + 0.15 * pulse, Color(0.06, 0.09, 0.16, 0.95))
	# Item emblem diamond
	var ic := Vector2(r.position.x + 11.0, r.position.y + r.size.y * 0.5)
	var em := PackedVector2Array([ic + Vector2(0, -5), ic + Vector2(5, 0), ic + Vector2(0, 5), ic + Vector2(-5, 0)])
	draw_colored_polygon(em, it.color)
	Art.text(self, str(it.short), Vector2(r.position.x + 20.0, r.position.y + 4.0), Data.WHITE, 1, 0, true)
	Art.text(self, "%dG" % int(it.cost), Vector2(r.position.x + r.size.x - 5.0, r.position.y + 4.0), Data.GOLD, 1, 2, true)
	Art.text(self, "TAP TO BUY", Vector2(r.position.x + 20.0, r.position.y + 13.0), it.color.lightened(0.25), 1, 0, true)



func _draw_messages(vp: Vector2) -> void:
	var y: float = 38.0
	var i: int = 0
	for m in game.messages:
		var mt: float = float(m.t)
		var mdur: float = float(m.dur)
		var a: float = 1.0
		if mt < 0.15:
			a = mt / 0.15
		elif mt > mdur - 0.4:
			a = maxf(0.0, (mdur - mt) / 0.4)
		if a > 0.0:
			var s: String = str(m.text)
			var tw: float = float(Art.text_width(s, 1))
			var yy: float = y + float(i) * 11.0
			draw_rect(Rect2(round(vp.x * 0.5 - tw * 0.5) - 5.0, yy - 2.0, tw + 10.0, 11.0), Color(0.03, 0.06, 0.11, 0.62 * a), true)
			Art.text(self, s, Vector2(round(vp.x * 0.5), yy), ColOr(m.color, a), 1, 1, true)
		i += 1


# --- bottom-left: fixed always-visible joystick ----------------------------
func _draw_joystick(l: Dictionary, p, live: bool) -> void:
	var jc: Vector2 = l.joy
	var jr: float = float(l.joy_r)
	var kr: float = float(l.joy_knob)
	var travel: float = float(l.joy_travel)
	var alive: bool = p != null and bool(p.alive)
	var k: float = 1.0 if (live and alive) else 0.45
	var active: bool = game.joy_active and live and alive
	var jv: Vector2 = game.joy_vec if alive else Vector2.ZERO
	if jv.length() > 1.0:
		jv = jv.normalized()
	# soft shadow
	_ellipse_fill(jc + Vector2(0.0, 3.0), jr + 3.0, jr + 3.0, Color(0.0, 0.0, 0.0, 0.30 * k), 28)
	# outer dark rim + steel ring
	_ellipse_fill(jc, jr + 2.0, jr + 2.0, Color(0.03, 0.045, 0.08, 0.96 * k), 32)
	_ellipse_fill(jc, jr, jr, ColOr(Color(0.27, 0.35, 0.51), 0.97 * k), 32)
	_ring(jc, jr - 0.6, 1.6, ColOr(Color(0.74, 0.84, 1.0), 0.78 * k), 34)
	draw_arc(jc, jr - 1.2, deg_to_rad(18.0), deg_to_rad(162.0), 22, ColOr(Color(0.07, 0.11, 0.19), 0.75 * k), 1.8)
	# inner dish
	_ellipse_fill(jc, jr - 3.4, jr - 3.4, Color(0.05, 0.078, 0.135, 0.66 * k), 30)
	_ellipse_fill(jc, jr - 7.2, jr - 7.2, Color(0.08, 0.12, 0.20, 0.42 * k), 26)
	_ring(jc, jr - 3.8, 1.2, Color(0.018, 0.03, 0.06, 0.78 * k), 30)
	_ring(jc, jr - 8.2, 1.0, ColOr(Data.UI_BORDER, 0.26 * k), 26)
	# four directional arrows
	for i in range(4):
		var a: float = float(i) * PI * 0.5
		var d: Vector2 = Vector2(cos(a), sin(a))
		var perp: Vector2 = Vector2(-d.y, d.x)
		var tip: Vector2 = jc + d * (jr - 4.0)
		var base: Vector2 = jc + d * (jr - 11.2)
		draw_colored_polygon(PackedVector2Array([tip + d * 1.2, base + perp * 4.8, base - perp * 4.8]), Color(0.018, 0.03, 0.06, 0.9 * k))
		var lit: float = 0.0
		if jv.length() > 0.2:
			lit = maxf(0.0, jv.normalized().dot(d))
		var acol: Color = Color(0.72, 0.84, 1.0).lerp(Data.GOLD, clampf(lit, 0.0, 1.0))
		var inner := PackedVector2Array([tip, base + d * 0.8 + perp * 3.1, base + d * 0.8 - perp * 3.1])
		draw_colored_polygon(inner, ColOr(acol, (0.62 + 0.34 * maxf(0.0, lit)) * k))
	# active halo
	if active:
		var pulse: float = 0.5 + 0.5 * sin(game.menu_t * 6.0)
		_ring(jc, jr + 3.2 + pulse * 1.6, 1.5, ColOr(Data.TEAM_COLOR[0].lightened(0.35), 0.35 + 0.3 * pulse), 34)
	# knob
	var kc: Vector2 = jc + jv * travel
	_ellipse_fill(kc + Vector2(0.0, 2.5), kr + 2.2, kr + 2.2, Color(0.0, 0.0, 0.0, 0.36 * k), 26)
	_ellipse_fill(kc, kr + 1.6, kr + 1.6, Color(0.03, 0.045, 0.08, 0.96 * k), 28)
	_ellipse_fill(kc, kr, kr, ColOr(Color(0.22, 0.31, 0.49) if not active else Color(0.27, 0.39, 0.61), 0.98 * k), 26)
	# lower shade + upper gloss
	_ellipse_fill(kc + Vector2(0.0, 4.2), kr - 4.0, kr - 6.6, ColOr(Color(0.075, 0.115, 0.2), 0.78 * k), 22)
	_ellipse_fill(kc + Vector2(-1.2, -5.6), kr - 6.4, kr - 9.4, ColOr(Color(0.64, 0.8, 1.0), 0.36 * k), 18)
	var rim_col: Color = Color(0.68, 0.82, 1.0).lerp(Data.GOLD, 1.0 if active else 0.0)
	_ring(kc, kr - 0.6, 1.8, ColOr(rim_col, (0.92 if active else 0.62) * k), 28)
	_ring(kc, kr - 4.2, 1.0, ColOr(Color(0.04, 0.07, 0.13), 0.62 * k), 22)
	# center diamond emblem
	var ec: Color = Data.GOLD if active else ColOr(Color(0.72, 0.86, 1.0), 0.85)
	draw_colored_polygon(PackedVector2Array([kc + Vector2(0.0, -5.8), kc + Vector2(4.8, 0.0), kc + Vector2(0.0, 5.8), kc + Vector2(-4.8, 0.0)]), ColOr(Color(0.035, 0.055, 0.10), 0.92 * k))
	draw_polyline(PackedVector2Array([kc + Vector2(0.0, -4.2), kc + Vector2(3.4, 0.0), kc + Vector2(0.0, 4.2), kc + Vector2(-3.4, 0.0), kc + Vector2(0.0, -4.2)]), ColOr(ec, k), 1.4)
	draw_circle(kc, 1.5, ColOr(ec, k))



func _draw_heal_btn(l: Dictionary) -> void:
	var c: Vector2 = l.heal
	var r: float = l.recall_r
	var col := Color(0.4, 1.0, 0.5) if game.heal_cd <= 0.0 else Color(0.45, 0.5, 0.5)
	draw_circle(c, r, Color(0.04, 0.1, 0.12, 0.85))
	draw_arc(c, r, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - game.heal_cd / 45.0), 24, col, 2.0)
	draw_rect(Rect2(c.x - 2.0, c.y - 6.0, 4.0, 12.0), col)
	draw_rect(Rect2(c.x - 6.0, c.y - 2.0, 12.0, 4.0), col)


func _draw_recall_btn(l: Dictionary, p, live: bool) -> void:
	if p == null or not live or game.debug_autoplay:
		return
	var rc: Vector2 = l.recall
	var rr: float = float(l.recall_r)
	var ch: bool = float(p.get("recall_t", 0.0)) > 0.0
	var k: float = 1.0 if p.alive else 0.4
	var pulse: float = 0.5 + 0.5 * sin(game.menu_t * 7.0)
	if ch:
		draw_circle(rc, rr + 3.5 + pulse * 1.5, Color(0.32, 0.88, 1.0, 0.22 * k))
	_ellipse_fill(rc + Vector2(0.0, 1.5), rr + 2.0, rr + 2.0, Color(0.0, 0.0, 0.0, 0.36 * k), 20)
	_ellipse_fill(rc, rr + 1.5, rr + 1.5, Color(0.02, 0.04, 0.08, 0.96 * k), 22)
	_ellipse_fill(rc, rr, rr, ColOr(Color(0.08, 0.18, 0.30) if not ch else Color(0.14, 0.38, 0.58), 0.96 * k), 22)
	_ring(rc, rr - 0.5, 1.6, ColOr(Color(0.45, 0.90, 1.0), (0.98 if ch else 0.72) * k), 22)
	if ch:
		var prog: float = clampf(1.0 - float(p.recall_t) / 3.2, 0.0, 1.0)
		draw_arc(rc, rr - 2.4, -PI * 0.5, -PI * 0.5 + TAU * prog, 20, Data.GOLD, 2.0)
	# Custom MLBB-style Recall logo: glowing portal ellipse + rising warp beacon arrow
	var ic: Color = ColOr(Color(0.68, 0.96, 1.0), k)
	var ic_hi: Color = ColOr(Color(1.0, 0.96, 0.72) if ch else Color(0.88, 0.99, 1.0), k)
	var base_c := rc + Vector2(0.0, 5.0)
	_ellipse_fill(base_c, 7.2, 2.6, ColOr(Color(0.26, 0.76, 1.0), 0.38 * k), 14)
	var ring_pts := PackedVector2Array()
	for i in range(15):
		var a: float = TAU * float(i) / 14.0
		ring_pts.append(base_c + Vector2(cos(a) * 7.2, sin(a) * 2.5))
	draw_polyline(ring_pts, ic, 1.3)
	# Flanking warp light pillars
	draw_line(rc + Vector2(-4.5, 3.5), rc + Vector2(-4.5, -2.5), ColOr(ic, 0.65), 1.2)
	draw_line(rc + Vector2(4.5, 3.5), rc + Vector2(4.5, -2.5), ColOr(ic, 0.65), 1.2)
	# Central upward teleport arrow
	draw_line(rc + Vector2(0.0, 4.0), rc + Vector2(0.0, -5.5), ic_hi, 2.0)
	draw_colored_polygon(PackedVector2Array([rc + Vector2(0.0, -8.0), rc + Vector2(4.2, -3.2), rc + Vector2(-4.2, -3.2)]), ic_hi)


# --- bottom-right: skills, sword, target helpers, cancel -------------------
func _draw_skill_buttons(l: Dictionary, p, live: bool) -> void:
	var hd: Dictionary = Data.HEROES[p.kind]
	var skills: Array = hd.skills
	var pts: Array = l.skills
	var sr: float = float(l.skill_r)
	var alive: bool = bool(p.alive)
	var row: int = int(hd.row)
	for k in range(3):
		var c: Vector2 = pts[k]
		var sk: Dictionary = skills[k]
		var col: Color = sk.color
		var on_cd: bool = float(p.cd[k]) > 0.0
		var aiming: bool = live and game.aim_skill == k
		var dim_k: float = 1.0 if (live and alive) else 0.6
		var pulse: float = 0.5 + 0.5 * sin(game.menu_t * 9.0)
		var rank: int = int(p.ranks[k])
		var max_rank: int = int(Data.SKILL_MAX_RANKS[k])
		var locked: bool = rank <= 0
		var ring_col: Color = col.lightened(0.2) if not on_cd else Color(0.34, 0.4, 0.5)
		if locked and not aiming:
			ring_col = Color(0.32, 0.37, 0.46)
		var ring_hi: Color = ring_col.lightened(0.48)
		var glow: float = 0.0
		var up_t: float = clampf(float(game.skill_up_flash[k]) / 0.4, 0.0, 1.0)
		if aiming:
			ring_col = Data.GOLD
			ring_hi = Color(1.0, 0.96, 0.72)
			glow = 2.2 + pulse * 1.6
		elif up_t > 0.0 and live and alive:
			glow = 1.0 + 1.6 * up_t
		_button_base(c, sr, ring_col, ring_hi, Color(0.055, 0.085, 0.15), dim_k, glow, Data.GOLD)
		# icon (dimmed when locked, on cooldown or not live)
		var icon_mod := Color(1.0, 1.0, 1.0, 1.0)
		if not (live and alive):
			icon_mod = Color(0.55, 0.58, 0.64, 1.0)
		elif locked:
			icon_mod = Color(0.4, 0.43, 0.5, 1.0)
		elif on_cd:
			icon_mod = Color(0.5, 0.54, 0.62, 1.0)
		_icon_skill(row, k, c, 32.0, icon_mod)
		# cooldown sweep + countdown
		if on_cd:
			var cd_max: float = maxf(0.01, float(sk.cd))
			var frac: float = clampf(float(p.cd[k]) / cd_max, 0.0, 1.0)
			var n: int = 20
			var pts_w := PackedVector2Array([c])
			for i in range(n + 1):
				var a: float = -PI * 0.5 + TAU * frac * float(i) / float(n)
				pts_w.append(c + Vector2(cos(a), sin(a)) * (sr - 3.0))
			draw_colored_polygon(pts_w, Color(0.02, 0.03, 0.06, 0.62))
			_ring(c, sr - 3.0, 1.2, ColOr(col.lightened(0.25), 0.5))
			var edge_a: float = -PI * 0.5 + TAU * frac
			draw_line(c, c + Vector2(cos(edge_a), sin(edge_a)) * (sr - 3.0), ColOr(col.lightened(0.55), 0.75), 1.4)
			var remain: int = int(ceil(float(p.cd[k])))
			var sc: int = 2 if remain < 10 else 1
			var cy: float = c.y - 7.0 * float(sc) * 0.5
			Art.text(self, str(remain), Vector2(round(c.x), round(cy)), Data.UI_TEXT, sc, 1, true)
		# rank pips along the bottom edge: 6 for skills 1/2, 3 for the ultimate
		var pip_w: float = 2.0
		var pip_gap: float = 1.0
		var pip_h: float = 3.0
		var total_w: float = float(max_rank) * pip_w + float(max_rank - 1) * pip_gap
		var px0: float = round(c.x - total_w * 0.5)
		var py: float = round(c.y + 12.0)
		draw_rect(Rect2(px0 - 2.0, py - 2.0, total_w + 4.0, pip_h + 4.0), Color(0.02, 0.035, 0.07, 0.9 * dim_k), true)
		for i in range(max_rank):
			var pr := Rect2(px0 + float(i) * (pip_w + pip_gap), py, pip_w, pip_h)
			if i < rank:
				var pc: Color = col.lightened(0.25)
				pc.a = dim_k
				draw_rect(pr, pc, true)
				draw_rect(Rect2(pr.position.x, pr.position.y, pip_w, 1.0), ColOr(col.lightened(0.68), dim_k), true)
			else:
				draw_rect(pr, Color(0.11, 0.15, 0.23, 0.95 * dim_k), true)
		# locked skills show a procedural padlock (shackle arc + body + keyhole)
		if locked:
			var lk: Color = ColOr(Color(0.82, 0.86, 0.94), 0.95 * dim_k)
			var lock_body := Rect2(round(c.x - 6.0), round(c.y - 1.0), 12.0, 9.0)
			draw_arc(Vector2(c.x, c.y - 1.0), 4.2, PI, TAU, 10, lk, 2.0)
			draw_rect(lock_body.grow(1.0), Color(0.02, 0.03, 0.06, 0.92 * dim_k), true)
			draw_rect(lock_body, ColOr(Color(0.76, 0.81, 0.9), dim_k), true)
			draw_rect(Rect2(lock_body.position.x, lock_body.position.y, lock_body.size.x, 1.0), Color(1.0, 1.0, 1.0, 0.5 * dim_k), true)
			draw_circle(Vector2(c.x, c.y + 2.4), 1.5, Color(0.08, 0.1, 0.16, dim_k))
			draw_rect(Rect2(round(c.x) - 1.0, round(c.y + 2.6), 2.0, 3.0), Color(0.08, 0.1, 0.16, dim_k), true)
		# aiming ring highlight
		if aiming:
			_ring(c, sr + 2.2, 2.2, Data.GOLD, 30)
			_ring(c, sr + 4.6 + pulse * 2.0, 1.2, ColOr(Data.GOLD, 0.32 + 0.32 * pulse), 30)
		# rank-up burst (gold ring expanding from the button)
		if up_t > 0.0 and live and alive and not aiming:
			var ur2: float = sr + 2.6 + (1.0 - up_t) * 7.0
			_ring(c, ur2, 2.4, ColOr(Data.GOLD, 0.85 * up_t), 30)
		# error / cooldown denial flash
		var sf: float = float(game.skill_flash[k])
		if sf > 0.0:
			var fk: float = clampf(sf / 0.25, 0.0, 1.0)
			_ring(c, sr + 2.6, 2.8, ColOr(Data.DANGER, fk), 30)
		# key number badge (top-left)
		var bc: Vector2 = c + Vector2(-14.5, -14.5)
		var b_col: Color = Data.GOLD if aiming else ColOr(Data.UI_BORDER.lightened(0.15), 0.9)
		draw_circle(bc, 6.6, Color(0.03, 0.05, 0.09, 0.96 * dim_k))
		draw_circle(bc, 5.4, Color(0.075, 0.115, 0.2, 0.98 * dim_k))
		_ring(bc, 6.0, 1.2, ColOr(b_col, dim_k), 16)
		Art.text(self, str(k + 1), Vector2(round(bc.x), round(bc.y - 3.5)), ColOr(Data.UI_TEXT if not aiming else Data.GOLD, dim_k), 1, 1, true)
		# "+" upgrade badge (top-right): only while that skill can be upgraded
		if live and alive and not bool(game.debug_autoplay) and game._can_upgrade_skill(p, k):
			var uc: Vector2 = c + (l.up_off as Vector2)
			var ur: float = float(l.up_vis)
			var up_pulse: float = 0.5 + 0.5 * sin(game.menu_t * 8.0 + float(k) * 0.7)
			var gcol: Color = Color(0.45, 0.95, 0.55).lerp(Color(1.0, 0.86, 0.3), 0.35 + 0.45 * up_pulse)
			draw_circle(uc, ur + 3.0 + up_pulse * 1.6, ColOr(gcol, 0.22 + 0.18 * up_pulse))
			_ring(uc, ur + 2.4 + up_pulse * 1.4, 1.4, ColOr(gcol.lightened(0.3), 0.75), 18)
			draw_circle(uc + Vector2(0.0, 1.0), ur + 1.2, Color(0.0, 0.0, 0.0, 0.45))
			draw_circle(uc, ur + 1.0, Color(0.03, 0.06, 0.05, 0.98))
			draw_circle(uc, ur, gcol)
			draw_arc(uc, ur - 0.6, deg_to_rad(-160.0), deg_to_rad(-40.0), 10, Color(1.0, 1.0, 0.9, 0.7), 1.2)
			var pcol := Color(0.06, 0.12, 0.07, 1.0)
			draw_rect(Rect2(round(uc.x - 3.5), round(uc.y) - 1.0, 7.0, 2.0), pcol, true)
			draw_rect(Rect2(round(uc.x) - 1.0, round(uc.y - 3.5), 2.0, 7.0), pcol, true)


func _draw_attack_button(l: Dictionary, p, live: bool) -> void:
	var c: Vector2 = l.atk
	var ar: float = float(l.atk_r)
	var alive: bool = bool(p.alive)
	var dim_k: float = 1.0 if (live and alive) else 0.6
	var cd: float = maxf(0.0, float(p.atk_cd))
	var rate: float = maxf(0.01, float(Data.HEROES[p.kind].rate))
	var flash: float = float(game.atk_flash)
	var flash_k: float = clampf(flash / 0.22, 0.0, 1.0)
	var glow_col: Color = Data.GOLD if game.atk_flash_ok else Data.DANGER
	var glow: float = (2.6 * flash_k) if flash > 0.0 else 0.0
	if int(p.attack_pref) != 0 and live and alive:
		var pp: float = 0.5 + 0.5 * sin(game.menu_t * 7.0)
		glow = maxf(glow, 1.2 + pp * 1.2)
		glow_col = Data.GOLD
	_button_base(c, ar, Data.GOLD, Color(1.0, 0.96, 0.72), Color(0.075, 0.105, 0.19), dim_k, glow, glow_col)
	_ring(c, ar - 7.0, 1.0, ColOr(Data.GOLD, 0.22 * dim_k), 26)
	# sword art (dimmed during cooldown / death)
	var icon_mod := Color(1.0, 1.0, 1.0, 1.0)
	if not (live and alive):
		icon_mod = Color(0.56, 0.59, 0.66, 1.0)
	elif cd > 0.0:
		icon_mod = Color(0.68, 0.72, 0.8, 1.0)
	_icon_sword(c, 40.0, icon_mod)
	# short cooldown sweep (clockwise from 12 o'clock)
	if cd > 0.0:
		var frac: float = clampf(cd / rate, 0.0, 1.0)
		var n: int = 20
		var pts_w := PackedVector2Array([c])
		for i in range(n + 1):
			var a: float = -PI * 0.5 + TAU * frac * float(i) / float(n)
			pts_w.append(c + Vector2(cos(a), sin(a)) * (ar - 3.2))
		draw_colored_polygon(pts_w, Color(0.02, 0.03, 0.06, 0.42))
		var aw: float = -PI * 0.5 + TAU * frac
		draw_line(c, c + Vector2(cos(aw), sin(aw)) * (ar - 3.2), Color(1.0, 1.0, 1.0, 0.35), 1.2)
	# tap feedback ring: gold/white on hit, red when nothing was in range
	if flash > 0.0:
		_ring(c, ar + 2.0, 3.0, ColOr(glow_col, 0.95 * flash_k), 32)
		if game.atk_flash_ok:
			_ring(c, ar - 5.2, 1.5, Color(1.0, 1.0, 1.0, 0.42 * flash_k), 28)


func _draw_helper_buttons(l: Dictionary, p, live: bool) -> void:
	var alive: bool = bool(p.alive)
	var dim_k: float = 1.0 if (live and alive) else 0.55
	var pref: int = int(p.attack_pref)
	var pulse: float = 0.5 + 0.5 * sin(game.menu_t * 8.0)
	var pf: float = float(game.pref_flash)
	for idx in range(2):
		var active: bool = pref == idx + 1
		var c: Vector2 = l.helmet if idx == 0 else l.tower
		var vr: float = 13.0
		var ring: Color = Color(0.38, 0.5, 0.7)
		var ring_hi: Color = Color(0.78, 0.89, 1.0)
		var core: Color = Color(0.075, 0.115, 0.195)
		var glow: float = 0.0
		var glow_col: Color = Data.GOLD
		if active:
			ring = Data.GOLD
			ring_hi = Color(1.0, 0.97, 0.75)
			core = Color(0.24, 0.19, 0.07)
			glow = 1.2 + pulse * 1.4
		if pf > 0.0 and live and alive:
			var fk: float = clampf(pf / 0.3, 0.0, 1.0)
			glow = maxf(glow, 1.0 + 1.6 * fk)
			if not active:
				glow_col = Color(0.85, 0.92, 1.0)
		if glow > 0.0:
			draw_circle(c, vr + 4.5 + glow, Color(glow_col.r, glow_col.g, glow_col.b, 0.16 * dim_k))
			_ring(c, vr + 3.8 + glow, 1.5, Color(glow_col.r, glow_col.g, glow_col.b, 0.55 * dim_k), 24)
		draw_circle(c + Vector2(0.0, 2.0), vr + 3.0, Color(0.0, 0.0, 0.0, 0.36 * dim_k))
		draw_circle(c, vr + 2.5, Color(0.03, 0.045, 0.08, 0.96 * dim_k))
		draw_circle(c, vr + 1.2, _alpha(ring.darkened(0.55), dim_k))
		draw_circle(c, vr, _alpha(ring, dim_k))
		draw_arc(c, vr + 0.1, deg_to_rad(-165.0), deg_to_rad(-35.0), 12, _alpha(ring_hi, 0.9 * dim_k), 1.6)
		draw_arc(c, vr + 0.1, deg_to_rad(20.0), deg_to_rad(150.0), 12, _alpha(ring.darkened(0.42), 0.85 * dim_k), 1.6)
		draw_circle(c, vr - 1.8, Color(0.025, 0.04, 0.07, dim_k))
		draw_circle(c, vr - 2.6, _alpha(core, dim_k))
		var icon_mod := Color(1.0, 1.0, 1.0, 1.0)
		if not (live and alive):
			icon_mod = Color(0.58, 0.6, 0.66, 1.0)
		elif not active:
			icon_mod = Color(0.88, 0.91, 0.97, 1.0)
		_icon_misc(idx, c, 24.0, icon_mod)
		if pf > 0.0 and live and alive:
			var fk2: float = clampf(pf / 0.26, 0.0, 1.0)
			_ring(c, vr + 2.4, 2.0, Color(1.0, 1.0, 1.0, 0.7 * fk2), 24)
		if active:
			var pc: Vector2 = c + Vector2(8.8, -8.8)
			draw_circle(pc, 3.4, Color(0.03, 0.05, 0.09, 0.96))
			draw_circle(pc, 2.2, Data.GOLD)
			draw_circle(pc + Vector2(-0.6, -0.6), 0.8, Color(1.0, 1.0, 0.85, 0.9))


func _draw_cancel(vp: Vector2, l: Dictionary, p, live: bool) -> void:
	if not live or p == null or not p.alive or game.aim_skill < 0:
		return
	var c: Vector2 = l.cancel
	var rr: float = float(l.cancel_r)
	var hover: bool = game._cancel_hovered()
	var pulse: float = 0.5 + 0.5 * sin(game.menu_t * 9.0)
	var ring: Color = Data.DANGER.lerp(Data.GOLD, 0.45 if hover else 0.0)
	var ring_hi: Color = Color(1.0, 0.88, 0.74) if hover else Color(1.0, 0.7, 0.62)
	var core: Color = Color(0.28, 0.075, 0.085) if hover else Color(0.18, 0.05, 0.07)
	var glow: float = (2.2 + pulse * 2.0) if hover else (0.7 + pulse * 0.8)
	_button_base(c, rr, ring, ring_hi, core, 1.0, glow, Data.GOLD if hover else Data.DANGER)
	if hover:
		for i in range(4):
			var a0: float = game.menu_t * 2.4 + float(i) * PI * 0.5
			draw_arc(c, rr + 7.0, a0, a0 + 0.9, 8, ColOr(Data.GOLD, 0.9), 2.0)
	_icon_misc(2, c, 18.0, Color(1.0, 1.0, 0.88, 1.0) if hover else Color(1.0, 1.0, 1.0, 1.0))
	# CANCEL label pill below the top-right cancel button so it stays inside the viewport
	var label: String = "CANCEL"
	var tw: float = float(Art.text_width(label, 1))
	var ly: float = c.y + rr + 9.0
	if hover:
		_pill(Vector2(c.x, ly), tw + 14.0, 12.0, Color(1.0, 0.86, 0.34, 0.98), Color(1.0, 0.96, 0.74, 0.95))
		Art.text(self, label, Vector2(round(c.x), round(ly - 3.5)), Color(0.14, 0.09, 0.03, 1.0), 1, 1, false)
	else:
		_pill(Vector2(c.x, ly), tw + 14.0, 12.0, Color(0.07, 0.09, 0.145, 0.9), ColOr(Data.DANGER, 0.85))
		Art.text(self, label, Vector2(round(c.x), round(ly - 3.5)), Color(1.0, 0.86, 0.82, 1.0), 1, 1, true)


func _draw_cancel_feedback(l: Dictionary) -> void:
	var cf: float = float(game.cancel_flash)
	if cf <= 0.0:
		return
	var k: float = clampf(cf / 0.3, 0.0, 1.0)
	var c: Vector2 = l.cancel
	_ring(c, float(l.cancel_r) + (1.0 - k) * 10.0, 2.0, ColOr(Data.GOLD, 0.55 * k), 24)
	if game.aim_skill < 0:
		var txt: String = "CANCELLED"
		var tw: float = float(Art.text_width(txt, 1))
		var ly: float = c.y + float(l.cancel_r) + 9.0
		_pill(Vector2(c.x, ly), tw + 16.0, 13.0, Color(0.05, 0.075, 0.125, 0.86 * k), ColOr(Data.GOLD, 0.75 * k))
		Art.text(self, txt, Vector2(round(c.x), round(ly - 3.5)), ColOr(Data.GOLD, k), 1, 1, true)


func _draw_aim_guide(_vp: Vector2, _l: Dictionary, p, live: bool) -> void:
	if not live or p == null or not p.alive or game.aim_skill < 0:
		return
	var k: int = game.aim_skill
	var sk: Dictionary = Data.HEROES[p.kind].skills[k]
	var hover: bool = game._cancel_hovered()
	var col: Color = Data.DANGER if hover else Color(0.32, 0.82, 1.0).lerp(sk.color, 0.3)
	var hi: Color = Color(1.0, 0.62, 0.54) if hover else col.lightened(0.42)
	# MLBB-style translucent radial aim wheel around the active skill button
	var bpos: Vector2 = game.aim_btn_pos
	var wheel_r: float = 42.0
	draw_circle(bpos, wheel_r, Color(col.r * 0.2, col.g * 0.25, col.b * 0.32, 0.34))
	_ring(bpos, wheel_r, 1.8, ColOr(hi, 0.72), 32)
	_ring(bpos, wheel_r - 5.0, 1.0, ColOr(col, 0.28), 28)
	if game.aim_touch >= 0:
		var d: Vector2 = game.aim_cursor - bpos
		var clamped: Vector2 = d.limit_length(wheel_r - 4.0)
		var knob: Vector2 = bpos + clamped
		if clamped.length() > 4.0:
			draw_line(bpos, knob, ColOr(hi, 0.55), 3.0)
			var dn: Vector2 = clamped.normalized()
			var pp := Vector2(-dn.y, dn.x)
			var tip_p: Vector2 = bpos + dn * (wheel_r + 3.0)
			draw_colored_polygon(PackedVector2Array([tip_p + dn * 4.5, tip_p - dn * 2.0 + pp * 4.5, tip_p - dn * 2.0 - pp * 4.5]), hi)
		draw_circle(knob, 9.5, Color(0.03, 0.05, 0.09, 0.75))
		draw_circle(knob, 7.8, ColOr(col, 0.88))
		_ring(knob, 8.2, 1.6, hi, 18)
		draw_circle(knob, 3.0, Color(1.0, 1.0, 1.0, 0.85))


func _draw_pref_banner(vp: Vector2, l: Dictionary, p) -> void:
	if p == null or not p.alive or game.aim_skill >= 0:
		return
	var pref: int = int(p.attack_pref)
	if pref == 0:
		return
	var label: String = "NEXT HIT: HERO" if pref == 1 else "NEXT HIT: STRUCTURE"
	var tw: float = float(Art.text_width(label, 1))
	var cx: float = round(float(l.bottom_cx))
	var cy: float = round(vp.y - 46.0)
	var pulse: float = 0.5 + 0.5 * sin(game.menu_t * 6.0)
	_pill(Vector2(cx, cy), tw + 18.0, 12.0, Color(0.17, 0.125, 0.04, 0.92), ColOr(Data.GOLD, 0.7 + 0.3 * pulse))
	var dx: float = round(cx - tw * 0.5 - 7.0)
	draw_colored_polygon(PackedVector2Array([Vector2(dx, cy - 2.5), Vector2(dx + 2.5, cy), Vector2(dx, cy + 2.5), Vector2(dx - 2.5, cy)]), Data.GOLD)
	Art.text(self, label, Vector2(cx, cy - 3.5), Data.GOLD, 1, 1, true)


func _draw_tutorial(vp: Vector2, l: Dictionary, p) -> void:
	if game.aim_skill >= 0 or p == null or not p.alive:
		return
	if float(game.time) > 9.2:
		return
	var a: float = clampf((9.2 - float(game.time)) / 1.6, 0.0, 1.0)
	if a <= 0.0:
		return
	var lines: Array = Data.TUTORIAL_LINES
	var maxw: int = 0
	for s in lines:
		maxw = maxi(maxw, Art.text_width(str(s), 1))
	var cx: float = round(float(l.bottom_cx))
	var top: float = round(vp.y - 102.0)
	var bw: float = float(maxw) + 18.0
	draw_rect(Rect2(cx - bw * 0.5, top, bw, 48.0), Color(0.03, 0.05, 0.09, 0.6 * a), true)
	draw_rect(Rect2(cx - bw * 0.5, top, bw, 48.0), ColOr(Data.GOLD, 0.28 * a), false, 1.0)
	for i in range(lines.size()):
		var col: Color = Data.GOLD if i == 0 else Data.UI_TEXT
		Art.text(self, str(lines[i]), Vector2(cx, top + 5.0 + float(i) * 11.0), ColOr(col, a), 1, 1, true)


func _draw_respawn(vp: Vector2, p) -> void:
	var w: float = 150.0
	var h: float = 40.0
	var x: float = round(vp.x * 0.5 - w * 0.5)
	var y: float = round(vp.y * 0.36 - h * 0.5)
	_panel(Rect2(x, y, w, h), Data.GOLD, 3.0, 0.85, Color(0.05, 0.08, 0.145, 0.93))
	var rtxt: String = "RESPAWNING IN %d.%dS" % [int(maxf(0.0, float(p.respawn_t))), int(fmod(maxf(0.0, float(p.respawn_t)) * 10.0, 10.0))]
	Art.text(self, rtxt, Vector2(vp.x * 0.5, y + 7.0), Data.UI_TEXT, 1, 1, true)
	var total: float = Data.respawn_time(int(p.level))
	var frac: float = clampf(1.0 - float(p.respawn_t) / total, 0.0, 1.0)
	Art.bar(self, Rect2(x + 14.0, y + 22.0, w - 28.0, 6.0), frac, Data.TEAM_COLOR[0])
	Art.text(self, "LEVEL %d" % int(p.level), Vector2(vp.x * 0.5, y + 30.0), Data.UI_DIM, 1, 1, true)


# ===========================================================================
# overlays
# ===========================================================================
func _draw_menu(vp: Vector2, l: Dictionary) -> void:
	draw_rect(Rect2(0, 0, vp.x, vp.y), Color(0.02, 0.05, 0.09, 0.52), true)
	# title band
	draw_rect(Rect2(0, 12.0, vp.x, 45.0), Color(0.02, 0.05, 0.09, 0.55), true)
	draw_rect(Rect2(0, 12.0, vp.x, 1.0), ColOr(Data.GOLD, 0.35), true)
	draw_rect(Rect2(0, 56.0, vp.x, 1.0), ColOr(Data.GOLD, 0.35), true)
	# title with layered shadow
	var cx: float = vp.x * 0.5
	Art.text(self, "EMERALD LANES", Vector2(cx + 2.0, 21.0 + 2.0), Color(0.02, 0.1, 0.08, 0.9), 3, 1, false)
	Art.text(self, "EMERALD LANES", Vector2(cx, 21.0), Color(0.72, 0.96, 0.55), 3, 1, false)
	Art.text(self, "OFFLINE 3V3 TWIN-LANE PIXEL MOBA", Vector2(cx, 46.0), Data.GOLD, 1, 1, true)
	# hero cards (tap any card to pick your hero)
	var kinds: Array = Data.HERO_LIST
	var n_cards: int = kinds.size()
	var cw: float = 104.0 if n_cards >= 4 else 100.0
	var chh: float = 94.0
	var gap: float = 6.0 if n_cards >= 4 else 8.0
	var total: float = cw * float(n_cards) + gap * float(n_cards - 1)
	var x0: float = round(cx - total * 0.5)
	var y0: float = 60.0
	for i in range(n_cards):
		var kind: String = str(kinds[i])
		var hd: Dictionary = Data.HEROES[kind]
		var x: float = x0 + float(i) * (cw + gap)
		var r := Rect2(x, y0, cw, chh)
		var is_sel: bool = kind == str(game.selected_hero)
		draw_rect(r.grow(2.0), Data.UI_BORDER_DARK, true)
		draw_rect(r.grow(1.0), Data.GOLD if is_sel else Data.UI_BORDER, true)
		draw_rect(r, Data.UI_BG, true)
		draw_rect(Rect2(x + 1.0, y0 + 1.0, cw - 2.0, 13.0), ColOr(hd.color, 0.24), true)
		draw_rect(Rect2(x + 1.0, y0 + 14.0, cw - 2.0, chh - 15.0), Color(0.08, 0.14, 0.2, 0.9), true)
		Art.text(self, str(hd.name), Vector2(x + 5.0, y0 + 4.0), Data.TEAM_LIGHT[0] if is_sel else Data.UI_TEXT, 1, 0, true)
		# portrait 2x centered
		var px: float = x + round((cw - 48.0) * 0.5)
		draw_rect(Rect2(px - 2.0, y0 + 20.0, 52.0, 50.0), Color(0.04, 0.08, 0.12, 0.85), true)
		draw_rect(Rect2(px - 2.0, y0 + 20.0, 52.0, 50.0), ColOr(hd.color, 0.5), false, 1.0)
		_hero_portrait(Vector2(px, y0 + 21.0), kind, 2, 0)
		# skill colour pips (left column)
		for k in range(3):
			var col: Color = hd.skills[k].color
			var pc := Vector2(x + 7.0, y0 + 24.0 + float(k) * 11.0)
			draw_rect(Rect2(pc.x - 1.0, pc.y - 1.0, 8.0, 8.0), Data.UI_BORDER_DARK, true)
			draw_rect(Rect2(pc.x, pc.y, 6.0, 6.0), col, true)
		Art.text(self, str(hd.title), Vector2(x + cw * 0.5, y0 + 73.0), ColOr(hd.color.lightened(0.15), 1.0), 1, 1, true)
		# role + attack range bands (lane range units)
		var role_s: String = "%s %s" % [Data.hero_role_label(kind), Data.hero_range_text(kind)]
		Art.text(self, role_s, Vector2(x + cw * 0.5, y0 + 84.0), Data.GOLD, 1, 1, true)
		if is_sel:
			var tag := Rect2(x + cw - 26.0, y0 + 3.0, 21.0, 10.0)
			draw_rect(tag, Data.GOLD, true)
			Art.text(self, "YOU", Vector2(tag.position.x + 1.0, tag.position.y + 1.0), Color(0.1, 0.08, 0.02), 1, 0, false)
	Art.text(self, "3V3 - BOTS - OFFLINE - DESTROY THE RED CORE", Vector2(cx, y0 + chh + 5.0), Data.UI_DIM, 1, 1, true)
	# start button
	_button(l.start as Rect2, "START", true, true, 2)
	Art.text(self, "ENTER / TAP TO PLAY", Vector2(cx, (l.start as Rect2).position.y + 33.0), ColOr(Data.UI_DIM, 0.95), 1, 1, true)
	# controls strip
	var sy: float = vp.y - 44.0
	draw_rect(Rect2(0, sy, vp.x, 44.0), Color(0.02, 0.05, 0.09, 0.62), true)
	draw_rect(Rect2(0, sy, vp.x, 1.0), ColOr(Data.GOLD, 0.2), true)
	Art.text(self, "WASD/ARROWS MOVE  1 2 3 HOLD AIM  4 5 6 LEARN SKILL  T AUTO  SPACE ATTACK  P PAUSE", Vector2(cx, sy + 8.0), Data.UI_TEXT, 1, 1, true)
	Art.text(self, "TOUCH: STICK MOVE - TAP SKILL (AUTO-AIM) - DRAG AIM - X CANCEL - TAP + LEARN", Vector2(cx, sy + 20.0), Data.UI_DIM, 1, 1, true)
	Art.text(self, "SWORD: ATTACK - HELM: HERO HIT - TOWER: TOWER HIT - TAP +: LEARN - F3 DEBUG", Vector2(cx, sy + 32.0), ColOr(Data.UI_DIM, 0.78), 1, 1, true)


func _draw_pause(vp: Vector2, l: Dictionary) -> void:
	draw_rect(Rect2(0, 0, vp.x, vp.y), Color(0.02, 0.04, 0.08, 0.62), true)
	var pw: float = 184.0
	var ph: float = 152.0
	var px: float = round(vp.x * 0.5 - pw * 0.5)
	var py: float = round(vp.y * 0.5 - 76.0)
	_panel(Rect2(px, py, pw, ph), Data.GOLD, 4.0, 0.9, Color(0.05, 0.08, 0.145, 0.95))
	draw_rect(Rect2(px + 7.0, py + 6.0, pw - 14.0, 21.0), ColOr(Data.GOLD, 0.12), true)
	Art.text(self, "PAUSED", Vector2(vp.x * 0.5, py + 11.0), Data.GOLD, 2, 1, true)
	var sfx_on: bool = game.sfx != null and bool(game.sfx.enabled)
	_button(l.mute as Rect2, "SFX: ON" if sfx_on else "SFX: OFF", false, true, 1)
	_button(l.resume as Rect2, "RESUME", true, true, 2)
	_button(l.restart as Rect2, "RESTART", false, true, 1)
	Art.text(self, "P / ESC: RESUME   R: RESTART   F3: DEBUG", Vector2(vp.x * 0.5, py + ph + 8.0), Data.UI_DIM, 1, 1, true)


func _draw_end(vp: Vector2, l: Dictionary) -> void:
	draw_rect(Rect2(0, 0, vp.x, vp.y), Color(0.02, 0.04, 0.08, 0.64), true)
	var cx: float = vp.x * 0.5
	var p = game.player
	var won: bool = game.winner == (int(p.team) if p != null else Data.BLUE)
	var title: String = "VICTORY" if won else "DEFEAT"
	var tcol: Color = Data.GOLD if won else Data.DANGER
	Art.text(self, title, Vector2(cx + 2.0, 20.0 + 2.0), Color(0.02, 0.05, 0.08, 0.9), 3, 1, false)
	Art.text(self, title, Vector2(cx, 20.0), tcol, 3, 1, false)
	var sub: String = "THE RED CORE HAS FALLEN" if won else "THE BLUE CORE HAS FALLEN"
	Art.text(self, sub, Vector2(cx, 44.0), Data.TEAM_LIGHT[1] if won else Data.TEAM_LIGHT[0], 1, 1, true)
	# 3v3 MVP scoreboard panel
	var pw: float = 340.0
	var ph: float = 112.0
	var px: float = round(cx - pw * 0.5)
	var py: float = 54.0
	_panel(Rect2(px, py, pw, ph), Data.GOLD, 3.0, 0.85, Color(0.05, 0.08, 0.145, 0.95))
	Art.text(self, "TIME %s   |   BLUE %d - %d RED" % [_fmt_time(game.time), int(game.team_kills[0]), int(game.team_kills[1])], Vector2(cx, py + 7.0), Data.UI_TEXT, 1, 1, true)
	draw_rect(Rect2(px + 10.0, py + 18.0, pw - 20.0, 1.0), ColOr(Data.UI_BORDER, 0.4), true)
	var mvp_id: int = -1
	var mvp_sc: float = -999.0
	for hh in game.heroes:
		var sc_h: float = float(hh.kills) * 3.0 + float(hh.assists) * 1.5 - float(hh.deaths) + (2.0 if int(hh.team) == game.winner else 0.0)
		if sc_h > mvp_sc:
			mvp_sc = sc_h
			mvp_id = int(hh.id)
	var col_idx := [0, 0]
	for hh in game.heroes:
		var tm: int = int(hh.team)
		var row_i: int = int(col_idx[tm])
		col_idx[tm] = row_i + 1
		var rx: float = px + 8.0 + (166.0 if tm == 1 else 0.0)
		var ry: float = py + 23.0 + float(row_i) * 28.0
		var bg_r := Color(0.10, 0.18, 0.30, 0.55) if hh.is_player else Color(0.07, 0.10, 0.16, 0.55)
		draw_rect(Rect2(rx, ry, 158.0, 24.0), bg_r, true)
		draw_rect(Rect2(rx, ry, 2.0, 24.0), Data.TEAM_COLOR[tm], true)
		_hero_portrait(Vector2(rx + 5.0, ry + 4.0), str(hh.kind), 0.7, 0)
		var n_txt: String = str(hh.name) + ("*" if hh.is_player else "")
		Art.text(self, n_txt, Vector2(rx + 26.0, ry + 3.0), Data.GOLD if hh.is_player else Data.UI_TEXT, 1, 0, true)
		Art.text(self, "L%d  %d/%d/%d" % [int(hh.level), int(hh.kills), int(hh.deaths), int(hh.assists)], Vector2(rx + 26.0, ry + 13.0), Data.UI_DIM, 1, 0, true)
		var its: Array = hh.get("items", [])
		for ii in range(its.size()):
			if Data.ITEMS.has(its[ii]):
				draw_rect(Rect2(rx + 114.0 + float(ii) * 9.0, ry + 15.0, 7.0, 5.0), Data.ITEMS[its[ii]].color, true)
		if int(hh.id) == mvp_id:
			draw_rect(Rect2(rx + 130.0, ry + 2.0, 24.0, 9.0), Data.GOLD, true)
			Art.text(self, "MVP", Vector2(rx + 142.0, ry + 3.0), Color(0.08, 0.06, 0.02), 1, 1, false)
	var ar: Rect2 = l.again
	_button(ar, "PLAY AGAIN", true, true, 2)
	Art.text(self, "ENTER / R / TAP TO PLAY AGAIN", Vector2(cx, ar.position.y + 33.0), Data.UI_DIM, 1, 1, true)


# ===========================================================================
# debug overlay
# ===========================================================================
func _draw_debug_panel(vp: Vector2) -> void:
	var lines: Array = []
	var p = game.player
	var state_names := ["MENU", "PLAYING", "PAUSED", "ENDED"]
	lines.append("F3 DEBUG  STATE %s  FPS %d" % [state_names[game.state], int(Engine.get_frames_per_second())])
	lines.append("TIME %.1f WAVE %d NEXT %.1f MS x%.2f VP %dX%d" % [game.time, game.wave_index, maxf(0.0, game.wave_timer), game.Data.minion_speed_mult(game.time), int(vp.x), int(vp.y)])
	lines.append("CAM %.0f,%.0f HEROES %d MIN %d FX %d" % [game.cam_pos.x, game.cam_pos.y, game.heroes.size(), game.minions.size(), game.projectiles.size() + game.fx.size()])
	if p != null:
		lines.append("P %s %.0f,%.0f LV%d HP%d%% PREF%d %s" % [str(p.kind).to_upper(), p.pos.x, p.pos.y, int(p.level), int(round(100.0 * float(p.hp) / float(p.max_hp))), int(p.attack_pref), "DEAD" if not p.alive else "HUMAN"])
		lines.append("RANKS %d/%d/%d  POINTS %d  AUTO %s" % [int(p.ranks[0]), int(p.ranks[1]), int(p.ranks[2]), int(p.skill_points), "ON" if game.auto_level else "OFF"])
		lines.append("ROLE %s  RANGE %s  BASIC %.0fPX  ENHANCED %.0fPX" % [Data.hero_role_label(str(p.kind)), Data.hero_range_text(str(p.kind)), Data.hero_reach(str(p.kind)), Data.hero_reach(str(p.kind), true)])
	for team in range(2):
		var s: String = "B " if team == 0 else "R "
		for h in game.heroes:
			if int(h.team) != team:
				continue
			var tag: String = str(h.kind).substr(0, 3).to_upper()
			if h.is_player:
				tag = "YOU"
			if h.alive:
				s += "%s %s %d%%  " % [tag, str(h.ai_state).to_upper(), int(round(100.0 * float(h.hp) / float(h.max_hp)))]
			else:
				s += "%s DEAD %.0f  " % [tag, maxf(0.0, float(h.respawn_t))]
		lines.append(s.strip_edges())
	var aim_txt: String = "NONE"
	if game.aim_skill >= 0:
		var mode_txt: String = "AUTO"
		if game.aim_manual or game.aim_manual_mouse:
			mode_txt = "FREE"
		var tgt_txt: String = ""
		if game.assist_target != null and not game.aim_manual and not game.aim_manual_mouse:
			tgt_txt = ">" + str(game._unit_label(game.assist_target))
		aim_txt = "S%d %s%s" % [game.aim_skill + 1, mode_txt, tgt_txt]
	lines.append("KILLS %d-%d  AUTOPLAY %s  AIM %s" % [int(game.team_kills[0]), int(game.team_kills[1]), "ON" if game.debug_autoplay else "OFF", aim_txt])
	var maxw: int = 0
	for s in lines:
		maxw = maxi(maxw, Art.text_width(str(s), 1))
	var w: float = float(maxw) + 10.0
	var h: float = float(lines.size()) * 10.0 + 8.0
	var x: float = 4.0
	var y: float = 100.0
	draw_rect(Rect2(x, y, w, h), Color(0.02, 0.04, 0.07, 0.82), true)
	draw_rect(Rect2(x, y, w, h), ColOr(Data.GOLD, 0.6), false, 1.0)
	for i in range(lines.size()):
		Art.text(self, str(lines[i]), Vector2(x + 5.0, y + 4.0 + float(i) * 10.0), Color(0.8, 0.98, 0.8), 1, 0, false)
