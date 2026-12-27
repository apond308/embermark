extends Node
## Player control of the real vehicles, plus pad spawning. Run: tools/run.sh 100 --resolution 1280x720 res://tools/test_ride.tscn
var m; var fails := 0
func ok(n: String, c: bool, info := "") -> void:
	if not c: fails += 1
	print("%s  %s %s" % ["PASS" if c else "FAIL", n, info])
func secs(t: float) -> void:
	var stop: float = m.elapsed + t
	while m.elapsed < stop: await get_tree().physics_frame
func shot(n: String) -> void:
	RenderingServer.force_draw(false); get_viewport().get_texture().get_image().save_png("res://shots/core_ride_%s.png" % n)
func _ready() -> void:
	load("res://scripts/core/input_setup.gd").ensure()
	m = load("res://scripts/core/match.gd").new(); m.setup({"map": "proving_ground", "bots_per_team": 0, "player_team": 0}); add_child(m)
	await m.ready_to_start
	if m.ai: m.ai.enabled = false
	m.start(); await secs(0.8)
	ok("pads fill", m.vehicles.size() == 3, str(m.vehicles.map(func(v): return "%s/%d" % [v.vid, v.team])))
	m.request_player_spawn("con_warden", "a"); await secs(0.3); var u = m.player; var c = m.controller
	for cls in ["scout", "flyer"]:
		var v = null
		for x in m.vehicles: if x.def["class"] == cls: v = x
		u.global_position = v.global_position + v.global_basis.x * (v.def.size.x * 0.5 + 1.0) + Vector3.UP * 0.3; await secs(0.4)
		Input.action_press("use"); await secs(0.1); Input.action_release("use"); await secs(0.4); ok(cls + " enter", u.vehicle == v); if u.vehicle == null: continue
		var p0: Vector3 = v.global_position
		Input.action_press("move_forward"); if cls == "flyer": Input.action_press("jump")
		await secs(2.0); shot(cls); ok(cls + " moves", p0.distance_to(v.global_position) > 8.0, "%.0f m, up %.1f" % [p0.distance_to(v.global_position), v.global_position.y - p0.y])
		Input.action_release("move_forward"); Input.action_release("jump")
		if cls == "scout":
			await secs(1.5); Input.action_press("use"); await secs(0.1); Input.action_release("use"); await secs(0.4); ok("scout exit", u.vehicle == null and u.alive)
			var pad: Dictionary = m._pads[0]; v.take_damage(1e6, null, ""); await secs(0.5); ok("wreck leaves list", not m.vehicles.has(v) and pad.vehicle == null)
			await secs(28.0); ok("not back early", pad.vehicle == null); await secs(3.0); ok("back after 30 s", pad.vehicle != null)
	print("RIDE %s" % ("OK" if fails == 0 else "BROKEN")); get_tree().quit(fails)
