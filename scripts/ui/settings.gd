extends "res://scripts/ui/screen.gd"
## Settings page and the single owner of user://settings.cfg. Other systems call the static functions:
##   const Settings = preload/load("res://scripts/ui/settings.gd"); Settings.value("sensitivity"); Settings.apply(get_tree())
const PATH := "user://settings.cfg"
const DEFAULTS := {"volume_master": 0.8, "volume_sfx": 0.9, "volume_music": 0.6, "sensitivity": 1.0, "invert_y": false, "fov": 75.0,
	"shadows": 2, "fullscreen": false, "vsync": true, "screen_shake": 1.0, "enemy_marks": true,
	"aim_assist": 0.8, "pad_sensitivity": 1.0, "rumble": true}
static var _cache := {}
static var version := 0 ## bumps on every change; poll it to know when to re-read

static func all() -> Dictionary:
	if _cache.is_empty():
		_cache = DEFAULTS.duplicate()
		var c := ConfigFile.new()
		if c.load(PATH) == OK:
			for k in DEFAULTS:
				var v: Variant = c.get_value("settings", k, DEFAULTS[k])
				if typeof(v) == typeof(DEFAULTS[k]) or (v is float or v is int) and (DEFAULTS[k] is float or DEFAULTS[k] is int): _cache[k] = v
	return _cache
static func value(k: String) -> Variant: return all().get(k, DEFAULTS.get(k))
static func put(k: String, v: Variant) -> void:
	all()[k] = v; version += 1
	var c := ConfigFile.new(); c.load(PATH)
	for q in _cache: c.set_value("settings", q, _cache[q])
	c.save(PATH)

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
	var vp := tree.root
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
	var left := PanelContainer.new(); left.custom_minimum_size.x = 560; left.size_flags_vertical = Control.SIZE_SHRINK_BEGIN; row.add_child(left)
	var v := Kit.vbox(9); left.add_child(v)
	_head(v, "Sound")
	_slide(v, "Overall", "volume_master", 0, 1, 0.01, _pct); _slide(v, "Effects", "volume_sfx", 0, 1, 0.01, _pct); _slide(v, "Music", "volume_music", 0, 1, 0.01, _pct)
	_head(v, "Aim")
	_slide(v, "Sensitivity", "sensitivity", 0.2, 3.0, 0.05, func(x): return "%.2f" % x); _check(v, "Invert vertical", "invert_y")
	_head(v, "Controller")
	_slide(v, "Aim assist", "aim_assist", 0, 1, 0.05, func(x): return "Off" if x < 0.01 else _pct(x)); _slide(v, "Stick speed", "pad_sensitivity", 0.3, 2.5, 0.05, func(x): return "%.2f" % x); _check(v, "Vibration", "rumble")
	_head(v, "Picture")
	_slide(v, "Field of view", "fov", 60, 100, 1, func(x): return "%d" % int(x))
	_slide(v, "Camera shake", "screen_shake", 0, 1, 0.05, _pct)
	var sh := Kit.hbox(12); v.add_child(sh); var l := Kit.label("Shadows", 16); l.custom_minimum_size.x = 150; sh.add_child(l)
	var seg := Kit.segmented(["Off", "Medium", "High"], int(value("shadows")), func(i): put("shadows", i); apply(row.get_tree())); seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sh.add_child(seg)
	_check(v, "Full screen", "fullscreen"); _check(v, "Match display refresh", "vsync"); _check(v, "Show post markers in view", "enemy_marks")
	if not compact:
		var right := PanelContainer.new(); right.custom_minimum_size.x = 560; right.size_flags_vertical = Control.SIZE_SHRINK_BEGIN; row.add_child(right)
		var k := Kit.vbox(6); right.add_child(k); _head(k, "Controls")
		for p in CONTROLS:
			var h := Kit.hbox(12); k.add_child(h)
			var a := Kit.label(p[0], 16, Kit.CHALK, "bold"); a.custom_minimum_size.x = 130; h.add_child(a); var t := Kit.label(p[1], 16); t.size_flags_horizontal = Control.SIZE_EXPAND_FILL; h.add_child(t); var j := Kit.label(p[2], 16, Kit.CHALK, "bold"); j.custom_minimum_size.x = 140; h.add_child(j)
	return row

## keyboard and mouse, action, controller (Xbox names)
const CONTROLS := [["W A S D", "Move", "Left stick"], ["Mouse", "Look", "Right stick"], ["Left mouse", "Fire", "RT"], ["Right mouse", "Aim", "LT"], ["Shift", "Sprint", "Left stick click"],
	["Space", "Jump, or climb in the air", "A"], ["C or Ctrl", "Crouch, roll while sprinting", "B"], ["R", "Reload", "X"], ["E", "Enter or leave a vehicle", "Y"], ["F", "Ability", "LB"],
	["G", "Throw charge", "RB"], ["1, 2 or wheel", "Change weapon", "D-pad sides"], ["V", "First or third person", "Right stick click"], ["M", "Map", "D-pad up"], ["Tab", "Scoreboard", "Back"], ["Esc", "Pause", "Start"]]

static func _pct(x: float) -> String: return "%d%%" % roundi(x * 100)
static func _head(v: Control, t: String) -> void: v.add_child(Kit.label(t, 21, Kit.CHALK, "title"))
static func _slide(v: Control, nm: String, key: String, lo: float, hi: float, step: float, fmt: Callable) -> void:
	var h := Kit.hbox(12); v.add_child(h)
	var l := Kit.label(nm, 16); l.custom_minimum_size.x = 150; h.add_child(l)
	var out := Kit.label(fmt.call(float(value(key))), 16, Kit.CHALK, "num"); out.custom_minimum_size.x = 52; out.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(Kit.slider(lo, hi, step, float(value(key)), func(x: float): out.text = fmt.call(x); put(key, x); apply(h.get_tree()))); h.add_child(out)
static func _check(v: Control, nm: String, key: String) -> void:
	var h := Kit.hbox(12); v.add_child(h); var l := Kit.label(nm, 16); l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; h.add_child(l)
	var seg := Kit.segmented(["Off", "On"], 1 if value(key) else 0, func(i): put(key, i == 1); apply(h.get_tree()))
	seg.custom_minimum_size.x = 150; seg.size_flags_horizontal = Control.SIZE_SHRINK_END; h.add_child(seg)
