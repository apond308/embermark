extends Node
## One of two (or more) copies of the game that play a battle together. tools/test_online.sh starts them and compares what they saw.
##   --role=host|guest  --port=<n>  --people=<n>  --secs=<n>  --map=<id>  --bots=<n>  --tickets=<n>  --lag=<s>  --loss=<0..1>  --side=0|1
##   --ride (take vehicles)  --lobby (meet through the real lobby; the code travels in a file)  --quit-at=<s> (this copy leaves early)
var a := {"role": "host", "port": "7801", "people": "2", "secs": "60", "map": "windmill_steppe", "bots": "8", "tickets": "150", "lag": "0", "loss": "0", "side": "", "quit-at": "0", "file": "", "name": "", "wait": "0"}
var main: Node
var m: Node
var log_t := 0.0
var t := 0.0
var n_shots := 0
var my := {"kills": 0, "deaths": 0, "hurt": 0.0, "abilities": 0, "rides": 0, "hits": 0}
var stuck := 0.0
var last := Vector3.ZERO
var cap_msgs := 0
var began := false
var done := false
var ended := 0

func _ready() -> void:
	for s in OS.get_cmdline_user_args():
		var k := s.trim_prefix("--").get_slice("=", 0); a[k] = s.get_slice("=", 1) if s.contains("=") else "yes"
	process_physics_priority = -5
	main = load("res://main.tscn").instantiate(); add_child(main)
	Net.battle.lag = float(a.lag); Net.battle.loss = float(a.loss)
	Bus.unit_killed.connect(_on_killed); Bus.unit_damaged.connect(_on_damaged)
	Bus.ability_used.connect(func(u, _i): if u.is_player: my.abilities += 1)
	Bus.vehicle_entered.connect(func(_v, u): if u.is_player: my.rides += 1)
	Bus.match_ended.connect(func(r): ended += 1; print("END winner=%s reason=%s t=%.0f tickets=%s mine=%s" % [r.winner, r.reason, r.elapsed, r.tickets, r.stats.values().filter(func(s): return s.is_player)]); _after.call_deferred())
	Net.lost.connect(func(why): print("LOST ", why); finish(0 if a.get("expect-lost", "") != "" else 1))
	Net.entered.connect(func(): print("ENTERED code=%s me=%d page=%s" % [Net.code if a.has("show") else "-", Net.me, main.current]))
	await get_tree().process_frame
	if a.has("pics"): await snap("title"); main.show_screen("online"); await get_tree().create_timer(2.5).timeout; await snap("online")
	if a.role == "host":
		if a.has("lobby"): Net.listed = false; Net.open_room(); await Net.entered; FileAccess.open(a.file, FileAccess.WRITE).store_string(Net.code)
		elif not Net.open_direct(int(a.port)): print("FAIL port"); finish(1); return
		Net.set_terms({"map": a.map, "bots": int(a.bots), "tickets": int(a.tickets), "f0": a.get("f0", "tarrow"), "f1": a.get("f1", "vask")})
		while Net.people.size() < int(a.people): await get_tree().process_frame
		if a.side != "": Net.set_team(int(a.side))
		await get_tree().create_timer(1.0 if not a.has("pics") else 3.0).timeout; await snap("room")
		Net.begin()
		if a.has("flip"): await get_tree().create_timer(float(a.flip)).timeout; Net.call_off(); main.navigate("room"); print("CALLED OFF page=", main.current); await get_tree().create_timer(0.3).timeout; Net.begin()
	else:
		if a.has("lobby"):
			while not FileAccess.file_exists(a.file): await get_tree().create_timer(0.3).timeout
			await get_tree().create_timer(0.3).timeout; Net.join(FileAccess.get_file_as_string(a.file))
		else: await get_tree().create_timer(1.0 + float(a.wait)).timeout; Net.join_direct("127.0.0.1", int(a.port))
		await Net.entered
		if a.side != "": Net.set_team(int(a.side))
		await get_tree().create_timer(1.5).timeout; await snap("room")

## After a battle: with --again, look at the results, go back to the room and play a second one.
func _after() -> void:
	if not a.has("again") or ended > 1: finish(0); return
	await get_tree().create_timer(6.8).timeout
	print("RESULTS page=%s online=%s playing=%s" % [main.current, Net.online, Net.playing])
	if a.role == "host": main.navigate("room"); await get_tree().create_timer(0.5).timeout; print("ROOM page=%s people=%d" % [main.current, Net.people.size()]); Net.begin(); began = false; await get_tree().create_timer(9.0).timeout; print("SECOND page=%s started=%s units=%d" % [main.current, main.match_node != null and main.match_node.started, main.match_node.units.size() if main.match_node else 0]); finish(0)
	else: began = false; await get_tree().create_timer(9.0).timeout; print("SECOND page=%s started=%s units=%d alive=%s" % [main.current, main.match_node != null and main.match_node.started, main.match_node.units.size() if main.match_node else 0, main.match_node != null and main.match_node.is_player_alive()])

func _on_killed(u, k, _w) -> void:
	if u.is_player: my.deaths += 1
	elif k != null and is_instance_valid(k) and (k.get("is_player") == true or (m != null and m.is_player_alive() and m.player.vehicle != null and k == m.player.vehicle)): my.kills += 1
func _on_damaged(u, n, k, _w, _p) -> void:
	if u.is_player: my.hurt += n
	elif k != null and is_instance_valid(k) and k.get("is_player") == true: my.hits += 1

func finish(code: int) -> void:
	if done: return
	done = true
	if m != null and is_instance_valid(m):
		print("SUMMARY role=%s me=%s refused=%s sent=%d t=%.0f" % [a.role, my, Net.battle.refused, Net.battle.sent, m.elapsed])
	await get_tree().create_timer(0.6).timeout
	Net.close(); main.quit_game()

func _physics_process(delta: float) -> void:
	if done: return
	m = main.match_node
	if m == null or not m.started or m.over: return
	if not began: began = true; print("BEGAN page=%s t=%.2f units=%d" % [main.current, m.elapsed, m.units.size()])
	t += delta; log_t += delta
	if log_t >= (0.05 if a.role == "host" else 0.5) - 0.001:
		log_t = 0.0; var out := []
		for u in m.units: if is_instance_valid(u) and u.alive: out.append([u.nid, snappedf(u.global_position.x, 0.01), snappedf(u.global_position.y, 0.01), snappedf(u.global_position.z, 0.01), roundi(u.hp), u.team, 1 if u.vehicle != null else 0, u.person])
		var cars := []
		for v in m.vehicles: if is_instance_valid(v) and v.alive: cars.append([v.nid, snappedf(v.global_position.x, 0.01), snappedf(v.global_position.y, 0.01), snappedf(v.global_position.z, 0.01), roundi(v.hp), v.seats.filter(func(s): return s != null).size()])
		print("S ", JSON.stringify([snappedf(m.elapsed, 0.001), m.tickets, out, cars, m.posts.map(func(p): return p.team), m.combat.deployables.filter(func(d): return is_instance_valid(d) and d.alive).map(func(d): return d.nid)]))
	if t > float(a.secs) or (float(a["quit-at"]) > 0.0 and t > float(a["quit-at"])): finish(0); return
	if a.has("pics") and t >= 17.0 and t - delta < 17.0: main.open_pause()
	if a.has("pics"): for s in [6.0, 9.0, 12.0, 18.0]: if t >= s and t - delta < s: snap("t%d" % int(s))
	if a.has("wreck") and a.role == "host" and t >= 6.0 and t - delta < 6.0:      # one vehicle with a known attacker, one with nobody to blame
		var cars: Array = m.vehicles.filter(func(v): return is_instance_valid(v) and v.alive)
		for i in mini(2, cars.size()):
			var foes: Array = m.units.filter(func(u): return u.alive and u.team != cars[i].team)
			print("WRECKED ", cars[i].nid, " riders ", cars[i].seats.filter(func(s): return s != null).size()); cars[i].take_damage(99999.0, foes[0] if i == 0 and not foes.is_empty() else null, "")
	if a.has("idle"): return
	if a.has("cheat") and m.is_player_alive(): _cheat(); return
	if m.controller != null: m.controller.set_physics_process(false)
	if not m.is_player_alive():
		var posts: Array = m.open_posts(int(m.cfg.player_team))
		if not posts.is_empty() and fmod(t, 0.5) < delta: var cl: Array = Data.FACTIONS[m.faction_of(int(m.cfg.player_team))].classes; m.request_player_spawn(cl[int(t / 7.0) % cl.size()], posts[0])
		return
	_play(m.player, delta)

## A simple stand-in: walks at the enemy, shoots what it sees, uses everything it has.
func _play(u: Node, delta: float) -> void:
	var c: Dictionary = u.cmd; var foe = null; var bd := INF
	for e in m.units: if is_instance_valid(e) and e.alive and e.team != u.team and e.vehicle == null: var d: float = e.global_position.distance_to(u.global_position); if d < bd: bd = d; foe = e
	if u.vehicle != null:
		var v = u.vehicle; if not is_instance_valid(v): return
		var goal: Vector3 = foe.global_position if foe else Vector3.ZERO; var to: Vector3 = goal - v.global_position; var y := atan2(-to.x, -to.z); var p := asin(clampf(to.normalized().y, -1, 1)); c.use = fmod(t, 14.0) < 0.05
		if v.seat_of(u) == 0: v.cmd.throttle = 0.8; v.cmd.steer = clampf(-wrapf(y - v.yaw, -PI, PI) * 2.0, -1, 1); v.cmd.fire = bd < 80.0; v.cmd.aim_yaw = y; v.cmd.aim_pitch = p; v.cmd.lift = 0.4 if v.def.move == "flyer" and v.altitude < 8.0 else (-1.0 if fmod(t, 14.0) > 10.0 else 0.0)
		else: v.cmd.gunner_yaw = y; v.cmd.gunner_pitch = p; v.cmd.gunner_fire = bd < 60.0
		return
	c.use = false
	if a.has("ride"):
		var best = null; var vd := 70.0
		for v in m.vehicles: if is_instance_valid(v) and v.can_enter(u) and v.is_empty(): var d: float = v.global_position.distance_to(u.global_position); if d < vd: vd = d; best = v
		if best != null:
			var to: Vector3 = best.global_position - u.global_position; u.yaw = atan2(-to.x, -to.z); u.pitch = 0.0; c.move = Vector2(0, 1); c.sprint = false; c.fire = false; c.use = u.nearest_vehicle() != null and fmod(t, 0.5) < 0.25; c.jump = fmod(t, 1.7) < 0.1; return
	if foe == null: c.move = Vector2.ZERO; c.fire = false; return
	var eye: Vector3 = u.eye_pos(); var at: Vector3 = foe.center_pos(); var w: Dictionary = u.current_weapon()
	if w.def.kind == "projectile" and float(w.def.speed) > 0.0: at += foe.velocity * minf(eye.distance_to(at) / float(w.def.speed), 1.0)
	var see: bool = m.combat.line_of_sight(eye, at); var to := at - eye
	u.yaw = atan2(-to.x, -to.z); u.pitch = asin(clampf(to.normalized().y, -1, 1))
	c.fire = see and bd < 60.0 and (w.def.auto or fmod(t, 0.4) < 0.2); c.aim = see and bd > 25.0; c.move = Vector2(sin(t * 0.8) * 0.6, 1.0 if bd > 12.0 else -0.4); c.sprint = not see; c.jump = fmod(t, 4.0) < 0.1; c.crouch = see and fmod(t, 6.0) < 1.0
	c.grenade = see and bd < 30.0 and fmod(t, 5.0) < 0.1; c.ability = fmod(t, 3.0) < 0.1; c.reload = not see and fmod(t, 5.0) < 0.1; c.weapon = 1 if fmod(t, 25.0) > 20.0 else 0
	stuck = stuck + delta if u.global_position.distance_to(last) < 0.02 else 0.0; last = u.global_position
	if stuck > 1.0: c.move = Vector2(1, 0.2); if stuck > 2.0: stuck = 0.0

## Pictures of what this copy shows, with --pics (needs a window, so not headless).
func snap(name_: String) -> void:
	if not a.has("pics"): return
	RenderingServer.force_draw(false); await get_tree().process_frame; RenderingServer.force_draw(false)
	get_viewport().get_texture().get_image().save_png("res://shots/on_%s_%s.png" % [a.role, name_]); print("SNAP ", name_)

## A guest who lies: hits nobody fired, damage no weapon does, jumping across the map, requests that make no sense.
var lies := 0
func _cheat() -> void:
	lies += 1; var b: Node = Net.battle; var u: Node = m.player
	for e in m.units:
		if not is_instance_valid(e) or e.team == u.team: continue
		b._asks.append(["hit", e.nid, 99999.0, u.weapons[0].id, e.global_position, true]); b._asks.append(["hit", e.nid, 500.0, "ram", e.global_position, false]); b._asks.append(["shove", e.nid, Vector3(0, 900, 0)]); b._asks.append(["hurt", e.nid, 500.0, "fall"])
	match lies % 8:
		0: b._asks.append(["fire", 0, Vector3(NAN, 0, 0), Vector3(1, 0, 0), 0.0, 1])
		1: b._asks.append(["fire", "x", 3]); b._asks.append([]); b._asks.append([7, 7]); b._asks.append([null])
		2: for i in 30: b._asks.append(["fire", b._weapons.find(u.weapons[0].id), u.eye_pos(), u.aim_dir(), 0.0, i])
		3: b._asks.append(["spawn", "nobody", "nowhere"]); b._asks.append(["spawn", {}, []]); b._asks.append(["use", 1]); b._asks.append(["use", -5]); b._asks.append(["ability"]); b._asks.append(["mend", 1, "frag"])
		4: b._state.rpc_id(1, PackedByteArray([1, 2, 3])); b._state.rpc_id(1, PackedByteArray()); var z := PackedByteArray(); z.resize(39); z.fill(255); b._state.rpc_id(1, z)
		5: b._loaded.rpc_id(1, -4); Net._ask_team.rpc_id(1, 99); Net._hello.rpc_id(1, "again", "1")
		6: b._events.rpc_id(1, [["end", {}, []]]); Net._halt.rpc_id(1); Net._begin.rpc_id(1, {"map": "x"})
	u.global_position = Vector3(randf_range(-60, 60), 30.0, randf_range(-60, 60))
