extends SceneTree
## Headless tests for minion wave cadence, mid-lane arrival time and the
## late-game minion speed ramp (including the 12:00 boost).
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
	_test_late_game_cadence_and_boost()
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


# ===========================================================================
# constants
# ===========================================================================
func _test_constants() -> void:
	_check(_near(float(Data.WAVE_INTERVAL), 30.0), "wave interval is 30 seconds")
	_check(_near(float(Data.FIRST_WAVE_DELAY), 10.0), "first wave delay is 10 seconds")
	_check(_near(float(Data.MINION_SPEED_BOOST_TIME), 720.0), "late-game speed boost is at 12:00")
	_fresh()
	_check(_near(float(g.wave_timer), 10.0), "a fresh match starts with the first wave 10s away")
	_check(int(g.wave_index) == 0, "no wave has spawned at match start")
	_check(g.minions.is_empty(), "no minions exist before the first wave")
	_check(not bool(g.speed_boost_announced), "speed boost is not announced at match start")


# ===========================================================================
# early spawn cadence: 0:10, 0:40, 1:10, 1:40 (no spawns before 0:10)
# ===========================================================================
func _test_early_cadence() -> void:
	_fresh()
	_step_match(9.8)
	_check(int(g.wave_index) == 0 and g.minions.is_empty(), "no wave spawns before 0:10")
	_step_match(0.4)  # t = 10.2
	_check(int(g.wave_index) == 1, "wave 1 spawns at 0:10")
	_check(g.minions.size() == 8, "wave 1 has 4 minions per team (got %d)" % g.minions.size())
	_check(_near(float(g.wave_timer), 29.8, 0.08), "next-wave timer resets to ~30s after spawning (got %.2f)" % float(g.wave_timer))
	_check(_near(float(Data.MINIONS.melee.speed), 46.0), "base melee speed stays 46 px/s")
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
	# No wave spawned in between: 4 waves × 8 minions = 32 total spawned; some may
	# already have died near the centre, so check the wave index/timer history is exact.
	_check(int(g.wave_index) == 4, "exactly four waves by 1:40.2")


# ===========================================================================
# mid-lane arrival: one wave alone walking to the lane centre (x = 960)
# ===========================================================================
func _arrival_time(team: int, t0: float) -> float:
	_fresh()
	g.time = t0
	g.wave_index = 1
	g.minions.clear()
	g._spawn_wave()
	for m in g.minions.duplicate():
		if int(m.team) != team:
			g.minions.erase(m)
	var first: float = -1.0
	var last: float = -1.0
	var t: float = 0.0
	var n: int = int(round(30.0 / DT))
	for i in range(n):
		g._update_minions(DT)
		t += DT
		for m in g.minions:
			if not m.alive or m.kind == "siege":
				continue
			var reached: bool = m.pos.x >= 960.0 if team == 0 else m.pos.x <= 960.0
			if reached:
				if first < 0.0:
					first = t
				last = t
		if first >= 0.0 and last >= 0.0 and i > int(round((first + 1.2) / DT)):
			break
	return first


func _test_mid_arrival() -> void:
	var blue: float = _arrival_time(0, 0.0)
	var red: float = _arrival_time(1, 0.0)
	print("  base mid-lane arrival: blue=%.2fs red=%.2fs" % [blue, red])
	_check(blue >= 15.0 and blue <= 17.0, "blue wave reaches mid lane in 15-17s (got %.2fs)" % blue)
	_check(red >= 15.0 and red <= 17.0, "red wave reaches mid lane in 15-17s (got %.2fs)" % red)
	_check(absf(blue - red) <= 0.5, "both teams take the same time to reach mid lane (%.2f vs %.2f)" % [blue, red])
	# late-game wave with the 12:00 boost should arrive noticeably faster
	var blue_late: float = _arrival_time(0, 720.0)
	var red_late: float = _arrival_time(1, 720.0)
	print("  12:00 mid-lane arrival: blue=%.2fs red=%.2fs" % [blue_late, red_late])
	_check(blue_late > 10.0 and blue_late < 14.0, "blue 12:00 wave reaches mid lane faster (got %.2fs)" % blue_late)
	_check(red_late > 10.0 and red_late < 14.0, "red 12:00 wave reaches mid lane faster (got %.2fs)" % red_late)
	_check(blue_late < blue - 2.5, "12:00 boost cuts mid-lane travel by more than 2.5s (%.2f -> %.2f)" % [blue, blue_late])
	# siege engines are intentionally slower than the melee/caster wave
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
		_check(float(siege.speed) < 40.0 and float(siege.speed) > 30.0, "siege engine base speed is slower than melee/caster (got %.1f)" % float(siege.speed))


# ===========================================================================
# speed curve itself
# ===========================================================================
func _test_speed_curve() -> void:
	_check(_near(float(Data.minion_speed_mult(0.0)), 1.0, 0.0001), "speed multiplier starts at 1.0x")
	_check(_near(float(Data.minion_speed_mult(360.0)), 1.09, 0.0001), "speed multiplier is 1.09x at 6:00")
	var before = Data.minion_speed_mult(719.999)
	var at_boost = Data.minion_speed_mult(720.0)
	_check(at_boost - before >= 0.149, "12:00 adds the +0.15 boost step (%.4f -> %.4f)" % [before, at_boost])
	_check(_near(float(at_boost), 1.33, 0.0001), "speed multiplier is 1.33x at 12:00")
	_check(_near(float(Data.minion_speed_mult(900.0)), 1.375, 0.0001), "speed multiplier keeps ramping after 12:00 (1.375x at 15:00)")
	_check(_near(float(Data.minion_speed_mult(1800.0)), 1.6, 0.0001), "speed multiplier is capped at 1.6x by 30:00")
	_check(_near(float(Data.minion_speed_mult(5400.0)), 1.6, 0.0001), "speed multiplier stays capped at 1.6x")
	var prev: float = Data.minion_speed_mult(0.0)
	var monotonic: bool = true
	for t in range(1, 3601):
		var cur = Data.minion_speed_mult(float(t))
		if cur < prev - 0.000001:
			monotonic = false
		prev = cur
	_check(monotonic, "speed multiplier never decreases over 0..60:00")
	_check(_near(float(Data.minion_speed_mult(-50.0)), 1.0, 0.0001), "negative times clamp to 1.0x")


# ===========================================================================
# the simulation actually applies the multiplier to minion movement
# ===========================================================================
func _minion_step_distance(t0: float) -> float:
	_fresh()
	g.time = t0
	g.minions.clear()
	# clear stretch between blue outer (792) and red outer (1128): no tower collision
	g._spawn_minion(0, "melee", Vector2(840.0, 180.0), 1.0, 1.0, [Vector2(1100.0, 180.0)])
	var m = g.minions[0]
	m.target = null
	var x0: float = m.pos.x
	for i in range(30):
		g._update_minions(DT)
	return m.pos.x - x0


func _test_speed_applied() -> void:
	var d0: float = _minion_step_distance(0.0)
	_check(_near(d0, 46.0, 0.08), "minion walks 46 px in 1s at 0:00 (got %.2f)" % d0)
	var d6: float = _minion_step_distance(360.0)
	_check(_near(d6, 46.0 * 1.09, 0.08), "minion walks 50.14 px in 1s at 6:00 (got %.2f)" % d6)
	var d719: float = _minion_step_distance(719.0)
	var d720: float = _minion_step_distance(720.0)
	_check(_near(d719, 46.0 * 1.17975, 0.08), "minion speed just before 12:00 matches the ramp (dx=%.2f)" % d719)
	_check(_near(d720, 46.0 * 1.33, 0.08), "minion speed at 12:00 includes the boost (dx=%.2f)" % d720)
	_check(d720 - d719 >= 6.85, "the 12:00 boost is visible in actual movement (+%.2f px/s)" % (d720 - d719))
	var d_late: float = _minion_step_distance(3600.0)
	_check(_near(d_late, 46.0 * 1.6, 0.08), "minion walks 73.6 px in 1s at the 1.6x cap (got %.2f)" % d_late)
	# _entity_velocity (used for assisted-aim lead on moving minions) uses the same multiplier
	_fresh()
	g.time = 720.0
	g.minions.clear()
	g._spawn_minion(0, "melee", Vector2(300.0, 180.0), 1.0, 1.0, [Vector2(900.0, 180.0)])
	var m = g.minions[0]
	m.target = null
	g._update_minions(DT)
	_check(bool(m.moving), "test minion is walking")
	_check(_vnear(g._entity_velocity(m), Vector2(46.0 * 1.33, 0.0), 0.02), "entity velocity reflects the boosted speed (got %s)" % str(g._entity_velocity(m)))
	# slow still stacks multiplicatively with the multiplier
	m.slow_amt = 0.35
	m.slow_t = 1.0
	_check(_vnear(g._entity_velocity(m), Vector2(46.0 * 1.33 * 0.65, 0.0), 0.02), "35%% slow still applies on top of the speed multiplier (got %s)" % str(g._entity_velocity(m)))


# ===========================================================================
# spawn cadence stays 30s across the 12:00 boost, and the boost is announced once
# ===========================================================================
func _test_late_game_cadence_and_boost() -> void:
	_fresh()
	g.time = 719.5
	g.wave_index = 23
	g.wave_timer = 10.5  # next wave due at 730.0
	g.speed_boost_announced = false
	g.minions.clear()
	g.messages.clear()
	var spawns: Array = []
	var last_wave: int = int(g.wave_index)
	var prev_msgs: int = 0
	var boost_events: int = 0
	var boost_time: float = -1.0
	var n: int = int(round(42.0 / DT))  # 719.5 -> 761.5
	for i in range(n):
		g._update_match(DT)
		if int(g.wave_index) != last_wave:
			last_wave = int(g.wave_index)
			spawns.append(float(g.time))
		var cur_msgs: int = _count_messages("MINION HASTE")
		if cur_msgs > prev_msgs:
			boost_events += cur_msgs - prev_msgs
			boost_time = float(g.time)
		prev_msgs = cur_msgs
	print("  post-12:00 wave spawn times: %s, boost announced at %.2fs" % [str(spawns), boost_time])
	_check(spawns.size() == 2, "waves still spawn at 0:30 cadence after 12:00 (two waves in 730..760, got %d)" % spawns.size())
	if spawns.size() == 2:
		_check(_near(float(spawns[0]), 730.0, DT + 0.001), "first post-boost wave spawns at 12:10 (got %.2fs)" % float(spawns[0]))
		_check(_near(float(spawns[1]), 760.0, DT + 0.001), "next wave spawns at 12:40 (got %.2fs)" % float(spawns[1]))
		_check(_near(float(spawns[1]) - float(spawns[0]), 30.0, DT + 0.001), "interval across 12:00 is still 30s (got %.2fs)" % (float(spawns[1]) - float(spawns[0])))
	_check(int(g.wave_index) == 25, "wave counter reaches 25 by 12:41.5 with no extra spawns")
	_check(bool(g.speed_boost_announced), "speed boost flag is set after 12:00")
	_check(boost_events == 1, "MINION HASTE announcement appears exactly once (got %d)" % boost_events)
	_check(boost_time >= 720.0 and boost_time <= 720.0 + DT + 0.001, "MINION HASTE announcement fires at 12:00 (got %.3fs)" % boost_time)
	_check(_near(float(g.wave_timer), 28.5, 0.08), "wave timer is still counting down 30s at 12:41.5 (got %.2f)" % float(g.wave_timer))
