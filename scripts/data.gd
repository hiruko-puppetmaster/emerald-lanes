extends RefCounted
## Gameplay data tables, tuning constants and shared HUD layout for Emerald Lanes.

const VIEW := Vector2(480.0, 270.0)
const WORLD := Vector2(1920.0, 360.0)
const BLUE := 0
const RED := 1
const TEAM_NAMES := ["BLUE", "RED"]
const MAX_LEVEL := 15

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

# --- world layout ---
const FOUNTAINS := [Vector2(96.0, 180.0), Vector2(1824.0, 180.0)]
const FOUNTAIN_RADIUS := 72.0
const PLAZA_RX := 130.0
const PLAZA_RY := 84.0
const PLAZA_CENTERS := [Vector2(176.0, 180.0), Vector2(1744.0, 180.0)]

# Full lane polyline (blue base -> red base), used by debug overlay and walkability.
const LANE_POINTS := [
	Vector2(228.0, 190.0), Vector2(330.0, 180.0), Vector2(400.0, 180.0), Vector2(620.0, 180.0),
	Vector2(770.0, 166.0), Vector2(960.0, 198.0), Vector2(1150.0, 166.0), Vector2(1300.0, 180.0),
	Vector2(1520.0, 180.0), Vector2(1692.0, 180.0), Vector2(1744.0, 190.0),
]
# Waypoints minions follow (blue direction; red uses the reversed list with an exit step).
# The route weaves around all three towers on each side: above the inner tower,
# below the middle tower and below the outer tower, so it stays clear of every
# tower body while keeping the base-to-mid trip at ~16 s.
const MINION_ROUTE := [
	Vector2(258.0, 184.0), Vector2(330.0, 177.0),
	Vector2(331.0, 153.0), Vector2(389.0, 153.0), Vector2(440.0, 180.0),
	Vector2(528.0, 206.0), Vector2(540.0, 207.0), Vector2(612.0, 207.0),
	Vector2(700.0, 202.0), Vector2(790.0, 198.0), Vector2(960.0, 198.0),
	Vector2(1130.0, 198.0), Vector2(1220.0, 202.0), Vector2(1308.0, 207.0),
	Vector2(1380.0, 207.0), Vector2(1392.0, 206.0), Vector2(1480.0, 180.0),
	Vector2(1531.0, 153.0), Vector2(1589.0, 153.0), Vector2(1590.0, 177.0),
	Vector2(1662.0, 184.0),
]
const WALK_LANE_HALF := 47.0
# Heroes and minions may roam the whole lane band, including the grass between
# the lane strip and the forest edge. The winding river blocks movement except
# across the bridge deck (see tools/gen_bg.py for the matching art geometry).
const WALK_X_MIN := 24.0
const WALK_X_MAX := 1896.0
const WALK_Y_MIN := 100.0
const WALK_Y_MAX := 256.0
const RIVER_R := 23.0
# Bridge deck plus outer rail footprint (art: deck y 167..229, rails x 912..1004).
const BRIDGE_DECK := Rect2(912.0, 167.0, 92.0, 63.0)


static func river_center(y: float) -> float:
	return 958.0 + 9.0 * sin(y * 0.034) + 3.5 * sin(y * 0.085 + 1.0)


static func river_half_width(y: float) -> float:
	return RIVER_R + 2.2 * sin(y * 0.05 + 0.7)

# --- minion waves ---
# Waves spawn every 30 s starting at 0:10 (0:40, 1:10, ...). Base minion speeds
# put a wave in mid lane about 16 s after spawning (melee/caster 46 px/s along
# the ~755 px half-route); siege engines are slower. This lane is the only lane
# in the prototype, so there are no side-lane travel times to configure.
# Speed keeps the same 30 s spawn timer for the whole match: a small ramp each
# minute plus a chunkier boost at 12:00, capped at +60%.
const WAVE_INTERVAL := 30.0
const FIRST_WAVE_DELAY := 10.0
const MINION_SPEED_RAMP_PER_MIN := 0.015
const MINION_SPEED_BOOST_TIME := 720.0
const MINION_SPEED_BOOST := 0.15
const MINION_SPEED_MAX_MULT := 1.6

# --- structures (3 towers per team: tier 0 outer, tier 1 middle, tier 2 inner, then core) ---
# Blue structures are listed core -> inner -> middle -> outer, red outer -> middle -> inner -> core.
# Towers are 216 px apart (100 px attack radius leaves a 16 px safe seam between adjacent circles)
# and 336 px separate the two outer towers around mid lane. Outer towers sit on the sloped lane
# centre (y = 169.705 at x = 792 / 1128).
const STRUCTURES := [
	{"team": 0, "cls": "core", "pos": Vector2(176.0, 180.0), "hp": 1700.0, "dmg": 52.0, "range": 106.0, "rate": 1.0, "sprite_row": 1},
	{"team": 0, "cls": "tower", "pos": Vector2(360.0, 180.0), "tier": 2, "hp": 1050.0, "dmg": 64.0, "range": 100.0, "rate": 0.85, "sprite_row": 0},
	{"team": 0, "cls": "tower", "pos": Vector2(576.0, 180.0), "tier": 1, "hp": 1000.0, "dmg": 64.0, "range": 100.0, "rate": 0.85, "sprite_row": 0},
	{"team": 0, "cls": "tower", "pos": Vector2(792.0, 169.7053), "tier": 0, "hp": 950.0, "dmg": 64.0, "range": 100.0, "rate": 0.85, "sprite_row": 0},
	{"team": 1, "cls": "tower", "pos": Vector2(1128.0, 169.7053), "tier": 0, "hp": 950.0, "dmg": 64.0, "range": 100.0, "rate": 0.85, "sprite_row": 2},
	{"team": 1, "cls": "tower", "pos": Vector2(1344.0, 180.0), "tier": 1, "hp": 1000.0, "dmg": 64.0, "range": 100.0, "rate": 0.85, "sprite_row": 2},
	{"team": 1, "cls": "tower", "pos": Vector2(1560.0, 180.0), "tier": 2, "hp": 1050.0, "dmg": 64.0, "range": 100.0, "rate": 0.85, "sprite_row": 2},
	{"team": 1, "cls": "core", "pos": Vector2(1744.0, 180.0), "hp": 1700.0, "dmg": 52.0, "range": 106.0, "rate": 1.0, "sprite_row": 3},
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
const HERO_LIST := ["bramble", "ember", "tide"]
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
}

# --- minions ---
const MINIONS := {
	"melee": {"hp": 250.0, "dmg": 14.0, "reach": 20.0, "aggro": 58.0, "rate": 1.0, "speed": 46.0, "radius": 5.5, "gold": 20, "xp": 26, "proj": "", "sheet_row": 0, "struct_mult": 1.0},
	"caster": {"hp": 160.0, "dmg": 19.0, "reach": 64.0, "aggro": 74.0, "rate": 1.25, "speed": 46.0, "radius": 5.0, "gold": 18, "xp": 22, "proj": "minion_orb", "sheet_row": 1, "struct_mult": 1.0},
	"siege": {"hp": 500.0, "dmg": 30.0, "reach": 82.0, "aggro": 92.0, "rate": 1.5, "speed": 38.0, "radius": 8.0, "gold": 50, "xp": 55, "proj": "siege_orb", "sheet_row": 0, "struct_mult": 1.5},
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


## XP required to advance from `level` to `level + 1`. The curve is linear
## (80 XP for level 2 up to 310 XP for level 15, 3850 XP in total), tuned so
## autoplay matches still finish in roughly the old 8-16 minute window with 15
## levels and rank-based skills instead of level-scaled skills.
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


## Global minion movement multiplier at match time `t` (seconds). Starts at 1.0x
## (mid-lane arrival ~16.1 s), ramps 1.5% per minute and gets an extra +15% at
## 12:00, capped at 1.6x. Wave spawn timing is independent of this value.
static func minion_speed_mult(t: float) -> float:
	var m: float = 1.0 + MINION_SPEED_RAMP_PER_MIN * maxf(0.0, t) / 60.0
	if t >= MINION_SPEED_BOOST_TIME:
		m += MINION_SPEED_BOOST
	return minf(m, MINION_SPEED_MAX_MULT)


const TUTORIAL_LINES := [
	"TAP SKILL: AUTO-AIM",
	"DRAG: AIM  X: CANCEL",
	"TAP SWORD: ATTACK",
	"TAP +: LEARN SKILL",
]


## Shared HUD layout in logical viewport coordinates (also used for touch hit-tests).
## Top-left: minimap + hero card + POINTS / AUTO skill-level strip. Top-centre:
## clock + team kills. Top-right: gold/KDA with the pause button fused to its right
## edge. Bottom-left: joystick pulled inward for thumb reach. Bottom-right: sword
## button with three skills arcing around it, hero / structure target helpers and
## per-skill "+" upgrade badges. A wide clear gap runs between the two bottom
## clusters for the aim pill, pref banner and tutorial. All coordinates are logical
## pixels and fit both 480x270 (16:9) and 600x270 (20:9).
static func hud_layout(vp: Vector2) -> Dictionary:
	var w: float = vp.x
	var h: float = vp.y
	var atk := Vector2(w - 88.0, h - 72.0)
	var skills := [atk + Vector2(-62.0, 21.0), atk + Vector2(-55.0, -34.0), atk + Vector2(4.0, -65.0)]
	return {
		"minimap": Rect2(4.0, 4.0, 126.0, 28.0),
		"hero_card": Rect2(4.0, 35.0, 126.0, 40.0),
		"sp": Rect2(4.0, 79.0, 56.0, 16.0),
		"auto": Rect2(64.0, 79.0, 66.0, 16.0),
		"score": Rect2(round(w * 0.5 - 66.0), 4.0, 132.0, 30.0),
		"info": Rect2(w - 104.0, 4.0, 76.0, 30.0),
		"pause": Rect2(w - 28.0, 4.0, 24.0, 30.0),
		"joy": Vector2(88.0, h - 72.0),
		"joy_r": 40.0,
		"joy_knob": 18.0,
		"joy_travel": 23.0,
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
		"cancel": Vector2(w - 48.0, 76.0),
		"cancel_r": 22.0,
		"bottom_cx": w * 0.5 - 16.0,
		"start": Rect2(w * 0.5 - 64.0, h * 0.645, 128.0, 28.0),
		"resume": Rect2(w * 0.5 - 58.0, h * 0.5 + 4.0, 116.0, 24.0),
		"restart": Rect2(w * 0.5 - 58.0, h * 0.5 + 34.0, 116.0, 24.0),
		"again": Rect2(w * 0.5 - 64.0, h * 0.67, 128.0, 28.0),
	}
