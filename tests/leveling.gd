extends SceneTree
## Headless tests for MLBB-style skill leveling: data tables, rank-scaled
## values, fresh-match state, the auto-level plan, "+" badge / keyboard /
# AUTO controls, ultimate level gates, locked-cast denials and bot behavior.
## Run with:
##   godot --headless --path . --script res://tests/leveling.gd

const DT := 1.0 / 30.0
const STAGE := Vector2(640.0, 1290.0)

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
	_test_data()
	_test_fresh_state()
	_test_auto_level_plan()
	_test_player_upgrades()
	_test_ult_gates()
	_test_auto_toggle()
	_test_rank_scaling()
	_test_locked_casting()
	_test_bot_skips_locked()
	print("LEVELING RESULT: %s (%d failures)" % ["PASS" if _fail == 0 else "FAIL", _fail])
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


func _ftext_has(part: String) -> bool:
	for ft in g.ftexts:
		if str(ft.text).find(part) >= 0:
			return true
	return false


func _skill_shots() -> Array:
	var out: Array = []
	for pr in g.projectiles:
		if str(pr.kind) == "skill_line":
			out.append(pr)
	return out


func _dummy_minion(team: int, pos: Vector2) -> Dictionary:
	g._spawn_minion(team, "melee", pos, 1.0, 1.0, [])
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


## Fresh manual match: no waves, bots parked and frozen, player on the lane
## with the default fresh leveling state ([0,0,0] and 1 banked point).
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
	p.atk_cd = 0.0
	p.attack_pref = 0
	p.move = Vector2.ZERO
	p.moving = false
	p.slow_t = 0.0
	p.slow_amt = 0.0
	p.hit_flash_t = 0.0
	g.cam_pos = g._camera_target()
	g._update_camera(0.0)


func _prefix_counts(order: Array, upto: int) -> Array:
	var c := [0, 0, 0]
	for i in range(upto):
		c[int(order[i])] += 1
	return c


func _hero_at(kind: String, level: int, is_player: bool = false) -> Dictionary:
	return {
		"kind": kind, "level": level, "ranks": [0, 0, 0], "skill_points": level,
		"level_order": g.Data.HEROES[kind].level_order, "is_player": is_player,
	}


# ===========================================================================
# data tables
# ===========================================================================
func _test_data() -> void:
	var D = g.Data
	_check(int(D.MAX_LEVEL) == 15, "MAX_LEVEL is 15")
	_check(D.SKILL_MAX_RANKS == [6, 6, 3], "rank caps 6/6/3")
	_check(D.ULT_LEVELS == [4, 8, 12], "ultimate gates at 4/8/12")
	_check((D.SKILL_ORDER as Array).size() == 15, "auto-level plan has one entry per level")
	_check(_prefix_counts(D.SKILL_ORDER, 15) == [6, 6, 3], "plan spends exactly 6/6/3 ranks")
	for hk in D.HEROES.keys():
		var hd: Dictionary = D.HEROES[hk]
		_check(hd.has("level_order") and (hd.level_order as Array) == D.SKILL_ORDER, "%s has the default level_order plan" % hk)
		var sks: Array = hd.skills
		_check(sks.size() == 3, "%s has three skills" % hk)
		for k in range(3):
			var sk: Dictionary = sks[k]
			var cap: int = int(D.SKILL_MAX_RANKS[k])
			for bad in ["dmg", "dmg_lvl", "shield", "shield_lvl", "heal", "heal_lvl"]:
				_check(not sk.has(bad), "%s skill %d drops legacy field %s" % [hk, k + 1, bad])
			var tables: int = 0
			for tkey in ["dmg_ranks", "shield_ranks", "heal_ranks"]:
				if not sk.has(tkey):
					continue
				tables += 1
				var arr: Array = sk[tkey]
				_check(arr.size() == cap, "%s skill %d %s size matches cap %d" % [hk, k + 1, tkey, cap])
				for i in range(1, arr.size()):
					_check(float(arr[i]) > float(arr[i - 1]), "%s skill %d %s rises per rank" % [hk, k + 1, tkey])
			_check(tables >= 1, "%s skill %d has a ranked value table" % [hk, k + 1])
			if str(sk.type) == "heal":
				_check(sk.has("heal_ranks"), "%s heal skill has heal_ranks" % hk)
	_check((D.HEROES.tide.skills[1] as Dictionary).has("shield_ranks"), "Wave Step has shield_ranks")
	# rank-scaled values (rank 1 equals the old level-1 damage)
	var br: Array = D.HEROES.bramble.skills
	_check(_near(D.skill_rank_value(br[0], "dmg", 1), 62.0), "Thorn Shot rank 1 = 62")
	_check(_near(D.skill_rank_value(br[0], "dmg", 2), 84.0), "Thorn Shot rank 2 = 84")
	_check(_near(D.skill_rank_value(br[0], "dmg", 6), 172.0), "Thorn Shot rank 6 = 172")
	_check(_near(D.skill_rank_value(br[1], "dmg", 1), 30.0) and _near(D.skill_rank_value(br[1], "dmg", 6), 90.0), "Vine Dash 30..90")
	_check(_near(D.skill_rank_value(br[2], "dmg", 1), 60.0) and _near(D.skill_rank_value(br[2], "dmg", 3), 175.0), "Bloom Burst 60..175")
	var em: Array = D.HEROES.ember.skills
	_check(_near(D.skill_rank_value(em[0], "dmg", 1), 58.0) and _near(D.skill_rank_value(em[0], "dmg", 2), 78.0) and _near(D.skill_rank_value(em[0], "dmg", 6), 158.0), "Flame Slash 58/78..158")
	_check(_near(D.skill_rank_value(em[1], "dmg", 1), 42.0) and _near(D.skill_rank_value(em[1], "dmg", 6), 107.0), "Blaze Dash 42..107")
	_check(_near(D.skill_rank_value(em[2], "dmg", 1), 64.0) and _near(D.skill_rank_value(em[2], "dmg", 3), 184.0), "Cinder Ring 64..184")
	var td: Array = D.HEROES.tide.skills
	_check(_near(D.skill_rank_value(td[0], "dmg", 1), 62.0) and _near(D.skill_rank_value(td[0], "dmg", 6), 172.0), "Tide Bolt 62..172")
	_check(_near(D.skill_rank_value(td[1], "dmg", 1), 18.0) and _near(D.skill_rank_value(td[1], "dmg", 2), 25.0) and _near(D.skill_rank_value(td[1], "dmg", 6), 53.0), "Wave Step damage 18/25..53")
	_check(_near(D.skill_rank_value(td[1], "shield", 1), 50.0) and _near(D.skill_rank_value(td[1], "shield", 2), 72.0) and _near(D.skill_rank_value(td[1], "shield", 6), 160.0), "Wave Step shield 50/72..160")
	_check(_near(D.skill_rank_value(td[2], "heal", 1), 55.0) and _near(D.skill_rank_value(td[2], "heal", 2), 115.0) and _near(D.skill_rank_value(td[2], "heal", 3), 180.0), "Ebb and Flow heal 55/115/180")
	# rank <= 0, missing tables and overflow ranks
	_check(_near(D.skill_rank_value(td[0], "dmg", 0), 0.0), "rank 0 has no value")
	_check(_near(D.skill_rank_value(td[0], "dmg", -2), 0.0), "negative rank has no value")
	_check(_near(D.skill_rank_value(td[0], "dmg", 99), 172.0), "rank above table clamps to max")
	_check(_near(D.skill_rank_value(td[0], "shield", 1), 0.0), "missing table returns 0")
	_check(_near(D.skill_rank_value(td[2], "dmg", 1), 0.0), "heal skill has no damage table")
	# XP curve
	_check(_near(D.xp_needed(1), 80.0), "xp_needed(1) = 80")
	var total: float = 0.0
	for lv in range(1, 15):
		_check(_near(D.xp_needed(lv), 80.0 + 30.0 * float(lv - 1)), "xp_needed(%d) linear" % lv)
		if lv > 1:
			_check(D.xp_needed(lv) > D.xp_needed(lv - 1), "xp curve rises")
		total += D.xp_needed(lv)
	_check(_near(total, 3850.0, 0.01), "total XP to level 15 is 3850 (80..310 per level)")
	_check(D.xp_needed(15) > 0.0, "xp_needed(15) defined for the max-level clamp")


# ===========================================================================
# fresh match state
# ===========================================================================
func _test_fresh_state() -> void:
	g.auto_level = false
	g.debug_autoplay = false
	g.start_match()
	var p = g.player
	_check(int(p.level) == 1 and int(p.skill_points) == 1 and p.ranks == [0, 0, 0], "manual fresh player starts L1 with 1 point and no ranks")
	for i in range(1, g.heroes.size()):
		var b = g.heroes[i]
		_check(int(b.level) == 1 and int(b.skill_points) == 0 and b.ranks == [1, 0, 0], "fresh bot %d auto-learns skill 1" % i)
	# auto_level persists across restarts and auto-spends the player's point
	g.auto_level = true
	g.start_match()
	_check(g.auto_level == true, "auto_level persists across restart")
	_check(g.player.ranks == [1, 0, 0] and int(g.player.skill_points) == 0, "auto_level player auto-learns skill 1 on a new match")
	g._add_xp(g.player, g.Data.xp_needed(1))
	_check(int(g.player.level) == 2 and g.player.ranks == [1, 1, 0] and int(g.player.skill_points) == 0, "auto_level player auto-learns on level up")
	g.start_match()
	_check(g.auto_level == true and g.player.ranks == [1, 0, 0], "auto_level still applies on the next restart")
	# debug autoplay also auto-levels even with auto_level off
	g.auto_level = false
	g.debug_autoplay = true
	g.start_match()
	_check(g.player.ranks == [1, 0, 0] and int(g.player.skill_points) == 0, "debug-autoplay player auto-levels")
	g.debug_autoplay = false
	_scenario()
	_check(g.player.ranks == [0, 0, 0] and int(g.player.skill_points) == 1, "manual scenario starts with a banked point")


# ===========================================================================
# auto-level plan
# ===========================================================================
func _test_auto_level_plan() -> void:
	var D = g.Data
	# plan checkpoints
	var checkpoints := {
		1: [1, 0, 0], 2: [1, 1, 0], 3: [2, 1, 0], 4: [2, 1, 1], 7: [5, 1, 1],
		8: [5, 1, 2], 9: [6, 1, 2], 12: [6, 3, 3], 15: [6, 6, 3],
	}
	for lv in checkpoints.keys():
		var h := _hero_at("bramble", int(lv), false)
		g._auto_level_hero(h)
		_check(h.ranks == checkpoints[lv], "auto-level plan at L%d = %s (got %s)" % [int(lv), str(checkpoints[lv]), str(h.ranks)])
		_check(int(h.skill_points) == 0, "auto-level spends every point at L%d" % int(lv))
		_check(int(h.ranks[0]) + int(h.ranks[1]) + int(h.ranks[2]) == int(lv), "auto-level ranks sum to level at L%d" % int(lv))
		_check(int(h.ranks[2]) <= g._ult_unlocked_ranks(int(lv)), "auto-level respects ult gates at L%d" % int(lv))
	# every level 1..15 in order holds invariants and never wastes points
	for lv in range(1, 16):
		var hp := _hero_at("tide", lv, false)
		g._auto_level_hero(hp)
		_check(int(hp.skill_points) == 0 and int(hp.ranks[0]) + int(hp.ranks[1]) + int(hp.ranks[2]) == lv, "tide auto-level L%d spends all %d points" % [lv, lv])
		for k in range(3):
			_check(int(hp.ranks[k]) <= int(D.SKILL_MAX_RANKS[k]), "tide L%d rank %d within cap" % [lv, k + 1])
	# manual mismatch: plan catches up to the desired prefix (L6 desired [4,1,1])
	var hm := _hero_at("bramble", 6, true)
	hm.ranks = [1, 1, 1]
	hm.skill_points = 3
	g._auto_level_hero(hm)
	_check(hm.ranks == [4, 1, 1] and int(hm.skill_points) == 0, "auto-level catches up a manual mismatch toward the L6 plan (got %s)" % str(hm.ranks))
	# L9 desired [6,1,2] with 6 banked points
	var hm2 := _hero_at("bramble", 9, true)
	hm2.ranks = [1, 1, 1]
	hm2.skill_points = 6
	g._auto_level_hero(hm2)
	_check(hm2.ranks == [6, 1, 2] and int(hm2.skill_points) == 0, "auto-level fills the L9 plan from a manual spread (got %s)" % str(hm2.ranks))
	# fallback: desired prefix already met (out-of-order manual ranks), so the
	# scan falls through to the first learnable skill in plan order
	var hm3 := _hero_at("bramble", 1, true)
	hm3.ranks = [1, 1, 0]
	hm3.skill_points = 1
	g._auto_level_hero(hm3)
	_check(hm3.ranks == [2, 1, 0] and int(hm3.skill_points) == 0, "auto-level falls back to the first learnable skill (got %s)" % str(hm3.ranks))
	# no points -> no change; maxed out -> points stay banked
	var hm4 := _hero_at("bramble", 15, true)
	hm4.ranks = [6, 6, 3]
	hm4.skill_points = 0
	g._auto_level_hero(hm4)
	_check(hm4.ranks == [6, 6, 3] and int(hm4.skill_points) == 0, "auto-level is a no-op when complete")
	# lazy spend in _update_heroes: bots only, manual player keeps their points
	_scenario()
	var bot = g.heroes[3]
	bot.level = 1
	bot.ranks = [0, 0, 0]
	bot.skill_points = 1
	var p = g.player
	_check(p.ranks == [0, 0, 0] and int(p.skill_points) == 1, "manual player starts the lazy test with a banked point")
	g._update_heroes(DT)
	_check(bot.ranks == [1, 0, 0] and int(bot.skill_points) == 0, "bot lazily spends points in _update_heroes")
	_check(p.ranks == [0, 0, 0] and int(p.skill_points) == 1, "manual player keeps points through _update_heroes")
	# auto ON: the player's banked points are spent lazily too
	g.auto_level = true
	p.level = 3
	p.ranks = [0, 0, 0]
	p.skill_points = 3
	g._update_heroes(DT)
	_check(p.ranks == [2, 1, 0] and int(p.skill_points) == 0, "auto-level player spends lazily in _update_heroes (got %s)" % str(p.ranks))
	# debug autoplay does the same
	_scenario()
	g.debug_autoplay = true
	p = g.player
	p.level = 4
	p.ranks = [0, 0, 0]
	p.skill_points = 4
	g._update_heroes(DT)
	_check(p.ranks == [2, 1, 1] and int(p.skill_points) == 0, "autoplay player spends lazily in _update_heroes (got %s)" % str(p.ranks))
	g.debug_autoplay = false


# ===========================================================================
# player upgrade controls: "+" badges, keys 4/5/6, guards
# ===========================================================================
func _test_player_upgrades() -> void:
	# --- badge tap upgrades and takes priority over the skill button ---
	_scenario()
	var p = g.player
	var skills: Array = l.skills
	var up_off: Vector2 = l.up_off
	_tap(skills[0] + up_off)
	_check(p.ranks == [1, 0, 0] and int(p.skill_points) == 0, "tapping the S1 + badge learns skill 1")
	_check(g.aim_skill == -1, "badge tap does not start aiming")
	_check(float(g.skill_up_flash[0]) > 0.39, "rank up flashes the button")
	_check(_ftext_has("THORN SHOT RANK 1"), "rank-up floating text names skill and rank")
	_step(0.2)
	_check(float(g.skill_up_flash[0]) > 0.1 and float(g.skill_up_flash[0]) < 0.3, "rank-up flash decays")
	_step(0.3)
	_check(_near(float(g.skill_up_flash[0]), 0.0), "rank-up flash expires")
	# --- without points the badge denies and does not steal a skill button tap ---
	g.ftexts.clear()
	_tap(skills[1] + up_off)
	_check(p.ranks == [1, 0, 0], "locked badge without points does not upgrade")
	_check(g.aim_skill == -1 and float(g.skill_flash[1]) > 0.0, "tapping a locked skill badge falls through to the skill denial")
	_check(_ftext_has("NO SKILL POINT"), "locked skill without points shows NO SKILL POINT")
	# --- a banked point + tapping the locked skill body explains the + badge ---
	_scenario()
	p = g.player
	g.ftexts.clear()
	_tap(skills[1])
	_check(g.aim_skill == -1 and float(g.skill_flash[1]) > 0.0, "tapping an unlearned skill with a point is denied")
	_check(_ftext_has("SKILL NOT LEARNED - TAP +"), "denial text points at the + badge")
	# an edge tap inside BOTH the skill hit area and the unavailable badge circle
	# still activates the skill underneath
	_check(p.ranks == [0, 0, 0], "no rank changed from denied taps")
	p.ranks = [1, 0, 0]
	p.skill_points = 0
	var edge_pos: Vector2 = skills[0] + up_off.normalized() * (float(l.skill_r) + 3.0)
	_check(edge_pos.distance_to(skills[0] + up_off) <= float(l.up_r), "edge tap sits inside the badge hit radius")
	g._touch_down(0, edge_pos)
	_check(g.aim_skill == 0, "edge tap on an unavailable badge still starts aiming")
	_check(p.ranks == [1, 0, 0], "edge tap did not alter ranks")
	g._cancel_aim()
	g._touch_up(0, edge_pos)
	# --- keyboard 4/5/6 and keypad equivalents ---
	_scenario()
	p = g.player
	_press(KEY_4)
	_check(p.ranks == [1, 0, 0] and int(p.skill_points) == 0, "key 4 learns skill 1")
	_press(KEY_5)
	_check(p.ranks == [1, 0, 0] and float(g.skill_flash[1]) > 0.0, "key 5 without points is denied")
	_check(_ftext_has("NO SKILL POINT"), "NO SKILL POINT denial text")
	p.skill_points = 2
	_press(KEY_KP_5)
	_check(p.ranks == [1, 1, 0] and int(p.skill_points) == 1, "numpad 5 learns skill 2")
	_press(KEY_KP_4)
	_check(p.ranks == [2, 1, 0] and int(p.skill_points) == 0, "numpad 4 ranks skill 1")
	_check(_ftext_has("THORN SHOT RANK 2"), "rank-up text for skill 1 rank 2")
	# --- aiming blocks upgrades ---
	_scenario()
	p = g.player
	p.ranks = [1, 0, 0]
	p.skill_points = 1
	g._touch_down(0, skills[0])
	_check(g.aim_skill == 0, "holding learned skill 1 starts aiming")
	_check(g._upgrade_skill(1) == false and p.ranks == [1, 0, 0] and int(p.skill_points) == 1, "_upgrade_skill is blocked while aiming")
	_press(KEY_5)
	_check(p.ranks == [1, 0, 0] and int(p.skill_points) == 1, "upgrade keys are ignored while aiming")
	g._touch_down(1, skills[1] + up_off)
	_check(p.ranks == [1, 0, 0], "badge taps only cancel the active aim")
	_check(g.aim_skill == -1, "second finger cancels the aim")
	g._touch_up(1, skills[1] + up_off)
	g._touch_up(0, skills[0])
	# --- dead, autoplay, paused and ended block upgrades ---
	_scenario()
	p = g.player
	p.alive = false
	_check(g._upgrade_skill(0) == false and p.ranks == [0, 0, 0], "_upgrade_skill blocked while dead")
	_tap(skills[0] + up_off)
	_check(p.ranks == [0, 0, 0] and int(p.skill_points) == 1, "badge tap blocked while dead")
	p.alive = true
	_scenario()
	p = g.player
	g.debug_autoplay = true
	_check(g._upgrade_skill(0) == false and p.ranks == [0, 0, 0], "_upgrade_skill blocked under autoplay")
	_tap(skills[0] + up_off)
	_check(p.ranks == [0, 0, 0], "badge tap blocked under autoplay")
	g.debug_autoplay = false
	_scenario()
	p = g.player
	g._set_paused(true)
	_check(g._upgrade_skill(0) == false and p.ranks == [0, 0, 0], "_upgrade_skill blocked while paused")
	_press(KEY_4)
	_check(p.ranks == [0, 0, 0], "upgrade key blocked while paused")
	g._set_paused(false)
	_tap(skills[0] + up_off)
	_check(p.ranks == [1, 0, 0], "badge works again after resuming")
	g._end_match()
	_check(g._upgrade_skill(1) == false, "_upgrade_skill blocked after the match ends")
	# --- leveling a fresh manual player banks one point per level ---
	_scenario()
	p = g.player
	g._add_xp(p, g.Data.xp_needed(1) + g.Data.xp_needed(2) + g.Data.xp_needed(3))
	_check(int(p.level) == 4 and p.ranks == [0, 0, 0] and int(p.skill_points) == 4, "manual player banks 4 points at level 4")
	g._update_heroes(DT)
	_check(p.ranks == [0, 0, 0] and int(p.skill_points) == 4, "manual player keeps banked points until tapped")
	# spend all four: S1 x2, S2 x1, ult x1
	_tap(skills[0] + up_off)
	_tap(skills[0] + up_off)
	_tap(skills[1] + up_off)
	_tap(skills[2] + up_off)
	_check(p.ranks == [2, 1, 1] and int(p.skill_points) == 0, "four badge taps spend four points (got %s, %d left)" % [str(p.ranks), int(p.skill_points)])


# ===========================================================================
# ultimate gates and max-rank denials
# ===========================================================================
func _test_ult_gates() -> void:
	_scenario()
	var p = g.player
	var skills: Array = l.skills
	p.level = 3
	p.ranks = [1, 1, 0]
	p.skill_points = 1
	_check(g._can_upgrade_skill(p, 2) == false, "ultimate locked before level 4")
	_check(g._upgrade_skill(2) == false and p.ranks[2] == 0 and int(p.skill_points) == 1, "ultimate upgrade denied before level 4")
	_check(_ftext_has("ULTIMATE AT LV 4"), "ult denial names the level 4 gate")
	g.ftexts.clear()
	g._cancel_aim()
	_tap(skills[2])
	_check(g.aim_skill == -1 and float(g.skill_flash[2]) > 0.0, "tapping locked ultimate is denied")
	_check(_ftext_has("ULTIMATE AT LV 4"), "locked ultimate tap names the gate")
	# level 4 unlocks rank 1
	p.level = 4
	_check(g._can_upgrade_skill(p, 2) == true, "ultimate unlocks at level 4")
	_check(g._upgrade_skill(2) == true and p.ranks == [1, 1, 1] and int(p.skill_points) == 0, "ultimate rank 1 learned at level 4")
	_check(g._can_upgrade_skill(p, 2) == false, "second ult rank still locked after rank 1")
	# level 7 denies rank 2 until level 8
	p.level = 7
	p.skill_points = 1
	_check(g._upgrade_denial(p, 2) == "ULTIMATE AT LV 8", "denial at level 7 names level 8")
	_check(g._upgrade_skill(2) == false and p.ranks[2] == 1, "ultimate rank 2 denied at level 7")
	p.level = 8
	_check(g._can_upgrade_skill(p, 2) == true, "ultimate rank 2 unlocks at level 8")
	_check(g._upgrade_skill(2) == true and p.ranks[2] == 2 and int(p.skill_points) == 0, "ultimate rank 2 learned at level 8")
	# level 11 denies rank 3 until level 12
	p.level = 11
	p.skill_points = 1
	_check(g._upgrade_denial(p, 2) == "ULTIMATE AT LV 12", "denial at level 11 names level 12")
	_check(g._upgrade_skill(2) == false and p.ranks[2] == 2, "ultimate rank 3 denied at level 11")
	p.level = 12
	_check(g._can_upgrade_skill(p, 2) == true, "ultimate rank 3 unlocks at level 12")
	_check(g._upgrade_skill(2) == true and p.ranks[2] == 3 and int(p.skill_points) == 0, "ultimate rank 3 learned at level 12")
	# maxed ultimate
	p.level = 15
	p.skill_points = 2
	g.ftexts.clear()
	_check(g._can_upgrade_skill(p, 2) == false, "rank 3 ultimate is capped")
	_check(g._upgrade_denial(p, 2) == "SKILL MAXED", "maxed ultimate denial text")
	_check(g._upgrade_skill(2) == false and p.ranks[2] == 3 and int(p.skill_points) == 2, "maxed ultimate keeps points")
	_check(_ftext_has("SKILL MAXED"), "maxed ultimate floating text")
	# maxed normal skill
	p.ranks = [6, 1, 3]
	p.skill_points = 2
	_check(g._can_upgrade_skill(p, 0) == false, "rank 6 skill 1 is capped")
	_check(g._upgrade_denial(p, 0) == "SKILL MAXED", "maxed skill denial text")
	g.ftexts.clear()
	g._cancel_aim()
	_press(KEY_4)
	_check(p.ranks[0] == 6 and int(p.skill_points) == 2, "maxed skill key press keeps points")
	_check(_ftext_has("SKILL MAXED"), "maxed skill key press shows denial")
	# normal skills are not gated by hero level
	_scenario()
	p = g.player
	p.ranks = [0, 0, 0]
	p.skill_points = 1
	_check(g._can_upgrade_skill(p, 1) == true, "skill 2 is learnable at level 1")
	_check(g._can_upgrade_skill(p, 0) == true, "skill 1 is learnable at level 1")


# ===========================================================================
# AUTO toggle
# ===========================================================================
func _test_auto_toggle() -> void:
	# tap the AUTO pill
	_scenario()
	var p = g.player
	var auto_c: Vector2 = (l.auto as Rect2).get_center()
	g._toggle_auto_level()
	_check(g.auto_level == true, "tapping AUTO turns auto-level on")
	_check(float(g.auto_flash) > 0.29, "AUTO toggle flashes")
	_check(_ftext_has("AUTO LEVEL ON"), "AUTO ON floating text")
	_check(p.ranks == [1, 0, 0] and int(p.skill_points) == 0, "turning AUTO on spends the saved point")
	g._cancel_aim()
	_step(0.35)
	_check(_near(float(g.auto_flash), 0.0), "AUTO flash expires")
	# T key toggles back off
	_press(KEY_T)
	_check(g.auto_level == false, "T turns auto-level off")
	_check(_ftext_has("AUTO LEVEL OFF"), "AUTO OFF floating text")
	# saved points are spent when toggling ON with T
	_scenario()
	p = g.player
	p.level = 5
	p.ranks = [1, 1, 0]
	p.skill_points = 3
	_press(KEY_T)
	_check(g.auto_level == true, "T turns auto-level on")
	_check(p.ranks == [3, 1, 1] and int(p.skill_points) == 0, "T AUTO ON spends saved points on the L5 plan (got %s)" % str(p.ranks))
	# auto ON auto-spends future level-ups; OFF banks them again
	g._add_xp(p, g.Data.xp_needed(int(p.level)))
	_check(int(p.level) == 6 and p.ranks == [4, 1, 1] and int(p.skill_points) == 0, "AUTO ON auto-learns on level up (got %s)" % str(p.ranks))
	_press(KEY_T)
	_check(g.auto_level == false, "T toggles auto-level off again")
	g._add_xp(p, g.Data.xp_needed(int(p.level)))
	_check(int(p.level) == 7 and p.ranks == [4, 1, 1] and int(p.skill_points) == 1, "AUTO OFF banks the level-7 point")
	# toggling is allowed while dead
	_scenario()
	p = g.player
	p.alive = false
	g._toggle_auto_level()
	_check(g.auto_level == true, "AUTO can be toggled while dead")
	g._toggle_auto_level()
	_check(g.auto_level == false, "AUTO toggles back off while dead")
	# autoplay blocks the toggle
	_scenario()
	g.debug_autoplay = true
	g._toggle_auto_level()
	_check(g.auto_level == false, "AUTO toggle is blocked under autoplay")
	_press(KEY_T)
	_check(g.auto_level == false, "T is blocked under autoplay")
	g.debug_autoplay = false
	# AUTO OFF: manual player banks points and does not auto-spend
	_scenario()
	p = g.player
	g._add_xp(p, g.Data.xp_needed(1) + g.Data.xp_needed(2))
	_check(int(p.level) == 3 and p.ranks == [0, 0, 0] and int(p.skill_points) == 3, "manual level-ups bank points while AUTO is off")
	g._update_heroes(DT)
	g._update_heroes(DT)
	_check(p.ranks == [0, 0, 0] and int(p.skill_points) == 3, "AUTO OFF keeps banked points through updates")
	# clicking outside the AUTO pill does not toggle
	_scenario()
	_tap(Vector2(float((l.auto as Rect2).end.x) + 12.0, (l.auto as Rect2).get_center().y))
	_check(g.auto_level == false, "tap outside the AUTO pill does not toggle")


# ===========================================================================
# rank-scaled combat values (independent of hero level)
# ===========================================================================
func _test_rank_scaling() -> void:
	# --- Bramble Thorn Shot: rank 1 = 62 at level 1 and level 9; rank 2 = 84 ---
	_scenario()
	var p = g.player
	p.kind = "bramble"
	p.level = 1
	p.ranks = [1, 0, 0]
	p.skill_points = 0
	p.cd = [0.0, 0.0, 0.0]
	g._player_cast(0, Vector2(1.0, 0.0))
	var shots: Array = _skill_shots()
	_check(shots.size() == 1, "Thorn Shot spawns one line projectile")
	if shots.size() == 1:
		_check(_near(float(shots[0].dmg), 62.0), "Thorn Shot rank 1 deals 62 at level 1 (got %.1f)" % float(shots[0].dmg))
	g.projectiles.clear()
	p.level = 9
	p.cd = [0.0, 0.0, 0.0]
	g._player_cast(0, Vector2(1.0, 0.0))
	shots = _skill_shots()
	if shots.size() == 1:
		_check(_near(float(shots[0].dmg), 62.0), "Thorn Shot rank 1 still deals 62 at level 9 (got %.1f)" % float(shots[0].dmg))
	g.projectiles.clear()
	p.ranks = [2, 0, 0]
	p.cd = [0.0, 0.0, 0.0]
	g._player_cast(0, Vector2(1.0, 0.0))
	shots = _skill_shots()
	if shots.size() == 1:
		_check(_near(float(shots[0].dmg), 84.0), "Thorn Shot rank 2 deals 84 (got %.1f)" % float(shots[0].dmg))
	g.projectiles.clear()
	p.ranks = [6, 0, 0]
	p.cd = [0.0, 0.0, 0.0]
	g._player_cast(0, Vector2(1.0, 0.0))
	shots = _skill_shots()
	if shots.size() == 1:
		_check(_near(float(shots[0].dmg), 172.0), "Thorn Shot rank 6 deals 172 (got %.1f)" % float(shots[0].dmg))
	# --- Ember Flame Slash: rank 1 = 58, rank 2 = 78 at level 10 ---
	_scenario()
	p = g.player
	p.kind = "ember"
	p.pos = STAGE
	p.level = 1
	p.ranks = [1, 0, 0]
	p.skill_points = 0
	p.cd = [0.0, 0.0, 0.0]
	var m = _dummy_minion(1, STAGE + Vector2(30.0, 0.0))
	g._player_cast(0, Vector2(1.0, 0.0))
	_check(_near(float(m.hp), 99999.0 - 58.0, 0.05), "Flame Slash rank 1 hits for 58 (hp %.1f)" % float(m.hp))
	p.level = 10
	p.ranks = [2, 0, 0]
	p.cd = [0.0, 0.0, 0.0]
	m.hp = 99999.0
	g._player_cast(0, Vector2(1.0, 0.0))
	_check(_near(float(m.hp), 99999.0 - 78.0, 0.05), "Flame Slash rank 2 hits for 78 at level 10 (hp %.1f)" % float(m.hp))
	# --- Tide Wave Step: dmg 18/25, shield 50/72, independent of level ---
	_scenario()
	p = g.player
	p.kind = "tide"
	p.level = 1
	p.max_hp = g.Data.hero_max_hp("tide", 1)
	p.hp = p.max_hp
	p.shield = 0.0
	p.ranks = [0, 1, 0]
	p.skill_points = 0
	p.cd = [0.0, 0.0, 0.0]
	var m2 = _dummy_minion(1, STAGE + Vector2(10.0, 0.0))
	g._player_cast(1, Vector2(1.0, 0.0))
	_check(_near(float(m2.hp), 99999.0 - 18.0, 0.05), "Wave Step rank 1 hits for 18 (hp %.1f)" % float(m2.hp))
	_check(_near(float(p.shield), 50.0), "Wave Step rank 1 grants 50 shield (got %.1f)" % float(p.shield))
	p.pos = STAGE
	p.level = 12
	p.ranks = [0, 2, 0]
	p.cd = [0.0, 0.0, 0.0]
	p.shield = 0.0
	m2.hp = 99999.0
	g._player_cast(1, Vector2(1.0, 0.0))
	_check(_near(float(m2.hp), 99999.0 - 25.0, 0.05), "Wave Step rank 2 hits for 25 at level 12 (hp %.1f)" % float(m2.hp))
	_check(_near(float(p.shield), 72.0), "Wave Step rank 2 grants 72 shield (got %.1f)" % float(p.shield))
	p.ranks = [0, 6, 0]
	p.cd = [0.0, 0.0, 0.0]
	p.shield = 0.0
	g._cast_skill(p, 1, Vector2(1.0, 0.0), p.pos)
	_check(_near(float(p.shield), 160.0), "Wave Step rank 6 grants 160 shield (got %.1f)" % float(p.shield))
	# --- Tide Ebb and Flow: heal 55 / 115 / 180 ---
	_scenario()
	p = g.player
	p.kind = "tide"
	p.pos = STAGE
	p.level = 1
	p.max_hp = g.Data.hero_max_hp("tide", 1)
	p.ranks = [0, 0, 1]
	p.skill_points = 0
	p.hp = p.max_hp - 300.0
	var base_hp: float = float(p.hp)
	_check(g._cast_skill(p, 2, Vector2.RIGHT, p.pos) == true, "Ebb and Flow rank 1 casts")
	_check(_near(float(p.hp), base_hp + 55.0, 0.05), "Ebb and Flow rank 1 heals 55 (gained %.1f)" % (float(p.hp) - base_hp))
	p.cd = [0.0, 0.0, 0.0]
	p.level = 8
	p.ranks = [0, 0, 2]
	p.hp = p.max_hp - 300.0
	base_hp = float(p.hp)
	_check(g._cast_skill(p, 2, Vector2.RIGHT, p.pos) == true, "Ebb and Flow rank 2 casts")
	_check(_near(float(p.hp), base_hp + 115.0, 0.05), "Ebb and Flow rank 2 heals 115 at level 8 (gained %.1f)" % (float(p.hp) - base_hp))
	p.cd = [0.0, 0.0, 0.0]
	p.level = 12
	p.ranks = [0, 0, 3]
	p.hp = p.max_hp - 300.0
	base_hp = float(p.hp)
	_check(g._cast_skill(p, 2, Vector2.RIGHT, p.pos) == true, "Ebb and Flow rank 3 casts")
	_check(_near(float(p.hp), base_hp + 180.0, 0.05), "Ebb and Flow rank 3 heals 180 (gained %.1f)" % (float(p.hp) - base_hp))


# ===========================================================================
# locked casts and denials
# ===========================================================================
func _test_locked_casting() -> void:
	_scenario()
	var p = g.player
	var skills: Array = l.skills
	_check(g._cast_skill(p, 0, Vector2.RIGHT, p.pos) == false and _near(float(p.cd[0]), 0.0), "rank-0 _cast_skill is refused")
	_check(_skill_shots().size() == 0, "locked cast spawns no projectile")
	g._player_cast(0, Vector2(1.0, 0.0))
	_check(_near(float(p.cd[0]), 0.0) and _near(float(g.skill_flash[0]), 0.25), "_player_cast failure flashes the button")
	_tap(skills[0])
	_check(g.aim_skill == -1 and _near(float(g.skill_flash[0]), 0.3), "tapping an unlearned skill is denied")
	_check(_ftext_has("SKILL NOT LEARNED - TAP +"), "unlearned denial with a banked point")
	# no points -> NO SKILL POINT
	g.ftexts.clear()
	p.skill_points = 0
	_tap(skills[1])
	_check(g.aim_skill == -1 and float(g.skill_flash[1]) > 0.0, "unlearned skill without points is denied")
	_check(_ftext_has("NO SKILL POINT"), "NO SKILL POINT denial")
	# learned skill 1 works and denials do not consume cooldowns
	p.ranks = [1, 0, 0]
	p.skill_points = 0
	p.cd = [0.0, 0.0, 0.0]
	g.projectiles.clear()
	_tap(skills[0])
	_check(g.aim_skill == -1 and _near(float(p.cd[0]), 5.0), "tapping learned skill 1 casts and starts its cooldown")
	_check(_skill_shots().size() == 1, "learned skill 1 spawned its projectile")
	_check(_near(float(p.cd[1]), 0.0), "denied skills never started cooldowns")
	if g.aim_skill >= 0:
		g._cancel_aim()
	# locked ultimate on a fresh tide hero cannot cast
	_scenario()
	p = g.player
	p.kind = "tide"
	p.ranks = [1, 0, 0]
	p.skill_points = 0
	p.hp = float(p.max_hp) * 0.2
	var hp0: float = float(p.hp)
	_check(g._cast_skill(p, 2, Vector2.RIGHT, p.pos) == false, "locked Ebb and Flow cannot cast")
	_check(_near(float(p.cd[2]), 0.0) and _near(float(p.hp), hp0), "locked heal starts no cooldown and heals nothing")


# ===========================================================================
# bots skip rank-0 skills in every situation
# ===========================================================================
func _test_bot_skips_locked() -> void:
	# --- Ember bot: all locked -> never casts; skill 1 learned -> Flame Slash ---
	_scenario()
	var p = g.player
	var ember_bot = g.heroes[3]
	ember_bot.alive = true
	ember_bot.kind = "ember"
	ember_bot.pos = STAGE + Vector2(30.0, 0.0)
	ember_bot.hp = float(ember_bot.max_hp)
	ember_bot.ranks = [0, 0, 0]
	ember_bot.skill_points = 0
	ember_bot.cd = [0.0, 0.0, 0.0]
	g.minions.clear()
	g.zones.clear()
	g.projectiles.clear()
	_check(g._bot_use_skills(ember_bot, p) == false, "bot with no learned skills casts nothing")
	_check(_near(float(ember_bot.cd[0]), 0.0) and _near(float(ember_bot.cd[1]), 0.0) and _near(float(ember_bot.cd[2]), 0.0), "no cooldown consumed by locked skills")
	_check(g.zones.size() == 0 and _skill_shots().size() == 0, "no zones or projectiles from locked skills")
	ember_bot.ranks = [1, 0, 0]
	ember_bot.cd = [0.0, 0.0, 0.0]
	_check(g._bot_use_skills(ember_bot, p) == true, "bot with Flame Slash learned casts it")
	_check(_near(float(ember_bot.cd[0]), 4.5) and _near(float(ember_bot.cd[1]), 0.0) and _near(float(ember_bot.cd[2]), 0.0), "only skill 1 goes on cooldown")
	# --- Bramble bot: skill 1 locked, dash learned -> no Thorn Shot, dashes instead ---
	_scenario()
	p = g.player
	var br_bot = g.heroes[5]
	br_bot.alive = true
	br_bot.kind = "bramble"
	br_bot.pos = STAGE + Vector2(100.0, 0.0)
	br_bot.hp = float(br_bot.max_hp)
	br_bot.ranks = [0, 1, 0]
	br_bot.skill_points = 0
	br_bot.cd = [0.0, 0.0, 0.0]
	g.minions.clear()
	g.projectiles.clear()
	_check(g._bot_use_skills(br_bot, p) == true, "bramble bot with only Vine Dash casts")
	_check(_near(float(br_bot.cd[0]), 0.0) and float(br_bot.cd[1]) > 0.0, "locked Thorn Shot skipped in favor of Vine Dash")
	_check(_skill_shots().size() == 0, "locked Thorn Shot fired no projectile")
	br_bot.pos = STAGE + Vector2(100.0, 0.0)
	br_bot.ranks = [1, 0, 0]
	br_bot.cd = [0.0, 0.0, 0.0]
	_check(g._bot_use_skills(br_bot, p) == true, "bramble bot with only Thorn Shot casts")
	_check(_skill_shots().size() == 1 and float(br_bot.cd[0]) > 0.0 and _near(float(br_bot.cd[1]), 0.0), "learned Thorn Shot fires and locked dash stays idle")
	# --- Tide bot retreat panic: locked ult / dash do nothing, learned ones fire ---
	_scenario()
	p = g.player
	p.pos = STAGE
	var td_bot = g.heroes[4]
	td_bot.alive = true
	td_bot.kind = "tide"
	td_bot.pos = STAGE + Vector2(40.0, 0.0)
	td_bot.hp = float(td_bot.max_hp) * 0.2
	td_bot.ranks = [1, 0, 0]
	td_bot.skill_points = 0
	td_bot.cd = [0.0, 0.0, 0.0]
	td_bot.ai_state = "retreat"
	td_bot.ai_skill_wait = 0.0
	td_bot.level = 4
	var low_hp: float = float(td_bot.hp)
	g._bot_control(td_bot, DT)
	_check(_near(float(td_bot.cd[2]), 0.0) and _near(float(td_bot.hp), low_hp), "retreating tide bot with locked ult does not heal")
	_check(_near(float(td_bot.cd[1]), 0.0), "retreating tide bot with locked dash does not dash")
	td_bot.alive = true
	td_bot.pos = STAGE + Vector2(40.0, 0.0)
	td_bot.hp = float(td_bot.max_hp) * 0.2
	td_bot.ranks = [1, 0, 1]
	td_bot.cd = [0.0, 0.0, 0.0]
	td_bot.ai_state = "retreat"
	td_bot.ai_skill_wait = 0.0
	g._bot_control(td_bot, DT)
	_check(float(td_bot.cd[2]) > 0.0 and float(td_bot.hp) > low_hp, "retreating tide bot heals once the ult is learned")
	td_bot.alive = true
	td_bot.pos = STAGE + Vector2(40.0, 0.0)
	td_bot.hp = float(td_bot.max_hp) * 0.2
	td_bot.ranks = [1, 1, 0]
	td_bot.cd = [0.0, 0.0, 0.0]
	td_bot.ai_state = "retreat"
	td_bot.ai_skill_wait = 0.0
	g._bot_control(td_bot, DT)
	_check(float(td_bot.cd[1]) > 0.0 and td_bot.pos.x > STAGE.x + 40.0, "retreating tide bot dashes toward the fountain once learned")
	# --- Tide bot out-of-combat heal respects rank 0 ---
	_scenario()
	p = g.player
	p.pos = Vector2(700.0, 1400.0)
	td_bot = g.heroes[4]
	td_bot.alive = true
	td_bot.kind = "tide"
	td_bot.pos = Vector2(1500.0, 1500.0)
	td_bot.level = 4
	td_bot.hp = float(td_bot.max_hp) * 0.5
	td_bot.max_hp = float(td_bot.max_hp)
	td_bot.ranks = [1, 0, 0]
	td_bot.skill_points = 0
	td_bot.cd = [0.0, 0.0, 0.0]
	td_bot.ai_state = "lane"
	td_bot.ai_skill_wait = 0.0
	td_bot.target_mode = 0
	var mid_hp: float = float(td_bot.hp)
	g._bot_control(td_bot, DT)
	_check(_near(float(td_bot.cd[2]), 0.0) and _near(float(td_bot.hp), mid_hp), "out-of-combat tide bot with locked ult skips the heal")
	td_bot.alive = true
	td_bot.pos = Vector2(1500.0, 1500.0)
	td_bot.hp = mid_hp
	td_bot.ranks = [1, 0, 1]
	td_bot.cd = [0.0, 0.0, 0.0]
	td_bot.ai_state = "lane"
	td_bot.ai_skill_wait = 0.0
	td_bot.target_mode = 0
	g._bot_control(td_bot, DT)
	_check(float(td_bot.cd[2]) > 0.0 and _near(float(td_bot.hp), mid_hp + 55.0, 0.1), "out-of-combat tide bot heals 55 at ult rank 1 (cd %.1f, hp %.1f -> %.1f)" % [float(td_bot.cd[2]), mid_hp, float(td_bot.hp)])
