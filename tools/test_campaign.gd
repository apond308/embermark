extends Node
## Plays one campaign turn through the real pages: sets the table, buys an asset, strikes a world, fights the battle with a deployed
## player soldier left to stand, and follows the result back to the table. Uses its own save file.
## tools/run.sh 170 --headless --fixed-fps 60 res://tools/test_campaign.tscn -- --speed=8      (add --shot-pages in a window for pictures)
const State := preload("res://scripts/ui/campaign_state.gd")
var main: Node
var bad := 0

func check(what: String, ok: bool, got: Variant = "") -> void:
	print(("ok   " if ok else "FAIL ") + what + ("" if str(got) == "" else "  [" + str(got) + "]")); bad += 0 if ok else 1

func press(start: String) -> bool:
	for b: Button in main.screen.find_children("*", "Button", true, false):
		if b.text.begins_with(start) or b.text.contains(start): b.pressed.emit(); return true
	return false

func wait_for(f: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < end:
		if f.call(): return true
		await get_tree().process_frame
	return false

func snap(n: String) -> void:
	if not "--shot-pages" in OS.get_cmdline_user_args(): return
	await get_tree().create_timer(0.8, true, false, true).timeout
	await RenderingServer.frame_post_draw; get_viewport().get_texture().get_image().save_png("res://shots/campaign_%s.png" % n)

func _ready() -> void:
	State.path = "user://campaign_test.json"; State.erase()
	main = load("res://main.tscn").instantiate(); add_child(main); await get_tree().process_frame
	main.navigate("campaign"); await get_tree().process_frame
	check("begin button", press("Begin the campaign")); await get_tree().process_frame; await snap("table")
	var s: Dictionary = State.read(); check("save written", not s.is_empty() and s.phase == "attack")
	var goal: String = State.reachable(s, s.us)[0]; main.screen._on_pick(goal); await get_tree().process_frame
	check("asset bought", press("+40 reinforcements")); await get_tree().process_frame; await snap("asset"); check("strike button", press("Strike"))
	check("battle marked live", State.read().live)
	check("battle started", await wait_for(func(): return main.match_node != null and not main._loading_match, 60.0))
	var m = main.match_node; if m == null: return finish()
	check("uneven tickets", m.start_tickets[0] >= 190 and m.start_tickets[1] < 190, m.start_tickets); check("map is the target", m.cfg.map == goal, goal)
	var died := [0]; Bus.unit_killed.connect(func(u, _k, _w): if u == m.player: died[0] += 1)
	var last := 0
	while is_instance_valid(m) and not m.over:
		if not m.is_player_alive() and not m.posts_of(0).is_empty(): m.request_player_spawn(Data.FACTIONS[s.us].classes[0], m.open_posts(0)[0])
		if int(m.elapsed) / 60 > last: last = int(m.elapsed) / 60; print("  t=%d tickets=%s posts=%d-%d" % [int(m.elapsed), m.tickets, m.posts_of(0).size(), m.posts_of(1).size()])
		await get_tree().process_frame
	var won: bool = m.result.winner == 0
	print("  result: ", {"winner": m.result.winner, "reason": m.result.reason, "tickets": m.result.tickets, "time": int(m.elapsed)})
	check("results page", await wait_for(func(): return main.current == "results", 30.0)); await snap("results")
	var after: Dictionary = State.read()
	check("save resolved", not after.live and int(after.won) + int(after.lost) == 1); check("world changed hands only if won", (after.owners[goal] == s.us) == won)
	check("back to the table", press("Back to the table")); await get_tree().process_frame; check("table shown", main.current == "campaign"); await snap("after")
	print("  player deaths ", died[0], "  log: ", after.log); finish()

func finish() -> void:
	State.erase(); print("CAMPAIGN TEST ", "PASSED" if bad == 0 else "FAILED %d" % bad); get_tree().quit()
