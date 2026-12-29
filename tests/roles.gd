extends SceneTree
## Headless tests for role-based hero attack ranges: the six role tables,
## hero role mapping, basic attack reach enforcement and enhanced reach bands.
## Run with:
##   godot --headless --path . --script res://tests/roles.gd

const STAGE := Vector2(700.0, 1400.0)
const DT := 1.0 / 30.0
const RANGE_UNIT := 24.0
const EXPECTED_BANDS := {
	"tank": {"basic": Vector2(1.4, 3.5), "enhanced": Vector2(4.5, 4.9)},
	"fighter": {"basic": Vector2(1.4, 3.8), "enhanced": Vector2(4.0, 5.0)},
	"assassin": {"basic": Vector2(1.4, 3.8), "enhanced": Vector2(4.0, 4.5)},
	"mage": {"basic": Vector2(3.8, 5.0), "enhanced": Vector2(5.5, 5.5)},
	"marksman": {"basic": Vector2(4.2, 5.3), "enhanced": Vector2(6.0, 7.1)},
	"support": {"basic": Vector2(2.8, 3.2), "ranged": Vector2(4.1, 4.9)},
}
const HERO_ROLES := {"bramble": "marksman", "ember": "fighter", "tide": "mage", "valen": "assassin"}

var _fail := 0
var g
var Data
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
	Data = g.Data
	l = Data.hud_layout(g._vp())
	_test_role_table()
	_test_hero_mapping()
	_test_gameplay_reach()
	print("ROLES RESULT: %s (%d failures)" % ["PASS" if _fail == 0 else "FAIL", _fail])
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


func _vnear(a: Vector2, b: Vector2, eps: float = 0.0001) -> bool:
	return absf(a.x - b.x) <= eps and absf(a.y - b.y) <= eps


func _in_band(v: float, band: Vector2) -> bool:
	return v >= band.x - 0.00001 and v <= band.y + 0.00001


func _scenario(kind: String) -> void:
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
		h.hp = float(h.max_hp)
		h.cd = [0.0, 0.0, 0.0]
		h.atk_cd = 1e9
		h.ai_skill_wait = 1e9
		h.ai_state = "lane"
		h.target = null
		h.move = Vector2.ZERO
		h.moving = false
		var side: float = -40.0 if int(h.team) == 0 else 40.0
		h.pos = h.fountain + Vector2(side, -18.0 + float(i) * 7.0)
	g._update_vulnerability()
	var p = g.player
	p.kind = kind
	p.alive = true
	p.max_hp = Data.hero_max_hp(kind, 1)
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


func _dummy_minion(team: int, pos: Vector2):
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


func _step(seconds: float) -> void:
	var n: int = int(round(seconds / DT))
	for i in range(n):
		g._process(DT)


func _tap(pos: Vector2) -> void:
	g._touch_down(0, pos)
	g._touch_up(0, pos)


# ===========================================================================
# role table matches the requested range bands exactly
# ===========================================================================
func _test_role_table() -> void:
	_check(_near(float(Data.RANGE_UNIT), RANGE_UNIT), "1 range unit = 24 px")
	_check(Data.ROLE_LIST.size() == 6, "six roles are defined")
	_check(Data.ROLE_RANGES.size() == 6, "ROLE_RANGES has exactly six roles")
	var expected_order := ["tank", "fighter", "assassin", "mage", "marksman", "support"]
	_check(Data.ROLE_LIST == expected_order, "role order is tank/fighter/assassin/mage/marksman/support")
	for role in expected_order:
		_check(Data.ROLE_RANGES.has(role), "role %s exists" % role)
		if not Data.ROLE_RANGES.has(role):
			continue
		var rd: Dictionary = Data.ROLE_RANGES[role]
		var exp: Dictionary = EXPECTED_BANDS[role]
		_check(str(rd.get("label", "")) == role.to_upper(), "%s label is %s" % [role, role.to_upper()])
		for band in exp.keys():
			var want: Vector2 = exp[band]
			var got: Vector2 = Data.role_band_units(role, band)
			_check(_vnear(got, want), "%s %s band = %s units (got %s)" % [role, band, str(want), str(got)])
			var got_px: Vector2 = Data.role_band_px(role, band)
			_check(_vnear(got_px, want * RANGE_UNIT), "%s %s band = %s px (got %s)" % [role, band, str(want * RANGE_UNIT), str(got_px)])
			_check(Data.role_band_label(role, band) != "", "%s %s band has a label" % [role, band])
		# labels carry the requested mode wording
		var bl: String = str(rd.get("basic_label", ""))
		if role == "tank" or role == "fighter" or role == "assassin":
			_check(bl.find("MELEE") >= 0, "%s basic label names melee (%s)" % [role, bl])
		elif role == "mage" or role == "marksman":
			_check(bl.find("BASIC") >= 0, "%s basic label names basic attacks (%s)" % [role, bl])
		elif role == "support":
			_check(bl.find("MELEE") >= 0 and str(rd.get("ranged_label", "")).find("RANGED") >= 0, "support bands are labelled melee and ranged")
	# Support has melee + ranged standards, not an enhanced band; the other five have enhanced.
	_check(not (Data.ROLE_RANGES["support"] as Dictionary).has("enhanced"), "support has no extra enhanced band")
	_check((Data.ROLE_RANGES["support"] as Dictionary).has("ranged"), "support has a ranged band")
	for role in ["tank", "fighter", "assassin", "mage", "marksman"]:
		_check((Data.ROLE_RANGES[role] as Dictionary).has("enhanced"), "%s has an enhanced band" % role)
		_check(not (Data.ROLE_RANGES[role] as Dictionary).has("ranged"), "%s enhanced band is distinct from support ranged" % role)
	# helpers are defensive on unknown roles / bands
	_check(_vnear(Data.role_band_units("unknown", "basic"), Vector2.ZERO), "unknown role returns zero band")
	_check(_vnear(Data.role_band_units("tank", "missing"), Vector2.ZERO), "missing band returns zero band")
	_check(_vnear(Data.role_band_px("support", "ranged"), Vector2(4.1, 4.9) * RANGE_UNIT), "support ranged px helper")
	# enhanced band is narrower than or equal to base for every role that has one
	for role in ["tank", "fighter", "assassin", "mage", "marksman"]:
		var rd2: Dictionary = Data.ROLE_RANGES[role]
		var bb: Vector2 = rd2.basic
		var ee: Vector2 = rd2.enhanced
		_check(ee.x >= bb.y or ee == bb, "%s enhanced range starts at/above its basic band (basic %s, enhanced %s)" % [role, str(bb), str(ee)])


# ===========================================================================
# heroes map to roles and sit inside their role bands
# ===========================================================================
func _test_hero_mapping() -> void:
	for kind in Data.HERO_LIST:
		_check(Data.HEROES.has(kind), "hero %s exists" % kind)
		_check(HERO_ROLES.has(kind), "test expects a role for %s" % kind)
		var role: String = Data.hero_role(kind)
		_check(role == HERO_ROLES[kind], "%s role is %s (got %s)" % [kind, HERO_ROLES[kind], role])
		_check(Data.ROLE_RANGES.has(role), "%s role is in ROLE_RANGES" % kind)
		_check(Data.hero_role_label(kind) == str(Data.ROLE_RANGES[role].label), "%s role label matches table" % kind)
		var hd: Dictionary = Data.HEROES[kind]
		_check(hd.has("reach") and hd.has("reach_enh"), "%s defines reach and reach_enh" % kind)
		var basic_band: Vector2 = Data.role_band_units(role, "basic")
		var enh_band: Vector2 = Data.role_band_units(role, "enhanced")
		var basic_u: float = Data.hero_reach_units(kind, false)
		var enh_u: float = Data.hero_reach_units(kind, true)
		_check(_in_band(basic_u, basic_band), "%s basic reach %.2fU is inside %s basic band %s" % [kind, basic_u, role, str(basic_band)])
		_check(_in_band(enh_u, enh_band), "%s enhanced reach %.2fU is inside %s enhanced band %s" % [kind, enh_u, role, str(enh_band)])
		_check(_near(Data.hero_reach(kind), float(hd.reach)), "%s hero_reach(false) returns reach" % kind)
		_check(_near(Data.hero_reach(kind, true), float(hd.reach_enh)), "%s hero_reach(true) returns reach_enh" % kind)
		_check(_near(Data.hero_reach(kind) - basic_u * RANGE_UNIT, 0.0, 0.0001), "%s basic reach converts at 24 px/unit" % kind)
		_check(_near(Data.hero_reach(kind, true) - enh_u * RANGE_UNIT, 0.0, 0.0001), "%s enhanced reach converts at 24 px/unit" % kind)
		var rt: String = Data.hero_range_text(kind)
		_check(rt.find("/") >= 0 and rt.ends_with("U"), "%s range readout shows basic/enhanced units (%s)" % [kind, rt])
		print("  %s (%s): basic %.2fU=%.1fpx, enhanced %.2fU=%.1fpx, HUD text %s" % [kind, role, basic_u, Data.hero_reach(kind), enh_u, Data.hero_reach(kind, true), rt])
	# anchors: existing reaches stay in role bands, Bramble's Thorn Shot sits in the marksman enhanced band
	_check(_near(Data.hero_reach("bramble"), 110.0), "Bramble basic reach stays 110 px (4.58U marksman)")
	_check(_near(Data.hero_reach("ember"), 34.0), "Ember basic reach stays 34 px (1.42U fighter)")
	_check(_near(Data.hero_reach("tide"), 104.0), "Tide basic reach stays 104 px (4.33U mage)")
	_check(_near(Data.hero_reach("tide", true), 132.0), "Tide enhanced reach is 5.50U = 132 px")
	var thorn: Dictionary = Data.HEROES["bramble"].skills[0]
	_check(str(thorn.name) == "THORN SHOT" and _near(float(thorn.range), Data.hero_reach("bramble", true)), "Bramble Thorn Shot range equals the 160 px enhanced reach")
	_check(_in_band(float(thorn.range) / RANGE_UNIT, Data.role_band_units("marksman", "enhanced")), "Thorn Shot (%.2fU) sits inside the marksman enhanced band 6.0-7.1U" % (float(thorn.range) / RANGE_UNIT))


# ===========================================================================
# basic attacks in the live simulation use each hero's role reach
# ===========================================================================
func _test_gameplay_reach() -> void:
	var atk: Vector2 = l.atk
	for kind in Data.HERO_LIST:
		var reach: float = Data.hero_reach(kind)
		# just inside: distance - minion radius = reach + 1.0 <= reach + 2
		_scenario(kind)
		var m_in = _dummy_minion(1, STAGE + Vector2(reach + 6.5, 0.0))
		var hp0: float = m_in.hp
		_tap(atk)
		_check(float(g.player.atk_cd) > 0.0, "%s swings at a minion just inside its %.0f px role reach" % [kind, reach])
		if str(Data.HEROES[kind].proj) == "":
			var expect: float = hp0 - Data.hero_atk(kind, 1)
			_check(_near(float(m_in.hp), expect, 0.05), "%s melee hit lands at role reach (hp %.1f -> %.1f)" % [kind, hp0, float(m_in.hp)])
		else:
			_check(g.projectiles.size() == 1 and g.projectiles[0].target == m_in, "%s ranged shot is fired at role reach" % kind)
			if g.projectiles.size() == 1:
				_check(g.projectiles[0].src == g.player and bool(g.projectiles[0].is_basic), "%s ranged projectile belongs to the player's basic attack" % kind)
			_step(0.6)
			var expect_r: float = hp0 - Data.hero_atk(kind, 1)
			_check(_near(float(m_in.hp), expect_r, 0.05), "%s ranged hit lands for basic attack damage (hp %.1f -> %.1f)" % [kind, hp0, float(m_in.hp)])
		# just outside: distance - minion radius = reach + 5.0 > reach + 2
		_scenario(kind)
		var m_out = _dummy_minion(1, STAGE + Vector2(reach + 10.5, 0.0))
		var hp_out: float = m_out.hp
		g.projectiles.clear()
		_tap(atk)
		_check(_near(float(g.player.atk_cd), 0.0), "%s whiffs at a minion just outside its %.0f px role reach" % [kind, reach])
		_check(_near(float(m_out.hp), hp_out), "%s target outside role reach is untouched" % kind)
		_check(g.projectiles.size() == 0, "%s spawns no projectile outside role reach" % kind)
	# each hero has a different role reach, so the same 85 px gap is only hittable by ranged roles
	_scenario("ember")
	var probe = _dummy_minion(1, STAGE + Vector2(85.0, 0.0))
	_tap(atk)
	_check(_near(float(g.player.atk_cd), 0.0), "Ember's 34 px melee reach cannot hit a target 85 px away")
	_scenario("tide")
	probe = _dummy_minion(1, STAGE + Vector2(106.0, 0.0))
	_tap(atk)
	_check(float(g.player.atk_cd) > 0.0 and g.projectiles.size() == 1, "Tide's 104 px mage reach can hit a target 106 px away")
	_scenario("bramble")
	probe = _dummy_minion(1, STAGE + Vector2(114.0, 0.0))
	_tap(atk)
	_check(float(g.player.atk_cd) > 0.0 and g.projectiles.size() == 1, "Bramble's 110 px marksman reach can hit a target 114 px away")
