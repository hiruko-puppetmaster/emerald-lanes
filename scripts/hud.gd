extends Control
## Screen-space HUD and menu / pause / result overlays, drawn with the
## custom pixel font and simple shapes. Touch hit-testing lives in game.gd
## and shares Data.hud_layout().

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


func _ellipse_fill(c: Vector2, rx: float, ry: float, col: Color, n: int = 22) -> void:
	var pts := PackedVector2Array()
	for i in range(n):
		var a: float = TAU * float(i) / float(n)
		pts.append(Vector2(c.x + cos(a) * rx, c.y + sin(a) * ry))
	draw_colored_polygon(pts, col)


func _dashed_ring(c: Vector2, r: float, col: Color, w: float = 1.5, dashes: int = 16, frac: float = 0.5, phase: float = 0.0) -> void:
	for i in range(dashes):
		var a0: float = TAU * (float(i) + phase) / float(dashes)
		var a1: float = a0 + TAU / float(dashes) * frac
		draw_line(c + Vector2(cos(a0), sin(a0)) * r, c + Vector2(cos(a1), sin(a1)) * r, col, w)


func _fmt_time(t: float) -> String:
	var s: int = maxi(0, int(t))
	return "%d:%02d" % [s / 60, s % 60]


func _button(r: Rect2, label: String, pulse: bool = false, hot: bool = true, scale: int = 2) -> void:
	var rr := Rect2(round(r.position.x), round(r.position.y), round(r.size.x), round(r.size.y))
	var bg := Color(0.11, 0.24, 0.2, 0.96) if hot else Data.UI_BG_LIGHT
	var border := Data.GOLD if (pulse or hot) else Data.UI_BORDER
	if pulse:
		var k: float = 0.5 + 0.5 * sin(game.time * 4.0 + game.menu_t * 3.0)
		bg = bg.lerp(Color(0.2, 0.43, 0.3, 0.98), k * 0.6)
	draw_rect(rr.grow(2.0), Data.UI_BORDER_DARK, true)
	draw_rect(rr.grow(1.0), border, true)
	draw_rect(rr, bg, true)
	draw_rect(Rect2(rr.position.x, rr.position.y, rr.size.x, 2.0), Color(1, 1, 1, 0.14), true)
	draw_rect(Rect2(rr.position.x, rr.position.y + rr.size.y - 2.0, rr.size.x, 2.0), Color(0, 0, 0, 0.28), true)
	var th: float = float(Art.GLYPH_H * scale)
	Art.text(self, label, Vector2(rr.position.x + rr.size.x * 0.5, rr.position.y + round((rr.size.y - th) * 0.5) + 1.0), Data.GOLD if pulse else Data.UI_TEXT, scale, 1, true)


func _hero_portrait(pos: Vector2, kind: String, scale: int, frame: int = 0) -> void:
	var hd: Dictionary = Data.HEROES[kind]
	var tex := Art.tex("heroes")
	var src := Rect2(float(frame) * 24.0, float(hd.row) * 24.0, 24.0, 24.0)
	draw_texture_rect_region(tex, Rect2(pos.x, pos.y, 24.0 * float(scale), 24.0 * float(scale)), src)


func _skill_icon(c: Vector2, stype: String, col: Color) -> void:
	var w := Color(1, 1, 1, 0.92)
	match stype:
		"line":
			draw_line(c + Vector2(-8, 8), c + Vector2(7, -7), col.darkened(0.3), 5.0)
			draw_line(c + Vector2(-8, 8), c + Vector2(7, -7), col.lightened(0.25), 3.0)
			draw_line(c + Vector2(-6, 6), c + Vector2(5, -5), w, 1.5)
			draw_colored_polygon(PackedVector2Array([c + Vector2(10, -10), c + Vector2(2, -8), c + Vector2(8, -2)]), col.lightened(0.45))
		"slash":
			for i in range(3):
				var rr: float = 15.0 - float(i) * 4.5
				draw_arc(c + Vector2(11, -9), rr, deg_to_rad(92.0), deg_to_rad(168.0), 10, col.lightened(0.1 + 0.2 * float(i)), 2.6)
			draw_arc(c + Vector2(11, -9), 15.0, deg_to_rad(100.0), deg_to_rad(150.0), 8, w, 1.0)
		"dash":
			for i in range(2):
				var ox: float = -4.0 + float(i) * 7.0
				draw_polyline(PackedVector2Array([c + Vector2(ox - 5, -8), c + Vector2(ox + 2, 0), c + Vector2(ox - 5, 8)]), col.darkened(0.3), 4.5)
				draw_polyline(PackedVector2Array([c + Vector2(ox - 5, -8), c + Vector2(ox + 2, 0), c + Vector2(ox - 5, 8)]), col.lightened(0.25), 2.5)
			draw_line(c + Vector2(-12, -5), c + Vector2(-8, -5), w, 1.5)
			draw_line(c + Vector2(-12, 5), c + Vector2(-8, 5), w, 1.5)
		"aoe":
			_ring(c, 9.0, 2.5, col.lightened(0.15))
			_ring(c, 3.5, 2.0, ColOr(col, 0.9))
			for i in range(4):
				var a: float = float(i) * PI * 0.5 + PI * 0.25
				var d: Vector2 = Vector2(cos(a), sin(a))
				draw_line(c + d * 11.0, c + d * 15.5, col.lightened(0.3), 2.2)
			draw_circle(c, 1.6, w)
		"self_aoe":
			_ring(c, 7.0, 2.5, col.lightened(0.15))
			for i in range(8):
				var a2: float = float(i) * TAU / 8.0
				var d2: Vector2 = Vector2(cos(a2), sin(a2))
				draw_line(c + d2 * 9.5, c + d2 * 15.0, col.lightened(0.3), 2.2)
			draw_circle(c, 3.0, col.lightened(0.55))
			draw_circle(c, 1.4, w)
		"heal":
			var hc: Color = col.lightened(0.25)
			draw_rect(Rect2(c.x - 3.0, c.y - 11.0, 6.0, 22.0), hc.darkened(0.35), true)
			draw_rect(Rect2(c.x - 11.0, c.y - 3.0, 22.0, 6.0), hc.darkened(0.35), true)
			draw_rect(Rect2(c.x - 2.0, c.y - 10.0, 4.0, 20.0), hc, true)
			draw_rect(Rect2(c.x - 10.0, c.y - 2.0, 20.0, 4.0), hc, true)
			draw_rect(Rect2(c.x - 1.0, c.y - 7.0, 2.0, 8.0), w, true)
			draw_rect(Rect2(c.x - 2.0, c.y - 1.0, 4.0, 2.0), w, true)
		_:
			draw_circle(c, 6.0, col)


func ColOr(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, a)


func _attack_icon(c: Vector2, col: Color) -> void:
	# diagonal sword
	var a := c + Vector2(-9, 9)
	var b := c + Vector2(8, -8)
	draw_line(a, b, Color(0.06, 0.08, 0.14, 0.9), 5.5)
	draw_line(a, b, col, 3.5)
	draw_line(a + Vector2(1, -1), b + Vector2(-2, 2), Color(1, 1, 1, 0.85), 1.2)
	# cross guard
	draw_line(c + Vector2(-7, 1), c + Vector2(-1, 7), Data.GOLD.darkened(0.25), 4.0)
	draw_line(c + Vector2(-7, 1), c + Vector2(-1, 7), Data.GOLD, 2.2)
	# pommel
	draw_rect(Rect2(c.x - 11.0, c.y + 7.0, 4.0, 4.0), Data.GOLD.darkened(0.3), true)


# ===========================================================================
# PLAYING HUD
# ===========================================================================
func _draw_play_hud(vp: Vector2, l: Dictionary, live: bool) -> void:
	var p = game.player
	if p == null:
		return
	_draw_minimap(Vector2(4.0, 4.0))
	_draw_score(vp)
	_draw_gold(vp, p)
	_draw_hero_card(Vector2(4.0, 38.0), p)
	if live:
		_draw_messages(vp)
		_draw_vignette(vp, p)
		_draw_joystick(vp, l)
	_draw_skill_buttons(l, p, live)
	_draw_attack_button(l, p, live)
	_draw_pause_button(l, live)
	if live and not p.alive:
		_draw_respawn(vp, p)
	if live and game.time < 7.0 and p.alive:
		var a: float = clampf((7.0 - game.time) / 1.5, 0.0, 1.0)
		var tc := ColOr(Data.UI_TEXT, a)
		Art.text(self, "LEFT: MOVE   RIGHT: DRAG SKILLS TO AIM", Vector2(vp.x * 0.5, vp.y - 14.0), tc, 1, 1, true)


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


func _draw_minimap(pos: Vector2) -> void:
	var w: float = 136.0
	var h: float = 24.0
	Art.panel(self, Rect2(pos.x, pos.y, w, h))
	var x0: float = pos.x + 4.0
	var y0: float = pos.y + 3.0
	var mw: float = w - 8.0
	var mh: float = h - 6.0
	# background
	draw_rect(Rect2(x0, y0, mw, mh), Color(0.09, 0.2, 0.14, 0.95), true)
	# river
	var rx: float = x0 + mw * (958.0 / 1920.0)
	draw_rect(Rect2(round(rx) - 1.0, y0, 3.0, mh), Color(0.2, 0.48, 0.82, 0.75), true)
	# lane
	var pts := PackedVector2Array()
	for pt in Data.LANE_POINTS:
		pts.append(Vector2(x0 + pt.x / 1920.0 * mw, y0 + pt.y / 360.0 * mh))
	draw_polyline(pts, Color(0.78, 0.68, 0.44, 0.85), 3.0)
	# fountains
	for f in Data.FOUNTAINS:
		draw_rect(Rect2(x0 + f.x / 1920.0 * mw - 1.0, y0 + f.y / 360.0 * mh - 1.0, 3.0, 3.0), Color(0.45, 0.85, 1.0, 0.8), true)
	# structures
	for s in game.structures:
		if not s.alive:
			continue
		var sp := Vector2(x0 + s.pos.x / 1920.0 * mw, y0 + s.pos.y / 360.0 * mh)
		var sz: float = 5.0 if s.cls == "core" else 4.0
		draw_rect(Rect2(round(sp.x - sz * 0.5) - 1.0, round(sp.y - sz * 0.5) - 1.0, sz + 2.0, sz + 2.0), Data.UI_BORDER_DARK, true)
		var sc: Color = Data.TEAM_COLOR[s.team] if s.vulnerable else Color(0.55, 0.58, 0.66)
		draw_rect(Rect2(round(sp.x - sz * 0.5), round(sp.y - sz * 0.5), sz, sz), sc, true)
	# minions
	for m in game.minions:
		if not m.alive:
			continue
		var mp := Vector2(x0 + m.pos.x / 1920.0 * mw, y0 + m.pos.y / 360.0 * mh)
		var mc: Color = Data.TEAM_COLOR[m.team].lightened(0.25)
		draw_rect(Rect2(round(mp.x), round(mp.y), 1.0, 1.0), mc, true)
	# heroes
	for hh in game.heroes:
		if not hh.alive:
			continue
		var hp := Vector2(x0 + hh.pos.x / 1920.0 * mw, y0 + hh.pos.y / 360.0 * mh)
		if hh.is_player:
			var pulse: float = 0.6 + 0.4 * sin(game.menu_t * 8.0)
			_ring(hp, 3.6 + pulse, 1.0, ColOr(Data.GOLD, 0.5 + 0.4 * pulse), 10)
			draw_rect(Rect2(round(hp.x) - 1.0, round(hp.y) - 1.0, 3.0, 3.0), Data.GOLD, true)
		else:
			draw_rect(Rect2(round(hp.x) - 1.0, round(hp.y) - 1.0, 2.0, 2.0), Data.TEAM_COLOR[hh.team].lightened(0.35), true)
	# camera view rect
	var vp: Vector2 = game._vp()
	var vr := Rect2(x0 + (game.cam_pos.x - vp.x * 0.5) / 1920.0 * mw, y0 + maxf(0.0, game.cam_pos.y - vp.y * 0.5) / 360.0 * mh, vp.x / 1920.0 * mw, minf(1.0, vp.y / 360.0) * mh)
	vr.position.x = clampf(vr.position.x, x0, x0 + mw)
	vr.size.x = minf(vr.size.x, x0 + mw - vr.position.x)
	draw_rect(vr, Color(1, 1, 1, 0.3), false, 1.0)


func _draw_score(vp: Vector2) -> void:
	var w: float = 120.0
	var x: float = round(vp.x * 0.5 - w * 0.5)
	Art.panel(self, Rect2(x, 4.0, w, 30.0))
	Art.text(self, _fmt_time(game.time), Vector2(vp.x * 0.5, 7.0), Data.UI_TEXT, 1, 1, true)
	var y: float = 19.0
	Art.text(self, "BLUE", Vector2(x + 7.0, y), Data.TEAM_LIGHT[0], 1, 0, true)
	Art.text(self, "RED", Vector2(x + w - 7.0, y), Data.TEAM_LIGHT[1], 1, 2, true)
	Art.text(self, "%d  VS  %d" % [int(game.team_kills[0]), int(game.team_kills[1])], Vector2(vp.x * 0.5, y), Data.GOLD, 1, 1, true)


func _draw_gold(vp: Vector2, p) -> void:
	var w: float = 88.0
	var x: float = vp.x - 4.0 - w
	Art.panel(self, Rect2(x, 4.0, w, 30.0))
	Art.coin(self, Vector2(x + 11.0, 11.0))
	Art.text(self, str(int(p.gold)), Vector2(x + w - 6.0, 6.0), Data.GOLD, 1, 2, true)
	Art.text(self, "KDA %d/%d/%d" % [int(p.kills), int(p.deaths), int(p.assists)], Vector2(x + 6.0, 19.0), Data.UI_DIM, 1, 0, true)


func _draw_hero_card(pos: Vector2, p) -> void:
	var w: float = 136.0
	var h: float = 40.0
	Art.panel(self, Rect2(pos.x, pos.y, w, h))
	# portrait
	draw_rect(Rect2(pos.x + 5.0, pos.y + 5.0, 26.0, 26.0), Color(0.07, 0.11, 0.18, 1.0), true)
	draw_rect(Rect2(pos.x + 5.0, pos.y + 5.0, 26.0, 26.0), Color(0.3, 0.38, 0.5, 0.9), false, 1.0)
	_hero_portrait(pos + Vector2(6.0, 6.0), p.kind, 1, 0)
	var hd: Dictionary = Data.HEROES[p.kind]
	var tx: float = pos.x + 35.0
	var tr: float = pos.x + w - 6.0
	Art.text(self, hd.name, Vector2(tx, pos.y + 4.0), Data.TEAM_LIGHT[0], 1, 0, true)
	Art.text(self, "LV %d" % int(p.level), Vector2(tr, pos.y + 4.0), Data.GOLD, 1, 2, true)
	# hp bar
	var bw: float = tr - tx
	var frac: float = clampf(float(p.hp) / float(p.max_hp), 0.0, 1.0)
	var bar_r := Rect2(tx, pos.y + 13.0, bw, 6.0)
	Art.bar(self, bar_r, frac, Data.HP_GREEN if frac > 0.3 else Data.HP_RED)
	if p.shield > 0.0:
		var sf: float = clampf(float(p.shield) / float(p.max_hp), 0.0, 1.0 - frac)
		if sf > 0.0:
			draw_rect(Rect2(tx + round(bw * frac), pos.y + 13.0, maxf(1.0, round(bw * sf)), 6.0), ColOr(Data.SHIELD, 0.9), true)
	Art.text(self, "HP %d/%d" % [int(ceil(float(p.hp))), int(p.max_hp)], Vector2(tx, pos.y + 21.0), Data.UI_TEXT, 1, 0, true)
	Art.text(self, "%d%%" % int(round(100.0 * float(p.hp) / float(p.max_hp))), Vector2(tr, pos.y + 21.0), Data.UI_DIM, 1, 2, true)
	# xp bar
	var xp_need: float = Data.xp_needed(int(p.level)) if int(p.level) < Data.MAX_LEVEL else 1.0
	var xf: float = clampf(float(p.xp) / xp_need, 0.0, 1.0)
	Art.bar(self, Rect2(tx, pos.y + 31.0, bw, 3.0), xf, Data.XP_COLOR)


func _draw_messages(vp: Vector2) -> void:
	var y: float = 34.0
	var i: int = 0
	for m in game.messages:
		var a: float = 1.0
		if float(m.t) < 0.15:
			a = float(m.t) / 0.15
		elif float(m.t) > float(m.dur) - 0.4:
			a = maxf(0.0, (float(m.dur) - float(m.t)) / 0.4)
		var s: String = m.text
		var tw: float = float(Art.text_width(s, 1))
		var c: Color = ColOr(m.color, a)
		draw_rect(Rect2(round(vp.x * 0.5 - tw * 0.5) - 5.0, y - 2.0 + float(i) * 11.0, tw + 10.0, 11.0), Color(0.03, 0.06, 0.11, 0.62 * a), true)
		Art.text(self, s, Vector2(vp.x * 0.5, y + float(i) * 11.0), c, 1, 1, true)
		y = 34.0
		i += 1


func _draw_joystick(vp: Vector2, l: Dictionary) -> void:
	var p = game.player
	if p == null or not p.alive:
		return
	if game.joy_active:
		var oc: Vector2 = game.joy_origin
		_ellipse_fill(oc, 34.0, 34.0, ColOr(Data.UI_BG, 0.45))
		_dashed_ring(oc, 34.0, ColOr(Data.UI_TEXT, 0.55), 1.5, 20, 0.55, 0.0)
		for i in range(4):
			var a: float = float(i) * PI * 0.5
			var d: Vector2 = Vector2(cos(a), sin(a))
			draw_line(oc + d * 26.0, oc + d * 31.0, ColOr(Data.UI_TEXT, 0.45), 1.5)
		var knob: Vector2 = oc + game.joy_vec * 34.0
		_ellipse_fill(knob, 14.0, 14.0, Color(0.05, 0.08, 0.14, 0.55))
		_ellipse_fill(knob, 12.0, 12.0, Color(0.78, 0.88, 1.0, 0.72))
		_ring(knob, 12.0, 1.5, Color(1, 1, 1, 0.85), 18)
		draw_circle(knob, 3.0, ColOr(Data.TEAM_COLOR[0], 0.9))
	else:
		var hc := Vector2(56.0, vp.y - 48.0)
		_dashed_ring(hc, 30.0, ColOr(Data.UI_TEXT, 0.3), 1.5, 16, 0.45, game.menu_t * 0.05)
		_ellipse_fill(hc, 11.0, 11.0, ColOr(Data.UI_TEXT, 0.14))
		_ring(hc, 11.0, 1.0, ColOr(Data.UI_TEXT, 0.34), 14)
		for i in range(4):
			var a2: float = float(i) * PI * 0.5
			var d2: Vector2 = Vector2(cos(a2), sin(a2))
			draw_colored_polygon(PackedVector2Array([hc + d2 * 24.0, hc + d2 * 20.0 + Vector2(-d2.y, d2.x) * 3.0, hc + d2 * 20.0 - Vector2(-d2.y, d2.x) * 3.0]), ColOr(Data.UI_TEXT, 0.32))


func _draw_skill_buttons(l: Dictionary, p, live: bool) -> void:
	var skills: Array = Data.HEROES[p.kind].skills
	var pts: Array = l.skills
	var sr: float = float(l.skill_r)
	for k in range(3):
		var c: Vector2 = pts[k]
		var sk: Dictionary = skills[k]
		var col: Color = sk.color
		var on_cd: bool = float(p.cd[k]) > 0.0
		var aiming: bool = game.aim_skill == k
		# base
		_ellipse_fill(c, sr + 3.0, sr + 3.0, Color(0.03, 0.05, 0.09, 0.6))
		_ellipse_fill(c, sr, sr, Color(0.08, 0.12, 0.2, 0.94 if live else 0.7))
		_ring(c, sr - 1.0, 2.0, ColOr(col, 0.75 if not on_cd else 0.3), 24)
		_ring(c, sr, 2.0, Data.UI_BORDER if live else ColOr(Data.UI_BORDER, 0.5), 24)
		# icon / cooldown
		if not on_cd:
			_ellipse_fill(c, sr - 5.0, sr - 5.0, ColOr(col, 0.2), 18)
			_skill_icon(c, sk.type, col)
		else:
			_ellipse_fill(c, sr - 3.0, sr - 3.0, Color(0.03, 0.05, 0.09, 0.6), 18)
			var cd_max: float = float(sk.cd)
			var frac: float = clampf(float(p.cd[k]) / cd_max, 0.0, 1.0)
			# remaining-time wedge (clockwise from top)
			var pts_w := PackedVector2Array([c])
			var n: int = 18
			for i in range(n + 1):
				var a: float = -PI * 0.5 + TAU * frac * float(i) / float(n)
				pts_w.append(c + Vector2(cos(a), sin(a)) * (sr - 4.0))
			draw_colored_polygon(pts_w, ColOr(col, 0.32))
			var remain: float = ceil(float(p.cd[k]))
			Art.text(self, str(int(remain)), Vector2(c.x, c.y - 4.0), Data.UI_TEXT, 2 if remain < 10.0 else 1, 1, true)
		# key label
		var kb := Rect2(c.x - sr + 1.0, c.y - sr - 3.0, 8.0, 9.0)
		draw_rect(kb, Color(0.03, 0.05, 0.09, 0.85), true)
		Art.text(self, str(k + 1), Vector2(kb.position.x + 2.0, kb.position.y + 1.0), Data.UI_DIM, 1, 0, false)
		if aiming:
			var pulse: float = 0.5 + 0.5 * sin(game.menu_t * 10.0)
			_ring(c, sr + 2.0, 2.5, Data.GOLD, 24)
			_ring(c, sr + 5.0 + pulse * 1.5, 1.0, ColOr(Data.GOLD, 0.4 + 0.3 * pulse), 24)
		if float(game.skill_flash[k]) > 0.0:
			_ring(c, sr + 1.0, 3.0, ColOr(Data.DANGER, 0.9), 24)


func _draw_attack_button(l: Dictionary, p, live: bool) -> void:
	var c: Vector2 = l.atk
	var ar: float = float(l.atk_r)
	var focus: bool = int(p.target_mode) == 1
	_ellipse_fill(c, ar + 3.0, ar + 3.0, Color(0.03, 0.05, 0.09, 0.6))
	_ellipse_fill(c, ar, ar, Color(0.09, 0.13, 0.22, 0.95 if live else 0.7))
	_ellipse_fill(c, ar - 6.0, ar - 6.0, ColOr(Data.GOLD, 0.16) if focus else ColOr(Data.TEAM_COLOR[0], 0.12))
	_ring(c, ar, 2.5, Data.GOLD if focus else Data.UI_BORDER, 28)
	if focus:
		var pulse: float = 0.5 + 0.5 * sin(game.menu_t * 9.0)
		_ring(c, ar + 3.0 + pulse * 1.5, 1.5, ColOr(Data.GOLD, 0.45 + 0.35 * pulse), 28)
	_attack_icon(c, Data.GOLD if focus else Color(0.86, 0.92, 1.0))
	if float(game.atk_flash) > 0.0:
		_ring(c, ar + 1.0, 3.0, ColOr(Data.GOLD, 0.95), 28)
	var label: String = "FOCUS" if focus else "AUTO"
	Art.text(self, label, Vector2(c.x, c.y + ar + 2.0), Data.GOLD if focus else Data.UI_DIM, 1, 1, true)


func _draw_pause_button(l: Dictionary, live: bool) -> void:
	var r: Rect2 = l.pause
	Art.panel(self, r)
	var cx: float = r.position.x + r.size.x * 0.5
	var cy: float = r.position.y + r.size.y * 0.5
	draw_rect(Rect2(cx - 5.0, cy - 6.0, 3.0, 12.0), Data.UI_TEXT, true)
	draw_rect(Rect2(cx + 2.0, cy - 6.0, 3.0, 12.0), Data.UI_TEXT, true)
	if live and game.aim_skill >= 0 and game.player != null and game.player.alive:
		# drag guide line from the held button to the finger
		var sk: Dictionary = Data.HEROES[game.player.kind].skills[game.aim_skill]
		var bpos: Vector2 = game.aim_btn_pos
		var tip: Vector2 = bpos + game.aim_vec.limit_length(72.0)
		var col: Color = sk.color
		col.a = 0.75
		draw_line(bpos, tip, col, 2.0)
		draw_circle(tip, 5.0, ColOr(Data.UI_BORDER_DARK, 0.8))
		draw_arc(tip, 5.0, 0, TAU, 14, col, 2.0)
		var dir: Vector2 = Vector2.ZERO
		if game.aim_vec.length() > 3.0:
			dir = game.aim_vec.normalized()
		if dir != Vector2.ZERO:
			var perp := Vector2(-dir.y, dir.x)
			draw_colored_polygon(PackedVector2Array([tip + dir * 5.0, tip + dir * 1.0 + perp * 4.0, tip + dir * 1.0 - perp * 4.0]), col)
		Art.text(self, sk.name, Vector2(game._vp().x * 0.5, game._vp().y - 26.0), sk.color.lightened(0.3), 1, 1, true)


func _draw_respawn(vp: Vector2, p) -> void:
	var w: float = 150.0
	var h: float = 40.0
	var x: float = round(vp.x * 0.5 - w * 0.5)
	var y: float = round(vp.y * 0.36 - h * 0.5)
	Art.panel(self, Rect2(x, y, w, h))
	var rtxt: String = "RESPAWNING IN %d.%dS" % [int(maxf(0.0, float(p.respawn_t))), int(fmod(maxf(0.0, float(p.respawn_t)) * 10.0, 10.0))]
	Art.text(self, rtxt, Vector2(vp.x * 0.5, y + 7.0), Data.UI_TEXT, 1, 1, true)
	var total: float = Data.respawn_time(int(p.level))
	var frac: float = clampf(1.0 - float(p.respawn_t) / total, 0.0, 1.0)
	Art.bar(self, Rect2(x + 14.0, y + 22.0, w - 28.0, 6.0), frac, Data.TEAM_COLOR[0])
	Art.text(self, "LEVEL %d" % int(p.level), Vector2(vp.x * 0.5, y + 31.0 - 1.0), Data.UI_DIM, 1, 1, true)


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
	Art.text(self, "PIXEL ART 1-LANE MOBA PROTOTYPE", Vector2(cx, 46.0), Data.GOLD, 1, 1, true)
	# hero cards
	var cw: float = 100.0
	var chh: float = 86.0
	var gap: float = 8.0
	var total: float = cw * 3.0 + gap * 2.0
	var x0: float = round(cx - total * 0.5)
	var y0: float = 63.0
	var kinds := ["bramble", "ember", "tide"]
	for i in range(3):
		var kind: String = kinds[i]
		var hd: Dictionary = Data.HEROES[kind]
		var x: float = x0 + float(i) * (cw + gap)
		var r := Rect2(x, y0, cw, chh)
		var is_sel: bool = kind == "bramble"
		draw_rect(r.grow(2.0), Data.UI_BORDER_DARK, true)
		draw_rect(r.grow(1.0), Data.GOLD if is_sel else Data.UI_BORDER, true)
		draw_rect(r, Data.UI_BG, true)
		draw_rect(Rect2(x + 1.0, y0 + 1.0, cw - 2.0, 13.0), ColOr(hd.color, 0.24), true)
		draw_rect(Rect2(x + 1.0, y0 + 14.0, cw - 2.0, chh - 15.0), Color(0.08, 0.14, 0.2, 0.9), true)
		Art.text(self, hd.name, Vector2(x + 5.0, y0 + 4.0), Data.TEAM_LIGHT[0] if is_sel else Data.UI_TEXT, 1, 0, true)
		# portrait 2x centered
		var px: float = x + round((cw - 48.0) * 0.5)
		draw_rect(Rect2(px - 2.0, y0 + 21.0, 52.0, 50.0), Color(0.04, 0.08, 0.12, 0.85), true)
		draw_rect(Rect2(px - 2.0, y0 + 21.0, 52.0, 50.0), ColOr(hd.color, 0.5), false, 1.0)
		_hero_portrait(Vector2(px, y0 + 22.0), kind, 2, 0)
		# skill type pips (left column)
		for k in range(3):
			var col: Color = hd.skills[k].color
			var pc := Vector2(x + 7.0, y0 + 25.0 + float(k) * 11.0)
			draw_rect(Rect2(pc.x - 1.0, pc.y - 1.0, 8.0, 8.0), Data.UI_BORDER_DARK, true)
			draw_rect(Rect2(pc.x, pc.y, 6.0, 6.0), col, true)
		Art.text(self, hd.title, Vector2(x + cw * 0.5, y0 + 74.0), ColOr(hd.color.lightened(0.15), 1.0), 1, 1, true)
		if is_sel:
			# "YOU" tag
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
	Art.text(self, "WASD/ARROWS MOVE   1 2 3 SKILLS   SPACE FOCUS   P PAUSE", Vector2(cx, sy + 9.0), Data.UI_TEXT, 1, 1, true)
	Art.text(self, "TOUCH: LEFT STICK MOVE - DRAG SKILL TO AIM - TAP ATK BUTTON", Vector2(cx, sy + 21.0), Data.UI_DIM, 1, 1, true)
	Art.text(self, "F3: DEBUG OVERLAY   -   OFFLINE PROTOTYPE", Vector2(cx, sy + 32.0), ColOr(Data.UI_DIM, 0.7), 1, 1, true)


func _draw_pause(vp: Vector2, l: Dictionary) -> void:
	draw_rect(Rect2(0, 0, vp.x, vp.y), Color(0.02, 0.04, 0.08, 0.62), true)
	var pw: float = 176.0
	var ph: float = 132.0
	var px: float = round(vp.x * 0.5 - pw * 0.5)
	var py: float = round(vp.y * 0.5 - 66.0)
	Art.panel(self, Rect2(px, py, pw, ph))
	draw_rect(Rect2(px + 6.0, py + 5.0, pw - 12.0, 21.0), ColOr(Data.GOLD, 0.12), true)
	Art.text(self, "PAUSED", Vector2(vp.x * 0.5, py + 10.0), Data.GOLD, 2, 1, true)
	_button(l.resume as Rect2, "RESUME", true, true, 2)
	_button(l.restart as Rect2, "RESTART", false, true, 1)
	Art.text(self, "P / ESC: RESUME   R: RESTART   F3: DEBUG", Vector2(vp.x * 0.5, py + ph + 8.0), Data.UI_DIM, 1, 1, true)


func _draw_end(vp: Vector2, l: Dictionary) -> void:
	draw_rect(Rect2(0, 0, vp.x, vp.y), Color(0.02, 0.04, 0.08, 0.64), true)
	var cx: float = vp.x * 0.5
	var p = game.player
	var won: bool = game.winner == Data.BLUE
	var title: String = "VICTORY" if won else "DEFEAT"
	var tcol: Color = Data.GOLD if won else Data.DANGER
	Art.text(self, title, Vector2(cx + 2.0, 20.0 + 2.0), Color(0.02, 0.05, 0.08, 0.9), 3, 1, false)
	Art.text(self, title, Vector2(cx, 20.0), tcol, 3, 1, false)
	var sub: String = "THE RED CORE HAS FALLEN" if won else "THE BLUE CORE HAS FALLEN"
	Art.text(self, sub, Vector2(cx, 44.0), Data.TEAM_LIGHT[1] if won else Data.TEAM_LIGHT[0], 1, 1, true)
	# stats panel
	var pw: float = 186.0
	var ph: float = 86.0
	var px: float = round(cx - pw * 0.5)
	var py: float = 58.0
	Art.panel(self, Rect2(px, py, pw, ph))
	Art.text(self, "MATCH TIME  %s" % _fmt_time(game.time), Vector2(cx, py + 7.0), Data.UI_TEXT, 1, 1, true)
	Art.text(self, "BLUE %d  -  %d RED" % [int(game.team_kills[0]), int(game.team_kills[1])], Vector2(cx, py + 19.0), Data.UI_DIM, 1, 1, true)
	draw_rect(Rect2(px + 12.0, py + 29.0, pw - 24.0, 1.0), ColOr(Data.UI_BORDER, 0.4), true)
	if p != null:
		_hero_portrait(Vector2(px + 14.0, py + 34.0), p.kind, 1, 0)
		Art.text(self, "%s  LV %d" % [Data.HEROES[p.kind].name, int(p.level)], Vector2(px + 42.0, py + 35.0), Data.UI_TEXT, 1, 0, true)
		Art.text(self, "K / D / A   %d / %d / %d" % [int(p.kills), int(p.deaths), int(p.assists)], Vector2(px + 42.0, py + 46.0), Data.UI_DIM, 1, 0, true)
		Art.coin(self, Vector2(px + 48.0, py + 65.0))
		Art.text(self, "%d GOLD" % int(p.gold), Vector2(px + 56.0, py + 62.0), Data.GOLD, 1, 0, true)
		Art.text(self, String(Data.HEROES[p.kind].title), Vector2(px + pw - 14.0, py + 62.0), ColOr(Data.HEROES[p.kind].color.lightened(0.15), 1.0), 1, 2, true)
	# score summary of bots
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
	lines.append("TIME %.1f WAVE %d NEXT %.1f VP %dX%d" % [game.time, game.wave_index, maxf(0.0, game.wave_timer), int(vp.x), int(vp.y)])
	lines.append("CAM %.0f,%.0f HEROES %d MIN %d FX %d" % [game.cam_pos.x, game.cam_pos.y, game.heroes.size(), game.minions.size(), game.projectiles.size() + game.fx.size()])
	if p != null:
		lines.append("P %s %.0f,%.0f LV%d HP%d%% T%d %s" % [p.kind.to_upper(), p.pos.x, p.pos.y, int(p.level), int(round(100.0 * float(p.hp) / float(p.max_hp))), int(p.target_mode), "DEAD" if not p.alive else str(p.ai_state).to_upper()])
	for team in range(2):
		var s: String = "B " if team == 0 else "R "
		for h in game.heroes:
			if h.team != team:
				continue
			var tag: String = h.kind.substr(0, 3).to_upper()
			if h.is_player:
				tag = "YOU"
			if h.alive:
				s += "%s %s %d%%  " % [tag, str(h.ai_state).to_upper(), int(round(100.0 * float(h.hp) / float(h.max_hp)))]
			else:
				s += "%s DEAD %.0f  " % [tag, maxf(0.0, float(h.respawn_t))]
		lines.append(s.strip_edges())
	lines.append("KILLS %d-%d  AUTOPLAY %s  VIEW %s" % [int(game.team_kills[0]), int(game.team_kills[1]), "ON" if game.debug_autoplay else "OFF", "FOCUS" if (p != null and int(p.target_mode) == 1) else "AUTO"])
	var w: float = 190.0
	var h: float = float(lines.size()) * 10.0 + 8.0
	var x: float = 4.0
	var y: float = 84.0
	draw_rect(Rect2(x, y, w, h), Color(0.02, 0.04, 0.07, 0.8), true)
	draw_rect(Rect2(x, y, w, h), ColOr(Data.GOLD, 0.6), false, 1.0)
	for i in range(lines.size()):
		Art.text(self, lines[i], Vector2(x + 4.0, y + 4.0 + float(i) * 10.0), Color(0.8, 0.98, 0.8), 1, 0, false)
