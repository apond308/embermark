extends RefCounted
## Physics checks for vehicle.gd on proving_ground, with stand-in Match, Combat and riders.
const V := "res://scripts/vehicles/vehicle.gd"

class FakeCombat extends Node:
	var shots := []; var blasts := 0; var mode := 0; var base := 0
	func fire(shooter, id, origin, dir, _team, extra := {}) -> void: shots.append([id, origin, dir, extra.get("attacker"), shooter])
	func explode(pos, r, _d, a, _t, _w, _v := 1.0, _e = null) -> void: blasts += 1; Bus.explosion.emit(pos, r, Color.ORANGE, a)
class FakeMatch extends Node3D:
	var kit; var combat; var units := []; var vehicles := []
	func team_color(t: int) -> Color: return Color("4f86c6") if t == 0 else Color("c65a4f")
class FakeUnit extends CharacterBody3D:
	var person := 0; var nid := 0; var remote := false; var team := 0; var alive := true; var vehicle = null; var seat := -1; var is_player := false; var is_hero := false; var yaw := 0.0; var model = null; var hurt := 0.0; var flung := Vector3.ZERO
	func take_damage(a, _b, _w, _p := Vector3.ZERO, _h := false) -> void: hurt += a
	func launch(v: Vector3) -> void: flung = v
	func die(_k, _w) -> void: alive = false

var h; var m: FakeMatch
func ok(cond: bool, text: String) -> void:
	print("  %s %s" % ["PASS" if cond else "FAIL", text])
	if not cond: h.fails += 1
func ticks(n: int) -> void:
	for i in n: await h.get_tree().physics_frame
func rider(team := 0) -> FakeUnit:
	var u := FakeUnit.new(); u.team = team; m.add_child(u); m.units.append(u); return u
func make(vid: String, pos: Vector3, yaw := 0.0, team := 0):
	var v = load(V).new(); v.setup(m, vid, team, pos, yaw); m.vehicles.append(v); m.add_child(v); return v

func run(host) -> void:
	h = host; m = FakeMatch.new(); h.add_child(m)
	var w := Node3D.new(); m.add_child(w); var kit = load("res://scripts/world/map_kit.gd").new(w, 7)
	load("res://scripts/maps/proving_ground.gd").new().build(kit); kit.finish(); m.kit = kit
	m.combat = FakeCombat.new(); m.add_child(m.combat)
	h.cam.position = Vector3(0, 6, 60)
	for vid: String in Data.VEHICLES:
		print("== ", vid); var d: Dictionary = Data.VEHICLES[vid]
		var v = make(vid, kit.on_ground(-30, 20)); await ticks(40)
		var gap: float = v.global_position.y - kit.height(v.global_position.x, v.global_position.z)
		ok(absf(gap) < 0.4, "rests on ground, gap %.2f" % gap)
		var u := rider(); ok(v.enter(u) and u.seat == 0 and not u.visible, "driver enters")
		var fly: bool = d.move == "flyer"; var start: Vector3 = v.global_position
		if fly: v.cmd.lift = 1.0; await ticks(90); v.cmd.lift = 0.0; ok(v.altitude > 8.0, "climbs to %.1f m" % v.altitude); v.exit(u); ok(u.vehicle == v, "cannot step out in mid-air")
		v.cmd.throttle = 1.0; var top := 0.0; var low := INF
		for i in 100: await ticks(1); top = maxf(top, v.forward_speed); low = minf(low, v.altitude if fly else 0.0)
		ok(top > d.speed * 0.8, "reaches %.1f of %.0f m/s" % [top, d.speed]); ok(v.global_position.z < start.z - 5.0, "forward is -Z (moved %.1f)" % (v.global_position.z - start.z))
		if fly: ok(low > 1.0, "stays above terrain, lowest %.1f" % low)
		v.cmd.throttle = 0.3; v.cmd.steer = 1.0; var y0: float = v.yaw; await ticks(30); ok(wrapf(v.yaw - y0, -PI, PI) < -0.15, "steer + turns right (%.2f rad)" % wrapf(v.yaw - y0, -PI, PI))
		v.cmd.steer = 0.0; v.cmd.throttle = 0.0; v.cmd.aim_yaw = v.yaw + (0.1 if fly else 0.4); v.cmd.aim_pitch = 0.1; m.combat.shots.clear(); await ticks(50); v.cmd.fire = true; v.cmd.alt_fire = true; await ticks(130)
		ok(absf(wrapf(v.aim_yaw - v.cmd.aim_yaw, -PI, PI)) < 0.06, "guns track aim (%.3f off)" % wrapf(v.aim_yaw - v.cmd.aim_yaw, -PI, PI)); ok(m.combat.shots.size() >= 1 and m.combat.shots[0][3] == u, "%d shots credited to the driver" % m.combat.shots.size())
		if not m.combat.shots.is_empty(): ok((m.combat.shots[0][1] as Vector3).distance_to(v.global_position) < 7.0, "muzzle is on the vehicle")
		v.cmd.fire = false; v.cmd.alt_fire = false
		if d.seats > 1:
			var g := rider(); ok(v.enter(g) and g.seat == 1, "gunner enters"); m.combat.shots.clear(); v.cmd.gunner_yaw = v.yaw + 1.0; v.cmd.gunner_fire = true; await ticks(40); ok(not m.combat.shots.is_empty() and m.combat.shots[-1][3] == g, "gunner fires"); v.exit(g); ok(g.vehicle == null and g.visible, "gunner leaves")
		var foe := rider(1); ok(not v.can_enter(foe), "enemy cannot board an occupied vehicle")
		if fly:
			v.cmd.lift = -1.0; var n := 0
			while not v.landed and n < 900: await ticks(1); n += 1
			ok(v.landed, "lands after %.1f s" % (n / 60.0)); v.cmd.lift = 0.0
		v.exit(u); await ticks(2); var e: float = u.global_position.y - kit.height(u.global_position.x, u.global_position.z)
		ok(u.vehicle == null and e > -0.3 and e < 4.5, "driver exits at %.1f m, %.2f above ground" % [u.global_position.distance_to(v.global_position), e])
		ok(v.enter(foe) and v.team == 1, "empty vehicle changes sides"); v.take_damage(d.hp * 0.8, null, "x"); await ticks(5); ok(v._smoke.emitting and v._fire.emitting, "smokes and burns when hurt")
		v.take_damage(1.0e5, u, "x"); ok(not v.alive and not foe.alive and m.combat.blasts > 0, "destroyed, rider dies"); await ticks(600); ok(not is_instance_valid(v), "wreck is cleared")
		m.vehicles.clear(); m.units.clear()
	await _extras(kit)
	print("RESULT fails=%d" % h.fails)

func _extras(kit) -> void:
	print("== hazards")
	var c = make("fer_cart", kit.on_ground(-30, 30)); var u := rider(); c.enter(u); var foe := rider(1); foe.global_position = kit.on_ground(-30, 12); var pal := rider(0); pal.global_position = kit.on_ground(-29.4, 8)
	c.cmd.throttle = 1.0; await ticks(110); ok(foe.hurt > 40.0 and foe.flung.y > 0.0, "ramming hurts enemies (%.0f)" % foe.hurt); ok(pal.hurt == 0.0, "friends are not run over")
	for vid in ["con_skipper", "fer_crucible", "con_tortoise"]:
		var v = make(vid, kit.on_ground(0, -24), PI); var d := rider(); v.enter(d); v.cmd.throttle = 1.0; await ticks(260); ok(v.global_position.z < -4.0, "%s stops at the block wall (z %.1f)" % [vid, v.global_position.z]); ok(v.global_position.y < 2.0, "does not climb the wall (y %.1f)" % v.global_position.y); v.queue_free(); await ticks(2)
	for vid in ["cho_shard", "tid_leviathan", "con_tortoise"]: # ramp to the roof of the block, then over the edge
		var v = make(vid, kit.on_ground(0, 24)); var d := rider(); v.enter(d); v.cmd.throttle = 1.0; var hi := 0.0; var below := 0.0
		for i in 520: await ticks(1); hi = maxf(hi, v.global_position.y); below = minf(below, v.global_position.y - kit.height(v.global_position.x, v.global_position.z))
		ok(hi > 1.8, "%s climbs the ramp (highest %.1f)" % [vid, hi]); ok(below > -0.6, "never sinks under ground (%.2f)" % below); v.queue_free(); await ticks(2)
	var a = make("cho_lark", kit.on_ground(0, 45)); var p := rider(); p.is_player = true; p.person = 1; a.enter(p); a.cmd.lift = 1.0; await ticks(80); a.cmd.lift = 0.0; a.cmd.throttle = 1.0; a.cmd.aim_yaw = 0.5; a.cmd.aim_pitch = -0.4; await ticks(120)
	ok(absf(wrapf(a.yaw - 0.5, -PI, PI)) < 0.15, "player flyer turns toward the view (%.2f)" % a.yaw); ok(a.alive and a.altitude > 1.0, "ground cushion holds in a dive (%.1f m)" % a.altitude)
	var b: AABB = kit.bounds; await ticks(200); ok(b.has_point(a.global_position), "stays inside the arena")
	a.take_damage(1.0e5, null, "x"); var n0: int = m.combat.blasts; await ticks(240); ok(m.combat.blasts > n0, "shot-down flyer crashes with a second blast")

## Rendered pass: chase shots while driving, damaged and wrecked. Needs a window.
func shots(host) -> void:
	h = host; m = FakeMatch.new(); h.add_child(m)
	var w := Node3D.new(); m.add_child(w); var kit = load("res://scripts/world/map_kit.gd").new(w, 7)
	load("res://scripts/maps/proving_ground.gd").new().build(kit); kit.finish(); m.kit = kit; m.combat = FakeCombat.new(); m.add_child(m.combat)
	for vid: String in ["con_tortoise", "fer_crucible", "tid_ray", "cho_lark", "fer_hopper"]:
		var v = make(vid, kit.on_ground(-26, 34)); var u := rider(); v.enter(u); var fly: bool = v.def.move == "flyer"
		if fly: v.cmd.lift = 1.0; await ticks(50); v.cmd.lift = 0.0
		v.cmd.throttle = 1.0; await ticks(60); v.cmd.steer = 0.7; v.cmd.aim_yaw = v.yaw + 0.5; await ticks(35)
		if vid == "fer_crucible": v.hp = v.max_hp * 0.2; await ticks(80)
		await view(v, "drive_" + vid)
		if vid == "fer_crucible" or vid == "cho_lark": v.take_damage(1.0e5, null, "x"); await ticks(40); await view(v, "wreck_" + vid)
		if is_instance_valid(v): v.queue_free()
		await ticks(2)
func view(v, nm: String) -> void:
	if not is_instance_valid(v): print("gone before shot: ", nm); return
	v.set_physics_process(false); var s: float = maxf(v.def.size.x, v.def.size.z); h.cam.fov = 55
	h.cam.position = v.global_position + Basis.from_euler(Vector3(0, v.yaw, 0)) * Vector3(-s * 0.95, s * 0.55, -s * 1.15); h.cam.look_at(v.global_position + Vector3.UP * v.def.size.y * 0.5); await h.snap(nm); if is_instance_valid(v): v.set_physics_process(true)
