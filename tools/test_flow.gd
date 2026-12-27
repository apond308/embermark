extends Node
## Walks through every screen, a match, pause, results and back. Run: tools/run.sh 120 --resolution 1280x720 res://tools/test_flow.tscn
var main: Node
var fails := 0
func ok(n: String, c: bool, info := "") -> void:
	if not c: fails += 1
	print("%s  %s %s" % ["PASS" if c else "FAIL", n, info])
func wait(s: float) -> void: await get_tree().create_timer(s, true, false, true).timeout
func press(action: String) -> void:
	for down in [true, false]:
		var e := InputEventAction.new(); e.action = action; e.pressed = down; Input.parse_input_event(e)
		await get_tree().process_frame; await get_tree().process_frame
func shot(n: String) -> void:
	RenderingServer.force_draw(false); get_viewport().get_texture().get_image().save_png("res://shots/core_flow_%s.png" % n)
func in_match() -> bool: return main.match_node != null and main.match_node.started and not main._loading_match
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	main = load("res://main.tscn").instantiate(); add_child(main); await wait(0.6)
	ok("starts on title", main.current == "title" and main.screen != null); shot("title")
	for s in ["instant", "campaign", "codex", "settings"]:
		main.screen.emit_signal("navigate", s, {}); await wait(0.5); ok("opens " + s, main.current == s and is_instance_valid(main.screen))
	main.navigate("match", {"map": "proving_ground", "factions": ["tidebound", "choir"], "player_team": 0, "bots_per_team": 6, "tickets": 40})
	await wait(0.05); shot("loading")
	while not in_match(): await get_tree().process_frame
	ok("match starts", main.screen == null and main.hud != null); await wait(1.5); shot("deploy")
	var m: Node = main.match_node
	m.request_player_spawn("tid_harpooner", "a"); await wait(1.0); ok("player in", m.is_player_alive()); shot("play")
	await press("toggle_view"); await wait(0.4); ok("first person", m.controller.first_person); shot("fp")
	await press("pause"); await wait(0.3); var t: float = m.elapsed; ok("pauses", get_tree().paused and main.pause_menu != null); shot("pause")
	await wait(0.5); ok("time stands still", is_equal_approx(m.elapsed, t))
	await press("pause"); await wait(0.3); ok("resumes", not get_tree().paused and main.pause_menu == null and m.elapsed > t)
	m.end_match(0, "tickets"); await wait(main.RESULT_DELAY + 1.0); ok("results shown", main.current == "results" and main.match_node == null and main.hud == null); shot("results")
	main.navigate("match", {"map": "proving_ground", "player_team": -1, "bots_per_team": 4}); await wait(0.1)
	while not in_match(): await get_tree().process_frame
	await wait(0.5); ok("spectator match", main.match_node.controller.spectating); main.navigate("title"); await wait(0.3)
	ok("back on title", main.current == "title" and main.match_node == null and not get_tree().paused)
	print("FLOW %s" % ("OK" if fails == 0 else "BROKEN")); get_tree().quit(fails)
