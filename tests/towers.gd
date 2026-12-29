extends SceneTree
## Headless tests for the 3-tower structure chain, wave route clearances and
## the 18-second hero travel guarantee.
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


func _struct(team: int, cls: String, tier: int = -1):
	for s in g.structures:
		if int(s.team) != team or str(s.cls) != cls:
			continue
		if cls == "tower" and int(s.tier) != tier:
			continue
		return s
	return null


# ===========================================================================
# data + spawned structure layout
# ===========================================================================
func _test_layout() -> void:
	_check(Data.STRUCTURES.size() == 8, "8 structures defined (3 towers + core per team)")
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
		_check(towers.size() == 3, "%s has 3 towers" % team_name)
		_check(cores.size() == 1, "%s has 1 core" % team_name)
		towers.sort_custom(func(a, b): return int(a.tier) < int(b.tier))
		_check(int(towers[0].tier) == 0 and int(towers[1].tier) == 1 and int(towers[2].tier) == 2, "%s tower tiers are outer 0, middle 1, inner 2" % team_name)
		var t_outer: Dictionary = towers[0]
		var t_mid: Dictionary = towers[1]
		var t_inner: Dictionary = towers[2]
		var core: Dictionary = cores[0]
		# Each tower sits on the lane centre; the core sits on the base plaza centre.
		for td in towers:
			_check(absf(float(td.pos.y) - g._lane_y_at(float(td.pos.x))) <= 0.05, "%s tower tier %s sits on the lane centre (y=%.2f vs %.2f)" % [team_name, str(td.get("tier", "-")), float(td.pos.y), g._lane_y_at(float(td.pos.x))])
		_check(_vnear(core.pos, Data.PLAZA_CENTERS[team], 0.01), "%s core sits on its base plaza centre (got %s)" % [team_name, str(core.pos)])
		# Tower order runs outward from the core: inner -> middle -> outer.
		if team == 0:
			_check(float(core.pos.x) < float(t_inner.pos.x) and float(t_inner.pos.x) < float(t_mid.pos.x) and float(t_mid.pos.x) < float(t_outer.pos.x), "blue runs core(176) -> inner(360) -> middle(576) -> outer(792)")
		else:
			_check(float(t_outer.pos.x) < float(t_mid.pos.x) and float(t_mid.pos.x) < float(t_inner.pos.x) and float(t_inner.pos.x) < float(core.pos.x), "red runs outer(1128) -> middle(1344) -> inner(1560) -> core(1744)")
		var xs: Array = []
		for td in [core, t_inner, t_mid, t_outer]:
			xs.append(int(round(float(td.pos.x))))
		if team == 0:
			_check(xs == [176, 360, 576, 792], "blue anchors at 176 / 360 / 576 / 792 (got %s)" % str(xs))
		else:
			_check(xs == [1744, 1560, 1344, 1128], "red anchors at 1744 / 1560 / 1344 / 1128 (got %s)" % str(xs))
		_check(_near(float(t_outer.hp), 950.0), "%s outer tower has 950 HP" % team_name)
		_check(_near(float(t_mid.hp), 1000.0), "%s middle tower has 1000 HP" % team_name)
		_check(_near(float(t_inner.hp), 1050.0), "%s inner tower has 1050 HP" % team_name)
		_check(_near(float(core.hp), 1700.0), "%s core has 1700 HP" % team_name)
		_check(_near(float(t_outer.range), 100.0) and _near(float(t_mid.range), 100.0) and _near(float(t_inner.range), 100.0), "%s tower attack radius is 100 px" % team_name)
		_check(_near(float(core.range), 106.0), "%s core attack radius stays 106 px" % team_name)
		# adjacent tower attack circles are separated by a safe seam (no double-tower aggro)
		var d_inner_mid: float = t_mid.pos.distance_to(t_inner.pos)
		var d_mid_outer: float = t_outer.pos.distance_to(t_mid.pos)
		var seam_a: float = d_inner_mid - float(t_mid.range) - float(t_inner.range)
		var seam_b: float = d_mid_outer - float(t_mid.range) - float(t_outer.range)
		_check(seam_a >= 15.99 and seam_b >= 15.99, "%s inner/middle and middle/outer attack circles leave a 16 px seam (got %.2f / %.2f px)" % [team_name, seam_a, seam_b])
		_check(d_inner_mid >= 215.9 and d_mid_outer >= 215.9, "%s towers are ~216 px apart between tiers (got %.1f / %.1f px)" % [team_name, d_inner_mid, d_mid_outer])
		# neighbour gap clears both tower bodies with breathing room
		var min_gap: float = 1e9
		for i in range(1, towers.size()):
			var a: Vector2 = towers[i - 1].pos
			var b: Vector2 = towers[i].pos
			min_gap = minf(min_gap, a.distance_to(b))
		_check(min_gap >= 2.0 * g.STRUCT_BODY_R + 100.0, "%s towers are spaced apart (min gap %.1f)" % [team_name, min_gap])
	# blue/red mirror symmetry around mid lane x = 960
	for sd in Data.STRUCTURES:
		if int(sd.team) != 0:
			continue
		var mirror_x: float = 1920.0 - float(sd.pos.x)
		var found: bool = false
		for rd in Data.STRUCTURES:
			if int(rd.team) != 1 or str(rd.cls) != str(sd.cls):
				continue
			if int(rd.get("tier", -1)) != int(sd.get("tier", -1)):
				continue
			if _near(float(rd.pos.x), mirror_x, 0.01) and _near(float(rd.pos.y), float(sd.pos.y), 0.01):
				found = true
		_check(found, "red mirrors blue %s tier %s at x=%.1f" % [str(sd.cls), str(sd.get("tier", "-")), mirror_x])


func _test_initial_vulnerability() -> void:
	_fresh()
	_check(g.structures.size() == 8, "match spawns 8 structures")
	for team in range(2):
		var outer = _struct(team, "tower", 0)
		var mid = _struct(team, "tower", 1)
		var inner = _struct(team, "tower", 2)
		var core = _struct(team, "core")
		_check(outer != null and mid != null and inner != null and core != null, "%s has outer/middle/inner/core in the match" % Data.TEAM_NAMES[team])
		if outer == null or mid == null or inner == null or core == null:
			continue
		_check(outer.alive and mid.alive and inner.alive and core.alive, "%s structures all start alive" % Data.TEAM_NAMES[team])
		_check(bool(outer.vulnerable), "%s outer tower starts vulnerable" % Data.TEAM_NAMES[team])
		_check(not bool(mid.vulnerable), "%s middle tower starts protected" % Data.TEAM_NAMES[team])
		_check(not bool(inner.vulnerable), "%s inner tower starts protected" % Data.TEAM_NAMES[team])
		_check(not bool(core.vulnerable), "%s core starts protected" % Data.TEAM_NAMES[team])


func _test_vulnerability_chain() -> void:
	_fresh()
	var t0 = _struct(1, "tower", 0)
	var t1 = _struct(1, "tower", 1)
	var t2 = _struct(1, "tower", 2)
	var core = _struct(1, "core")
	# protected structures ignore direct damage
	var hp1: float = t1.hp
	g._deal_damage(g.player, t1, 500.0, "basic", true)
	_check(_near(float(t1.hp), hp1), "protected middle tower ignores damage")
	g._deal_damage(g.player, t2, 500.0, "basic", true)
	_check(_near(float(t2.hp), float(t2.max_hp)), "protected inner tower ignores damage")
	g._deal_damage(g.player, core, 500.0, "basic", true)
	_check(_near(float(core.hp), float(core.max_hp)), "protected core ignores damage")
	# outer -> middle
	g._deal_damage(g.player, t0, 99999.0, "basic", true)
	g._update_vulnerability()
	_check(not t0.alive, "red outer tower is destroyed")
	_check(not t1.alive or bool(t1.vulnerable), "middle tower unlocks after outer dies")
	_check(bool(t1.vulnerable) and not bool(t2.vulnerable) and not bool(core.vulnerable), "only middle is vulnerable after outer dies")
	g._deal_damage(g.player, t2, 500.0, "basic", true)
	_check(_near(float(t2.hp), float(t2.max_hp)), "inner tower stays immune while middle stands")
	# middle -> inner
	g._deal_damage(g.player, t1, 99999.0, "basic", true)
	g._update_vulnerability()
	_check(not t1.alive, "red middle tower is destroyed")
	_check(bool(t2.vulnerable) and not bool(core.vulnerable), "inner unlocks after middle dies and core stays protected")
	# inner -> core
	g._deal_damage(g.player, t2, 99999.0, "basic", true)
	g._update_vulnerability()
	_check(not t2.alive, "red inner tower is destroyed")
	_check(bool(core.vulnerable), "core unlocks once all three red towers are down")
	# blue chain: destroying the middle first (while outer lives) must not expose inner/core
	_fresh()
	var b0 = _struct(0, "tower", 0)
	var b1 = _struct(0, "tower", 1)
	var b2 = _struct(0, "tower", 2)
	var bcore = _struct(0, "core")
	b1.alive = false
	b1.hp = 0.0
	g._update_vulnerability()
	_check(bool(b0.vulnerable) and not bool(b2.vulnerable) and not bool(bcore.vulnerable), "gaps in towers never expose inner/core while outer stands")
	_check(g._enemy_front_structure(1) == b0, "red front structure is still the outer tower for blue's enemy side")
	# blue front structure for blue's own side is its outermost living tower
	_check(g._own_front_structure(0) == b0, "blue own front structure is its outer tower")
	b0.alive = false
	b0.hp = 0.0
	g._update_vulnerability()
	_check(bool(b2.vulnerable) and not bool(bcore.vulnerable), "inner becomes the front once outer+middle are gone")
	_check(g._enemy_front_structure(1) == b2, "red front structure advances to blue inner tower")
	b2.alive = false
	b2.hp = 0.0
	g._update_vulnerability()
	_check(bool(bcore.vulnerable), "blue core unlocks when its three towers are down")
	g._deal_damage(g.heroes[3], bcore, 99999.0, "basic", true)
	_check(not bcore.alive and g.winner == 1, "destroying the exposed blue core awards red the match")


# ===========================================================================
# minion wave route stays walkable and clear of every tower body
# ===========================================================================
func _test_route_clearance() -> void:
	_fresh()
	var rb: Array = g.route_blue
	var rr: Array = g.route_red
	_check(rb.size() == Data.MINION_ROUTE.size(), "blue route follows the data route (%d waypoints)" % rb.size())
	_check(rr.size() == Data.MINION_ROUTE.size(), "red route has the same waypoint count (%d)" % rr.size())
	_check(rb.size() == 21, "blue route has 21 symmetric waypoints (%d)" % rb.size())
	_check(_vnear(rb[0], Vector2(258.0, 184.0), 0.01), "blue route starts at its first waypoint")
	_check(_vnear(rb[10], Vector2(960.0, 198.0), 0.01), "blue route crosses mid lane at waypoint 10")
	_check(_vnear(rb[20], Vector2(1662.0, 184.0), 0.01), "blue route ends on the red side at (1662, 184)")
	_check(_vnear(rr[0], Vector2(1590.0, 177.0), 0.01), "red route starts at the red-side waypoint (1590, 177)")
	_check(_vnear(rr[0], rb[19], 0.01), "red route starts at blue's second-to-last waypoint")
	_check(_vnear(rr[8], Vector2(1130.0, 198.0), 0.01) and _vnear(rr[9], Vector2(960.0, 198.0), 0.01) and _vnear(rr[10], Vector2(790.0, 198.0), 0.01), "red route passes (1130, 198) -> (960, 198) -> (790, 198)")
	_check(_vnear(rr[9], rb[10], 0.01), "red route's mid-lane waypoint matches blue's (960, 198)")
	_check(_vnear(rr[rr.size() - 2], Vector2(258.0, 184.0), 0.01), "red route ends at the blue-side waypoint before exit")
	_check(_vnear(rr[rr.size() - 1], Vector2(210.0, 183.0), 0.01), "red route exits toward the blue core")
	# mirror symmetry: route waypoint i mirrors waypoint 20 - i around x = 960
	var mirrored: bool = true
	for i in range(rb.size()):
		var m: Vector2 = rb[i]
		var want := Vector2(1920.0 - m.x, m.y)
		if not _vnear(rb[rb.size() - 1 - i], want, 0.01):
			mirrored = false
	_check(mirrored, "route waypoints are mirror-symmetric around mid lane")
	var spawns := [Vector2(236.0, 180.0), Vector2(1696.0, 180.0)]
	for team in range(2):
		var route: Array = rb if team == 0 else rr
		var pts: Array = [spawns[team]]
		pts.append_array(route)
		var walkable_all: bool = true
		var bad_pos := Vector2.ZERO
		var min_clear: float = 1e9
		var min_at := Vector2.ZERO
		var closest = null
		for i in range(pts.size() - 1):
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[i + 1]
			var seg_len: float = a.distance_to(b)
			var steps: int = maxi(1, int(ceil(seg_len / 1.5)))
			for k in range(steps + 1):
				var p: Vector2 = a.lerp(b, float(k) / float(steps))
				if not g._is_walkable(p, 8.0):
					if walkable_all:
						bad_pos = p
					walkable_all = false
				for s in g.structures:
					var clear: float = p.distance_to(s.pos) - float(s.radius)
					if clear < min_clear:
						min_clear = clear
						min_at = p
						closest = s
		_check(walkable_all, "%s minion route is walkable for a siege-radius (8 px) unit (bad at %s)" % [Data.TEAM_NAMES[team], str(bad_pos)])
		_check(min_clear >= 10.0, "%s minion route clears every structure body by >= 10 px (got %.2f at %s, nearest %s team %d tier %s)" % [Data.TEAM_NAMES[team], min_clear, str(min_at), str(closest.cls) if closest != null else "?", int(closest.team) if closest != null else -1, str(closest.get("tier", "-")) if closest != null else "-"])
	# route waypoints stay inside the walkable lane strip
	for pass_i in range(2):
		var route2: Array = rb if pass_i == 0 else rr
		for wp in route2:
			_check(g._is_walkable(wp, 8.0), "waypoint %s is walkable for a siege unit" % str(wp))


# ===========================================================================
# hero travel: fountain -> own outermost (3rd) tower and enemy innermost (3rd) tower within 18 s
# ===========================================================================
func _travel_to(h, target, from_pos: Vector2) -> Dictionary:
	h.pos = from_pos
	h.move = Vector2.ZERO
	var speed: float = float(Data.HEROES[h.kind].speed)
	var hit_r: float = float(target.radius) + Data.hero_reach(h.kind) + 2.0
	var body_r: float = float(target.radius) + float(h.radius) + 1.5
	var t: float = 0.0
	var t_hit: float = -1.0
	for i in range(int(20.0 / DT) + 2):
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
	var max_own: float = 0.0
	var max_enemy: float = 0.0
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
			var own_outer = _struct(team, "tower", 0)
			var enemy_inner = _struct(1 - team, "tower", 2)
			var fount: Vector2 = Data.FOUNTAINS[team]
			_check(g._is_walkable(fount, float(h.radius)), "%s fountain is walkable" % Data.TEAM_NAMES[team])
			var res_own: Dictionary = _travel_to(h, own_outer, fount)
			var res_enemy: Dictionary = _travel_to(h, enemy_inner, fount)
			var own_hit: float = float(res_own.hit)
			var own_body: float = float(res_own.body)
			var enemy_hit: float = float(res_enemy.hit)
			var enemy_body: float = float(res_enemy.body)
			print("  %s %s: own 3rd tower hit=%.2fs body=%.2fs | enemy 3rd tower hit=%.2fs body=%.2fs" % [Data.TEAM_NAMES[team], kind, own_hit, own_body, enemy_hit, enemy_body])
			_check(own_hit >= 0.0 and own_hit <= own_body, "%s %s can attack its own outer tower before touching it" % [Data.TEAM_NAMES[team], kind])
			_check(own_body >= 0.0 and own_body <= 10.0, "%s %s reaches its own outer tower in <= 10s (got %.2fs)" % [Data.TEAM_NAMES[team], kind, own_body])
			_check(own_body >= 0.0 and own_hit <= 18.0, "%s %s reaches its own 3rd tower within 18s (hit %.2fs, body %.2fs)" % [Data.TEAM_NAMES[team], kind, own_hit, own_body])
			_check(enemy_hit >= 0.0 and enemy_hit <= enemy_body, "%s %s can attack the enemy inner tower before touching it" % [Data.TEAM_NAMES[team], kind])
			_check(enemy_body >= 0.0 and enemy_hit <= 18.0 and enemy_body <= 18.0, "%s %s reaches even the enemy 3rd tower within 18s (hit %.2fs, body %.2fs)" % [Data.TEAM_NAMES[team], kind, enemy_hit, enemy_body])
			max_own = maxf(max_own, own_body)
			max_enemy = maxf(max_enemy, enemy_body)
	print("  worst-case travel from fountain: own outer body %.2fs, enemy inner body %.2fs (limit 18.00s)" % [max_own, max_enemy])
	_check(max_own <= 18.0 and max_enemy <= 18.0, "every hero reaches either 3rd tower from the fountain within 18s")
