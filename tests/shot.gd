extends Node
## Deterministic screenshot harness for visual review.
## Run with a real renderer (desktop, or Xvfb + llvmpipe):
##   godot --path . --rendering-driver opengl3 res://tests/shot.tscn -- <outdir> <w> <h> <scenario> [times]
## Scenarios: menu, play, aim, range, leveling, pause, ended, debug, respawn,
## lowhp, victory (`victory` only re-labels the ended state as a player win to
## review that layout; use `ended` to capture the real autoplay result).
## `times` is a comma separated list of match seconds for the `play` scenario.

var g
var outdir := "/tmp/opencode/shots"
var w := 960
var h := 540
var scenario := "menu"
var times: Array = [2.5, 22.0, 48.0]
var dt: float = 1.0 / 30.0


func _ready() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() > 0:
		outdir = args[0]
	if args.size() > 1:
		w = int(args[1])
	if args.size() > 2:
		h = int(args[2])
	if args.size() > 3:
		scenario = args[3]
	if args.size() > 4:
		times = []
		for part in args[4].split(","):
			times.append(float(part))
	DirAccess.make_dir_recursive_absolute(outdir)
	await get_tree().process_frame
	get_tree().root.size = Vector2i(w, h)
	await get_tree().process_frame
	g = load("res://main.tscn").instantiate()
	add_child(g)
	g.set_process(false)
	await get_tree().process_frame
	await get_tree().process_frame
	_run()


func _advance(seconds: float) -> void:
	var n: int = int(round(seconds / dt))
	for i in range(n):
		if g.state == g.State.PLAYING:
			g._update_match(dt)
		elif g.state == g.State.ENDED:
			g._update_ambient(dt)
		g.menu_t += dt
		g.cloud_off = fmod(g.cloud_off + dt * 5.0, 480.0)
		for k in range(3):
			if float(g.skill_flash[k]) > 0.0:
				g.skill_flash[k] = maxf(0.0, float(g.skill_flash[k]) - dt)
			if float(g.skill_up_flash[k]) > 0.0:
				g.skill_up_flash[k] = maxf(0.0, float(g.skill_up_flash[k]) - dt)
		if float(g.auto_flash) > 0.0:
			g.auto_flash = maxf(0.0, float(g.auto_flash) - dt)
		if float(g.atk_flash) > 0.0:
			g.atk_flash = maxf(0.0, float(g.atk_flash) - dt)
		if float(g.atk_range_t) > 0.0:
			g.atk_range_t = maxf(0.0, float(g.atk_range_t) - dt)
		if float(g.pref_flash) > 0.0:
			g.pref_flash = maxf(0.0, float(g.pref_flash) - dt)
		if float(g.cancel_flash) > 0.0:
			g.cancel_flash = maxf(0.0, float(g.cancel_flash) - dt)
		if float(g.atk_msg_cd) > 0.0:
			g.atk_msg_cd = maxf(0.0, float(g.atk_msg_cd) - dt)
		g._update_camera(dt)


func _advance_until_time(t: float) -> void:
	while g.time < t and g.state == g.State.PLAYING:
		_advance(dt)


func _advance_until_ended(max_seconds: float) -> void:
	var limit: int = int(max_seconds / dt)
	var n: int = 0
	while g.state != g.State.ENDED and n < limit:
		_advance(dt)
		n += 1


func _shot(tag: String) -> void:
	g.queue_redraw()
	if g.hud != null:
		g.hud.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	var path: String = "%s/%s_%dx%d_%s.png" % [outdir, scenario, w, h, tag]
	var err: int = img.save_png(path)
	print("SHOT ", path, " size=", img.get_size(), " vp=", g._vp(), " err=", err)


func _run() -> void:
	match scenario:
		"menu":
			_advance(1.2)
			await _shot("menu")
		"play":
			g.debug_autoplay = true
			g.start_match()
			for i in range(times.size()):
				_advance_until_time(float(times[i]))
				await _shot("t%03d" % int(round(float(times[i]))))
		"aim":
			# Real human-control path (no autoplay): walk the hero to the lane,
			# stage an enemy in range, then exercise assisted aim, free aim,
			# the cancel hover, target preference and movement.
			g.start_match()
			g.player.ranks = [1, 1, 1]
			g.player.skill_points = 0
			# stage the hero on the bottom lane between its own middle and outer towers
			g.player.pos = Vector2(1150.0, 1923.0)
			g.player.facing = Vector2(1.0, 0.0)
			g.player.face_sign = 1
			g.cam_pos = g._camera_target()
			g._update_camera(0.0)
			g.joy_active = true
			g.joy_touch = 0
			g.joy_vec = Vector2(1.0, 0.0)
			_advance(0.45)
			g.joy_vec = Vector2.ZERO
			var foe = g.heroes[3]
			if foe.alive and g.player.alive:
				var side: float = 1.0 if int(foe.id) % 2 == 0 else -1.0
				foe.pos = g.player.pos + Vector2(78.0, 3.0 * side)
				foe.facing = Vector2(-1.0, 0.0)
			_advance(0.35)
			var l: Dictionary = g.Data.hud_layout(g._vp())
			var skills: Array = l.skills
			var sb: Vector2 = skills[0]
			g._begin_aim(1, 0, sb, sb)
			_advance(0.3)
			await _shot("line")
			# drag away from the press point -> free aim, reticle disappears
			g._touch_move(1, sb + Vector2(46.0, -18.0))
			_advance(0.2)
			await _shot("manual")
			# drag onto the cancel control -> hover highlight
			var cc: Vector2 = l.cancel
			g._touch_move(1, cc)
			_advance(0.2)
			await _shot("cancel")
			g._touch_up(1, cc)
			_advance(0.08)
			# second skill: assisted AoE preview, then cancel with the button
			g.player.cd = [0.0, 0.0, 0.0]
			var sb3: Vector2 = skills[2]
			g._begin_aim(1, 2, sb3, sb3)
			_advance(0.3)
			await _shot("aoe")
			g._touch_up(1, cc)
			_advance(0.08)
			# target preference banner + helper active state
			g._toggle_attack_pref(1)
			_advance(0.06)
			await _shot("pref")
			g._toggle_attack_pref(1)
			# movement with the fixed joystick displaced
			g.joy_vec = Vector2(-0.82, 0.3)
			_advance(0.3)
			await _shot("move")
			g.joy_active = false
			g.joy_vec = Vector2.ZERO
			# cooldown view: cast skill 0 and let the cooldown sweep show
			g._begin_aim(1, 0, sb, sb)
			_advance(0.1)
			g._touch_up(1, sb)
			_advance(1.2)
			await _shot("cooldown")
		"range":
			# Basic-attack range circle after a sword tap, once per role.
			g.start_match()
			g.wave_timer = 1e9
			g.minions.clear()
			g.debug_freeze_bots = true
			var lr: Dictionary = g.Data.hud_layout(g._vp())
			var atk_btn: Vector2 = lr.atk
			var stage := Vector2(1300.0, 1800.0)
			for kind in ["bramble", "ember", "tide"]:
				g.minions.clear()
				g.projectiles.clear()
				g.fx.clear()
				g.ftexts.clear()
				g.player.kind = kind
				g.player.ranks = [1, 1, 1]
				g.player.skill_points = 0
				g.player.max_hp = g.Data.hero_max_hp(kind, int(g.player.level))
				g.player.hp = g.player.max_hp
				g.player.alive = true
				g.player.pos = stage
				g.player.facing = Vector2(1.0, 0.0)
				g.player.face_sign = 1
				g.player.cd = [0.0, 0.0, 0.0]
				g.player.atk_cd = 0.0
				g._spawn_minion(1, "melee", stage + Vector2(40.0, 0.0), 1.0, 1.0, [])
				var dm = g.minions[g.minions.size() - 1]
				dm.hp = 99999.0
				dm.max_hp = 99999.0
				dm.aggro = 0.0
				dm.atk_cd = 1e9
				g.cam_pos = g._camera_target()
				g._update_camera(0.0)
				g._touch_down(0, atk_btn)
				g._touch_up(0, atk_btn)
				_advance(0.12)
				await _shot(str(kind))
		"leveling":
			# Skill leveling UI: L1 with banked point, padlocks and "+" badges;
			# then spend points to level 6; then toggle AUTO with T.
			g.start_match()
			g.wave_timer = 1e9
			g.minions.clear()
			g.debug_freeze_bots = true
			g.player.pos = Vector2(1300.0, 1800.0)
			g.cam_pos = g._camera_target()
			g._update_camera(0.0)
			_advance(0.4)
			await _shot("l1")
			var need: float = 0.0
			for lv in range(1, 6):
				need += g.Data.xp_needed(lv)
			g._add_xp(g.player, need)
			g._upgrade_skill(0)
			g._upgrade_skill(0)
			g._upgrade_skill(0)
			g._upgrade_skill(1)
			g._upgrade_skill(2)
			_advance(0.15)
			await _shot("spend")
			g._key_down(KEY_T)
			_advance(0.12)
			await _shot("auto")
		"pause":
			g.start_match()
			_advance(24.0)
			g._set_paused(true)
			_advance(0.2)
			await _shot("pause")
		"ended":
			g.debug_autoplay = true
			g.start_match()
			_advance_until_ended(25.0 * 60.0)
			_advance(1.0)
			await _shot("ended")
		"victory":
			# layout check only: reuse the ended state but present it as a player win
			g.debug_autoplay = true
			g.start_match()
			_advance_until_ended(25.0 * 60.0)
			g.winner = 0
			g.player.kills = 6
			g.player.assists = 4
			_advance(1.0)
			await _shot("victory")
		"debug":
			g.debug_autoplay = true
			g.start_match()
			_advance(40.0)
			g.debug_overlay = true
			_advance(0.5)
			await _shot("debug")
		"respawn":
			g.debug_autoplay = true
			g.start_match()
			_advance(26.0)
			var red_hero = g.heroes[3]
			g._kill_entity(g.player, red_hero)
			_advance(1.5)
			await _shot("respawn")
		"lowhp":
			g.start_match()
			_advance(15.0)
			g.player.hp = float(g.player.max_hp) * 0.16
			g.player.last_combat_t = g.time
			_advance(0.3)
			await _shot("lowhp")
		_:
			print("unknown scenario ", scenario)
	get_tree().quit(0)
