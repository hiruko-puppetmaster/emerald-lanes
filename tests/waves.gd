extends SceneTree
## Headless tests for minion wave cadence, wave composition, Call of Charging
## (time scaling) and the super-minion unlock.
## Run with:
##   godot --headless --path . --script res://tests/waves.gd

const DT := 1.0 / 30.0

var _fail := 0
var g
var Data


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
	Data = g.Data
	_test_constants()
	_test_early_cadence()
	_test_mid_arrival()
	_test_speed_curve()
	_test_speed_applied()
	_test_stat_scaling()
	_test_super_minions()
	_test_late_game_cadence_and_call_of_charging()
	print("WAVES RESULT: %s (%d failures)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	quit(0 if _fail == 0 else 1)


# ===========================================================================
# helpers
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


func _fresh() -> void:
	g.start_match()
	g.set_process(false)
	g.debug_autoplay = false
	g.debug_freeze_bots = true
	g.time = 0.0
	g.wave_index = 0
	g.wave_timer = float(Data.FIRST_WAVE_DELAY)
	g.speed_boost_announced = false
	g._super_announce_w = 0
	g.minions.clear()
	g.projectiles.clear()
	g.zones.clear()
	g.fx.clear()
	g.ftexts.clear()
	g.messages.clear()


func _step_match(seconds: float) -> void:
	var n: int = int(round(seconds / DT))
	for i in range(n):
		g._update_match(DT)


func _count_messages(part: String) -> int:
	var c: int = 0
	for m in g.messages:
		if str(m.text).find(part) >= 0:
			c += 1
	return c


func _tower(team: int, lane: int, tier: int):
	for s in g.structures:
		if s.cls == "tower" and int(s.team) == team and int(s.lane) == lane and int(s.tier) == tier:
			return s
	return null


# ===========================================================================
# constants
# ===========================================================================
func _test_constants() -> void:
	_check(_near(float(Data.WAVE_INTERVAL), 30.0), "wave interval is 30 seconds")
	_check(_near(float(Data.FIRST_WAVE_DELAY), 10.0), "first wave delay is 10 seconds")
	_check(Data.WAVE_COMPOSITION == ["melee", "melee", "melee", "caster", "caster", "siege"], "standard wave = 3 melee + 2 lancer + 1 siege")
	# distinct stat lines per minion type
	for k in ["melee", "caster", "siege", "super"]:
		_check(Data.MINIONS.has(k), "minion kind %s exists" % k)
	var me: Dictionary = Data.MINIONS.melee
	var ca: Dictionary = Data.MINIONS.caster
	var si: Dictionary = Data.MINIONS.siege
	var su: Dictionary = Data.MINIONS.super
	_check(float(me.hp) != float(ca.hp) and float(ca.hp) != float(si.hp), "melee/caster/siege have distinct HP")
	_check(float(me.reach) < float(ca.reach) and float(ca.reach) < float(si.reach), "reach increases melee < lancer < cannon")
	_check(float(me.dmg) != float(ca.dmg) and float(ca.dmg) != float(si.dmg), "melee/caster/siege have distinct damage")
	_check(int(me.gold) != int(si.gold) and int(me.xp) != int(si.xp), "melee vs cannon have distinct gold/XP")
	_check(float(su.hp) > float(si.hp) * 1.5, "super minion is much tankier than the cannon")
	_check(float(su.dmg) > float(si.dmg), "super minion hits harder than the cannon")
	_check(_near(float(Data.MINION_SPEED_BONUS_PER_MIN), 4.0), "Call of Charging bonus is +4 px/s per minute")
	_check(_near(float(Data.MINION_SPEED_BONUS_MAX), 32.0), "Call of Charging bonus caps at +32 px/s")
	_check(_near(float(Data.REWARD_RADIUS), 140.0), "reward radius is 140 px")
	_check(_near(float(Data.PROXIMITY_GOLD_SHARE), 0.8), "proximity gold share is 80%")
	_check(_near(float(Data.BACKDOOR_SHIELD), 0.6), "anti-backdoor shield is 60%")
	_fresh()
	_check(_near(float(g.wave_timer), 10.0), "a fresh match starts with the first wave 10s away")
	_check(int(g.wave_index) == 0, "no wave has spawned at match start")
	_check(g.minions.is_empty(), "no minions exist before the first wave")
	_check(not bool(g.speed_boost_announced), "Call of Charging is not announced at match start")


# ===========================================================================
# early spawn cadence: 0:10, 0:40, 1:10, 1:40 (no spawns before 0:10)
# ===========================================================================
func _test_early_cadence() -> void:
	_fresh()
	_step_match(9.8)
	_check(int(g.wave_index) == 0 and g.minions.is_empty(), "no wave spawns before 0:10")
	_step_match(0.4)  # t = 10.2
	_check(int(g.wave_index) == 1, "wave 1 spawns at 0:10")
	# 3 lanes x 2 teams x (3 melee + 2 lancer + 1 siege) = 36 minions
	_check(g.minions.size() == 36, "wave 1 has 36 minions (got %d)" % g.minions.size())
	_check(_near(float(g.wave_timer), 29.8, 0.08), "next-wave timer resets to ~30s after spawning (got %.2f)" % float(g.wave_timer))
	# per lane / team composition
	for team in range(2):
		for lane in range(3):
			var cnt := {"melee": 0, "caster": 0, "siege": 0, "super": 0}
			for m in g.minions:
				if int(m.team) == team and int(m.lane) == lane:
					cnt[m.kind] = int(cnt.get(m.kind, 0)) + 1
			_check(int(cnt.melee) == 3 and int(cnt.caster) == 2 and int(cnt.siege) == 1 and int(cnt.super) == 0,
				"team %d lane %d wave = 3 melee + 2 lancer + 1 siege (got %s)" % [team, lane, str(cnt)])
	# spawn positions match the pack markers (plus a small formation offset)
	var spawns_ok: bool = true
	for m in g.minions:
		var base: Vector2 = Data.MINION_SPAWNS[int(m.team)][int(m.lane)]
		if m.pos.distance_to(base) > 48.0:
			spawns_ok = false
	_check(spawns_ok, "wave 1 spawns around the pack minion spawn markers")
	_check(_near(float(Data.MINIONS.melee.speed), 46.0), "base melee speed stays 46 px/s")
	_check(_near(float(Data.MINIONS.caster.speed), 46.0), "base lancer speed stays 46 px/s")
	_check(_near(float(Data.MINIONS.siege.speed), 40.0), "base cannon speed stays 40 px/s")
	_step_match(29.6)  # t = 39.8
	_check(int(g.wave_index) == 1, "wave 2 does not spawn before 0:40")
	_step_match(0.4)  # t = 40.2
	_check(int(g.wave_index) == 2, "wave 2 spawns at 0:40")
	_check(_near(float(g.wave_timer), 29.8, 0.08), "next-wave timer is again ~30s at 0:40+ (got %.2f)" % float(g.wave_timer))
	_step_match(29.6)  # t = 69.8
	_check(int(g.wave_index) == 2, "wave 3 does not spawn before 1:10")
	_step_match(0.4)  # t = 70.2
	_check(int(g.wave_index) == 3, "wave 3 spawns at 1:10")
	_step_match(29.6)  # t = 99.8
	_check(int(g.wave_index) == 3, "wave 4 does not spawn before 1:40")
	_step_match(0.4)  # t = 100.2
	_check(int(g.wave_index) == 4, "wave 4 spawns at 1:40")
	_check(_near(float(g.wave_timer), 29.8, 0.08), "spawn timer is still 30s after four waves (got %.2f)" % float(g.wave_timer))
	_check(int(g.wave_index) == 4, "exactly four waves by 1:40.2")


# ===========================================================================
# mid-lane arrival: one wave alone walking to the map centre (1104, 1104)
# ===========================================================================
func _arrival_time(team: int, t0: float) -> float:
	_fresh()
	g.time = t0
	g.wave_index = 1
	g.minions.clear()
	g._spawn_wave()
	for m in g.minions.duplicate():
		if int(m.team) != team or int(m.lane) != Data.LANE_MID:
			g.minions.erase(m)
	var first: float = -1.0
	var t: float = 0.0
	var n: int = int(round(30.0 / DT))
	for i in range(n):
		g._update_minions(DT)
		t += DT
		for m in g.minions:
			if not m.alive or m.kind == "siege":
				continue
			# the mid route passes the map centre at (1128, 1128) for blue and
			# its 180-degree mirror (1080, 1080) for red
			var reached: bool = m.pos.x >= 1128.0 if team == 0 else m.pos.x <= 1080.0
			if reached:
				if first < 0.0:
					first = t
		if first >= 0.0:
			break
	return first


func _test_mid_arrival() -> void:
	var blue: float = _arrival_time(0, 0.0)
	var red: float = _arrival_time(1, 0.0)
	print("  base mid-lane arrival: blue=%.2fs red=%.2fs" % [blue, red])
	# spawn ~(470,1738) -> centre (1104,1104) is ~897 px at 46 px/s = ~19.5 s
	_check(blue >= 17.5 and blue <= 21.5, "blue mid wave reaches the centre in 17.5-21.5s (got %.2fs)" % blue)
	_check(red >= 17.5 and red <= 21.5, "red mid wave reaches the centre in 17.5-21.5s (got %.2fs)" % red)
	_check(absf(blue - red) <= 0.5, "both teams take the same time to reach the centre (%.2f vs %.2f)" % [blue, red])
	# Call of Charging capped (+32 px/s from 8:00) makes the same walk much faster
	var blue_late: float = _arrival_time(0, 480.0)
	var red_late: float = _arrival_time(1, 480.0)
	print("  8:00 mid-lane arrival: blue=%.2fs red=%.2fs" % [blue_late, red_late])
	_check(blue_late > 9.5 and blue_late < 13.0, "blue 8:00 wave reaches the centre faster (got %.2fs)" % blue_late)
	_check(red_late > 9.5 and red_late < 13.0, "red 8:00 wave reaches the centre faster (got %.2fs)" % red_late)
	_check(blue_late < blue - 5.0, "Call of Charging cuts mid-lane travel by more than 5s (%.2f -> %.2f)" % [blue, blue_late])
	# 6:00 (+24 px/s -> 70 px/s) sits between the two
	var blue_mid: float = _arrival_time(0, 360.0)
	_check(blue_mid < blue - 2.0 and blue_mid > blue_late, "6:00 travel sits between base and cap (%.2f)" % blue_mid)
	# siege engines are intentionally slower than the melee/lancer wave
	_fresh()
	g.wave_index = 3
	g._spawn_wave()
	var siege = null
	for m in g.minions:
		if int(m.team) == 0 and m.kind == "siege":
			siege = m
			break
	_check(siege != null, "wave 3 includes a siege engine")
	if siege != null:
		_check(float(siege.speed) < 44.0 and float(siege.speed) > 34.0, "siege engine base speed is slower than melee/lancer (got %.1f)" % float(siege.speed))


# ===========================================================================
# Call of Charging speed curve
# ===========================================================================
func _test_speed_curve() -> void:
	_check(_near(float(Data.minion_speed_bonus(0.0)), 0.0, 0.0001), "speed bonus starts at 0 px/s")
	_check(_near(float(Data.minion_speed_bonus(60.0)), 4.0, 0.0001), "+4 px/s after 1 minute")
	_check(_near(float(Data.minion_speed_bonus(180.0)), 12.0, 0.0001), "+12 px/s at 3:00")
	_check(_near(float(Data.minion_speed_bonus(360.0)), 24.0, 0.0001), "+24 px/s at 6:00")
	_check(_near(float(Data.minion_speed_bonus(480.0)), 32.0, 0.0001), "+32 px/s at 8:00 (cap)")
	_check(_near(float(Data.minion_speed_bonus(900.0)), 32.0, 0.0001), "speed bonus stays capped at +32 px/s after 8:00")
	_check(_near(float(Data.minion_speed_bonus(5400.0)), 32.0, 0.0001), "speed bonus stays capped at 30:00")
	_check(_near(float(Data.minion_speed_bonus(-50.0)), 0.0, 0.0001), "negative times clamp the bonus to 0")
	_check(_near(float(Data.minion_speed("melee", 0.0)), 46.0), "melee speed at 0:00 is 46 px/s")
	_check(_near(float(Data.minion_speed("melee", 60.0)), 50.0), "melee speed at 1:00 is 50 px/s")
	_check(_near(float(Data.minion_speed("caster", 120.0)), 54.0), "lancer speed at 2:00 is 54 px/s")
	_check(_near(float(Data.minion_speed("siege", 60.0)), 44.0), "cannon speed at 1:00 is 44 px/s")
	_check(_near(float(Data.minion_speed("super", 480.0)), 76.0), "super speed at 8:00 is 76 px/s")
	_check(_near(float(Data.minion_speed_mult(0.0)), 1.0, 0.0001), "speed multiplier starts at 1.0x")
	_check(_near(float(Data.minion_speed_mult(360.0)), 70.0 / 46.0, 0.0001), "speed multiplier at 6:00 is 70/46")
	_check(_near(float(Data.minion_speed_mult(480.0)), 78.0 / 46.0, 0.0001), "speed multiplier caps at 78/46 at 8:00")
	_check(_near(float(Data.minion_speed_mult(5400.0)), 78.0 / 46.0, 0.0001), "speed multiplier stays capped after 8:00")
	var prev: float = Data.minion_speed_bonus(0.0)
	var monotonic: bool = true
	for t in range(1, 3601):
		var cur = Data.minion_speed_bonus(float(t))
		if cur < prev - 0.000001:
			monotonic = false
		prev = cur
	_check(monotonic, "speed bonus never decreases over 0..60:00")
	# call of charging is linear across every minute up to the cap
	for minute in range(0, 9):
		var want: float = minf(32.0, 4.0 * float(minute))
		_check(_near(float(Data.minion_speed_bonus(float(minute) * 60.0)), want, 0.0001), "bonus at minute %d is +%.0f px/s" % [minute, want])


# ===========================================================================
# the simulation actually applies the scaling to minion movement
# ===========================================================================
func _minion_step_distance(t0: float) -> float:
	_fresh()
	g.time = t0
	g.minions.clear()
	# open stretch of the mid route (x + y = 2256) between the outer towers
	var dir := Vector2(0.7071067811865476, -0.7071067811865476)
	var start := Vector2(1000.0, 1256.0)
	g._spawn_minion(0, "melee", start, 1.0, 1.0, [start + dir * 300.0], Data.LANE_MID)
	for i in range(30):
		g._update_minions(DT)
	return g.minions[0].pos.distance_to(start)


func _test_speed_applied() -> void:
	var d0: float = _minion_step_distance(0.0)
	_check(_near(d0, 46.0, 0.1), "minion walks 46 px in 1s at 0:00 (got %.2f)" % d0)
	var d3: float = _minion_step_distance(180.0)
	_check(_near(d3, 58.0, 0.1), "minion walks 58 px in 1s at 3:00 (got %.2f)" % d3)
	var d6: float = _minion_step_distance(360.0)
	_check(_near(d6, 70.0, 0.1), "minion walks 70 px in 1s at 6:00 (got %.2f)" % d6)
	var d779: float = _minion_step_distance(479.0)
	var d8: float = _minion_step_distance(480.0)
	_check(_near(d779, 46.0 + 4.0 * 479.0 / 60.0, 0.1), "minion speed just before 8:00 follows the linear ramp (dx=%.2f)" % d779)
	_check(_near(d8, 78.0, 0.1), "minion walks 78 px in 1s at the 8:00 cap (got %.2f)" % d8)
	_check(_near(d8 - d779, 4.0 / 60.0, 0.01), "1 s before the cap minion speed is only 4 px/s lower (dx %.3f -> %.3f)" % [d779, d8])
	var d_late: float = _minion_step_distance(3600.0)
	_check(_near(d_late, 78.0, 0.1), "minion still walks 78 px in 1s at 60:00 (got %.2f)" % d_late)
	# _entity_velocity (used for assisted-aim lead on moving minions) uses the same scaling
	_fresh()
	g.time = 480.0
	g.minions.clear()
	g._spawn_minion(0, "melee", Vector2(1000.0, 1256.0), 1.0, 1.0, [Vector2(1212.0, 1044.0)], Data.LANE_MID)
	var m = g.minions[0]
	g._update_minions(DT)
	_check(bool(m.moving), "test minion is walking")
	var dir := Vector2(0.7071067811865476, -0.7071067811865476)
	_check(_vnear(g._entity_velocity(m), dir * 78.0, 0.05), "entity velocity reflects the scaled speed (got %s)" % str(g._entity_velocity(m)))
	# slow still stacks multiplicatively with the speed scaling
	m.slow_amt = 0.35
	m.slow_t = 1.0
	_check(_vnear(g._entity_velocity(m), dir * 78.0 * 0.65, 0.05), "35%% slow still applies on top of Call of Charging (got %s)" % str(g._entity_velocity(m)))


# ===========================================================================
# smooth time scaling of HP / damage / gold (+ small per-wave growth)
# ===========================================================================
func _test_stat_scaling() -> void:
	_check(_near(float(Data.minion_hp_mult(0.0)), 1.0, 0.0001), "HP multiplier is 1.0 at 0:00")
	_check(_near(float(Data.minion_hp_mult(60.0)), 1.075, 0.0001), "HP multiplier is 1.075 at 1:00")
	_check(_near(float(Data.minion_dmg_mult(60.0)), 1.045, 0.0001), "damage multiplier is 1.045 at 1:00")
	_check(_near(float(Data.minion_gold_mult(60.0)), 1.025, 0.0001), "gold multiplier is 1.025 at 1:00")
	_check(_near(float(Data.minion_hp_mult(720.0)), 1.0 + 0.075 * 12.0, 0.0001), "HP multiplier at 12:00 is 1.9")
	_check(_near(float(Data.minion_hp_mult(3600.0)), 1.0 + 0.075 * 12.0, 0.0001), "HP growth is capped at 12:00")
	_check(_near(float(Data.minion_dmg_mult(3600.0)), 1.0 + 0.045 * 12.0, 0.0001), "damage growth is capped at 12:00")
	_check(_near(float(Data.minion_gold_mult(3600.0)), 1.0 + 0.025 * 12.0, 0.0001), "gold growth is capped at 12:00")
	_check(_near(float(Data.minion_wave_hp_mult(1, 0.0)), 1.0, 0.0001), "wave 1 HP multiplier is 1.0 at 0:00")
	_check(_near(float(Data.minion_wave_hp_mult(11, 300.0)), (1.0 + 0.075 * 5.0) * (1.0 + 0.008 * 10.0), 0.0001), "wave 11 HP multiplier at 5:00 = time x wave growth")
	_check(_near(float(Data.minion_wave_dmg_mult(11, 300.0)), (1.0 + 0.045 * 5.0) * (1.0 + 0.005 * 10.0), 0.0001), "wave 11 damage multiplier at 5:00 = time x wave growth")
	_check(_near(float(Data.minion_wave_hp_mult(1, -10.0)), 1.0, 0.0001), "negative time clamps to 1.0")
	var prev_hp: float = 0.0
	var monotonic: bool = true
	for t in range(0, 1500, 5):
		var cur: float = Data.minion_wave_hp_mult(1 + t / 30, float(t))
		if cur < prev_hp - 0.0000001:
			monotonic = false
		prev_hp = cur
	_check(monotonic, "minion HP scaling never decreases over time")
	# spawned wave stats pick the multipliers up
	_fresh()
	g.time = 0.0
	g.wave_index = 1
	g._spawn_wave()
	var m0 = null
	for m in g.minions:
		if m.team == 0 and m.kind == "melee" and m.lane == Data.LANE_MID:
			m0 = m
			break
	_check(m0 != null, "wave 1 melee spawned")
	_fresh()
	g.time = 300.0
	g.wave_index = 11
	g._spawn_wave()
	var m1 = null
	for m in g.minions:
		if m.team == 0 and m.kind == "melee" and m.lane == Data.LANE_MID:
			m1 = m
			break
	_check(m1 != null, "wave 11 melee spawned")
	if m0 != null and m1 != null:
		_check(_near(float(m0.max_hp), 250.0, 0.01), "wave 1 melee HP is base 250 (got %.2f)" % float(m0.max_hp))
		_check(_near(float(m0.dmg), 14.0, 0.001), "wave 1 melee damage is base 14 (got %.2f)" % float(m0.dmg))
		_check(int(m0.gold) == 20 and int(m0.xp) == 26, "wave 1 melee gold/XP are base 20/26 (got %d/%d)" % [int(m0.gold), int(m0.xp)])
		_check(_near(float(m1.max_hp), 250.0 * 1.485, 0.02), "wave 11 @5:00 melee HP = 250 x 1.485 (got %.2f)" % float(m1.max_hp))
		_check(_near(float(m1.dmg), 14.0 * 1.28625, 0.005), "wave 11 @5:00 melee damage = 14 x 1.28625 (got %.3f)" % float(m1.dmg))
		_check(int(m1.gold) == 23, "wave 11 @5:00 melee gold bounty scales with time (expected 23, got %d)" % int(m1.gold))
		_check(float(m1.max_hp) > float(m0.max_hp) and float(m1.dmg) > float(m0.dmg), "later waves are strictly stronger")
	# HUD speed readout helper stays sane
	_check(float(Data.minion_speed_mult(480.0)) > 1.6, "speed multiplier readout reflects the cap")


# ===========================================================================
# super minions unlock per lane after the enemy inner (tier 2) tower falls
# ===========================================================================
func _test_super_minions() -> void:
	_fresh()
	g.wave_index = 1
	g._spawn_wave()
	var supers: int = 0
	for m in g.minions:
		if m.kind == "super":
			supers += 1
	_check(supers == 0, "no super minions before any inner tower is destroyed")
	_check(not g._super_minions_for(1, Data.LANE_MID), "red mid inner tower starts alive")
	# destroy red's inner tower in mid
	var t = _tower(1, Data.LANE_MID, 2)
	_check(t != null, "red mid tier-2 tower exists")
	if t != null:
		t.alive = false
		t.hp = 0.0
		g._update_vulnerability()
	_check(g._super_minions_for(1, Data.LANE_MID), "red mid inner tower death unlocks blue mid super minions")
	_check(not g._super_minions_for(1, Data.LANE_TOP) and not g._super_minions_for(1, Data.LANE_BOT), "other lanes stay locked")
	_check(not g._super_minions_for(0, Data.LANE_MID), "blue's own inner tower still guards red mid supers")
	_fresh()
	var t2 = _tower(1, Data.LANE_MID, 2)
	if t2 != null:
		t2.alive = false
		t2.hp = 0.0
	g._update_vulnerability()
	g.minions.clear()
	g.messages.clear()
	g.wave_index = 2
	g._super_announce_w = 0
	g._spawn_wave()
	var blue_mid_super: int = 0
	var red_mid_super: int = 0
	var total_super: int = 0
	var any_super = null
	for m in g.minions:
		if m.kind == "super":
			total_super += 1
			any_super = m
			if int(m.team) == 0 and int(m.lane) == Data.LANE_MID:
				blue_mid_super += 1
			if int(m.team) == 1 and int(m.lane) == Data.LANE_MID:
				red_mid_super += 1
	_check(total_super == 1, "exactly one super minion joins the wave (got %d)" % total_super)
	_check(blue_mid_super == 1 and red_mid_super == 0, "blue mid gets the super minion, red mid does not")
	_check(g.minions.size() == 37, "wave with super has 37 minions (got %d)" % g.minions.size())
	if any_super != null:
		_check(any_super.kind == "super" and int(any_super.lane) == Data.LANE_MID and int(any_super.team) == 0, "super minion tagged blue mid")
		_check(float(any_super.max_hp) > 1000.0 and float(any_super.dmg) > 50.0, "super minion has high HP and damage (hp %.0f dmg %.0f)" % [float(any_super.max_hp), float(any_super.dmg)])
		_check(int(any_super.gold) == 80 and int(any_super.xp) == 95, "super minion carries the super bounty (gold %d xp %d)" % [int(any_super.gold), int(any_super.xp)])
	_check(_count_messages("SUPER MINION") == 1, "super minion wave is announced once")
	# second wave with the same index does not re-announce
	g._spawn_wave()
	_check(_count_messages("SUPER MINION") == 1, "super announcement is not repeated within the same wave")
	# every subsequent wave in that lane keeps the super minion while the tower is down
	g.wave_index = 3
	g.minions.clear()
	g._spawn_wave()
	var count3: int = 0
	for m in g.minions:
		if m.kind == "super":
			count3 += 1
	_check(count3 == 1, "later waves keep their super minion")
	_check(_count_messages("SUPER MINION") == 2, "new wave announces the super minion again")
	# destroying blue's bottom inner tower gives red's physical bottom lane supers,
	# and destroying red's top inner gives blue top supers (180-degree mirrored lanes)
	var bt = _tower(0, Data.LANE_BOT, 2)
	if bt != null:
		bt.alive = false
		bt.hp = 0.0
	var rt = _tower(1, Data.LANE_TOP, 2)
	if rt != null:
		rt.alive = false
		rt.hp = 0.0
	g._update_vulnerability()
	g.minions.clear()
	g.wave_index = 4
	g._spawn_wave()
	var super_lanes: int = 0
	for m in g.minions:
		if m.kind == "super":
			super_lanes += 1
			var ok: bool = (int(m.team) == 0 and int(m.lane) == Data.LANE_TOP) \
				or (int(m.team) == 0 and int(m.lane) == Data.LANE_MID) \
				or (int(m.team) == 1 and int(m.lane) == Data.LANE_BOT)
			_check(ok, "unlocked super lanes map to physical lanes (team %d lane %d)" % [int(m.team), int(m.lane)])
	_check(super_lanes == 3, "three inner towers down unlock three super minions (got %d)" % super_lanes)


# ===========================================================================
# spawn cadence stays 30s across 1:00, and Call of Charging is announced once
# ===========================================================================
func _test_late_game_cadence_and_call_of_charging() -> void:
	_fresh()
	g.time = 59.5
	g.wave_index = 23
	g.wave_timer = 10.5  # next wave due at 70.0
	g.speed_boost_announced = false
	g.minions.clear()
	g.messages.clear()
	var spawns: Array = []
	var last_wave: int = int(g.wave_index)
	var prev_msgs: int = 0
	var charge_events: int = 0
	var charge_time: float = -1.0
	var n: int = int(round(42.0 / DT))  # 59.5 -> 101.5
	for i in range(n):
		g._update_match(DT)
		if int(g.wave_index) != last_wave:
			last_wave = int(g.wave_index)
			spawns.append(float(g.time))
		var cur_msgs: int = _count_messages("CALL OF CHARGING")
		if cur_msgs > prev_msgs:
			charge_events += cur_msgs - prev_msgs
			charge_time = float(g.time)
		prev_msgs = cur_msgs
	print("  post-1:00 wave spawn times: %s, Call of Charging announced at %.2fs" % [str(spawns), charge_time])
	_check(spawns.size() == 2, "waves still spawn at 0:30 cadence after 1:00 (two waves in 70..100, got %d)" % spawns.size())
	if spawns.size() == 2:
		_check(_near(float(spawns[0]), 70.0, DT + 0.001), "wave spawns at 1:10 (got %.2fs)" % float(spawns[0]))
		_check(_near(float(spawns[1]), 100.0, DT + 0.001), "next wave spawns at 1:40 (got %.2fs)" % float(spawns[1]))
		_check(_near(float(spawns[1]) - float(spawns[0]), 30.0, DT + 0.001), "interval across 1:00 is still 30s (got %.2fs)" % (float(spawns[1]) - float(spawns[0])))
	_check(int(g.wave_index) == 25, "wave counter reaches 25 by 1:41.5 with no extra spawns")
	_check(bool(g.speed_boost_announced), "Call of Charging flag is set after 1:00")
	_check(charge_events == 1, "CALL OF CHARGING announcement appears exactly once (got %d)" % charge_events)
	_check(charge_time >= 60.0 and charge_time <= 60.0 + DT + 0.001, "CALL OF CHARGING announcement fires at 1:00 (got %.3fs)" % charge_time)
	_check(_near(float(g.wave_timer), 28.5, 0.08), "wave timer is still counting down 30s at 1:41.5 (got %.2f)" % float(g.wave_timer))
