extends Node
## Headless checks of the core rules. Run: tools/run.sh 120 --headless res://tools/test_core.tscn
var m
var fails := 0
var seen := {}
func ok(name_: String, cond: bool, info := "") -> void:
	if not cond: fails += 1
	print("%s  %s %s" % ["PASS" if cond else "FAIL", name_, info])
func secs(t: float) -> void:
	var stop: float = m.elapsed + t
	while m.elapsed < stop and not m.over: await get_tree().physics_frame
func fresh(cfg := {}):
	if m != null: remove_child(m); m.free()
	m = load("res://scripts/core/match.gd").new()
	var c := {"map": "proving_ground", "bots_per_team": 0, "player_team": 0}; c.merge(cfg, true)
	m.setup(c); add_child(m)
	await m.ready_to_start
	if m.ai != null: m.ai.enabled = false
	m.start()
func put(cls: String, team: int, pos: Vector3): return m.spawn_unit(cls, team, m.kit.on_ground(pos.x, pos.z, 0.1), 0.0)
func _ready() -> void:
	load("res://scripts/core/input_setup.gd").ensure()
	Engine.time_scale = 6.0; Engine.physics_ticks_per_second = 360; Engine.max_physics_steps_per_frame = 60
	Bus.post_neutralized.connect(func(p, t): seen["neutral_" + p.id] = m.elapsed)
	Bus.post_captured.connect(func(p, t): seen["cap_%s_%d" % [p.id, t]] = m.elapsed)
	Bus.hero_ready.connect(func(t, h): seen["hero_%d" % t] = h)
	Bus.match_ended.connect(func(r): seen["end"] = r)
	await fresh()
	ok("posts", m.posts.size() == 3); ok("input", InputMap.has_action("fire") and InputMap.action_get_events("move_forward").size() == 3)
	# capture of a neutral post: 10 s for one soldier
	var c = m.post_by_id("c"); var cp: Vector3 = c.global_position
	var a = put("con_warden", 0, cp + Vector3(3, 0, 0))
	await secs(5.0); ok("part taken", absf(c.progress - 5.0 / 8.0) < 0.06, str(c.progress))
	var b = put("fer_riveter", 1, cp + Vector3(-3, 0, 0)); await secs(1.0); var held: float = c.progress; await secs(2.0)
	ok("contested freezes", c.contested and absf(c.progress - held) < 0.001)
	b.die(null, ""); await secs(5.5); ok("captured", c.team == 0 and seen.has("cap_c_0")); ok("capture credited", m.stats[a.get_instance_id()].captures == 1 and m.team_score[0] >= 25)
	# four attackers strip it faster than one
	a.die(null, ""); var t0: float = m.elapsed
	for i in 4: put("fer_riveter", 1, cp + Vector3(3, 0, 0).rotated(Vector3.UP, i * 1.5))
	await secs(14.0); ok("squad flips post", c.team == 1, "neutral after %.1f, taken after %.1f" % [seen.get("neutral_c", 999.0) - t0, seen.get("cap_c_1", 999.0) - t0])
	# drain: B now holds 2 of 3
	var before: int = m.tickets[0]; await secs(12.2); ok("drain", before - m.tickets[0] == 3, "%d -> %d" % [before, m.tickets[0]])
	# the counter is everyone the army has left: a death takes one off, a spawn does not
	await fresh(); var u = put("con_warden", 0, Vector3(0, 0, 30)); ok("spawn costs nothing", m.tickets[0] == 150)
	var nm: String = u.unit_name; u.die(null, ""); ok("death costs one", m.tickets[0] == 149); var u2 = put("con_warden", 0, Vector3(0, 0, 30))
	ok("replacement costs nothing", m.tickets[0] == 149); ok("row inherited", u2.unit_name == nm and m.stats[u2.get_instance_id()].deaths == 1 and m.stats.size() == 1)
	# heroes
	ok("no hero yet", m.hero_available(0).is_empty() and m.spawn_unit("hero_marrow", 0, Vector3(0, 1, 30), 0.0) == null)
	m.add_score(u2, 500); ok("hero unlocked", m.hero_available(0).size() == 2 and seen.has("hero_0"))
	var h = put("hero_tansy", 0, Vector3(3, 0, 30)); ok("hero spawned once", h != null and h.is_hero and m.hero_available(0).is_empty())
	# bounds
	var wide: AABB = m.kit.bounds; m.kit.bounds = AABB(Vector3(-20, -40, -20), Vector3(40, 160, 40)); h.global_position = m.kit.on_ground(8, 12, 0.2); await secs(7.0); ok("8 s grace", u2.alive); await secs(1.6); ok("deserter dies", not is_instance_valid(u2) or not u2.alive)
	m.kit.bounds = wide; h.global_position.y = m.kit.kill_y - 5; await secs(0.6); ok("void kills", not is_instance_valid(h) or not h.alive)
	# player
	ok("enemy post refused", not m.request_player_spawn("con_warden", "b")); ok("wrong class refused", not m.request_player_spawn("fer_riveter", "a"))
	ok("player deploys", m.request_player_spawn("con_warden", "a") and m.is_player_alive()); var pl = m.player
	await secs(0.5); Input.action_press("move_forward"); Input.action_press("sprint"); var p0: Vector3 = pl.global_position
	await secs(1.5); var moved: Vector3 = pl.global_position - p0; var fwd := Vector3(-sin(m.controller.view_yaw), 0, -cos(m.controller.view_yaw))
	Input.action_release("move_forward"); Input.action_release("sprint"); ok("input drives player", moved.length() > 4.0 and moved.normalized().dot(fwd) > 0.8, "moved %.1f m" % moved.length())
	pl.die(null, ""); await secs(0.2); ok("player cleared", m.player == null); ok("spawn held back", m.request_player_spawn("con_warden", "a") and not m.is_player_alive() and m.player_respawn_in() > 1.0)
	await secs(3.2); ok("held spawn arrives", m.is_player_alive() and m.stats[m.player.get_instance_id()].deaths == 1)
	m.player_switch_to_spectate(); ok("spectate", m.player == null and m.controller.spectating)
	# spawn points stand clear
	var bad := 0
	for p in m.posts:
		for i in 40:
			var s: Vector3 = m.spawn_point(p); var d := Vector2(s.x - p.global_position.x, s.z - p.global_position.z).length()
			if d < 1.5 or d > p.radius or absf(s.y - p.global_position.y) > 1.0: bad += 1
	ok("spawn points", bad == 0, "bad=%d" % bad)
	# wipe
	for x in m.units.duplicate(): x.die(null, "")
	m.post_by_id("a").team = -1; seen.erase("end"); await secs(17.0); ok("wipe loses", m.over and seen.has("end") and seen.end.winner == 1 and seen.end.reason == "wipe", "t=%.1f" % m.elapsed)
	await fresh({"tickets": 2}); 
	ok("one place kept for the player", put("con_warden", 0, Vector3(0, 0, 30)) != null and put("con_warden", 0, Vector3(4, 0, 30)) == null and m.player_may_deploy())
	ok("player takes it", m.request_player_spawn("con_warden", "a") and m.is_player_alive() and m.alive_count(0) == 2 and not m.player_may_deploy())
	m.post_by_id("c").team = 1; m.post_by_id("b").team = 1; await secs(8.0); ok("drain spares the living", m.tickets[0] == 2 and not m.over)
	m.player.die(null, ""); await secs(3.5); ok("player out, army fights on", m.tickets[0] == 1 and not m.over and m.controller.spectating and not m.request_player_spawn("con_warden", "a"))
	for x in m.units.duplicate(): if x.team == 0: x.die(null, "")
	ok("last soldier down loses", m.over and m.result.winner == 1 and m.tickets[0] == 0 and m.alive_count(0) == 0)
	print("CORE %s, %d failed" % ["OK" if fails == 0 else "BROKEN", fails]); get_tree().quit(fails)
