extends SceneTree
## Headless tests for the v2 3-lane structure layout (9 towers + core per team),
## per-lane tier chains, minion route clearances and hero travel times.
## Run with:
##   godot --headless --path . --script res://tests/towers.gd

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
	_test_layout()
	_test_initial_vulnerability()
	_test_vulnerability_chain()
	_test_route_clearance()
	_test_hero_travel()
	print("TOWERS RESULT: %s (%d failures)" % ["PASS" if _fail == 0 else "FAIL", _fail])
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
	g.wave_timer = 1e9
	g.minions.clear()
	g.projectiles.clear()
	g.zones.clear()
	g.fx.clear()
	g.ftexts.clear()
	g.messages.clear()


func _struct(team: int, cls: String, tier: int = -1, lane: int = -1):
	for s in g.structures:
		if int(s.team) != team or str(s.cls) != cls:
			continue
		if cls == "tower" and int(s.tier) != tier:
			continue
		if lane >= 0 and int(s.lane) != lane:
			continue
		return s
	return null


func _towers_in(team: int, lane: int) -> Array:
	var out: Array = []
	for s in g.structures:
		if s.cls == "tower" and int(s.team) == team and int(s.lane) == lane:
			out.append(s)
	out.sort_custom(func(a, b): return int(a.tier) < int(b.tier))
	return out


# ===========================================================================
# data + spawned structure layout
# ===========================================================================
func _test_layout() -> void:
	_check(Data.STRUCTURES.size() == 10, "4 towers + core per team")
	_check(Data.LANE_IDS == ["top", "bottom"], "two lanes")
	_check(_near(Data.LANE_HALF, 54.0), "lanes are 108 px wide")
	for sd in Data.STRUCTURES:
		var mirrored := false
		for rd in Data.STRUCTURES:
			var lane: int = -1 if int(sd.lane) < 0 else 1 - int(sd.lane)
			if rd.team != sd.team and rd.cls == sd.cls and rd.tier == sd.tier and int(rd.lane) == lane and _vnear(rd.pos, Data.WORLD - sd.pos):
				mirrored = true
		_check(mirrored, "structure at %s has a 180-degree mirror" % str(sd.pos))
		if sd.cls == "core":
			_check(_vnear(sd.pos, Data.PLAZA_CENTERS[sd.team]) and _near(sd.hp, 1600.0) and _near(sd.range, 106.0), "core setup")
		else:
			_check(g._dist_to_lane(sd.pos, sd.lane) <= 0.05, "tower %s sits on its lane" % str(sd.pos))
			_check(_near(sd.hp, 950.0 + 100.0 * sd.tier) and _near(sd.range, 100.0), "tower stats match tier")
	_check(_vnear(Data.HERO_SPAWNS[1][0], Data.WORLD - Data.HERO_SPAWNS[0][0]), "hero spawns mirror")
	_check(Data.CAMP_SITES.size() == 4 and Data.BOSS_PITS.size() == 1, "4 camps, 1 boss pit")


func _test_initial_vulnerability() -> void:
	_fresh()
	_check(g.structures.size() == 10, "match spawns 10 structures")
	for team in range(2):
		var core = _struct(team, "core")
		_check(core.alive and not core.vulnerable, "core starts protected")
		for lane in range(Data.LANE_COUNT):
			var ts: Array = _towers_in(team, lane)
			_check(ts.size() == 2, "lane has 2 towers")
			_check(ts[0].vulnerable and not ts[1].vulnerable, "only the outer tower starts vulnerable")
			_check(ts[0].pos.distance_to(core.pos) > ts[1].pos.distance_to(core.pos), "outer is farther from the core")


func _test_vulnerability_chain() -> void:
	_fresh()
	var T: int = Data.LANE_TOP
	var B: int = Data.LANE_BOT
	var outer = _struct(1, "tower", 0, T)
	var inner = _struct(1, "tower", 1, T)
	var core = _struct(1, "core")
	for st in [inner, core]:
		g._deal_damage(g.player, st, 500.0, "basic", true)
		_check(_near(st.hp, st.max_hp), "protected structure ignores damage")
	g._deal_damage(g.player, outer, 99999.0, "basic", true)
	g._update_vulnerability()
	_check(not outer.alive and inner.vulnerable and not core.vulnerable, "inner unlocks after outer")
	_check(_struct(1, "tower", 0, B).vulnerable and not _struct(1, "tower", 1, B).vulnerable, "other lane unaffected")
	g._deal_damage(g.player, inner, 99999.0, "basic", true)
	g._update_vulnerability()
	_check(not inner.alive and core.vulnerable, "core unlocks once an inner tower is down")
	_check(g._super_minions_for(1, T) and not g._super_minions_for(1, B), "super minions only in that lane")
	_fresh()
	var bc = _struct(0, "core")
	for tier in range(2):
		var t = _struct(0, "tower", tier, T)
		_check(g._enemy_front_structure(1, T) == t and g._own_front_structure(0, T) == t, "front is tier %d" % tier)
		t.alive = false
		t.hp = 0.0
		g._update_vulnerability()
	_check(g._enemy_front_structure(1, T) == bc and bc.vulnerable, "front falls through to the core")
	g._deal_damage(g.heroes[3], bc, 99999.0, "basic", true)
	_check(not bc.alive and g.winner == 1, "destroying the blue core awards red")


func _polyline_len(pts: Array, to: Vector2) -> float:
	# distance along pts from pts[0] until the first point closest to `to`
	var best_i: int = 0
	var best_d: float = 1e12
	for i in range(pts.size()):
		var d: float = (Vector2(pts[i]) as Vector2).distance_to(to)
		if d < best_d:
			best_d = d
			best_i = i
	var total: float = 0.0
	for i in range(best_i):
		total += (Vector2(pts[i]) as Vector2).distance_to(Vector2(pts[i + 1]))
	return total


func _test_route_clearance() -> void:
	_fresh()
	var rb: Array = g.routes_blue
	var rr: Array = g.routes_red
	_check(rb.size() == 2 and rr.size() == 2, "two minion routes per team (got %d / %d)" % [rb.size(), rr.size()])
	var remap := [Data.LANE_BOT, Data.LANE_TOP]
	for lane in range(Data.LANE_COUNT):
		var b_route: Array = rb[lane]
		var r_route: Array = rr[lane]
		_check(b_route.size() >= 5 and r_route.size() >= 5, "%s routes have waypoints" % Data.LANE_NAMES[lane])
		_check(_vnear(Vector2(b_route[0]), Data.MINION_SPAWNS[0][lane], 0.01), "blue %s route starts at the pack spawn marker" % Data.LANE_NAMES[lane])
		_check(_vnear(Vector2(r_route[0]), Data.MINION_SPAWNS[1][lane], 0.01), "red %s route starts at the pack spawn marker" % Data.LANE_NAMES[lane])
		# the route finishes on the enemy core; the final stretch is the core approach
		_check(_vnear(Vector2(b_route[b_route.size() - 1]), Data.PLAZA_CENTERS[1], 0.01), "blue %s route ends at the red core" % Data.LANE_NAMES[lane])
		_check(_vnear(Vector2(r_route[r_route.size() - 1]), Data.PLAZA_CENTERS[0], 0.01), "red %s route ends at the blue core" % Data.LANE_NAMES[lane])
		# red route = 180-degree mirror of blue route with top<->bottom swapped
		var src: Array = rb[int(remap[lane])]
		_check(src.size() == r_route.size(), "red %s route mirrors blue %s waypoint count" % [Data.LANE_NAMES[lane], Data.LANE_NAMES[int(remap[lane])]])
		var mirrored: bool = src.size() == r_route.size()
		if mirrored:
			for i in range(src.size()):
				var m: Vector2 = src[i]
				var want := Vector2(Data.WORLD.x - m.x, Data.WORLD.y - m.y)
				if not _vnear(Vector2(r_route[i]), want, 0.01):
					mirrored = false
					break
		_check(mirrored, "red %s route is the 180-degree mirror of blue %s" % [Data.LANE_NAMES[lane], Data.LANE_NAMES[int(remap[lane])]])
	# mirror of the mid route onto itself: reversed order matches the rotation
	# walkability + clearance along every route
	for team in range(2):
		for lane in range(Data.LANE_COUNT):
			var route: Array = rb[lane] if team == 0 else rr[lane]
			var enemy_core = _struct(1 - team, "core")
			var walkable_all: bool = true
			var bad_pos := Vector2.ZERO
			var min_clear: float = 1e9
			var min_at := Vector2.ZERO
			var closest = null
			for i in range(route.size() - 1):
				var a: Vector2 = route[i]
				var b: Vector2 = route[i + 1]
				var seg_len: float = a.distance_to(b)
				var steps: int = maxi(1, int(ceil(seg_len / 1.5)))
				for k in range(steps + 1):
					var p: Vector2 = a.lerp(b, float(k) / float(steps))
					if not g._is_walkable(p, 8.0):
						if walkable_all:
							bad_pos = p
						walkable_all = false
					for s in g.structures:
						# the route deliberately terminates on the enemy core
						if s == enemy_core and p.distance_to(enemy_core.pos) <= 30.0:
							continue
						var clear: float = p.distance_to(s.pos) - float(s.radius)
						if clear < min_clear:
							min_clear = clear
							min_at = p
							closest = s
			_check(walkable_all, "%s %s minion route is walkable for a siege-radius (8 px) unit (bad at %s)" % [Data.TEAM_NAMES[team], Data.LANE_NAMES[lane], str(bad_pos)])
			_check(min_clear >= 10.0, "%s %s minion route clears tower bodies by >= 10 px (got %.2f at %s, nearest %s team %d tier %s)" % [Data.TEAM_NAMES[team], Data.LANE_NAMES[lane], min_clear, str(min_at), str(closest.cls) if closest != null else "?", int(closest.team) if closest != null else -1, str(closest.get("tier", "-")) if closest != null else "-"])
	# route waypoints stay inside the walkable strip
	for pass_i in range(2):
		var routes: Array = rb if pass_i == 0 else rr
		for lane in range(Data.LANE_COUNT):
			for wp in routes[lane]:
				_check(g._is_walkable(wp, 8.0), "%s lane %d waypoint %s is walkable for a siege unit" % [Data.TEAM_NAMES[pass_i], lane, str(wp)])


# ===========================================================================
# hero travel: fountain -> own outer towers directly, and along each lane
# route to the enemy inner tower
# ===========================================================================
func _travel_to(h, target, from_pos: Vector2, limit: float = 40.0) -> Dictionary:
	h.pos = from_pos
	h.move = Vector2.ZERO
	var speed: float = float(Data.HEROES[h.kind].speed)
	var hit_r: float = float(target.radius) + Data.hero_reach(h.kind) + 2.0
	var body_r: float = float(target.radius) + float(h.radius) + 1.5
	var t: float = 0.0
	var t_hit: float = -1.0
	for i in range(int(limit / DT) + 2):
		var d: float = h.pos.distance_to(target.pos)
		if t_hit < 0.0 and d <= hit_r:
			t_hit = t
		if d <= body_r + 0.02:
			return {"hit": (t_hit if t_hit >= 0.0 else t), "body": t, "end": h.pos}
		var dir: Vector2 = (target.pos - h.pos).normalized()
		g._move_entity(h, dir * speed * DT)
		t += DT
	return {"hit": t_hit, "body": -1.0, "end": h.pos}


func _test_hero_travel() -> void:
	var kinds := ["bramble", "ember", "tide"]
	var max_own_body: float = 0.0
	var max_own_hit: float = 0.0
	var max_enemy_route: float = 0.0
	for team in range(2):
		for kind in kinds:
			_fresh()
			var h = null
			for cand in g.heroes:
				if int(cand.team) == team and str(cand.kind) == kind:
					h = cand
					break
			_check(h != null, "%s %s exists for the travel test" % [Data.TEAM_NAMES[team], kind])
			if h == null:
				continue
			var fount: Vector2 = Data.FOUNTAINS[team]
			var speed: float = float(Data.HEROES[kind].speed)
			_check(g._is_walkable(fount, float(h.radius)), "%s fountain is walkable" % Data.TEAM_NAMES[team])
			_check(g._is_walkable(Data.HERO_SPAWNS[team][0], float(h.radius)), "%s hero spawn is walkable" % Data.TEAM_NAMES[team])
			# own outer towers (one per lane) are directly reachable from the fountain
			for lane in range(Data.LANE_COUNT):
				var own_outer = _struct(team, "tower", 0, lane)
				var res: Dictionary = _travel_to(h, own_outer, fount, 30.0)
				var hit: float = float(res.hit)
				var body: float = float(res.body)
				_check(body >= 0.0 and hit >= 0.0 and hit <= body, "%s %s can attack its own %s outer tower before touching it" % [Data.TEAM_NAMES[team], kind, Data.LANE_NAMES[lane]])
				_check(body >= 0.0 and hit <= 18.0, "%s %s reaches its own %s outer tower within 18s (hit %.2fs, body %.2fs)" % [Data.TEAM_NAMES[team], kind, Data.LANE_NAMES[lane], hit, body])
				max_own_body = maxf(max_own_body, body)
				max_own_hit = maxf(max_own_hit, hit)
			# enemy inner towers are reached along the lane routes
			var routes: Array = g.routes_blue if team == 0 else g.routes_red
			for lane in range(Data.LANE_COUNT):
				var enemy_inner = _struct(1 - team, "tower", 1, lane)
				var spawn: Vector2 = Data.MINION_SPAWNS[team][lane]
				var pts: Array = routes[lane]
				var route_len: float = fount.distance_to(spawn) + _polyline_len(pts, enemy_inner.pos)
				var reach: float = Data.hero_reach(kind)
				# inner-tower offset from the route is a few px; the hit circle covers it
				var t_hit: float = (route_len - reach + 20.0) / speed
				_check(t_hit <= 42.0, "%s %s reaches the enemy %s inner tower along the lane within 42s (route %.0f px -> %.2fs)" % [Data.TEAM_NAMES[team], kind, Data.LANE_NAMES[lane], route_len, t_hit])
				max_enemy_route = maxf(max_enemy_route, t_hit)
	print("  worst-case travel from fountain: own outer hit %.2fs / body %.2fs (limit 18.00s); enemy inner via lane route %.2fs (limit 42.0s)" % [max_own_hit, max_own_body, max_enemy_route])
	_check(max_own_body <= 18.0 and max_own_hit <= 18.0, "every hero reaches all own outer towers from the fountain within 18s")
	_check(max_enemy_route <= 42.0, "every hero reaches the enemy inner towers along a lane route within 42s")
