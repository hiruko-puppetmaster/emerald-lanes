extends Node
## Deterministic screenshot harness for visual review.
## Run with a real renderer (desktop, or Xvfb + llvmpipe):
##   godot --path . --rendering-driver opengl3 res://tests/shot.tscn -- <outdir> <w> <h> <scenario> [times]
## Scenarios: menu, play, aim, pause, ended, debug, respawn, lowhp, victory
## (`victory` only re-labels the ended state as a player win to review that layout;
## use `ended` to capture the real autoplay result).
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
		if float(g.atk_flash) > 0.0:
			g.atk_flash = maxf(0.0, float(g.atk_flash) - dt)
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
			g.start_match()
			_advance(9.0)
			var l: Dictionary = g.Data.hud_layout(g._vp())
			var skills: Array = l.skills
			g.joy_active = true
			g.joy_touch = 0
			g.joy_origin = Vector2(72.0, g._vp().y - 52.0)
			g.joy_vec = Vector2(0.8, -0.35)
			g.aim_touch = 1
			g.aim_skill = 0
			g.aim_btn_pos = skills[0]
			g.aim_vec = Vector2(44.0, -14.0)
			_advance(0.4)
			await _shot("line")
			g.aim_skill = 2
			g.aim_btn_pos = skills[2]
			g.aim_vec = Vector2(22.0, 26.0)
			_advance(0.25)
			await _shot("aoe")
			g.joy_vec = Vector2(-0.9, 0.2)
			g.aim_skill = -1
			g.aim_touch = -1
			g.aim_vec = Vector2.ZERO
			_advance(0.3)
			await _shot("move")
		"pause":
			g.start_match()
			_advance(24.0)
			g._set_paused(true)
			_advance(0.2)
			await _shot("pause")
		"ended":
			g.debug_autoplay = true
			g.start_match()
			_advance_until_ended(20.0 * 60.0)
			_advance(1.0)
			await _shot("ended")
		"victory":
			# layout check only: reuse the ended state but present it as a player win
			g.debug_autoplay = true
			g.start_match()
			_advance_until_ended(20.0 * 60.0)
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
