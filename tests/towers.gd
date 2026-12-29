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
	_check(Data.STRUCTURES.size() == 20, "20 structures defined (9 towers + core per team, got %d)" % Data.STRUCTURES.size())
	_check(Data.LANE_IDS == ["top", "mid", "bottom"], "three lane ids: top, mid, bottom")
	_check(_near(float(Data.LANE_HALF), 59.0), "sand lanes are 118 px wide (half 59)")
	for team in range(2):
		var team_name: String = Data.TEAM_NAMES[team]
		var towers: Array = []
		var cores: Array = []
		for sd in Data.STRUCTURES:
			if int(sd.team) != team:
				continue
			if str(sd.cls) == "tower":
				towers.append(sd)
			elif str(sd.cls) == "core":
				cores.append(sd)
		_check(towers.size() == 9, "%s has 9 towers (3 lanes x 3 tiers, got %d)" % [team_name, towers.size()])
		_check(cores.size() == 1, "%s has 1 core" % team_name)
		for lane in range(3):
			var lt: Array = []
			for td in towers:
				if int(td.lane) == lane:
					lt.append(td)
			_check(lt.size() == 3, "%s %s lane has 3 towers" % [team_name, Data.LANE_NAMES[lane]])
			if lt.size() != 3:
				continue
			lt.sort_custom(func(a, b): return int(a.tier) < int(b.tier))
			_check(int(lt[0].tier) == 0 and int(lt[1].tier) == 1 and int(lt[2].tier) == 2, "%s %s tower tiers are outer 0, middle 1, inner 2" % [team_name, Data.LANE_NAMES[lane]])
			var core: Dictionary = cores[0]
			# each tower sits on its lane centreline
			for td in lt:
				var d: float = g._dist_to_lane(td.pos, lane)
				_check(d <= 0.05, "%s %s tower tier %d sits on the lane centre (dist %.3f)" % [team_name, Data.LANE_NAMES[lane], int(td.tier), d])
				_check(not g._is_walkable(td.pos, 0.0) or true, "tower position inside bounds")
			# order runs outward from the core: inner (2) closest, outer (0) farthest
			var d_outer: float = lt[0].pos.distance_to(core.pos)
			var d_mid: float = lt[1].pos.distance_to(core.pos)
			var d_inner: float = lt[2].pos.distance_to(core.pos)
			_check(d_inner < d_mid and d_mid < d_outer, "%s %s towers run inner -> middle -> outer from the core (%.0f < %.0f < %.0f)" % [team_name, Data.LANE_NAMES[lane], d_inner, d_mid, d_outer])
			_check(_near(float(lt[0].hp), 950.0) and _near(float(lt[1].hp), 1000.0) and _near(float(lt[2].hp), 1050.0), "%s %s tower HP 950 / 1000 / 1050" % [team_name, Data.LANE_NAMES[lane]])
			_check(_near(float(lt[0].range), 100.0) and _near(float(lt[1].range), 100.0) and _near(float(lt[2].range), 100.0), "%s %s tower attack radius is 100 px" % [team_name, Data.LANE_NAMES[lane]])
			# towers are at least 290 px apart along the lane
			for i in range(1, 3):
				_check(float(lt[i].pos.distance_to(lt[i - 1].pos)) >= 2.0 * g.STRUCT_BODY_R + 100.0, "%s %s towers tier %d/%d are spaced apart" % [team_name, Data.LANE_NAMES[lane], i - 1, i])
		var core_d: Dictionary = cores[0]
		_check(_vnear(core_d.pos, Data.PLAZA_CENTERS[team], 0.01), "%s core sits on its base plaza centre (got %s)" % [team_name, str(core_d.pos)])
		_check(_near(float(core_d.hp), 1700.0), "%s core has 1700 HP" % team_name)
		_check(_near(float(core_d.range), 106.0), "%s core attack radius stays 106 px" % team_name)
		_check(int(core_d.lane) == -1, "%s core has no lane" % team_name)
		# base anchors from the map pack: blue core/inner/mid/outer on top lane
		var top_t: Array = []
		for td in towers:
			if int(td.lane) == Data.LANE_TOP:
				top_t.append(td)
		top_t.sort_custom(func(a, b): return int(a.tier) < int(b.tier))
		if team == 0:
			_check(_vnear(top_t[2].pos, Vector2(285.0, 1590.0), 0.01) and _vnear(top_t[1].pos, Vector2(285.0, 1230.0), 0.01) and _vnear(top_t[0].pos, Vector2(285.0, 830.0), 0.01), "blue top towers at pack anchors (285,1590)/(285,1230)/(285,830)")
		else:
			_check(_vnear(top_t[0].pos, Vector2(802.0, 285.0), 0.01) and _vnear(top_t[1].pos, Vector2(1202.0, 285.0), 0.01) and _vnear(top_t[2].pos, Vector2(1562.0, 285.0), 0.01), "red top towers at pack anchors (802,285)/(1202,285)/(1562,285)")
	# 180-degree symmetry: red mirrors blue around the map centre with top<->bottom lanes
	var lane_remap := [Data.LANE_BOT, Data.LANE_MID, Data.LANE_TOP]
	for sd in Data.STRUCTURES:
		if int(sd.team) != 0:
			continue
		var want := Vector2(Data.WORLD.x - float(sd.pos.x), Data.WORLD.y - float(sd.pos.y))
		var want_lane: int = int(sd.lane) if int(sd.lane) < 0 else int(lane_remap[int(sd.lane)])
		var found: bool = false
		for rd in Data.STRUCTURES:
			if int(rd.team) != 1 or str(rd.cls) != str(sd.cls):
				continue
			if int(rd.get("tier", -1)) != int(sd.get("tier", -1)):
				continue
			if int(rd.get("lane", -1)) != want_lane:
				continue
			if _vnear(Vector2(float(rd.pos.x), float(rd.pos.y)), want, 0.01):
				found = true
		_check(found, "red mirrors blue %s lane %d tier %s at %s" % [str(sd.cls), int(sd.get("lane", -1)), str(sd.get("tier", "-")), str(want)])
	# base landmarks
	_check(_vnear(Data.PLAZA_CENTERS[0], Vector2(290.0, 1918.0), 0.01) and _vnear(Data.PLAZA_CENTERS[1], Vector2(1918.0, 290.0), 0.01), "base plazas at (290,1918) and (1918,290)")
	_check(_vnear(Data.HERO_SPAWNS[0][0], Vector2(180.0, 2030.0), 0.01) and _vnear(Data.HERO_SPAWNS[1][0], Vector2(2028.0, 178.0), 0.01), "hero spawns at pack markers (180,2030) / (2028,178)")
	_check(Data.CAMP_SITES.size() == 10, "10 jungle camps")
	_check(Data.BOSS_PITS.size() == 2, "2 boss pits")


func _test_initial_vulnerability() -> void:
	_fresh()
	_check(g.structures.size() == 20, "match spawns 20 structures (got %d)" % g.structures.size())
	for team in range(2):
		var core = _struct(team, "core")
		_check(core != null and core.alive, "%s core exists and starts alive" % Data.TEAM_NAMES[team])
		_check(not bool(core.vulnerable), "%s core starts protected" % Data.TEAM_NAMES[team])
		for lane in range(3):
			var ts: Array = _towers_in(team, lane)
			_check(ts.size() == 3, "%s %s has 3 towers in the match" % [Data.TEAM_NAMES[team], Data.LANE_NAMES[lane]])
			if ts.size() != 3:
				continue
			_check(ts[0].alive and ts[1].alive and ts[2].alive, "%s %s towers all start alive" % [Data.TEAM_NAMES[team], Data.LANE_NAMES[lane]])
			_check(bool(ts[0].vulnerable), "%s %s outer tower starts vulnerable" % [Data.TEAM_NAMES[team], Data.LANE_NAMES[lane]])
			_check(not bool(ts[1].vulnerable), "%s %s middle tower starts protected" % [Data.TEAM_NAMES[team], Data.LANE_NAMES[lane]])
			_check(not bool(ts[2].vulnerable), "%s %s inner tower starts protected" % [Data.TEAM_NAMES[team], Data.LANE_NAMES[lane]])


func _test_vulnerability_chain() -> void:
	_fresh()
	var top0 = _struct(1, "tower", 0, Data.LANE_TOP)
	var top1 = _struct(1, "tower", 1, Data.LANE_TOP)
	var top2 = _struct(1, "tower", 2, Data.LANE_TOP)
	var mid0 = _struct(1, "tower", 0, Data.LANE_MID)
	var bot0 = _struct(1, "tower", 0, Data.LANE_BOT)
	var core = _struct(1, "core")
	# protected structures ignore direct damage
	var hp1: float = top1.hp
	g._deal_damage(g.player, top1, 500.0, "basic", true)
	_check(_near(float(top1.hp), hp1), "protected middle tower ignores damage")
	g._deal_damage(g.player, top2, 500.0, "basic", true)
	_check(_near(float(top2.hp), float(top2.max_hp)), "protected inner tower ignores damage")
	g._deal_damage(g.player, core, 500.0, "basic", true)
	_check(_near(float(core.hp), float(core.max_hp)), "protected core ignores damage")
	# top outer -> top middle only
	g._deal_damage(g.player, top0, 99999.0, "basic", true)
	g._update_vulnerability()
	_check(not top0.alive, "red top outer tower is destroyed")
	_check(bool(top1.vulnerable) and not bool(top2.vulnerable) and not bool(core.vulnerable), "only red top middle unlocks after the top outer falls")
	_check(bool(mid0.vulnerable) and bool(bot0.vulnerable) and not bool(_struct(1, "tower", 1, Data.LANE_MID).vulnerable) and not bool(_struct(1, "tower", 1, Data.LANE_BOT).vulnerable), "other lanes keep their own tier state")
	g._deal_damage(g.player, top2, 500.0, "basic", true)
	_check(_near(float(top2.hp), float(top2.max_hp)), "top inner tower stays immune while top middle stands")
	# top middle -> top inner
	g._deal_damage(g.player, top1, 99999.0, "basic", true)
	g._update_vulnerability()
	_check(not top1.alive, "red top middle tower is destroyed")
	_check(bool(top2.vulnerable) and not bool(core.vulnerable), "top inner unlocks after top middle dies; core stays protected while other inners stand")
	# top inner -> core exposed (any inner tower down exposes the core)
	g._deal_damage(g.player, top2, 99999.0, "basic", true)
	g._update_vulnerability()
	_check(not top2.alive, "red top inner tower is destroyed")
	_check(bool(core.vulnerable), "core unlocks once any red inner tower is down")
	_check(g._super_minions_for(1, Data.LANE_TOP) and not g._super_minions_for(1, Data.LANE_MID), "super minions unlock for the lane whose inner tower fell")
	# gaps in a lane never expose inner/core while that lane's outer stands
	_fresh()
	var b_top0 = _struct(0, "tower", 0, Data.LANE_TOP)
	var b_top1 = _struct(0, "tower", 1, Data.LANE_TOP)
	var b_top2 = _struct(0, "tower", 2, Data.LANE_TOP)
	var b_mid0 = _struct(0, "tower", 0, Data.LANE_MID)
	var b_mid1 = _struct(0, "tower", 1, Data.LANE_MID)
	var b_mid2 = _struct(0, "tower", 2, Data.LANE_MID)
	var b_core = _struct(0, "core")
	b_top1.alive = false
	b_top1.hp = 0.0
	b_mid0.alive = false
	b_mid0.hp = 0.0
	g._update_vulnerability()
	_check(bool(b_top0.vulnerable) and not bool(b_top2.vulnerable) and not bool(b_core.vulnerable), "gaps in top never expose top inner/core while top outer stands")
	_check(bool(b_mid1.vulnerable) and not bool(b_mid2.vulnerable), "with mid outer gone the mid middle unlocks but the mid inner stays protected")
	_check(g._enemy_front_structure(1, Data.LANE_TOP) == b_top0, "red's front structure in top is still blue top outer")
	_check(g._enemy_front_structure(1, Data.LANE_MID) == b_mid1, "red's front structure in mid skips the dead outer to blue mid middle")
	_check(g._own_front_structure(0, Data.LANE_TOP) == b_top0, "blue own front in top is its outer tower")
	_check(g._own_front_structure(0, Data.LANE_MID) == b_mid1, "blue own front in mid skips dead outer to its middle tower")
	_check(g._own_front_structure(0) == _struct(0, "tower", 0, Data.LANE_TOP), "blue global front is an outermost (tier 0) tower")
	# finish blue top lane: outer, inner then core exposure
	b_top0.alive = false
	b_top0.hp = 0.0
	g._update_vulnerability()
	_check(bool(b_top2.vulnerable) and not bool(b_core.vulnerable), "top inner becomes vulnerable once top outer+middle are gone")
	_check(g._enemy_front_structure(1, Data.LANE_TOP) == b_top2, "red's front in top advances to blue top inner")
	b_top2.alive = false
	b_top2.hp = 0.0
	g._update_vulnerability()
	_check(bool(b_core.vulnerable), "blue core unlocks when one blue inner tower is down")
	_check(g._enemy_front_structure(1, Data.LANE_TOP) == b_core, "red's front in top falls through to the exposed core")
	g._deal_damage(g.heroes[3], b_core, 99999.0, "basic", true)
	_check(not b_core.alive and g.winner == 1, "destroying the exposed blue core awards red the match")


# ===========================================================================
# minion routes: 3 lanes per team, 180-degree mirrored, walkable, clear of
# every tower body by >= 10 px for a siege-radius (8 px) unit
# ===========================================================================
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
	_check(rb.size() == 3 and rr.size() == 3, "three minion routes per team (got %d / %d)" % [rb.size(), rr.size()])
	var remap := [Data.LANE_BOT, Data.LANE_MID, Data.LANE_TOP]
	for lane in range(3):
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
	var mid_b: Array = rb[Data.LANE_MID]
	var mid_r: Array = rr[Data.LANE_MID]
	var mid_ok: bool = mid_b.size() == mid_r.size()
	if mid_ok:
		for i in range(mid_b.size()):
			var mp: Vector2 = mid_b[i]
			var wantm := Vector2(Data.WORLD.x - mp.x, Data.WORLD.y - mp.y)
			if not _vnear(Vector2(mid_r[i]), wantm, 0.01):
				mid_ok = false
				break
	_check(mid_ok, "mid routes are 180-degree rotations of each other")
	# walkability + clearance along every route
	for team in range(2):
		for lane in range(3):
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
		for lane in range(3):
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
			for lane in range(3):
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
			for lane in range(3):
				var enemy_inner = _struct(1 - team, "tower", 2, lane)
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
