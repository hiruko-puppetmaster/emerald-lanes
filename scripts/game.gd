extends Node2D
## Emerald Lanes - main controller: match state, simulation, bots, input and drawing.

const Data = preload("res://scripts/data.gd")
const Art = preload("res://scripts/art.gd")
const Hud = preload("res://scripts/hud.gd")
const Render = preload("res://scripts/render.gd")
const Sfx = preload("res://scripts/sfx.gd")
const CRT_SHADER = preload("res://shaders/crt.gdshader")

enum State { MENU, PLAYING, PAUSED, ENDED }

# Canvas layers: world (0) -> CRT overlay (10) -> HUD/menus (20). Keeping the
# HUD above the CRT pass leaves small text crisp and untouched by scanlines.
const CRT_LAYER := 10
const HUD_LAYER := 20

const STRUCT_BODY_R := 15.0
const AIM_RANGE := 56.0
const AIM_DEAD := 8.0
const AIM_MANUAL_PX := 11.0
const AIM_MOUSE_ID := -2
const ASSIST_EXTEND := 84.0
const ATK_BUFFER_TIME := 0.32
# Seconds the basic-attack range circle stays visible after a sword tap.
const ATK_RANGE_TIME := 0.65
# Deterministic 60 Hz simulation tick (decoupled from render frame rate).
const SIM_DT := 1.0 / 60.0
const SIM_MAX_STEPS := 6
# Spatial hash cell size for the unit overlap / soft-separation pass.
const SEP_CELL := 32.0

var state: int = State.MENU
var time := 0.0
var wave_index := 0
var wave_timer := 0.0
var speed_boost_announced := false
var heal_cd := 0.0
var next_id := 1

var heroes: Array = []
var minions: Array = []
var camps: Array = []
var structures: Array = []
var projectiles: Array = []
var zones: Array = []
var fx: Array = []
var ftexts: Array = []
var messages: Array = []
var team_kills := [0, 0]
var winner := -1
var match_over_t := 0.0

var player = null
var selected_hero := "bramble"
# Per-lane waypoint routes: routes_blue[lane] (blue base -> red core) and
# routes_red[lane] (red base -> blue core), lane order top/mid/bottom.
var routes_blue: Array = []
var routes_red: Array = []
var lane_centers: Array = []
# Compatibility aliases for the middle lane (debug/tests from the 1-lane build).
var route_blue: Array = []
var route_red: Array = []
var sim_rng := RandomNumberGenerator.new()
var _sim_accum := 0.0
var _super_announce_w := 0

# nodes
var cam: Camera2D = null
var crt_layer: CanvasLayer = null
var crt_rect: ColorRect = null
var crt_mat: ShaderMaterial = null
var hud_layer: CanvasLayer = null
var hud: Control = null
var sfx: Node = null

# camera
var cam_pos := Vector2(176.0, 180.0)
var shake := 0.0

# touch input
var joy_active := false
var joy_touch := -1
var joy_origin := Vector2.ZERO
var joy_pos := Vector2.ZERO
var joy_vec := Vector2.ZERO
var aim_touch := -1
var aim_skill := -1
var aim_vec := Vector2.ZERO
var aim_btn_pos := Vector2.ZERO
var aim_press_pos := Vector2.ZERO
var aim_cursor := Vector2.ZERO
var aim_manual := false
var aim_manual_mouse := false
var aim_key := 0
var assist_target = null
var skill_flash := [0.0, 0.0, 0.0]
var skill_up_flash := [0.0, 0.0, 0.0]
var auto_flash := 0.0
var atk_flash := 0.0
var atk_flash_ok := true
var atk_buffer := 0.0
var atk_msg_cd := 0.0
var atk_range_t := 0.0
var pref_flash := 0.0
var cancel_flash := 0.0
var quick_buy_flash := 0.0
var mouse_pos := Vector2.ZERO
var mouse_active := false

# skill leveling: player setting (persists across restarts, default OFF so the
# "+" badges and POINTS pill are visible); bots and debug autoplay always auto.
var auto_level := false

# misc
var debug_overlay := false
var debug_autoplay := false
var debug_freeze_bots := false
var menu_t := 0.0
var cloud_off := 0.0
var match_count := 0
var bot_rng := RandomNumberGenerator.new()
var lane_segs: Array = []


func _ready() -> void:
	Art.tex("bg")
	_build_lane_segments()
	cam = Camera2D.new()
	cam.name = "Camera"
	add_child(cam)
	cam.make_current()
	cam.position = cam_pos
	cam.position_smoothing_enabled = false
	cam.ignore_rotation = true
	crt_layer = CanvasLayer.new()
	crt_layer.name = "CrtLayer"
	crt_layer.layer = CRT_LAYER
	add_child(crt_layer)
	crt_mat = ShaderMaterial.new()
	crt_mat.shader = CRT_SHADER
	crt_rect = ColorRect.new()
	crt_rect.name = "CrtOverlay"
	crt_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crt_rect.material = crt_mat
	crt_layer.add_child(crt_rect)
	hud_layer = CanvasLayer.new()
	hud_layer.name = "HudLayer"
	hud_layer.layer = HUD_LAYER
	add_child(hud_layer)
	hud = Hud.new()
	hud.name = "Hud"
	hud.game = self
	hud_layer.add_child(hud)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.position = Vector2.ZERO
	sfx = Sfx.new()
	sfx.name = "Sfx"
	add_child(sfx)
	get_viewport().size_changed.connect(_on_viewport_resized)
	_on_viewport_resized()
	_reset_match()
	state = State.MENU
	queue_redraw()


func _on_viewport_resized() -> void:
	var vp: Vector2 = _vp()
	if crt_rect != null:
		crt_rect.position = Vector2.ZERO
		crt_rect.size = vp
	if crt_mat != null:
		crt_mat.set_shader_parameter("virtual_height", vp.y)
	if hud != null:
		hud.position = Vector2.ZERO
		hud.size = vp


func _vp() -> Vector2:
	return get_viewport_rect().size


func _next_id() -> int:
	next_id += 1
	return next_id


func _build_lane_segments() -> void:
	lane_centers = Data.lane_centerlines()
	lane_segs.clear()
	for lane in range(lane_centers.size()):
		var pts: Array = lane_centers[lane]
		for i in range(pts.size() - 1):
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[i + 1]
			var d: Vector2 = b - a
			lane_segs.append([a.x, a.y, d.x, d.y, 1.0 / maxf(0.0001, d.x * d.x + d.y * d.y), lane])


## Closest point on the lane network (or a single lane when lane >= 0). Returns
## {dist, point, dir, lane}; dir points along the lane from blue base to red base.
func _nearest_lane_info(p: Vector2, lane: int = -1) -> Dictionary:
	var best := 1e12
	var best_pt := p
	var best_dir := Vector2.RIGHT
	var best_lane: int = 0
	for s in lane_segs:
		if lane >= 0 and int(s[5]) != lane:
			continue
		var dx: float = p.x - float(s[0])
		var dy: float = p.y - float(s[1])
		var t: float = (dx * float(s[2]) + dy * float(s[3])) * float(s[4])
		t = clampf(t, 0.0, 1.0)
		var px: float = float(s[0]) + float(s[2]) * t
		var py: float = float(s[1]) + float(s[3]) * t
		var ddx: float = p.x - px
		var ddy: float = p.y - py
		var d2: float = ddx * ddx + ddy * ddy
		if d2 < best:
			best = d2
			best_pt = Vector2(px, py)
			best_dir = Vector2(float(s[2]), float(s[3])).normalized()
			best_lane = int(s[5])
	return {"dist": sqrt(best), "point": best_pt, "dir": best_dir, "lane": best_lane}


func _dist_to_lane(p: Vector2, lane: int = -1) -> float:
	return float(_nearest_lane_info(p, lane).dist)


func _nearest_lane_point(p: Vector2, lane: int = -1) -> Vector2:
	return _nearest_lane_info(p, lane).point


func _nearest_lane_dir(p: Vector2, lane: int = -1) -> Vector2:
	return _nearest_lane_info(p, lane).dir


## Walkable ground: the interior square inside the map border frame is open
## grass, lanes and plazas. The diagonal river (including its boss pools)
## blocks movement except across the three stone bridges.
func _is_walkable(p: Vector2, r: float) -> bool:
	if p.x < Data.WALK_X_MIN + r or p.x > Data.WALK_X_MAX - r:
		return false
	if p.y < Data.WALK_Y_MIN + r or p.y > Data.WALK_Y_MAX - r:
		return false
	return not Data.in_jungle_wall(p, r)


# ===========================================================================
# match setup / state transitions
# ===========================================================================
func _reset_match() -> void:
	match_count += 1
	time = 0.0
	wave_index = 0
	wave_timer = Data.FIRST_WAVE_DELAY
	speed_boost_announced = false
	heal_cd = 0.0
	_super_announce_w = 0
	next_id = 1
	heroes.clear()
	minions.clear()
	camps.clear()
	structures.clear()
	projectiles.clear()
	zones.clear()
	fx.clear()
	ftexts.clear()
	messages.clear()
	team_kills = [0, 0]
	winner = -1
	match_over_t = 0.0
	shake = 0.0
	joy_active = false
	joy_touch = -1
	joy_vec = Vector2.ZERO
	joy_origin = Vector2.ZERO
	joy_pos = Vector2.ZERO
	_clear_aim_state()
	atk_flash = 0.0
	atk_flash_ok = true
	atk_buffer = 0.0
	atk_msg_cd = 0.0
	atk_range_t = 0.0
	pref_flash = 0.0
	cancel_flash = 0.0
	quick_buy_flash = 0.0
	auto_flash = 0.0
	for i in range(3):
		skill_flash[i] = 0.0
		skill_up_flash[i] = 0.0
	bot_rng.seed = 424242 + match_count * 7919
	sim_rng.seed = 20260412 + match_count * 104729
	_sim_accum = 0.0
	routes_blue = Data.blue_routes()
	routes_red = Data.red_routes()
	route_blue = routes_blue[Data.LANE_MID]
	route_red = routes_red[Data.LANE_MID]

	for sd in Data.STRUCTURES:
		structures.append({
			"id": _next_id(), "cls": sd.cls, "kind": sd.cls, "team": sd.team, "tier": int(sd.get("tier", 0)),
			"lane": int(sd.get("lane", -1)),
			"pos": sd.pos, "radius": STRUCT_BODY_R, "hp": float(sd.hp), "max_hp": float(sd.hp), "dmg": float(sd.dmg),
			"range": float(sd.range), "rate": float(sd.rate), "sprite_row": int(sd.sprite_row), "alive": true,
			"vulnerable": true, "atk_cd": 0.6, "target": null, "aggro_target": null, "aggro_t": 0.0,
			"is_struct": true, "immune_text_t": -10.0, "face_sign": 1,
		})

	# 1-1-1 lane assignment, rotationally symmetric with the 2208x2208 map:
	# blue is Bramble mid / Tide top / Ember bottom and red is the 180-degree
	# mirror (Bramble mid / Ember top / Tide bottom), so every matchup is
	# repeated on the opposite side of the map.
	var hero_lanes := [Data.LANE_TOP, Data.LANE_BOT, Data.LANE_TOP]
	var pick: String = selected_hero if Data.HEROES.has(selected_hero) else "bramble"
	var allies := []
	for k in ["tide", "ember", "bramble", "valen"]:
		if k != pick and allies.size() < 2:
			allies.append(k)
	var blue_roster := [pick, allies[0], allies[1]]
	var red_roster := [pick, allies[1], allies[0]]
	for i in range(3):
		var hb = _make_hero(blue_roster[i], Data.BLUE, Data.HERO_SPAWNS[Data.BLUE][i], i == 0)
		hb.lane = hero_lanes[i]
		heroes.append(hb)
		if i == 0:
			player = hb
	for i in range(3):
		var hr = _make_hero(red_roster[i], Data.RED, Data.HERO_SPAWNS[Data.RED][i], false)
		hr.lane = hero_lanes[i]
		heroes.append(hr)
	_init_camps()
	_update_vulnerability()
	cam_pos = _camera_target()


func _make_hero(kind: String, team: int, pos: Vector2, is_player: bool) -> Dictionary:
	var hd: Dictionary = Data.HEROES[kind]
	var max_hp: float = Data.hero_max_hp(kind, 1)
	var retreat_at: float = float(hd.bot.retreat) + bot_rng.randf_range(-0.03, 0.04)
	var h := {
		"id": _next_id(), "cls": "hero", "kind": kind, "name": hd.name, "team": team, "is_player": is_player,
		"pos": pos, "radius": float(hd.radius), "facing": Vector2(1.0, 0.0) if team == Data.BLUE else Vector2(-1.0, 0.0),
		"face_sign": 1 if team == Data.BLUE else -1, "hp": max_hp, "max_hp": max_hp, "level": 1, "xp": 0.0,
		"gold": 0, "kills": 0, "deaths": 0, "assists": 0, "alive": true, "respawn_t": 0.0,
		"ranks": [0, 0, 0], "skill_points": 1, "level_order": hd.level_order,
		"cd": [0.0, 0.0, 0.0], "atk_cd": 0.0, "shield": 0.0, "shield_t": 0.0, "slow_t": 0.0, "slow_amt": 0.0,
		"last_combat_t": -99.0, "last_attacker": null, "target": null, "move": Vector2.ZERO, "moving": false,
		"anim_t": 0.0, "attack_anim_t": 0.0, "cast_anim_t": 0.0, "hit_flash_t": 0.0,
		"ai_state": "lane", "ai_skill_wait": 0.0, "retreat_at": retreat_at, "engage": float(hd.bot.engage),
		"ai_jitter": bot_rng.randf_range(-5.0, 5.0), "target_mode": 0, "attack_pref": 0, "fountain": Data.FOUNTAINS[team],
		"lane": Data.LANE_MID, "atk_target": null, "atk_target_t": -99.0, "in_bush": -1, "bush_reveal_t": 0.0, "stun_t": 0.0, "mark_t": 0.0, "mark_by": -1,
		"items": [], "blue_buff_t": 0.0, "red_buff_t": 0.0, "warden_buff_t": 0.0,
		"kill_streak": 0, "multi_kill": 0, "multi_kill_t": 0.0, "burn_t": 0.0, "burn_src": null, "recall_t": 0.0,
	}
	# Bots (and the debug-autoplay player) start with their level-1 point spent;
	# a manual player keeps the point so the "+" badges are the first lesson.
	if _should_auto_level(h):
		_auto_level_hero(h)
	return h


func start_match() -> void:
	_reset_match()
	state = State.PLAYING
	_add_message("BATTLE START - DESTROY THE RED CORE", Data.GOLD, 3.2)
	if player != null:
		_add_ftext(player.pos + Vector2(0.0, -34.0), "GO!", Data.GOLD, 1.0, 2)


func _set_paused(v: bool) -> void:
	if v and state == State.PLAYING:
		state = State.PAUSED
		joy_active = false
		joy_touch = -1
		joy_vec = Vector2.ZERO
		_clear_aim_state()
		atk_buffer = 0.0
		atk_range_t = 0.0
	elif not v and state == State.PAUSED:
		state = State.PLAYING


func _end_match() -> void:
	if state == State.ENDED:
		return
	state = State.ENDED
	joy_active = false
	joy_touch = -1
	joy_vec = Vector2.ZERO
	_clear_aim_state()
	atk_buffer = 0.0
	atk_range_t = 0.0


func _process(delta: float) -> void:
	var dt: float = minf(delta, 0.05)
	menu_t += dt
	cloud_off = fmod(cloud_off + dt * 5.0, 480.0)
	if state == State.PLAYING:
		# Fixed 60 Hz simulation tick: gameplay is stepped in SIM_DT slices so
		# physics, minion AI and rewards are deterministic and frame-rate
		# independent. Leftover time is kept for the next frame.
		_sim_accum += dt
		var steps: int = 0
		while _sim_accum >= SIM_DT - 0.000001 and steps < SIM_MAX_STEPS:
			_sim_accum -= SIM_DT
			if _sim_accum < 0.0:
				_sim_accum = 0.0
			steps += 1
			_update_match(SIM_DT)
			if state != State.PLAYING:
				_sim_accum = 0.0
				break
		if steps >= SIM_MAX_STEPS:
			_sim_accum = 0.0
	elif state == State.ENDED:
		_update_ambient(dt)
	_update_camera(dt)
	for i in range(3):
		if skill_flash[i] > 0.0:
			skill_flash[i] = maxf(0.0, skill_flash[i] - dt)
		if skill_up_flash[i] > 0.0:
			skill_up_flash[i] = maxf(0.0, skill_up_flash[i] - dt)
	if auto_flash > 0.0:
		auto_flash = maxf(0.0, auto_flash - dt)
	if atk_flash > 0.0:
		atk_flash = maxf(0.0, atk_flash - dt)
	if atk_range_t > 0.0:
		atk_range_t = maxf(0.0, atk_range_t - dt)
	if pref_flash > 0.0:
		pref_flash = maxf(0.0, pref_flash - dt)
	if cancel_flash > 0.0:
		cancel_flash = maxf(0.0, cancel_flash - dt)
	if quick_buy_flash > 0.0:
		quick_buy_flash = maxf(0.0, quick_buy_flash - dt)
	if atk_msg_cd > 0.0:
		atk_msg_cd = maxf(0.0, atk_msg_cd - dt)
	queue_redraw()
	if hud != null:
		hud.queue_redraw()


func _update_ambient(dt: float) -> void:
	if dt <= 0.0:
		return
	_fx_update(dt)
	if state == State.ENDED:
		match_over_t += dt


func _update_match(dt: float) -> void:
	heal_cd = maxf(0.0, heal_cd - dt)
	time += dt
	if not speed_boost_announced and time >= 60.0:
		# Call of Charging: minions begin gaining movement speed every minute.
		speed_boost_announced = true
		_add_message("CALL OF CHARGING - MINIONS GROW STRONGER", Data.GOLD, 2.8)
	wave_timer -= dt
	if wave_timer <= 0.0:
		wave_index += 1
		_spawn_wave()
		wave_timer += Data.WAVE_INTERVAL
	_update_vulnerability()
	_update_structures(dt)
	_update_heroes(dt)
	_update_bush_visibility()
	_update_minions(dt)
	_update_camps(dt)
	_update_zones(dt)
	_update_projectiles(dt)
	_resolve_overlaps()
	_cleanup()
	_fx_update(dt)
	if winner >= 0:
		match_over_t += dt
		if match_over_t >= 1.8:
			_end_match()


# ===========================================================================
# input
# ===========================================================================
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_touch_down(int(event.index), event.position)
		else:
			_touch_up(int(event.index), event.position)
	elif event is InputEventScreenDrag:
		_touch_move(int(event.index), event.position)
	elif event is InputEventMouseMotion:
		mouse_pos = event.position
		mouse_active = true
		if state == State.PLAYING and aim_skill >= 0 and aim_touch == AIM_MOUSE_ID:
			if not aim_manual_mouse and not aim_manual and mouse_pos.distance_to(aim_press_pos) > AIM_MANUAL_PX:
				aim_manual_mouse = true
				assist_target = null
			if aim_manual_mouse:
				aim_cursor = mouse_pos
	elif event is InputEventMouseButton:
		mouse_pos = event.position
		mouse_active = true
		if event.pressed and int(event.button_index) == MOUSE_BUTTON_RIGHT:
			if state == State.PLAYING and aim_skill >= 0:
				_cancel_aim()
	elif event is InputEventKey:
		if event.pressed and not event.echo:
			_key_down(int(event.keycode))
		elif not event.pressed:
			_key_up(int(event.keycode))


func _hit_cancel(l: Dictionary, pos: Vector2) -> bool:
	var cc: Vector2 = l.cancel
	return pos.distance_to(cc) <= float(l.cancel_r) + 6.0


func _hit_joy(l: Dictionary, pos: Vector2) -> bool:
	var jc: Vector2 = l.joy
	return pos.distance_to(jc) <= float(l.joy_r) + 16.0


func _aim_over_cancel(pos: Vector2) -> bool:
	var l: Dictionary = Data.hud_layout(_vp())
	return _hit_cancel(l, pos)


func _cancel_hovered() -> bool:
	if aim_skill < 0:
		return false
	if aim_touch == AIM_MOUSE_ID:
		return aim_manual_mouse and _aim_over_cancel(aim_cursor)
	return _aim_over_cancel(aim_cursor)


func _touch_down(idx: int, pos: Vector2) -> void:
	match state:
		State.MENU:
			var vp_m: Vector2 = _vp()
			var lm: Dictionary = Data.hud_layout(vp_m)
			if (lm.start as Rect2).grow(8.0).has_point(pos):
				start_match()
				return
			var n_cards: int = Data.HERO_LIST.size()
			var cw: float = 104.0 if n_cards >= 4 else 100.0
			var chh: float = 94.0
			var gap: float = 6.0 if n_cards >= 4 else 8.0
			var total_w: float = cw * float(n_cards) + gap * float(n_cards - 1)
			var x0: float = round(vp_m.x * 0.5 - total_w * 0.5)
			var y0: float = 60.0
			for ci in range(n_cards):
				var cr := Rect2(x0 + float(ci) * (cw + gap), y0, cw, chh)
				if cr.has_point(pos):
					selected_hero = str(Data.HERO_LIST[ci])
					return
		State.ENDED:
			var le: Dictionary = Data.hud_layout(_vp())
			if (le.again as Rect2).grow(8.0).has_point(pos):
				start_match()
		State.PAUSED:
			var lp: Dictionary = Data.hud_layout(_vp())
			if (lp.mute as Rect2).grow(4.0).has_point(pos):
				if sfx != null:
					sfx.enabled = not sfx.enabled
			elif (lp.resume as Rect2).grow(6.0).has_point(pos):
				_set_paused(false)
			elif (lp.restart as Rect2).grow(6.0).has_point(pos):
				start_match()
		State.PLAYING:
			var l: Dictionary = Data.hud_layout(_vp())
			if (l.pause as Rect2).grow(4.0).has_point(pos):
				_set_paused(true)
				return
			if player != null and player.alive and not debug_autoplay and (l.quick_buy as Rect2).grow(3.0).has_point(pos):
				if _buy_next_item(player):
					return
			if aim_skill >= 0:
				if idx != aim_touch:
					# A second finger cancels the aim; tapping the sword cancels and attacks.
					if pos.distance_to(l.atk) <= float(l.atk_r) + 2.0:
						_cancel_aim()
						_player_basic_attack()
					else:
						_cancel_aim()
				return
			if _hit_cancel(l, pos):
				return
			if pos.distance_to(l.heal) <= float(l.recall_r) + 3.0:
				_use_heal()
				return
			if pos.distance_to(l.helmet) <= float(l.helmet_r) + 4.0:
				_toggle_attack_pref(1)
				return
			if pos.distance_to(l.tower) <= float(l.tower_r) + 4.0:
				_toggle_attack_pref(2)
				return
			var skills: Array = l.skills
			# "+" badges sit above-right of each skill button. Only claim the tap
			# when that skill can actually be upgraded right now, so an unavailable
			# badge never steals edge taps from the skill button underneath.
			if player != null and player.alive and not debug_autoplay:
				for k in range(3):
					var up_pos: Vector2 = skills[k] + (l.up_off as Vector2)
					if pos.distance_to(up_pos) <= float(l.up_r) and _can_upgrade_skill(player, k):
						_upgrade_skill(k)
						return
			for k in range(3):
				if pos.distance_to(skills[k]) <= float(l.skill_r) + 5.0:
					_begin_aim(idx, k, skills[k], pos)
					return
			if pos.distance_to(l.atk) <= float(l.atk_r) + 2.0:
				_player_basic_attack()
				return
			if player != null and player.alive and not debug_autoplay and pos.distance_to(l.recall) <= float(l.recall_r) + 4.0:
				_start_recall(player)
				return
			if not joy_active and _hit_joy(l, pos):
				var jc: Vector2 = l.joy
				joy_active = true
				joy_touch = idx
				joy_origin = jc
				joy_pos = pos
				joy_vec = ((pos - jc) / float(l.joy_travel)).limit_length(1.0)


func _touch_move(idx: int, pos: Vector2) -> void:
	if idx == joy_touch and joy_active:
		joy_pos = pos
		var l: Dictionary = Data.hud_layout(_vp())
		var jc: Vector2 = l.joy
		joy_vec = ((pos - jc) / float(l.joy_travel)).limit_length(1.0)
	elif idx == aim_touch and aim_skill >= 0:
		aim_cursor = pos
		if not aim_manual and not aim_manual_mouse and pos.distance_to(aim_press_pos) > AIM_MANUAL_PX:
			aim_manual = true
			assist_target = null
		if aim_manual:
			aim_vec = pos - aim_btn_pos


func _touch_up(idx: int, pos: Vector2) -> void:
	if idx == joy_touch and joy_active:
		joy_active = false
		joy_touch = -1
		joy_vec = Vector2.ZERO
		return
	if idx == aim_touch and aim_skill >= 0:
		aim_cursor = pos
		if _aim_over_cancel(pos):
			_cancel_aim()
			return
		if state == State.PLAYING and player != null and player.alive and not debug_autoplay:
			if aim_manual:
				aim_vec = pos - aim_btn_pos
			_cast_current_aim()
		else:
			_clear_aim_state()


func _begin_aim(idx: int, k: int, btn: Vector2, press_pos: Vector2 = Vector2.INF, key: int = 0) -> void:
	if state != State.PLAYING or player == null or not player.alive or debug_autoplay:
		return
	if aim_skill >= 0:
		return
	if int(player.ranks[k]) <= 0:
		skill_flash[k] = 0.3
		if k == 2 and int(player.level) < int(Data.ULT_LEVELS[0]):
			_add_ftext(player.pos + Vector2(0.0, -34.0), "ULTIMATE AT LV %d" % int(Data.ULT_LEVELS[0]), Data.UI_DIM, 0.85, 1)
		elif int(player.skill_points) > 0:
			_add_ftext(player.pos + Vector2(0.0, -34.0), "SKILL NOT LEARNED - TAP +", Data.UI_DIM, 0.85, 1)
		else:
			_add_ftext(player.pos + Vector2(0.0, -34.0), "NO SKILL POINT", Data.UI_DIM, 0.85, 1)
		return
	if player.cd[k] > 0.0:
		skill_flash[k] = 0.3
		return
	aim_touch = idx
	aim_skill = k
	aim_btn_pos = btn
	aim_press_pos = btn if press_pos == Vector2.INF else press_pos
	aim_cursor = aim_press_pos
	aim_manual = false
	aim_manual_mouse = false
	aim_key = key
	assist_target = null
	aim_vec = Vector2.ZERO
	atk_buffer = 0.0
	_update_player_aim(0.0)


func _clear_aim_state() -> void:
	aim_touch = -1
	aim_skill = -1
	aim_vec = Vector2.ZERO
	aim_btn_pos = Vector2.ZERO
	aim_press_pos = Vector2.ZERO
	aim_cursor = Vector2.ZERO
	aim_manual = false
	aim_manual_mouse = false
	aim_key = 0
	assist_target = null


func _cancel_aim() -> void:
	if aim_skill >= 0:
		cancel_flash = 0.3
	_clear_aim_state()
	atk_buffer = 0.0


func _cast_current_aim() -> void:
	if aim_skill < 0:
		return
	var k: int = aim_skill
	if state == State.PLAYING and player != null and player.alive and not debug_autoplay:
		_player_cast(k, aim_vec)
	_clear_aim_state()


func _joy_move() -> Vector2:
	if not joy_active:
		return Vector2.ZERO
	var ln: float = joy_vec.length()
	if ln < 0.14:
		return Vector2.ZERO
	var mag: float = clampf((ln - 0.1) / 0.7, 0.0, 1.0)
	return joy_vec / ln * mag


func _dir_from_aim(vec: Vector2) -> Vector2:
	if player == null:
		return Vector2.RIGHT
	if vec.length() > AIM_DEAD:
		return vec.normalized()
	var jm: Vector2 = _joy_move()
	if jm.length() > 0.2:
		return jm.normalized()
	if player.facing.length() > 0.1:
		return player.facing.normalized()
	return Vector2.RIGHT


func _aim_aoe_t(sk: Dictionary, vec: Vector2) -> float:
	if vec.length() > AIM_DEAD:
		return clampf(vec.length() / AIM_RANGE, 0.28, 1.0)
	if sk.type == "self_aoe" or sk.type == "heal":
		return 0.0
	return 0.72


# --- assisted skill aiming -------------------------------------------------
func _skill_effective_range(sk: Dictionary) -> float:
	var st: String = sk.type
	if st == "line":
		return float(sk.range)
	if st == "dash":
		return float(sk.range) + 8.0
	if st == "slash":
		var hr: float = float(player.radius) if player != null else 7.0
		return float(sk.range) + hr + 4.0
	if st == "aoe":
		return float(sk.range) + float(sk.radius) * 0.35
	return 0.0


func _assist_keep_range(sk: Dictionary) -> float:
	return _skill_effective_range(sk) + ASSIST_EXTEND + 90.0


func _pick_assist_target(k: int):
	if player == null:
		return null
	var sk: Dictionary = Data.HEROES[player.kind].skills[k]
	var st: String = sk.type
	if st == "self_aoe" or st == "heal":
		return null
	var eff: float = _skill_effective_range(sk)
	var ext: float = eff + ASSIST_EXTEND
	# First look for an enemy inside the skill's effective reach, then widen the
	# net to the extended acquisition ring so holding a skill still locks on.
	for pass_i in range(2):
		var lim: float = eff if pass_i == 0 else ext
		# Heroes take priority and use Lowest HP Percentage (tie-break by distance)
		var best_hero = null
		var best_pct: float = 2.0
		var best_hd: float = 1e9
		for h in heroes:
			if h.team == player.team or not h.alive or not is_hero_visible_to(h, int(player.team)):
				continue
			var dh: float = h.pos.distance_to(player.pos)
			if dh <= lim:
				var pct: float = clampf(float(h.hp) / maxf(1.0, float(h.max_hp)), 0.0, 1.0)
				if pct < best_pct - 0.0001 or (absf(pct - best_pct) <= 0.0001 and dh < best_hd):
					best_hero = h
					best_pct = pct
					best_hd = dh
		if best_hero != null:
			return best_hero
		# No enemy hero in range: fall back to nearest minion (not HP%-based)
		var best = null
		var best_score: float = 1e9
		for m in minions:
			if m.team == player.team or not m.alive:
				continue
			var dm: float = m.pos.distance_to(player.pos)
			if dm <= lim:
				var sm: float = dm + (6.0 if m.kind == "siege" else 0.0)
				if sm < best_score:
					best = m
					best_score = sm
		if best != null:
			return best
	return null


func _entity_velocity(e) -> Vector2:
	if e == null:
		return Vector2.ZERO
	if e.cls == "hero":
		if not e.alive or not e.moving:
			return Vector2.ZERO
		var mv: Vector2 = e.move
		if mv.length() < 0.1:
			return Vector2.ZERO
		return mv.normalized() * float(Data.HEROES[e.kind].speed) * (1.0 - float(e.slow_amt))
	if e.cls == "minion":
		if not e.alive or not e.moving:
			return Vector2.ZERO
		return e.facing.normalized() * Data.minion_speed(e.kind, time) * (1.0 - float(e.slow_amt))
	return Vector2.ZERO


func _assist_predicted_point(k: int, tgt) -> Vector2:
	if player == null or tgt == null:
		return Vector2.ZERO
	var sk: Dictionary = Data.HEROES[player.kind].skills[k]
	var vel: Vector2 = _entity_velocity(tgt)
	if vel == Vector2.ZERO:
		return tgt.pos
	var st: String = sk.type
	if st == "line":
		var d: float = tgt.pos.distance_to(player.pos)
		var tt: float = d / maxf(1.0, float(sk.speed))
		return tgt.pos + (vel * tt * 0.9).limit_length(44.0)
	if st == "aoe":
		return tgt.pos + (vel * float(sk.delay) * 0.85).limit_length(34.0)
	return tgt.pos


func _update_player_aim(_dt: float) -> void:
	if aim_skill < 0 or player == null:
		return
	if not player.alive:
		_clear_aim_state()
		return
	var k: int = aim_skill
	if aim_manual:
		assist_target = null
		aim_vec = aim_cursor - aim_btn_pos
		return
	if aim_manual_mouse:
		assist_target = null
		var mw: Vector2 = _screen_to_world(mouse_pos)
		aim_vec = mw - player.pos
		if aim_vec.length() > 0.5:
			player.facing = aim_vec.normalized()
			if aim_vec.x > 0.1:
				player.face_sign = 1
			elif aim_vec.x < -0.1:
				player.face_sign = -1
		return
	var sk: Dictionary = Data.HEROES[player.kind].skills[k]
	var st: String = sk.type
	if st == "self_aoe" or st == "heal":
		assist_target = null
		aim_vec = Vector2.ZERO
		return
	if assist_target != null:
		if not assist_target.alive or int(assist_target.team) == int(player.team) or assist_target.pos.distance_to(player.pos) > _assist_keep_range(sk):
			assist_target = null
	if assist_target == null:
		assist_target = _pick_assist_target(k)
	if assist_target != null:
		var pp: Vector2 = _assist_predicted_point(k, assist_target)
		aim_vec = pp - player.pos
		if aim_vec.length() > 0.5:
			player.facing = aim_vec.normalized()
			if aim_vec.x > 0.1:
				player.face_sign = 1
			elif aim_vec.x < -0.1:
				player.face_sign = -1
	else:
		assist_target = null
		aim_vec = Vector2.ZERO


func _compute_aim(k: int, vec: Vector2) -> Dictionary:
	if player == null:
		return {"dir": Vector2.RIGHT, "tp": Vector2.ZERO}
	var h = player
	var sk: Dictionary = Data.HEROES[h.kind].skills[k]
	var st: String = sk.type
	var dir: Vector2 = _dir_from_aim(vec)
	var srange: float = float(sk.get("range", 60.0))
	var tp: Vector2 = h.pos + dir * (srange * _aim_aoe_t(sk, vec))
	if aim_skill == k and assist_target != null and not aim_manual and not aim_manual_mouse:
		var tgt = assist_target
		if tgt.alive and int(tgt.team) != int(h.team):
			var sp: Vector2 = _assist_predicted_point(k, tgt)
			var to: Vector2 = sp - h.pos
			if to.length() > 0.5:
				dir = to.normalized()
			if st == "aoe":
				tp = h.pos + to.limit_length(srange)
			elif st == "self_aoe" or st == "heal":
				tp = h.pos
			else:
				tp = sp
	elif aim_skill == k and aim_manual_mouse:
		var mw: Vector2 = _screen_to_world(mouse_pos)
		var tom: Vector2 = mw - h.pos
		if tom.length() > 0.5:
			dir = tom.normalized()
		if st == "aoe":
			tp = h.pos + tom.limit_length(srange)
		elif st == "self_aoe" or st == "heal":
			tp = h.pos
		else:
			tp = mw
	return {"dir": dir, "tp": tp}


func _unit_label(u) -> String:
	if u == null:
		return ""
	if u.cls == "hero":
		return str(u.name)
	if u.cls == "minion":
		if u.kind == "siege":
			return "SIEGE ENGINE"
		if u.kind == "super":
			return "SUPER MINION"
		if u.kind == "caster":
			return "LANCER MINION"
		if u.kind == "melee":
			return "INFANTRY MINION"
		return str(u.kind).to_upper() + " MINION"
	if u.get("is_struct", false):
		return "TOWER" if u.cls == "tower" else "CORE"
	return "TARGET"


func _player_cast(k: int, vec: Vector2) -> void:
	if player == null or not player.alive:
		return
	var sol: Dictionary = _compute_aim(k, vec)
	var dir: Vector2 = sol.dir
	var tp: Vector2 = sol.tp
	if not _cast_skill(player, k, dir, tp):
		skill_flash[k] = 0.25


func _skill_key_index(key: int) -> int:
	if key == KEY_1 or key == KEY_KP_1:
		return 0
	if key == KEY_2 or key == KEY_KP_2:
		return 1
	if key == KEY_3 or key == KEY_KP_3:
		return 2
	return -1


func _upgrade_key_index(key: int) -> int:
	if key == KEY_4 or key == KEY_KP_4:
		return 0
	if key == KEY_5 or key == KEY_KP_5:
		return 1
	if key == KEY_6 or key == KEY_KP_6:
		return 2
	return -1


func _key_down(key: int) -> void:
	var sk_idx: int = _skill_key_index(key)
	if sk_idx >= 0:
		if state == State.PLAYING and not debug_autoplay and aim_skill < 0 and player != null and player.alive:
			var l: Dictionary = Data.hud_layout(_vp())
			var skills_l: Array = l.skills
			var bpos: Vector2 = skills_l[sk_idx]
			var press: Vector2 = mouse_pos if mouse_active else bpos
			_begin_aim(AIM_MOUSE_ID, sk_idx, bpos, press, key)
		return
	var up_idx: int = _upgrade_key_index(key)
	if up_idx >= 0:
		if state == State.PLAYING and not debug_autoplay and aim_skill < 0:
			_upgrade_skill(up_idx)
		return
	match key:
		KEY_F3:
			debug_overlay = not debug_overlay
		KEY_ESCAPE:
			if state == State.PLAYING:
				if aim_skill >= 0:
					_cancel_aim()
				else:
					_set_paused(true)
			elif state == State.PAUSED:
				_set_paused(false)
		KEY_P:
			if state == State.PLAYING:
				_set_paused(true)
			elif state == State.PAUSED:
				_set_paused(false)
		KEY_ENTER, KEY_KP_ENTER:
			if state == State.MENU or state == State.ENDED:
				start_match()
			elif state == State.PAUSED:
				_set_paused(false)
		KEY_R:
			if state == State.PAUSED or state == State.ENDED:
				start_match()
		KEY_SPACE:
			if state == State.PLAYING:
				if aim_skill >= 0:
					_cancel_aim()
				_player_basic_attack()
		KEY_Q:
			if state == State.PLAYING:
				_toggle_attack_pref(1)
		KEY_E:
			if state == State.PLAYING:
				_toggle_attack_pref(2)
		KEY_H:
			_use_heal()
		KEY_T:
			if state == State.PLAYING:
				_toggle_auto_level()


func _key_up(key: int) -> void:
	var k: int = _skill_key_index(key)
	if k < 0 or aim_skill != k or aim_key != key:
		return
	if state == State.PLAYING:
		if aim_touch == AIM_MOUSE_ID and aim_manual_mouse and _aim_over_cancel(aim_cursor):
			_cancel_aim()
		else:
			_cast_current_aim()
	else:
		_clear_aim_state()


func _screen_to_world(sp: Vector2) -> Vector2:
	return cam.position + (sp - _vp() * 0.5)


# ===========================================================================
# camera + wave spawning + structures
# ===========================================================================
func _camera_target() -> Vector2:
	var vp: Vector2 = _vp()
	if state == State.MENU:
		# Slow showcase pan across the blue half of the square map.
		var t: float = menu_t * 0.22
		var mt := Vector2(460.0 + sin(t * 0.33) * 140.0, 960.0 + cos(t * 0.27) * 110.0)
		mt.x = clampf(mt.x, vp.x * 0.5, Data.WORLD.x - vp.x * 0.5)
		mt.y = clampf(mt.y, vp.y * 0.5, Data.WORLD.y - vp.y * 0.5)
		return mt
	# Free 2D follow camera clamped to the world bounds.
	var target := Data.WORLD * 0.5
	if player != null:
		target = player.pos
	target.x = clampf(target.x, vp.x * 0.5, Data.WORLD.x - vp.x * 0.5)
	if vp.x >= Data.WORLD.x:
		target.x = Data.WORLD.x * 0.5
	target.y = clampf(target.y, vp.y * 0.5, Data.WORLD.y - vp.y * 0.5)
	if vp.y >= Data.WORLD.y:
		target.y = Data.WORLD.y * 0.5
	return target


func _update_camera(dt: float) -> void:
	var target: Vector2 = _camera_target()
	if state == State.MENU:
		cam_pos = target
		shake = 0.0
		cam.position = cam_pos
		return
	var k: float = 1.0 - exp(-dt * 12.0)
	cam_pos = cam_pos.lerp(target, k)
	if shake > 0.0:
		shake = maxf(0.0, shake - dt * 18.0)
	if (state == State.PLAYING or state == State.ENDED) and shake > 0.5:
		var so: Vector2 = Vector2(sin(time * 83.0), cos(time * 71.0)) * shake
		cam.position = cam_pos + so
	else:
		cam.position = cam_pos


func _update_vulnerability() -> void:
	# Per-lane tower chain: tier 0 (outer) -> 1 (middle) -> 2 (inner). A tower
	# is exposed when no lower-tier tower in its lane is still standing. The
	# core unlocks as soon as ANY inner (tier 2) tower of that team falls.
	var lowest := [[99, 99, 99], [99, 99, 99]]
	var core_exposed := [false, false]
	for s in structures:
		if s.cls == "tower":
			var tm: int = int(s.team)
			var ln: int = clampi(int(s.lane), 0, Data.LANE_NAMES.size() - 1)
			if s.alive:
				lowest[tm][ln] = mini(int(lowest[tm][ln]), int(s.tier))
			if int(s.tier) == Data.INNER_TIER and not s.alive:
				core_exposed[tm] = true
	for s in structures:
		if s.cls == "tower":
			s.vulnerable = int(s.tier) <= int(lowest[int(s.team)][clampi(int(s.lane), 0, Data.LANE_NAMES.size() - 1)])
		elif s.cls == "core":
			s.vulnerable = core_exposed[int(s.team)]


## True when the opposing team has already destroyed the inner (tier 2) tower
## guarding `lane` for `team`, which unlocks super minions in that lane's waves.
func _super_minions_for(team: int, lane: int) -> bool:
	for s in structures:
		if s.cls == "tower" and int(s.team) == int(team) and int(s.lane) == int(lane) and int(s.tier) == Data.INNER_TIER:
			return not s.alive
	return false


func _spawn_wave() -> void:
	var w: int = wave_index
	var hp_mult: float = Data.minion_wave_hp_mult(w, time)
	var dmg_mult: float = Data.minion_wave_dmg_mult(w, time)
	var gold_mult: float = Data.minion_gold_mult(time)
	var announced_super := false
	for team in range(2):
		for lane in range(Data.LANE_COUNT):
			var has_super: bool = _super_minions_for(1 - team, lane)
			var spawn: Vector2 = Data.MINION_SPAWNS[team][lane]
			var route: Array = routes_blue[lane] if team == Data.BLUE else routes_red[lane]
			var dir: Vector2 = Vector2(1.0 if team == Data.BLUE else -1.0, 0.0)
			if route.size() >= 2:
				dir = (Vector2(route[1]) - spawn).normalized()
			var perp := Vector2(-dir.y, dir.x)
			# Formation: 3 melee (Infantry) front, 2 lancers behind, 1 siege
			# (Cannon) in the rear, and the Super Minion behind them.
			var lat := [-12.0, 0.0, 12.0]
			for i in range(3):
				_spawn_minion(team, "melee", spawn + perp * float(lat[i]), hp_mult, dmg_mult, route, lane, gold_mult)
			for i in range(2):
				_spawn_minion(team, "caster", spawn - dir * 13.0 + perp * (-7.5 + 15.0 * float(i)), hp_mult, dmg_mult, route, lane, gold_mult)
			_spawn_minion(team, "siege", spawn - dir * 27.0, hp_mult, dmg_mult, route, lane, gold_mult)
			if has_super:
				_spawn_minion(team, "super", spawn - dir * 42.0, hp_mult, dmg_mult, route, lane, gold_mult)
				announced_super = true
	if announced_super and _super_announce_w != w:
		_super_announce_w = w
		_add_message("SUPER MINION MARCHING TO LANE", Data.GOLD, 2.2)
	if w == 1:
		_add_message("MINIONS HAVE SPAWNED", Data.UI_DIM, 2.2)


func _spawn_minion(team: int, kind: String, pos: Vector2, hp_mult: float, dmg_mult: float, route: Array, lane: int = -1, gold_mult: float = 1.0) -> void:
	var md: Dictionary = Data.MINIONS[kind]
	var hp: float = float(md.hp) * hp_mult
	minions.append({
		"id": _next_id(), "cls": "minion", "kind": kind, "team": team, "lane": lane, "pos": pos, "radius": float(md.radius),
		"hp": hp, "max_hp": hp, "dmg": float(md.dmg) * dmg_mult, "reach": float(md.reach), "aggro": float(md.aggro),
		"rate": float(md.rate), "speed": float(md.speed), "gold": int(round(float(md.gold) * gold_mult)), "xp": int(md.xp), "proj": md.proj,
		"struct_mult": float(md.struct_mult), "sheet_row": int(md.sheet_row), "alive": true, "atk_cd": 0.3,
		"target": null, "state": Data.MINION_STATE_MARCH, "mark_t": 0.0, "mark_by": -1, "stun_t": 0.0, "wp": 0, "route": route, "facing": Vector2(1.0 if team == Data.BLUE else -1.0, 0.0),
		"face_sign": 1 if team == Data.BLUE else -1, "moving": false, "anim_t": sim_rng.randf_range(0.0, 1.0),
		"slow_t": 0.0, "slow_amt": 0.0, "hit_flash_t": 0.0,
	})


func _in_struct_range(s: Dictionary, e) -> bool:
	return e.alive and e.pos.distance_to(s.pos) <= float(s.range) + float(e.radius)


func _update_structures(dt: float) -> void:
	for s in structures:
		if not s.alive:
			continue
		if s.atk_cd > 0.0:
			s.atk_cd = maxf(0.0, s.atk_cd - dt)
		if s.aggro_t > 0.0:
			s.aggro_t -= dt
			if s.aggro_t <= 0.0:
				s.aggro_target = null
		if s.target != null and (not s.target.alive or not _in_struct_range(s, s.target)):
			s.target = null
		if s.atk_cd <= 0.0:
			if s.target == null:
				s.target = _structure_pick_target(s)
			if s.target != null:
				_structure_fire(s, s.target)
				s.atk_cd = float(s.rate)


func _structure_pick_target(s: Dictionary):
	if s.aggro_target != null and s.aggro_target.alive and _in_struct_range(s, s.aggro_target):
		return s.aggro_target
	var best = null
	var best_d := 1e9
	for m in minions:
		if m.team == s.team or not m.alive:
			continue
		var d: float = m.pos.distance_to(s.pos) - float(m.radius)
		if d <= float(s.range) and d < best_d:
			best = m
			best_d = d
	if best != null:
		return best
	for h in heroes:
		if h.team == s.team or not h.alive or not is_hero_visible_to(h, int(s.team)):
			continue
		var d: float = h.pos.distance_to(s.pos) - float(h.radius)
		if d <= float(s.range) and d < best_d:
			best = h
			best_d = d
	return best


func _structure_fire(s: Dictionary, tgt) -> void:
	var sz: float = 30.0 if s.cls == "tower" else 24.0
	var muzzle := Vector2(s.pos.x, s.pos.y - sz)
	projectiles.append({
		"id": _next_id(), "team": s.team, "src": s, "target": tgt, "pos": muzzle, "dir": Vector2.RIGHT,
		"speed": 250.0, "dmg": float(s.dmg), "kind": "tower_shot" if s.cls == "tower" else "core_shot",
		"homing": true, "life": 2.5, "radius": 5.0, "color": Data.TEAM_COLOR[s.team], "core": Data.TEAM_LIGHT[s.team],
		"dead": false, "is_basic": false, "struct_mult": 1.0,
	})
	_add_fx({"type": "hit", "pos": muzzle, "color": Data.TEAM_LIGHT[s.team], "t": 0.0, "dur": 0.16, "size": 1.0})


# ===========================================================================
# heroes
# ===========================================================================
func _deflect_structures(e, disp: Vector2) -> Vector2:
	var r: float = float(e.radius)
	for s in structures:
		if not s.alive:
			continue
		var min_d: float = STRUCT_BODY_R + r + 1.5
		var rel: Vector2 = e.pos - s.pos
		var d: float = rel.length()
		if d > min_d + 40.0:
			continue
		var np: Vector2 = e.pos + disp
		var rel2: Vector2 = np - s.pos
		var d2: float = rel2.length()
		if d2 >= min_d:
			continue
		var n: Vector2 = rel / d if d > 0.01 else Vector2(0.0, 1.0)
		var dir2: Vector2 = rel2 / maxf(d2, 0.001)
		var projected: Vector2 = s.pos + dir2 * min_d
		var nd: Vector2 = projected - e.pos
		if nd.length() < disp.length() * 0.3:
			# head-on: slide along the tangent, preferring the forward / lane-centre side
			var t := Vector2(-n.y, n.x)
			if t.dot(disp) < 0.0:
				t = -t
			if absf(t.dot(disp)) < 0.06 * disp.length():
				# prefer the tangent side heading back toward the lane centre
				var lane: int = int(e.get("lane", -1))
				var lp: Vector2 = _nearest_lane_point(e.pos, lane)
				if t.dot(e.pos - lp) > 0.0:
					t = -t
			nd = t * disp.length()
		disp = nd
	return disp


func _move_entity(e, disp: Vector2) -> void:
	if disp == Vector2.ZERO:
		return
	disp = _deflect_structures(e, disp)
	var old: Vector2 = e.pos
	var r: float = float(e.radius)
	var np: Vector2 = old + disp
	np.x = clampf(np.x, Data.WALK_X_MIN + r, Data.WALK_X_MAX - r)
	np.y = clampf(np.y, Data.WALK_Y_MIN + r, Data.WALK_Y_MAX - r)
	if e.get("cls", "") == "minion":
		e.pos = np
		return
	if _is_walkable(np, r):
		e.pos = np
		return
	var nx := Vector2(np.x, old.y)
	if _is_walkable(nx, r):
		e.pos = nx
		return
	var ny := Vector2(old.x, np.y)
	if _is_walkable(ny, r):
		e.pos = ny


func _update_bush_visibility() -> void:
	for h in heroes:
		if not h.alive:
			h.visible_to_enemy = false
			continue
		var b_idx: int = int(h.get("in_bush", -1))
		if b_idx < 0 or float(h.get("bush_reveal_t", 0.0)) > 0.0:
			h.visible_to_enemy = true
			continue
		var vis := false
		var viewer_team: int = 1 - int(h.team)
		for eh in heroes:
			if not eh.alive or int(eh.team) != viewer_team:
				continue
			if int(eh.get("in_bush", -1)) == b_idx or eh.pos.distance_squared_to(h.pos) <= 2704.0:
				vis = true
				break
		if not vis:
			var b_arr: Array = Data.BUSHES[b_idx]
			var bc: Vector2 = b_arr[0]
			var brx: float = float(b_arr[1])
			var bry: float = float(b_arr[2])
			for em in minions:
				if not em.alive or int(em.team) != viewer_team:
					continue
				if em.pos.distance_squared_to(h.pos) <= 2704.0:
					vis = true
					break
				if absf(em.pos.x - bc.x) <= brx and absf(em.pos.y - bc.y) <= bry:
					var dx: float = (em.pos.x - bc.x) / brx
					var dy: float = (em.pos.y - bc.y) / bry
					if dx * dx + dy * dy <= 1.0:
						vis = true
						break
		if not vis:
			for s in structures:
				if not s.alive or int(s.team) != viewer_team:
					continue
				var sr: float = float(s.range)
				if s.pos.distance_squared_to(h.pos) <= sr * sr:
					vis = true
					break
		h.visible_to_enemy = vis


func is_hero_visible_to(h, viewer_team: int) -> bool:
	if h == null or not h.alive:
		return false
	if int(h.team) == viewer_team:
		return true
	if int(h.get("in_bush", -1)) < 0:
		return true
	if float(h.get("bush_reveal_t", 0.0)) > 0.0:
		return true
	return bool(h.get("visible_to_enemy", true))


func _apply_abyss_mark(src, tgt) -> void:
	if src == null or tgt == null or not tgt.alive:
		return
	if tgt.get("is_struct", false):
		return
	tgt.mark_t = 4.5
	tgt.mark_by = int(src.team)
	_add_fx({"type": "ring", "pos": tgt.pos + Vector2(0.0, -14.0), "color": Color(0.28, 0.88, 1.0), "t": 0.0, "dur": 0.25, "r0": 3.0, "r1": 13.0, "w": 1.5})


func _update_heroes(dt: float) -> void:
	for h in heroes:
		for k in range(3):
			if h.cd[k] > 0.0:
				h.cd[k] = maxf(0.0, float(h.cd[k]) - dt)
		if h.atk_cd > 0.0:
			h.atk_cd = maxf(0.0, float(h.atk_cd) - dt)
		if h.shield_t > 0.0:
			h.shield_t = maxf(0.0, float(h.shield_t) - dt)
			if h.shield_t <= 0.0:
				h.shield = 0.0
		if h.slow_t > 0.0:
			h.slow_t = maxf(0.0, float(h.slow_t) - dt)
			if h.slow_t <= 0.0:
				h.slow_amt = 0.0
		if h.hit_flash_t > 0.0:
			h.hit_flash_t = maxf(0.0, float(h.hit_flash_t) - dt)
		if h.attack_anim_t > 0.0:
			h.attack_anim_t = maxf(0.0, float(h.attack_anim_t) - dt)
		if h.cast_anim_t > 0.0:
			h.cast_anim_t = maxf(0.0, float(h.cast_anim_t) - dt)
		if float(h.get("bush_reveal_t", 0.0)) > 0.0:
			h.bush_reveal_t = maxf(0.0, float(h.bush_reveal_t) - dt)
		if float(h.get("stun_t", 0.0)) > 0.0:
			h.stun_t = maxf(0.0, float(h.stun_t) - dt)
		if float(h.get("mark_t", 0.0)) > 0.0:
			h.mark_t = maxf(0.0, float(h.mark_t) - dt)
			if h.mark_t <= 0.0:
				h.mark_by = -1
		if float(h.get("blue_buff_t", 0.0)) > 0.0:
			h.blue_buff_t = maxf(0.0, float(h.blue_buff_t) - dt)
		if float(h.get("red_buff_t", 0.0)) > 0.0:
			h.red_buff_t = maxf(0.0, float(h.red_buff_t) - dt)
		if float(h.get("warden_buff_t", 0.0)) > 0.0:
			h.warden_buff_t = maxf(0.0, float(h.warden_buff_t) - dt)
		if float(h.get("multi_kill_t", 0.0)) > 0.0:
			h.multi_kill_t = maxf(0.0, float(h.multi_kill_t) - dt)
			if h.multi_kill_t <= 0.0:
				h.multi_kill = 0
		if not (h.is_player and not debug_autoplay):
			_buy_next_item(h)
		# Bots and the debug-autoplay player spend banked skill points at once;
		# a manual player keeps them for the "+" badges (or AUTO).
		if int(h.skill_points) > 0 and _should_auto_level(h):
			_auto_level_hero(h)
		if not h.alive:
			h.respawn_t -= dt
			if h.respawn_t <= 0.0:
				_respawn_hero(h)
			continue
		h.in_bush = Data.in_bush(h.pos)
		h.move = Vector2.ZERO
		if float(h.get("stun_t", 0.0)) > 0.0:
			h.moving = false
			continue
		if h.is_player and not debug_autoplay:
			_player_control(h, dt)
		elif not debug_freeze_bots:
			_bot_control(h, dt)
		var mv: Vector2 = h.move
		if mv.length() > 1.0:
			mv = mv.normalized()
		h.moving = mv.length() > 0.12
		if float(h.get("recall_t", 0.0)) > 0.0:
			if h.moving or float(h.get("stun_t", 0.0)) > 0.0:
				h.recall_t = 0.0
			else:
				h.recall_t = maxf(0.0, float(h.recall_t) - dt)
				if float(h.recall_t) <= 0.0:
					var old_p: Vector2 = h.pos
					# Flashy departure beam & burst at previous spot
					_add_fx({"type": "recall_beam", "pos": old_p, "color": Color(0.35, 0.90, 1.0), "t": 0.0, "dur": 0.42})
					_add_fx({"type": "ring", "pos": old_p, "color": Data.GOLD, "t": 0.0, "dur": 0.45, "r0": 6.0, "r1": 42.0, "w": 2.6})
					_add_fx({"type": "burst", "pos": old_p + Vector2(0.0, -8.0), "color": Color(0.55, 0.96, 1.0), "t": 0.0, "dur": 0.55, "n": 18, "spd": 68.0, "seed": float(h.id) + time, "size": 2.0, "up": true})
					h.pos = h.fountain
					h.hp = minf(float(h.max_hp), float(h.hp) + float(h.max_hp) * 0.25)
					# Flashy arrival skybeam & golden shockwave at fountain
					_add_fx({"type": "recall_beam", "pos": h.pos, "color": Data.GOLD, "t": 0.0, "dur": 0.50})
					_add_fx({"type": "ring", "pos": h.pos, "color": Color(0.38, 0.92, 1.0), "t": 0.0, "dur": 0.55, "r0": 6.0, "r1": 48.0, "w": 2.8})
					_add_fx({"type": "burst", "pos": h.pos + Vector2(0.0, -10.0), "color": Data.GOLD, "t": 0.0, "dur": 0.60, "n": 20, "spd": 75.0, "seed": float(h.id) + time + 7.0, "size": 2.2, "up": true})
					_add_ftext(h.pos + Vector2(0.0, -40.0), "RECALLED!", Data.GOLD, 1.0, 1)
					if h.is_player:
						shake = maxf(shake, 1.8)
						if sfx != null:
							sfx.play("multi_kill", -7.0, 1.15)
		if h.moving:
			var ib: Dictionary = Data.hero_item_bonuses(h.items)
			var wmult: float = 1.15 if float(h.get("warden_buff_t", 0.0)) > 0.0 else 1.0
			var spd: float = (float(Data.HEROES[h.kind].speed) + float(ib.spd)) * wmult * (1.0 - float(h.slow_amt))
			_move_entity(h, mv * spd * dt)
			var aiming_here: bool = h.is_player and not debug_autoplay and aim_skill >= 0
			if not aiming_here:
				h.facing = mv.normalized()
			h.anim_t += dt
		if h.facing.x > 0.1:
			h.face_sign = 1
		elif h.facing.x < -0.1:
			h.face_sign = -1
		if h.atk_cd <= 0.0 and not (h.is_player and not debug_autoplay):
			_hero_try_attack(h)
		# fountain + passive regeneration
		var fdist: float = h.pos.distance_to(h.fountain)
		if fdist <= Data.FOUNTAIN_RADIUS:
			h.hp = minf(float(h.max_hp), float(h.hp) + float(h.max_hp) * 0.14 * dt)
		elif time - float(h.last_combat_t) > 4.0:
			h.hp = minf(float(h.max_hp), float(h.hp) + float(h.max_hp) * 0.012 * dt)
		if float(h.get("blue_buff_t", 0.0)) > 0.0:
			h.hp = minf(float(h.max_hp), float(h.hp) + 6.5 * dt)
		if float(h.get("burn_t", 0.0)) > 0.0:
			h.burn_t = maxf(0.0, float(h.burn_t) - dt)
			_deal_damage(h.get("burn_src", null), h, 14.0 * dt, "burn", false)


func _player_control(h, dt: float) -> void:
	_update_player_aim(dt)
	# A tap that lands during the attack cooldown is buffered once, then fires
	# as soon as the swing is ready. Nothing swings without a tap.
	if atk_buffer > 0.0:
		if aim_skill >= 0:
			atk_buffer = 0.0
		else:
			atk_buffer = maxf(0.0, atk_buffer - dt)
			if atk_buffer > 0.0 and h.atk_cd <= 0.0:
				_player_attack_now()
	var mv: Vector2 = _joy_move()
	var kb := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		kb.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		kb.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		kb.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		kb.y += 1.0
	if kb != Vector2.ZERO:
		kb = kb.normalized()
		if mv.length() < 0.2:
			mv = kb
	h.move = mv.limit_length(1.0)
	if aim_skill >= 0 and aim_vec.length() > AIM_DEAD:
		h.facing = aim_vec.normalized()
	elif aim_skill < 0 and mv.length() > 0.15:
		h.facing = mv.normalized()


func _respawn_hero(h) -> void:
	h.alive = true
	h.max_hp = Data.hero_max_hp(h.kind, int(h.level))
	h.hp = h.max_hp
	h.shield = 0.0
	h.shield_t = 0.0
	h.slow_t = 0.0
	h.slow_amt = 0.0
	h.cd = [0.0, 0.0, 0.0]
	h.atk_cd = 0.0
	h.last_combat_t = -99.0
	var dirx: float = 1.0 if h.team == Data.BLUE else -1.0
	var ry_off: float = [-24.0, 0.0, 24.0][h.id % 3]
	h.pos = h.fountain + Vector2(dirx * (28.0 + float(h.id % 2) * 8.0), ry_off)
	h.facing = Vector2(dirx, 0.0)
	h.face_sign = int(dirx)
	h.ai_state = "lane"
	h.ai_skill_wait = 0.4
	h.target = null
	h.atk_target = null
	h.atk_target_t = -99.0
	h.move = Vector2.ZERO
	h.attack_pref = 0
	_add_fx({"type": "ring", "pos": h.pos, "color": Color(0.75, 0.95, 1.0), "t": 0.0, "dur": 0.5, "r0": 4.0, "r1": 30.0, "w": 2.0})
	if h.is_player:
		_add_message("RESPAWNED", Data.UI_DIM, 1.4)


# ===========================================================================
# minions
# ===========================================================================
## True when enemy hero `eh` has recently landed a basic attack on an allied hero.
func _hero_busy_attacking_ally(m, eh) -> bool:
	if eh == null or eh.get("cls", "") != "hero" or eh.team == m.team or not eh.alive:
		return false
	var tgt = eh.get("atk_target", null)
	if tgt == null or not tgt.alive or tgt.get("cls", "") != "hero":
		return false
	if int(tgt.team) != int(m.team):
		return false
	var at: float = float(eh.get("atk_target_t", -99.0))
	return at >= 0.0 and time - at <= Data.HERO_ATTACK_TRACK_TIME


## Strict-priority target selection inside the minion's aggro range:
##   1. enemy hero currently attacking an allied hero
##   2. closest enemy minion
##   3. closest enemy hero
##   4. enemy turret / core (vulnerable only)
func _minion_pick_target(m):
	if float(m.aggro) <= 0.0:
		return null
	var aggro: float = float(m.aggro)
	# 1) enemy hero attacking an allied hero
	var best = null
	var best_d := 1e9
	for eh in heroes:
		if eh.team == m.team or not eh.alive or not is_hero_visible_to(eh, int(m.team)):
			continue
		var d: float = eh.pos.distance_to(m.pos)
		if d > aggro + float(eh.radius):
			continue
		if _hero_busy_attacking_ally(m, eh) and d < best_d:
			best = eh
			best_d = d
	if best != null:
		return best
	# 2) closest enemy minion
	for em in minions:
		if em.team == m.team or not em.alive:
			continue
		var d2: float = em.pos.distance_to(m.pos)
		if d2 <= aggro + float(em.radius) and d2 < best_d:
			best = em
			best_d = d2
	if best != null:
		return best
	# 3) closest enemy hero
	for eh in heroes:
		if eh.team == m.team or not eh.alive or not is_hero_visible_to(eh, int(m.team)):
			continue
		var d3: float = eh.pos.distance_to(m.pos)
		if d3 <= aggro + float(eh.radius) and d3 < best_d:
			best = eh
			best_d = d3
	if best != null:
		return best
	# 4) enemy turret / core
	for s in structures:
		if s.team == m.team or not s.alive or not s.vulnerable:
			continue
		var d4: float = s.pos.distance_to(m.pos)
		if d4 <= aggro + float(s.radius) + 24.0 and d4 < best_d:
			best = s
			best_d = d4
	return best


func _update_minions(dt: float) -> void:
	for m in minions:
		if not m.alive:
			continue
		if m.atk_cd > 0.0:
			m.atk_cd -= dt
		if m.slow_t > 0.0:
			m.slow_t -= dt
			if m.slow_t <= 0.0:
				m.slow_amt = 0.0
		if m.hit_flash_t > 0.0:
			m.hit_flash_t = maxf(0.0, m.hit_flash_t - dt)
		if float(m.get("mark_t", 0.0)) > 0.0:
			m.mark_t = maxf(0.0, float(m.mark_t) - dt)
			if m.mark_t <= 0.0:
				m.mark_by = -1
		if float(m.get("stun_t", 0.0)) > 0.0:
			m.stun_t = maxf(0.0, float(m.stun_t) - dt)
			m.moving = false
			continue
		# --- strict aggro 2-state FSM: MARCH <-> COMBAT -------------------
		var pick = _minion_pick_target(m)
		if pick != null:
			m.target = pick
			m.state = Data.MINION_STATE_COMBAT
		elif m.target != null:
			var tc = m.target
			var valid: bool = tc.alive and not (tc.get("is_struct", false) and not tc.vulnerable)
			# Leash a little past aggro range so chasing minions do not jitter
			# at the edge; leaving both aggro and leash drops back to MARCH.
			var leash: float = float(m.aggro) + float(tc.radius) + Data.MINION_LEASH_EXTRA
			if tc.get("is_struct", false):
				leash += 26.0
			if not valid or tc.pos.distance_to(m.pos) > leash:
				m.target = null
		if m.target == null:
			m.state = Data.MINION_STATE_MARCH
		var moved := false
		var t = m.target
		var mv_speed: float = Data.minion_speed(m.kind, time) * (1.0 - float(m.slow_amt))
		if t != null and m.state == Data.MINION_STATE_COMBAT:
			var center_d: float = t.pos.distance_to(m.pos)
			if center_d <= float(m.reach) + float(t.radius):
				if center_d > 0.5:
					m.facing = (t.pos - m.pos) / center_d
				m.moving = false
				if m.atk_cd <= 0.0:
					m.atk_cd = float(m.rate)
					var dmg: float = float(m.dmg)
					if t.get("is_struct", false):
						dmg *= float(m.struct_mult)
					if m.proj == "":
						_deal_damage(m, t, dmg, "basic", true)
						_add_fx({"type": "hit", "pos": Vector2(lerpf(m.pos.x, t.pos.x, 0.62), lerpf(m.pos.y, t.pos.y, 0.62)) - Vector2(0.0, 6.0), "color": Color(1.0, 0.95, 0.8), "t": 0.0, "dur": 0.1, "size": 0.7})
					else:
						_spawn_minion_projectile(m, t, dmg)
			else:
				var dir: Vector2 = (t.pos - m.pos) / center_d
				_move_entity(m, dir * mv_speed * dt)
				m.facing = dir
				m.moving = true
				moved = true
		else:
			var route: Array = m.route
			while m.wp < route.size() and m.pos.distance_to(route[m.wp]) < 10.0:
				m.wp += 1
			if m.wp < route.size():
				var wp: Vector2 = route[m.wp]
				var dirw: Vector2 = wp - m.pos
				var ln: float = dirw.length()
				if ln > 1.0:
					dirw = dirw / ln
					_move_entity(m, dirw * mv_speed * dt)
					m.facing = dirw
					m.moving = true
					moved = true
				else:
					m.moving = false
			else:
				m.moving = false
		if m.facing.x > 0.1:
			m.face_sign = 1
		elif m.facing.x < -0.1:
			m.face_sign = -1
		if moved:
			m.anim_t += dt


func _spawn_minion_projectile(m, t, dmg: float) -> void:
	var kind: String = "minion_orb" if m.kind == "caster" else "siege_orb"
	projectiles.append({
		"id": _next_id(), "team": m.team, "src": m, "target": t, "pos": Vector2(m.pos.x, m.pos.y - 8.0), "dir": Vector2.RIGHT,
		"speed": 250.0 if kind == "minion_orb" else 215.0, "dmg": dmg, "kind": kind, "homing": true, "life": 2.5,
		"radius": 3.0 if kind == "minion_orb" else 5.0, "color": Data.TEAM_LIGHT[m.team], "core": Data.TEAM_COLOR[m.team],
		"dead": false, "is_basic": true, "struct_mult": 1.0,
	})


# ===========================================================================
# projectiles, zones, cleanup
# ===========================================================================
func _aim_offset(tgt) -> Vector2:
	if tgt.cls == "hero":
		return Vector2(0.0, -8.0)
	if tgt.cls == "minion":
		return Vector2(0.0, -8.0 if tgt.kind == "siege" else -4.0)
	return Vector2(0.0, -14.0)


func _line_hit(p) -> bool:
	for lst in [heroes, minions, camps]:
		for e in lst:
			if e.team == p.team or not e.alive or p.hit.has(e.id):
				continue
			if e.pos.distance_to(p.pos) <= float(p.radius) + float(e.radius) + 2.0:
				p.hit[e.id] = true
				_deal_damage(p.src, e, float(p.dmg), "skill", false)
				_add_fx({"type": "hit", "pos": e.pos + Vector2(0.0, -8.0), "color": p.color, "t": 0.0, "dur": 0.16, "size": 1.2})
				if not p.pierce:
					return true
	return false


func _update_projectiles(dt: float) -> void:
	for p in projectiles:
		if p.dead:
			continue
		p.life -= dt
		if p.life <= 0.0:
			p.dead = true
			continue
		if p.homing:
			var tgt = p.target
			if tgt == null or not tgt.alive:
				p.dead = true
				continue
			var aim: Vector2 = tgt.pos + _aim_offset(tgt)
			var to: Vector2 = aim - p.pos
			var dist: float = to.length()
			var step: float = float(p.speed) * dt
			if dist <= step + 4.0:
				p.pos = aim
				p.dead = true
				_add_fx({"type": "hit", "pos": aim, "color": p.color, "t": 0.0, "dur": 0.14, "size": 0.9})
				_deal_damage(p.src, tgt, float(p.dmg), "basic", p.is_basic)
			else:
				p.dir = to / dist
				p.pos += p.dir * step
		else:
			var move: float = minf(float(p.speed) * dt, float(p.range_left))
			var n: int = maxi(1, int(ceil(move / 7.0)))
			for i in range(n):
				if p.dead or p.range_left <= 0.0:
					break
				var sub: float = minf(move / float(n), float(p.range_left))
				p.pos += p.dir * sub
				p.range_left -= sub
				if _line_hit(p):
					p.dead = true
					break
			if not p.dead and p.range_left <= 0.0:
				p.dead = true
				_add_fx({"type": "hit", "pos": p.pos, "color": p.color, "t": 0.0, "dur": 0.12, "size": 1.0})
	var out: Array = []
	for p in projectiles:
		if not p.dead:
			out.append(p)
	projectiles = out


func _update_zones(dt: float) -> void:
	for z in zones:
		if z.done:
			continue
		z.t += dt
		if z.t >= z.delay:
			z.done = true
			for lst in [heroes, minions, camps]:
				for e in lst:
					if e.team == z.team or not e.alive:
						continue
					if e.pos.distance_to(z.pos) <= float(z.radius) + float(e.radius):
						_deal_damage(z.src, e, float(z.dmg), "skill", false)
						if z.slow > 0.0:
							e.slow_t = maxf(float(e.slow_t), float(z.slow_time))
							e.slow_amt = maxf(float(e.slow_amt), float(z.slow))
			_add_fx({"type": "ring", "pos": z.pos, "color": z.color, "t": 0.0, "dur": 0.35, "r0": float(z.radius) * 0.55, "r1": float(z.radius) * 1.15, "w": 3.0})
			_add_fx({"type": "burst", "pos": z.pos, "color": z.color, "t": 0.0, "dur": 0.45, "n": 16, "spd": 70.0, "seed": float(z.src.id) + z.t * 3.0, "size": 2.0})
			_add_fx({"type": "flash", "pos": z.pos, "color": z.color, "t": 0.0, "dur": 0.2, "r": float(z.radius) * 0.9})
			shake = maxf(shake, 1.5)
	var out: Array = []
	for z in zones:
		if not z.done:
			out.append(z)
	zones = out


func _resolve_overlaps() -> void:
	# --- structures push units out of their bodies (20 x units, cheap) ---
	for s in structures:
		if not s.alive:
			continue
		for lst in [heroes, minions]:
			for u in lst:
				if not u.alive:
					continue
				var dv: Vector2 = u.pos - s.pos
				var min_d: float = STRUCT_BODY_R + float(u.radius) + 1.0
				var ln: float = dv.length()
				if ln < min_d:
					var dirv: Vector2 = dv / ln if ln > 0.01 else Vector2(0.0, 1.0)
					var np: Vector2 = s.pos + dirv * min_d
					if _is_walkable(np, float(u.radius)):
						u.pos = np
	# --- unit vs unit: spatial hash grid so cost stays linear with army size ---
	var units: Array = []
	for h in heroes:
		if h.alive:
			units.append(h)
	for m in minions:
		if m.alive:
			units.append(m)
	var grid: Dictionary = {}
	for a in units:
		var ra: float = float(a.radius)
		var cell := Vector2i(int(floor(a.pos.x / SEP_CELL)), int(floor(a.pos.y / SEP_CELL)))
		for gx in range(cell.x - 1, cell.x + 2):
			for gy in range(cell.y - 1, cell.y + 2):
				var key := Vector2i(gx, gy)
				if not grid.has(key):
					continue
				for b in grid[key]:
					var rb: float = float(b.radius)
					var allied_minions: bool = a.cls == "minion" and b.cls == "minion" and int(a.team) == int(b.team)
					var min_d2: float = (ra + rb) * (1.35 if allied_minions else 0.85)
					var dv2: Vector2 = b.pos - a.pos
					var d2: float = dv2.length()
					if d2 >= min_d2:
						continue
					var n: Vector2 = dv2 / d2 if d2 > 0.001 else Vector2(1.0, 0.0)
					var overlap: float = min_d2 - d2
					if allied_minions:
						# Soft separation: light per-tick push so marching waves fan
						# out into a loose formation instead of stacking.
						var push_s: float = overlap * 0.22
						var npa_s: Vector2 = a.pos - n * push_s
						var npb_s: Vector2 = b.pos + n * push_s
						if _is_walkable(npa_s, ra):
							a.pos = npa_s
						if _is_walkable(npb_s, rb):
							b.pos = npb_s
					else:
						var push: Vector2 = n * overlap
						var wa: float = 0.35 if a.cls == "hero" else 0.65
						var wb: float = 0.35 if b.cls == "hero" else 0.65
						var npa: Vector2 = a.pos - push * wa
						var npb: Vector2 = b.pos + push * wb
						if _is_walkable(npa, ra):
							a.pos = npa
						if _is_walkable(npb, rb):
							b.pos = npb
		var key2 := Vector2i(int(floor(a.pos.x / SEP_CELL)), int(floor(a.pos.y / SEP_CELL)))
		if not grid.has(key2):
			grid[key2] = []
		grid[key2].append(a)


func _cleanup() -> void:
	var out: Array = []
	for m in minions:
		if m.alive:
			out.append(m)
	minions = out


# ===========================================================================
# fx / floating text / messages
# ===========================================================================
func _fx_update(dt: float) -> void:
	for f in fx:
		f.t += dt
	var fo: Array = []
	for f in fx:
		if f.t < f.dur:
			fo.append(f)
	fx = fo
	for t in ftexts:
		t.t += dt
	var to: Array = []
	for t in ftexts:
		if t.t < t.dur:
			to.append(t)
	ftexts = to
	for m in messages:
		m.t += dt
	var mo: Array = []
	for m in messages:
		if m.t < m.dur:
			mo.append(m)
	messages = mo


func _add_message(text: String, color: Color, dur: float = 3.0) -> void:
	messages.append({"text": text, "color": color, "t": 0.0, "dur": dur})
	while messages.size() > 3:
		messages.remove_at(0)


func _add_fx(d: Dictionary) -> void:
	fx.append(d)


func _add_ftext(pos: Vector2, text: String, color: Color, dur: float = 0.8, scale: int = 1) -> void:
	ftexts.append({"pos": pos, "text": text, "color": color, "t": 0.0, "dur": dur, "scale": scale})
	while ftexts.size() > 70:
		ftexts.remove_at(0)


## Damage numbers on a hero accumulate while the popup is fresh, so several
## hits landing together read as one number instead of stacking into "-904".
func _add_damage_ftext(tgt, amount: float, color: Color) -> void:
	for i in range(ftexts.size() - 1, -1, -1):
		var ft: Dictionary = ftexts[i]
		if bool(ft.get("dmg", false)) and int(ft.get("tid", -1)) == int(tgt.id) and float(ft.t) <= 0.25:
			ft.dmg_sum = float(ft.get("dmg_sum", 0.0)) + amount
			ft.text = "-%d" % maxi(1, int(round(float(ft.dmg_sum))))
			ft.t = 0.0
			ft.color = color
			return
	ftexts.append({
		"pos": tgt.pos + Vector2(0.0, -30.0) + Vector2(sim_rng.randf_range(-4.0, 4.0), 0.0),
		"text": "-%d" % maxi(1, int(round(amount))), "color": color, "t": 0.0, "dur": 0.65, "scale": 1,
		"tid": int(tgt.id), "dmg": true, "dmg_sum": amount,
	})
	while ftexts.size() > 70:
		ftexts.remove_at(0)


# ===========================================================================
# combat: attacks, damage, kills, xp, skills
# ===========================================================================
func _hero_try_attack(h) -> void:
	var reach: float = Data.hero_reach(h.kind)
	var tgt = _pick_attack_target(h, reach)
	if tgt == null:
		return
	_perform_basic_attack(h, tgt, reach)


func _perform_basic_attack(h, tgt, reach: float) -> void:
	var ib: Dictionary = Data.hero_item_bonuses(h.items)
	h.atk_cd = float(Data.HEROES[h.kind].rate) / (1.0 + float(ib.as))
	h.attack_anim_t = 0.18
	h.recall_t = 0.0
	# Track who this hero is attacking so minions can bodyguard allied heroes.
	h.atk_target = tgt
	h.atk_target_t = time
	if int(h.get("in_bush", -1)) >= 0:
		h.bush_reveal_t = 1.5
	var dv: Vector2 = tgt.pos - h.pos
	if dv.length() > 0.5:
		h.facing = dv.normalized()
		if dv.x > 0.1:
			h.face_sign = 1
		elif dv.x < -0.1:
			h.face_sign = -1
	var dmg: float = Data.hero_atk(h.kind, int(h.level)) + float(ib.atk)
	if float(h.get("red_buff_t", 0.0)) > 0.0:
		dmg *= 1.22
	if float(h.get("warden_buff_t", 0.0)) > 0.0:
		dmg *= 1.25
	var proj_kind: String = Data.HEROES[h.kind].proj
	if proj_kind == "":
		# melee swipe
		_deal_damage(h, tgt, dmg, "basic", true)
		if h.is_player and sfx != null:
			sfx.play("hit_melee", -9.0, randf_range(0.94, 1.08))
		if float(h.get("red_buff_t", 0.0)) > 0.0 and tgt.cls == "hero" and tgt.alive:
			tgt.burn_t = 3.0
			tgt.burn_src = h
		if h.kind == "valen" and not tgt.get("is_struct", false):
			_apply_abyss_mark(h, tgt)
		_add_fx({"type": "slash", "pos": h.pos + Vector2(0.0, -7.0), "dir": h.facing, "color": Color(1.0, 0.85, 0.55), "t": 0.0, "dur": 0.18, "range": reach + 8.0, "arc": 100.0})
		_add_fx({"type": "hit", "pos": tgt.pos + Vector2(0.0, -8.0), "color": Color(1.0, 0.92, 0.7), "t": 0.0, "dur": 0.12, "size": 0.9})
	else:
		var muzzle: Vector2 = h.pos + Vector2(0.0, -8.0) + h.facing * 6.0
		if h.is_player and sfx != null:
			sfx.play("hit_ranged", -10.0, randf_range(0.95, 1.08))
		projectiles.append({
			"id": _next_id(), "team": h.team, "src": h, "target": tgt, "pos": muzzle, "dir": h.facing,
			"speed": 360.0 if proj_kind == "arrow" else 300.0, "dmg": dmg, "kind": proj_kind, "homing": true, "life": 2.5,
			"radius": 3.5, "color": Data.TEAM_COLOR[h.team], "core": Color(1.0, 0.97, 0.82) if proj_kind == "arrow" else Color(0.75, 0.95, 1.0),
			"dead": false, "is_basic": true, "struct_mult": 1.0,
		})


## Manual basic attack targeting for the human player. Default priority is
## minions, then heroes, then vulnerable structures; the two helper buttons
## temporarily force a hero or structure for the next swing.
func _pick_lowest_hp_hero_in_range(h, max_d: float):
	var hb = null
	var best_pct: float = 2.0
	var hbd: float = 1e9
	for e in heroes:
		if e.team == h.team or not e.alive or not is_hero_visible_to(e, int(h.team)):
			continue
		var dh: float = e.pos.distance_to(h.pos) - float(e.radius)
		if dh <= max_d:
			var pct: float = clampf(float(e.hp) / maxf(1.0, float(e.max_hp)), 0.0, 1.0)
			if pct < best_pct - 0.0001 or (absf(pct - best_pct) <= 0.0001 and dh < hbd):
				hb = e
				best_pct = pct
				hbd = dh
	return hb


func _pick_player_attack_target(h, reach: float, pref: int):
	var max_d: float = reach + 2.0
	if pref == 1:
		return _pick_lowest_hp_hero_in_range(h, max_d)
	if pref == 2:
		var sb = null
		var sbd: float = 1e9
		for s in structures:
			if s.team == h.team or not s.alive or not s.vulnerable:
				continue
			var ds: float = s.pos.distance_to(h.pos) - float(s.radius)
			if ds <= max_d and ds < sbd:
				sb = s
				sbd = ds
		return sb
	var mb = null
	var mbd: float = 1e9
	for m in minions:
		if m.team == h.team or not m.alive:
			continue
		var dm: float = m.pos.distance_to(h.pos) - float(m.radius)
		if dm <= max_d and dm < mbd:
			mb = m
			mbd = dm
	if mb != null:
		return mb
	var low_h = _pick_lowest_hp_hero_in_range(h, max_d)
	if low_h != null:
		return low_h
	for s in structures:
		if s.team == h.team or not s.alive or not s.vulnerable:
			continue
		var ds2: float = s.pos.distance_to(h.pos) - float(s.radius)
		if ds2 <= max_d and ds2 < mbd:
			mb = s
			mbd = ds2
	if mb != null:
		return mb
	var cb = null
	var cbd: float = 1e9
	for c in camps:
		if not c.alive:
			continue
		var dc: float = c.pos.distance_to(h.pos) - float(c.radius)
		if dc <= max_d and dc < cbd:
			cb = c
			cbd = dc
	return cb


func _toggle_attack_pref(pref: int) -> void:
	if state != State.PLAYING or player == null or not player.alive or debug_autoplay:
		return
	if aim_skill >= 0:
		return
	if int(player.attack_pref) == pref:
		player.attack_pref = 0
		pref_flash = 0.24
		_add_ftext(player.pos + Vector2(0.0, -34.0), "TARGET: DEFAULT", Data.UI_DIM, 0.85, 1)
	else:
		player.attack_pref = pref
		pref_flash = 0.3
		atk_flash = 0.16
		atk_flash_ok = true
		var label: String = "HERO" if pref == 1 else "STRUCTURE"
		_add_ftext(player.pos + Vector2(0.0, -34.0), "NEXT HIT: %s" % label, Data.GOLD, 0.9, 1)


func _player_basic_attack() -> bool:
	if state != State.PLAYING or player == null or not player.alive or debug_autoplay:
		return false
	# Every accepted sword tap (hit, whiff or cooldown-buffered tap) shows the
	# role-based basic-attack range circle around the hero.
	atk_range_t = ATK_RANGE_TIME
	if float(player.atk_cd) > 0.0:
		# Buffer one follow-up tap so rapid taps feel responsive without ever
		# turning into a held / automatic attack.
		atk_buffer = ATK_BUFFER_TIME
		atk_flash = 0.14
		atk_flash_ok = true
		return false
	return _player_attack_now()


func _player_attack_now() -> bool:
	if state != State.PLAYING or player == null or not player.alive:
		atk_buffer = 0.0
		return false
	atk_range_t = ATK_RANGE_TIME
	var pref: int = int(player.attack_pref)
	var reach: float = Data.hero_reach(player.kind)
	var tgt = _pick_player_attack_target(player, reach, pref)
	if tgt == null:
		atk_buffer = 0.0
		atk_flash = 0.24
		atk_flash_ok = false
		if atk_msg_cd <= 0.0:
			atk_msg_cd = 0.75
			var msg: String = "NO TARGET IN RANGE"
			if pref == 1:
				msg = "NO ENEMY HERO IN RANGE"
			elif pref == 2:
				msg = "NO TOWER IN RANGE"
			_add_ftext(player.pos + Vector2(0.0, -34.0), msg, Data.UI_DIM, 0.75, 1)
		return false
	_perform_basic_attack(player, tgt, reach)
	atk_buffer = 0.0
	atk_flash = 0.22
	atk_flash_ok = true
	if pref != 0:
		player.attack_pref = 0
		pref_flash = 0.22
	return true


func _pick_attack_target(h, reach: float):
	if h.get("attack_pref", 0) == 2:
		# siege mode: structures in reach take priority over everything else
		var sb = null
		var sbd := 1e9
		for s in structures:
			if s.team == h.team or not s.alive or not s.vulnerable:
				continue
			var ds: float = s.pos.distance_to(h.pos) - float(s.radius)
			if ds <= reach + 2.0 and ds < sbd:
				sb = s
				sbd = ds
		if sb != null:
			return sb
	var best = null
	var best_score := 1e9
	var prefer_hero: bool = h.target_mode == 1
	var lists: Array = [minions, heroes] if not prefer_hero else [heroes, minions]
	for li in range(lists.size()):
		var lst: Array = lists[li]
		var prio: float = float(li) * 40.0
		if prefer_hero and li == 0:
			prio = -80.0
		elif prefer_hero:
			prio = 0.0
		for e in lst:
			if e.team == h.team or not e.alive or not is_hero_visible_to(e, int(h.team)):
				continue
			var d: float = e.pos.distance_to(h.pos) - float(e.radius)
			if d <= reach + 2.0:
				var score: float = d + prio
				if score < best_score:
					best = e
					best_score = score
		if best != null and not prefer_hero:
			# normal targeting prefers minions unless nothing is closer; allow heroes within reach too
			pass
	if best == null or (not prefer_hero and best.cls != "hero"):
		# with no minion nearby, hit a structure / hero in reach
		for s in structures:
			if s.team == h.team or not s.alive or not s.vulnerable:
				continue
			var d: float = s.pos.distance_to(h.pos) - float(s.radius)
			if d <= reach + 2.0 and d + 30.0 < best_score:
				best = s
				best_score = d + 30.0
		if best == null:
			for e in heroes:
				if e.team == h.team or not e.alive or not is_hero_visible_to(e, int(h.team)):
					continue
				var d: float = e.pos.distance_to(h.pos) - float(e.radius)
				if d <= reach + 2.0 and d < best_score:
					best = e
					best_score = d
	# don't chase invulnerable structures when enemy minions/heroes exist
	if best != null and best.get("is_struct", false) and not best.vulnerable:
		return null
	if best != null:
		return best
	var cbest = null
	var cd_best: float = 1e9
	for c in camps:
		if not c.alive:
			continue
		var dc: float = c.pos.distance_to(h.pos) - float(c.radius)
		if dc <= reach + 2.0 and dc < cd_best:
			cbest = c
			cd_best = dc
	return cbest


func _deal_damage(src, tgt, amount: float, kind: String, is_basic: bool) -> void:
	if winner >= 0 or tgt == null or not tgt.alive or amount <= 0.0:
		return
	if tgt.get("is_struct", false):
		if not tgt.vulnerable:
			if time - float(tgt.immune_text_t) > 1.3:
				tgt.immune_text_t = time
				_add_ftext(tgt.pos + Vector2(0.0, -34.0), "IMMUNE", Data.UI_DIM, 0.8, 1)
			return
		# Anti-backdoor shield: incoming hero damage is cut by 60% while no
		# enemy minion is inside the structure's range.
		if src != null and src.get("cls", "") == "hero":
			if float(src.get("warden_buff_t", 0.0)) > 0.0:
				amount *= 1.25
			if not _allied_minion_in_range(tgt, int(src.team), 0.0):
				amount *= (1.0 - Data.BACKDOOR_SHIELD)
			if src.is_player and sfx != null:
				sfx.play("tower_hit", -10.0, randf_range(0.92, 1.05))
		tgt.hp -= amount
		if tgt.hp <= 0.5:
			tgt.hp = 0.0
			_kill_entity(tgt, src)
		return
	if tgt.cls == "hero":
		var tib: Dictionary = Data.hero_item_bonuses(tgt.items)
		if float(tib.armor) > 0.0 and kind != "burn":
			amount *= (1.0 - float(tib.armor))
		if tgt.shield > 0.0:
			var absorb: float = minf(float(tgt.shield), amount)
			tgt.shield -= absorb
			amount -= absorb
		tgt.last_combat_t = time
		tgt.last_attacker = src
		tgt.recall_t = 0.0
		tgt.hit_flash_t = 0.14
		if amount <= 0.0:
			return
		tgt.hp -= amount
		if is_basic and src != null and src.get("cls", "") == "hero" and src.alive:
			var sib: Dictionary = Data.hero_item_bonuses(src.items)
			if float(sib.lifesteal) > 0.0:
				src.hp = minf(float(src.max_hp), float(src.hp) + amount * float(sib.lifesteal))
			if float(src.get("red_buff_t", 0.0)) > 0.0:
				tgt.burn_t = 3.0
				tgt.burn_src = src
		if kind != "burn":
			var dcol: Color = Data.GOLD if (src != null and src.get("is_player", false) and kind != "tower") else Data.WHITE
			_add_damage_ftext(tgt, amount, dcol)
		# Hero attacking an opposing hero defending inside their tower immediately
		# shifts that tower's target to the attacker (even while minions tank).
		if src != null and src.cls == "hero" and int(src.team) != int(tgt.team):
			for s in structures:
				if s.alive and int(s.team) == int(tgt.team) and _in_struct_range(s, tgt) and _in_struct_range(s, src):
					s.aggro_target = src
					s.aggro_t = 3.0
					s.target = src
		if tgt.hp <= 0.0:
			tgt.hp = 0.0
			_kill_entity(tgt, src)
		return
	if tgt.cls == "camp":
		tgt.hp -= amount
		tgt.hit_flash_t = 0.12
		if src != null and src.get("cls", "") == "hero" and src.alive:
			tgt.target = src
			if is_basic:
				var cib: Dictionary = Data.hero_item_bonuses(src.items)
				if float(cib.lifesteal) > 0.0:
					src.hp = minf(float(src.max_hp), float(src.hp) + amount * float(cib.lifesteal))
			if src.is_player:
				_add_damage_ftext(tgt, amount, Data.GOLD)
		if tgt.hp <= 0.0:
			tgt.hp = 0.0
			_kill_camp(tgt, src)
		return
	# minions
	tgt.hp -= amount
	tgt.hit_flash_t = 0.1
	if is_basic and src != null and src.get("cls", "") == "hero" and src.alive:
		var mib: Dictionary = Data.hero_item_bonuses(src.items)
		if float(mib.lifesteal) > 0.0:
			src.hp = minf(float(src.max_hp), float(src.hp) + amount * float(mib.lifesteal))
	if tgt.hp <= 0.0:
		tgt.hp = 0.0
		_kill_entity(tgt, src)


func _kill_entity(victim, killer) -> void:
	if not victim.alive:
		return
	victim.alive = false
	if victim.has("hp"):
		victim.hp = maxf(0.0, float(victim.hp))
	if victim.cls == "hero":
		var prev_streak: int = int(victim.get("kill_streak", 0))
		victim.kill_streak = 0
		victim.multi_kill = 0
		victim.burn_t = 0.0
		victim.deaths += 1
		victim.respawn_t = Data.respawn_time(int(victim.level))
		victim.shield = 0.0
		victim.target = null
		victim.move = Vector2.ZERO
		if victim.is_player:
			_clear_aim_state()
			atk_buffer = 0.0
			atk_range_t = 0.0
			joy_active = false
			joy_touch = -1
			joy_vec = Vector2.ZERO
		team_kills[1 - victim.team] += 1
		var credit = killer
		if credit == null or credit.cls != "hero" or credit.team == victim.team:
			credit = victim.last_attacker if (victim.last_attacker != null and victim.last_attacker.get("cls", "") == "hero" and victim.last_attacker.team != victim.team) else null
		if credit != null:
			credit.kills += 1
			credit.kill_streak = int(credit.get("kill_streak", 0)) + 1
			credit.multi_kill = int(credit.get("multi_kill", 0)) + 1 if float(credit.get("multi_kill_t", 0.0)) > 0.0 else 1
			credit.multi_kill_t = 8.0
			var shut_bonus: int = 80 if prev_streak >= 3 else 0
			var bounty: int = 110 + 25 * int(victim.level) + shut_bonus
			credit.gold += bounty
			if team_kills[0] + team_kills[1] == 1:
				_add_message("FIRST BLOOD!", Data.DANGER, 3.0)
				if sfx != null:
					sfx.play("multi_kill", -6.0, 0.9)
			if shut_bonus > 0:
				_add_message("SHUTDOWN! +%dG" % shut_bonus, Data.GOLD, 2.4)
			if int(credit.multi_kill) == 2:
				_add_message("DOUBLE KILL!", Data.GOLD, 2.5)
				if sfx != null:
					sfx.play("multi_kill", -6.0)
			elif int(credit.multi_kill) >= 3:
				_add_message("TRIPLE KILL!", Color(1.0, 0.42, 0.25), 3.0)
				if sfx != null:
					sfx.play("multi_kill", -5.0, 1.12)
			elif credit.is_player and sfx != null:
				sfx.play("kill", -7.0)
			if int(credit.kill_streak) == 3:
				_add_message("%s IS ON A KILLING SPREE!" % credit.name, Data.GOLD, 2.4)
			elif int(credit.kill_streak) >= 5:
				_add_message("%s IS UNSTOPPABLE!" % credit.name, Color(1.0, 0.55, 0.2), 2.6)
			_add_ftext(credit.pos + Vector2(0.0, -34.0), "+%d" % bounty, Data.GOLD, 1.0, 1)
			_add_xp(credit, 70.0 + 32.0 * float(victim.level))
			for a in heroes:
				if a != credit and a.team == credit.team and a.alive and a.pos.distance_to(victim.pos) <= 260.0:
					a.assists += 1
					_add_xp(a, 35.0 + 16.0 * float(victim.level))
		# Both teams field the same three heroes, so name the team (or say YOU)
		# to keep mirrored kills such as "BRAMBLE SLAIN BRAMBLE!" unambiguous.
		var kteam: int = 1 - victim.team
		if victim.is_player:
			var by_txt: String = " BY %s %s" % [Data.TEAM_NAMES[credit.team], credit.name] if credit != null else ""
			_add_message("YOU WERE SLAIN%s!" % by_txt, Data.DANGER, 2.4)
		elif credit != null and credit.is_player:
			_add_message("YOU SLEW %s %s!" % [Data.TEAM_NAMES[victim.team], victim.name], Data.TEAM_LIGHT[kteam], 2.6)
		else:
			var kname: String = "%s %s" % [Data.TEAM_NAMES[kteam], credit.name] if credit != null else "%s TEAM" % Data.TEAM_NAMES[kteam]
			_add_message("%s SLEW %s %s!" % [kname, Data.TEAM_NAMES[victim.team], victim.name], Data.TEAM_LIGHT[kteam], 2.6)
		_add_fx({"type": "burst", "pos": victim.pos + Vector2(0.0, -8.0), "color": Data.TEAM_COLOR[victim.team], "t": 0.0, "dur": 0.5, "n": 14, "spd": 80.0, "seed": float(victim.id), "size": 2.0})
		_add_fx({"type": "ring", "pos": victim.pos, "color": Data.TEAM_COLOR[victim.team], "t": 0.0, "dur": 0.4, "r0": 4.0, "r1": 34.0, "w": 2.0})
		if victim.is_player:
			shake = maxf(shake, 3.0)
		if credit != null and credit.is_player:
			shake = maxf(shake, 2.0)
	elif victim.cls == "minion":
		var gold: int = int(victim.gold)
		var xp: int = int(victim.xp)
		var reward_team: int = 1 - int(victim.team)
		# Enemy heroes within the reward radius share XP (and proximity gold).
		var near: Array = []
		for a in heroes:
			if int(a.team) == reward_team and a.alive and a.pos.distance_to(victim.pos) <= Data.REWARD_RADIUS:
				near.append(a)
		var last_hit = null
		if killer != null and killer.get("cls", "") == "hero" and int(killer.team) == reward_team:
			last_hit = killer
		# Gold: the hero who lands the last hit banks 100% of the bounty; when
		# an allied minion or turret secures the kill, 80% of the bounty is
		# split evenly between all enemy heroes within the reward radius.
		if last_hit != null:
			last_hit.gold += gold
			_add_ftext(victim.pos + Vector2(0.0, -20.0), "+%d" % gold, Data.GOLD, 0.75, 1)
		elif gold > 0 and near.size() > 0:
			var pool_gold: int = int(round(float(gold) * Data.PROXIMITY_GOLD_SHARE))
			var share_gold: int = maxi(1, int(round(float(pool_gold) / float(near.size()))))
			for a in near:
				a.gold += share_gold
				_add_ftext(a.pos + Vector2(0.0, -34.0), "+%d" % share_gold, Data.GOLD, 0.7, 1)
		# XP: shared evenly among all enemy heroes in the reward radius (the
		# last-hitting hero always counts as a recipient).
		var xp_recipients: Array = near.duplicate()
		if last_hit != null and not xp_recipients.has(last_hit):
			xp_recipients.append(last_hit)
		if xp_recipients.size() > 0:
			var share_xp: float = float(xp) / float(xp_recipients.size())
			for a in xp_recipients:
				_add_xp(a, share_xp)
		_add_fx({"type": "burst", "pos": victim.pos + Vector2(0.0, -5.0), "color": Data.TEAM_COLOR[victim.team].lightened(0.3), "t": 0.0, "dur": 0.3, "n": 7, "spd": 46.0, "seed": float(victim.id), "size": 1.5})
	elif victim.get("is_struct", false):
		_structure_died(victim, killer)


func _structure_died(s, killer) -> void:
	_update_vulnerability()
	var col: Color = Data.TEAM_COLOR[s.team]
	var big: float = 5.0 if s.cls == "core" else 4.0
	shake = maxf(shake, big)
	_add_fx({"type": "burst", "pos": s.pos + Vector2(0.0, -18.0), "color": col.lightened(0.25), "t": 0.0, "dur": 0.8, "n": 34, "spd": 110.0, "seed": float(s.id), "size": 2.5})
	_add_fx({"type": "burst", "pos": s.pos + Vector2(0.0, -18.0), "color": Data.GOLD, "t": 0.0, "dur": 0.6, "n": 16, "spd": 70.0, "seed": float(s.id) + 3.0, "size": 2.0})
	_add_fx({"type": "ring", "pos": s.pos, "color": col.lightened(0.3), "t": 0.0, "dur": 0.6, "r0": 10.0, "r1": 74.0, "w": 3.0})
	_add_fx({"type": "ring", "pos": s.pos, "color": Color(1.0, 0.95, 0.8), "t": 0.0, "dur": 0.4, "r0": 4.0, "r1": 46.0, "w": 2.0})
	if killer != null and killer.get("cls", "") == "hero" and killer.team != s.team:
		killer.gold += 150
		if killer.is_player:
			_add_ftext(s.pos + Vector2(0.0, -38.0), "+150", Data.GOLD, 1.1, 1)
		for a in heroes:
			if a.team == killer.team and a.alive:
				_add_xp(a, 90.0)
	if sfx != null:
		sfx.play("tower_fall", -6.0)
	if s.cls == "tower":
		var lane_txt: String = ""
		if int(s.lane) >= 0:
			lane_txt = " " + str(Data.LANE_NAMES[clampi(int(s.lane), 0, Data.LANE_NAMES.size() - 1)])
		_add_message("%s%s TOWER DESTROYED" % [Data.TEAM_NAMES[s.team], lane_txt], Data.TEAM_LIGHT[1 - s.team], 2.8)
		if int(s.tier) == Data.INNER_TIER and int(s.lane) >= 0:
			_add_message("SUPER MINIONS UNLOCKED - %s LANE" % str(Data.LANE_NAMES[clampi(int(s.lane), 0, Data.LANE_NAMES.size() - 1)]), Data.GOLD, 2.6)
	elif s.cls == "core":
		if winner < 0:
			winner = 1 - int(s.team)
			match_over_t = 0.0
			var p_team: int = int(player.team) if player != null else Data.BLUE
			var p_won: bool = winner == p_team
			_add_message("VICTORY - RED CORE DESTROYED" if p_won else "DEFEAT - BLUE CORE DESTROYED", Data.GOLD if p_won else Data.DANGER, 4.0)
			if sfx != null:
				sfx.play("victory" if p_won else "defeat", -5.0)


# ===========================================================================
# skill leveling (MLBB-style): 1 point per hero level, S1/S2 max 6, ult max 3
# with rank gates at hero levels 4 / 8 / 12. Bots and autoplay auto-spend.
# ===========================================================================
func _should_auto_level(h) -> bool:
	return (not bool(h.is_player)) or auto_level or debug_autoplay


func _ult_unlocked_ranks(level: int) -> int:
	var n: int = 0
	for lv in Data.ULT_LEVELS:
		if level >= int(lv):
			n += 1
	return n


func _can_upgrade_skill(h, k: int) -> bool:
	if h == null or int(h.skill_points) <= 0:
		return false
	if int(h.ranks[k]) >= int(Data.SKILL_MAX_RANKS[k]):
		return false
	if k == 2 and int(h.ranks[k]) >= _ult_unlocked_ranks(int(h.level)):
		return false
	return true


func _apply_upgrade(h, k: int) -> bool:
	if not _can_upgrade_skill(h, k):
		return false
	h.ranks[k] = int(h.ranks[k]) + 1
	h.skill_points = int(h.skill_points) - 1
	return true


## Spend every banked point following the hero's level_order plan; any point the
## plan cannot place (e.g. after manual ranks) falls through to the first
## learnable skill in plan order.
func _auto_level_hero(h) -> void:
	if h == null:
		return
	var order: Array = h.level_order
	var guard: int = 0
	while int(h.skill_points) > 0 and guard < 32:
		guard += 1
		var upto: int = mini(int(h.level), order.size())
		var desired := [0, 0, 0]
		for i in range(upto):
			desired[int(order[i])] += 1
		var picked: int = -1
		for i in range(upto):
			var k: int = int(order[i])
			if int(h.ranks[k]) < int(desired[k]) and _can_upgrade_skill(h, k):
				picked = k
				break
		if picked < 0:
			for i in range(order.size()):
				var k2: int = int(order[i])
				if _can_upgrade_skill(h, k2):
					picked = k2
					break
		if picked < 0 or not _apply_upgrade(h, picked):
			break


func _upgrade_denial(h, k: int) -> String:
	if int(h.ranks[k]) >= int(Data.SKILL_MAX_RANKS[k]):
		return "SKILL MAXED"
	if k == 2 and int(h.ranks[k]) >= _ult_unlocked_ranks(int(h.level)):
		var next_lv: int = int(Data.ULT_LEVELS[0])
		for lv in Data.ULT_LEVELS:
			if int(lv) > int(h.level):
				next_lv = int(lv)
				break
		return "ULTIMATE AT LV %d" % next_lv
	return "NO SKILL POINT"


func _upgrade_skill(k: int) -> bool:
	if state != State.PLAYING or player == null or not player.alive or debug_autoplay:
		return false
	if aim_skill >= 0:
		return false
	if _apply_upgrade(player, k):
		skill_up_flash[k] = 0.4
		var sk: Dictionary = Data.HEROES[player.kind].skills[k]
		_add_ftext(player.pos + Vector2(0.0, -34.0), "%s RANK %d" % [str(sk.name), int(player.ranks[k])], Data.GOLD, 0.95, 1)
		return true
	skill_flash[k] = 0.3
	_add_ftext(player.pos + Vector2(0.0, -34.0), _upgrade_denial(player, k), Data.UI_DIM, 0.85, 1)
	return false


## Battle spell: restore 30% HP, 45 s cooldown.
func _use_heal() -> void:
	if state != State.PLAYING or player == null or not player.alive or debug_autoplay:
		return
	if heal_cd > 0.0 or float(player.hp) >= float(player.max_hp):
		return
	player.hp = minf(float(player.max_hp), float(player.hp) + float(player.max_hp) * 0.3)
	heal_cd = 45.0
	_add_ftext(player.pos + Vector2(0.0, -34.0), "HEAL", Color(0.4, 1.0, 0.5), 0.9, 1)


func _toggle_auto_level() -> void:
	if state != State.PLAYING or player == null or debug_autoplay:
		return
	auto_level = not auto_level
	auto_flash = 0.3
	if auto_level:
		_auto_level_hero(player)
		_add_ftext(player.pos + Vector2(0.0, -34.0), "AUTO LEVEL ON", Data.GOLD, 0.9, 1)
	else:
		_add_ftext(player.pos + Vector2(0.0, -34.0), "AUTO LEVEL OFF", Data.UI_DIM, 0.9, 1)


func _add_xp(h, amount: float) -> void:
	if h == null or h.cls != "hero":
		return
	h.xp += amount
	while int(h.level) < Data.MAX_LEVEL and float(h.xp) >= Data.xp_needed(int(h.level)):
		h.xp -= Data.xp_needed(int(h.level))
		h.level += 1
		h.skill_points = int(h.skill_points) + 1
		var new_max: float = Data.hero_max_hp(h.kind, int(h.level)) + float(Data.hero_item_bonuses(h.items).hp)
		if h.alive:
			h.hp = minf(new_max, float(h.hp) + (new_max - float(h.max_hp)))
		h.max_hp = new_max
		_add_fx({"type": "ring", "pos": h.pos, "color": Data.GOLD, "t": 0.0, "dur": 0.55, "r0": 6.0, "r1": 32.0, "w": 2.0})
		_add_ftext(h.pos + Vector2(0.0, -50.0), "LEVEL UP", Data.GOLD, 1.2, 1)
		if h.is_player and sfx != null:
			sfx.play("level_up", -7.0)
		if _should_auto_level(h):
			_auto_level_hero(h)
	if int(h.level) >= Data.MAX_LEVEL:
		h.xp = minf(float(h.xp), Data.xp_needed(Data.MAX_LEVEL) - 1.0)


func _skill_dmg(h, k: int, sk: Dictionary) -> float:
	var base: float = Data.skill_rank_value(sk, "dmg", int(h.ranks[k]))
	var ib: Dictionary = Data.hero_item_bonuses(h.items)
	var mult: float = 1.0 + float(ib.skill)
	if float(h.get("warden_buff_t", 0.0)) > 0.0:
		mult *= 1.25
	return base * mult


func _cast_skill(h, k: int, dir: Vector2, tp: Vector2) -> bool:
	if h == null or not h.alive or float(h.get("stun_t", 0.0)) > 0.0:
		return false
	if int(h.ranks[k]) <= 0:
		return false
	if int(h.cd[k]) > 0.0:
		return false
	var sk: Dictionary = Data.HEROES[h.kind].skills[k]
	if dir.length() < 0.1:
		dir = Vector2(1.0, 0.0) if h.face_sign >= 0 else Vector2(-1.0, 0.0)
	dir = dir.normalized()
	h.facing = dir
	if dir.x > 0.1:
		h.face_sign = 1
	elif dir.x < -0.1:
		h.face_sign = -1
	var cdr: float = float(Data.hero_item_bonuses(h.items).cdr) + (0.25 if float(h.get("blue_buff_t", 0.0)) > 0.0 else 0.0)
	h.cd[k] = maxf(1.2, float(sk.cd) * (1.0 - minf(0.55, cdr)))
	h.cast_anim_t = 0.28
	h.recall_t = 0.0
	if h.is_player and sfx != null:
		sfx.play("ult" if k == 2 else "skill", -7.0 if k == 2 else -8.5)
	if int(h.get("in_bush", -1)) >= 0:
		h.bush_reveal_t = 1.5
	var stype: String = sk.type
	var col: Color = sk.color
	var dmg: float = _skill_dmg(h, k, sk)
	if stype == "line":
		var muzzle: Vector2 = h.pos + Vector2(0.0, -8.0) + dir * 7.0
		projectiles.append({
			"id": _next_id(), "team": h.team, "src": h, "target": null, "pos": muzzle, "dir": dir,
			"speed": float(sk.speed), "dmg": dmg, "kind": "skill_line", "homing": false, "life": 2.0,
			"range": float(sk.range), "range_left": float(sk.range), "radius": float(sk.width) * 0.5, "pierce": bool(sk.pierce),
			"hit": {}, "color": col, "core": sk.get("core", Color(1, 1, 1)), "dead": false, "is_basic": false,
			"trail": [], "struct_mult": 1.0,
		})
		_add_fx({"type": "flash", "pos": muzzle, "color": sk.get("core", Color(1, 1, 1)), "t": 0.0, "dur": 0.14, "r": 11.0})
		_add_fx({"type": "cast", "pos": h.pos + Vector2(0.0, -6.0), "color": col, "t": 0.0, "dur": 0.22})
	elif stype == "slash":
		var reach: float = float(sk.range) + float(h.radius)
		var arc: float = deg_to_rad(float(sk.arc))
		for lst in [heroes, minions, camps]:
			for e in lst:
				if e.team == h.team or not e.alive or (e.cls == "hero" and not is_hero_visible_to(e, int(h.team))):
					continue
				var dv: Vector2 = e.pos - h.pos
				var d: float = dv.length()
				if d - float(e.radius) <= reach:
					var ang: float = absf(dir.angle_to(dv.normalized())) if d > 0.5 else 0.0
					if ang <= arc * 0.5:
						var was_marked: bool = float(e.get("mark_t", 0.0)) > 0.0 and int(e.get("mark_by", -1)) == int(h.team)
						_deal_damage(h, e, dmg, "skill", false)
						_add_fx({"type": "hit", "pos": e.pos + Vector2(0.0, -8.0), "color": col, "t": 0.0, "dur": 0.16, "size": 1.2})
						if e.alive:
							if float(sk.get("stun_marked", 0.0)) > 0.0 and was_marked:
								e.stun_t = maxf(float(e.get("stun_t", 0.0)), float(sk.stun_marked))
								_add_ftext(e.pos + Vector2(0.0, -34.0), "STUNNED!", Color(1.0, 0.9, 0.35), 0.9, 1)
							if float(sk.get("displace_side", 0.0)) > 0.0:
								var perp: Vector2 = Vector2(-dir.y, dir.x)
								var side_s: float = 1.0 if dv.dot(perp) >= 0.0 else -1.0
								_move_entity(e, perp * side_s * float(sk.displace_side))
							if bool(sk.get("marks", false)):
								_apply_abyss_mark(h, e)
		_add_fx({"type": "slash", "pos": h.pos + Vector2(0.0, -6.0), "dir": dir, "color": col, "t": 0.0, "dur": 0.28, "range": reach, "arc": float(sk.arc)})
		_add_fx({"type": "flash", "pos": h.pos + dir * 18.0 + Vector2(0.0, -6.0), "color": Color(1.0, 0.95, 0.75), "t": 0.0, "dur": 0.18, "r": 16.0})
		shake = maxf(shake, 1.0)
	elif stype == "dash":
		var max_len: float = float(sk.range)
		var end_p: Vector2 = h.pos
		var step_len: float = 4.0
		var dist: float = 0.0
		# Allow dashing over thin jungle stone walls onto a valid walkable landing spot
		while dist + step_len <= max_len:
			var probe: Vector2 = h.pos + dir * (dist + step_len)
			if probe.x < Data.WALK_X_MIN + float(h.radius) or probe.x > Data.WALK_X_MAX - float(h.radius):
				break
			if probe.y < Data.WALK_Y_MIN + float(h.radius) or probe.y > Data.WALK_Y_MAX - float(h.radius):
				break
			dist += step_len
			if _is_walkable(probe, float(h.radius)):
				end_p = probe
		var from_p: Vector2 = h.pos
		var width: float = float(sk.width) * 0.5
		# damage every enemy along the dash corridor
		var seg: Vector2 = end_p - from_p
		var seg_len: float = seg.length()
		var dash_reset := false
		for lst in [heroes, minions, camps]:
			for e in lst:
				if e.team == h.team or not e.alive or (e.cls == "hero" and not is_hero_visible_to(e, int(h.team))):
					continue
				var t: float = 0.0
				if seg_len > 0.5:
					t = clampf((e.pos - from_p).dot(seg) / (seg_len * seg_len), 0.0, 1.0)
				var closest: Vector2 = from_p + seg * t
				if closest.distance_to(e.pos) <= width + float(e.radius) + 2.0:
					var was_marked: bool = float(e.get("mark_t", 0.0)) > 0.0 and int(e.get("mark_by", -1)) == int(h.team)
					_deal_damage(h, e, dmg, "skill", false)
					_add_fx({"type": "hit", "pos": e.pos + Vector2(0.0, -8.0), "color": col, "t": 0.0, "dur": 0.16, "size": 1.1})
					if bool(sk.get("reset_on_marked", false)) and was_marked:
						e.mark_t = 0.0
						e.mark_by = -1
						dash_reset = true
		if dash_reset:
			h.cd[k] = 0.0
			_add_ftext(end_p + Vector2(0.0, -38.0), "RESET!", Color(0.32, 0.92, 1.0), 0.9, 1)
		h.pos = end_p
		var trail_col: Color = col
		for i in range(5):
			var f: float = float(i) / 4.0
			_add_fx({"type": "ghost", "pos": from_p.lerp(end_p, f), "color": trail_col, "t": 0.0, "dur": 0.26 + (1.0 - f) * 0.1, "kind": h.kind, "face_sign": h.face_sign, "alpha": 0.55 * f + 0.1})
		_add_fx({"type": "ring", "pos": end_p, "color": trail_col, "t": 0.0, "dur": 0.3, "r0": 4.0, "r1": 26.0, "w": 2.0})
		if sk.has("shield_ranks"):
			var sh: float = Data.skill_rank_value(sk, "shield", int(h.ranks[k]))
			h.shield = maxf(float(h.shield), sh)
			h.shield_t = float(sk.shield_time)
			_add_fx({"type": "ring", "pos": h.pos, "color": Data.SHIELD, "t": 0.0, "dur": 0.45, "r0": 8.0, "r1": 28.0, "w": 2.0})
			_add_ftext(h.pos + Vector2(0.0, -32.0), "SHIELD", Data.SHIELD, 0.8, 1)
		shake = maxf(shake, 1.2)
	elif stype == "aoe" or stype == "self_aoe":
		var zpos: Vector2 = h.pos
		if stype == "aoe":
			var off: Vector2 = tp - h.pos
			var maxr: float = float(sk.range)
			if off.length() > maxr:
				off = off.normalized() * maxr
			zpos = h.pos + off
			if not _is_walkable(zpos, 4.0):
				zpos = h.pos + dir * maxr * 0.6
		zones.append({
			"pos": zpos, "radius": float(sk.radius), "delay": float(sk.delay), "t": 0.0, "dmg": dmg,
			"slow": float(sk.get("slow", 0.0)), "slow_time": float(sk.get("slow_time", 0.0)), "color": col,
			"team": h.team, "src": h, "done": false,
		})
		_add_fx({"type": "cast", "pos": h.pos + Vector2(0.0, -6.0), "color": col, "t": 0.0, "dur": 0.24})
	elif stype == "heal":
		var amount: float = Data.skill_rank_value(sk, "heal", int(h.ranks[k]))
		var rad: float = float(sk.radius)
		for a in heroes:
			if a.team != h.team or not a.alive:
				continue
			if a == h or a.pos.distance_to(h.pos) <= rad:
				var heal_amt: float = amount if a == h else amount * 0.65
				var before: float = a.hp
				a.hp = minf(float(a.max_hp), float(a.hp) + heal_amt)
				var gained: int = int(round(float(a.hp) - float(before)))
				if gained > 0:
					_add_ftext(a.pos + Vector2(0.0, -32.0), "+%d" % gained, Data.HEAL, 0.9, 1)
		_add_fx({"type": "ring", "pos": h.pos, "color": col, "t": 0.0, "dur": 0.5, "r0": 10.0, "r1": rad, "w": 3.0})
		_add_fx({"type": "burst", "pos": h.pos + Vector2(0.0, -6.0), "color": Data.HEAL, "t": 0.0, "dur": 0.6, "n": 14, "spd": 34.0, "seed": float(h.id) + 1.0, "size": 2.0, "up": true})
	else:
		return false
	return true


# ===========================================================================
# bot AI
# ===========================================================================
## Team lane waypoint route (blue base -> red base for either team's own route).
func _route_for(team: int, lane: int) -> Array:
	var ln: int = clampi(lane, 0, Data.LANE_COUNT - 1)
	if int(team) == Data.BLUE:
		return routes_blue[ln] if ln < routes_blue.size() else []
	return routes_red[ln] if ln < routes_red.size() else []


## Closest point on polyline `route` to `p`: arclength progress `s`, point,
## unit tangent `dir` along the polyline, segment index and distance.
func _route_info(route: Array, p: Vector2) -> Dictionary:
	var best_d := 1e18
	var best := {"s": 0.0, "point": p, "dir": Vector2.RIGHT, "total": 0.0, "index": 0, "dist": 1e9}
	var acc := 0.0
	for i in range(route.size() - 1):
		var a: Vector2 = route[i]
		var b: Vector2 = route[i + 1]
		var ab: Vector2 = b - a
		var seg_len: float = ab.length()
		if seg_len < 0.0001:
			continue
		var t: float = clampf((p - a).dot(ab) / (seg_len * seg_len), 0.0, 1.0)
		var q: Vector2 = a + ab * t
		var d2: float = p.distance_squared_to(q)
		if d2 < best_d:
			best_d = d2
			best = {"s": acc + seg_len * t, "point": q, "dir": ab / seg_len, "total": acc + seg_len, "index": i, "dist": sqrt(d2)}
		acc += seg_len
	best["total"] = acc
	return best


func _route_point_at(route: Array, s: float) -> Vector2:
	if route.is_empty():
		return Vector2.ZERO
	if route.size() == 1:
		return route[0]
	var rem: float = maxf(0.0, s)
	for i in range(route.size() - 1):
		var a: Vector2 = route[i]
		var b: Vector2 = route[i + 1]
		var seg_len: float = a.distance_to(b)
		if rem <= seg_len or i == route.size() - 2:
			return a.lerp(b, clampf(rem / maxf(0.0001, seg_len), 0.0, 1.0))
		rem -= seg_len
	return route[route.size() - 1]


## True when a unit of radius `r` can walk the straight segment a -> b.
func _clear_line(a: Vector2, b: Vector2, r: float, step: float = 14.0) -> bool:
	var d: float = a.distance_to(b)
	if d > 520.0:
		return false
	var n: int = maxi(1, int(ceil(d / step)))
	for i in range(1, n + 1):
		if not _is_walkable(a.lerp(b, float(i) / float(n)), r):
			return false
	return true


## Forward-most living structure of `team` in `lane` (lowest surviving tower
## tier). With lane < 0 scans every lane. Returns the core if only it remains.
func _own_front_structure(team: int, lane: int = -1):
	var best = null
	for s in structures:
		if not s.alive or int(s.team) != team:
			continue
		if lane >= 0 and (s.cls != "tower" or int(s.lane) != lane):
			continue
		if best == null:
			best = s
		elif s.cls == "tower" and best.cls == "tower":
			if int(s.tier) < int(best.tier):
				best = s
		elif s.cls == "tower" and best.cls == "core":
			best = s
		elif s.cls == "core" and best.cls == "tower" and lane < 0:
			pass
	return best


## Next enemy structure to push in `lane`: the lowest surviving (and therefore
## vulnerable) tower tier, or the core once the lane is cleared and exposed.
func _enemy_front_structure(team: int, lane: int = -1):
	var best = null
	for s in structures:
		if not s.alive or int(s.team) == team or not s.vulnerable:
			continue
		if s.cls != "tower":
			continue
		if lane >= 0 and int(s.lane) != lane:
			continue
		if best == null or int(s.tier) < int(best.tier):
			best = s
	if best != null:
		return best
	if lane >= 0:
		for s in structures:
			if s.alive and int(s.team) != team and s.vulnerable and s.cls == "core":
				return s
	return null


func _tower_threat(h, at_pos = null):
	var p: Vector2 = h.pos if at_pos == null else at_pos
	for s in structures:
		if s.alive and s.team != h.team and s.pos.distance_to(p) <= float(s.range) + float(h.radius) + 1.0:
			return s
	return null


func _allied_minion_in_range(s, team: int, extra: float = 0.0) -> bool:
	for m in minions:
		if m.alive and m.team == team and m.pos.distance_to(s.pos) <= float(s.range) + extra:
			return true
	return false


func _nearest_enemy(pos: Vector2, team: int, max_range: float, heroes_only: bool = false):
	var best = null
	var best_d: float = max_range
	for e in heroes:
		if e.team == team or not e.alive or not is_hero_visible_to(e, team):
			continue
		var d: float = e.pos.distance_to(pos)
		if d < best_d:
			best = e
			best_d = d
	if not heroes_only:
		for m in minions:
			if m.team == team or not m.alive:
				continue
			var d: float = m.pos.distance_to(pos)
			if d < best_d:
				best = m
				best_d = d
	return best


func _bot_escape_dir(h, threat_pos: Vector2, flee_point = null) -> Vector2:
	var away: Vector2 = h.pos - threat_pos
	var base: Vector2 = h.fountain if flee_point == null else flee_point
	var to_base: Vector2 = base - h.pos
	var combined := Vector2.ZERO
	if away.length() > 0.5:
		combined += away.normalized() * 0.65
	if to_base.length() > 0.5:
		combined += to_base.normalized() * 0.85
	if combined.length() < 0.1:
		combined = Vector2.RIGHT if h.team == Data.BLUE else Vector2.LEFT
	combined = combined.normalized()
	for ang in [0.0, 30.0, -30.0, 60.0, -60.0, 95.0, -95.0, 140.0, -140.0]:
		var cand: Vector2 = combined.rotated(deg_to_rad(float(ang)))
		if _is_walkable(h.pos + cand * 14.0, float(h.radius)):
			return cand
	return combined


func _bot_bypass(h, want_dir: Vector2) -> Vector2:
	# If a structure sits on the straight line to the desired direction,
	# steer toward the tangent point around it.
	for s in structures:
		if not s.alive:
			continue
		var min_d: float = STRUCT_BODY_R + float(h.radius) + 8.0
		var rel: Vector2 = s.pos - h.pos
		var proj: float = rel.dot(want_dir)
		if proj <= 0.0 or proj > 120.0:
			continue
		var lateral: Vector2 = rel - want_dir * proj
		if lateral.length() >= min_d + 2.0:
			continue
		var from_c: Vector2 = h.pos - s.pos
		var n: Vector2 = from_c.normalized() if from_c.length() > 0.5 else -want_dir
		var best := Vector2.ZERO
		var best_score := -2.0
		for ang in [1.2, -1.2]:
			var bp: Vector2 = s.pos + n.rotated(float(ang)) * (min_d + 6.0)
			var dirb: Vector2 = bp - h.pos
			if dirb.length() < 1.0:
				continue
			dirb = dirb.normalized()
			if not _is_walkable(h.pos + dirb * 14.0, float(h.radius)):
				continue
			var score: float = dirb.dot(want_dir)
			if score > best_score:
				best_score = score
				best = dirb
		if best != Vector2.ZERO:
			return best
	return want_dir


## Steering direction for a bot toward `goal`: straight when the way is clear
## (short steps or same river bank), otherwise along the team's lane route so
## bots cross the three stone bridges instead of walking into water.
func _bot_route_dir(h, goal: Vector2) -> Vector2:
	var to_goal: Vector2 = goal - h.pos
	var dist: float = to_goal.length()
	if dist < 1.0:
		return Vector2.ZERO
	var direct: Vector2 = to_goal / dist
	if dist <= 90.0 or _clear_line(h.pos, goal, float(h.radius)):
		return direct
	var rt: Array = _route_for(int(h.team), int(h.lane))
	if rt.size() < 2:
		return direct
	var me: Dictionary = _route_info(rt, h.pos)
	var gl: Dictionary = _route_info(rt, goal)
	var s_me: float = float(me.s)
	var s_gl: float = float(gl.s)
	var want_s: float = s_gl
	if s_gl > s_me + 4.0:
		want_s = minf(s_gl, s_me + 60.0)
	elif s_gl < s_me - 4.0:
		want_s = maxf(s_gl, s_me - 60.0)
	var wp: Vector2 = _route_point_at(rt, want_s)
	var d2: Vector2 = wp - h.pos
	if d2.length() < 2.0:
		return direct
	return d2.normalized()


func _bot_safe_step(h, want: Vector2) -> Vector2:
	if want.length() < 0.05:
		return Vector2.ZERO
	var d: Vector2 = _bot_bypass(h, want.normalized())
	# steer back onto our lane when drifting into the grass while pushing forward
	var lane: int = clampi(int(h.lane), 0, 2)
	var info: Dictionary = _nearest_lane_info(h.pos, lane)
	var fwd: Vector2 = info.dir if int(h.team) == Data.BLUE else -info.dir
	if d.dot(fwd) > -0.1 and float(info.dist) > 46.0:
		var probe: Dictionary = _nearest_lane_info(h.pos + d * 12.0, lane)
		if float(probe.dist) > 48.0:
			var back: Vector2 = info.point - h.pos
			if back.length() > 1.0:
				var blended: Vector2 = (d * 0.65 + back.normalized() * 0.6).normalized()
				if _is_walkable(h.pos + blended * 12.0, float(h.radius)):
					d = blended
	if _is_walkable(h.pos + d * 12.0, float(h.radius)):
		return d
	for ang in [30.0, -30.0, 60.0, -60.0, 95.0, -95.0, 140.0, -140.0]:
		var cand: Vector2 = d.rotated(deg_to_rad(float(ang)))
		if _is_walkable(h.pos + cand * 12.0, float(h.radius)):
			return cand
	return Vector2.ZERO


func _all_enemy_heroes_dead(team: int) -> bool:
	for h in heroes:
		if h.team != team and h.alive:
			return false
	return true


func _heroes_alive(team: int) -> int:
	var n := 0
	for h in heroes:
		if h.team == team and h.alive:
			n += 1
	return n


func _bot_can_siege(h, s) -> bool:
	var hp_frac: float = float(h.hp) / float(h.max_hp)
	if hp_frac < 0.36:
		return false
	if _allied_minion_in_range(s, h.team, 4.0):
		return true
	# ace window: all enemy heroes are down, dive the structure while it lasts
	if _all_enemy_heroes_dead(h.team) and hp_frac > 0.5:
		return true
	# execute a nearly-fallen structure even if the wave just died
	if float(s.hp) / float(s.max_hp) < 0.22 and hp_frac > 0.5:
		return true
	return false


func _bot_siege_pos(h, e) -> Vector2:
	# Stand on the lane at attack reach on our own side of the structure.
	var ln: int = int(h.lane) if e.cls == "tower" else -1
	var ld: Vector2 = _nearest_lane_dir(e.pos, ln)
	var toward: Vector2 = -ld if int(h.team) == Data.BLUE else ld
	if e.cls == "core":
		# lanes converge on the core: approach from our own base side
		var to_own: Vector2 = h.fountain - e.pos
		if to_own.length() > 1.0:
			toward = to_own.normalized()
	var reach: float = Data.hero_reach(h.kind)
	var pos: Vector2 = e.pos + toward * (reach + 15.0)
	if not _is_walkable(pos, float(h.radius)):
		var alt: Vector2 = e.pos + toward * (reach + 3.0)
		if _is_walkable(alt, float(h.radius)):
			pos = alt
	return pos


func _bot_lane_target(h, can_siege_front: bool, front) -> Vector2:
	# 1) when a siege is on and the structure is close, take position on it
	if front != null and can_siege_front and h.pos.distance_to(front.pos) <= float(front.range) + 130.0:
		return _bot_siege_pos(h, front)
	# 2) farm nearby enemy minions (same lane, or any minion close by)
	var mn = null
	var mn_d := 235.0
	for m in minions:
		if m.team == h.team or not m.alive:
			continue
		var d: float = m.pos.distance_to(h.pos)
		if int(m.lane) != int(h.lane) and int(m.lane) >= 0 and d > 120.0:
			continue
		if d < mn_d:
			mn = m
			mn_d = d
	if mn != null:
		return mn.pos
	# 3) advance to the next vulnerable enemy structure in our lane
	var e = front
	if e == null:
		# nothing left to siege in this lane (should only happen at match end)
		var fwd: Vector2 = Vector2(1.0, -1.0) if h.team == Data.BLUE else Vector2(-1.0, 1.0)
		return h.pos + fwd.normalized() * 80.0
	if can_siege_front:
		return _bot_siege_pos(h, e)
	var ln: int = int(h.lane) if e.cls == "tower" else -1
	var ld: Vector2 = _nearest_lane_dir(e.pos, ln)
	var toward: Vector2 = -ld if int(h.team) == Data.BLUE else ld
	if e.cls == "core":
		var to_own: Vector2 = h.fountain - e.pos
		if to_own.length() > 1.0:
			toward = to_own.normalized()
	var pos: Vector2 = e.pos + toward * (float(e.range) + 34.0)
	# low hp without a wave: wait just ahead of our own front structure
	if float(h.hp) / float(h.max_hp) < 0.55:
		var own = _own_front_structure(int(h.team), int(h.lane))
		if own != null and own.cls == "tower":
			pos = own.pos + toward * 40.0
		elif own != null:
			pos = own.pos + toward * 100.0
	return pos


func _bot_use_skills(h, foe) -> bool:
	var kind: String = h.kind
	var skills: Array = Data.HEROES[kind].skills
	var d: float = foe.pos.distance_to(h.pos)
	var dir: Vector2 = (foe.pos - h.pos) / maxf(d, 0.01)
	var hp_frac: float = float(h.hp) / float(h.max_hp)
	for k in range(3):
		if int(h.ranks[k]) <= 0:
			continue
		if int(h.cd[k]) > 0:
			continue
		var sk: Dictionary = skills[k]
		var stype: String = sk.type
		if stype == "line":
			if d <= float(sk.range) * 0.88 + 8.0:
				if _cast_skill(h, k, dir, h.pos + dir * float(sk.range)):
					return true
		elif stype == "slash":
			if d <= float(sk.range) + float(foe.radius) + 2.0:
				if _cast_skill(h, k, dir, h.pos + dir * float(sk.range)):
					return true
		elif stype == "dash":
			if d > 24.0 and d <= float(sk.range) + float(foe.radius) + 16.0:
				if _cast_skill(h, k, dir, h.pos + dir * float(sk.range)):
					return true
			elif d <= 24.0 and float(foe.hp) / float(foe.max_hp) < hp_frac:
				# dash through the foe for damage
				if _cast_skill(h, k, dir, h.pos + dir * float(sk.range)):
					return true
		elif stype == "aoe":
			if d <= float(sk.range) + float(sk.radius) * 0.35:
				var tp: Vector2 = foe.pos + foe.get("facing", Vector2.ZERO) * minf(26.0, d * 0.3)
				if _cast_skill(h, k, dir, tp):
					return true
		elif stype == "self_aoe":
			if d <= float(sk.radius) * 0.82 + float(foe.radius):
				if _cast_skill(h, k, dir, h.pos):
					return true
		elif stype == "heal":
			if hp_frac < 0.66:
				if _cast_skill(h, k, dir, h.pos):
					return true
	return false


func _bot_control(h, dt: float) -> void:
	if h.ai_skill_wait > 0.0:
		h.ai_skill_wait = maxf(0.0, float(h.ai_skill_wait) - dt)
	var hp_frac: float = float(h.hp) / float(h.max_hp)
	var to_fount: Vector2 = h.fountain - h.pos
	var fdist: float = to_fount.length()
	var near_fount: bool = fdist <= Data.FOUNTAIN_RADIUS - 10.0
	h.move = Vector2.ZERO
	h.attack_pref = 0

	if h.ai_state == "retreat":
		if near_fount and hp_frac < 0.93:
			h.target_mode = 0
			return
		if hp_frac >= 0.85 or near_fount:
			h.ai_state = "lane"
	else:
		if hp_frac < float(h.retreat_at) and not near_fount:
			h.ai_state = "retreat"
			h.target_mode = 0

	if h.ai_state == "retreat":
		h.target_mode = 0
		var chaser = _nearest_enemy(h.pos, h.team, 150.0, true)
		var threat_p: Vector2 = chaser.pos if chaser != null else h.pos - to_fount.normalized() * 40.0
		# panic buttons while fleeing
		if h.ai_skill_wait <= 0.0:
			if h.kind == "tide" and int(h.ranks[2]) > 0 and int(h.cd[2]) == 0 and hp_frac < 0.6 and chaser != null:
				if _cast_skill(h, 2, to_fount.normalized(), h.pos):
					h.ai_skill_wait = 0.4
			if chaser != null and chaser.pos.distance_to(h.pos) < 95.0 and hp_frac < 0.24 and int(h.ranks[1]) > 0 and int(h.cd[1]) == 0:
				if _cast_skill(h, 1, to_fount.normalized(), h.pos + to_fount.normalized() * 80.0):
					h.ai_skill_wait = 0.4
		var edir: Vector2 = _bot_escape_dir(h, threat_p)
		# When the fountain lies across the river, retreat along our lane route
		# (over the nearest bridge) instead of running into the water bank.
		if not _clear_line(h.pos, h.fountain, float(h.radius)):
			var rdir: Vector2 = _bot_route_dir(h, h.fountain)
			if rdir != Vector2.ZERO:
				edir = rdir
		h.move = _bot_safe_step(h, edir)
		return

	var front = _enemy_front_structure(h.team, int(h.lane))
	if front == null:
		# Fall back to the other lane if our lane has nothing left to push.
		var alt_lane: int = Data.LANE_BOT if int(h.lane) == Data.LANE_TOP else Data.LANE_TOP
		front = _enemy_front_structure(h.team, alt_lane)
	var can_siege: bool = front != null and _bot_can_siege(h, front)
	var reach: float = Data.hero_reach(h.kind)
	var front_d: float = front.pos.distance_to(h.pos) - float(front.radius) if front != null else 9999.0
	var front_in_reach: bool = front != null and front_d <= reach + 2.0
	var front_low: bool = front != null and float(front.hp) / float(front.max_hp) < 0.28

	# tower safety: never linger under an enemy structure we cannot siege
	var ts = _tower_threat(h)
	if ts != null and not _bot_can_siege(h, ts):
		h.target_mode = 0
		var back: Vector2 = _bot_escape_dir(h, ts.pos)
		h.move = _bot_safe_step(h, back)
		return

	# fight decision
	var foe = _nearest_enemy(h.pos, h.team, 230.0, true)
	if foe != null:
		var d: float = foe.pos.distance_to(h.pos)
		# do not chase enemy heroes across the river or through impassable water
		if d > 90.0 and not _clear_line(h.pos, foe.pos, float(h.radius)):
			foe = null
	if foe != null:
		var d: float = foe.pos.distance_to(h.pos)
		var foe_frac: float = float(foe.hp) / float(foe.max_hp)
		var foe_under_tower = false
		for s in structures:
			if not s.alive or int(s.team) != int(foe.team):
				continue
			if s.pos.distance_to(foe.pos) <= float(s.range) + float(foe.radius) + 4.0 and s.pos.distance_to(h.pos) <= float(s.range) + 70.0 and not _bot_can_siege(h, s):
				foe_under_tower = true
		var ally_near := 0
		for a in heroes:
			if a != h and a.team == h.team and a.alive and a.pos.distance_to(h.pos) <= 130.0:
				ally_near += 1
		var nearby_foe_minion = _nearest_enemy(h.pos, h.team, 120.0, false)
		var has_minion_help: bool = nearby_foe_minion != null and nearby_foe_minion.cls == "minion"
		var numbers_up: bool = _heroes_alive(h.team) > _heroes_alive(1 - h.team)
		var engage_d: float = float(h.engage)
		var want_fight: bool = (d <= engage_d + float(foe.radius) + 14.0) and not foe_under_tower
		if want_fight and hp_frac < foe_frac - 0.22 and ally_near == 0 and not has_minion_help and foe_frac > 0.55:
			want_fight = false
		# with an extra hero on our side, commit a little further
		if want_fight and numbers_up and d <= engage_d + float(foe.radius) + 34.0:
			want_fight = true
		# finish a nearly-fallen structure instead of chasing a distant foe
		if want_fight and can_siege and front_in_reach and front_low and hp_frac > 0.4 and d > reach * 0.75:
			want_fight = false
		if want_fight:
			h.target_mode = 1
			h.attack_pref = 1
			if h.ai_skill_wait <= 0.0:
				if _bot_use_skills(h, foe):
					h.ai_skill_wait = 0.36
			var dirf: Vector2 = (foe.pos - h.pos) / maxf(d, 0.01)
			if h.kind == "ember":
				if d > reach * 0.72:
					h.move = _bot_safe_step(h, dirf)
			else:
				# ranged: keep a comfortable distance and kite
				if d < 34.0:
					h.move = _bot_safe_step(h, -dirf)
				elif d > engage_d * 0.92:
					h.move = _bot_safe_step(h, dirf)
				else:
					# drift toward lane centre for a cleaner shot
					var side: Vector2 = Vector2(-dirf.y, dirf.x)
					if _dist_to_lane(h.pos + side * 20.0, int(h.lane)) > _dist_to_lane(h.pos - side * 20.0, int(h.lane)):
						side = -side
					h.move = _bot_safe_step(h, side * 0.5)
			return

	h.target_mode = 0
	if can_siege:
		h.attack_pref = 2
	# out-of-combat heal when available
	if h.ai_skill_wait <= 0.0 and h.kind == "tide" and int(h.ranks[2]) > 0 and int(h.cd[2]) == 0 and hp_frac < 0.7 and (foe == null or foe.pos.distance_to(h.pos) > 150.0):
		if _cast_skill(h, 2, Vector2.RIGHT, h.pos):
			h.ai_skill_wait = 0.5
	# Objective rotation: contest Ancient Warden or nearby buff camp when healthy
	if hp_frac > 0.60 and foe == null and not can_siege:
		var obj_camp = null
		var obj_d: float = 1e9
		for c in camps:
			if not c.alive:
				continue
			var dc: float = c.pos.distance_to(h.pos)
			if bool(c.is_boss) and dc < 320.0:
				obj_camp = c
				break
			elif not bool(c.is_boss) and dc < 170.0 and dc < obj_d:
				var has_b: bool = (c.kind == "blue" and float(h.get("blue_buff_t", 0.0)) > 0.0) or (c.kind == "red" and float(h.get("red_buff_t", 0.0)) > 0.0)
				if not has_b:
					obj_camp = c
					obj_d = dc
		if obj_camp != null:
			var d_obj: float = obj_camp.pos.distance_to(h.pos) - float(obj_camp.radius)
			if d_obj <= reach - 4.0:
				h.move = Vector2.ZERO
				if h.ai_skill_wait <= 0.0 and _bot_use_skills(h, obj_camp):
					h.ai_skill_wait = 0.75
			else:
				h.move = _bot_safe_step(h, (obj_camp.pos - h.pos).normalized())
			return
	var tgt: Vector2 = _bot_lane_target(h, can_siege, front)
	var dv: Vector2 = tgt - h.pos
	if dv.length() > 3.0:
		var mag: float = clampf(dv.length() / 34.0, 0.4, 1.0)
		var nav: Vector2 = _bot_route_dir(h, tgt)
		h.move = _bot_safe_step(h, nav * mag)


# ===========================================================================
# drawing
# ===========================================================================
func _draw() -> void:
	Render.draw_world(self, self)


# ===========================================================================
# Quick-buy item shop & neutral jungle / boss objectives
# ===========================================================================
func _buy_next_item(h) -> bool:
	if h == null or not h.alive:
		return false
	var id: String = Data.next_build_item(h.kind, h.items)
	if id == "" or not Data.ITEMS.has(id):
		return false
	var it: Dictionary = Data.ITEMS[id]
	var cost: int = int(it.cost)
	if int(h.gold) < cost:
		return false
	h.gold = int(h.gold) - cost
	h.items.append(id)
	var hp_add: float = float(it.hp)
	if hp_add > 0.0:
		h.max_hp = float(h.max_hp) + hp_add
		h.hp = minf(float(h.max_hp), float(h.hp) + hp_add)
	if h.is_player:
		quick_buy_flash = 0.35
		_add_ftext(h.pos + Vector2(0.0, -44.0), "+%s!" % str(it.short), it.color, 1.15, 1)
		_add_fx({"type": "ring", "pos": h.pos, "color": it.color, "t": 0.0, "dur": 0.45, "r0": 6.0, "r1": 30.0, "w": 2.0})
		if sfx != null:
			sfx.play("buy", -7.0)
	return true


func _init_camps() -> void:
	camps.clear()
	for i in range(Data.CAMP_SITES.size()):
		var kind: String = str(Data.CAMP_COLORS[i % Data.CAMP_COLORS.size()])
		var home: Vector2 = Data.CAMP_SITES[i]
		var td: Dictionary = Data.JUNGLE_TYPES[kind]
		camps.append({
			"id": _next_id(), "cls": "camp", "kind": kind, "name": str(td.name),
			"team": Data.NEUTRAL_TEAM, "home": home, "pos": home, "radius": float(td.radius),
			"hp": float(td.hp), "max_hp": float(td.hp), "dmg": float(td.dmg),
			"reach": float(td.reach), "rate": float(td.rate), "speed": float(td.speed),
			"alive": false, "respawn_t": Data.CAMP_FIRST_SPAWN, "atk_cd": 0.5,
			"target": null, "hit_flash_t": 0.0, "slow_t": 0.0, "slow_amt": 0.0,
			"stun_t": 0.0, "mark_t": 0.0, "mark_by": -1, "anim_t": float(i) * 0.7,
			"is_boss": false,
		})
	for bp in Data.BOSS_PITS:
		var btd: Dictionary = Data.JUNGLE_TYPES["boss"]
		camps.append({
			"id": _next_id(), "cls": "camp", "kind": "boss", "name": str(btd.name),
			"team": Data.NEUTRAL_TEAM, "home": bp, "pos": bp, "radius": float(btd.radius),
			"hp": float(btd.hp), "max_hp": float(btd.hp), "dmg": float(btd.dmg),
			"reach": float(btd.reach), "rate": float(btd.rate), "speed": float(btd.speed),
			"alive": false, "respawn_t": Data.BOSS_FIRST_SPAWN, "atk_cd": 0.6,
			"target": null, "hit_flash_t": 0.0, "slow_t": 0.0, "slow_amt": 0.0,
			"stun_t": 0.0, "mark_t": 0.0, "mark_by": -1, "anim_t": 0.0,
			"is_boss": true,
		})


func _spawn_camp(c: Dictionary) -> void:
	var td: Dictionary = Data.JUNGLE_TYPES[c.kind]
	var mins: float = maxf(0.0, time) / 60.0
	var max_hp: float = float(td.hp) + float(td.hp_min) * mins
	c.max_hp = max_hp
	c.hp = max_hp
	c.dmg = float(td.dmg) + float(td.dmg_min) * mins
	c.pos = c.home
	c.alive = true
	c.target = null
	c.atk_cd = 0.5
	c.hit_flash_t = 0.0
	c.stun_t = 0.0
	c.slow_t = 0.0
	c.slow_amt = 0.0
	_add_fx({"type": "ring", "pos": c.home, "color": td.color, "t": 0.0, "dur": 0.5, "r0": 4.0, "r1": float(c.radius) + 16.0, "w": 2.0})
	if bool(c.is_boss):
		_add_message("THE ANCIENT WARDEN HAS AWAKENED!", Data.GOLD, 3.0)


func _update_camps(dt: float) -> void:
	for c in camps:
		c.anim_t = float(c.anim_t) + dt
		if float(c.hit_flash_t) > 0.0:
			c.hit_flash_t = maxf(0.0, float(c.hit_flash_t) - dt)
		if float(c.stun_t) > 0.0:
			c.stun_t = maxf(0.0, float(c.stun_t) - dt)
		if float(c.slow_t) > 0.0:
			c.slow_t = maxf(0.0, float(c.slow_t) - dt)
			if c.slow_t <= 0.0:
				c.slow_amt = 0.0
		if not c.alive:
			c.respawn_t = float(c.respawn_t) - dt
			if c.respawn_t <= 0.0:
				_spawn_camp(c)
			continue
		if float(c.atk_cd) > 0.0:
			c.atk_cd = maxf(0.0, float(c.atk_cd) - dt)
		if float(c.stun_t) > 0.0:
			continue
		var tgt = c.target
		var home_d: float = c.pos.distance_to(c.home)
		if tgt == null or not tgt.alive or home_d > Data.CAMP_LEASH_RANGE or tgt.pos.distance_to(c.home) > Data.CAMP_LEASH_RANGE + 36.0:
			c.target = null
			if home_d > 3.0:
				var back: Vector2 = (c.home - c.pos).normalized()
				c.pos += back * minf(home_d, float(c.speed) * 1.35 * dt)
			c.hp = minf(float(c.max_hp), float(c.hp) + float(c.max_hp) * 0.14 * dt)
			continue
		var to_t: Vector2 = tgt.pos - c.pos
		var d: float = to_t.length() - float(c.radius) - float(tgt.radius)
		if d > float(c.reach):
			var spd: float = float(c.speed) * (1.0 - float(c.slow_amt))
			c.pos += to_t.normalized() * spd * dt
		elif float(c.atk_cd) <= 0.0:
			c.atk_cd = float(c.rate)
			_deal_damage(c, tgt, float(c.dmg), "camp", true)
			var td: Dictionary = Data.JUNGLE_TYPES[c.kind]
			_add_fx({"type": "hit", "pos": tgt.pos + Vector2(0.0, -8.0), "color": td.color, "t": 0.0, "dur": 0.16, "size": 1.2 if bool(c.is_boss) else 0.9})
			if bool(c.is_boss):
				_add_fx({"type": "ring", "pos": c.pos, "color": td.accent, "t": 0.0, "dur": 0.3, "r0": 10.0, "r1": 46.0, "w": 2.0})


func _kill_camp(c: Dictionary, killer) -> void:
	if not c.alive:
		return
	c.alive = false
	c.target = null
	c.hp = 0.0
	var td: Dictionary = Data.JUNGLE_TYPES[c.kind]
	c.respawn_t = Data.BOSS_RESPAWN_TIME if bool(c.is_boss) else Data.CAMP_RESPAWN_TIME
	_add_fx({"type": "burst", "pos": c.pos + Vector2(0.0, -10.0), "color": td.color, "t": 0.0, "dur": 0.55, "n": 20 if bool(c.is_boss) else 12, "spd": 85.0, "seed": float(c.id), "size": 2.2})
	_add_fx({"type": "ring", "pos": c.pos, "color": td.accent, "t": 0.0, "dur": 0.45, "r0": 6.0, "r1": 52.0 if bool(c.is_boss) else 34.0, "w": 2.5})
	if killer == null or killer.get("cls", "") != "hero":
		return
	var g_amt: int = int(td.gold)
	var xp_amt: float = float(td.xp)
	if bool(c.is_boss):
		for a in heroes:
			if int(a.team) == int(killer.team):
				a.gold = int(a.gold) + g_amt
				_add_xp(a, xp_amt)
				if a.alive:
					a.warden_buff_t = float(td.buff_dur)
		_add_message("%s TEAM SLAIN ANCIENT WARDEN - TEAM SURGE!" % Data.TEAM_NAMES[int(killer.team)], Data.GOLD, 3.4)
		_add_ftext(c.pos + Vector2(0.0, -28.0), "+%dG TEAM!" % g_amt, Data.GOLD, 1.3, 1)
		shake = maxf(shake, 3.5)
		if sfx != null:
			sfx.play("boss_slain", -5.0)
	else:
		killer.gold = int(killer.gold) + g_amt
		_add_xp(killer, xp_amt)
		if str(td.buff) == "blue":
			killer.blue_buff_t = float(td.buff_dur)
			_add_ftext(killer.pos + Vector2(0.0, -38.0), "AZURE BUFF!", td.accent, 1.1, 1)
		elif str(td.buff) == "red":
			killer.red_buff_t = float(td.buff_dur)
			_add_ftext(killer.pos + Vector2(0.0, -38.0), "EMBER BUFF!", td.accent, 1.1, 1)
		_add_ftext(c.pos + Vector2(0.0, -22.0), "+%d" % g_amt, Data.GOLD, 0.9, 1)
		if killer.is_player and sfx != null:
			sfx.play("kill", -8.0, 1.12)


func _start_recall(h) -> void:
	if h == null or not h.alive or float(h.get("stun_t", 0.0)) > 0.0:
		return
	if h.pos.distance_to(h.fountain) <= Data.FOUNTAIN_RADIUS:
		return
	if float(h.get("recall_t", 0.0)) > 0.0:
		return
	h.recall_t = 3.2
	_add_ftext(h.pos + Vector2(0.0, -36.0), "RECALLING...", Color(0.45, 0.92, 1.0), 0.9, 1)
	if h.is_player and sfx != null:
		sfx.play("skill", -10.0, 1.25)
