extends Node
## Measures how bots notice and fight people.
## --what=notice : one bot, one motionless target at set distances. Prints seconds until the first shot (12 s = never).
## --what=duel   : the player's soldier is run by an ordinary bot brain in a real battle, so enemies treat it as human. Prints its kills and deaths.
## tools/run.sh 60 --headless --fixed-fps 60 res://tools/test_senses.tscn -- --auto=proving_ground --class=con_warden --bots=1 --what=notice
## tools/run.sh 60 --headless --fixed-fps 60 res://tools/test_senses.tscn -- --auto=proving_ground --class=con_warden --bots=12 --tickets=900 --what=duel --secs=240
var main: Node
var shots := {}
var kd := [0, 0]
var why := {}
func opt(k: String, d := "") -> String:
	for a in OS.get_cmdline_user_args(): if a.begins_with("--" + k + "="): return a.trim_prefix("--" + k + "=")
	return d
func ticks(n: int) -> void: for i in n: await get_tree().physics_frame
func _ready() -> void:
	main = load("res://main.tscn").instantiate(); add_child(main)
	Bus.shot_fired.connect(func(who, _w, _p, _d): if who != null and is_instance_valid(who): shots[who.get_instance_id()] = shots.get(who.get_instance_id(), 0) + 1)
	while main.match_node == null or not main.match_node.started: await get_tree().process_frame
	if opt("what") == "duel": await duel(main.match_node)
	else: await notice(main.match_node)
	get_tree().quit()
func duel(m) -> void:
	m.controller.set_physics_process(false); var t := 0.0; var end := float(opt("secs", "240"))
	Bus.unit_killed.connect(func(u, k, _w):
		var a = m._attacker_unit(k)
		if u.is_player:
			kd[1] += 1; var w := str(_w) + (" from a vehicle" if a != null and a.vehicle != null else ""); why[w] = why.get(w, 0) + 1
		elif a != null and a.is_player and u.team != a.team: kd[0] += 1)
	while t < end and not m.over:
		await get_tree().physics_frame; t += 1.0 / 60.0
		if fmod(t, 20.0) < 1.0 / 60.0: print("DUEL %3d s  kills %d deaths %d   killed by %s" % [t, kd[0], kd[1], why])
		if not m.is_player_alive(): main._auto_deploy()
		elif m.player.brain == null: m.ai._adopt(m.player); m.player.brain.skill = 0.5  # the same stand-in on every setting
func notice(m) -> void:
	var d = m.ai
	for i in 900:
		await ticks(1)
		if m.units.any(func(x): return is_instance_valid(x) and x.alive and x.team != int(m.cfg.player_team) and x.grounded and x.def.role == "assault"): break
	d.enabled = false
	while not m.is_player_alive(): main._auto_deploy(); await ticks(10)
	var u = m.player; m.controller.set_physics_process(false); var bot = null
	for x in m.units: if is_instance_valid(x) and x.alive and x.team != u.team and x.def.role == "assault": bot = x
	if bot == null: print("no bot"); return
	Bus.unit_killed.connect(func(x, k, w): if x == bot or x == u: print("DIED %s by %s with %s at %s" % ["bot" if x == bot else "player", k, w, x.global_position]))
	for x in m.units: if x != bot and x != u and is_instance_valid(x): x.global_position = Vector3(0, -900, 0); x.set_physics_process(false)
	for v in m.vehicles: v.global_position += Vector3(0, 600, 0); v.set_physics_process(false)
	d.now = m.elapsed; d._refresh()
	for c in [[8, 0.0, ""], [20, 0.0, ""], [40, 0.0, ""], [40, 0.0, "crouched"], [40, 0.0, "running"], [40, 0.0, "shooting"], [75, 0.0, ""], [75, 0.0, "shooting"], [20, 1.1, ""], [10, 3.1, ""]]:
		var res := []; var saw := []
		for rep in 5:
			var a := Vector3.INF; var b := Vector3.INF
			for tr in 400:
				a = m.nav.random_near(Vector3.ZERO, 60.0, 1.0); b = a + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * float(c[0]); b = m.nav.closest(b) + Vector3.UP * 0.1
				if absf(a.distance_to(b) - c[0]) < c[0] * 0.08 and absf(a.y - b.y) < 4.0 and d.clear(a + Vector3.UP * 1.6, b + Vector3.UP * 1.0, null): break
				b = Vector3.INF
			if b == Vector3.INF: continue
			u.global_position = b; u.max_hp = 9999.0; u.hp = 9999.0; u.set_physics_process(false); u.crouching = c[2] == "crouched"; u.velocity = Vector3(6, 0, 0) if c[2] == "running" else Vector3.ZERO; bot.hp = bot.max_hp; bot.brain.squad = {}; bot.last_attacker = null
			var br = load("res://scripts/ai/bot_brain.gd").new(); d.now = m.elapsed; br.setup(bot, d); br.skill = d.difficulty; br.goal = {"kind": "defend", "post": null, "pos": a}; br.state = "hold"; br.scan_at = INF
			var to := b - a; var yaw := atan2(-to.x, -to.z) + float(c[1]); br.scan_yaw = yaw; bot.yaw = yaw; bot.pitch = 0.0; for w in bot.weapons: w.mag = int(w.def.mag); w.reloading_until = 0.0
			shots.erase(bot.get_instance_id()); var t := 0.0; var think := 0.0; var seen := 12.0
			while t < 12.0 and not shots.has(bot.get_instance_id()):
				m._oob.clear(); bot._vy = 0.0; u._vy = 0.0; bot.hp = bot.max_hp; u.hp = u.max_hp; if not is_instance_valid(bot) or not bot.alive: print("bot lost"); return
				if c[2] == "shooting": d._loud[u.get_instance_id()] = m.elapsed
				d.now = m.elapsed; bot.global_position = a; u.global_position = b; bot.velocity = Vector3.ZERO
				if t >= think: think = t + 0.2; d._refresh(); br.goal.pos = a; br.think(0.2); if br.target != null: seen = minf(seen, t)
				br.drive(1.0 / 60.0); await get_tree().physics_frame; t += 1.0 / 60.0
			res.append(t); saw.append(seen)
		res.sort(); saw.sort(); print("NOTICE %3d m %s%s  noticed %.1f s, fired %.1f s   (%s)" % [c[0], "ahead" if c[1] == 0.0 else ("to the side" if c[1] < 2.0 else "behind"), ", " + c[2] if c[2] != "" else "", saw[saw.size() / 2] if saw.size() else -1.0, res[res.size() / 2] if res.size() else -1.0, ", ".join(res.map(func(r): return "%.1f" % r))])
