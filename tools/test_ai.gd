extends Node3D
## AI battle test on the real match. Args after --: --map= --f=a,b --bots= --secs= --speed= --shots=1 --diff= --tickets= --hero
## Stand-ins are used only for systems whose files do not exist yet.
var m
var secs := 60.0
var shots := false
var next := 5.0
var cam: Camera3D
var hits := 0
var fired := 0
var kills_by := {}
var kinds := {}
var abil := {}
var caps := 0
var veh_kills := 0
var shot_i := 0
var worst := 0.0
var last_t := 0.0
var stuck := {}
var falls := {}
var drive_t := {}
var entered := {}
var lost := []

func _ready() -> void:
	var a := {"map": "proving_ground", "f": "concord,syndicate", "bots": "12", "secs": "60", "speed": "1", "shots": "0", "diff": "0.5", "tickets": "200"}
	for s in OS.get_cmdline_user_args():
		var kv := s.trim_prefix("--").split("=")
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	secs = float(a.secs); shots = a.shots == "1"; Engine.time_scale = float(a.speed)
	Engine.max_physics_steps_per_frame = maxi(8, int(ceil(float(a.speed))) * 4)
	Bus.shot_fired.connect(func(_s, w, _p, _d): fired += 1; kinds[w] = kinds.get(w, 0) + 1)
	Bus.unit_damaged.connect(func(_u, _a, _b, _w, _h): hits += 1)
	Bus.unit_killed.connect(func(u, _k, w):
		kills_by[w] = kills_by.get(w, 0) + 1
		if w == "" and u.brain != null: print("  FELL %s %s at %s state=%s press=%s dodge=%s ability=%s last=%s" % [u.class_id, u.is_hero, u.global_position.round(), u.brain.state, u.brain.pressing, m.elapsed - u.brain.dodge_until < 3.0, u.def.ability, falls.get(u.get_instance_id(), "?")]))
	Bus.ability_used.connect(func(_u, i): abil[i] = abil.get(i, 0) + 1)
	Bus.post_captured.connect(func(p, t): caps += 1; print("  %.0fs captured %s by %d" % [m.elapsed, p.id, t]))
	Bus.vehicle_destroyed.connect(func(v, k): veh_kills += 1; lost.append("%s@%.0fs by %s" % [v.vid, m.elapsed, k.get("class_id") if k != null else "accident"]))
	Bus.vehicle_entered.connect(func(v, _u): entered[v.vid] = entered.get(v.vid, 0) + 1)
	var ins = load("res://scripts/core/input_setup.gd")
	if ins != null:
		for fn: String in ["install", "setup", "apply", "ensure", "run"]:
			if ins.has_method(fn): ins.call(fn); break
	m = load("res://scripts/core/match.gd").new()
	m.setup({"map": a.map, "factions": Array(a.f.split(",")), "player_team": -1, "bots_per_team": int(a.bots), "difficulty": float(a.diff), "tickets": int(a.tickets)})
	add_child(m)
	if m.has_signal("ready_to_start"): await m.ready_to_start
	if m.combat == null:
		print("(using stand-in combat)")
		m.combat = load("res://tools/test_ai_combat.gd").new(); m.combat.setup(m); m.add_child(m.combat)
	print("NAV ready=%s bake=%dms %s hull=%s" % [m.nav.is_ready(), m.nav.bake_ms, m.nav.stats, m.nav.hull_ready()])
	if a.has("hero"): m.hero_unlocked_at = [0.0, 0.0]
	_check_routes()
	m.start()
	cam = Camera3D.new(); cam.far = 900; add_child(cam); cam.make_current()

func _check_routes() -> void:
	for p in m.posts:
		for q in m.posts:
			if p == q: continue
			var r: PackedVector3Array = m.nav.path(p.global_position, q.global_position)
			var e := r[r.size() - 1]
			if e.distance_to(q.global_position) > 4.0: print("  UNREACHABLE %s -> %s ends %.1f m short" % [p.id, q.id, e.distance_to(q.global_position)])

func _physics_process(_d: float) -> void:
	if m == null or not m.started or m.ai == null: return
	for v in m.vehicles:
		if not is_instance_valid(v) or not v.alive or v.seats[0] == null: continue
		var k: String = v.def.move + ":" + v.def["class"]
		if not drive_t.has(k): drive_t[k] = {"secs": 0.0, "dist": 0.0, "jam": 0.0, "max_alt": 0.0}
		drive_t[k].secs += _d; drive_t[k].dist += v.speed_now() * _d
		if v.speed_now() < 0.4 and absf(v.cmd.throttle) > 0.3: drive_t[k].jam += _d
		if v.def.move == "flyer": drive_t[k].max_alt = maxf(drive_t[k].max_alt, v.altitude)
	for b in m.ai.brains:
		if not b.valid(): continue
		if b.unit.grounded: falls[b.unit.get_instance_id()] = "%s %s press=%s dodge=%s roll=%s path=%d/%d wish=%s jump=%s knocked=%s" % [b.position().round(), b.state, b.pressing, m.elapsed < b.dodge_until, b.unit.rolling, b.path_i, b.path.size(), b.wish.snappedf(0.1), m.elapsed < b.jump_until, m.elapsed < b.unit._launch_until]

func _process(_d: float) -> void:
	if m == null or not m.started: return
	cam.make_current()
	var focus := Vector3.ZERO; var best = null
	for b in m.ai.brains:
		if b.valid() and (b.state == "fight" or best == null): best = b
	if best != null and Engine.get_frames_drawn() % 240 == 0 or cam.position == Vector3.ZERO:
		if best != null:
			focus = best.position()
			var y: float = best.unit.yaw
			cam.position = focus + Vector3(sin(y) * 8, 5, cos(y) * 8) + Vector3(cos(y), 0, -sin(y)) * 3
			cam.look_at(focus + Vector3(-sin(y) * 10, 0, -cos(y) * 10))
	if m.elapsed > next:
		next += 10.0
		print(m.stats_line())
		print("  ", m.ai.debug_line())
		if shots:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("res://shots/ai_%d.png" % shot_i); shot_i += 1
	if m.elapsed > secs or m.over:
		print("RESULT t=%.0f fired=%d hits=%d kills=%s caps=%d veh_destroyed=%d abilities=%s tickets=%s over=%s" % [m.elapsed, fired, hits, kills_by, caps, veh_kills, abil, m.tickets, m.over])
		print("  weapons=", kinds)
		print("  entered=", entered, " lost=", lost)
		for k in drive_t: print("  drive %s: %.0f s, avg %.1f m/s, jammed %.0f s, max alt %.0f" % [k, drive_t[k].secs, drive_t[k].dist / maxf(drive_t[k].secs, 0.01), drive_t[k].jam, drive_t[k].max_alt])
		print("  ", m.ai.debug_line())
		get_tree().quit()
