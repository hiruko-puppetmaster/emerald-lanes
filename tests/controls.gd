extends SceneTree
## Headless control tests for the human player (no autoplay): HUD layout,
## manual basic attack, target-preference helpers, assisted skill aiming with
## free-aim override, and every cancel-cast path.
## Run with:
##   godot --headless --path . --script res://tests/controls.gd

const DT := 1.0 / 30.0
const STAGE := Vector2(1300.0, 1800.0)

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
	_test_layout()
	_test_manual_attack()
	_test_helpers_and_priority()
	_test_structure_preference()
	_test_assisted_aim()
	_test_assist_ignores_structures()
	_test_self_cast_skills()
	_test_manual_override()
	_test_cancel_paths()
	_test_keyboard_mouse()
	_test_joystick()
	_test_pause_overlay()
	print("CONTROLS RESULT: %s (%d failures)" % ["PASS" if _fail == 0 else "FAIL", _fail])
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


func _vnear(a: Vector2, b: Vector2, eps: float = 0.01) -> bool:
	return a.distance_to(b) <= eps


func _tap(pos: Vector2, idx: int = 0) -> void:
	g._touch_down(idx, pos)
	g._touch_up(idx, pos)


func _key(code: int, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = pressed
	g._input(ev)


func _mouse_move(pos: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = pos
	g._input(ev)


func _right_click(pos: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_RIGHT
	ev.pressed = true
	ev.position = pos
	g._input(ev)


func _step(seconds: float) -> void:
	var n: int = int(round(seconds / DT))
	for i in range(n):
		g._process(DT)


func _ftext_count(part: String) -> int:
	var c: int = 0
	for ft in g.ftexts:
		if str(ft.text).find(part) >= 0:
			c += 1
	return c


func _player_shots() -> int:
	var c: int = 0
	for pr in g.projectiles:
		if pr.src == g.player and bool(pr.get("is_basic", false)):
			c += 1
	return c


func _struct(team: int, cls: String, tier: int = -1):
	for s in g.structures:
		if int(s.team) != team or str(s.cls) != cls:
			continue
		if cls == "tower" and int(s.tier) != tier:
			continue
		return s
	return null


func _skill_shot_dir() -> Vector2:
	var d := Vector2.ZERO
	for pr in g.projectiles:
		if pr.src == g.player and pr.kind == "skill_line":
			d = pr.dir
	return d


## Fresh human-controlled match, no minion waves, bots parked at their
## fountains (no bot skills / auto attacks), player standing on the lane.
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
	# Skills are learned for these combat-control tests; leveling itself is
	# covered by tests/leveling.gd.
	p.ranks = [1, 1, 1]
	p.skill_points = 0
	g.auto_level = false
	p.atk_cd = 0.0
	p.attack_pref = 0
	p.move = Vector2.ZERO
	p.moving = false
	p.slow_t = 0.0
	p.slow_amt = 0.0
	p.hit_flash_t = 0.0
	g.cam_pos = g._camera_target()
	g._update_camera(0.0)


## Park red hero `i` (0=Ember, 1=Tide, 2=Bramble; g.heroes[3+i]) at `pos`.
func _place_red(i: int, pos: Vector2) -> void:
	var h = g.heroes[3 + i]
	h.alive = true
	h.hp = float(h.max_hp)
	h.pos = pos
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
	h.facing = Vector2(-1.0, 0.0)


## Inert red minion: huge HP, never moves or attacks, but is a valid target.
func _dummy_minion(team: int, pos: Vector2, kind: String = "melee"):
	g._spawn_minion(team, kind, pos, 1.0, 1.0, [])
	var m = g.minions[g.minions.size() - 1]
	m.hp = 99999.0
	m.max_hp = 99999.0
	m.aggro = 0.0
	m.atk_cd = 1e9
	m.route = []
	m.wp = 0
	m.pos = pos
	m.slow_t = 0.0
	m.slow_amt = 0.0
	return m


# ===========================================================================
# layout
# ===========================================================================
func _test_layout() -> void:
	_check(g._vp() == Vector2(480.0, 270.0), "logical viewport 480x270 at 16:9")
	for vp in [Vector2(480.0, 270.0), Vector2(600.0, 270.0)]:
		var d: Dictionary = g.Data.hud_layout(vp)
		var keys := ["minimap", "hero_card", "sp", "auto", "score", "info", "pause", "joy", "joy_r", "joy_knob", "joy_travel",
			"atk", "atk_r", "skills", "skill_r", "helmet", "helmet_r", "tower", "tower_r", "up_off", "up_r", "up_vis",
			"cancel", "cancel_r", "bottom_cx", "start", "resume", "restart", "again"]
		for k in keys:
			_check(d.has(k), "hud_layout(%s) has %s" % [str(vp), k])
		var mm: Rect2 = d.minimap
		var hc: Rect2 = d.hero_card
		var sc: Rect2 = d.score
		var inf: Rect2 = d.info
		var pz: Rect2 = d.pause
		_check(mm.position.x >= 0.0 and mm.position.y >= 0.0 and mm.end.x <= vp.x and mm.end.y <= vp.y, "minimap inside viewport")
		_check(hc.position.x >= 0.0 and mm.end.y <= hc.position.y and hc.end.y < vp.y, "hero card below minimap")
		_check(sc.position.x >= 0.0 and sc.end.x <= vp.x and sc.position.y >= 0.0 and sc.end.y <= vp.y, "score inside viewport")
		_check(sc.position.x >= hc.end.x and sc.end.x <= inf.position.x, "score clear of left and right panels")
		_check(_near(sc.get_center().x, round(vp.x * 0.5), 0.01), "score horizontally centred")
		_check(inf.end.x <= pz.position.x + 0.01 and pz.end.x <= vp.x, "pause fused to info panel right edge")
		var atk: Vector2 = d.atk
		var sk: Array = d.skills
		_check(atk.x + float(d.atk_r) + 4.0 <= vp.x and atk.y + float(d.atk_r) + 4.0 <= vp.y, "attack button in bottom-right corner")
		_check(sk[0].x < atk.x and sk[0].y > atk.y, "skill 1 is bottom-left of sword")
		_check(sk[1].x < atk.x and sk[1].y < atk.y, "skill 2 is mid-left above sword")
		_check(sk[2].x > sk[1].x and sk[2].y < sk[1].y, "skill 3 arcs up-right above the others")
		_check(sk[2].y - float(d.skill_r) - 4.0 > 0.0 and sk[0].x - float(d.skill_r) - 4.0 > 0.0, "skill arc inside viewport")
		for s in sk:
			_check(s.distance_to(atk) > float(d.atk_r) + float(d.skill_r), "skill button clear of sword core")
		var jc: Vector2 = d.joy
		_check(jc.x - float(d.joy_r) - 2.0 >= 0.0 and jc.y + float(d.joy_r) + 2.0 <= vp.y, "joystick inside bottom-left corner")
		var helmet: Vector2 = d.helmet
		var tower: Vector2 = d.tower
		_check(helmet.x < atk.x and helmet.y > atk.y, "helmet helper below-left of sword")
		_check(tower.x > atk.x and tower.y < atk.y, "tower helper above-right of sword")
		_check(helmet.y + float(d.helmet_r) + 3.0 <= vp.y and tower.x + float(d.tower_r) + 3.0 <= vp.x, "helpers inside viewport")
		var cc: Vector2 = d.cancel
		_check(cc.x + float(d.cancel_r) + 6.0 <= vp.x and cc.y - float(d.cancel_r) - 6.0 >= 0.0, "cancel button inside viewport")
		_check(cc.distance_to(tower) > float(d.cancel_r) + float(d.tower_r) + 10.0, "cancel clear of tower helper")
		_check(cc.distance_to(sk[2]) > float(d.cancel_r) + float(d.skill_r) + 3.0, "cancel clear of skill 3")
		_check(helmet.distance_to(jc) > float(d.helmet_r) + float(d.joy_r) + 6.0, "helmet clear of joystick")
		# --- inward reach: bottom clusters pulled off the screen corners ---
		_check(_vnear(jc, Vector2(88.0, vp.y - 72.0)), "joystick pulled inward (%s)" % str(jc))
		_check(_vnear(atk, Vector2(vp.x - 88.0, vp.y - 72.0)), "sword pulled inward (%s)" % str(atk))
		_check(_vnear(cc, Vector2(vp.x - 48.0, 76.0)), "cancel pulled inward (%s)" % str(cc))
		_check(vp.x - (atk.x + float(d.atk_r)) >= 60.0, "sword keeps a thumb margin from the right edge")
		_check(atk.y + float(d.atk_r) <= vp.y - 40.0, "sword keeps a thumb margin from the bottom edge")
		_check(jc.x - float(d.joy_r) >= 48.0 and vp.y - (jc.y + float(d.joy_r)) >= 28.0, "joystick keeps thumb margin from corner")
		# --- skill-point strip under the hero card ---
		var sp: Rect2 = d.sp
		var au: Rect2 = d.auto
		_check(sp.position.x >= 0.0 and sp.position.y >= hc.end.y and sp.end.y < vp.y, "POINTS pill inside viewport below hero card")
		_check(au.position.x >= 0.0 and au.position.y >= hc.end.y and au.end.y < vp.y and au.end.x < vp.x, "AUTO pill inside viewport below hero card")
		_check(sp.end.x <= au.position.x and au.end.x <= inf.position.x and au.end.x <= sc.position.x, "level strip clear of other top panels")
		# --- "+" upgrade badges: inside viewport, clear of cancel / info / helpers ---
		var up_off: Vector2 = d.up_off
		var up_r: float = float(d.up_r)
		for i in range(3):
			var uc: Vector2 = sk[i] + up_off
			_check(uc.x - up_r >= 0.0 and uc.x + up_r <= vp.x and uc.y - up_r >= 0.0 and uc.y + up_r <= vp.y, "upgrade badge %d inside viewport" % (i + 1))
			_check(uc.distance_to(cc) > float(d.cancel_r) + up_r + 4.0, "upgrade badge %d clear of cancel" % (i + 1))
			_check(not inf.grow(4.0).has_point(uc + Vector2(up_r, 0.0)) and not inf.grow(4.0).has_point(uc - Vector2(up_r, 0.0)), "upgrade badge %d clear of info panel" % (i + 1))
			for j in range(3):
				if j == i:
					continue
				_check(uc.distance_to(sk[j]) > float(d.skill_r) + up_r, "upgrade badge %d clear of skill button %d" % [i + 1, j + 1])
			_check(uc.distance_to(helmet) > float(d.helmet_r) + up_r, "upgrade badge %d clear of helmet helper" % (i + 1))
			_check(uc.distance_to(tower) > float(d.tower_r) + up_r, "upgrade badge %d clear of tower helper" % (i + 1))
		# --- bottom-centre stack sits in the free gap between both clusters ---
		var bcx: float = float(d.bottom_cx)
		var gap_l: float = jc.x + float(d.joy_r) + 4.0
		var gap_r: float = vp.x
		for s in sk:
			if s.y > vp.y - 100.0:
				gap_r = minf(gap_r, s.x - float(d.skill_r) - 4.0)
		_check(bcx > gap_l and bcx < gap_r, "bottom_cx inside the free bottom gap (%s in %.1f..%.1f)" % [str(bcx), gap_l, gap_r])
		_check(_near(bcx, round((gap_l + gap_r) * 0.5), 24.0), "bottom_cx roughly centres the free bottom gap")
		var tut_w: int = 0
		for tl in g.Data.TUTORIAL_LINES:
			tut_w = maxi(tut_w, g.Art.text_width(str(tl), 1))
		_check(bcx - (float(tut_w) + 18.0) * 0.5 >= gap_l - 0.01 and bcx + (float(tut_w) + 18.0) * 0.5 <= gap_r + 0.01, "tutorial box fits between the bottom clusters (%d px in %.1f..%.1f)" % [tut_w + 18, gap_l, gap_r])


# ===========================================================================
# manual basic attack
# ===========================================================================
func _test_manual_attack() -> void:
	# --- no auto attacks; one tap swings once; holding never repeats ---
	_scenario()
	var atk: Vector2 = l.atk
	var m = _dummy_minion(1, STAGE + Vector2(52.0, 0.0))
	var hp0: float = m.hp
	_step(1.0)
	_check(_near(m.hp, hp0), "idle player never auto-attacks a minion in reach")
	_check(_near(float(g.player.atk_cd), 0.0), "no attack cooldown started while idle")
	_check(_player_shots() == 0, "no basic-attack projectile while idle")
	_check(_near(float(g.player.attack_anim_t), 0.0), "no attack animation while idle")
	_tap(atk)
	_check(float(g.player.atk_cd) > 0.6, "sword tap starts the basic-attack cooldown")
	_check(float(g.atk_flash) > 0.0 and bool(g.atk_flash_ok), "sword tap gives positive hit feedback")
	_check(_player_shots() == 1, "sword tap fires exactly one attack")
	var shot0 = g.projectiles[g.projectiles.size() - 1]
	_check(shot0.src == g.player and shot0.target == m and bool(shot0.is_basic), "sword tap targets the enemy minion in reach")
	_step(0.5)
	_check(_near(m.hp, hp0 - 27.0, 0.05), "arrow hits for level-1 Bramble damage 27 (hp=%.2f)" % float(m.hp))
	_check(_player_shots() == 0, "attack projectile resolved")
	_check(_near(float(g.player.atk_cd), 0.16, 0.04), "cooldown ticks down without auto attacking again")
	_step(0.3)
	_check(_near(float(g.player.atk_cd), 0.0), "cooldown finished")
	var hp1: float = m.hp
	g._touch_down(0, atk)
	_check(_player_shots() == 1, "press on sword swings immediately")
	_step(1.4)
	_check(_near(m.hp, hp1 - 27.0, 0.05), "holding the sword does not repeat attacks (hp %.1f -> %.1f)" % [hp1, float(m.hp)])
	_check(_near(float(g.player.atk_cd), 0.0), "no cooldown while still holding")
	_check(_player_shots() == 0, "held sword spawned no extra projectile")
	g._touch_up(0, atk)
	_check(_near(float(g.player.atk_cd), 0.0), "releasing the sword does nothing")

	# --- one-tap buffer bridges the tail of the cooldown, never auto-repeats ---
	_scenario()
	var m2 = _dummy_minion(1, STAGE + Vector2(50.0, 4.0))
	g.player.atk_cd = 0.15
	_tap(l.atk)
	_check(_player_shots() == 0, "tap during cooldown does not swing immediately")
	_check(float(g.atk_buffer) > 0.2, "tap during cooldown buffers one follow-up")
	_step(0.2)
	_check(_player_shots() == 1, "buffered tap fires once the cooldown is ready")
	_check(_near(float(g.atk_buffer), 0.0), "buffer is consumed")
	_step(0.3)
	_check(_near(m2.hp, 99999.0 - 27.0, 0.05), "buffered swing lands on the target")
	# taps made too early in a cooldown expire instead of queuing an attack
	_scenario()
	var m2b = _dummy_minion(1, STAGE + Vector2(50.0, 0.0))
	g.player.atk_cd = 0.60
	_tap(l.atk)
	_check(float(g.atk_buffer) > 0.2, "early tap sets the buffer")
	_step(0.40)
	_check(_near(float(g.atk_buffer), 0.0), "buffer expires after 0.32s")
	_step(0.35)
	_check(_near(float(g.player.atk_cd), 0.0), "cooldown is now ready")
	_check(_player_shots() == 0, "expired buffer never turns into an automatic attack")
	_check(_near(m2b.hp, 99999.0), "target untouched after expired buffer")
	# entering aim clears a buffered tap
	g.player.atk_cd = 0.2
	_tap(l.atk)
	_check(float(g.atk_buffer) > 0.0, "buffer armed before aiming")
	var skills: Array = l.skills
	g._touch_down(1, skills[0])
	_check(_near(float(g.atk_buffer), 0.0), "starting an aim clears the attack buffer")
	_check(g.aim_skill == 0, "skill aim started")
	g._cancel_aim()
	g._touch_up(1, skills[0])

	# --- miss feedback and throttling ---
	_scenario()
	g.atk_msg_cd = 0.0
	_tap(l.atk)
	_check(not bool(g.atk_flash_ok) and _near(float(g.atk_flash), 0.24, 0.001), "miss flashes red feedback")
	_check(_near(float(g.player.atk_cd), 0.0), "miss does not consume the attack cooldown")
	_check(_ftext_count("NO TARGET IN RANGE") == 1, "miss shows NO TARGET IN RANGE")
	_check(float(g.atk_msg_cd) > 0.0, "miss message sets throttle")
	_tap(l.atk)
	_check(_ftext_count("NO TARGET IN RANGE") == 1, "repeated miss is throttled")
	_step(0.8)
	_check(_near(float(g.atk_msg_cd), 0.0), "miss message cooldown expires")
	g.ftexts.clear()
	_tap(l.atk)
	_check(_ftext_count("NO TARGET IN RANGE") == 1, "miss message repeats after throttle")
	# helper-specific misses keep the preference armed
	_step(0.8)
	g.ftexts.clear()
	_tap(l.helmet)
	_check(int(g.player.attack_pref) == 1, "helmet arms hero preference")
	_tap(l.atk)
	_check(_ftext_count("NO ENEMY HERO IN RANGE") == 1, "hero preference miss message")
	_check(int(g.player.attack_pref) == 1, "hero preference stays armed after a miss")
	_check(_near(float(g.player.atk_cd), 0.0), "preference miss does not consume cooldown")
	# hero preference ignores an enemy minion standing in reach
	var m3 = _dummy_minion(1, STAGE + Vector2(45.0, 0.0))
	_step(0.8)
	g.ftexts.clear()
	_tap(l.atk)
	_check(_player_shots() == 0 and _near(m3.hp, 99999.0), "hero preference refuses to hit a minion")
	_check(_ftext_count("NO ENEMY HERO IN RANGE") == 1 and int(g.player.attack_pref) == 1, "still no hero: miss keeps preference")
	# switch to structure preference
	_tap(l.tower)
	_check(int(g.player.attack_pref) == 2, "tower helper arms structure preference")
	_step(0.8)
	g.ftexts.clear()
	_tap(l.atk)
	_check(_ftext_count("NO TOWER IN RANGE") == 1, "structure preference miss message")
	_check(int(g.player.attack_pref) == 2, "structure preference stays armed after a miss")
	_check(_player_shots() == 0, "no shot fired on preference miss")


# ===========================================================================
# helper hit-testing and manual attack priority
# ===========================================================================
func _test_helpers_and_priority() -> void:
	_scenario()
	var skills: Array = l.skills
	var helmet: Vector2 = l.helmet
	var tower: Vector2 = l.tower
	var atk: Vector2 = l.atk
	_tap(helmet)
	_check(int(g.player.attack_pref) == 1 and float(g.pref_flash) > 0.0, "helmet tap arms hero preference with feedback")
	_check(_ftext_count("NEXT HIT: HERO") == 1, "helmet tap announces NEXT HIT: HERO")
	_tap(helmet)
	_check(int(g.player.attack_pref) == 0, "second helmet tap clears preference")
	# helper wins over an overlapping skill 3 hit zone
	var dir_ts: Vector2 = (skills[2] - tower).normalized()
	var overlap_ts: Vector2 = tower + dir_ts * 15.0
	_check(overlap_ts.distance_to(tower) <= float(l.tower_r) + 4.0 and overlap_ts.distance_to(skills[2]) <= float(l.skill_r) + 5.0, "test point overlaps tower helper and skill 3 hit zones")
	_tap(overlap_ts)
	_check(int(g.player.attack_pref) == 2 and g.aim_skill == -1, "tower helper wins overlap with skill 3")
	_tap(tower)
	_check(int(g.player.attack_pref) == 0, "tower tap clears preference")
	# helper wins over an overlapping sword hit zone (no attack fires)
	var dir_hs: Vector2 = (atk - helmet).normalized()
	var overlap_hs: Vector2 = helmet + dir_hs * 14.5
	_check(overlap_hs.distance_to(helmet) <= float(l.helmet_r) + 4.0 and overlap_hs.distance_to(atk) <= float(l.atk_r) + 2.0, "test point overlaps helmet helper and sword hit zones")
	g.ftexts.clear()
	_tap(overlap_hs)
	_check(int(g.player.attack_pref) == 1 and _player_shots() == 0 and _near(float(g.player.atk_cd), 0.0), "helmet helper wins overlap with sword, no attack fires")
	_check(_ftext_count("NO TARGET IN RANGE") == 0, "helper overlap did not trigger a whiff")
	_tap(helmet)
	_check(int(g.player.attack_pref) == 0, "helmet off")
	# taps just outside the decorative ring still hit the generous helper radius
	_tap(tower + Vector2(15.0, 0.0))
	_check(int(g.player.attack_pref) == 2, "tower helper accepts taps just outside its ring")
	_tap(tower + Vector2(15.0, 0.0))
	_check(int(g.player.attack_pref) == 0, "tower helper toggles off from the same spot")
	# tapping empty screen does nothing
	_scenario()
	_tap(Vector2(250.0, 140.0))
	_check(g.aim_skill == -1 and _near(float(g.player.atk_cd), 0.0) and int(g.player.attack_pref) == 0 and not g.joy_active, "tap on empty screen does nothing")
	# keyboard Q / E mirror the helper buttons
	_key(KEY_Q, true)
	_key(KEY_Q, false)
	_check(int(g.player.attack_pref) == 1, "Q arms hero preference")
	_key(KEY_E, true)
	_key(KEY_E, false)
	_check(int(g.player.attack_pref) == 2, "E switches to structure preference")
	_key(KEY_E, true)
	_key(KEY_E, false)
	_check(int(g.player.attack_pref) == 0, "E again clears preference")
	_key(KEY_Q, true)
	_key(KEY_Q, false)
	_key(KEY_Q, true)
	_key(KEY_Q, false)
	_check(int(g.player.attack_pref) == 0, "Q toggles preference off")

	# --- hero preference vs default priority ---
	_scenario()
	helmet = l.helmet
	atk = l.atk
	var foe = g.heroes[3]
	_place_red(0, STAGE + Vector2(76.0, 0.0))
	var m = _dummy_minion(1, STAGE + Vector2(46.0, 5.0))
	var mhp: float = m.hp
	var fhp: float = foe.hp
	_tap(atk)
	_check(_player_shots() == 1, "default sword tap swings with minion and hero in reach")
	var shot = g.projectiles[g.projectiles.size() - 1]
	_check(shot.src == g.player and shot.target == m, "default sword prioritises the enemy minion")
	_step(0.3)
	_check(_near(m.hp, mhp - 27.0, 0.05), "minion took the hit")
	_check(_near(foe.hp, fhp, 0.05), "hero was not hit by the default attack")
	g.player.atk_cd = 0.0
	g.projectiles.clear()
	_tap(helmet)
	_check(int(g.player.attack_pref) == 1, "helmet armed")
	_tap(atk)
	_check(_player_shots() == 1, "preferred hero attack fired")
	var shot2 = g.projectiles[g.projectiles.size() - 1]
	_check(shot2.target == foe, "helmet preference targets the hero instead of the closer minion")
	_check(int(g.player.attack_pref) == 0 and float(g.pref_flash) > 0.0, "preference consumed by the successful attack")
	_step(0.35)
	_check(_near(foe.hp, fhp - 27.0, 0.05), "enemy hero took the arrow (hp %.1f)" % float(foe.hp))
	_check(_near(m.hp, mhp - 27.0, 0.05), "minion untouched during preferred hero attack")
	g.player.atk_cd = 0.0
	g.projectiles.clear()
	_tap(atk)
	shot = g.projectiles[g.projectiles.size() - 1]
	_check(shot.target == m, "after consumption the default minion priority returns")
	# hero preference armed, hero out of reach: whiffs, stays armed, hits when hero enters
	_scenario()
	foe = g.heroes[3]
	_place_red(0, STAGE + Vector2(300.0, 0.0))
	var m2 = _dummy_minion(1, STAGE + Vector2(48.0, 0.0))
	_tap(l.helmet)
	g.ftexts.clear()
	_tap(l.atk)
	_check(_player_shots() == 0 and _near(m2.hp, 99999.0) and _near(float(g.player.atk_cd), 0.0), "hero preference whiffs when no hero is in reach")
	_check(int(g.player.attack_pref) == 1 and _ftext_count("NO ENEMY HERO IN RANGE") == 1, "preference stays armed after the whiff")
	_place_red(0, STAGE + Vector2(70.0, 2.0))
	_tap(l.atk)
	_check(_player_shots() == 1, "next tap uses the still-armed hero preference")
	shot = g.projectiles[g.projectiles.size() - 1]
	_check(shot.target == foe, "hero preference picked the hero once one entered reach")
	_check(int(g.player.attack_pref) == 0, "preference consumed on the delayed hit")


# ===========================================================================
# structure preference and structure vulnerability rules
# ===========================================================================
func _test_structure_preference() -> void:
	_scenario()
	var tower_btn: Vector2 = l.tower
	var atk: Vector2 = l.atk
	var outer = _struct(1, "tower", 0)
	var mid = _struct(1, "tower", 1)
	var inner = _struct(1, "tower", 2)
	var core = _struct(1, "core")
	_check(outer != null and mid != null and inner != null and core != null, "red has outer, middle, inner towers and a core")
	_check(bool(outer.vulnerable), "red outer tower starts vulnerable")
	_check(not bool(mid.vulnerable) and not bool(inner.vulnerable) and not bool(core.vulnerable), "middle/inner towers and core start protected")
	# red top outer sits at (802, 285); stage 117 px west on the lane: outside its
	# 100 px attack range (plus hero radius) but inside Bramble's 110 px reach.
	g.player.pos = outer.pos + Vector2(-117.0, 0.0)
	_check(g._is_walkable(g.player.pos, 7.0), "staging point near red top outer tower is walkable")
	_check(g.player.pos.distance_to(outer.pos) > float(outer.range) + float(g.player.radius), "staging point is outside red outer tower range")
	var thp: float = outer.hp
	_tap(tower_btn)
	_check(int(g.player.attack_pref) == 2, "tower helper armed")
	g.ftexts.clear()
	_tap(atk)
	_check(_player_shots() == 1, "structure-preference sword tap fired")
	var shot = g.projectiles[g.projectiles.size() - 1]
	_check(shot.target == outer, "structure preference targets the enemy outer tower")
	_check(int(g.player.attack_pref) == 0 and float(g.pref_flash) > 0.0, "structure preference consumed on attack")
	_step(0.45)
	# anti-backdoor shield: 27 * (1 - 0.6) = 10.8 while no blue minion is in tower range
	_check(_near(outer.hp, thp - 10.8, 0.05), "outer tower took the shielded arrow (hp %.1f)" % float(outer.hp))
	# default priority falls through to a vulnerable structure when no unit is in reach
	g.player.atk_cd = 0.0
	g.projectiles.clear()
	_tap(atk)
	_check(_player_shots() == 1 and g.projectiles[g.projectiles.size() - 1].target == outer, "default attack falls through to a vulnerable structure")
	_step(0.45)
	_check(_near(outer.hp, thp - 21.6, 0.05), "outer tower took the second shielded arrow (hp %.1f)" % float(outer.hp))
	# with an allied minion in tower range the anti-backdoor shield is off
	g._spawn_minion(0, "melee", outer.pos + Vector2(-60.0, 0.0), 1.0, 1.0, [])
	var creeps = g.minions[g.minions.size() - 1]
	creeps.aggro = 0.0
	creeps.atk_cd = 1e9
	g.player.atk_cd = 0.0
	g.projectiles.clear()
	_tap(atk)
	_step(0.45)
	_check(_near(outer.hp, thp - 48.6, 0.05), "outer tower takes full arrow damage with an allied minion in range (hp %.1f)" % float(outer.hp))
	# structure preference whiffs with nothing in reach
	_scenario()
	tower_btn = l.tower
	atk = l.atk
	_tap(tower_btn)
	g.ftexts.clear()
	_tap(atk)
	_check(_player_shots() == 0 and _ftext_count("NO TOWER IN RANGE") == 1 and int(g.player.attack_pref) == 2, "structure preference whiffs and stays armed out of range")
	_check(_near(float(g.player.atk_cd), 0.0), "preference whiff keeps cooldown at 0")
	# standing in reach of the protected middle tower: it is ignored as a target
	outer = _struct(1, "tower", 0)
	mid = _struct(1, "tower", 1)
	inner = _struct(1, "tower", 2)
	core = _struct(1, "core")
	g.player.pos = mid.pos + Vector2(-117.0, 0.0)
	_check(g._is_walkable(g.player.pos, 7.0), "staging point at the red middle tower is walkable")
	_check(bool(outer.vulnerable) and not bool(mid.vulnerable) and not bool(inner.vulnerable), "outer vulnerable, middle and inner protected")
	var pick = g._pick_player_attack_target(g.player, 110.0, 2)
	_check(pick == null, "structure preference ignores the invulnerable middle tower")
	outer.alive = false
	outer.hp = 0.0
	g._update_vulnerability()
	_check(bool(mid.vulnerable), "middle tower becomes vulnerable once the outer tower is dead")
	_check(not bool(inner.vulnerable) and not bool(core.vulnerable), "inner tower and core are still protected while the middle tower stands")
	pick = g._pick_player_attack_target(g.player, 110.0, 2)
	_check(pick == mid, "structure preference now picks the exposed middle tower")
	# the chain continues inward: middle -> inner -> core
	mid.alive = false
	mid.hp = 0.0
	g._update_vulnerability()
	_check(bool(inner.vulnerable) and not bool(core.vulnerable), "inner tower unlocks after the middle tower falls, core stays protected")
	g.player.pos = inner.pos + Vector2(-117.0, 0.0)
	_check(g._is_walkable(g.player.pos, 7.0), "staging point at the red inner tower is walkable")
	pick = g._pick_player_attack_target(g.player, 110.0, 2)
	_check(pick == inner, "structure preference now picks the exposed inner tower")
	inner.alive = false
	inner.hp = 0.0
	g._update_vulnerability()
	_check(bool(core.vulnerable), "core unlocks once a lane's inner tower is dead")
	g.player.pos = g.Data.PLAZA_CENTERS[1] + Vector2(-117.0, 0.0)
	_check(g._is_walkable(g.player.pos, 7.0), "staging point in front of the red core is walkable")
	pick = g._pick_player_attack_target(g.player, 110.0, 2)
	_check(pick == core, "structure preference picks the core once it is exposed")


# ===========================================================================
# assisted skill aiming: lock, stickiness, tracking, lead, windows
# ===========================================================================
func _test_assisted_aim() -> void:
	_scenario()
	var skills: Array = l.skills
	# red roster is Bramble / Ember / Tide, so heroes[4] is Ember, the fastest
	# hero (92 px/s): the lead checks below use its speed
	var foe = g.heroes[4]
	_place_red(1, STAGE + Vector2(80.0, 0.0))
	var m = _dummy_minion(1, STAGE + Vector2(60.0, 15.0))
	# press skill 1: lock the enemy hero (hero bias 26 beats the nearer minion's score)
	g._touch_down(1, skills[0])
	_check(g.aim_skill == 0 and not bool(g.aim_manual), "pressing skill 1 enters assisted aim")
	_check(g.assist_target == foe, "assisted aim locks the enemy hero over the nearer minion")
	_check(_vnear(g.aim_vec, g._assist_predicted_point(0, foe) - g.player.pos, 0.01), "aim_vec points at the locked target")
	_check(_vnear(g._compute_aim(0, g.aim_vec).dir, Vector2(1.0, 0.0), 0.001), "computed cast direction is toward the locked hero")
	# finger jitter under 11px keeps the lock
	g._touch_move(1, skills[0] + Vector2(6.0, 4.0))
	_check(not bool(g.aim_manual) and g.assist_target == foe, "finger jitter under 11px keeps auto-aim")
	# sticky: a closer minion arriving does not steal the lock
	var m_close = _dummy_minion(1, STAGE + Vector2(28.0, 6.0))
	_step(0.1)
	_check(m_close.pos.distance_to(STAGE) < m.pos.distance_to(STAGE), "new minion is closer than the hero")
	_check(g.assist_target == foe, "lock is sticky against a newly arrived closer minion")
	# tracking: moving the target updates aim_vec on the next tick
	foe.pos = STAGE + Vector2(58.0, 36.0)
	_step(1.0 / 30.0)
	var pred: Vector2 = g._assist_predicted_point(0, foe)
	_check(_vnear(g.aim_vec, pred - g.player.pos, 0.05), "aim_vec tracks the target's new position")
	var to_pred: Vector2 = (pred - g.player.pos).normalized()
	_check(_vnear(g._compute_aim(0, g.aim_vec).dir, to_pred, 0.001), "cast direction follows the tracked target")
	_check(g.player.facing.dot(to_pred) > 0.99, "player facing turns toward the tracked target")
	# line lead: velocity * travel_time * 0.9, capped at 44px
	foe.pos = STAGE + Vector2(60.0, 0.0)
	foe.moving = true
	foe.move = Vector2(0.0, 1.0)
	g._update_player_aim(0.0)
	var v_foe: float = float(g.Data.HEROES[foe.kind].speed)
	var raw_lead: float = v_foe * (60.0 / 340.0) * 0.9
	pred = g._assist_predicted_point(0, foe)
	_check(_vnear(pred, foe.pos + Vector2(0.0, raw_lead), 0.05), "line lead = speed * dist / shot_speed * 0.9 (%.2f px)" % raw_lead)
	_check(_vnear(g.aim_vec, pred - g.player.pos, 0.05), "assisted aim aims at the led point")
	foe.pos = STAGE + Vector2(300.0, 0.0)
	g._update_player_aim(0.0)
	pred = g._assist_predicted_point(0, foe)
	_check(g.assist_target == foe, "sticky lock keeps a target at 300px (inside 334px keep range)")
	_check(_near((pred - foe.pos).length(), 44.0, 0.05), "line lead is capped at 44px")
	_check(_near((pred - foe.pos).x, 0.0, 0.01) and (pred - foe.pos).y > 43.0, "line lead points along target velocity")
	foe.moving = false
	foe.move = Vector2.ZERO
	# Esc cancels the aim without pausing or casting
	_key(KEY_ESCAPE, true)
	_key(KEY_ESCAPE, false)
	_check(g.aim_skill == -1 and g.assist_target == null and g.state == g.State.PLAYING and float(g.cancel_flash) > 0.0, "Esc cancels the aim without pausing or casting")
	_check(_near(float(g.player.cd[0]), 0.0), "cancelled aim costs no cooldown")
	g._touch_up(1, skills[0])
	_check(_near(float(g.player.cd[0]), 0.0), "releasing after Esc cancel does not cast")
	# AoE assisted aim + lead, capped at 34px
	g.minions.clear()
	_place_red(1, STAGE + Vector2(60.0, 0.0))
	g._touch_down(1, skills[2])
	_check(g.aim_skill == 2 and g.assist_target == foe, "AoE skill locks the enemy hero")
	foe.moving = true
	foe.move = Vector2(0.0, 1.0)
	g._update_player_aim(0.0)
	var raw_aoe: float = v_foe * 0.5 * 0.85
	pred = g._assist_predicted_point(2, foe)
	_check(_near(raw_aoe, 39.1, 0.01), "raw AoE lead at Ember speed would be 39.1px")
	_check(_vnear(pred, foe.pos + Vector2(0.0, 34.0), 0.05), "AoE lead = speed * delay * 0.85 capped at 34px")
	_check(_vnear(g.aim_vec, pred - g.player.pos, 0.05), "AoE assisted aim tracks the predicted point")
	var sol: Dictionary = g._compute_aim(2, g.aim_vec)
	_check(_vnear(sol.tp, pred, 0.05), "AoE landing preview sits on the predicted spot in range")
	foe.moving = false
	foe.move = Vector2.ZERO
	# far target: lock retained, landing point clamped to cast range
	foe.pos = STAGE + Vector2(180.0, 0.0)
	g._update_player_aim(0.0)
	_check(g.assist_target == foe, "AoE keeps lock on a target at 180px (range 120 + 84 window)")
	sol = g._compute_aim(2, g.aim_vec)
	_check(_vnear(sol.tp, STAGE + Vector2(120.0, 0.0), 0.1), "AoE landing preview clamps to the 120px cast range")
	_check(g.aim_vec.x > 170.0, "aim_vec still points at the far locked target")
	_key(KEY_ESCAPE, true)
	_key(KEY_ESCAPE, false)
	g._touch_up(1, skills[2])
	# extended acquisition window 160..244 for Thorn Shot
	_place_red(1, STAGE + Vector2(200.0, 0.0))
	g._touch_down(1, skills[0])
	_check(g.aim_skill == 0 and g.assist_target == foe, "extended acquisition locks a hero at 200px (inside 160 + 84)")
	_check(g.aim_vec.x > 199.0 and _near(g.aim_vec.y, 0.0, 0.01), "extended lock aims at the distant hero")
	foe.pos = STAGE + Vector2(262.0, 0.0)
	_step(1.0 / 30.0)
	_check(g.assist_target == foe, "sticky lock survives past the 244px acquisition window (keep range 334)")
	_check(g.aim_vec.x > 261.0, "aim still tracks the far locked target")
	foe.pos = STAGE + Vector2(345.0, 0.0)
	_step(1.0 / 30.0)
	_check(g.assist_target == null, "a locked target leaving the 334px keep range is dropped")
	_check(_vnear(g.aim_vec, Vector2.ZERO, 0.001), "no target gives a zero aim vector")
	foe.pos = STAGE + Vector2(222.0, 0.0)
	_step(1.0 / 30.0)
	_check(g.assist_target == foe, "target back inside the window is re-acquired")
	foe.pos = STAGE + Vector2(345.0, 0.0)
	_step(1.0 / 30.0)
	_check(g.assist_target == null, "dropped again beyond keep range")
	# release with no lock: casts straight ahead along facing, no cancel
	g.player.facing = Vector2(1.0, 0.0)
	g.player.face_sign = 1
	g.projectiles.clear()
	g._touch_up(1, skills[0])
	_check(g.aim_skill == -1 and float(g.player.cd[0]) > 4.9, "releasing with no lock still casts the skill")
	_check(_skill_shot_dir().dot(Vector2(1.0, 0.0)) > 0.999, "unlocked cast flies straight along facing")


# ===========================================================================
# assisted aim never targets structures
# ===========================================================================
func _test_assist_ignores_structures() -> void:
	_scenario()
	var skills: Array = l.skills
	g.player.pos = Vector2(1002.0, 285.0)
	g.player.facing = Vector2(1.0, 0.0)
	g.player.face_sign = 1
	_check(g._is_walkable(g.player.pos, 7.0), "staging point between the red outer and middle towers is walkable")
	g._touch_down(1, skills[0])
	_check(g.aim_skill == 0, "skill aim starts even with no enemy unit around")
	_check(g.assist_target == null, "assisted aim ignores enemy structures")
	_check(_vnear(g.aim_vec, Vector2.ZERO, 0.001), "no unit lock gives an empty aim vector")
	_check(g._compute_aim(0, g.aim_vec).dir.dot(Vector2(1.0, 0.0)) > 0.999, "free aim falls back to facing, away from the tower behind")
	_check(not g._cancel_hovered(), "cancel is not hovered while holding the skill button")
	g.projectiles.clear()
	g._touch_up(1, skills[0])
	_check(g.aim_skill == -1 and float(g.player.cd[0]) > 4.9, "releasing with no lock casts the skill")
	_check(_skill_shot_dir().dot(Vector2(1.0, 0.0)) > 0.999, "unlocked cast flies along facing, not at a structure")


# ===========================================================================
# untargeted skills (self AoE / heal) still enter aim state and can cancel
# ===========================================================================
func _test_self_cast_skills() -> void:
	_scenario()
	var skills: Array = l.skills
	var cc: Vector2 = l.cancel
	_place_red(0, STAGE + Vector2(70.0, 0.0))
	_dummy_minion(1, STAGE + Vector2(50.0, 10.0))
	# --- self AoE (Ember's Cinder Ring) ---
	g.player.kind = "ember"
	g.player.cd = [0.0, 0.0, 0.0]
	g._touch_down(1, skills[2])
	_check(g.aim_skill == 2 and g.assist_target == null, "self AoE enters aim state without a target")
	_check(_vnear(g.aim_vec, Vector2.ZERO, 0.001), "self AoE has no aim vector")
	var sol: Dictionary = g._compute_aim(2, g.aim_vec)
	_check(_vnear(sol.tp, g.player.pos, 0.01), "self AoE preview stays centred on the player")
	# drag to X and release cancels
	g._touch_move(1, cc)
	_check(g._cancel_hovered(), "cancel hover lights up while dragging a self cast onto X")
	g._touch_up(1, cc)
	_check(g.aim_skill == -1 and _near(float(g.player.cd[2]), 0.0) and float(g.cancel_flash) > 0.0, "self cast cancelled without cooldown")
	_check(g.zones.size() == 0, "cancelled self cast created no zone")
	# second finger cancels a self cast
	g._touch_down(1, skills[2])
	_check(g.aim_skill == 2, "self cast re-entered aim")
	g._touch_down(2, Vector2(150.0, 140.0))
	_check(g.aim_skill == -1 and _near(float(g.player.cd[2]), 0.0) and g.zones.size() == 0, "second finger cancels a self cast")
	g._touch_up(1, skills[2])
	# release in place casts on self
	g._touch_down(1, skills[2])
	_step(0.1)
	g._touch_up(1, skills[2])
	_check(g.aim_skill == -1 and float(g.player.cd[2]) > 9.0, "releasing a self cast casts it and starts cooldown")
	_check(g.zones.size() == 1 and _vnear(g.zones[0].pos, g.player.pos, 0.5), "Cinder Ring zone appears on the player")
	# --- heal (Tide's Ebb and Flow) ---
	g.player.kind = "tide"
	g.player.cd = [0.0, 0.0, 0.0]
	g.player.hp = 200.0
	g.zones.clear()
	g._touch_down(1, skills[2])
	_check(g.aim_skill == 2 and g.assist_target == null, "heal enters aim state without a target")
	_check(not g._cancel_hovered(), "cancel not hovered at the skill button")
	g._touch_up(1, skills[2])
	_check(g.aim_skill == -1 and float(g.player.cd[2]) > 13.0, "heal cast starts its cooldown")
	_check(_near(float(g.player.hp), 255.0, 0.05), "heal restores 55 HP at level 1 (hp=%.1f)" % float(g.player.hp))
	_check(g.zones.size() == 0, "heal created no zone")
	# cancel a heal via Esc
	g.player.cd = [0.0, 0.0, 0.0]
	g._touch_down(1, skills[2])
	_key(KEY_ESCAPE, true)
	_key(KEY_ESCAPE, false)
	_check(g.aim_skill == -1 and _near(float(g.player.cd[2]), 0.0), "heal can be cancelled with Esc")
	g._touch_up(1, skills[2])
	_check(_near(float(g.player.cd[2]), 0.0), "releasing the finger after cancel does not cast the heal")
	_check(_near(float(g.player.hp), 255.0, 0.05), "cancelled heal did not change HP")
	g.player.kind = "bramble"


# ===========================================================================
# manual touch override while aiming
# ===========================================================================
func _test_manual_override() -> void:
	_scenario()
	var skills: Array = l.skills
	var cc: Vector2 = l.cancel
	var sb: Vector2 = skills[0]
	var foe = g.heroes[3]
	_place_red(0, STAGE + Vector2(72.0, 0.0))
	_dummy_minion(1, STAGE + Vector2(52.0, 8.0))
	g._touch_down(1, sb)
	_check(g.aim_skill == 0 and g.assist_target == foe and not bool(g.aim_manual), "assist lock acquired on press")
	g._touch_move(1, sb + Vector2(9.0, 0.0))
	_check(not bool(g.aim_manual) and g.assist_target == foe, "drag up to 11px stays in assisted aim")
	g._touch_move(1, sb + Vector2(50.0, -30.0))
	_check(bool(g.aim_manual) and g.assist_target == null, "drag beyond 11px switches to free aim and clears the lock")
	_check(_vnear(g.aim_vec, Vector2(50.0, -30.0), 0.01), "free aim vector = cursor - skill button")
	g._touch_move(1, sb + Vector2(-35.0, 40.0))
	_check(_vnear(g.aim_vec, Vector2(-35.0, 40.0), 0.01) and g.assist_target == null, "free aim keeps following the finger")
	g._touch_move(1, sb + Vector2(2.0, 0.0))
	_check(bool(g.aim_manual) and g.assist_target == null, "free aim cannot snap back to auto-aim before release")
	_step(0.1)
	_check(bool(g.aim_manual) and g.assist_target == null, "free aim persists across ticks")
	g._touch_up(1, sb + Vector2(2.0, 0.0))
	_check(g.aim_skill == -1 and float(g.player.cd[0]) > 4.9, "releasing free aim casts the skill")
	_check(_player_shots() == 0, "free aim cast is a skill, not a basic attack")
	# a fresh press is assisted again
	g.player.cd = [0.0, 0.0, 0.0]
	g.projectiles.clear()
	g._touch_down(1, sb)
	_check(g.aim_skill == 0 and g.assist_target != null and not bool(g.aim_manual), "new press starts assisted again")
	var drag: Vector2 = Vector2(-40.0, -30.0)
	g._touch_move(1, sb + drag)
	_check(bool(g.aim_manual) and _vnear(g.aim_vec, drag, 0.01), "drag away sets the free aim vector")
	g._touch_up(1, sb + drag)
	_check(g.aim_skill == -1 and float(g.player.cd[0]) > 4.9, "manual drag release casts")
	_check(_skill_shot_dir().dot(drag.normalized()) > 0.999, "manual drag cast flies along the dragged direction")
	# drag onto cancel: hover + release cancels
	g.player.cd = [0.0, 0.0, 0.0]
	g.projectiles.clear()
	g._touch_down(1, sb)
	g._touch_move(1, cc)
	_check(g._cancel_hovered(), "cancel button lights up when the drag reaches it")
	g._touch_up(1, cc)
	_check(g.aim_skill == -1 and _near(float(g.player.cd[0]), 0.0) and g.projectiles.size() == 0, "releasing over cancel cancels without casting")
	_check(float(g.cancel_flash) > 0.0, "cancel gives visual feedback")
	# assisted release in place casts at the tracked target
	g._touch_down(1, sb)
	_step(0.1)
	_check(g.assist_target != null and not bool(g.aim_manual), "assist still locked while holding")
	g._touch_up(1, sb)
	_check(g.aim_skill == -1 and float(g.player.cd[0]) > 4.9, "assisted release on the button casts")
	_check(_skill_shot_dir().dot((foe.pos - g.player.pos).normalized()) > 0.98, "assisted cast flies toward the locked target")


# ===========================================================================
# cancel paths (second finger, sword, helpers, pause, Esc, right-click, Space)
# ===========================================================================
func _test_cancel_paths() -> void:
	_scenario()
	var skills: Array = l.skills
	var sb: Vector2 = skills[0]
	var atk: Vector2 = l.atk
	var cc: Vector2 = l.cancel
	var foe = g.heroes[3]
	_place_red(0, STAGE + Vector2(72.0, 0.0))
	_dummy_minion(1, STAGE + Vector2(50.0, 8.0))
	# (a) second finger anywhere cancels without casting
	g._touch_down(1, sb)
	_check(g.aim_skill == 0 and g.assist_target == foe, "aim started on the hero")
	g._touch_down(2, Vector2(140.0, 150.0))
	_check(g.aim_skill == -1 and g.assist_target == null and _near(float(g.player.cd[0]), 0.0), "second finger cancels without cooldown")
	_check(float(g.cancel_flash) > 0.0 and not g.joy_active and int(g.player.attack_pref) == 0, "second-finger cancel leaves stick and prefs untouched")
	g._touch_up(1, sb)
	g._touch_up(2, Vector2(140.0, 150.0))
	_check(_near(float(g.player.cd[0]), 0.0) and _player_shots() == 0, "releasing the original finger after cancel does nothing")
	# (b) second finger on the sword cancels the aim and performs a manual basic attack
	g._touch_down(1, sb)
	_check(g.aim_skill == 0, "aim started again")
	g._touch_down(2, atk)
	_check(g.aim_skill == -1 and _near(float(g.player.cd[0]), 0.0), "sword tap during aim cancels the skill")
	_check(_player_shots() == 1 and float(g.player.atk_cd) > 0.6, "sword tap during aim also performs the basic attack")
	g._touch_up(1, sb)
	g._touch_up(2, atk)
	# (c) second finger on the cancel button cancels without attacking
	g.player.atk_cd = 0.0
	g.projectiles.clear()
	g._touch_down(1, sb)
	g._touch_down(2, cc)
	_check(g.aim_skill == -1 and _near(float(g.player.cd[0]), 0.0) and _player_shots() == 0 and _near(float(g.player.atk_cd), 0.0), "tapping cancel with a second finger cancels cleanly")
	g._touch_up(1, sb)
	g._touch_up(2, cc)
	# (d) helper buttons do not toggle while aiming; the second finger cancels instead
	g._touch_down(1, sb)
	g._touch_down(2, l.helmet)
	_check(g.aim_skill == -1 and int(g.player.attack_pref) == 0, "second finger on helmet cancels aim without arming preference")
	g._touch_up(1, sb)
	g._touch_up(2, l.helmet)
	# (e) pause button still pauses while aiming and clears the aim
	g._touch_down(1, sb)
	g._touch_down(2, (l.pause as Rect2).get_center())
	_check(g.state == g.State.PAUSED and g.aim_skill == -1 and g.assist_target == null, "pause button pauses even while aiming")
	g._touch_up(1, sb)
	g._touch_up(2, (l.pause as Rect2).get_center())
	_key(KEY_P, true)
	_key(KEY_P, false)
	_check(g.state == g.State.PLAYING, "P resumes")
	# (f) Esc cancels aim (no pause); a second Esc pauses
	g._touch_down(1, sb)
	_key(KEY_ESCAPE, true)
	_key(KEY_ESCAPE, false)
	_check(g.aim_skill == -1 and g.state == g.State.PLAYING and _near(float(g.player.cd[0]), 0.0) and float(g.cancel_flash) > 0.0, "Esc cancels aim without pausing or casting")
	_key(KEY_ESCAPE, true)
	_key(KEY_ESCAPE, false)
	_check(g.state == g.State.PAUSED, "Esc with no aim pauses")
	_key(KEY_ESCAPE, true)
	_key(KEY_ESCAPE, false)
	_check(g.state == g.State.PLAYING, "Esc resumes from pause")
	g._touch_up(1, sb)
	_check(_near(float(g.player.cd[0]), 0.0), "releasing after Esc cancel does not cast")
	# (g) right-click cancels
	g._touch_down(1, sb)
	_check(g.aim_skill == 0 and g.assist_target == foe, "aim locked before right-click")
	_right_click(Vector2(200.0, 150.0))
	_check(g.aim_skill == -1 and g.assist_target == null and _near(float(g.player.cd[0]), 0.0) and g.state == g.State.PLAYING, "right-click cancels the aim without pausing or casting")
	g._touch_up(1, sb)
	_check(_near(float(g.player.cd[0]), 0.0), "release after right-click cancel does not cast")
	# (h) Space cancels aim and performs a manual basic attack
	g._touch_down(1, sb)
	_key(KEY_SPACE, true)
	_key(KEY_SPACE, false)
	_check(g.aim_skill == -1 and _near(float(g.player.cd[0]), 0.0) and _player_shots() == 1 and float(g.player.atk_cd) > 0.6, "Space cancels the aim and performs a basic attack")
	_check(float(g.cancel_flash) > 0.0, "Space cancel gives feedback")
	g._touch_up(1, sb)
	_check(_player_shots() == 1, "release after Space cancel spawns nothing")
	# Space alone is one manual basic attack; holding it does not repeat
	g.player.atk_cd = 0.0
	g.projectiles.clear()
	_key(KEY_SPACE, true)
	_check(_player_shots() == 1, "Space triggers one manual basic attack")
	_key(KEY_SPACE, false)
	_step(1.0)
	_check(_player_shots() == 0 and _near(float(g.player.atk_cd), 0.0), "holding Space does not repeat attacks")
	# releasing the original finger on the cancel button cancels (touch hover path)
	g.player.atk_cd = 0.0
	g.projectiles.clear()
	g._touch_down(1, sb)
	g._touch_move(1, cc)
	_check(g._cancel_hovered(), "cancel hover while dragging onto X")
	g._touch_up(1, cc)
	_check(g.aim_skill == -1 and _near(float(g.player.cd[0]), 0.0) and _player_shots() == 0, "release on X cancels the skill")
	# pausing clears a buffered tap too
	g.player.atk_cd = 0.2
	_tap(atk)
	_check(float(g.atk_buffer) > 0.0, "buffer armed before pause")
	g._set_paused(true)
	_check(g.state == g.State.PAUSED and _near(float(g.atk_buffer), 0.0), "pausing clears the attack buffer")
	g._set_paused(false)


# ===========================================================================
# keyboard hold 1/2/3 + mouse free-aim override
# ===========================================================================
func _test_keyboard_mouse() -> void:
	_scenario()
	var skills: Array = l.skills
	var cc: Vector2 = l.cancel
	var foe = g.heroes[3]
	_place_red(0, STAGE + Vector2(72.0, 0.0))
	# hold 1: assisted aim begins; release casts at the locked target
	_key(KEY_1, true)
	_check(g.aim_skill == 0 and g.aim_touch == g.AIM_MOUSE_ID and g.aim_key == KEY_1, "holding 1 starts mouse/keyboard aim")
	_check(g.assist_target == foe and not bool(g.aim_manual_mouse), "keyboard aim locks the enemy hero")
	_check(_vnear(g.aim_btn_pos, skills[0], 0.001), "keyboard aim anchors on the skill button when no mouse is active")
	_key(KEY_1, false)
	_check(g.aim_skill == -1 and float(g.player.cd[0]) > 4.9, "releasing 1 casts the assisted skill")
	_check(_skill_shot_dir().dot((foe.pos - g.player.pos).normalized()) > 0.98, "keyboard-assisted cast flies at the locked hero")
	g.player.cd = [0.0, 0.0, 0.0]
	g.projectiles.clear()
	# holding 2 (dash): small mouse motion keeps auto-aim
	_key(KEY_2, true)
	_check(g.aim_skill == 1 and g.assist_target == foe, "holding 2 aims the dash at the locked hero")
	_mouse_move(skills[1] + Vector2(5.0, 3.0))
	_check(not bool(g.aim_manual_mouse) and g.assist_target == foe, "mouse motion under 11px keeps auto-aim")
	_step(1.0 / 30.0)
	_check(g.assist_target == foe and not bool(g.aim_manual_mouse), "small mouse jitter still keeps auto-aim on the next tick")
	_key(KEY_2, false)
	_check(g.aim_skill == -1 and float(g.player.cd[1]) > 6.9, "releasing 2 casts the dash")
	_check(g.player.pos.x > STAGE.x + 40.0, "assisted dash moved the player toward the target (x=%.1f)" % float(g.player.pos.x))
	# mouse drag beyond 11px becomes manual mouse free aim
	_scenario()
	foe = g.heroes[3]
	_place_red(0, STAGE + Vector2(72.0, 0.0))
	_mouse_move(Vector2(240.0, 150.0))
	_key(KEY_1, true)
	_check(g.aim_skill == 0 and g.assist_target == foe and not bool(g.aim_manual_mouse), "mouse-active hold 1 starts assisted")
	_check(_vnear(g.aim_press_pos, Vector2(240.0, 150.0), 0.001), "keyboard press anchors at the mouse position")
	_mouse_move(Vector2(252.0, 150.0))
	_check(bool(g.aim_manual_mouse) and g.assist_target == null, "moving the mouse more than 11px switches to manual mouse aim")
	g._update_player_aim(0.0)
	var mw: Vector2 = g._screen_to_world(g.mouse_pos)
	_check(_vnear(g.aim_vec, mw - g.player.pos, 0.01), "manual mouse aim_vec = mouse world pos - player pos")
	_check(_vnear(g._compute_aim(0, g.aim_vec).dir, (mw - g.player.pos).normalized(), 0.001), "manual mouse cast direction follows the cursor")
	_key(KEY_1, false)
	_check(g.aim_skill == -1 and float(g.player.cd[0]) > 4.9, "releasing after mouse override casts free aim")
	_check(_skill_shot_dir().dot((mw - g.player.pos).normalized()) > 0.999, "mouse free-aim cast flies toward the cursor")
	g.player.cd = [0.0, 0.0, 0.0]
	g.projectiles.clear()
	# drag the mouse over the cancel button, release the key: cancels
	_mouse_move(Vector2(240.0, 150.0))
	_key(KEY_3, true)
	_check(g.aim_skill == 2 and g.assist_target == foe and not bool(g.aim_manual_mouse), "hold 3 starts assisted AoE aim")
	_mouse_move(cc)
	_check(bool(g.aim_manual_mouse) and g.assist_target == null, "mouse drag onto X becomes manual")
	_check(g._cancel_hovered(), "cancel hover highlights when manual mouse aim is over X")
	_key(KEY_3, false)
	_check(g.aim_skill == -1 and _near(float(g.player.cd[2]), 0.0) and float(g.cancel_flash) > 0.0, "releasing 3 over X cancels the cast")
	# Esc cancels keyboard aim; releasing the key afterwards does not cast
	_mouse_move(Vector2(240.0, 150.0))
	_key(KEY_3, true)
	_check(g.assist_target == foe and not bool(g.aim_manual_mouse), "hold 3 re-locks after cancel")
	_key(KEY_ESCAPE, true)
	_key(KEY_ESCAPE, false)
	_check(g.aim_skill == -1 and _near(float(g.player.cd[2]), 0.0) and g.state == g.State.PLAYING, "Esc cancels keyboard aim")
	_key(KEY_3, false)
	_check(_near(float(g.player.cd[2]), 0.0), "releasing 3 after Esc cancel does not cast")
	# right-click cancels keyboard aim
	_key(KEY_3, true)
	_check(g.aim_skill == 2, "hold 3 before right-click")
	_right_click(Vector2(200.0, 160.0))
	_check(g.aim_skill == -1 and _near(float(g.player.cd[2]), 0.0), "right-click cancels keyboard aim")
	_key(KEY_3, false)
	_check(_near(float(g.player.cd[2]), 0.0), "release after right-click cancel does not cast")
	# cooldown denial: casting while on cooldown flashes the skill and never aims
	g.player.cd[2] = 3.0
	_key(KEY_3, true)
	_check(g.aim_skill == -1 and float(g.skill_flash[2]) > 0.0, "holding 3 on cooldown flashes instead of aiming")
	_key(KEY_3, false)
	_tap(skills[2])
	_check(g.aim_skill == -1 and float(g.skill_flash[2]) > 0.0, "tapping a skill on cooldown flashes instead of aiming")
	g.player.cd = [0.0, 0.0, 0.0]
	# Space while holding a key-skill cancels and attacks
	g.projectiles.clear()
	_mouse_move(Vector2(240.0, 150.0))
	_key(KEY_1, true)
	_check(g.assist_target == foe and not bool(g.aim_manual_mouse), "hold 1 before Space")
	_key(KEY_SPACE, true)
	_key(KEY_SPACE, false)
	_check(g.aim_skill == -1 and _near(float(g.player.cd[0]), 0.0) and _player_shots() == 1, "Space cancels keyboard aim and attacks")
	_key(KEY_1, false)
	_check(_player_shots() == 1 and _near(float(g.player.cd[0]), 0.0), "releasing 1 after Space cancel does not cast")


# ===========================================================================
# docked joystick
# ===========================================================================
func _test_joystick() -> void:
	_scenario()
	var jc: Vector2 = l.joy
	var p = g.player
	_dummy_minion(1, STAGE + Vector2(100.0, 0.0))
	var x0: float = p.pos.x
	_step(0.5)
	_check(_vnear(p.pos, STAGE, 0.001), "player does not drift without stick input")
	_check(_vnear(g._joy_move(), Vector2.ZERO, 0.001), "idle stick outputs zero")
	g._touch_down(0, jc + Vector2(23.0, 0.0))
	_check(g.joy_active and g.joy_touch == 0, "touch inside the joystick grabs it")
	_check(_vnear(g.joy_origin, jc, 0.001), "joystick origin is the fixed dock, not the press point")
	_check(_vnear(g.joy_vec, Vector2(1.0, 0.0), 0.001), "press right of centre gives full right vector")
	_check(_vnear(g._joy_move(), Vector2(1.0, 0.0), 0.001), "full deflection gives full move speed")
	_step(0.5)
	_check(p.pos.x > x0 + 30.0 and _near(p.pos.y, STAGE.y, 2.5), "player walks right while the stick is held")
	g._touch_move(0, jc + Vector2(90.0, 0.0))
	_check(_vnear(g.joy_vec, Vector2(1.0, 0.0), 0.001), "drag beyond travel clamps to unit length")
	g._touch_move(0, jc + Vector2(0.0, 12.0))
	_check(_vnear(g.joy_vec, Vector2(0.0, 12.0 / 23.0), 0.001), "stick vector scales with displacement / travel")
	_check(_vnear(g._joy_move(), Vector2(0.0, 0.6), 0.005), "partial deflection maps to 0.6 speed")
	g._touch_move(0, jc + Vector2(0.0, 2.0))
	_check(_vnear(g._joy_move(), Vector2.ZERO, 0.001), "small centre offset sits in the dead zone")
	g._touch_move(0, jc + Vector2(1.0, 0.0) * 23.0)
	g._touch_down(1, Vector2(200.0, 150.0))
	g._touch_move(1, Vector2(100.0, 200.0))
	_check(g.joy_active and g.joy_touch == 0 and _vnear(g.joy_vec, Vector2(1.0, 0.0), 0.001), "second finger does not disturb the held stick")
	g._touch_up(1, Vector2(100.0, 200.0))
	_check(g.joy_active and g.joy_touch == 0, "lifting the second finger keeps the stick held")
	g._touch_down(1, l.atk)
	_check(_player_shots() == 1 and g.joy_active and g.joy_touch == 0, "sword tap with a second finger attacks without dropping the stick")
	g._touch_up(1, l.atk)
	g._touch_up(0, jc + Vector2(23.0, 0.0))
	_check(not g.joy_active and _vnear(g.joy_vec, Vector2.ZERO, 0.001) and g.joy_touch == -1, "lifting the stick finger releases it")
	_check(_vnear(g._joy_move(), Vector2.ZERO, 0.001), "released stick outputs zero")
	g._touch_down(0, jc + Vector2(50.0, 0.0))
	_check(g.joy_active and _vnear(g.joy_vec, Vector2(1.0, 0.0), 0.001), "touch up to 56px from centre grabs the joystick")
	g._touch_up(0, jc + Vector2(50.0, 0.0))
	_check(not g.joy_active, "released")


# ===========================================================================
# pause overlay buttons
# ===========================================================================
func _test_pause_overlay() -> void:
	_scenario()
	var t0: float = g.time
	_tap((l.pause as Rect2).get_center())
	_check(g.state == g.State.PAUSED, "pause button pauses")
	_step(0.5)
	_check(_near(g.time, t0), "paused match does not advance time")
	_tap((l.resume as Rect2).get_center())
	_check(g.state == g.State.PLAYING, "tapping RESUME resumes")
	_step(0.5)
	_check(g.time > t0 + 0.4, "time advances again after resume")
	_tap((l.pause as Rect2).get_center())
	_check(g.state == g.State.PAUSED, "pause button pauses again")
	_tap((l.restart as Rect2).get_center())
	_check(g.state == g.State.PLAYING and _near(g.time, 0.0, 0.001), "tapping RESTART starts a fresh match")
	_check(int(g.player.kills) == 0 and bool(g.player.alive), "restart resets player state")
	_tap((l.pause as Rect2).get_center())
	var mc: int = g.match_count
	_tap(Vector2(100.0, 200.0))
	_check(g.state == g.State.PAUSED and g.match_count == mc, "tap on empty screen while paused does nothing")
	_key(KEY_P, true)
	_key(KEY_P, false)
	_check(g.state == g.State.PLAYING, "P resumes from pause")
