extends Node3D
## Combat test bench on proving_ground with stand-in match, units and vehicles.
## tools/run.sh 120 --resolution 1280x720 res://tools/test_combat.tscn -- [--only=logic|shots|perf]
class FakeMatch extends Node3D:
	var cfg := {"factions": ["concord", "syndicate"]}
	var kit
	var units: Array = []
	var vehicles: Array = []
	var posts: Array = []
	var combat: Node
	var player = null
	var elapsed := 0.0
	func _physics_process(d: float) -> void: elapsed += d
	func faction_of(t: int) -> String: return cfg.factions[clampi(t, 0, 1)]
	func team_color(t: int) -> Color: return Color("cdc6b6") if t < 0 else Data.FACTIONS[faction_of(t)].color
class FakeVehicle extends CharacterBody3D:
	var def := {}
	var vid := ""
	var team := 0
	var hp := 1400.0
	var max_hp := 1400.0
	var alive := true
	var seats: Array = [null]
	func take_damage(a: float, _b, _c: String, _d := Vector3.ZERO, _e := false) -> void: hp -= a
	func repair(a: float) -> void: hp = minf(max_hp, hp + a)

var m: FakeMatch
var c: Node
var cam: Camera3D
var fails := 0
var checks := 0

func _ready() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="): only = a.trim_prefix("--only=")
	m = FakeMatch.new(); add_child(m)
	for n in ["World", "Units", "Vehicles", "Projectiles", "Fx"]:
		var h := Node3D.new(); h.name = n; m.add_child(h)
	m.kit = load("res://scripts/world/map_kit.gd").new(m.get_node("World"), 7)
	load("res://scripts/maps/proving_ground.gd").new().build(m.kit); m.kit.finish()
	cam = Camera3D.new(); cam.fov = 60; add_child(cam); cam.position = Vector3(30, 3, 34); cam.look_at(Vector3(30, 1, 20))
	await ticks(3)
	c = load("res://scripts/combat/combat.gd").new(); m.combat = c; c.setup(m); m.add_child(c)
	await ticks(3)
	if only in ["", "logic"]: await logic()
	if only in ["", "shots"]: await pictures()
	if only in ["", "perf"]: await perf()
	print("RESULT checks=%d fails=%d" % [checks, fails])
	get_tree().quit()

func ticks(n: int) -> void:
	for i in n: await get_tree().physics_frame
func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond: fails += 1
	print("%s %s" % ["ok  " if cond else "FAIL", what])

func unit(cls: String, team: int, pos: Vector3, yaw := 0.0):
	var u = load("res://scripts/units/unit.gd").new()
	u.setup(m, cls, team, false); u.position = m.kit.on_ground(pos.x, pos.z, pos.y + 0.05); u.yaw = yaw
	m.units.append(u); m.get_node("Units").add_child(u)
	if u.model == null:
		var mi := MeshInstance3D.new(); var cm := CapsuleMesh.new(); cm.radius = 0.35; cm.height = u.def.height; mi.mesh = cm; mi.position.y = cm.height / 2
		var mat := StandardMaterial3D.new(); mat.albedo_color = Data.FACTIONS[u.faction].color; mi.material_override = mat; u.add_child(mi)
	Bus.unit_spawned.emit(u)
	return u
func vehicle(vid: String, team: int, pos: Vector3):
	var v := FakeVehicle.new(); v.vid = vid; v.def = Data.VEHICLES[vid]; v.team = team; v.collision_layer = 4; v.collision_mask = 0
	var cs := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = v.def.size; cs.shape = b; cs.position.y = b.size.y / 2; v.add_child(cs)
	var mi := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = b.size; mi.mesh = bm; mi.position = cs.position; v.add_child(mi)
	v.position = m.kit.on_ground(pos.x, pos.z); m.vehicles.append(v); m.get_node("Vehicles").add_child(v)
	return v
func reset() -> void:
	for l in [m.units, m.vehicles, c.deployables.duplicate()]:
		for n in l:
			if is_instance_valid(n): n.queue_free()
	m.units.clear(); m.vehicles.clear(); c.deployables.clear(); c.shots.clear(); c.abilities._active.clear()
	await ticks(3)
func shoot(u, w: String, target: Vector3) -> void:
	c.fire(u, w, u.eye_pos(), (target - u.eye_pos()).normalized(), u.team, {"attacker": u, "spread_mult": 0.0})
func use(u, ability: String) -> bool:
	u.def = u.def.duplicate(); u.def.ability = ability
	return c.use_ability(u)

func logic() -> void:
	var o := Vector3(30, 0, 30)
	for w: String in Data.WEAPONS:
		var d: Dictionary = Data.WEAPONS[w]
		await reset()
		var dist := 3.0 if d.kind == "melee" else 9.0
		var a = unit("con_warden", 0, o); var e = unit("fer_driller", 1, o + Vector3(0, 0, -dist)); a.aiming = true
		var friend = unit("con_warden", 0, o + Vector3(0, 0, -1.6 if d.kind != "melee" else 1.0))
		await ticks(8)
		e.max_hp = 9000.0; e.hp = 9000.0; a.aiming = true
		if d.kind == "thrown": a.pitch = 0.05; c.throw_grenade(a)
		else: shoot(a, w, c.center_of(e) + Vector3.UP * (0.25 if d.gravity > 4.0 else 0.0))
		await ticks(170 if d.kind == "thrown" else 40)
		ok(e.hp < 9000.0 and friend.hp == friend.max_hp, "%s dealt %.0f, friend untouched" % [w, 9000.0 - e.hp])
	# headshots
	await reset()
	var a = unit("con_longbough", 0, o); var e = unit("fer_driller", 1, o + Vector3(0, 0, -20)); await ticks(8); a.aiming = true
	e.hp = 9000.0; shoot(a, "longbough", e.head_pos()); await ticks(3)
	ok(absf(9000.0 - e.hp - 78 * 2.5 * float(e.mods.get("head", 1.0))) < 1.0, "headshot x2.5, less the hard hat -> %.0f" % (9000.0 - e.hp))
	# vehicle multiplier and splash exclusion
	var v = vehicle("fer_crucible", 1, o + Vector3(-9, 0, -14)); await ticks(3); v.hp = 1400.0
	shoot(a, "thorn_mortar", c.center_of(v) + Vector3.UP * 1.2); await ticks(60)
	ok(absf((1400.0 - v.hp) - (90 + 55) * 3.0) < 2.0, "mortar on hull -> %.0f (expected 435)" % (1400.0 - v.hp))
	var h0: float = v.hp; shoot(a, "amber_repeater", c.center_of(v)); await ticks(20)
	ok(absf(h0 - v.hp - Data.WEAPONS.amber_repeater.damage * 0.25) < 0.1, "rifle on hull -> %.2f" % (h0 - v.hp))
	# owner takes half, walls stop blasts
	await reset()
	a = unit("con_warden", 0, o); e = unit("fer_driller", 1, o + Vector3(1, 0, 0)); await ticks(8); a.hp = 1000.0; e.hp = 1000.0
	c.explode(a.global_position + Vector3(0.5, 0.9, 0), 5.0, 100.0, a, 0, "frag"); await ticks(2)
	ok(absf((1000 - a.hp) * 2.0 - (1000 - e.hp)) < 4.0 and a.hp < 1000, "own blast halved: self %.0f enemy %.0f" % [1000 - a.hp, 1000 - e.hp])
	await reset()
	a = unit("con_warden", 0, Vector3(0, 0, 14)); e = unit("fer_driller", 1, Vector3(-7.5, 0, 0)); await ticks(8)
	c.explode(m.kit.on_ground(7.0, 0, 0.5), 20.0, 100.0, a, 0, "frag"); await ticks(2)
	ok(e.hp == e.max_hp, "blast blocked by the block"); ok(not c.line_of_sight(Vector3(8, 1.5, 0), Vector3(-8, 1.5, 0)) and c.line_of_sight(Vector3(8, 6, 0), Vector3(-8, 6, 0)), "line_of_sight")
	# mending
	await reset()
	a = unit("cho_tuner", 0, o); var f = unit("cho_cantor", 0, o + Vector3(0, 0, -8)); v = vehicle("cho_organ", 0, o + Vector3(8, 0, -8)); await ticks(8)
	f.hp = 40.0; v.hp = 500.0; shoot(a, "tuning_fork", c.center_of(f)); shoot(a, "tuning_fork", c.center_of(v)); shoot(a, "scrap_blunderbuss", c.center_of(v)); await ticks(2)
	ok(f.hp > 44.0 and v.hp > 512.0, "beam mends friend %.1f, hull %.0f" % [f.hp, v.hp])
	# abilities
	await reset(); a = unit("con_warden", 0, o); f = unit("con_warden", 0, o + Vector3(1.5, 0, 0)); await ticks(8); a.hp = 30.0; f.hp = 30.0
	ok(use(a, "medkit"), "medkit placed"); await ticks(100); ok(a.hp > 60 and f.hp > 45, "medkit heals %.0f %.0f" % [a.hp, f.hp])
	a.weapons[0].reserve = 0; ok(use(a, "ammo_crate"), "ammo crate placed"); await ticks(60); ok(a.weapons[0].reserve > 0, "crate refills to %d" % a.weapons[0].reserve)
	await reset(); a = unit("fer_foreman", 1, o); e = unit("con_warden", 0, o + Vector3(4, 0, -18)); v = vehicle("fer_cart", 1, o + Vector3(-4, 0, -2)); await ticks(8); v.max_hp = 450.0; v.hp = 200.0
	ok(use(a, "repair_turret"), "turret placed"); await ticks(200)
	ok(e.hp < e.max_hp or not e.alive, "turret hits enemy, hp %.0f" % e.hp); ok(v.hp > 205.0, "turret mends hull %.0f" % v.hp)
	ok(use(a, "repair_turret"), "second turret"); await ticks(40); ok(c.deployables.size() == 1, "one turret per engineer (%d)" % c.deployables.size())
	var tur = c.deployables[0]; tur.take_damage(9999, e, "rivet_gun"); await ticks(3); ok(c.deployables.is_empty(), "turret destroyed")
	await reset(); a = unit("fer_driller", 1, o); e = unit("con_warden", 0, o + Vector3(0, 0, -12), PI); await ticks(8)
	ok(use(a, "shield_wall"), "shield wall"); await ticks(20); var w0 = c.deployables[0]; var wh: float = w0.hp
	shoot(e, "amber_repeater", c.center_of(a)); await ticks(20); ok(a.hp == a.max_hp and w0.hp < wh, "wall stops enemy fire (%.0f)" % (wh - w0.hp))
	shoot(a, "rivet_gun", c.center_of(e)); await ticks(20); ok(e.hp < e.max_hp, "wall lets friendly fire out")
	a.cmd.move = Vector2(0, 1); await ticks(60); a.cmd.move = Vector2.ZERO; ok(a.global_position.z < o.z - 3.0, "owner walks through own wall (z %.1f)" % (a.global_position.z - o.z))
	await reset(); a = unit("fer_slagger", 1, o); e = unit("con_warden", 0, o + Vector3(0, 0, -9), PI); await ticks(8)
	ok(use(a, "mine"), "mine placed"); a.global_position += Vector3(9, 0, 0); await ticks(90); ok(e.alive and c.deployables.size() == 1, "mine waits")
	e.cmd.move = Vector2(0, 1); await ticks(130); ok(not e.alive and c.deployables.is_empty(), "mine kills walker")
	await reset(); a = unit("cho_prism", 0, o); await ticks(8); ok(use(a, "cloak") and a.cloaked, "cloak on"); await ticks(500); ok(not a.cloaked, "cloak ends")
	var p0: Vector3 = a.global_position; ok(use(a, "dash"), "dash"); await ticks(30); ok(a.global_position.distance_to(p0) > 4.0, "dash moved %.1f m" % a.global_position.distance_to(p0))
	var y0: float = a.global_position.y; ok(use(a, "hover"), "hover"); a.cmd.jump = true; await ticks(60); ok(a.global_position.y > y0 + 3.0, "hover rose %.1f m" % (a.global_position.y - y0)); a.cmd.jump = false
	await reset(); a = unit("cho_shatterer", 0, o); e = unit("fer_riveter", 1, o + Vector3(0, 0, -4)); await ticks(8); p0 = e.global_position
	ok(use(a, "shockwave"), "shockwave"); await ticks(40); ok(e.hp < e.max_hp and e.global_position.distance_to(p0) > 2.0, "shockwave hurt %.0f, threw %.1f m" % [e.max_hp - e.hp, e.global_position.distance_to(p0)])
	await reset(); a = unit("cho_cantor", 0, o); f = unit("cho_echo", 0, o + Vector3(5, 0, 0)); await ticks(8); ok(not use(a, "heal_pulse"), "heal pulse refuses when nobody is hurt"); f.hp = 20.0
	ok(use(a, "heal_pulse"), "heal pulse"); await ticks(200); ok(f.hp > 70.0, "pulse healed to %.0f" % f.hp)
	e = unit("fer_riveter", 1, o + Vector3(0, 0, -22)); await ticks(5); ok(use(a, "scan") and e.has_buff("scanned"), "scan marks enemy")
	m.player = a; await ticks(5); ok(c.abilities._marks.values()[0].node != null, "mark visible to player's side"); m.player = null
	await reset(); a = unit("tid_eel", 0, o); e = unit("fer_riveter", 1, o + Vector3(0, 0, -16)); await ticks(8)
	ok(use(a, "drag_hook"), "hook"); await ticks(60); ok(e.global_position.distance_to(a.global_position) < 6.0, "hook reeled to %.1f m" % e.global_position.distance_to(a.global_position))
	await reset(); a = unit("tid_eel", 0, Vector3(12, 0, 0), PI / 2); await ticks(8); p0 = a.global_position; a.pitch = 0.05
	ok(use(a, "drag_hook"), "hook on wall"); await ticks(50); ok(a.global_position.x < p0.x - 3.0, "caster pulled %.1f m" % (p0.x - a.global_position.x))
	c.place("emplacement", 1, m.kit.on_ground(30, 30), 0.0, null); await ticks(3); var em = c.deployables[0]; em.take_damage(9999, null, "frag"); ok(not em.alive, "emplacement down"); em._rebuild_at = 0.0; await ticks(3); ok(em.alive, "emplacement rebuilt")
	await reset()

func snap(nm: String, wait := 0.0) -> void:
	if wait > 0.0: await get_tree().create_timer(wait).timeout
	await get_tree().process_frame
	RenderingServer.force_draw(false)      # draws even when the window is covered
	get_viewport().get_texture().get_image().save_png("res://shots/combat_%s.png" % nm)

func pictures() -> void:
	await reset()
	var g := func(x: float, z: float, y := 0.0) -> Vector3: return m.kit.on_ground(x, z, y)
	cam.position = g.call(30, 35, 2.6); cam.look_at(g.call(30, 18, 1.6))
	# four explosions side by side at three ages
	for age: float in [0.07, 0.3, 0.9]:
		await get_tree().create_timer(2.6).timeout
		var i := 0
		for w in ["thorn_mortar", "slag_thrower", "shatter_bell", "depth_launcher"]:
			c.fx.ctx_flavour = c.fx.WEAPON_FLAVOUR[w]; c.explode(g.call(18.0 + i * 8.0, 16, 0.3), 5.0, 1.0, null, 0, w); i += 1
		await snap("explosions_%d" % int(age * 100), age)
	# projectiles in flight, seen from the side
	await get_tree().create_timer(3.0).timeout
	cam.position = g.call(30, 26, 1.8); cam.look_at(g.call(30, 16, 1.4)); cam.fov = 45
	var ws := ["amber_repeater", "rivet_gun", "echo_shards", "harpoon_carbine", "thorn_mortar", "slag_thrower", "shatter_bell", "depth_launcher", "lamp_cannon"]
	for k in ws.size():
		var d: Dictionary = Data.WEAPONS[ws[k]]
		c.shots.launch(ws[k], d, g.call(24.5, 17.5, 3.2 - k * 0.32), Vector3(float(d.speed), 0, 0), 0, null, [] as Array[RID], c.fx.WEAPON_FLAVOUR[ws[k]], d.color)
	Engine.time_scale = 0.05
	await snap("projectiles", 0.05)
	Engine.time_scale = 1.0
	# tracers and beams
	await get_tree().create_timer(1.5).timeout
	var hits := ["longbough", "survey_rifle", "cantor_lance", "eel_coil", "scrap_blunderbuss", "tuning_fork", "brine_sprayer", "arc_welder", "requiem"]
	for k in hits.size():
		var a: Vector3 = g.call(25.5, 17.5, 3.4 - k * 0.36)
		c.fire(null, hits[k], a, Vector3(1, 0, 0), 0, {"spread_mult": 0.3 if hits[k] != "scrap_blunderbuss" else 1.0})
	await snap("tracers", 0.045)
	cam.fov = 55
	# deployables of every faction
	await reset(); await get_tree().create_timer(1.0).timeout
	var facs := ["concord", "syndicate", "choir", "tidebound"]
	for k in 4:
		m.cfg.factions = [facs[k], facs[k]]
		var j := 0
		for kind in ["turret", "medkit", "ammo_crate", "mine"]:
			c.place(kind, 0, g.call(25.6 + k * 2.9 + (j % 2) * 1.3, 19.5 + (j / 2) * 1.8), PI, null, {"uses": 9}); j += 1
		c.place("shield_wall", 0, g.call(21.5 + k * 5.6, 12.5), PI, null)
	m.cfg.factions = ["concord", "syndicate"]
	await snap("deployables", 0.6)
	# abilities
	var cases := [["shockwave", "hero_marrow"], ["shockwave", "cho_shatterer"], ["heal_pulse", "hero_lampwright"], ["heal_pulse", "cho_cantor"], ["scan", "tid_angler"], ["hover", "con_skyseed"], ["dash", "cho_echo"], ["dash", "hero_kessa"], ["cloak", "cho_prism"], ["drag_hook", "tid_eel"]]
	cam.position = g.call(38, 27, 3.4); cam.look_at(g.call(30, 18, 1.0))
	for cs in cases:
		await reset()
		for i in c.fx._decals.size(): c.fx._decals[i].visible = false; c.fx._decal_state[i] = Vector3.ZERO
		await get_tree().create_timer(1.2).timeout
		m.cfg.factions = [Data.unit_def(cs[1]).faction, "syndicate"]
		var u = unit(cs[1], 0, Vector3(30, 0, 19)); var hurt_ = unit("tid_bosun" if u.faction == "tidebound" else "cho_tuner", 0, Vector3(32, 0, 18)); hurt_.hp = 20.0
		var foe = unit("fer_riveter", 1, Vector3(30, 0, 9)); m.player = u
		await ticks(20); use(u, cs[0]); 
		if cs[0] == "hover": u.cmd.jump = true
		await snap("ab_%s_%s" % cs, {"dash": 0.14, "hover": 0.7, "drag_hook": 0.12, "cloak": 0.14}.get(cs[0], 0.25))
		m.player = null
	# deaths
	await reset(); m.cfg.factions = ["concord", "syndicate"]; cam.position = g.call(30, 27, 2.0); cam.look_at(g.call(30, 18, 1.0))
	await get_tree().create_timer(1.5).timeout
	var k2 := 0
	for cl in ["con_warden", "fer_riveter", "cho_cantor", "tid_harpooner"]:
		var u = unit(cl, k2 % 2, Vector3(25.5 + k2 * 3.0, 0, 19)); k2 += 1
		u.set_meta("d", true)
	await ticks(10)
	for u in m.units.duplicate(): u.die(null, "frag")
	await snap("deaths", 0.22)
	await reset()

## 40 shooters on full automatic for six seconds.
func perf() -> void:
	cam.position = m.kit.on_ground(0, 48, 14); cam.look_at(m.kit.on_ground(0, 10)); cam.fov = 65
	m.cfg.factions = ["concord", "syndicate"]; Engine.max_fps = 0; DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for i in 20:
		for t in 2:
			var fac: Dictionary = Data.FACTIONS[["concord", "syndicate", "choir", "tidebound"][(i % 2) * 2 + t]]
			var u = unit(fac.classes[i % 5], t, Vector3(-20 + i * 2.1, 0, 32 if t == 0 else 16), 0.0 if t == 0 else PI); u.max_hp = 1e9; u.hp = 1e9
	await ticks(30)
	var base := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
	for u in m.units: u.cmd.fire = true; u.cmd.aim = true
	var f0 := Engine.get_process_frames(); var t0 := Time.get_ticks_usec(); var worst := 0.0; var last := t0; var phys := 0.0; var peak := 0; var n := 0
	while Time.get_ticks_usec() - t0 < 6000000:
		await get_tree().process_frame
		var tn := Time.get_ticks_usec(); worst = maxf(worst, (tn - last) / 1000.0); last = tn
		phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS); peak = maxi(peak, c.shots.shots.size()); n += 1
		if n == 60 and get_meta("pic", true): await snap("battle"); set_meta("pic", false); worst = 0.0; last = Time.get_ticks_usec()
		for u in m.units:
			for w in u.weapons: w.mag = maxi(w.mag, 5)
	var secs := (Time.get_ticks_usec() - t0) / 1e6
	print("PERF fps=%.0f worst_ms=%.1f physics_ms=%.2f (idle %.2f) peak_shots=%d draws=%d" % [(Engine.get_process_frames() - f0) / secs, worst, phys / n * 1000.0, base * 1000.0, peak, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
