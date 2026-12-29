extends SceneTree
## Headless tests for the default CRT overlay: CanvasLayer ordering
## (world < CRT < HUD), non-blocking input, full-viewport sizing, and
## scanlines locked to the virtual viewport height across aspect ratios.
## Run with:
##   godot --headless --path . --script res://tests/crt.gd

var _fail := 0
var g


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	root.size = Vector2i(960, 540)
	await process_frame
	g = load("res://main.tscn").instantiate()
	root.add_child(g)
	await process_frame
	g.set_process(false)
	_test_layers()
	await _test_resize_lock()
	print("CRT RESULT: %s (%d failures)" % ["PASS" if _fail == 0 else "FAIL", _fail])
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


func _vp_is(w: float, h: float, label: String) -> void:
	var vp: Vector2 = g._vp()
	_check(_near(vp.x, w) and _near(vp.y, h), "%s: logical viewport is %.0fx%.0f (got %.1fx%.1f)" % [label, w, h, vp.x, vp.y])


func _crt_fills_vp(label: String) -> void:
	var vp: Vector2 = g._vp()
	_check(_near(g.crt_rect.position.x, 0.0) and _near(g.crt_rect.position.y, 0.0), "%s: CRT overlay starts at the top-left" % label)
	_check(_near(g.crt_rect.size.x, vp.x) and _near(g.crt_rect.size.y, vp.y), "%s: CRT overlay fills the logical viewport (%.0fx%.0f vs %.0fx%.0f)" % [label, g.crt_rect.size.x, g.crt_rect.size.y, vp.x, vp.y])
	var vh = g.crt_mat.get_shader_parameter("virtual_height")
	_check(vh != null and _near(float(vh), vp.y), "%s: virtual_height uniform matches logical viewport height (expected %.0f, got %s)" % [label, vp.y, str(vh)])


# ===========================================================================
# layer stack, shader wiring and input transparency
# ===========================================================================
func _test_layers() -> void:
	_check(g.crt_layer is CanvasLayer, "CRT overlay uses a CanvasLayer")
	_check(g.crt_rect is ColorRect, "CRT overlay is a full-screen ColorRect")
	_check(g.crt_layer.get_parent() == g and g.crt_rect.get_parent() == g.crt_layer, "CRT nodes are attached to the Game root")
	_check(g.crt_layer.layer == 10, "CRT layer is 10, above the default world layer 0 (got %d)" % g.crt_layer.layer)
	_check(g.hud_layer.layer == 20 and g.hud_layer.layer > g.crt_layer.layer, "HUD layer is 20, above the CRT layer so HUD text stays crisp (got %d)" % g.hud_layer.layer)
	_check(g.crt_rect.mouse_filter == Control.MOUSE_FILTER_IGNORE, "CRT ColorRect ignores mouse input (mouse_filter = IGNORE)")
	_check(g.crt_rect.focus_mode == Control.FOCUS_NONE, "CRT ColorRect never takes focus")
	_check(g.crt_rect.material is ShaderMaterial, "CRT ColorRect has a ShaderMaterial")
	var mat: ShaderMaterial = g.crt_rect.material
	_check(mat.shader != null and mat.shader.resource_path == "res://shaders/crt.gdshader", "CRT material loads res://shaders/crt.gdshader")
	_check(mat.shader.get_mode() == Shader.MODE_CANVAS_ITEM, "CRT shader is a canvas_item shader")
	var code: String = mat.shader.code
	_check(code.find("hint_screen_texture") >= 0 and code.find("filter_nearest") >= 0, "CRT shader samples the screen texture with nearest filtering")
	_check(code.find("virtual_height") >= 0 and code.find("cos(") >= 0, "CRT scanlines are computed from the virtual_height uniform")
	_check(code.find("TIME") < 0, "CRT shader is static (no per-frame TIME animation or flicker)")
	_check(code.count("texture(") == 1, "CRT shader performs a single screen-texture fetch (lightweight)")
	_vp_is(480.0, 270.0, "16:9 start")
	_crt_fills_vp("16:9 start")
	# Menu runs by default; confirm the CRT rect is visible and mouse-transparent while the game is interactive.
	_check(g.crt_layer.visible and g.crt_rect.visible and g.crt_rect.is_visible_in_tree(), "CRT overlay is visible by default (including the menu backdrop)")


# ===========================================================================
# scanlines stay locked to virtual height when the window / aspect changes
# ===========================================================================
func _test_resize_lock() -> void:
	# 20:9 phone: logical viewport widens to 600x270, height stays 270.
	root.size = Vector2i(1200, 540)
	await process_frame
	await process_frame
	_vp_is(600.0, 270.0, "20:9")
	_crt_fills_vp("20:9")
	_check(_near(g.hud.size.x, g._vp().x) and _near(g.hud.size.y, g._vp().y), "20:9: HUD also resizes to the expanded viewport")
	# 4:3 tablet: logical viewport grows taller to 480x360, so the scanline count must follow 360, not 270.
	root.size = Vector2i(960, 720)
	await process_frame
	await process_frame
	_vp_is(480.0, 360.0, "4:3")
	_crt_fills_vp("4:3")
	# Back to 16:9.
	root.size = Vector2i(960, 540)
	await process_frame
	await process_frame
	_vp_is(480.0, 270.0, "16:9 restore")
	_crt_fills_vp("16:9 restore")
