extends SceneTree
## Headless tests for MLBB-style minion creep mechanics:
##   * strict-priority 2-state aggro FSM (MARCH <-> COMBAT) + leash
##   * last-hit vs. proximity gold/XP rewards and floating pop-ups
##   * super-minion wave injection after an enemy inner tower falls
##   * turret anti-backdoor shield (60% while no enemy minion is in range)
##   * soft separation between allied minions
##   * fixed 60 Hz tick accumulator, seeded-RNG determinism, Call of Charging
## Run with:
##   godot --headless --path . --script res://tests/creeps.gd

const DT := 1.0 / 30.0
const P := Vector2(1300.0, 1800.0)   # open grass staging point (off every lane)
const SQ2 := 0.7071067811865476

var _fail := 0
var g
var g2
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
	g2 = scene.instantiate()
	root.add_child(g2)
	await process_frame
	g.set_process(false)
	g2.set_process(false)
	Data = g.Data
	_test_aggro_priority()
	_test_fsm_states_and_leash()
	_test_last_hit_rewards()
	_test_proximity_rewards()
	_test_anti_backdoor()
	_test_soft_separation()
	_test_super_minion_wave()
	_test_call_of_charging_movement()
	_test_fixed_tick()
	_test_determinism()
	print("CREEPS RESULT: %s (%d failures)" % ["PASS" if _fail == 0 else "FAIL", _fail])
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


func _fresh() -> void:
	g.start_match()
	g.set_process(false)
	g.debug_autoplay = false
	g.debug_freeze_bots = true
	g.time = 0.0
	g.wave_index = 0
	g.wave_timer = 1e9
	g.speed_boost_announced = false
	g._super_announce_w = 0
	g.minions.clear()
	g.projectiles.clear()
	g.zones.clear()
	g.fx.clear()
	g.ftexts.clear()
	g.messages.clear()


func _place(h, pos: Vector2) -> void:
	h.alive = true
	h.hp = float(h.max_hp)
	h.pos = pos
	h.shield = 0.0
	h.shield_t = 0.0
	h.atk_target = null
	h.atk_target_t = -99.0
	h.move = Vector2.ZERO
	h.target = null


func _spawn(team: int, kind: String, pos: Vector2, route: Array = []):
	g._spawn_minion(team, kind, pos, 1.0, 1.0, route)
	var m = g.minions[g.minions.size() - 1]
	m.pos = pos
	m.route = route
	m.wp = 0
	m.slow_t = 0.0
	m.slow_amt = 0.0
	return m


func _tower(team: int, lane: int, tier: int):
	for s in g.structures:
		if s.cls == "tower" and int(s.team) == team and int(s.lane) == lane and int(s.tier) == tier:
			return s
	return null


func _struct(team: int, cls: String):
	for s in g.structures:
		if int(s.team) == team and str(s.cls) == cls:
			return s
	return null


func _ftexts_with(part: String) -> Array:
	var out: Array = []
	for ft in g.ftexts:
		if str(ft.text).find(part) >= 0:
			out.append(ft)
	return out


func _count_minions(team: int, lane: int, kind: String = "") -> int:
	var c: int = 0
	for m in g.minions:
		if int(m.team) != team or int(m.lane) != lane:
			continue
		if kind != "" and str(m.kind) != kind:
			continue
		c += 1
	return c


# ===========================================================================
# strict-priority aggro selection: (1) hero attacking an ally, (2) closest
# enemy minion, (3) closest enemy hero, (4) vulnerable structure; aggro<=0 inert
# ===========================================================================
func _test_aggro_priority() -> void:
	_fresh()
	var eh = _hero_of(1, "ember")        # red Ember
	var ally = g.heroes[1]      # blue Tide
	var m = _spawn(0, "melee", P)
	_check(_near(float(m.aggro), 58.0), "melee minion aggro radius is 58 px")
	_check(g._minion_pick_target(m) == null, "no enemy in aggro range -> no target")
	# (3) enemy hero within aggro (58 + hero radius 7 = 65)
	_place(eh, P + Vector2(50.0, 0.0))
	var other_red = _hero_of(1, "tide")
	_check(g._minion_pick_target(m) == eh, "priority 3: only an enemy hero in range -> picks the hero")
	# enemy minion also in range, slightly closer than the hero
	var em = _spawn(1, "melee", P + Vector2(40.0, 20.0))   # 44.7 px
	_check(_minion_pick_target_check(m, em), "priority 2: closest enemy minion beats the enemy hero")
	# (1) enemy hero attacking an allied hero, even though it is farther than the enemy minion
	_place(ally, P + Vector2(5.0, 25.0))
	eh.atk_target = ally
	eh.atk_target_t = g.time
	_check(_minion_pick_target_check(m, eh), "priority 1: enemy hero attacking an allied hero beats a closer enemy minion")
	# stale attack track (> 2.5 s) drops priority 1
	_check(_near(float(Data.HERO_ATTACK_TRACK_TIME), 2.5), "hero attack track time is 2.5 s")
	eh.atk_target_t = g.time - Data.HERO_ATTACK_TRACK_TIME - 0.05
	_check(_minion_pick_target_check(m, em), "stale attack track drops priority 1 back to the closest minion")
	# attacking a hero on its own team does not count as attacking an ally
	eh.atk_target = other_red
	eh.atk_target_t = g.time
	_check(_minion_pick_target_check(m, em), "attacking a hero on its own team does not trigger priority 1")
	# attacking an allied minion (not a hero) does not trigger priority 1
	eh.atk_target = m
	eh.atk_target_t = g.time
	_check(_minion_pick_target_check(m, em), "attacking an allied minion does not trigger priority 1")
	# dead attacker does not trigger priority 1
	eh.atk_target = ally
	eh.alive = false
	_check(_minion_pick_target_check(m, em), "dead enemy hero is never selected")
	eh.alive = true
	# remove the enemy minion -> falls back to the hero (priority 3)
	em.alive = false
	eh.atk_target = null
	eh.atk_target_t = -99.0
	_check(_minion_pick_target_check(m, eh), "priority 3: with no enemy minion, the closest enemy hero is picked")
	# building-integrated tracking: red Ember actually basic-attacks the blue ally
	_fresh()
	eh = _hero_of(1, "ember")
	ally = g.heroes[1]
	m = _spawn(0, "melee", P)
	_place(ally, P + Vector2(20.0, 0.0))
	_place(eh, P + Vector2(45.0, 0.0))   # 25 px from ally, inside Ember's 34 px reach
	var red_creep = _spawn(1, "melee", P + Vector2(25.0, 12.0))  # 27.7 px from m
	g._hero_try_attack(eh)
	_check(eh.atk_target == ally and _near(float(eh.atk_target_t), g.time), "red Ember basic-attacks the blue ally hero in reach and records atk_target")
	_check(_minion_pick_target_check(m, eh), "real hero attack sets atk_target so minions bodyguard (priority 1 over closer creep)")
	# (4) vulnerable enemy tower is the fallback when no units are in range
	_fresh()
	var t_outer = _tower(1, Data.LANE_TOP, 0)
	var t_mid = _tower(1, Data.LANE_TOP, 1)
	var m_t = _spawn(0, "melee", t_outer.pos + Vector2(-90.0, 0.0))
	_check(g._minion_pick_target(m_t) == t_outer, "priority 4: vulnerable enemy outer tower inside 58+15+24 px is picked")
	# same offset from the protected middle tower: ignored
	m_t.pos = t_mid.pos + Vector2(-90.0, 0.0)
	_check(g._minion_pick_target(m_t) == null, "protected middle tower is never targeted")
	m_t.pos = t_outer.pos + Vector2(-98.0, 0.0)
	_check(g._minion_pick_target(m_t) == null, "tower just outside aggro + radius + 24 is ignored")
	# an enemy hero in aggro range outranks the tower
	eh = _hero_of(1, "ember")
	_place(eh, t_outer.pos + Vector2(-60.0, 0.0))
	m_t.pos = t_outer.pos + Vector2(-90.0, 0.0)
	_check(_minion_pick_target_check(m_t, eh), "priority 3: enemy hero outranks the tower")
	# aggro <= 0 is inert
	eh.pos = m.pos + Vector2(20.0, 0.0)
	m.aggro = 0.0
	_check(g._minion_pick_target(m) == null, "aggro <= 0 never picks a target")
	m.aggro = 58.0
	# dummy helpers parked at spawn never interfere with the fallback checks
	_check(other_red.alive, "sanity: other red hero remains alive at spawn")


func _hero_of(team: int, kind: String):
	for h in g.heroes:
		if int(h.team) == team and str(h.kind) == kind:
			return h
	return null


func _minion_pick_target_check(m, want) -> bool:
	var got = g._minion_pick_target(m)
	if got == want:
		return true
	print("    pick mismatch: wanted %s got %s" % [str(want.get("cls", "?")) + "#" + str(want.get("id", -1)), str(got.get("cls", "?")) + "#" + str(got.get("id", -1)) if got != null else "null"])
	return false


# ===========================================================================
# 2-state FSM: MARCH -> COMBAT -> attack -> leash hysteresis -> MARCH
# ===========================================================================
func _test_fsm_states_and_leash() -> void:
	_fresh()
	var eh = _hero_of(1, "ember")
	var m = _spawn(0, "melee", P, [P + Vector2(-100.0, 0.0)])
	_check(m.state == Data.MINION_STATE_MARCH and m.target == null, "fresh minion starts in MARCH with no target")
	# hero inside aggro (50 <= 65)
	_place(eh, P + Vector2(50.0, 0.0))
	g._update_minions(DT)
	_check(m.state == Data.MINION_STATE_COMBAT and m.target == eh, "hero entering aggro switches the minion to COMBAT")
	# chase until in reach (20 + hero radius 7 = 27) and attack
	var hp0: float = eh.hp
	for i in range(120):
		g._update_minions(DT)
	var d_end: float = m.pos.distance_to(eh.pos)
	_check(m.state == Data.MINION_STATE_COMBAT and m.target == eh, "minion stays in COMBAT while the hero is in reach")
	_check(d_end <= 27.0 + 0.05 and d_end >= 27.0 - 2.0, "melee minion stops at reach + hero radius (dist %.2f)" % d_end)
	_check(eh.hp < hp0, "melee minion lands attacks in COMBAT (hp %.0f -> %.0f)" % [hp0, float(eh.hp)])
	var dmg_hits: int = int(round((hp0 - float(eh.hp)) / 14.0))
	_check(dmg_hits >= 1 and _near(float(eh.hp), hp0 - 14.0 * float(dmg_hits), 0.05), "melee hits deal 14 damage each (%d hits)" % dmg_hits)
	_check(m.atk_cd > 0.0, "attacking starts the 1.0 s attack cooldown (%.2f)" % float(m.atk_cd))
	# leash hysteresis: hero steps out of aggro (65) but inside aggro + radius + 30 (95)
	eh.pos = m.pos + Vector2(80.0, 0.0)
	g._update_minions(DT)
	_check(m.target == eh and m.state == Data.MINION_STATE_COMBAT, "target between aggro and leash is kept (no jitter)")
	# hero leaves the leash radius: drop target and resume marching along route
	eh.pos = m.pos + Vector2(120.0, 0.0)
	var x_before: float = m.pos.x
	g._update_minions(DT)
	g._update_minions(DT)
	_check(m.target == null and m.state == Data.MINION_STATE_MARCH, "leaving the leash drops aggro and returns to MARCH")
	_check(m.pos.x < x_before - 0.5, "after dropping aggro the minion resumes marching to its waypoint (x %.1f -> %.1f)" % [x_before, float(m.pos.x)])
	# target death drops combat next tick
	_fresh()
	var em = _spawn(1, "melee", P + Vector2(35.0, 0.0))
	em.hp = 1.0
	var killer = _spawn(0, "melee", P)
	for i in range(30):
		g._update_minions(DT)
	_check(not em.alive, "enemy minion dies to melee attacks")
	g._update_minions(DT)
	_check(killer.target == null and killer.state == Data.MINION_STATE_MARCH, "dead target drops the minion back to MARCH")
	# aggro <= 0 minions stay inert and march their route even with a hero adjacent
	_fresh()
	eh = _hero_of(1, "ember")
	var inert = _spawn(0, "melee", P, [P + Vector2(60.0, 0.0)])
	inert.aggro = 0.0
	inert.atk_cd = 0.0
	_place(eh, P + Vector2(25.0, 0.0))
	var hp_full: float = eh.hp
	for i in range(10):
		g._update_minions(DT)
	_check(inert.state == Data.MINION_STATE_MARCH and inert.target == null, "aggro<=0 minion never enters COMBAT")
	_check(_near(float(eh.hp), hp_full), "aggro<=0 minion never attacks")
	_check(inert.pos.x > P.x + 10.0, "aggro<=0 minion still marches its route (x %.1f)" % float(inert.pos.x))
	# ranged minion fires a projectile instead of a direct hit
	_fresh()
	eh = _hero_of(1, "ember")
	var caster = _spawn(0, "caster", P, [])
	_place(eh, P + Vector2(60.0, 0.0))   # within caster aggro 78 + 7
	g._update_minions(DT)
	_check(caster.state == Data.MINION_STATE_COMBAT and caster.target == eh, "caster enters COMBAT on a hero inside its 78 px aggro")
	# wait until in range (66 + 7 = 73; already at 60) and cooldown is ready
	caster.atk_cd = 0.0
	g._update_minions(DT)
	_check(g.projectiles.size() == 1 and str(g.projectiles[0].kind) == "minion_orb", "caster fires a minion_orb projectile")
	_check(g.projectiles.size() == 1 and int(g.projectiles[0].team) == 0, "caster projectile belongs to the minion's team")


# ===========================================================================
# last-hit rewards: killer hero banks 100% gold, popup at the victim, XP split
# ===========================================================================
func _test_last_hit_rewards() -> void:
	# --- only the killer is nearby: full gold + full XP ---
	_fresh()
	var p = g.heroes[0]
	var a1 = g.heroes[1]
	var a2 = g.heroes[2]
	_place(p, P)
	_place(a1, P + Vector2(220.0, 0.0))
	_place(a2, P + Vector2(0.0, 220.0))
	for h in [p, a1, a2]:
		h.gold = 0
		h.xp = 0.0
	var v = _spawn(1, "melee", P + Vector2(30.0, 0.0))
	v.hp = 10.0
	v.gold = 50
	v.xp = 60
	g._deal_damage(p, v, 9999.0, "basic", true)
	_check(not v.alive, "hero last-hit kills the minion")
	_check(int(p.gold) == 50, "last-hitting hero banks 100%% of the minion's gold (got %d)" % int(p.gold))
	_check(int(a1.gold) == 0 and int(a2.gold) == 0, "no proximity gold is paid on a hero last hit")
	_check(_near(float(p.xp), 60.0, 0.01), "last-hitting hero gets full XP when alone (got %.1f)" % float(p.xp))
	_check(_near(float(a1.xp), 0.0, 0.01) and _near(float(a2.xp), 0.0, 0.01), "heroes outside the reward radius get no XP")
	var pop = _ftexts_with("+50")
	_check(pop.size() == 1, "one +50 floating gold popup on last hit (got %d)" % pop.size())
	if pop.size() == 1:
		_check(Vector2(pop[0].pos).distance_to(v.pos + Vector2(0.0, -20.0)) <= 0.01, "last-hit popup sits at victim.pos + (0,-20) (got %s)" % str(pop[0].pos))
		_check(_near(float(pop[0].dur), 0.75) and int(pop[0].scale) == 1, "last-hit popup uses dur 0.75 scale 1")
		_check(pop[0].color == Data.GOLD, "last-hit popup uses the gold color")

	# --- killer + one ally in radius: full gold to killer, XP split 50/50 ---
	_fresh()
	p = g.heroes[0]
	a1 = g.heroes[1]
	a2 = g.heroes[2]
	_place(p, P + Vector2(-20.0, 0.0))
	_place(a1, P + Vector2(40.0, 0.0))
	_place(a2, P + Vector2(141.0, 0.0))   # just outside REWARD_RADIUS 140
	for h in [p, a1, a2]:
		h.gold = 0
		h.xp = 0.0
	v = _spawn(1, "melee", P)
	v.hp = 10.0
	v.gold = 50
	v.xp = 60
	g._deal_damage(p, v, 9999.0, "basic", true)
	_check(int(p.gold) == 50 and int(a1.gold) == 0 and int(a2.gold) == 0, "only the last-hitting hero gets gold (p %d, a1 %d, a2 %d)" % [int(p.gold), int(a1.gold), int(a2.gold)])
	_check(_near(float(p.xp), 30.0, 0.01) and _near(float(a1.xp), 30.0, 0.01) and _near(float(a2.xp), 0.0, 0.01), "XP is split evenly among heroes within 140 px (p %.1f, a1 %.1f, a2 %.1f)" % [float(p.xp), float(a1.xp), float(a2.xp)])
	_check(_ftexts_with("+50").size() == 1 and _ftexts_with("+25").is_empty(), "only the killer gets a gold popup on a hero last hit")

	# --- last hitter outside the radius: full gold, XP shared with nearby ally ---
	_fresh()
	p = g.heroes[0]
	a1 = g.heroes[1]
	a2 = g.heroes[2]
	_place(p, P + Vector2(200.0, 0.0))
	_place(a1, P + Vector2(20.0, 0.0))
	_place(a2, P + Vector2(0.0, 200.0))
	for h in [p, a1, a2]:
		h.gold = 0
		h.xp = 0.0
	v = _spawn(1, "melee", P)
	v.hp = 10.0
	v.gold = 50
	v.xp = 60
	g._deal_damage(p, v, 9999.0, "basic", true)
	_check(int(p.gold) == 50 and int(a1.gold) == 0, "distant last hitter still banks the full gold bounty")
	_check(_near(float(p.xp), 30.0, 0.01) and _near(float(a1.xp), 30.0, 0.01) and _near(float(a2.xp), 0.0, 0.01), "XP splits between the nearby ally and the distant last hitter (p %.1f, a1 %.1f, a2 %.1f)" % [float(p.xp), float(a1.xp), float(a2.xp)])
	_check(_ftexts_with("+50").size() == 1, "distant last hitter gets the floating +50 popup at the victim")
	_check(_ftexts_with("+20").is_empty(), "no proximity popup is created on a hero last hit")

	# --- exact radius boundary: 140 included, 140.5 excluded ---
	_fresh()
	p = g.heroes[0]
	a1 = g.heroes[1]
	_place(p, P + Vector2(200.0, 0.0))
	_place(a1, P + Vector2(140.0, 0.0))
	_place(g.heroes[2], P + Vector2(0.0, 200.0))
	for h in g.heroes:
		h.gold = 0
		h.xp = 0.0
	v = _spawn(1, "melee", P)
	v.hp = 10.0
	v.gold = 40
	v.xp = 40
	g._deal_damage(p, v, 9999.0, "basic", true)
	_check(_near(float(a1.xp), 20.0, 0.01), "hero at exactly 140 px shares XP (got %.1f)" % float(a1.xp))
	_fresh()
	p = g.heroes[0]
	a1 = g.heroes[1]
	_place(p, P)
	_place(a1, P + Vector2(140.5, 0.0))
	for h in g.heroes:
		h.gold = 0
		h.xp = 0.0
	v = _spawn(1, "melee", P)
	v.hp = 10.0
	v.gold = 40
	v.xp = 40
	g._deal_damage(p, v, 9999.0, "basic", true)
	_check(_near(float(a1.xp), 0.0, 0.01) and _near(float(p.xp), 40.0, 0.01), "hero at 140.5 px is outside the reward radius")


# ===========================================================================
# proximity rewards: minion / turret kills pay 80% gold split evenly among
# enemy heroes within 140 px, plus shared XP and per-hero popups
# ===========================================================================
func _test_proximity_rewards() -> void:
	# --- allied minion kills: 80% of 50 = 40 gold -> 20 each for 2 nearby heroes ---
	_fresh()
	var p = g.heroes[0]
	var a1 = g.heroes[1]
	var a2 = g.heroes[2]
	_place(p, P + Vector2(-30.0, 0.0))
	_place(a1, P + Vector2(40.0, 0.0))
	_place(a2, P + Vector2(140.5, 0.0))
	for h in [p, a1, a2]:
		h.gold = 0
		h.xp = 0.0
	var v = _spawn(1, "melee", P)
	v.hp = 10.0
	v.gold = 50
	v.xp = 60
	var ally_creep = _spawn(0, "melee", P + Vector2(-10.0, 20.0))
	g._deal_damage(ally_creep, v, 9999.0, "basic", true)
	_check(not v.alive, "allied minion secures the kill")
	_check(int(p.gold) == 20 and int(a1.gold) == 20, "80%% of 50 gold (40) is split evenly: 20 each (p %d, a1 %d)" % [int(p.gold), int(a1.gold)])
	_check(int(a2.gold) == 0, "hero outside 140 px gets no proximity gold")
	_check(int(p.gold) + int(a1.gold) == 40, "proximity pool pays 80%% of 50 gold total (got %d)" % (int(p.gold) + int(a1.gold)))
	_check(_near(float(p.xp), 30.0, 0.01) and _near(float(a1.xp), 30.0, 0.01) and _near(float(a2.xp), 0.0, 0.01), "XP 60 is split 30/30 between the two heroes in radius (p %.1f, a1 %.1f, a2 %.1f)" % [float(p.xp), float(a1.xp), float(a2.xp)])
	var pop = _ftexts_with("+20")
	_check(pop.size() == 2, "each nearby hero gets a +20 proximity gold popup (got %d)" % pop.size())
	if pop.size() == 2:
		var got_p: bool = false
		var got_a: bool = false
		for ft in pop:
			var fp: Vector2 = ft.pos
			if fp.distance_to(p.pos + Vector2(0.0, -34.0)) <= 0.01:
				got_p = true
			if fp.distance_to(a1.pos + Vector2(0.0, -34.0)) <= 0.01:
				got_a = true
			_check(_near(float(ft.dur), 0.7) and int(ft.scale) == 1, "proximity popup uses dur 0.7 scale 1")
		_check(got_p and got_a, "proximity popups sit at each hero.pos + (0,-34)")
	_check(_ftexts_with("+50").is_empty(), "no full-bounty popup on a non-hero kill")

	# --- turret kill uses the same proximity pool ---
	_fresh()
	p = g.heroes[0]
	a1 = g.heroes[1]
	_place(p, P)
	_place(a1, P + Vector2(30.0, 0.0))
	_place(g.heroes[2], P + Vector2(0.0, 200.0))
	for h in g.heroes:
		h.gold = 0
		h.xp = 0.0
	v = _spawn(1, "melee", P + Vector2(15.0, 0.0))
	v.hp = 10.0
	v.gold = 55
	v.xp = 60
	var turret = _tower(0, Data.LANE_TOP, 0)
	g._deal_damage(turret, v, 9999.0, "tower", false)
	_check(not v.alive, "blue turret secures the kill")
	# pool = round(55 * 0.8) = 44; share = 22 each
	_check(int(p.gold) == 22 and int(a1.gold) == 22, "turret kill pays 80%% of 55 (44) as 22 each (p %d, a1 %d)" % [int(p.gold), int(a1.gold)])
	_check(_near(float(p.xp), 30.0, 0.01) and _near(float(a1.xp), 30.0, 0.01), "turret kill shares XP 30/30 (p %.1f, a1 %.1f)" % [float(p.xp), float(a1.xp)])
	_check(_ftexts_with("+22").size() == 2, "turret kill creates two +22 popups")

	# --- odd split rounds per-hero share, XP floats evenly ---
	_fresh()
	p = g.heroes[0]
	a1 = g.heroes[1]
	_place(p, P)
	_place(a1, P + Vector2(60.0, 0.0))
	_place(g.heroes[2], P + Vector2(0.0, 200.0))
	for h in g.heroes:
		h.gold = 0
		h.xp = 0.0
	v = _spawn(1, "melee", P)
	v.hp = 10.0
	v.gold = 19
	v.xp = 26
	var creep = _spawn(0, "melee", P + Vector2(0.0, 30.0))
	g._deal_damage(creep, v, 9999.0, "basic", true)
	# pool = round(19*0.8) = 15; share = round(15/2) = 8
	_check(int(p.gold) == 8 and int(a1.gold) == 8, "odd pool 15 splits as round(15/2)=8 each (p %d, a1 %d)" % [int(p.gold), int(a1.gold)])
	_check(_near(float(p.xp), 13.0, 0.01) and _near(float(a1.xp), 13.0, 0.01), "XP 26 splits 13/13 (p %.1f, a1 %.1f)" % [float(p.xp), float(a1.xp)])

	# --- no hero in radius: no gold, no XP, no popups ---
	_fresh()
	p = g.heroes[0]
	_place(p, P + Vector2(400.0, 0.0))
	for h in g.heroes:
		h.gold = 0
		h.xp = 0.0
	v = _spawn(1, "melee", P)
	v.hp = 10.0
	v.gold = 50
	v.xp = 60
	creep = _spawn(0, "melee", P + Vector2(0.0, 30.0))
	g._deal_damage(creep, v, 9999.0, "basic", true)
	_check(_near(float(p.xp), 0.0, 0.01) and int(p.gold) == 0, "no hero in radius -> no XP or gold")
	_check(_ftexts_with("+").is_empty(), "no hero in radius -> no gold popups (got %d)" % _ftexts_with("+").size())


# ===========================================================================
# turret anti-backdoor shield: hero damage x0.4 while no enemy minion is in
# the structure's range, full damage once an enemy minion is inside
# ===========================================================================
func _test_anti_backdoor() -> void:
	_fresh()
	var t = _tower(1, Data.LANE_TOP, 0)
	var p = g.heroes[0]
	_place(p, t.pos + Vector2(-80.0, 0.0))
	var hp0: float = t.hp
	g._deal_damage(p, t, 100.0, "basic", false)
	_check(_near(float(t.hp), hp0 - 40.0, 0.001), "hero damage to a tower with no enemy minion in range is cut by 60%% (100 -> 40, lost %.1f)" % (hp0 - float(t.hp)))
	# a blue minion just outside the 100 px range does not remove the shield
	var m = _spawn(0, "melee", t.pos + Vector2(-(float(t.range) + 20.0), 0.0))
	hp0 = float(t.hp)
	g._deal_damage(p, t, 100.0, "basic", false)
	_check(_near(float(t.hp), hp0 - 40.0, 0.001), "minion outside tower range does not disable the shield (lost %.1f)" % (hp0 - float(t.hp)))
	# minion inside range (distance <= range, edge inclusive) removes the shield
	m.pos = t.pos + Vector2(-(float(t.range) - 1.0), 0.0)
	hp0 = float(t.hp)
	g._deal_damage(p, t, 100.0, "basic", false)
	_check(_near(float(t.hp), hp0 - 100.0, 0.001), "hero damage is full while an enemy minion is inside tower range (lost %.1f)" % (hp0 - float(t.hp)))
	# exactly at range: still counts (<=)
	m.pos = t.pos + Vector2(-float(t.range), 0.0)
	hp0 = float(t.hp)
	g._deal_damage(p, t, 100.0, "basic", false)
	_check(_near(float(t.hp), hp0 - 100.0, 0.001), "minion at exactly tower range disables the shield")
	# non-hero sources are never shielded
	var blue_outer = _tower(0, Data.LANE_BOT, 0)
	m.pos = blue_outer.pos + Vector2(-60.0, 0.0)
	var thp: float = blue_outer.hp
	g._deal_damage(m, blue_outer, 100.0, "basic", true)
	_check(_near(float(blue_outer.hp), thp - 100.0, 0.001), "minion damage to a tower is never reduced by the anti-backdoor shield (lost %.1f)" % (thp - float(blue_outer.hp)))
	# dead minion / cleared wave: shield applies again
	m.alive = false
	hp0 = float(t.hp)
	g._deal_damage(p, t, 100.0, "basic", false)
	_check(_near(float(t.hp), hp0 - 40.0, 0.001), "shield returns once the enemy minion is dead (lost %.1f)" % (hp0 - float(t.hp)))
	# shield also protects the exposed core
	_fresh()
	p = g.heroes[0]
	var top0 = _tower(1, Data.LANE_TOP, 0)
	var top1 = _tower(1, Data.LANE_TOP, 1)
	var top2 = _tower(1, Data.LANE_TOP, 2)
	var core = _struct(1, "core")
	top0.alive = false
	top1.alive = false
	top2.alive = false
	g._update_vulnerability()
	_check(core.alive and bool(core.vulnerable), "red core is exposed after its top lane inner falls")
	_place(p, core.pos + Vector2(-80.0, 0.0))
	hp0 = float(core.hp)
	g._deal_damage(p, core, 100.0, "basic", false)
	_check(_near(float(core.hp), hp0 - 40.0, 0.001), "core takes shielded hero damage without a minion in range (lost %.1f)" % (hp0 - float(core.hp)))
	m = _spawn(0, "melee", core.pos + Vector2(-(float(core.range) - 5.0), 0.0))
	hp0 = float(core.hp)
	g._deal_damage(p, core, 100.0, "basic", false)
	_check(_near(float(core.hp), hp0 - 100.0, 0.001), "core takes full hero damage with a minion in range (lost %.1f)" % (hp0 - float(core.hp)))
	# exposed core still ends the match when destroyed
	g._deal_damage(p, core, 99999.0, "basic", false)
	_check(not core.alive and g.winner == 0, "destroying the exposed red core awards blue the match")


# ===========================================================================
# soft separation: light per-tick push fans allied minions apart
# ===========================================================================
func _test_soft_separation() -> void:
	_fresh()
	# two allied melee minions at the same spot: min_d = 11 * 1.35 = 14.85,
	# single tick push = 0.22 * overlap each way
	var a = _spawn(0, "melee", P)
	var b = _spawn(0, "melee", P)
	g._resolve_overlaps()
	var d1: float = a.pos.distance_to(b.pos)
	_check(_near(d1, 2.0 * 0.22 * 14.85, 0.08), "first soft-separation tick only nudges overlapping allies apart (%.2f vs 6.53)" % d1)
	_check(a.pos.distance_to(P) <= 3.5 and b.pos.distance_to(P) <= 3.5, "allied push is symmetric around the stack point")
	var prev: float = d1
	var monotonic: bool = true
	for i in range(60):
		g._resolve_overlaps()
		var d: float = a.pos.distance_to(b.pos)
		if d < prev - 0.001:
			monotonic = false
		prev = d
	_check(monotonic, "allied separation increases monotonically toward the target spacing")
	_check(prev >= 14.0 and prev <= 15.2, "two allied melee minions settle at ~1.35x body diameter (got %.2f, want 14.85)" % prev)
	_check(g._is_walkable(a.pos, float(a.radius)) and g._is_walkable(b.pos, float(b.radius)), "separated minions stay on walkable ground")
	# three-way stack fans out into distinct positions
	_fresh()
	var trio: Array = []
	for i in range(3):
		trio.append(_spawn(0, "melee", P))
	for i in range(60):
		g._resolve_overlaps()
	var min_pair: float = 1e9
	for i in range(3):
		for j in range(i + 1, 3):
			min_pair = minf(min_pair, (trio[i].pos as Vector2).distance_to(trio[j].pos))
	_check(min_pair >= 12.5 and min_pair <= 16.5, "three stacked allies fan out to near 14.85 px spacing (min pair %.2f)" % min_pair)
	# enemy pairs use the tighter 0.85x spacing and a stronger push
	_fresh()
	var blue = _spawn(0, "melee", P)
	var red = _spawn(1, "melee", P)
	for i in range(30):
		g._resolve_overlaps()
	var de: float = blue.pos.distance_to(red.pos)
	# non-allied overlap uses a full 0.65 + 0.65 push, which separates by 1.3x the 0.85x minimum
	_check(_near(de, 9.35 * 1.3, 0.15), "enemy minion pair is pushed fully apart to 1.3 * 0.85x diameter (got %.2f, want 12.16)" % de)
	# a marching stack of 3 allies spreads while advancing along the same route
	_fresh()
	var route: Array = [P + Vector2(160.0, 0.0)]
	var stack: Array = []
	for i in range(3):
		stack.append(_spawn(0, "melee", P, route))
	stack[0].aggro = 0.0
	stack[1].aggro = 0.0
	stack[2].aggro = 0.0
	for i in range(45):
		g._update_minions(DT)
		g._resolve_overlaps()
	var min_pair2: float = 1e9
	var all_advanced: bool = true
	for i in range(3):
		if float(stack[i].pos.x) < P.x + 35.0:
			all_advanced = false
		for j in range(i + 1, 3):
			min_pair2 = minf(min_pair2, (stack[i].pos as Vector2).distance_to(stack[j].pos))
	_check(all_advanced, "marching stack members all advance along the route")
	_check(min_pair2 >= 12.0, "marching allies fan out instead of stacking (min pair %.2f)" % min_pair2)


# ===========================================================================
# super minion wave injection after the enemy inner tower in a lane is down
# ===========================================================================
func _test_super_minion_wave() -> void:
	_fresh()
	# kill red top outer -> middle -> inner
	for tier in range(3):
		var t = _tower(1, Data.LANE_TOP, tier)
		_check(t != null and bool(t.vulnerable), "red top tier %d is vulnerable in sequence" % tier)
		g._deal_damage(g.heroes[0], t, 99999.0, "basic", true)
	_check(g._super_minions_for(1, Data.LANE_TOP), "blue waves get a super minion in top after red top inner dies")
	_check(not g._super_minions_for(1, Data.LANE_MID) and not g._super_minions_for(1, Data.LANE_BOT), "other lanes do not get super minions")
	_check(not g._super_minions_for(0, Data.LANE_TOP), "red waves do not get a super minion from red's own loss")
	# spawn wave 3 at 1:30
	g.minions.clear()
	g.messages.clear()
	g.time = 90.0
	g.wave_index = 3
	g._spawn_wave()
	_check(_count_minions(0, Data.LANE_TOP) == 7, "blue top wave has 7 minions including the super (got %d)" % _count_minions(0, Data.LANE_TOP))
	_check(_count_minions(0, Data.LANE_TOP, "super") == 1, "exactly one super minion in the unlocked lane")
	for lane in [Data.LANE_MID, Data.LANE_BOT]:
		_check(_count_minions(0, lane) == 6 and _count_minions(0, lane, "super") == 0, "blue %s lane keeps the standard 6-minion wave" % Data.LANE_NAMES[lane])
	for lane in range(3):
		_check(_count_minions(1, lane) == 6, "red %s lane keeps the standard 6-minion wave" % Data.LANE_NAMES[lane])
	# stats + spawn position of the super
	var sup = null
	var siege = null
	for m in g.minions:
		if int(m.team) == 0 and int(m.lane) == Data.LANE_TOP:
			if str(m.kind) == "super":
				sup = m
			elif str(m.kind) == "siege":
				siege = m
	_check(sup != null and siege != null, "super and siege both spawned in blue top")
	if sup != null and siege != null:
		var hp_mult: float = Data.minion_wave_hp_mult(3, 90.0)
		var dmg_mult: float = Data.minion_wave_dmg_mult(3, 90.0)
		var gold_mult: float = Data.minion_gold_mult(90.0)
		_check(_near(float(sup.max_hp), 1100.0 * hp_mult, 0.01), "super HP is 1100 * wave/time multiplier (%.1f vs %.1f)" % [float(sup.max_hp), 1100.0 * hp_mult])
		_check(_near(float(sup.dmg), 55.0 * dmg_mult, 0.01), "super damage is 55 * wave/time multiplier (%.2f vs %.2f)" % [float(sup.dmg), 55.0 * dmg_mult])
		_check(int(sup.gold) == int(round(80.0 * gold_mult)), "super gold is round(80 * gold multiplier) (got %d)" % int(sup.gold))
		_check(int(sup.xp) == 95, "super XP is 95")
		_check(float(sup.max_hp) > float(siege.max_hp) * 1.5 and float(sup.dmg) > float(siege.dmg), "super is much tankier and hits harder than the siege minion")
		# blue top route starts heading -y from the spawn, so the super sits +42 px behind the siege
		_check(float(sup.pos.y) > float(siege.pos.y), "super spawns 42 px behind the siege minion (super y %.1f, siege y %.1f)" % [float(sup.pos.y), float(siege.pos.y)])
		var b_route: Array = Data.blue_routes()[Data.LANE_TOP]
		var lane_dir: Vector2 = (Vector2(b_route[1]) - Vector2(b_route[0])).normalized()
		_check((Vector2(sup.pos) - Vector2(siege.pos)).distance_to(-lane_dir * 15.0) <= 0.5, "super trails the siege by (42-27)=15 px along the lane axis (offset %s, want %s)" % [str(Vector2(sup.pos) - Vector2(siege.pos)), str(-lane_dir * 15.0)])
	_check(not g.messages.is_empty() and str(g.messages[g.messages.size() - 1].text).find("SUPER MINION MARCHING TO LANE") >= 0, "super wave announces SUPER MINION MARCHING TO LANE")
	# second super wave in the same wave index does not duplicate the announcement
	g.messages.clear()
	g._spawn_wave()
	var super_msgs: int = 0
	for msg in g.messages:
		if str(msg.text).find("SUPER MINION MARCHING TO LANE") >= 0:
			super_msgs += 1
	_check(super_msgs == 0, "super announcement is not repeated within the same wave index")


# ===========================================================================
# Call of Charging applied to minion movement (0:00 vs 8:00)
# ===========================================================================
func _test_call_of_charging_movement() -> void:
	_fresh()
	var route: Array = [P + Vector2(250.0, 0.0)]
	var m0 = _spawn(0, "melee", P, route)
	m0.aggro = 0.0
	g.time = 0.0
	var x0: float = m0.pos.x
	for i in range(60):
		g._update_minions(DT)
	var d0: float = m0.pos.x - x0
	_fresh()
	var m8 = _spawn(0, "melee", P, route)
	m8.aggro = 0.0
	g.time = 480.0
	var x8: float = m8.pos.x
	for i in range(60):
		g._update_minions(DT)
	var d8: float = m8.pos.x - x8
	# 60 ticks at DT=1/30 = 2 s: 46 px/s -> ~92 px, 78 px/s -> ~156 px
	_check(_near(d0, 46.0 * 2.0, 2.0), "at 0:00 a melee minion marches ~46 px/s (got %.1f px in 2 s)" % d0)
	_check(_near(d8, 78.0 * 2.0, 2.0), "at 8:00 Call of Charging raises melee speed to 78 px/s (got %.1f px in 2 s)" % d8)
	_check(_near(d8 / maxf(d0, 0.001), 78.0 / 46.0, 0.05), "8:00 / 0:00 march distance ratio matches the speed ratio 78/46 (%.3f)" % (d8 / maxf(d0, 0.001)))
	# caster / siege / super also gain the same flat bonus
	for kind in ["caster", "siege", "super"]:
		_check(_near(Data.minion_speed(kind, 480.0) - Data.minion_speed(kind, 0.0), 32.0, 0.001), "%s minion gains the +32 px/s cap at 8:00" % kind)
	# minion hurt by a slow moves at reduced speed
	_fresh()
	var ms = _spawn(0, "melee", P, route)
	ms.aggro = 0.0
	ms.slow_amt = 0.5
	ms.slow_t = 5.0
	var xs: float = ms.pos.x
	for i in range(30):
		g._update_minions(DT)
	_check(_near(ms.pos.x - xs, 23.0 * 1.0, 1.2), "50%% slow halves the base speed (got %.1f px in 1 s)" % (ms.pos.x - xs))


# ===========================================================================
# fixed 60 Hz accumulator: 2 sim ticks per 1/30 frame, leftovers carried
# ===========================================================================
func _test_fixed_tick() -> void:
	_fresh()
	g.wave_timer = 1e9
	g._sim_accum = 0.0
	g.time = 0.0
	_check(_near(float(g.SIM_DT), 1.0 / 60.0), "SIM_DT is 1/60 s")
	var w0: float = float(g.wave_timer)
	g._process(1.0 / 30.0)
	_check(_near(float(g.time), 2.0 * g.SIM_DT, 1e-4), "one 1/30 s frame advances two 60 Hz sim ticks (time %.5f)" % float(g.time))
	_check(_near(w0 - float(g.wave_timer), 2.0 * g.SIM_DT, 1e-4), "wave timer also advances exactly two ticks")
	_check(_near(float(g._sim_accum), 0.0, 1e-5), "no accumulator leftover after an exact 2-tick frame")
	var t1: float = float(g.time)
	g._process(1.0 / 60.0)
	_check(_near(float(g.time) - t1, g.SIM_DT, 1e-4), "a 1/60 s frame advances one sim tick")
	t1 = float(g.time)
	g._process(0.05)
	_check(_near(float(g.time) - t1, 3.0 * g.SIM_DT, 1e-4), "large deltas are capped at 0.05 s -> three ticks (dt %.5f)" % (float(g.time) - t1))
	# tiny frames accumulate until a full 60 Hz tick is due
	_fresh()
	g.wave_timer = 1e9
	g._sim_accum = 0.0
	g.time = 0.0
	for i in range(3):
		g._process(1.0 / 144.0)
	_check(_near(float(g.time), g.SIM_DT, 1e-4), "three 1/144 s frames sum to 1/48 s -> one sim tick (time %.5f)" % float(g.time))
	_check(_near(float(g._sim_accum), 3.0 / 144.0 - g.SIM_DT, 1e-4), "leftover frame time is carried in _sim_accum (%.5f)" % float(g._sim_accum))
	# sim ticks are independent of frame slicing: 1/30 x 30 vs 1/60 x 60
	_fresh()
	g.wave_timer = 1e9
	g._sim_accum = 0.0
	g.time = 0.0
	for i in range(30):
		g._process(1.0 / 30.0)
	var ta: float = float(g.time)
	_fresh()
	g.wave_timer = 1e9
	g._sim_accum = 0.0
	g.time = 0.0
	for i in range(60):
		g._process(1.0 / 60.0)
	_check(_near(ta, 1.0, 1e-3) and _near(float(g.time), 1.0, 1e-3), "one simulated second at 30 fps or 60 fps both equal 60 sim ticks (%.4f / %.4f)" % [ta, float(g.time)])
	_check(str(g.state) == str(g.State.PLAYING), "sanity: match still running during tick test")


# ===========================================================================
# determinism: identical seeds + inputs produce identical match state;
# _add_damage_ftext uses the seeded sim_rng instead of global randf_range
# ===========================================================================
func _snapshot(gg) -> String:
	var parts: Array = []
	parts.append("t=%.5f wave=%d wt=%.5f winner=%d kills=%s" % [float(gg.time), int(gg.wave_index), float(gg.wave_timer), int(gg.winner), str(gg.team_kills)])
	parts.append("rng=%d,%d" % [int(gg.sim_rng.state), int(gg.bot_rng.state)])
	parts.append("nid=%d" % int(gg.next_id))
	for h in gg.heroes:
		parts.append("H%d,%d,%d(%.2f,%.2f) hp%.2f/%d g%d xp%.2f lv%d k%d d%d a%d alive%s tgt%s" % [
			int(h.id), int(h.team), int(h.kind == ""),
			float(h.pos.x), float(h.pos.y), float(h.hp), int(h.max_hp), int(h.gold), float(h.xp), int(h.level),
			int(h.kills), int(h.deaths), int(h.assists), str(h.alive), str(h.target.id if h.target != null else -1),
		])
	for m in gg.minions:
		parts.append("M%d,%d,%s,%d(%.2f,%.2f) hp%.2f cd%.3f st%s wp%d tgt%d" % [
			int(m.id), int(m.team), str(m.kind), int(m.lane), float(m.pos.x), float(m.pos.y), float(m.hp),
			float(m.atk_cd), str(m.state), int(m.wp), int(m.target.id if m.target != null else -1),
		])
	for s in gg.structures:
		parts.append("S%d,%d,%s,%d,%d hp%.2f a%s v%s" % [
			int(s.id), int(s.team), str(s.cls), int(s.tier), int(s.lane), float(s.hp), str(s.alive), str(s.vulnerable),
		])
	parts.append("P%d" % gg.projectiles.size())
	for pr in gg.projectiles:
		parts.append("p%d,%s(%.2f,%.2f) d%.2f" % [int(pr.team), str(pr.kind), float(pr.pos.x), float(pr.pos.y), float(pr.dmg)])
	parts.append("Z%d" % gg.zones.size())
	parts.append("F%d" % gg.ftexts.size())
	for ft in gg.ftexts:
		parts.append("f%s@%.2f,%.2f" % [str(ft.text), float(ft.pos.x), float(ft.pos.y)])
	return "|".join(parts)


func _run_autoplay(gg, ticks: int) -> void:
	for i in range(ticks):
		gg._update_match(DT)


func _test_determinism() -> void:
	# instantiate-level: g2 starts with match_count 0, align it with g before starting
	var pre_count: int = int(g.match_count)
	g2.match_count = pre_count
	g.start_match()
	g2.start_match()
	for gg in [g, g2]:
		gg.set_process(false)
		gg.debug_autoplay = true
		gg.debug_freeze_bots = false
	var ticks: int = 42 * 30   # 42 s at 30 Hz: waves at 0:10 and 0:40 plus lane fights
	_run_autoplay(g, ticks)
	_run_autoplay(g2, ticks)
	_check(int(g.wave_index) >= 2, "determinism run reached at least wave 2 (wave_index %d)" % int(g.wave_index))
	_check(not g.minions.is_empty(), "determinism run has live minions on the map (got %d)" % g.minions.size())
	var s1: String = _snapshot(g)
	var s2: String = _snapshot(g2)
	_check(s1 == s2, "two fresh matches with the same seed end in identical state after 42 s")
	if s1 != s2:
		# print the first differing segment to make regressions easy to diagnose
		var a: PackedStringArray = s1.split("|")
		var b: PackedStringArray = s2.split("|")
		for i in range(mini(a.size(), b.size())):
			if a[i] != b[i]:
				print("    first diff at %d:\n      g : %s\n      g2: %s" % [i, a[i], b[i]])
				break
	# repeat the very same run in g with the same seed values
	var old_sim_seed: int = int(g.sim_rng.seed)
	var old_bot_seed: int = int(g.bot_rng.seed)
	_check(old_sim_seed == int(g2.sim_rng.seed) and old_bot_seed == int(g2.bot_rng.seed), "both matches were seeded identically")
	g.match_count = pre_count
	g.start_match()
	g.set_process(false)
	g.debug_autoplay = true
	g.debug_freeze_bots = false
	_run_autoplay(g, ticks)
	var s3: String = _snapshot(g)
	_check(s1 == s3, "repeating the same seed in the same instance reproduces the state exactly")
	# different seed must diverge (the simulation really consumes sim_rng)
	g.match_count = pre_count + 17
	g.start_match()
	g.set_process(false)
	g.debug_autoplay = true
	g.debug_freeze_bots = false
	_check(int(g.sim_rng.seed) != old_sim_seed, "a different match index seeds sim_rng differently")
	_run_autoplay(g, int(ticks / 3))
	var s4: String = _snapshot(g)
	g.match_count = pre_count
	g.start_match()
	g.set_process(false)
	g.debug_autoplay = true
	g.debug_freeze_bots = false
	_run_autoplay(g, int(ticks / 3))
	var s5: String = _snapshot(g)
	_check(s4 != s5, "a different seed diverges within 14 s of autoplay")

	# _add_damage_ftext draws its horizontal jitter from the seeded sim_rng
	_fresh()
	var fake = {"id": 900001, "pos": P}
	g.sim_rng.seed = 777
	g.ftexts.clear()
	g._add_damage_ftext(fake, 11.0, Data.WHITE)
	var pos_a: Vector2 = g.ftexts[0].pos
	var state_a: int = int(g.sim_rng.state)
	_check(g.sim_rng.state != 777, "_add_damage_ftext advances the seeded sim_rng")
	g.sim_rng.seed = 777
	g.ftexts.clear()
	g._add_damage_ftext(fake, 11.0, Data.WHITE)
	_check(Vector2(g.ftexts[0].pos) == pos_a and int(g.sim_rng.state) == state_a, "same seed reproduces the exact damage popup position")
	# accumulation path merges the popup without drawing new RNG
	var popup = null
	for ft in g.ftexts:
		if bool(ft.get("dmg", false)):
			popup = ft
	g._add_damage_ftext(fake, 9.0, Data.WHITE)
	_check(g.ftexts.size() == 1 and str(g.ftexts[0].text) == "-20", "damage popups accumulate to -20 (got %d popups, '%s')" % [g.ftexts.size(), str(g.ftexts[0].text)])
	_check(int(g.sim_rng.state) == state_a, "accumulating into an existing popup does not consume extra RNG")
	_check(popup != null, "sanity: damage popup exists")
