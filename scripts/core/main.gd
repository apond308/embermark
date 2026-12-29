extends Node
## Owns the flow of the whole game: title -> menus -> loading -> match + hud -> results, plus pause, sound, music and the
## command-line switches used for testing (see docs/CONTRACT.md). Extra switches beyond the contract:
##   --online-check (can this copy reach the lobby and link two games? prints the answer and quits)
##   --team=0|1   --tickets=<n>   --difficulty=<0..1>   --no-heroes   --fp (start in first person)

const UI_DIR := "res://scripts/ui/"
const RESULT_DELAY := 6.0
const MENU_SCREENS := ["title", "instant", "campaign", "codex", "settings", "results"]

var match_node: Node = null
var hud: Control = null
var screen: Control = null
var pause_menu: Control = null
var sfx: Node = null
var music: Node = null
var current := ""

var _layer: CanvasLayer          # full-screen pages
var _hud_layer: CanvasLayer
var _top_layer: CanvasLayer      # pause and loading
var _loading: Control = null
var _mood := ""
var _mood_t := 0.0
var _args := {"shots": [], "quit": -1.0, "speed": 1.0, "stats": false, "class": "", "auto": "", "screen": ""}
var _clock := 0.0                # match time during a match, otherwise time since start
var _stats_t := 0.0
var _over_t := -1.0
var _busy_shot := false
var _loading_match := false
var _last_cfg := {}
var _queued := {}                # an online battle that began while another was still loading
var _probe: Node = null          # test observer, only with --stats

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 100
	load("res://scripts/core/input_setup.gd").ensure()
	_layer = _canvas(10); _hud_layer = _canvas(5); _top_layer = _canvas(20)
	_parse_args()
	get_tree().auto_accept_quit = false      # quit_game() answers the window's close button
	var settings := _script(UI_DIR + "settings.gd")
	if settings != null: settings.apply(get_tree())
	sfx = _service("res://scripts/audio/sfx.gd", "Sfx")
	music = _service("res://scripts/audio/music.gd", "Music")
	Bus.match_ended.connect(_on_match_ended)
	Net.starting.connect(_start_online); Net.entered.connect(func(): if match_node == null and not _loading_match: show_screen("room"))
	Net.halted.connect(func(): _queued = {}; leave_match(); show_screen("room"))
	Net.lost.connect(func(why):
		if current == "online": return      # that page shows it itself
		_queued = {}; leave_match(); show_screen("online", {"note": why}))
	if _args.speed != 1.0:
		# keep each physics step the same length, just run more of them
		Engine.time_scale = _args.speed
		Engine.physics_ticks_per_second = int(60 * _args.speed)
		Engine.max_physics_steps_per_frame = maxi(8, int(8 * _args.speed))
	if _args.has("online-check"): _online_check()
	elif _args.auto != "": start_match(_auto_cfg())
	else: show_screen(_args.screen if _args.screen != "" else "title", {})

var _quitting := false
## Silences every sound and gives the audio thread a moment to let go of them, otherwise they are reported as leaks.
func quit_game() -> void:
	if _quitting: return
	_quitting = true
	process_mode = Node.PROCESS_MODE_DISABLED        # nothing may start another sound
	for kind: String in ["AudioStreamPlayer", "AudioStreamPlayer2D", "AudioStreamPlayer3D"]:
		for p: Node in get_tree().root.find_children("*", kind, true, false): p.stop(); p.stream = null
	await get_tree().create_timer(0.12, true, false, true).timeout
	get_tree().quit()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST: quit_game()

func _canvas(layer: int) -> CanvasLayer:
	var c := CanvasLayer.new(); c.layer = layer; add_child(c)
	return c

## Load a script that may not exist or compile yet.
func _script(path: String) -> GDScript:
	if not ResourceLoader.exists(path): return null
	var s = load(path)
	return s if s is GDScript and s.can_instantiate() else null

func _service(path: String, node_name: String) -> Node:
	var s := _script(path)
	if s == null: return null
	var n: Node = s.new(); n.name = node_name
	add_child(n)
	return n

# --- screens --------------------------------------------------------------------------------------------------------

## Every page's navigate signal lands here.
func navigate(to: String, payload: Dictionary = {}) -> void:
	match to:
		"quit": quit_game()
		"resume": resume()
		"restart": start_match(_last_cfg)
		"match":
			if payload.is_empty(): resume()
			else: start_match(payload)
		_:
			leave_match()
			if Net.online and to != "results":      # every other page is outside the room
				if to != "room": Net.close()
			elif to == "room": to = "online"
			show_screen(to, payload)

func show_screen(id: String, payload: Dictionary = {}) -> void:
	_clear_screen()
	current = id
	var s := _script(UI_DIR + id + ".gd")
	screen = s.new() if s != null else _plain_menu(id)
	screen.name = "Screen_" + id
	if screen.has_method("setup"): screen.setup(payload)
	if screen.has_signal("navigate"): screen.navigate.connect(navigate)
	_layer.add_child(screen)
	if id == "results": _play_music("victory" if _is_win(payload) else "defeat")
	else: _play_music("menu")

func _is_win(r: Dictionary) -> bool:
	return int(r.get("winner", 0)) == maxi(0, int(r.get("player_team", 0)))

func _clear_screen() -> void:
	if screen != null and is_instance_valid(screen):
		_layer.remove_child(screen); screen.queue_free()
	screen = null

func _play_music(mood: String) -> void:
	if mood == _mood: return
	_mood = mood
	if music != null and music.has_method("play"): music.play(mood)

## Minimal page used only if a screen script is missing or broken, so the game can always be navigated.
func _plain_menu(id: String) -> Control:
	var root := ColorRect.new(); root.color = Color("12151a"); root.set_anchors_preset(Control.PRESET_FULL_RECT)
	var v := VBoxContainer.new(); v.set_anchors_preset(Control.PRESET_CENTER); v.add_theme_constant_override("separation", 12)
	v.grow_horizontal = Control.GROW_DIRECTION_BOTH; v.grow_vertical = Control.GROW_DIRECTION_BOTH
	root.add_child(v)
	var l := Label.new(); l.text = "EMBERMARK" if id == "title" else id.capitalize(); l.add_theme_font_size_override("font_size", 46)
	v.add_child(l)
	var items := [["Back to title", "title", {}]]
	if id == "title": items = [["Quick battle", "match", {"map": Data.MAPS[0].id}], ["Instant action", "instant", {}], ["Codex", "codex", {}], ["Settings", "settings", {}], ["Quit", "quit", {}]]
	for it: Array in items:
		var b := Button.new(); b.text = it[0]; v.add_child(b)
		b.pressed.connect(func(): navigate(it[1], it[2]))
	return root

func _start_online(cfg: Dictionary) -> void:
	if _loading_match: _queued = cfg; leave_match()
	else: start_match(cfg)

# --- match ----------------------------------------------------------------------------------------------------------

func start_match(cfg: Dictionary) -> void:
	if _loading_match: return
	leave_match()
	_loading_match = true
	_clear_screen()
	current = "match"
	_last_cfg = cfg.duplicate(true)
	_show_loading(cfg)
	# let the loading page reach the screen before the long build starts
	for i in 3: await get_tree().process_frame
	var m: Node = load("res://scripts/core/match.gd").new()
	m.setup(cfg)
	m.process_mode = Node.PROCESS_MODE_PAUSABLE
	match_node = m
	add_child(m)
	await m.ready_to_start
	if match_node != m: _load_cancelled(m); return
	_apply_sun_setting()
	_make_hud()
	for i in 90:                      # reading the overhead map back stalls the picture, so do it behind the loading page
		if hud == null or hud.get("pictures_done") != false: break
		await get_tree().process_frame
	if _args.stats and ResourceLoader.exists("res://tools/battle_probe.gd"):
		_probe = load("res://tools/battle_probe.gd").new(); _probe.setup(m); m.add_child(_probe)
	if m.net != null: await m.net.all_ready(m)
	if match_node != m: _load_cancelled(m); return
	m.start()
	_clock = 0.0; _stats_t = 0.0; _over_t = -1.0
	_loading_match = false
	_hide_loading()
	_play_music("battle")
	if _args["class"] != "": _auto_deploy()
	if _args.get("fp", false) and m.controller != null: m.controller.first_person = true

## The battle went away while it was loading: the host left, or began another.
func _load_cancelled(m: Node) -> void:
	remove_child(m); m.queue_free()
	_loading_match = false; _hide_loading()
	if not _queued.is_empty(): var c := _queued; _queued = {}; start_match(c)

func _apply_sun_setting() -> void:
	var settings := _script(UI_DIR + "settings.gd")
	if settings != null: settings.apply(get_tree())

func _make_hud() -> void:
	var s := _script(UI_DIR + "hud.gd")
	if s == null: return
	hud = s.new(); hud.name = "Hud"
	match_node.hud = hud
	if hud.has_method("setup"): hud.setup(match_node)
	if hud.has_signal("navigate"): hud.navigate.connect(navigate)
	_hud_layer.add_child(hud)

func leave_match() -> void:
	get_tree().paused = false
	_close_pause()
	if hud != null and is_instance_valid(hud): _hud_layer.remove_child(hud); hud.queue_free()
	hud = null
	if match_node != null and is_instance_valid(match_node):
		if match_node.net != null: match_node.net.finish()
		if not _loading_match: remove_child(match_node); match_node.queue_free()      # half built, it is thrown away once it is done
	match_node = null
	_over_t = -1.0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _on_match_ended(result: Dictionary) -> void:
	_over_t = 0.0
	_play_music("victory" if _is_win(result) else "defeat")
	if _args.stats: print("RESULT winner=%s reason=%s tickets=%s time=%.0f" % [["A", "B"][result.winner], result.reason, result.tickets, result.elapsed])

func _auto_deploy() -> void:
	if match_node == null or match_node.over or match_node.is_player_alive(): return
	var team := int(match_node.cfg.player_team)
	if team < 0: return
	var ours: Array = match_node.posts_of(team)
	if not ours.is_empty(): match_node.request_player_spawn(_args["class"], ours[0])

# --- pause ----------------------------------------------------------------------------------------------------------

func _unhandled_input(e: InputEvent) -> void:
	if match_node == null or _loading_match or not e.is_action_pressed("pause"): return
	get_viewport().set_input_as_handled()
	if get_tree().paused or pause_menu != null: resume()
	elif not match_node.over: open_pause()

func open_pause() -> void:
	if Net.online: match_node.menu_open = true
	else: get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var s := _script(UI_DIR + "pause.gd")
	pause_menu = s.new() if s != null else _plain_pause()
	pause_menu.process_mode = Node.PROCESS_MODE_ALWAYS
	if pause_menu.has_method("setup"): pause_menu.setup(_last_cfg)
	if pause_menu.has_signal("navigate"): pause_menu.navigate.connect(navigate)
	_top_layer.add_child(pause_menu)

func resume() -> void:
	_close_pause()
	get_tree().paused = false

func _close_pause() -> void:
	if pause_menu != null and is_instance_valid(pause_menu): pause_menu.queue_free()
	pause_menu = null
	if match_node != null and is_instance_valid(match_node): match_node.menu_open = false

func _plain_pause() -> Control:
	var root := ColorRect.new(); root.color = Color(0.04, 0.05, 0.06, 0.78); root.set_anchors_preset(Control.PRESET_FULL_RECT)
	var v := VBoxContainer.new(); v.set_anchors_preset(Control.PRESET_CENTER); root.add_child(v)
	for it: Array in [["Resume", "resume"], ["Leave battle", "title"]]:
		var b := Button.new(); b.text = it[0]; b.pressed.connect(func(): navigate(it[1])); v.add_child(b)
	return root

# --- loading page ---------------------------------------------------------------------------------------------------

func _show_loading(cfg: Dictionary) -> void:
	_hide_loading()
	var info: Dictionary = Data.map_def(str(cfg.get("map", "")))
	var facs: Array = cfg.get("factions", ["concord", "syndicate"])
	var custom := _script(UI_DIR + "loading.gd")
	if custom != null:
		_loading = custom.new()
		if _loading.has_method("setup"): _loading.setup(cfg)
	else:
		_loading = LoadingPage.new()
		_loading.title = info.get("name", "Proving Ground"); _loading.place = info.get("planet", "")
		_loading.blurb = info.get("blurb", "")
		_loading.left = Data.FACTIONS[facs[0]]; _loading.right = Data.FACTIONS[facs[1]]
	_loading.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_top_layer.add_child(_loading)

func _hide_loading() -> void:
	if _loading != null and is_instance_valid(_loading): _loading.queue_free()
	_loading = null

## A bed of coals under the name of the battlefield, split between the colours of the two armies.
class LoadingPage extends Control:
	var title := ""
	var place := ""
	var blurb := ""
	var left := {}
	var right := {}
	func _process(_d: float) -> void: queue_redraw()
	func _draw() -> void:
		var s := size
		draw_rect(Rect2(Vector2.ZERO, s), Color("0d1013"))
		var rng := RandomNumberGenerator.new(); rng.seed = hash(title)
		var t := Time.get_ticks_msec() * 0.001
		for i in 260:
			var x := rng.randf() * s.x
			var y := s.y - pow(rng.randf(), 1.8) * s.y * 0.34
			var r := rng.randf_range(5, 22)
			var col: Color = left.accent if x < s.x * 0.5 else right.accent
			var heat := (0.35 + 0.35 * sin(t * rng.randf_range(0.6, 2.0) + i)) * clampf((y - s.y * 0.62) / (s.y * 0.38), 0.05, 1.0)
			var pts := PackedVector2Array()
			var turn := rng.randf() * TAU
			for k in 5: pts.append(Vector2(x, y) + Vector2.from_angle(turn + TAU * k / 5.0) * r * rng.randf_range(0.7, 1.0))
			draw_colored_polygon(pts, Color("1b2026").lerp(col, heat))
		var f := ThemeDB.fallback_font
		var mid := s.x * 0.5
		_line(f, place.to_upper(), Vector2(mid, s.y * 0.27), 18, Color("8b949c"))
		_line(f, title, Vector2(mid, s.y * 0.37), 58, Color("e4e8ea"))
		_line(f, blurb, Vector2(mid, s.y * 0.44), 18, Color("b3bbc1"))
		_line(f, str(left.name), Vector2(s.x * 0.27, s.y * 0.56), 24, left.accent)
		_line(f, str(right.name), Vector2(s.x * 0.73, s.y * 0.56), 24, right.accent)
		_line(f, "against", Vector2(mid, s.y * 0.56), 16, Color("8b949c"))
	func _line(f: Font, text: String, at: Vector2, px: int, col: Color) -> void:
		var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		draw_string(f, at - Vector2(w * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)

# --- command line ---------------------------------------------------------------------------------------------------

func _parse_args() -> void:
	for a: String in OS.get_cmdline_user_args():
		var key := a.get_slice("=", 0).trim_prefix("--")
		var val := a.substr(a.find("=") + 1) if a.contains("=") else ""
		match key:
			"shot":
				var cut := val.rfind(":")
				if cut > 0: _args.shots.append({"name": val.left(cut).validate_filename(), "at": val.substr(cut + 1).to_float()})
			"quit": _args.quit = val.to_float()
			"speed": _args.speed = clampf(val.to_float(), 0.1, 20.0)
			"stats", "fp", "spectate", "no-heroes", "online-check": _args[key] = true
			"auto", "screen", "class", "f", "bots", "team", "tickets", "difficulty": _args[key] = val

func _online_check() -> void:
	var why: String = Net.trouble()
	if why == "":
		var answer := [""]
		Net.rooms_listed.connect(func(r): answer[0] = "lobby reached, %d open games" % r.size()); Net.lost.connect(func(w): answer[0] = "FAILED: " + w)
		Net.find_rooms(); var left := 10.0
		while answer[0] == "" and left > 0.0: left -= get_process_delta_time(); await get_tree().process_frame
		var a := WebRTCPeerConnection.new(); var made := a.initialize({"iceServers": []}) == OK
		why = "%s; direct links %s" % [answer[0] if answer[0] != "" else "FAILED: no answer", "work" if made else "FAILED"]
	print("ONLINE ", why); quit_game()

func _auto_cfg() -> Dictionary:
	var cfg := {"map": _args.auto, "factions": ["concord", "syndicate"], "player_team": 0, "bots_per_team": 16, "tickets": 150,
		"difficulty": 0.5, "heroes": not _args.has("no-heroes"), "mode": "conquest"}
	if _args.has("f"):
		var f: PackedStringArray = str(_args.f).split(",")
		if f.size() == 2 and Data.FACTIONS.has(f[0]) and Data.FACTIONS.has(f[1]): cfg.factions = [f[0], f[1]]
		else: push_warning("--f needs two of: %s" % ", ".join(Data.FACTIONS.keys()))
	if _args.has("bots"): cfg.bots_per_team = int(_args.bots)
	if _args.has("tickets"): cfg.tickets = int(_args.tickets)
	if _args.has("difficulty"): cfg.difficulty = str(_args.difficulty).to_float()
	if _args.has("team"): cfg.player_team = clampi(int(_args.team), 0, 1)
	if _args.has("spectate"): cfg.player_team = -1
	# a class from the other side moves the player to that side
	if _args["class"] != "" and cfg.player_team >= 0:
		if Data.CLASSES.has(_args["class"]):
			var side: int = cfg.factions.find(Data.CLASSES[_args["class"]].faction)
			if side >= 0 and not _args.has("team"): cfg.player_team = side
		if not (Data.CLASSES.has(_args["class"]) and Data.CLASSES[_args["class"]].faction == cfg.factions[cfg.player_team]):
			push_warning("--class=%s does not fit this battle, using the basic class" % _args["class"])
			_args["class"] = Data.FACTIONS[cfg.factions[cfg.player_team]].classes[0]
	return cfg

func _process(delta: float) -> void:
	if _loading_match or _quitting: return
	_clock += delta
	if match_node != null: _match_process(delta)
	for s: Dictionary in _args.shots:
		if not s.has("done") and _clock >= s.at and not _busy_shot: _take_shot(s)
	if _args.quit >= 0.0 and _clock >= _args.quit and not _busy_shot:
		if _args.stats and match_node != null:
			_print_stats()
			if is_instance_valid(_probe): print("SUMMARY ", _probe.summary())
		quit_game()

func _match_process(delta: float) -> void:
	if _args.stats:
		_stats_t += delta
		if _stats_t >= 5.0: _stats_t -= 5.0; _print_stats()
	if _args["class"] != "": _auto_deploy()
	if _over_t >= 0.0:
		_over_t += delta / maxf(Engine.time_scale, 0.01)
		if _args.quit >= 0.0 and _over_t >= (RESULT_DELAY if not _args.shots.is_empty() else 1.0):
			# a timed test has nothing left to watch, unless it still owes a picture
			if _args.shots.all(func(s): return s.has("done")): _args.quit = 0.0
		elif _args.quit < 0.0 and _over_t >= RESULT_DELAY:
			var r: Dictionary = match_node.result
			leave_match()
			show_screen("results", r)
		return
	_mood_t += delta
	if _mood_t >= 2.0:
		_mood_t = 0.0
		var low: int = mini(match_node.tickets[0], match_node.tickets[1])
		_play_music("tense" if low <= int(match_node.cfg.tickets) * 0.2 else "battle")

func _print_stats() -> void:
	print("STATS ", match_node.stats_line())

func _take_shot(s: Dictionary) -> void:
	_busy_shot = true
	s.done = true
	if is_instance_valid(_probe): _probe.skip = 3
	if DisplayServer.get_name() == "headless":
		print("SHOT %s skipped (headless)" % s.name)
	else:
		# a covered window gets no frames from the system, so draw one ourselves rather than wait for it
		RenderingServer.force_draw(false)
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
		var path := "res://shots/%s.png" % s.name
		var err := get_viewport().get_texture().get_image().save_png(path)
		print("SHOT %s t=%.1f%s" % [path, _clock, "" if err == OK else " FAILED"])
	_busy_shot = false
