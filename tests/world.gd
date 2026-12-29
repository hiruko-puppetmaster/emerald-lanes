extends SceneTree
## Headless tests for world movement and feel: grass walking, river/bridge
## walkability, the walk-locked camera (no vertical bob / screen shake while
## walking) and the basic-attack range circle shown after sword taps.
## Run with:
##   godot --headless --path . --script res://tests/world.gd

const DT := 1.0 / 30.0
const STAGE := Vector2(900.0, 180.0)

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
## player staged on the lane with all skills learned (for aim paths).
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
# camera: menu sway vs. walk-locked play camera
# ===========================================================================
func _test_menu_camera() -> void:
	_check(g.state == g.State.MENU, "fresh instance starts in MENU")
	g.menu_t = 0.0
	var t0: Vector2 = g._camera_target()
	g.menu_t = 2.5
	var t1: Vector2 = g._camera_target()
	_check(not t0.is_equal_approx(t1), "menu camera still sways horizontally and vertically")
	_check(absf(t0.y - 176.0) <= 5.01 and absf(t1.y - 176.0) <= 5.01, "menu sway stays in its gentle band")
	g.menu_t = 1.0
	g._update_camera(0.1)
	_check(_near(float(g.shake), 0.0), "menu keeps camera shake at zero")
	_check(g.cam.position == g.cam_pos.round(), "menu camera sits on its rounded target")
	# tilt the sway angle until vertical movement is unambiguous
	var ys := {}
	for i in range(40):
		g.menu_t = float(i) * 0.4
		ys[int(round(g._camera_target().y * 10.0))] = true
	_check(ys.size() > 1, "menu sway varies vertically over time")


func _test_play_camera() -> void:
	_scenario()
	var p = g.player
	for y in [110.0, 180.0, 250.0]:
		p.pos = Vector2(450.0, y)
		var tgt: Vector2 = g._camera_target()
		_check(_near(tgt.y, 180.0), "camera target y is locked at 180 with player at y=%.0f (got %.1f)" % [y, tgt.y])
		_check(_near(tgt.x, p.pos.x), "camera target x follows the player at y=%.0f" % y)
	# walking up from the lane onto the grass: camera y never moves, no shake
	p.pos = Vector2(450.0, 180.0)
	g.cam_pos = g._camera_target()
	g._update_camera(0.0)
	var joy_c: Vector2 = l.joy
	g.joy_active = true
	g.joy_touch = 0
	g._touch_move(0, joy_c + Vector2(10.0, -23.0))
	var cam_y_min: float = 999.0
	var cam_y_bad: bool = false
	var shake_bad: bool = false
	var cam_x_moved: bool = false
	var x0: float = float(g.cam.position.x)
	for i in range(45):
		g._process(DT)
		cam_y_min = minf(cam_y_min, float(g.cam.position.y))
		if not _near(float(g.cam.position.y), 180.0):
			cam_y_bad = true
		if not _near(float(g.shake), 0.0):
			shake_bad = true
		if absf(float(g.cam.position.x) - x0) > 2.0:
			cam_x_moved = true
	_check(p.pos.y < 120.0, "joystick walks the hero up onto the grass (y=%.1f)" % float(p.pos.y))
	_check(g._dist_to_lane(p.pos) > g.Data.WALK_LANE_HALF, "hero ends off the lane strip on grass (dist %.1f)" % g._dist_to_lane(p.pos))
	_check(g._is_walkable(p.pos, float(p.radius)), "hero on grass stands on walkable ground")
	_check(not cam_y_bad, "camera y stays locked at 180 while walking (min %.2f)" % cam_y_min)
	_check(not shake_bad, "walking never raises camera shake (shake %.3f)" % float(g.shake))
	_check(_near(float(g.cam_pos.y), 180.0), "smoothed camera y stays 180")
	_check(cam_x_moved, "camera still follows horizontally while walking")
	g._touch_up(0, joy_c)
	_check(not g.joy_active, "releasing the joystick ends the drag")
	# dead player: camera target stays on the lane centre line too
	_scenario()
	p = g.player
	p.pos = Vector2(450.0, 250.0)
	g._kill_entity(p, g.heroes[3])
	_check(not p.alive, "player died for the camera check")
	_check(_near(float(g._camera_target().y), 180.0), "camera target y stays 180 while dead")
	_check(_near(float(g._camera_target().x), p.pos.x), "camera target x follows the dead player")
	# combat shake still offsets the camera and then settles
	_scenario()
	p = g.player
	p.pos = Vector2(450.0, 180.0)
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
# walkability: grass, bounds, river banks and the bridge deck
# ===========================================================================
func _test_walkability() -> void:
	var D = g.Data
	# world bounds inset by the unit radius
	for r in [7.0, 8.0]:
		_check(g._is_walkable(Vector2(D.WALK_X_MIN + r + 1.0, 180.0), r), "inside left bound walkable r=%.0f" % r)
		_check(not g._is_walkable(Vector2(D.WALK_X_MIN + r - 0.5, 180.0), r), "outside left bound blocked r=%.0f" % r)
		_check(g._is_walkable(Vector2(D.WALK_X_MAX - r - 1.0, 180.0), r), "inside right bound walkable r=%.0f" % r)
		_check(not g._is_walkable(Vector2(D.WALK_X_MAX - r + 0.5, 180.0), r), "outside right bound blocked r=%.0f" % r)
		_check(g._is_walkable(Vector2(450.0, D.WALK_Y_MIN + r + 1.0), r), "inside top bound walkable r=%.0f" % r)
		_check(not g._is_walkable(Vector2(450.0, D.WALK_Y_MIN + r - 0.5), r), "outside top bound blocked r=%.0f" % r)
		_check(g._is_walkable(Vector2(450.0, D.WALK_Y_MAX - r - 1.0), r), "inside bottom bound walkable r=%.0f" % r)
		_check(not g._is_walkable(Vector2(450.0, D.WALK_Y_MAX - r + 0.5), r), "outside bottom bound blocked r=%.0f" % r)
	# grass above and below the lane strip is open ground
	for p in [Vector2(450.0, 120.0), Vector2(450.0, 235.0), Vector2(620.0, 235.0), Vector2(1300.0, 120.0), Vector2(1500.0, 240.0)]:
		_check(g._dist_to_lane(p) > D.WALK_LANE_HALF, "grass point %s is off the lane strip (dist %.1f)" % [str(p), g._dist_to_lane(p)])
		_check(g._is_walkable(p, 7.0), "grass point %s is walkable" % str(p))
		_check(g._is_walkable(p, 8.0), "grass point %s is walkable for r=8" % str(p))
	# river and banks block movement wherever the bridge does not cover them
	for y in [115.0, 140.0, 160.0, 232.0, 246.0]:
		var cx: float = D.river_center(y)
		var hw: float = D.river_half_width(y)
		for r in [7.0, 8.0]:
			var block_r: float = hw + 7.0 + r * 0.5
			_check(not g._is_walkable(Vector2(cx, y), r), "river center blocked at y=%.0f r=%.0f" % [y, r])
			_check(not g._is_walkable(Vector2(cx - block_r + 0.3, y), r), "left bank blocked at y=%.0f r=%.0f" % [y, r])
			_check(not g._is_walkable(Vector2(cx + block_r - 0.3, y), r), "right bank blocked at y=%.0f r=%.0f" % [y, r])
			_check(g._is_walkable(Vector2(cx - block_r - 0.5, y), r), "just left of the bank walkable at y=%.0f r=%.0f" % [y, r])
			_check(g._is_walkable(Vector2(cx + block_r + 0.5, y), r), "just right of the bank walkable at y=%.0f r=%.0f" % [y, r])
	# bridge deck is continuous across the river for hero radii 7 and 8
	for y in [180.0, 198.0]:
		var bx_center: float = D.river_center(y)
		for r in [7.0, 8.0]:
			_check(D.BRIDGE_DECK.grow(-r).has_point(Vector2(bx_center, y)), "bridge deck covers the river center at y=%.0f r=%.0f" % [y, r])
			var all_ok := true
			var x: float = 880.0
			while x <= 1040.0:
				if not g._is_walkable(Vector2(x, y), r):
					all_ok = false
					break
				x += 0.5
			_check(all_ok, "bridge crossing continuous at y=%.0f r=%.0f (blocked at x=%.1f)" % [y, r, x])
	var cxb: float = D.river_center(180.0)
	_check(g._is_walkable(Vector2(cxb, 175.0), 8.0), "bridge deck interior near its top edge is walkable for r=8")
	_check(not g._is_walkable(Vector2(cxb, 174.0), 8.0), "just above the bridge deck is river-blocked for r=8")
	_check(g._is_walkable(Vector2(cxb, 221.5), 8.0), "bridge deck interior near its bottom edge is walkable for r=8")
	_check(not g._is_walkable(Vector2(cxb, 223.0), 8.0), "just below the bridge deck is river-blocked for r=8")


func _test_move_entity() -> void:
	var D = g.Data
	_scenario()
	# small steps toward the river off the bridge stop on the bank
	var e := {"cls": "hero", "team": 0, "pos": Vector2(D.river_center(130.0) - 80.0, 130.0), "radius": 7.0}
	for i in range(80):
		g._move_entity(e, Vector2(2.0, 0.0))
	var limit_x: float = D.river_center(130.0) - (D.river_half_width(130.0) + 7.0 + 3.5)
	_check(e.pos.x <= limit_x + 0.01 and e.pos.x >= limit_x - 2.2, "small steps stop at the river bank (x=%.2f, bank edge %.2f)" % [float(e.pos.x), limit_x])
	_check(g._is_walkable(e.pos, 7.0), "entity blocked by the river rests on walkable ground")
	_check(_near(float(e.pos.y), 130.0), "river block keeps the entity's y")
	# bounds are clamped to the radius-inset walk box
	e = {"cls": "hero", "team": 0, "pos": Vector2(60.0, 180.0), "radius": 7.0}
	g._move_entity(e, Vector2(-500.0, 0.0))
	_check(_near(float(e.pos.x), 31.0), "move clamps to WALK_X_MIN + r (x=%.2f)" % float(e.pos.x))
	e = {"cls": "hero", "team": 0, "pos": Vector2(450.0, 230.0), "radius": 7.0}
	g._move_entity(e, Vector2(0.0, 500.0))
	_check(_near(float(e.pos.y), 249.0), "move clamps to WALK_Y_MAX - r (y=%.2f)" % float(e.pos.y))
	e = {"cls": "hero", "team": 0, "pos": Vector2(450.0, 130.0), "radius": 7.0}
	g._move_entity(e, Vector2(0.0, -500.0))
	_check(_near(float(e.pos.y), 107.0), "move clamps to WALK_Y_MIN + r (y=%.2f)" % float(e.pos.y))
	# small steps walk up onto the grass and clamp at the top edge
	e = {"cls": "hero", "team": 0, "pos": Vector2(450.0, 180.0), "radius": 7.0}
	for i in range(50):
		g._move_entity(e, Vector2(0.0, -2.0))
	_check(_near(float(e.pos.y), 107.0) and g._dist_to_lane(e.pos) > D.WALK_LANE_HALF, "walking up onto the grass works and clamps at the top edge (y=%.1f, lane dist %.1f)" % [float(e.pos.y), g._dist_to_lane(e.pos)])
	# small steps cross the bridge without stalling for r=7 and r=8
	for y in [180.0, 198.0]:
		for r in [7.0, 8.0]:
			e = {"cls": "hero", "team": 0, "pos": Vector2(890.0, y), "radius": r}
			var stuck := false
			for i in range(80):
				var bx: float = float(e.pos.x)
				g._move_entity(e, Vector2(2.0, 0.0))
				if float(e.pos.x) <= bx:
					stuck = true
					break
			_check(not stuck and _near(float(e.pos.x), 1050.0), "small steps cross the bridge at y=%.0f r=%.0f (x=%.1f)" % [y, r, float(e.pos.x)])


# ===========================================================================
# joystick walking: onto grass and across the bridge
# ===========================================================================
func _test_joystick_walk() -> void:
	_scenario()
	var p = g.player
	p.pos = Vector2(900.0, 198.0)
	g.cam_pos = g._camera_target()
	g._update_camera(0.0)
	var joy_c: Vector2 = l.joy
	var drag_to: Vector2 = joy_c + Vector2(float(l.joy_travel), 0.0)
	g._touch_down(0, joy_c)
	g._touch_move(0, drag_to)
	_check(g.joy_active and float(g.joy_vec.x) > 0.9, "joystick engaged to the right")
	var prev_x: float = float(p.pos.x)
	var stuck: bool = false
	var cam_y_bad: bool = false
	var shake_bad: bool = false
	for i in range(40):
		g._process(DT)
		if float(p.pos.x) <= prev_x + 0.5:
			stuck = true
		prev_x = float(p.pos.x)
		if not _near(float(g.cam.position.y), 180.0):
			cam_y_bad = true
		if not _near(float(g.shake), 0.0):
			shake_bad = true
	_check(not stuck, "joystick walk never stalls crossing the bridge (x=%.1f)" % float(p.pos.x))
	_check(p.pos.x > 1005.0, "joystick walk crosses the river on the bridge deck (x=%.1f)" % float(p.pos.x))
	_check(g._is_walkable(p.pos, float(p.radius)), "hero across the bridge stands on walkable ground")
	_check(not cam_y_bad, "bridge crossing keeps camera y at 180")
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
