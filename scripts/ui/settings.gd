extends "res://scripts/ui/screen.gd"
## Settings page and the single owner of user://settings.cfg. Other systems call the static functions:
##   const Settings = preload/load("res://scripts/ui/settings.gd"); Settings.value("sensitivity"); Settings.apply(get_tree())
const PATH := "user://settings.cfg"
const DEFAULTS := {"volume_master": 0.8, "volume_sfx": 0.9, "volume_music": 0.6, "sensitivity": 1.0, "invert_y": false, "fov": 75.0,
	"shadows": 2, "detail": 2, "fullscreen": false, "vsync": true, "screen_shake": 1.0, "enemy_marks": true,
	"aim_assist": 0.8, "pad_sensitivity": 1.0, "rumble": true, "online_name": ""}
static var _cache := {}
static var version := 0 ## bumps on every change; poll it to know when to re-read

static func all() -> Dictionary:
	if _cache.is_empty():
		_cache = DEFAULTS.duplicate(); _cache.detail = _detail_for(RenderingServer.get_video_adapter_name())
		if OS.has_feature("template"): _cache.fullscreen = true      # the packaged game; a plain window is tiny on a fine screen
		var c := ConfigFile.new()
		if c.load(PATH) == OK:
			for k in DEFAULTS:
				var v: Variant = c.get_value("settings", k, _cache[k])
				if typeof(v) == typeof(DEFAULTS[k]) or (v is float or v is int) and (DEFAULTS[k] is float or DEFAULTS[k] is int): _cache[k] = v
	return _cache
static func value(k: String) -> Variant: return all().get(k, DEFAULTS.get(k))
static func put(k: String, v: Variant) -> void:
	all()[k] = v; version += 1
	var c := ConfigFile.new(); c.load(PATH)
	for q in _cache: c.set_value("settings", q, _cache[q])
	c.save(PATH)

## How finely the world is drawn, in millions of pixels at most. Text and the HUD are always as sharp as the screen.
const DETAIL := [0.9, 1.6, 100.0]
static func _detail_for(chip: String) -> int:
	var c := chip.to_lower()
	if c.contains("intel"): return 0
	for small in ["m1", "m2"]: if c.contains(small) and not (c.contains("pro") or c.contains("max") or c.contains("ultra")): return 1
	return 2
static func fit(root: Window) -> void:
	var px := float(root.size.x) * root.size.y / 1e6; var s := clampf(sqrt(float(DETAIL[clampi(int(value("detail")), 0, 2)]) / maxf(px, 0.01)), 0.4, 1.0)
	root.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if s < 0.99 else Viewport.SCALING_3D_MODE_BILINEAR; root.scaling_3d_scale = s if s < 0.99 else 1.0

static func ensure_buses() -> void:
	for b in ["Sfx", "Music", "UI"]:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus(); var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, b); AudioServer.set_bus_send(i, "Master")
	if AudioServer.get_bus_effect_count(0) == 0:
		var lim := AudioEffectHardLimiter.new(); lim.ceiling_db = -0.8; AudioServer.add_bus_effect(0, lim)

static func apply(tree: SceneTree) -> void:
	ensure_buses(); var s := all()
	for p in [["Master", "volume_master"], ["Sfx", "volume_sfx"], ["UI", "volume_sfx"], ["Music", "volume_music"]]:
		var i := AudioServer.get_bus_index(p[0]); var v: float = s[p[1]]
		AudioServer.set_bus_mute(i, v <= 0.005); AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v * v, 0.0001)))
	var vp := tree.root; fit(vp)
	if not vp.has_meta("fits"): vp.set_meta("fits", true); vp.size_changed.connect(func(): fit(vp))
	match int(s.shadows):
		0: vp.positional_shadow_atlas_size = 0; RenderingServer.directional_shadow_atlas_set_size(1024, true)
		1: vp.positional_shadow_atlas_size = 1024; RenderingServer.directional_shadow_atlas_set_size(2048, true)
		_: vp.positional_shadow_atlas_size = 2048; RenderingServer.directional_shadow_atlas_set_size(4096, true)
	for sun in tree.root.find_children("Sun", "DirectionalLight3D", true, false): sun.shadow_enabled = int(s.shadows) > 0
	if DisplayServer.get_name() != "headless" and not OS.has_environment("NOFOCUS"): # background tests keep their own window
		var fs := DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
		if fs != bool(s.fullscreen): DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if s.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if s.vsync else DisplayServer.VSYNC_DISABLED)

func build() -> void:
	add_child(TableBg.new(Vector4(0.52, -0.05, 1.05, 1.05), 0.7, 2.0))
	var v := page("Settings", "Saved as you change them")
	v.add_child(controls_panel())

## Also used inside the pause menu.
static func controls_panel(compact := false) -> Control:
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 20); row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var wide := 430 if compact else 326
	var left := PanelContainer.new(); left.custom_minimum_size.x = wide; left.size_flags_vertical = Control.SIZE_SHRINK_BEGIN; row.add_child(left)
	var v := Kit.vbox(9); left.add_child(v)
	_head(v, "Sound")
	_slide(v, "Overall", "volume_master", 0, 1, 0.01, _pct); _slide(v, "Effects", "volume_sfx", 0, 1, 0.01, _pct); _slide(v, "Music", "volume_music", 0, 1, 0.01, _pct)
	_head(v, "Aim")
	_slide(v, "Sensitivity", "sensitivity", 0.2, 3.0, 0.05, func(x): return "%.2f" % x); _check(v, "Invert vertical", "invert_y")
	_head(v, "Controller")
	_slide(v, "Aim assist", "aim_assist", 0, 1, 0.05, func(x): return "Off" if x < 0.01 else _pct(x)); _slide(v, "Stick speed", "pad_sensitivity", 0.3, 2.5, 0.05, func(x): return "%.2f" % x); _check(v, "Vibration", "rumble")
	var mid := PanelContainer.new(); mid.custom_minimum_size.x = wide; mid.size_flags_vertical = Control.SIZE_SHRINK_BEGIN; row.add_child(mid)
	v = Kit.vbox(9); mid.add_child(v); _head(v, "Picture")
	_slide(v, "Field of view", "fov", 60, 100, 1, func(x): return "%d" % int(x))
	_slide(v, "Camera shake", "screen_shake", 0, 1, 0.05, _pct)
	v.add_child(Kit.label("Shadows", 16))
	var seg := Kit.segmented(["Off", "Medium", "High"], int(value("shadows")), func(i): put("shadows", i); apply(row.get_tree())); seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL; v.add_child(seg)
	v.add_child(Kit.label("Detail", 16))
	var ds := Kit.segmented(["Fast", "Balanced", "Sharp"], int(value("detail")), func(i): put("detail", i); apply(row.get_tree())); ds.size_flags_horizontal = Control.SIZE_EXPAND_FILL; v.add_child(ds)
	_check(v, "Full screen", "fullscreen"); _check(v, "Match display refresh", "vsync"); _check(v, "Show post markers in view", "enemy_marks")
	if not compact:
		var right := PanelContainer.new(); right.custom_minimum_size.x = 440; right.size_flags_vertical = Control.SIZE_SHRINK_BEGIN; row.add_child(right)
		var k := Kit.vbox(6); right.add_child(k); _head(k, "Controls")
		for p in CONTROLS:
			var h := Kit.hbox(8); k.add_child(h)
			var a := Kit.label(p[0], 16, Kit.CHALK, "bold"); a.custom_minimum_size.x = 104; h.add_child(a); var t := Kit.label(p[1], 16); t.size_flags_horizontal = Control.SIZE_EXPAND_FILL; h.add_child(t); var j := Kit.label(p[2], 16, Kit.CHALK, "bold"); j.custom_minimum_size.x = 124; h.add_child(j)
	return row

## keyboard and mouse, action, controller (Xbox names)
const CONTROLS := [["W A S D", "Move", "Left stick"], ["Mouse", "Look", "Right stick"], ["Left mouse", "Fire", "RT"], ["Right mouse", "Aim", "LT"], ["Shift", "Sprint", "Left stick click"],
	["Space", "Jump, or climb in the air", "A"], ["C or Ctrl", "Crouch, roll while sprinting", "B"], ["R", "Reload", "X"], ["E", "Enter or leave a vehicle", "Y"], ["F", "Ability", "LB"],
	["G", "Throw charge", "RB"], ["1, 2 or wheel", "Change weapon", "D-pad sides"], ["V", "First or third person", "Right stick click"], ["M", "Map", "D-pad up"], ["Tab", "Scoreboard", "Back"], ["Esc", "Pause", "Start"]]

static func _pct(x: float) -> String: return "%d%%" % roundi(x * 100)
static func _head(v: Control, t: String) -> void: v.add_child(Kit.label(t, 21, Kit.CHALK, "title"))
static func _slide(v: Control, nm: String, key: String, lo: float, hi: float, step: float, fmt: Callable) -> void:
	var h := Kit.hbox(12); v.add_child(h)
	var l := Kit.label(nm, 16); l.custom_minimum_size.x = 104; h.add_child(l)
	var out := Kit.label(fmt.call(float(value(key))), 16, Kit.CHALK, "num"); out.custom_minimum_size.x = 52; out.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var bar := Kit.slider(lo, hi, step, float(value(key)), func(x: float): out.text = fmt.call(x); put(key, x); apply(h.get_tree())); bar.custom_minimum_size.x = 110; h.add_child(bar); h.add_child(out)
static func _check(v: Control, nm: String, key: String) -> void:
	var h := Kit.hbox(12); v.add_child(h); var l := Kit.label(nm, 16); l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; h.add_child(l)
	var seg := Kit.segmented(["Off", "On"], 1 if value(key) else 0, func(i): put(key, i == 1); apply(h.get_tree()))
	seg.custom_minimum_size.x = 120; seg.size_flags_horizontal = Control.SIZE_SHRINK_END; h.add_child(seg)
