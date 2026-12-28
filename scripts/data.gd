extends RefCounted
## Gameplay data tables, tuning constants and shared HUD layout for Emerald Lanes.

const VIEW := Vector2(480.0, 270.0)
const WORLD := Vector2(1920.0, 360.0)
const BLUE := 0
const RED := 1
const TEAM_NAMES := ["BLUE", "RED"]
const MAX_LEVEL := 9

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
const MINION_ROUTE := [
	Vector2(262.0, 184.0), Vector2(330.0, 180.0),
	Vector2(362.0, 153.0), Vector2(442.0, 153.0), Vector2(480.0, 178.0),
	Vector2(574.0, 207.0), Vector2(666.0, 207.0), Vector2(704.0, 176.0),
	Vector2(770.0, 166.0), Vector2(960.0, 198.0), Vector2(1150.0, 166.0),
	Vector2(1246.0, 152.0), Vector2(1354.0, 152.0), Vector2(1392.0, 180.0),
	Vector2(1476.0, 207.0), Vector2(1564.0, 207.0), Vector2(1610.0, 188.0),
	Vector2(1650.0, 184.0), Vector2(1700.0, 184.0),
]
const WALK_LANE_HALF := 47.0
const WALK_Y_MIN := 112.0
const WALK_Y_MAX := 248.0

const WAVE_INTERVAL := 18.0
const FIRST_WAVE_DELAY := 1.0

# --- structures (outer tower index 0/3, inner 1/4, core 2/5) ---
const STRUCTURES := [
	{"team": 0, "cls": "core", "pos": Vector2(176.0, 180.0), "hp": 1700.0, "dmg": 52.0, "range": 106.0, "rate": 1.0, "sprite_row": 1},
	{"team": 0, "cls": "tower", "pos": Vector2(400.0, 180.0), "tier": 1, "hp": 1050.0, "dmg": 64.0, "range": 116.0, "rate": 0.85, "sprite_row": 0},
	{"team": 0, "cls": "tower", "pos": Vector2(620.0, 180.0), "tier": 0, "hp": 950.0, "dmg": 64.0, "range": 116.0, "rate": 0.85, "sprite_row": 0},
	{"team": 1, "cls": "tower", "pos": Vector2(1300.0, 180.0), "tier": 0, "hp": 950.0, "dmg": 64.0, "range": 116.0, "rate": 0.85, "sprite_row": 2},
	{"team": 1, "cls": "tower", "pos": Vector2(1520.0, 180.0), "tier": 1, "hp": 1050.0, "dmg": 64.0, "range": 116.0, "rate": 0.85, "sprite_row": 2},
	{"team": 1, "cls": "core", "pos": Vector2(1744.0, 180.0), "hp": 1700.0, "dmg": 52.0, "range": 106.0, "rate": 1.0, "sprite_row": 3},
]

# --- heroes ---
const HERO_LIST := ["bramble", "ember", "tide"]
const HEROES := {
	"bramble": {
		"name": "BRAMBLE", "title": "LEAF ARCHER", "row": 0, "color": Color(0.43, 0.88, 0.42),
		"hp": 550.0, "hp_lvl": 76.0, "atk": 27.0, "atk_lvl": 4.4, "reach": 110.0, "rate": 0.66,
		"speed": 88.0, "proj": "arrow", "radius": 7.0,
		"bot": {"engage": 112.0, "retreat": 0.30, "skill_range": 150.0},
		"skills": [
			{"name": "THORN SHOT", "type": "line", "cd": 5.0, "range": 160.0, "width": 12.0, "speed": 340.0, "dmg": 62.0, "dmg_lvl": 17.0, "pierce": true, "color": Color(0.72, 0.94, 0.44), "core": Color(0.95, 1.0, 0.8)},
			{"name": "VINE DASH", "type": "dash", "cd": 7.0, "range": 88.0, "width": 16.0, "dmg": 30.0, "dmg_lvl": 9.0, "color": Color(0.36, 0.81, 0.35)},
			{"name": "BLOOM BURST", "type": "aoe", "cd": 11.0, "range": 120.0, "radius": 40.0, "delay": 0.5, "dmg": 60.0, "dmg_lvl": 15.0, "slow": 0.35, "slow_time": 1.5, "color": Color(1.0, 0.847, 0.29)},
		],
	},
	"ember": {
		"name": "EMBER", "title": "FLAME BRAWLER", "row": 1, "color": Color(1.0, 0.48, 0.29),
		"hp": 680.0, "hp_lvl": 94.0, "atk": 31.0, "atk_lvl": 5.0, "reach": 34.0, "rate": 0.62,
		"speed": 92.0, "proj": "", "radius": 7.0,
		"bot": {"engage": 46.0, "retreat": 0.30, "skill_range": 56.0},
		"skills": [
			{"name": "FLAME SLASH", "type": "slash", "cd": 4.5, "range": 58.0, "arc": 110.0, "dmg": 58.0, "dmg_lvl": 16.0, "color": Color(1.0, 0.52, 0.25)},
			{"name": "BLAZE DASH", "type": "dash", "cd": 7.5, "range": 96.0, "width": 18.0, "dmg": 42.0, "dmg_lvl": 11.0, "color": Color(1.0, 0.45, 0.2)},
			{"name": "CINDER RING", "type": "self_aoe", "cd": 10.0, "radius": 62.0, "delay": 0.18, "dmg": 64.0, "dmg_lvl": 16.0, "slow": 0.30, "slow_time": 1.5, "color": Color(1.0, 0.6, 0.25)},
		],
	},
	"tide": {
		"name": "TIDE", "title": "TIDE MAGE", "row": 2, "color": Color(0.33, 0.72, 0.96),
		"hp": 590.0, "hp_lvl": 82.0, "atk": 24.0, "atk_lvl": 4.0, "reach": 104.0, "rate": 0.72,
		"speed": 86.0, "proj": "orb", "radius": 7.0,
		"bot": {"engage": 104.0, "retreat": 0.34, "skill_range": 140.0},
		"skills": [
			{"name": "TIDE BOLT", "type": "line", "cd": 4.5, "range": 155.0, "width": 14.0, "speed": 300.0, "dmg": 62.0, "dmg_lvl": 17.0, "pierce": false, "color": Color(0.33, 0.66, 0.94), "core": Color(0.8, 0.97, 1.0)},
			{"name": "WAVE STEP", "type": "dash", "cd": 8.0, "range": 78.0, "width": 16.0, "dmg": 18.0, "dmg_lvl": 5.0, "shield": 50.0, "shield_lvl": 12.0, "shield_time": 2.5, "color": Color(0.45, 0.85, 1.0)},
			{"name": "EBB AND FLOW", "type": "heal", "cd": 14.0, "radius": 86.0, "heal": 55.0, "heal_lvl": 16.0, "color": Color(0.45, 0.95, 0.8)},
		],
	},
}

# --- minions ---
const MINIONS := {
	"melee": {"hp": 250.0, "dmg": 14.0, "reach": 20.0, "aggro": 58.0, "rate": 1.0, "speed": 46.0, "radius": 5.5, "gold": 20, "xp": 26, "proj": "", "sheet_row": 0, "struct_mult": 1.0},
	"caster": {"hp": 160.0, "dmg": 19.0, "reach": 64.0, "aggro": 74.0, "rate": 1.25, "speed": 46.0, "radius": 5.0, "gold": 18, "xp": 22, "proj": "minion_orb", "sheet_row": 1, "struct_mult": 1.0},
	"siege": {"hp": 500.0, "dmg": 30.0, "reach": 82.0, "aggro": 92.0, "rate": 1.5, "speed": 38.0, "radius": 8.0, "gold": 50, "xp": 55, "proj": "siege_orb", "sheet_row": 0, "struct_mult": 1.5},
}


static func xp_needed(level: int) -> float:
	return 110.0 + 80.0 * float(level - 1)


static func hero_max_hp(kind: String, level: int) -> float:
	var h: Dictionary = HEROES[kind]
	return h.hp + h.hp_lvl * float(level - 1)


static func hero_atk(kind: String, level: int) -> float:
	var h: Dictionary = HEROES[kind]
	return h.atk + h.atk_lvl * float(level - 1)


static func respawn_time(level: int) -> float:
	return 5.0 + 1.9 * float(level)


## Shared HUD layout in logical viewport coordinates (also used for touch hit-tests).
static func hud_layout(vp: Vector2) -> Dictionary:
	var w: float = vp.x
	var h: float = vp.y
	var atk := Vector2(w - 46.0, h - 46.0)
	var skills := [atk + Vector2(-68.0, -2.0), atk + Vector2(-52.0, -48.0), atk + Vector2(-8.0, -66.0)]
	return {
		"atk": atk,
		"skills": skills,
		"atk_r": 24.0,
		"skill_r": 18.0,
		"start": Rect2(w * 0.5 - 64.0, h * 0.635, 128.0, 28.0),
		"resume": Rect2(w * 0.5 - 58.0, h * 0.5 + 4.0, 116.0, 24.0),
		"restart": Rect2(w * 0.5 - 58.0, h * 0.5 + 34.0, 116.0, 24.0),
		"again": Rect2(w * 0.5 - 64.0, h * 0.67, 128.0, 28.0),
		"pause": Rect2(w - 28.0, 40.0, 22.0, 22.0),
	}
