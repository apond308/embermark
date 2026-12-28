extends Node
## Drives the deploy screen with simulated input in a real battle, then photographs the zoomed view of every unit of some races.
## tools/run.sh 60 res://tools/test_deploy.tscn -- --auto=windmill_steppe --bots=6 --quit=55 --mode=pad|keys|mouse
## ... --mode=aim --races=nhar,concord      Writes shots/deploy_*.png and shots/aim_<race>.png (third person zoom | first person | first person zoom)
var main: Node
var bad := 0
func opt(k: String, d := "") -> String:
	for a in OS.get_cmdline_user_args(): if a.begins_with("--" + k + "="): return a.trim_prefix("--" + k + "=")
	return d
func ok(what: String, yes: bool) -> void: print("ok    " if yes else "FAIL  ", what); bad += 0 if yes else 1
func secs(t: float) -> void: await get_tree().create_timer(t).timeout
func axis(a: int, v: float) -> void: var e := InputEventJoypadMotion.new(); e.axis = a; e.axis_value = v; e.device = 0; Input.parse_input_event(e)
func hold(b: int, down: bool) -> void: var e := InputEventJoypadButton.new(); e.button_index = b; e.pressed = down; e.device = 0; Input.parse_input_event(e)
func press(b: int) -> void: hold(b, true); await secs(0.06); hold(b, false); await secs(0.12)
func key(k: int) -> void:
	for down in [true, false]: var e := InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.pressed = down; Input.parse_input_event(e); await secs(0.08)
func mouse(p: Vector2, click := false) -> void:
	p = get_viewport().get_screen_transform() * p
	var mo := InputEventMouseMotion.new(); mo.position = p; mo.global_position = p; mo.relative = Vector2(9, 9); mo.screen_relative = Vector2(9, 9); Input.parse_input_event(mo); await secs(0.08)
	if click: for down in [true, false]: var e := InputEventMouseButton.new(); e.button_index = MOUSE_BUTTON_LEFT; e.pressed = down; e.position = p; e.global_position = p; Input.parse_input_event(e); await secs(0.08)
func snap(n: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw; get_viewport().get_texture().get_image().save_png("res://shots/%s.png" % n)
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS; main = load("res://main.tscn").instantiate(); add_child(main); run()
func run() -> void:
	while main.match_node == null or main.hud == null or not main.match_node.started: await get_tree().process_frame
	var m = main.match_node; var mode := opt("mode", "pad")
	if mode == "aim": await aims(m); get_tree().quit(); return
	var sp = main.hud.spawn; await secs(0.8); ok("screen is up on the map step", sp.visible and sp.step == 0 and sp.post != null)
	if mode == "pad":
		ok("A works in every menu", InputMap.event_is_action(_pad(JOY_BUTTON_A), "ui_accept") and InputMap.event_is_action(_pad(JOY_BUTTON_B), "ui_cancel"))
		for p in m.posts: if m.posts.find(p) < m.posts.size() - 2: p.team = 0       # give us a choice
		var seen := {sp.post: true}; await secs(0.2)
		for i in 14: await press([JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_UP][i % 4]); seen[sp.post] = true
		ok("d-pad moves between posts (%d of %d seen)" % [seen.size(), sp.ours().size()], seen.size() > 1); seen = {}
		for i in sp.ours().size(): await press(JOY_BUTTON_RIGHT_SHOULDER); seen[sp.post] = true
		ok("RB reaches every post", seen.size() == sp.ours().size())
		var was = sp.post; axis(JOY_AXIS_LEFT_X, 1.0); await secs(0.15); axis(JOY_AXIS_LEFT_X, 0.0); await secs(0.1); ok("stick moves the choice once", sp.post != was); await snap("deploy_1_post")
		await press(JOY_BUTTON_A); ok("A goes on to the units", sp.step == 1); await press(JOY_BUTTON_B); ok("B goes back", sp.step == 0); await press(JOY_BUTTON_A)
		var first: String = sp.class_id; await press(JOY_BUTTON_DPAD_RIGHT); axis(JOY_AXIS_LEFT_X, 1.0); await secs(0.15); axis(JOY_AXIS_LEFT_X, 0.0); await secs(0.7)
		ok("d-pad and stick pick a unit", sp.class_id == sp.ids[2] and first == sp.ids[0]); await snap("deploy_2_unit")
		var want: String = sp.class_id; var at = sp.post; hold(JOY_BUTTON_A, true); await secs(0.5)
		ok("A deploys that unit", m.is_player_alive() and m.player.class_id == want); ok("at that post", m.is_player_alive() and m.player.global_position.distance_to(at.global_position) < 30.0); ok("held A does not jump", m.is_player_alive() and not m.player.cmd.jump); hold(JOY_BUTTON_A, false); await secs(0.2)
		hold(JOY_BUTTON_A, true); await secs(0.12); ok("the next A does", m.is_player_alive() and m.player.cmd.jump); hold(JOY_BUTTON_A, false)
		m.player.die(null, ""); await secs(2.6); ok("comes back after dying", sp.visible and sp.step == 0); await press(JOY_BUTTON_A); await press(JOY_BUTTON_A); await secs(1.6); ok("two presses redeploy", m.is_player_alive())
	elif mode == "keys":
		await key(KEY_ENTER); ok("Enter goes on", sp.step == 1); await key(KEY_ESCAPE); ok("Esc goes back, no pause", sp.step == 0 and not get_tree().paused); await key(KEY_SPACE); await key(KEY_D); ok("D picks the next unit", sp.class_id == sp.ids[1]); await key(KEY_3); await secs(0.4); ok("3 deploys the third", m.is_player_alive() and m.player.class_id == sp.ids[2])
	elif mode == "mouse":
		await mouse(main.hud.map_point(sp.post.global_position, sp._map.rect()), true); ok("clicking a post goes on", sp.step == 1); var c: Vector2 = sp._cards.global_position + sp._cards._box(3).get_center(); await mouse(c); ok("pointing shows a unit", sp.class_id == sp.ids[3]); await mouse(c, true); await secs(0.4); ok("clicking deploys it", m.is_player_alive() and m.player.class_id == sp.ids[3])
	print("DEPLOY ", mode, " ", "PASSED" if bad == 0 else "FAILED %d" % bad); get_tree().quit()
func _pad(b: int) -> InputEvent: var e := InputEventJoypadButton.new(); e.button_index = b; return e
func aims(m) -> void:
	for race in opt("races", "nhar").split(","):
		m.cfg.factions[0] = race; var cls: Array = Data.FACTIONS[race].classes + Data.FACTIONS[race].heroes; var sheet := Image.create(1280, 240 * cls.size(), false, Image.FORMAT_RGB8); var row := 0
		for id in cls:
			if m.is_player_alive(): m.player_switch_to_spectate()
			m.controller.spectating = false; m.controller.first_person = false; m._pending_player = {"class": id, "post": m.posts_of(0)[0]}; m._player_died_at = -99.0; m._try_player_spawn(); await secs(0.25)
			if not m.is_player_alive(): print("no spawn ", id); row += 1; continue
			m.player.hp = 99999.0; m.controller.view_pitch = 0.0
			for shot in 3:
				m.controller.first_person = shot > 0
				if shot != 1: Input.action_press("aim")
				else: Input.action_release("aim")
				await secs(0.45); await RenderingServer.frame_post_draw; var im := get_viewport().get_texture().get_image(); im.convert(Image.FORMAT_RGB8); im.resize(426, 240, Image.INTERPOLATE_BILINEAR); sheet.blit_rect(im, Rect2i(0, 0, 426, 240), Vector2i(shot * 427, row * 240))
				if id == cls[3]: await snap("aim_full_%d" % shot)
				if shot == 2 and not m.player.model.gun_hidden: print("FAIL gun still up ", id)
			Input.action_release("aim"); row += 1
		sheet.save_png("res://shots/aim_%s.png" % race); print("AIM ", race)
