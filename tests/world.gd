extends SceneTree
## Headless tests for the v2 square world: 2D follow camera, 2208x2208
## walkability (grass, river band, boss pools, three stone bridges), movement,
## joystick bridge crossing and the basic-attack range circle.
## Run with:
##   godot --headless --path . --script res://tests/world.gd

const DT := 1.0 / 30.0
const STAGE := Vector2(700.0, 1400.0)
const SQ2 := 0.7071067811865476

var _fail := 0
var g
var l: Dictionary


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	root.size = Vector2i(960, 540)
	await process_frame
	var scene: PackedScene = load("res://main.tscn")
	g = scene.instantiate()
	root.add_child(g)
	await process_frame
	g.set_process(false)
	l = g.Data.hud_layout(g._vp())
	_test_menu_camera()
	_test_walkability()
	_test_move_entity()
	_test_play_camera()
	_test_joystick_walk()
	_test_attack_range_circle()
	print("WORLD RESULT: %s (%d failures)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	quit(0 if _fail == 0 else 1)


# ===========================================================================
# harness helpers
# ===========================================================================
func _check(cond: bool, label: String) -> void:
	if cond:
		return
	_fail += 1
	print("  FAIL: ", label)


func _near(a: float, b: float, eps: float = 0.001) -> bool:
	return absf(a - b) <= eps


func _tap(pos: Vector2, idx: int = 0) -> void:
	g._touch_down(idx, pos)
	g._touch_up(idx, pos)


func _key(code: int, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = pressed
	g._input(ev)


func _press(code: int) -> void:
	_key(code, true)
	_key(code, false)


func _step(seconds: float) -> void:
	var n: int = int(round(seconds / DT))
	for i in range(n):
		g._process(DT)


## Fresh manual match: no waves, bots parked in their fountains and frozen,
## player staged on open grass with all skills learned (for aim paths).
func _scenario() -> void:
	g.start_match()
	g.set_process(false)
	g.wave_timer = 1e9
	g.minions.clear()
	g.projectiles.clear()
	g.zones.clear()
	g.fx.clear()
	g.ftexts.clear()
	g.messages.clear()
	g.mouse_active = false
	g.mouse_pos = Vector2.ZERO
	g.debug_autoplay = false
	g.debug_freeze_bots = true
	g.auto_level = false
	for i in range(1, g.heroes.size()):
		var h = g.heroes[i]
		h.alive = true
		h.kind = str(h.kind)
		h.hp = float(h.max_hp)
		h.cd = [0.0, 0.0, 0.0]
		h.atk_cd = 1e9
		h.ai_skill_wait = 1e9
		h.ai_state = "lane"
		h.target = null
		h.shield = 0.0
		h.shield_t = 0.0
		h.slow_t = 0.0
		h.slow_amt = 0.0
		h.move = Vector2.ZERO
		h.moving = false
		var side: float = -40.0 if int(h.team) == 0 else 40.0
		h.pos = h.fountain + Vector2(side, -18.0 + float(i) * 7.0)
	g._update_vulnerability()
	var p = g.player
	p.kind = "bramble"
	p.alive = true
	p.max_hp = g.Data.hero_max_hp("bramble", 1)
	p.hp = p.max_hp
	p.pos = STAGE
	p.facing = Vector2(1.0, 0.0)
	p.face_sign = 1
	p.cd = [0.0, 0.0, 0.0]
	p.ranks = [1, 1, 1]
	p.skill_points = 0
	p.atk_cd = 0.0
	p.attack_pref = 0
	p.move = Vector2.ZERO
	p.moving = false
	p.slow_t = 0.0
	p.slow_amt = 0.0
	p.hit_flash_t = 0.0
	g.cam_pos = g._camera_target()
	g._update_camera(0.0)


# ===========================================================================
# camera: menu showcase pan vs. free 2D follow camera
# ===========================================================================
func _test_menu_camera() -> void:
	_check(g.state == g.State.MENU, "fresh instance starts in MENU")
	var vp: Vector2 = g._vp()
	_check(_near(vp.x, 480.0) and _near(vp.y, 270.0), "logical viewport is 480x270")
	g.menu_t = 0.0
	var t0: Vector2 = g._camera_target()
	g.menu_t = 2.5
	var t1: Vector2 = g._camera_target()
	_check(not t0.is_equal_approx(t1), "menu camera still sways horizontally and vertically")
	# menu pan showcases the blue half of the square map around (560, 1620)
	var xs := {}
	var ys := {}
	var in_band: bool = true
	for i in range(80):
		g.menu_t = float(i) * 1.37
		var mt: Vector2 = g._camera_target()
		xs[int(round(mt.x * 10.0))] = true
		ys[int(round(mt.y * 10.0))] = true
		if absf(mt.x - 560.0) > 161.0 or absf(mt.y - 1620.0) > 131.0:
			in_band = false
		if mt.x < vp.x * 0.5 or mt.x > g.Data.WORLD.x - vp.x * 0.5 or mt.y < vp.y * 0.5 or mt.y > g.Data.WORLD.y - vp.y * 0.5:
			in_band = false
	_check(in_band, "menu pan stays inside the blue-half showcase band and world clamp")
	_check(xs.size() > 1 and ys.size() > 1, "menu pan varies in both axes over time")
	g.menu_t = 1.0
	g._update_camera(0.1)
	_check(_near(float(g.shake), 0.0), "menu keeps camera shake at zero")
	_check(g.cam.position == g.cam_pos.round(), "menu camera sits on its rounded target")


func _test_play_camera() -> void:
	_scenario()
	var D = g.Data
	var p = g.player
	var vp: Vector2 = g._vp()
	# inside the interior the 2D camera centres on the player
	for pt in [STAGE, Vector2(300.0, 300.0), Vector2(1900.0, 1800.0)]:
		p.pos = pt
		var tgt: Vector2 = g._camera_target()
		_check(tgt.distance_to(pt) <= 0.01, "camera target follows the player at %s (got %s)" % [str(pt), str(tgt)])
	# clamped to the world bounds by half a viewport
	p.pos = Vector2(100.0, 100.0)
	var tgt: Vector2 = g._camera_target()
	_check(_near(tgt.x, vp.x * 0.5) and _near(tgt.y, vp.y * 0.5), "camera clamps to the top-left half-viewport (got %s)" % str(tgt))
	p.pos = Vector2(2150.0, 2150.0)
	tgt = g._camera_target()
	_check(_near(tgt.x, D.WORLD.x - vp.x * 0.5) and _near(tgt.y, D.WORLD.y - vp.y * 0.5), "camera clamps to the bottom-right world edge (got %s)" % str(tgt))
	# walking with the joystick: free 2D follow, no shake
	p.pos = STAGE
	g.cam_pos = g._camera_target()
	g._update_camera(0.0)
	var joy_c: Vector2 = l.joy
	g.joy_active = true
	g.joy_touch = 0
	g._touch_move(0, joy_c + Vector2(10.0, -23.0))
	var cam_x0: float = float(g.cam.position.x)
	var cam_y0: float = float(g.cam.position.y)
	var shake_bad: bool = false
	for i in range(45):
		g._process(DT)
		if not _near(float(g.shake), 0.0):
			shake_bad = true
	_check(p.pos.x > STAGE.x + 40.0 and p.pos.y < STAGE.y - 40.0, "joystick walks the hero up-right on the 2D map (pos %s)" % str(p.pos))
	_check(g._is_walkable(p.pos, float(p.radius)), "hero on open grass stands on walkable ground")
	_check(float(g.cam.position.x) > cam_x0 + 10.0 and float(g.cam.position.y) < cam_y0 - 10.0, "camera follows the hero in both axes (dx=%.1f dy=%.1f)" % [float(g.cam.position.x) - cam_x0, float(g.cam.position.y) - cam_y0])
	_check(g.cam_pos.distance_to(g._camera_target()) < 24.0, "smoothed camera settles toward the player (dist %.1f)" % g.cam_pos.distance_to(g._camera_target()))
	_check(not shake_bad, "walking never raises camera shake (shake %.3f)" % float(g.shake))
	g._touch_up(0, joy_c)
	_check(not g.joy_active, "releasing the joystick ends the drag")
	# dead player: camera target stays where the player fell
	_scenario()
	p = g.player
	p.pos = Vector2(700.0, 1300.0)
	g._kill_entity(p, g.heroes[3])
	_check(not p.alive, "player died for the camera check")
	tgt = g._camera_target()
	_check(_near(tgt.x, 700.0) and _near(tgt.y, 1300.0), "camera target stays on the fallen player (got %s)" % str(tgt))
	# combat shake still offsets the camera and then settles
	_scenario()
	p = g.player
	p.pos = STAGE
	g.cam_pos = g._camera_target()
	g._update_camera(0.0)
	g.shake = 3.0
	g.time = 0.1
	g._update_camera(DT)
	_check(g.cam.position.distance_to(g.cam_pos.round()) >= 1.0, "combat shake still offsets the camera")
	for i in range(20):
		g._update_camera(DT)
	_check(_near(float(g.shake), 0.0) and g.cam.position == g.cam_pos.round(), "combat shake decays and the camera settles")


# ===========================================================================
# walkability: open grass, border clamp, river band, boss pools, 3 bridges
# ===========================================================================
func _test_walkability() -> void:
	var D = g.Data
	_check(_near(D.WALK_X_MIN, 92.0) and _near(D.WALK_X_MAX, 2116.0) and _near(D.WALK_Y_MIN, 92.0) and _near(D.WALK_Y_MAX, 2116.0), "walkable square is 92..2116 on both axes")
	# world bounds inset by the unit radius
	for r in [7.0, 8.0]:
		_check(g._is_walkable(Vector2(D.WALK_X_MIN + r + 1.0, 1500.0), r), "inside left bound walkable r=%.0f" % r)
		_check(not g._is_walkable(Vector2(D.WALK_X_MIN + r - 0.5, 1500.0), r), "outside left bound blocked r=%.0f" % r)
		_check(g._is_walkable(Vector2(D.WALK_X_MAX - r - 1.0, 1500.0), r), "inside right bound walkable r=%.0f" % r)
		_check(not g._is_walkable(Vector2(D.WALK_X_MAX - r + 0.5, 1500.0), r), "outside right bound blocked r=%.0f" % r)
		_check(g._is_walkable(Vector2(1500.0, D.WALK_Y_MIN + r + 1.0), r), "inside top bound walkable r=%.0f" % r)
		_check(not g._is_walkable(Vector2(1500.0, D.WALK_Y_MIN + r - 0.5), r), "outside top bound blocked r=%.0f" % r)
		_check(g._is_walkable(Vector2(1500.0, D.WALK_Y_MAX - r - 1.0), r), "inside bottom bound walkable r=%.0f" % r)
		_check(not g._is_walkable(Vector2(1500.0, D.WALK_Y_MAX - r + 0.5), r), "outside bottom bound blocked r=%.0f" % r)
	# open grass away from lanes, river and plazas is walkable
	for p in [Vector2(1500.0, 1700.0), Vector2(1700.0, 1620.0), Vector2(500.0, 900.0), Vector2(900.0, 1750.0), Vector2(1500.0, 600.0), STAGE]:
		_check(g._dist_to_lane(p) > D.WALK_LANE_HALF, "grass point %s is off every lane strip (dist %.1f)" % [str(p), g._dist_to_lane(p)])
		_check(g._is_walkable(p, 7.0), "grass point %s is walkable" % str(p))
		_check(g._is_walkable(p, 8.0), "grass point %s is walkable for r=8" % str(p))
	# the 118 px sand lanes are represented by the lane centre geometry
	for lane in range(3):
		var pts: Array = g.lane_centers[lane]
		_check(pts.size() >= 4, "lane %d centreline sampled" % lane)
		for k in range(0, pts.size(), 3):
			var lp: Vector2 = pts[k]
			_check(_near(g._dist_to_lane(lp, lane), 0.0, 0.05), "lane %d sample %s lies on its own centreline (dist %.3f)" % [lane, str(lp), g._dist_to_lane(lp, lane)])
	_check(g._dist_to_lane(Vector2(285.0, 1000.0), D.LANE_TOP) <= 0.05, "top lane centreline runs along x=285")
	_check(g._dist_to_lane(Vector2(1923.0, 1000.0), D.LANE_BOT) <= 0.05, "bottom lane centreline runs along x=1923")
	_check(g._dist_to_lane(Vector2(1200.0, 1008.0), D.LANE_MID) <= 0.05, "mid lane centreline is the diagonal x+y=2208")
	# lanes, plazas and the corner arcs are walkable
	for p in [Vector2(285.0, 1000.0), Vector2(1000.0, 285.0), Vector2(900.0, 1308.0), Vector2(1600.0, 1923.0), Vector2(290.0, 1918.0), Vector2(1918.0, 290.0), Vector2(385.0, 385.0), Vector2(1823.0, 1823.0)]:
		_check(g._is_walkable(p, 8.0), "lane / plaza / corner point %s is walkable" % str(p))
	# river band blocks movement wherever a bridge does not cover it
	for s in [480.0, 580.0, 960.0, 1230.0, 1650.0, 1750.0]:
		var kc: float = D.river_k(s)
		var hw: float = D.river_half_width(s)
		_check(absf(hw - D.RIVER_HALF) <= 3.05, "river base half width around s=%.0f is ~62" % s)
		for r in [7.0, 8.0]:
			var block_r: float = hw + 5.0 + r * 0.5
			_check(not g._is_walkable(D.river_point(s, kc), r), "river centre blocked at s=%.0f r=%.0f" % [s, r])
			for side in [-1.0, 1.0]:
				_check(not g._is_walkable(D.river_point(s, kc + side * (block_r - 0.3)), r), "river bank blocked at s=%.0f side=%+.0f r=%.0f" % [s, side, r])
				_check(g._is_walkable(D.river_point(s, kc + side * (block_r + 0.6)), r), "just past the river bank walkable at s=%.0f side=%+.0f r=%.0f" % [s, side, r])
	# boss pools are water: both (770,770) and (1438,1438) are blocked, with the
	# pack's oval extent rx 157 / ry 124
	for pit in D.RIVER_POOLS:
		for r in [7.0, 8.0]:
			_check(not g._is_walkable(pit, r), "boss pool centre %s is blocked" % str(pit))
			_check(not g._is_walkable(pit + Vector2(110.0, 0.0), r), "boss pool interior east of %s is blocked" % str(pit))
			_check(not g._is_walkable(pit + Vector2(0.0, -90.0), r), "boss pool interior north of %s is blocked" % str(pit))
			var out_x: float = 157.0 + 5.0 + r * 0.5 + 2.0
			_check(g._is_walkable(pit + Vector2(out_x, 0.0), r), "just east of boss pool %s is walkable (r=%.0f)" % [str(pit), r])
			_check(g._is_walkable(pit + Vector2(-out_x, 0.0), r), "just west of boss pool %s is walkable (r=%.0f)" % [str(pit), r])
	# three stone bridges at s = 350 (top-left corner), 1104 (mid), 1858 (bottom-right corner)
	_check(D.BRIDGES.size() == 3, "three stone bridges defined")
	var want_s := [350.0, 1104.0, 1858.0]
	for i in range(D.BRIDGES.size()):
		var b: Dictionary = D.BRIDGES[i]
		var bs: float = float(b.s)
		var kc: float = D.river_k(bs)
		_check(_near(bs, float(want_s[i]), 0.01), "bridge %d sits at s=%.0f" % [i, bs])
		_check(_near(float(b.half_s), 44.0) and _near(float(b.half_k), 108.0), "bridge %d is 88 x 216 px in river space" % i)
		_check(_near(kc, 0.0, 6.0), "bridge %d sits on the straightened river centreline (k=%.2f)" % [i, kc])
		for r in [7.0, 8.0]:
			_check(g._is_walkable(D.river_point(bs, kc), r), "bridge %d deck covers the river centre r=%.0f" % [i, r])
			# the deck is continuous across the whole river width plus ramps
			var all_ok := true
			var bad_k: float = 0.0
			var kk: float = kc - 120.0
			while kk <= kc + 120.0:
				if not g._is_walkable(D.river_point(bs, kk), r):
					all_ok = false
					bad_k = kk - kc
					break
				kk += 0.5
			_check(all_ok, "bridge %d crossing continuous along k for r=%.0f (blocked at dk=%.1f)" % [i, r, bad_k])
			# beyond the short ends of the bridge the river blocks again
			_check(D.on_bridge(D.river_point(bs + 30.0, kc), r), "bridge %d is still on the deck at s+30 r=%.0f" % [i, r])
			_check(not D.on_bridge(D.river_point(bs + 40.0, kc), r), "bridge %d ends past s+36/37 for r=%.0f" % [i, r])
			_check(not g._is_walkable(D.river_point(bs + 46.0, kc), r), "just beyond bridge %d's short end is river-blocked r=%.0f" % [i, r])
	# the bridge ends are dry land at the map's corner arcs for both teams
	_check(g._is_walkable(D.river_point(350.0, 0.0), 8.0), "top-left corner bridge spans the arc crossing")
	_check(g._is_walkable(D.river_point(1858.0, 0.0), 8.0), "bottom-right corner bridge spans the arc crossing")
	# jungle stone walls block walking while bushes remain walkable and report bush index
	_check(D.JUNGLE_WALLS.size() >= 12, "jungle stone walls defined")
	var w0: Array = D.JUNGLE_WALLS[0]
	var w0_mid: Vector2 = (w0[0] + w0[1]) * 0.5
	_check(not g._is_walkable(w0_mid, 8.0), "jungle stone wall midpoint blocks walking")
	_check(D.BUSHES.size() >= 36, "ambush bushes defined")
	var b0: Array = D.BUSHES[0]
	_check(D.in_bush(b0[0]) == 0 and g._is_walkable(b0[0], 8.0), "bush centre is detectable and walkable")


func _test_move_entity() -> void:
	var D = g.Data
	_scenario()
	# small steps toward the river off the bridge stop at the bank
	var s: float = 960.0
	var kc: float = D.river_k(s)
	var hw: float = D.river_half_width(s)
	var bank_k: float = kc + hw + 5.0 + 3.5
	var e := {"cls": "hero", "team": 0, "pos": D.river_point(s, bank_k + 12.0), "radius": 7.0}
	var toward := Vector2(-SQ2, SQ2)   # decreasing river k
	for i in range(80):
		g._move_entity(e, toward * 2.0)
	var k_end: float = D.river_coords(e.pos).y
	_check(k_end <= bank_k + 2.0 + 0.01 and k_end >= bank_k - 0.6, "small steps stop at the river bank (k=%.2f, bank edge %.2f)" % [k_end, bank_k])
	_check(g._is_walkable(e.pos, 7.0), "entity blocked by the river rests on walkable ground")
	# bounds are clamped to the radius-inset walk box
	e = {"cls": "hero", "team": 0, "pos": Vector2(100.0, 1500.0), "radius": 7.0}
	g._move_entity(e, Vector2(-500.0, 0.0))
	_check(_near(float(e.pos.x), 99.0), "move clamps to WALK_X_MIN + r (x=%.2f)" % float(e.pos.x))
	e = {"cls": "hero", "team": 0, "pos": Vector2(2108.0, 1500.0), "radius": 7.0}
	g._move_entity(e, Vector2(500.0, 0.0))
	_check(_near(float(e.pos.x), 2109.0), "move clamps to WALK_X_MAX - r (x=%.2f)" % float(e.pos.x))
	e = {"cls": "hero", "team": 0, "pos": Vector2(1500.0, 100.0), "radius": 7.0}
	g._move_entity(e, Vector2(0.0, -500.0))
	_check(_near(float(e.pos.y), 99.0), "move clamps to WALK_Y_MIN + r (y=%.2f)" % float(e.pos.y))
	e = {"cls": "hero", "team": 0, "pos": Vector2(1500.0, 2108.0), "radius": 7.0}
	g._move_entity(e, Vector2(0.0, 500.0))
	_check(_near(float(e.pos.y), 2109.0), "move clamps to WALK_Y_MAX - r (y=%.2f)" % float(e.pos.y))
	# small steps walk freely across open grass
	e = {"cls": "hero", "team": 0, "pos": STAGE, "radius": 7.0}
	for i in range(50):
		g._move_entity(e, Vector2(0.0, -2.0))
	_check(_near(float(e.pos.y), STAGE.y - 100.0) and g._dist_to_lane(e.pos) > D.WALK_LANE_HALF, "small steps cross open grass cleanly (pos %s, lane dist %.1f)" % [str(e.pos), g._dist_to_lane(e.pos)])
	# small steps cross all three bridges without stalling for r=7 and r=8
	var along := Vector2(SQ2, -SQ2)   # increasing river k
	for b in D.BRIDGES:
		var bs: float = float(b.s)
		var bkc: float = D.river_k(bs)
		for r in [7.0, 8.0]:
			var start: Vector2 = D.river_point(bs, bkc - 130.0)
			e = {"cls": "hero", "team": 0, "pos": start, "radius": r}
			_check(g._is_walkable(start, r), "bridge s=%.0f start %s is walkable r=%.0f" % [bs, str(start), r])
			var stuck := false
			for i in range(130):
				var prev: Vector2 = e.pos
				g._move_entity(e, along * 2.0)
				if float(D.river_coords(e.pos).y) <= float(D.river_coords(prev).y) + 0.01:
					stuck = true
					break
			_check(not stuck, "small steps cross the s=%.0f bridge for r=%.0f without stalling" % [bs, r])
			_check(_near(float(D.river_coords(e.pos).y), bkc + 130.0, 0.6), "crossing the s=%.0f bridge lands at k=+130 (got %.2f)" % [bs, float(D.river_coords(e.pos).y)])


# ===========================================================================
# joystick walking across the centre bridge
# ===========================================================================
func _test_joystick_walk() -> void:
	var D = g.Data
	_scenario()
	var p = g.player
	var start: Vector2 = D.river_point(1104.0, -130.0)
	p.pos = start
	g.cam_pos = g._camera_target()
	g._update_camera(0.0)
	var joy_c: Vector2 = l.joy
	var drag_to: Vector2 = joy_c + Vector2(SQ2, -SQ2) * float(l.joy_travel)
	g._touch_down(0, joy_c)
	g._touch_move(0, drag_to)
	_check(g.joy_active and float(g.joy_vec.x) > 0.6 and float(g.joy_vec.y) < -0.6, "joystick engaged up-right across the centre bridge")
	var prev_k: float = float(D.river_coords(p.pos).y)
	var stuck: bool = false
	var cam_bad: bool = false
	var shake_bad: bool = false
	for i in range(60):
		g._process(DT)
		var cur_k: float = float(D.river_coords(p.pos).y)
		if cur_k <= prev_k + 0.2:
			stuck = true
		prev_k = cur_k
		if g.cam_pos.distance_to(g._camera_target()) > 40.0:
			cam_bad = true
		if not _near(float(g.shake), 0.0):
			shake_bad = true
	_check(not stuck, "joystick walk never stalls crossing the centre bridge (k=%.1f)" % float(D.river_coords(p.pos).y))
	_check(float(D.river_coords(p.pos).y) > 0.0, "joystick walk crosses the river over the centre bridge deck (k=%.1f)" % float(D.river_coords(p.pos).y))
	_check(p.pos.x > start.x + 80.0 and p.pos.y < start.y - 80.0, "hero moved along the diagonal bridge axis (pos %s)" % str(p.pos))
	_check(g._is_walkable(p.pos, float(p.radius)), "hero across the bridge stands on walkable ground")
	_check(not cam_bad, "camera follows the hero across the bridge")
	_check(not shake_bad, "bridge crossing never shakes the camera")
	g._touch_up(0, drag_to)
	_check(not g.joy_active and g.joy_vec == Vector2.ZERO, "joystick releases cleanly")


# ===========================================================================
# basic-attack range circle timer
# ===========================================================================
func _test_attack_range_circle() -> void:
	var D = g.Data
	_check(_near(D.hero_reach("bramble"), 110.0), "Bramble basic reach is 110 px")
	_check(_near(D.hero_reach("ember"), 34.0), "Ember basic reach is 34 px")
	_check(_near(D.hero_reach("tide"), 104.0), "Tide basic reach is 104 px")
	_check(_near(float(g.ATK_RANGE_TIME), 0.65), "attack range circle lasts 0.65 s")
	# --- sword tap whiff still shows the circle, then it fades ---
	_scenario()
	_check(_near(float(g.atk_range_t), 0.0), "circle hidden at match start")
	_tap(l.atk)
	_check(_near(float(g.atk_range_t), 0.65), "sword tap arms the range circle (t=%.3f)" % float(g.atk_range_t))
	_check(bool(g.atk_flash_ok) == false and _near(float(g.player.atk_cd), 0.0), "sanity: whiff with no target")
	_step(0.3)
	_check(_near(float(g.atk_range_t), 0.35, 0.002), "circle timer decays over time (t=%.3f)" % float(g.atk_range_t))
	_step(0.4)
	_check(_near(float(g.atk_range_t), 0.0), "circle disappears after 0.65 s")
	# --- Space key sword attack arms it ---
	_press(KEY_SPACE)
	_check(_near(float(g.atk_range_t), 0.65), "Space sword attack arms the range circle")
	# --- cooldown-buffered sword tap arms immediately and refreshes on fire ---
	_scenario()
	g.player.atk_cd = 0.25
	_tap(l.atk)
	_check(_near(float(g.atk_range_t), 0.65), "buffered sword tap arms the circle right away")
	_check(float(g.atk_buffer) > 0.3, "buffered sword tap queues one follow-up")
	_step(0.2)
	_check(_near(float(g.atk_range_t), 0.45, 0.002), "buffered tap's circle is already fading (t=%.3f)" % float(g.atk_range_t))
	_check(float(g.atk_buffer) > 0.05, "buffer is still pending before the cooldown ends")
	g.player.atk_cd = 0.0
	_step(DT)
	_check(_near(float(g.atk_buffer), 0.0), "buffered follow-up fired")
	_check(_near(float(g.atk_range_t), 0.65 - DT, 0.005), "buffered follow-up refreshes the circle (t=%.3f)" % float(g.atk_range_t))
	# --- second-finger sword during aim cancels the aim and arms the circle ---
	_scenario()
	g._begin_aim(0, 0, l.skills[0], l.skills[0])
	_check(g.aim_skill == 0, "first finger is aiming skill 1")
	g._touch_down(1, l.atk)
	_check(g.aim_skill == -1, "second finger on the sword cancels the aim")
	_check(_near(float(g.atk_range_t), 0.65), "second-finger sword tap arms the range circle")
	g._touch_up(1, l.atk)
	# --- helper toggles and skill keys never arm it ---
	_scenario()
	_tap(l.helmet)
	_check(int(g.player.attack_pref) == 1 and _near(float(g.atk_range_t), 0.0), "helmet helper does not arm the circle")
	_press(KEY_E)
	_check(int(g.player.attack_pref) == 2 and _near(float(g.atk_range_t), 0.0), "E helper pref does not arm the circle")
	_tap(l.tower)
	_check(int(g.player.attack_pref) == 0 and _near(float(g.atk_range_t), 0.0), "tower helper toggle does not arm the circle")
	_press(KEY_Q)
	_check(int(g.player.attack_pref) == 1 and _near(float(g.atk_range_t), 0.0), "Q helper pref does not arm the circle")
	_press(KEY_Q)
	_check(int(g.player.attack_pref) == 0 and _near(float(g.atk_range_t), 0.0), "second Q resets the pref")
	g._key_down(KEY_1)
	_check(g.aim_skill == 0 and _near(float(g.atk_range_t), 0.0), "aiming skill 1 does not arm the circle")
	g._key_up(KEY_1)
	_check(_near(float(g.atk_range_t), 0.0), "casting skill 1 does not arm the circle")
	# --- cleared by pause, end, death and restart ---
	_scenario()
	_tap(l.atk)
	_check(float(g.atk_range_t) > 0.6, "sanity: circle armed before pausing")
	g._set_paused(true)
	_check(_near(float(g.atk_range_t), 0.0), "pausing clears the range circle")
	g._set_paused(false)
	_check(_near(float(g.atk_range_t), 0.0), "resuming does not re-arm the circle")
	_tap(l.atk)
	g._end_match()
	_check(_near(float(g.atk_range_t), 0.0), "ending the match clears the range circle")
	_scenario()
	_tap(l.atk)
	g._kill_entity(g.player, g.heroes[3])
	_check(_near(float(g.atk_range_t), 0.0), "player death clears the range circle")
	_scenario()
	_tap(l.atk)
	g.start_match()
	_check(_near(float(g.atk_range_t), 0.0), "starting a new match clears the range circle")
	# --- never armed while dead, paused or in autoplay ---
	_scenario()
	g.player.alive = false
	_tap(l.atk)
	_check(_near(float(g.atk_range_t), 0.0), "dead player's sword tap does not arm the circle")
	_check(g._player_basic_attack() == false and _near(float(g.atk_range_t), 0.0), "dead _player_basic_attack does not arm")
	_check(g._player_attack_now() == false and _near(float(g.atk_range_t), 0.0), "dead _player_attack_now does not arm")
	_scenario()
	g._set_paused(true)
	_tap(l.atk)
	_check(_near(float(g.atk_range_t), 0.0), "paused sword tap does not arm the circle")
	_check(g._player_basic_attack() == false and _near(float(g.atk_range_t), 0.0), "paused _player_basic_attack does not arm")
	g._set_paused(false)
	_scenario()
	g.debug_autoplay = true
	_tap(l.atk)
	_check(_near(float(g.atk_range_t), 0.0), "autoplay sword tap does not arm the circle")
	_check(g._player_basic_attack() == false and _near(float(g.atk_range_t), 0.0), "autoplay _player_basic_attack does not arm")
	g.debug_autoplay = false
