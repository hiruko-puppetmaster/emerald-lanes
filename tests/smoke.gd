extends SceneTree
## Headless simulation smoke test: lets the bots play a full 3v3 match and
## checks gameplay invariants. Run with:
##   godot --headless --path . --script res://tests/smoke.gd

var _fail := 0


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	root.size = Vector2i(960, 540)
	await process_frame
	var scene: PackedScene = load("res://main.tscn")
	var g = scene.instantiate()
	root.add_child(g)
	await process_frame
	_check(g._vp() == Vector2(480.0, 270.0), "logical viewport 480x270 at 16:9")
	_check(g.player != null and g.heroes.size() == 6, "initial roster")
	_check(g.structures.size() == 20, "initial structures (9 towers + core per team)")
	# --- menu state sanity: a few frames of _update_match must not be needed
	g.debug_autoplay = true
	g.start_match()
	_check(g.state == g.State.PLAYING, "start_match sets PLAYING")
	# manual skill casts obey MLBB-style ranks: under debug autoplay the player
	# auto-levels, so only skill 1 is learned at level 1 and skill 2 is locked.
	_check(g.player.ranks == [1, 0, 0] and int(g.player.skill_points) == 0, "autoplay player auto-learns skill 1 at level 1 (ranks %s points %d)" % [str(g.player.ranks), int(g.player.skill_points)])
	g._player_cast(0, Vector2(1.0, 0.0))
	_check(float(g.player.cd[0]) > 0.0, "player skill 1 cast starts cooldown")
	g.player.cd = [0.0, 0.0, 0.0]
	g._player_cast(1, Vector2(1.0, 0.0))
	_check(absf(float(g.player.cd[1])) <= 0.001 and float(g.skill_flash[1]) > 0.0, "locked skill 2 is denied at level 1")
	# reaching level 2 auto-learns skill 2, which then casts normally
	g._add_xp(g.player, g.Data.xp_needed(1))
	_check(int(g.player.level) == 2 and g.player.ranks == [1, 1, 0], "level 2 auto-learns skill 2 (ranks %s)" % str(g.player.ranks))
	g.player.cd = [0.0, 0.0, 0.0]
	g._player_cast(1, Vector2(1.0, 0.0))
	_check(float(g.player.cd[1]) > 0.0, "player skill 2 dash cast starts cooldown")
	_check(g._is_walkable(g.player.pos, float(g.player.radius)), "dash ends on walkable ground")

	var dt: float = 1.0 / 30.0
	var steps: int = 0
	var max_steps: int = int(25.0 * 60.0 * 30.0)
	var log_t: float = -1.0
	var peak_minions: int = 0
	var peak_proj: int = 0
	while g.state == g.State.PLAYING and steps < max_steps:
		g._update_match(dt)
		steps += 1
		peak_minions = maxi(peak_minions, g.minions.size())
		peak_proj = maxi(peak_proj, g.projectiles.size())
		if g.time - log_t >= 20.0:
			log_t = g.time
			_log_state(g)
		if steps % 15 == 0:
			_invariants(g)
	print("MATCH END state=%d winner=%d time=%.1f (%.2f min) steps=%d peak_minions=%d peak_proj=%d fx=%d" % [g.state, g.winner, g.time, g.time / 60.0, steps, peak_minions, peak_proj, g.fx.size()])
	_check(g.state == g.State.ENDED, "match reaches ENDED")
	_check(g.winner == 0 or g.winner == 1, "a winner exists")
	# winner's enemy core must be dead
	for s in g.structures:
		if s.cls == "core" and s.team != g.winner:
			_check(not s.alive, "loser core destroyed")
	# ambient update while ENDED should be safe
	for i in range(180):
		g._update_match(dt) if g.state == g.State.PLAYING else g._update_ambient(dt)
		g._update_camera(dt)
	_check(true, "ambient frames")
	# restart from ENDED with R
	g._key_down(KEY_R)
	_check(g.state == g.State.PLAYING and g.time == 0.0, "R restarts from ENDED")
	_check(g.minions.is_empty() and g.projectiles.is_empty() and g.zones.is_empty(), "restart clears transient state")
	# second short autoplay burst + pause/resume key handling
	for i in range(900):
		g._update_match(dt)
	_invariants(g)
	g._key_down(KEY_P)
	_check(g.state == g.State.PAUSED, "P pauses")
	g._key_down(KEY_P)
	_check(g.state == g.State.PLAYING, "P resumes")
	# debug overlay toggle
	g._key_down(KEY_F3)
	_check(g.debug_overlay, "F3 enables debug overlay")
	g._key_down(KEY_F3)
	# simulation stays stable when drawing is invoked explicitly
	g.queue_redraw()
	if g.hud != null:
		g.hud.queue_redraw()
	print("SMOKE RESULT: %s (%d failures)" % ["PASS" if _fail == 0 else "FAIL", _fail])
	quit(0 if _fail == 0 else 1)


func _check(cond: bool, label: String) -> void:
	if not cond:
		_fail += 1
		print("  FAIL: ", label)


func _invariants(g) -> void:
	for h in g.heroes:
		_check(is_finite(h.pos.x) and is_finite(h.pos.y), "hero pos finite")
		_check(float(h.hp) <= float(h.max_hp) + 0.01 and float(h.hp) >= -0.01, "hero hp bounds")
		_check(float(h.level) >= 1 and float(h.level) <= g.Data.MAX_LEVEL, "hero level bounds")
		for k in range(3):
			_check(float(h.cd[k]) >= 0.0, "cooldown non-negative")
		# MLBB-style skill points: one per level, ranks within caps, ultimate
		# ranks gated by hero level, and spent + banked always equals level.
		var spent: int = 0
		for k in range(3):
			var rk: int = int(h.ranks[k])
			_check(rk >= 0 and rk <= int(g.Data.SKILL_MAX_RANKS[k]), "%s skill %d rank bounds (%d)" % [h.name, k + 1, rk])
			spent += rk
		_check(int(h.ranks[2]) <= g._ult_unlocked_ranks(int(h.level)), "%s ultimate rank respects level gates" % h.name)
		_check(int(h.skill_points) >= 0 and spent + int(h.skill_points) == int(h.level), "%s ranks %s + points %d == level %d" % [h.name, str(h.ranks), int(h.skill_points), int(h.level)])
		if h.alive:
			_check(g._is_walkable(h.pos, float(h.radius) - 3.0), "%s alive on walkable ground at %s" % [h.name, str(h.pos)])
	for m in g.minions:
		_check(is_finite(m.pos.x) and is_finite(m.pos.y), "minion pos finite")
		_check(float(m.hp) > 0.0 and float(m.hp) <= float(m.max_hp) + 0.01, "minion hp bounds")
		_check(m.wp >= 0 and m.wp <= (m.route as Array).size(), "minion waypoint index bounds")
	for s in g.structures:
		_check(float(s.hp) <= float(s.max_hp) + 0.01 and float(s.hp) >= 0.0, "structure hp bounds")
	if g.minions.size() > 120:
		_check(false, "minion count bounded (%d)" % g.minions.size())


func _log_state(g) -> void:
	var hs: String = ""
	for h in g.heroes:
		hs += "%s%d:%s L%d %d%% G%d K%d D%d | " % ["B" if h.team == 0 else "R", int(h.id), ("dead" if not h.alive else str(h.ai_state)), int(h.level), int(round(100.0 * float(h.hp) / float(h.max_hp))), int(h.gold), int(h.kills), int(h.deaths)]
	var st: String = ""
	for s in g.structures:
		if s.cls == "tower":
			st += "%s%d %s %d%% | " % ["B" if s.team == 0 else "R", int(s.tier), ("ALIVE" if s.alive else "DEAD"), int(round(100.0 * maxf(0.0, float(s.hp)) / float(s.max_hp)))]
	print("t=%5.1f kills=%d-%d minions=%d proj=%d wave=%d :: %s%s" % [g.time, int(g.team_kills[0]), int(g.team_kills[1]), g.minions.size(), g.projectiles.size(), g.wave_index, st, hs])
