extends RefCounted
## Gameplay data tables, tuning constants and shared HUD layout for Emerald Lanes.

const VIEW := Vector2(480.0, 270.0)
const WORLD := Vector2(1408.0, 1408.0)
const BLUE := 0
const RED := 1
const TEAM_NAMES := ["BLUE", "RED"]
const MAX_LEVEL := 15

# The three classic MOBA lanes of the 180-degree symmetric square map.
const LANE_TOP := 0
const LANE_BOT := 1
const LANE_MID := 0
const LANE_COUNT := 2
const INNER_TIER := 1
const LANE_IDS := ["top", "bottom"]
const LANE_NAMES := ["TOP", "BOT"]

# --- skill leveling (MLBB-style) ---
# Every hero level grants one skill point (15 total at level 15). Skills 1 and
# 2 hold up to 6 ranks each; the ultimate holds 3 ranks and unlocks one rank at
# hero levels 4, 8 and 12. Skills 1 and 2 are both learnable from level 1.
const SKILL_MAX_RANKS := [6, 6, 3]
const ULT_LEVELS := [4, 8, 12]
# Default auto-level plan: one entry per hero level (index 0 = level 1).
const SKILL_ORDER := [0, 1, 0, 2, 0, 0, 0, 2, 0, 1, 1, 2, 1, 1, 1]

# --- palette (UI + world markers) ---
const TEAM_COLOR := [Color(0.247, 0.549, 1.0), Color(1.0, 0.353, 0.29)]
const TEAM_DARK := [Color(0.11, 0.247, 0.561), Color(0.478, 0.122, 0.169)]
const TEAM_LIGHT := [Color(0.69, 0.91, 1.0), Color(1.0, 0.816, 0.541)]
const UI_BG := Color(0.055, 0.098, 0.169, 0.86)
const UI_BG_LIGHT := Color(0.141, 0.204, 0.322, 0.92)
const UI_BORDER := Color(0.478, 0.565, 0.706, 1.0)
const UI_BORDER_DARK := Color(0.078, 0.11, 0.176, 1.0)
const UI_TEXT := Color(0.957, 0.973, 0.996, 1.0)
const UI_DIM := Color(0.6, 0.671, 0.784, 1.0)
const GOLD := Color(1.0, 0.847, 0.29, 1.0)
const HP_GREEN := Color(0.294, 0.878, 0.416, 1.0)
const HP_RED := Color(0.937, 0.267, 0.267, 1.0)
const SHIELD := Color(0.6, 0.88, 1.0, 1.0)
const XP_COLOR := Color(0.95, 0.74, 0.25, 1.0)
const HEAL := Color(0.4, 0.96, 0.52, 1.0)
const DANGER := Color(1.0, 0.365, 0.31, 1.0)
const WHITE := Color(1.0, 1.0, 1.0, 1.0)

# --- world layout (Compact 2-lane Legendary Heroes-style arena, 1408 x 1408) ---
# Blue base is bottom-left, Red base is top-right. Exact 180-degree symmetry.
const FOUNTAINS := [Vector2(150.0, 1258.0), Vector2(1258.0, 150.0)]
const FOUNTAIN_RADIUS := 68.0
const PLAZA_RX := 124.0
const PLAZA_RY := 124.0
const PLAZA_CENTERS := [Vector2(226.0, 1182.0), Vector2(1182.0, 226.0)]
const HERO_SPAWNS := [
	[Vector2(145.0, 1265.0), Vector2(175.0, 1235.0), Vector2(125.0, 1215.0)],
	[Vector2(1263.0, 143.0), Vector2(1233.0, 173.0), Vector2(1283.0, 193.0)],
]
# [team][lane] (top, bottom)
const MINION_SPAWNS := [
	[Vector2(226.0, 1080.0), Vector2(328.0, 1182.0)],
	[Vector2(1080.0, 226.0), Vector2(1182.0, 328.0)],
]
const CAMP_SITES := [
	Vector2(470.0, 645.0), Vector2(630.0, 940.0),
	Vector2(938.0, 763.0), Vector2(778.0, 468.0),
]
const BOSS_PITS := [Vector2(704.0, 704.0)]
const CAMP_COLORS := ["blue", "red", "blue", "red"]

const LANE_HALF := 54.0
const WALK_LANE_HALF := 54.0
const LANE_CORNER_R := 100.0
const CORNER_TL := Vector2(326.0, 326.0)
const CORNER_BR := Vector2(1082.0, 1082.0)
const ROUTE_OFFSET := 32.0
const ROUTE_ARC_R := 68.0
const TOP_LANE_X := 226.0
const TOP_LANE_Y := 226.0
const BOT_LANE_Y := 1182.0
const RIGHT_LANE_X := 1182.0

const WALK_X_MIN := 72.0
const WALK_X_MAX := 1336.0
const WALK_Y_MIN := 72.0
const WALK_Y_MAX := 1336.0

const RIVER_HALF := 34.0
const RIVER_POOL_RX := 86.0
const RIVER_POOL_RY := 72.0
const RIVER_POOLS := [Vector2(704.0, 704.0)]
const RIVER_K_TABLE := [
	[0.0, 0.0], [352.0, 12.0], [704.0, 0.0],
]
const BRIDGES := [
	{"s": 256.0, "half_s": 36.0, "half_k": 78.0},
	{"s": 1152.0, "half_s": 36.0, "half_k": 78.0},
]


static func river_coords(p: Vector2) -> Vector2:
	return Vector2((p.x + p.y) * 0.5, (p.x - p.y) * 0.7071067811865476)


static func river_point(s: float, k: float) -> Vector2:
	return Vector2(s + k * 0.7071067811865476, s - k * 0.7071067811865476)


static func _river_k_base(s: float) -> float:
	var sc: float = clampf(s, 0.0, 704.0)
	var tbl: Array = RIVER_K_TABLE
	for i in range(tbl.size() - 1):
		var a: Array = tbl[i]
		var b: Array = tbl[i + 1]
		if sc >= float(a[0]) and sc <= float(b[0]):
			var t: float = (sc - float(a[0])) / maxf(0.001, float(b[0]) - float(a[0]))
			# smoothstep gives a soft, organic river bend without extra samples
			t = t * t * (3.0 - 2.0 * t)
			return lerpf(float(a[1]), float(b[1]), t)
	return 0.0


## River centreline k-offset at diagonal position s (odd-symmetric around the map centre).
static func river_k(s: float) -> float:
	var sc: float = clampf(s, 0.0, 1408.0)
	if sc > 704.0:
		return -_river_k_base(1408.0 - sc)
	return _river_k_base(sc)


## Half width of the diagonal river band at position s (the boss pools are
## separate ovals tested in river_water_at).
static func river_half_width(s: float) -> float:
	return RIVER_HALF + 3.0 * sin(s * 0.018)


static func in_river_pool(p: Vector2, r: float = 0.0) -> bool:
	var m: float = 5.0 + r * 0.5
	for c in RIVER_POOLS:
		var dx: float = (p.x - float(c.x)) / (RIVER_POOL_RX + m)
		var dy: float = (p.y - float(c.y)) / (RIVER_POOL_RY + m)
		if dx * dx + dy * dy <= 1.0:
			return true
	return false


static func river_water_at(p: Vector2, r: float = 0.0) -> bool:
	var rc: Vector2 = river_coords(p)
	if absf(rc.y - river_k(rc.x)) <= river_half_width(rc.x) + 5.0 + r * 0.5:
		return true
	return in_river_pool(p, r)


static func on_bridge(p: Vector2, r: float = 0.0) -> bool:
	var rc: Vector2 = river_coords(p)
	for b in BRIDGES:
		var ks: float = float(b.s)
		if absf(rc.x - ks) <= float(b.half_s) - r and absf(rc.y - river_k(ks)) <= float(b.half_k) - r:
			return true
	return false


# Sculpted stone jungle divider walls (12 symmetric segments matching tools/gen_bg.py)
# Each entry is [a, b, half_thickness]. Heroes and minions collide with these while
# walking; dash skills may leap over thin walls onto a walkable landing point.
const JUNGLE_WALLS := [
	[Vector2(375.0, 555.0), Vector2(445.0, 595.0), 12.5],
	[Vector2(1033.0, 853.0), Vector2(963.0, 813.0), 12.5],
	[Vector2(520.0, 825.0), Vector2(595.0, 855.0), 12.5],
	[Vector2(888.0, 583.0), Vector2(813.0, 553.0), 12.5],
	[Vector2(740.0, 960.0), Vector2(820.0, 940.0), 12.5],
	[Vector2(668.0, 448.0), Vector2(588.0, 468.0), 12.5],
]

const BUSHES := [
	[Vector2(315.0, 745.0), 22.0, 13.0], [Vector2(1093.0, 663.0), 22.0, 13.0],
	[Vector2(315.0, 480.0), 20.0, 13.0], [Vector2(1093.0, 928.0), 20.0, 13.0],
	[Vector2(660.0, 1092.0), 22.0, 13.0], [Vector2(748.0, 316.0), 22.0, 13.0],
	[Vector2(925.0, 1092.0), 20.0, 13.0], [Vector2(483.0, 316.0), 20.0, 13.0],
	[Vector2(545.0, 680.0), 23.0, 14.0], [Vector2(863.0, 728.0), 23.0, 14.0],
	[Vector2(680.0, 845.0), 23.0, 14.0], [Vector2(728.0, 563.0), 23.0, 14.0],
	[Vector2(142.0, 760.0), 18.0, 26.0], [Vector2(1266.0, 648.0), 18.0, 26.0],
	[Vector2(648.0, 1266.0), 26.0, 18.0], [Vector2(760.0, 142.0), 26.0, 18.0],
]


static func in_jungle_wall(p: Vector2, r: float = 0.0) -> bool:
	for w in JUNGLE_WALLS:
		var a: Vector2 = w[0]
		var b: Vector2 = w[1]
		var ab: Vector2 = b - a
		var len2: float = ab.length_squared()
		var t: float = clampf((p - a).dot(ab) / len2, 0.0, 1.0) if len2 > 0.001 else 0.0
		var closest: Vector2 = a + ab * t
		var rad: float = float(w[2]) + r
		if p.distance_squared_to(closest) < rad * rad:
			return true
	return false


static func in_bush(p: Vector2) -> int:
	for i in range(BUSHES.size()):
		var b: Array = BUSHES[i]
		var c: Vector2 = b[0]
		var rx: float = float(b[1])
		var ry: float = float(b[2])
		if absf(p.x - c.x) > rx or absf(p.y - c.y) > ry:
			continue
		var nx: float = (p.x - c.x) / rx
		var ny: float = (p.y - c.y) / ry
		if nx * nx + ny * ny <= 1.0:
			return i
	return -1


static func _push_line(out: Array, a: Vector2, b: Vector2, step: float = 110.0) -> void:
	var d: Vector2 = b - a
	var n: int = maxi(1, int(ceil(d.length() / maxf(1.0, step))))
	for i in range(1, n + 1):
		out.append(a.lerp(b, float(i) / float(n)))


static func _push_arc(out: Array, c: Vector2, r: float, a0: float, a1: float, steps: int = 4) -> void:
	for i in range(1, steps + 1):
		var a: float = lerpf(a0, a1, float(i) / float(steps))
		out.append(c + Vector2(cos(a), sin(a)) * r)


## Lane centreline for one lane, walking from the blue base toward the red base.
static func lane_centerline(lane: int) -> Array:
	var out: Array = []
	match lane:
		LANE_TOP:
			out.append(Vector2(TOP_LANE_X, 1080.0))
			out.append(Vector2(TOP_LANE_X, CORNER_TL.y))
			_push_arc(out, CORNER_TL, LANE_CORNER_R, PI, PI * 1.5, 6)
			_push_line(out, Vector2(CORNER_TL.x, TOP_LANE_Y), Vector2(1080.0, TOP_LANE_Y), 100.0)
			_push_line(out, Vector2(1080.0, TOP_LANE_Y), Vector2(1182.0, 226.0), 110.0)
		LANE_BOT:
			out.append(Vector2(328.0, BOT_LANE_Y))
			out.append(Vector2(CORNER_BR.x, BOT_LANE_Y))
			_push_arc(out, CORNER_BR, LANE_CORNER_R, PI * 0.5, 0.0, 6)
			_push_line(out, Vector2(RIGHT_LANE_X, CORNER_BR.y), Vector2(RIGHT_LANE_X, 328.0), 100.0)
			_push_line(out, Vector2(RIGHT_LANE_X, 328.0), Vector2(1182.0, 226.0), 110.0)
	return out


static func lane_centerlines() -> Array:
	return [lane_centerline(LANE_TOP), lane_centerline(LANE_BOT)]


static func blue_routes() -> Array:
	var top: Array = []
	top.append(Vector2(226.0, 1080.0))
	_push_line(top, Vector2(226.0, 1080.0), Vector2(258.0, 1020.0), 999.0)
	_push_line(top, Vector2(258.0, 1020.0), Vector2(258.0, 326.0), 96.0)
	_push_arc(top, CORNER_TL, ROUTE_ARC_R, PI, PI * 1.5, 4)
	_push_line(top, Vector2(326.0, 258.0), Vector2(1080.0, 258.0), 96.0)
	_push_line(top, Vector2(1080.0, 258.0), Vector2(1182.0, 226.0), 999.0)

	var bot: Array = []
	bot.append(Vector2(328.0, 1182.0))
	_push_line(bot, Vector2(328.0, 1182.0), Vector2(388.0, 1150.0), 999.0)
	_push_line(bot, Vector2(388.0, 1150.0), Vector2(1082.0, 1150.0), 96.0)
	_push_arc(bot, CORNER_BR, ROUTE_ARC_R, PI * 0.5, 0.0, 4)
	_push_line(bot, Vector2(1150.0, 1082.0), Vector2(1150.0, 328.0), 96.0)
	_push_line(bot, Vector2(1150.0, 328.0), Vector2(1182.0, 226.0), 999.0)
	return [top, bot]


static func _mirror_route(src: Array) -> Array:
	var out: Array = []
	for p in src:
		out.append(Vector2(WORLD.x - float(p.x), WORLD.y - float(p.y)))
	return out


static func red_routes() -> Array:
	var b: Array = blue_routes()
	return [_mirror_route(b[LANE_BOT]), _mirror_route(b[LANE_TOP])]


# --- minion waves ---
# First wave at 0:10, then every 30 s. Each lane and team fields a standard
# wave of 3 melee + 2 ranged (caster/lancer) + 1 siege, plus a super minion
# every wave once the enemy inner (tier 2) tower in that lane is down.
const WAVE_INTERVAL := 30.0
const FIRST_WAVE_DELAY := 10.0
const WAVE_COMPOSITION := ["melee", "melee", "melee", "caster", "caster", "siege"]

# Call of Charging: minion movement speed gains +4 px/s per full match minute,
# capped at +32 px/s (reached at 8:00). HP, attack damage and gold bounty grow
# smoothly with match time as well (capped at 12 minutes so late game stays sane).
const MINION_SPEED_BONUS_PER_MIN := 4.0
const MINION_SPEED_BONUS_MAX := 32.0
const MINION_SCALE_CAP_MIN := 12.0
const MINION_HP_GROWTH_PER_MIN := 0.075
const MINION_DMG_GROWTH_PER_MIN := 0.045
const MINION_GOLD_GROWTH_PER_MIN := 0.025
# Tiny extra growth per wave number on top of the smooth match-time scaling.
const MINION_HP_WAVE_GROWTH := 0.008
const MINION_DMG_WAVE_GROWTH := 0.005

# --- minion combat / rewards ---
const REWARD_RADIUS := 140.0
const PROXIMITY_GOLD_SHARE := 0.8
const BACKDOOR_SHIELD := 0.6
const MINION_LEASH_EXTRA := 30.0
const HERO_ATTACK_TRACK_TIME := 2.5
const MINION_STATE_MARCH := "march"
const MINION_STATE_COMBAT := "combat"

# --- structures ---
# 3 lanes x 3 towers per team (tier 0 outer -> 1 middle -> 2 inner) + 1 core.
# Towers are vulnerable in tier order inside their lane; a core unlocks as soon
# as ANY enemy inner (tier 2) tower falls. Pack spawn measurements place the
# towers on the lane centre lines; all 20 entries are 180-degree symmetric.
const STRUCTURES := [
	{"team": 0, "lane": LANE_TOP, "cls": "tower", "pos": Vector2(226.0, 940.0), "tier": 1, "hp": 1050.0, "dmg": 64.0, "range": 100.0, "rate": 0.85, "sprite_row": 0},
	{"team": 0, "lane": LANE_TOP, "cls": "tower", "pos": Vector2(226.0, 610.0), "tier": 0, "hp": 950.0, "dmg": 64.0, "range": 100.0, "rate": 0.85, "sprite_row": 0},
	{"team": 0, "lane": LANE_BOT, "cls": "tower", "pos": Vector2(468.0, 1182.0), "tier": 1, "hp": 1050.0, "dmg": 64.0, "range": 100.0, "rate": 0.85, "sprite_row": 0},
	{"team": 0, "lane": LANE_BOT, "cls": "tower", "pos": Vector2(798.0, 1182.0), "tier": 0, "hp": 950.0, "dmg": 64.0, "range": 100.0, "rate": 0.85, "sprite_row": 0},
	{"team": 0, "lane": -1, "cls": "core", "pos": Vector2(226.0, 1182.0), "tier": 0, "hp": 1600.0, "dmg": 52.0, "range": 106.0, "rate": 1.0, "sprite_row": 1},
	{"team": 1, "lane": LANE_TOP, "cls": "tower", "pos": Vector2(610.0, 226.0), "tier": 0, "hp": 950.0, "dmg": 64.0, "range": 100.0, "rate": 0.85, "sprite_row": 2},
	{"team": 1, "lane": LANE_TOP, "cls": "tower", "pos": Vector2(940.0, 226.0), "tier": 1, "hp": 1050.0, "dmg": 64.0, "range": 100.0, "rate": 0.85, "sprite_row": 2},
	{"team": 1, "lane": LANE_BOT, "cls": "tower", "pos": Vector2(1182.0, 798.0), "tier": 0, "hp": 950.0, "dmg": 64.0, "range": 100.0, "rate": 0.85, "sprite_row": 2},
	{"team": 1, "lane": LANE_BOT, "cls": "tower", "pos": Vector2(1182.0, 468.0), "tier": 1, "hp": 1050.0, "dmg": 64.0, "range": 100.0, "rate": 0.85, "sprite_row": 2},
	{"team": 1, "lane": -1, "cls": "core", "pos": Vector2(1182.0, 226.0), "tier": 0, "hp": 1600.0, "dmg": 52.0, "range": 106.0, "rate": 1.0, "sprite_row": 3},
]

# --- hero roles and attack ranges ---
# Range bands are stored in lane range units: 1 range unit = 24 px. Each band
# is an inclusive [min, max] Vector2. "basic" is the standard basic-attack band;
# "enhanced" is the enhanced / ranged-state band used by skills and enhanced
# passives (Support instead has a second standard "ranged" band).
const RANGE_UNIT := 24.0
const ROLE_LIST := ["tank", "fighter", "assassin", "mage", "marksman", "support"]
const ROLE_RANGES := {
	"tank": {
		"label": "TANK",
		"basic": Vector2(1.4, 3.5), "basic_label": "STANDARD MELEE",
		"enhanced": Vector2(4.5, 4.9), "enhanced_label": "RANGED/ENHANCED FORMS",
	},
	"fighter": {
		"label": "FIGHTER",
		"basic": Vector2(1.4, 3.8), "basic_label": "STANDARD MELEE",
		"enhanced": Vector2(4.0, 5.0), "enhanced_label": "ENHANCED/RANGED STATES",
	},
	"assassin": {
		"label": "ASSASSIN",
		"basic": Vector2(1.4, 3.8), "basic_label": "STANDARD MELEE",
		"enhanced": Vector2(4.0, 4.5), "enhanced_label": "RANGED/HYBRID FORMS",
	},
	"mage": {
		"label": "MAGE",
		"basic": Vector2(3.8, 5.0), "basic_label": "STANDARD BASIC ATTACKS",
		"enhanced": Vector2(5.5, 5.5), "enhanced_label": "ENHANCED PASSIVE",
	},
	"marksman": {
		"label": "MARKSMAN",
		"basic": Vector2(4.2, 5.3), "basic_label": "STANDARD BASIC ATTACKS",
		"enhanced": Vector2(6.0, 7.1), "enhanced_label": "ENHANCED PASSIVES/SKILLS",
	},
	"support": {
		"label": "SUPPORT",
		"basic": Vector2(2.8, 3.2), "basic_label": "MELEE",
		"ranged": Vector2(4.1, 4.9), "ranged_label": "RANGED",
	},
}

# --- heroes ---
const HERO_LIST := ["bramble", "ember", "tide", "valen"]
const HEROES := {
	"bramble": {
		"name": "BRAMBLE", "title": "LEAF ARCHER", "role": "marksman", "row": 0, "color": Color(0.43, 0.88, 0.42),
		"hp": 550.0, "hp_lvl": 76.0, "atk": 27.0, "atk_lvl": 4.4, "reach": 110.0, "reach_enh": 160.0, "rate": 0.66,
		"speed": 88.0, "proj": "arrow", "radius": 7.0,
		"bot": {"engage": 112.0, "retreat": 0.30, "skill_range": 150.0},
		"level_order": SKILL_ORDER,
		"skills": [
			{"name": "THORN SHOT", "type": "line", "cd": 5.0, "range": 160.0, "width": 12.0, "speed": 340.0, "dmg_ranks": [62.0, 84.0, 106.0, 128.0, 150.0, 172.0], "pierce": true, "color": Color(0.72, 0.94, 0.44), "core": Color(0.95, 1.0, 0.8)},
			{"name": "VINE DASH", "type": "dash", "cd": 7.0, "range": 88.0, "width": 16.0, "dmg_ranks": [30.0, 42.0, 54.0, 66.0, 78.0, 90.0], "color": Color(0.36, 0.81, 0.35)},
			{"name": "BLOOM BURST", "type": "aoe", "cd": 11.0, "range": 120.0, "radius": 40.0, "delay": 0.5, "dmg_ranks": [60.0, 115.0, 175.0], "slow": 0.35, "slow_time": 1.5, "color": Color(1.0, 0.847, 0.29)},
		],
	},
	"ember": {
		"name": "EMBER", "title": "FLAME BRAWLER", "role": "fighter", "row": 1, "color": Color(1.0, 0.48, 0.29),
		"hp": 680.0, "hp_lvl": 94.0, "atk": 31.0, "atk_lvl": 5.0, "reach": 34.0, "reach_enh": 108.0, "rate": 0.62,
		"speed": 92.0, "proj": "", "radius": 7.0,
		"bot": {"engage": 46.0, "retreat": 0.30, "skill_range": 56.0},
		"level_order": SKILL_ORDER,
		"skills": [
			{"name": "FLAME SLASH", "type": "slash", "cd": 4.5, "range": 58.0, "arc": 110.0, "dmg_ranks": [58.0, 78.0, 98.0, 118.0, 138.0, 158.0], "color": Color(1.0, 0.52, 0.25)},
			{"name": "BLAZE DASH", "type": "dash", "cd": 7.5, "range": 96.0, "width": 18.0, "dmg_ranks": [42.0, 55.0, 68.0, 81.0, 94.0, 107.0], "color": Color(1.0, 0.45, 0.2)},
			{"name": "CINDER RING", "type": "self_aoe", "cd": 10.0, "radius": 62.0, "delay": 0.18, "dmg_ranks": [64.0, 122.0, 184.0], "slow": 0.30, "slow_time": 1.5, "color": Color(1.0, 0.6, 0.25)},
		],
	},
	"tide": {
		"name": "TIDE", "title": "TIDE MAGE", "role": "mage", "row": 2, "color": Color(0.33, 0.72, 0.96),
		"hp": 590.0, "hp_lvl": 82.0, "atk": 24.0, "atk_lvl": 4.0, "reach": 104.0, "reach_enh": 132.0, "rate": 0.72,
		"speed": 86.0, "proj": "orb", "radius": 7.0,
		"bot": {"engage": 104.0, "retreat": 0.34, "skill_range": 140.0},
		"level_order": SKILL_ORDER,
		"skills": [
			{"name": "TIDE BOLT", "type": "line", "cd": 4.5, "range": 155.0, "width": 14.0, "speed": 300.0, "dmg_ranks": [62.0, 84.0, 106.0, 128.0, 150.0, 172.0], "pierce": false, "color": Color(0.33, 0.66, 0.94), "core": Color(0.8, 0.97, 1.0)},
			{"name": "WAVE STEP", "type": "dash", "cd": 8.0, "range": 78.0, "width": 16.0, "dmg_ranks": [18.0, 25.0, 32.0, 39.0, 46.0, 53.0], "shield_ranks": [50.0, 72.0, 94.0, 116.0, 138.0, 160.0], "shield_time": 2.5, "color": Color(0.45, 0.85, 1.0)},
			{"name": "EBB AND FLOW", "type": "heal", "cd": 14.0, "radius": 86.0, "heal_ranks": [55.0, 115.0, 180.0], "color": Color(0.45, 0.95, 0.8)},
		],
	},
	"valen": {
		"name": "VALEN", "title": "CRIMSON SPEAR", "role": "assassin", "row": 3, "color": Color(0.92, 0.24, 0.34),
		"hp": 610.0, "hp_lvl": 78.0, "atk": 34.0, "atk_lvl": 5.5, "reach": 38.0, "reach_enh": 102.0, "rate": 0.58,
		"speed": 98.0, "proj": "", "radius": 7.0,
		"passive": "EYE OF THE ABYSS",
		"bot": {"engage": 54.0, "retreat": 0.28, "skill_range": 96.0},
		"level_order": SKILL_ORDER,
		"skills": [
			{"name": "DAUNTLESS SWEEP", "type": "slash", "cd": 5.0, "range": 66.0, "arc": 115.0, "dmg_ranks": [65.0, 86.0, 107.0, 128.0, 149.0, 170.0], "stun_marked": 0.9, "marks": true, "color": Color(0.28, 0.85, 0.98)},
			{"name": "VENGEFUL DASH", "type": "dash", "cd": 7.5, "range": 102.0, "width": 18.0, "dmg_ranks": [55.0, 72.0, 89.0, 106.0, 123.0, 140.0], "reset_on_marked": true, "color": Color(0.32, 0.88, 1.0)},
			{"name": "FINAL HARVEST", "type": "slash", "cd": 11.5, "range": 84.0, "arc": 220.0, "dmg_ranks": [110.0, 175.0, 245.0], "displace_side": 32.0, "marks": true, "color": Color(0.95, 0.24, 0.34)},
		],
	},
}

# --- minions ---
# Melee (Infantry), Ranged (Lancer / "caster" key kept for save and test
# compatibility), Siege (Cannon) and the lane-empowered Super Minion.
const MINIONS := {
	"melee": {"name": "INFANTRY", "hp": 250.0, "dmg": 14.0, "reach": 20.0, "aggro": 58.0, "rate": 1.0, "speed": 46.0, "radius": 5.5, "gold": 20, "xp": 26, "proj": "", "sheet_row": 0, "struct_mult": 1.0, "sprite": "small"},
	"caster": {"name": "LANCER", "hp": 170.0, "dmg": 21.0, "reach": 66.0, "aggro": 78.0, "rate": 1.2, "speed": 46.0, "radius": 5.0, "gold": 19, "xp": 24, "proj": "minion_orb", "sheet_row": 1, "struct_mult": 1.0, "sprite": "small"},
	"siege": {"name": "CANNON", "hp": 520.0, "dmg": 32.0, "reach": 84.0, "aggro": 94.0, "rate": 1.45, "speed": 40.0, "radius": 8.0, "gold": 55, "xp": 60, "proj": "siege_orb", "sheet_row": 0, "struct_mult": 1.6, "sprite": "siege"},
	"super": {"name": "SUPER MINION", "hp": 1100.0, "dmg": 55.0, "reach": 30.0, "aggro": 70.0, "rate": 1.1, "speed": 44.0, "radius": 7.0, "gold": 80, "xp": 95, "proj": "", "sheet_row": 0, "struct_mult": 1.8, "sprite": "super"},
}


## Inclusive range band in lane range units (1 unit = 24 px) for `role` and
## `band` ("basic", "enhanced" or "ranged"). Returns Vector2.ZERO if absent.
static func role_band_units(role: String, band: String = "basic") -> Vector2:
	if not ROLE_RANGES.has(role):
		return Vector2.ZERO
	var rd: Dictionary = ROLE_RANGES[role]
	if rd.has(band):
		return rd[band]
	return Vector2.ZERO


## Inclusive range band converted to world pixels.
static func role_band_px(role: String, band: String = "basic") -> Vector2:
	return role_band_units(role, band) * RANGE_UNIT


static func role_band_label(role: String, band: String = "basic") -> String:
	if not ROLE_RANGES.has(role):
		return ""
	var rd: Dictionary = ROLE_RANGES[role]
	return str(rd.get(band + "_label", ""))


static func hero_role(kind: String) -> String:
	return str(HEROES[kind].get("role", "fighter"))


static func hero_role_label(kind: String) -> String:
	var role: String = hero_role(kind)
	return str(ROLE_RANGES[role].label) if ROLE_RANGES.has(role) else role.to_upper()


## Basic attack reach in pixels, or the enhanced reach when `enhanced` is true.
static func hero_reach(kind: String, enhanced: bool = false) -> float:
	var hd: Dictionary = HEROES[kind]
	if enhanced and hd.has("reach_enh"):
		return float(hd.reach_enh)
	return float(hd.reach)


static func hero_reach_units(kind: String, enhanced: bool = false) -> float:
	return hero_reach(kind, enhanced) / RANGE_UNIT


## Compact range readout for HUD/debug, e.g. "4.6/6.7U".
static func hero_range_text(kind: String, enhanced: bool = true) -> String:
	var s: String = "%.1f" % hero_reach_units(kind, false)
	if enhanced and HEROES[kind].has("reach_enh"):
		s += "/%.1f" % hero_reach_units(kind, true)
	return s + "U"


## Per-rank skill value for `key` ("dmg", "shield" or "heal") from a skill's
## `<key>_ranks` array. Rank is 1-based; rank <= 0 or a missing table returns 0.
static func skill_rank_value(sk: Dictionary, key: String, rank: int) -> float:
	if rank <= 0:
		return 0.0
	var arr = sk.get(key + "_ranks", null)
	if arr == null or arr.size() == 0:
		return 0.0
	var idx: int = mini(rank, arr.size()) - 1
	return float(arr[idx])


## XP required to advance from `level` to `level + 1`. Linear curve (3850 XP in
## total), tuned so bot matches finish in a compact 7-13 minute window.
static func xp_needed(level: int) -> float:
	return 80.0 + 30.0 * float(level - 1)


static func hero_max_hp(kind: String, level: int) -> float:
	var h: Dictionary = HEROES[kind]
	return h.hp + h.hp_lvl * float(level - 1)


static func hero_atk(kind: String, level: int) -> float:
	var h: Dictionary = HEROES[kind]
	return h.atk + h.atk_lvl * float(level - 1)


static func respawn_time(level: int) -> float:
	return 5.0 + 1.9 * float(level)


## Call of Charging: additive minion speed bonus in px/s at match time `t`.
static func minion_speed_bonus(t: float) -> float:
	return minf(MINION_SPEED_BONUS_MAX, maxf(0.0, t) / 60.0 * MINION_SPEED_BONUS_PER_MIN)


## Current minion movement speed in px/s: kind base speed + Call of Charging bonus.
static func minion_speed(kind: String, t: float) -> float:
	return float(MINIONS[kind].speed) + minion_speed_bonus(t)


## Global melee-equivalent speed ratio for HUD/debug readouts.
static func minion_speed_mult(t: float) -> float:
	return (46.0 + minion_speed_bonus(t)) / 46.0


## Smooth match-time scaling for minion stats (capped at 12 minutes).
static func _minion_time_min(t: float) -> float:
	return minf(maxf(0.0, t) / 60.0, MINION_SCALE_CAP_MIN)


static func minion_hp_mult(t: float) -> float:
	return 1.0 + MINION_HP_GROWTH_PER_MIN * _minion_time_min(t)


static func minion_dmg_mult(t: float) -> float:
	return 1.0 + MINION_DMG_GROWTH_PER_MIN * _minion_time_min(t)


static func minion_gold_mult(t: float) -> float:
	return 1.0 + MINION_GOLD_GROWTH_PER_MIN * _minion_time_min(t)


## Combined wave HP / damage multipliers: smooth match-time growth plus a small
## per-wave increment (wave is 1-based).
static func minion_wave_hp_mult(wave: int, t: float) -> float:
	return minion_hp_mult(t) * (1.0 + MINION_HP_WAVE_GROWTH * float(maxi(0, wave - 1)))


static func minion_wave_dmg_mult(wave: int, t: float) -> float:
	return minion_dmg_mult(t) * (1.0 + MINION_DMG_WAVE_GROWTH * float(maxi(0, wave - 1)))


const TUTORIAL_LINES := [
	"TAP SKILL: AUTO-AIM",
	"DRAG: AIM  X: CANCEL",
	"TAP SWORD: ATTACK",
	"TAP +: LEARN SKILL",
]


## Shared HUD layout in logical viewport coordinates (also used for touch hit-tests).
## Top-left: square minimap + hero card + POINTS / AUTO skill-level strip.
## Top-centre: clock + team kills. Top-right: gold/KDA with the pause button fused
## to its right edge. Bottom-left: joystick pulled inward for thumb reach.
## Bottom-right: sword button with three skills arcing around it, hero / structure
## target helpers and per-skill "+" upgrade badges. A wide clear gap runs between
## the two bottom clusters for the aim pill, pref banner and tutorial.
static func hud_layout(vp: Vector2) -> Dictionary:
	var w: float = vp.x
	var h: float = vp.y
	var atk := Vector2(w - 88.0, h - 72.0)
	var skills := [atk + Vector2(-62.0, 21.0), atk + Vector2(-55.0, -34.0), atk + Vector2(4.0, -65.0)]
	return {
		"minimap": Rect2(4.0, 4.0, 88.0, 88.0),
		"hero_card": Rect2(4.0, 95.0, 126.0, 40.0),
		"sp": Rect2(4.0, 139.0, 56.0, 16.0),
		"auto": Rect2(64.0, 139.0, 66.0, 16.0),
		"score": Rect2(round(w * 0.5 - 46.0), 2.0, 92.0, 18.0),
		"info": Rect2(w - 104.0, 4.0, 76.0, 30.0),
		"pause": Rect2(w - 28.0, 4.0, 24.0, 30.0),
		"quick_buy": Rect2(w - 104.0, 38.0, 100.0, 22.0),
		"joy": Vector2(88.0, h - 72.0),
		"joy_r": 40.0,
		"joy_knob": 18.0,
		"joy_travel": 23.0,
		"recall": Vector2(152.0, h - 24.0),
		"recall_r": 14.0,
		"heal": Vector2(186.0, h - 24.0),
		"atk": atk,
		"atk_r": 28.0,
		"skills": skills,
		"skill_r": 21.0,
		"helmet": atk + Vector2(-28.0, 32.0),
		"helmet_r": 12.0,
		"tower": atk + Vector2(29.0, -33.0),
		"tower_r": 12.0,
		"up_off": Vector2(14.5, -14.5),
		"up_r": 9.0,
		"up_vis": 7.0,
		"cancel": Vector2(w - 130.0, 44.0),
		"cancel_r": 16.0,
		"bottom_cx": w * 0.5 - 16.0,
		"start": Rect2(w * 0.5 - 64.0, h * 0.645, 128.0, 28.0),
		"resume": Rect2(w * 0.5 - 58.0, h * 0.5 + 4.0, 116.0, 24.0),
		"restart": Rect2(w * 0.5 - 58.0, h * 0.5 + 34.0, 116.0, 24.0),
		"mute": Rect2(w * 0.5 - 58.0, h * 0.5 - 24.0, 116.0, 22.0),
		"again": Rect2(w * 0.5 - 64.0, h * 0.67, 128.0, 28.0),
	}


# ===========================================================================
# Quick-buy item shop (4 slots per hero, MLBB-style recommended build path)
# ===========================================================================
const MAX_ITEMS := 4

const ITEMS := {
	"boots": {
		"name": "SWIFT BOOTS", "short": "BOOTS", "cost": 240,
		"color": Color(0.35, 0.78, 1.0), "stat": "+16 SPD  +10% AS",
		"spd": 16.0, "as": 0.10, "atk": 0.0, "hp": 0.0, "skill": 0.0, "cdr": 0.0, "lifesteal": 0.0, "armor": 0.0,
	},
	"sunblade": {
		"name": "SUNBLADE", "short": "BLADE", "cost": 420,
		"color": Color(1.0, 0.68, 0.24), "stat": "+18 ATK  +12% LS",
		"spd": 0.0, "as": 0.0, "atk": 18.0, "hp": 0.0, "skill": 0.0, "cdr": 0.0, "lifesteal": 0.12, "armor": 0.0,
	},
	"frostmail": {
		"name": "FROST MAIL", "short": "MAIL", "cost": 450,
		"color": Color(0.42, 0.85, 0.96), "stat": "+220 HP  +14% ARM",
		"spd": 0.0, "as": 0.0, "atk": 0.0, "hp": 220.0, "skill": 0.0, "cdr": 0.0, "lifesteal": 0.0, "armor": 0.14,
	},
	"tome": {
		"name": "ARCANE TOME", "short": "TOME", "cost": 460,
		"color": Color(0.76, 0.45, 1.0), "stat": "+22% SKL +15% CDR",
		"spd": 0.0, "as": 0.0, "atk": 0.0, "hp": 0.0, "skill": 0.22, "cdr": 0.15, "lifesteal": 0.0, "armor": 0.0,
	},
	"stormfang": {
		"name": "STORMFANG", "short": "FANG", "cost": 620,
		"color": Color(1.0, 0.90, 0.35), "stat": "+28 ATK  +22% AS",
		"spd": 6.0, "as": 0.22, "atk": 28.0, "hp": 0.0, "skill": 0.0, "cdr": 0.0, "lifesteal": 0.0, "armor": 0.0,
	},
	"crown": {
		"name": "EMERALD CROWN", "short": "CROWN", "cost": 780,
		"color": Color(0.28, 0.95, 0.56), "stat": "+280 HP  +24% ALL",
		"spd": 0.0, "as": 0.0, "atk": 18.0, "hp": 280.0, "skill": 0.24, "cdr": 0.10, "lifesteal": 0.0, "armor": 0.08,
	},
}

const HERO_BUILDS := {
	"bramble": ["boots", "frostmail", "sunblade", "crown"],
	"ember": ["boots", "tome", "sunblade", "crown"],
	"tide": ["boots", "tome", "frostmail", "crown"],
	"valen": ["boots", "sunblade", "stormfang", "crown"],
}


static func hero_item_bonuses(items: Array) -> Dictionary:
	var b := {"spd": 0.0, "as": 0.0, "atk": 0.0, "hp": 0.0, "skill": 0.0, "cdr": 0.0, "lifesteal": 0.0, "armor": 0.0}
	for id in items:
		if not ITEMS.has(id):
			continue
		var it: Dictionary = ITEMS[id]
		b.spd += float(it.spd)
		b.as += float(it.as)
		b.atk += float(it.atk)
		b.hp += float(it.hp)
		b.skill += float(it.skill)
		b.cdr += float(it.cdr)
		b.lifesteal += float(it.lifesteal)
		b.armor += float(it.armor)
	b.cdr = minf(0.40, float(b.cdr))
	b.armor = minf(0.40, float(b.armor))
	return b


static func next_build_item(kind: String, owned: Array) -> String:
	if owned.size() >= MAX_ITEMS:
		return ""
	var build: Array = HERO_BUILDS.get(kind, HERO_BUILDS["bramble"])
	for id in build:
		if not owned.has(id):
			return str(id)
	return ""


# ===========================================================================
# Neutral jungle guardians & central Ancient Warden boss
# ===========================================================================
const NEUTRAL_TEAM := 2
const CAMP_FIRST_SPAWN := 12.0
const CAMP_RESPAWN_TIME := 45.0
const BOSS_FIRST_SPAWN := 40.0
const BOSS_RESPAWN_TIME := 75.0
const CAMP_LEASH_RANGE := 155.0

const JUNGLE_TYPES := {
	"blue": {
		"name": "AZURE GOLEM", "hp": 540.0, "hp_min": 55.0, "dmg": 28.0, "dmg_min": 3.5,
		"reach": 28.0, "rate": 1.15, "speed": 58.0, "radius": 13.0,
		"gold": 85, "xp": 115.0, "buff": "blue", "buff_dur": 35.0,
		"color": Color(0.28, 0.72, 1.0), "accent": Color(0.68, 0.94, 1.0),
	},
	"red": {
		"name": "EMBER DRAKE", "hp": 520.0, "hp_min": 55.0, "dmg": 34.0, "dmg_min": 4.0,
		"reach": 32.0, "rate": 1.05, "speed": 62.0, "radius": 13.0,
		"gold": 85, "xp": 115.0, "buff": "red", "buff_dur": 35.0,
		"color": Color(1.0, 0.44, 0.18), "accent": Color(1.0, 0.86, 0.36),
	},
	"boss": {
		"name": "ANCIENT WARDEN", "hp": 1450.0, "hp_min": 140.0, "dmg": 54.0, "dmg_min": 6.5,
		"reach": 42.0, "rate": 1.25, "speed": 54.0, "radius": 20.0,
		"gold": 180, "xp": 220.0, "buff": "warden", "buff_dur": 45.0,
		"color": Color(0.22, 0.88, 0.56), "accent": Color(1.0, 0.88, 0.34),
	},
}
