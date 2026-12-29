extends Node3D
## Scripted checks of unit.gd on real collision: steps, slope, wall, jump, roll, crouch, stamina, weapons, buffs, damage, riding, death.
class FakeCombat extends Node:
	var shots := []; var nades := 0; var abil := 0
	func fire(_s, id, _o, dir, _t, _e := {}) -> void: shots.append([id, dir])
	func throw_grenade(_u) -> void: nades += 1
	func use_ability(_u) -> void: abil += 1
class FakeMatch extends Node:
	var elapsed := 0.0; var units := []; var vehicles := []; var combat
	func team_color(t: int) -> Color: return Color.ORANGE if t == 0 else Color.CYAN
	func _physics_process(d: float) -> void: elapsed += d
class FakeCar extends Node3D:
	var alive := true; var def := {"size": Vector3(2, 1.5, 3)}; var rider = null
	func can_enter(u) -> bool: return rider == null and u.alive
	func enter(u) -> bool: rider = u; u.vehicle = self; u.seat = 0; return true
	func exit(u) -> void: rider = null; u.global_position = global_position + Vector3(2.5, 0.2, 0); u.vehicle = null
var m: FakeMatch
var fails := 0
func ok(n: String, c: bool, info = "") -> void:
	print("%s %s %s" % ["PASS" if c else "FAIL", n, info])
	if not c: fails += 1
func wait(s: float) -> void:
	for i in int(s * 60): await get_tree().physics_frame
func box(c: Vector3, s: Vector3, rot := 0.0) -> void:
	var b := StaticBody3D.new(); b.collision_layer = 1; var cs := CollisionShape3D.new(); var sh := BoxShape3D.new(); sh.size = s; cs.shape = sh; b.add_child(cs); b.position = c; b.rotation.x = rot; add_child(b)
func unit(id: String, p: Vector3, yaw := 0.0, team := 0) -> CharacterBody3D:
	var u = load("res://scripts/units/unit.gd").new(); u.setup(m, id, team, false); u.position = p; u.yaw = yaw; m.units.append(u); add_child(u); return u
func _ready() -> void:
	m = FakeMatch.new(); m.combat = FakeCombat.new(); m.add_child(m.combat); add_child(m)
	box(Vector3(0, -0.5, 0), Vector3(400, 1, 400))
	for i in 6: box(Vector3(0, 0.2 + i * 0.2, -17.0 - i * 0.6 - (6.0 if i == 5 else 0.0)), Vector3(4, 0.4 + i * 0.4, 0.6 if i < 5 else 12.6))   # stairs of 0.4 m
	box(Vector3(10, 0, -9), Vector3(4, 0.4, 12), deg_to_rad(35)); box(Vector3(20, 1.5, -5), Vector3(6, 3, 1)); box(Vector3(30, 1.85, -4), Vector3(4, 0.5, 3))
	var u = unit("con_warden", Vector3(0, 0.1, 0)); await wait(0.5)
	ok("grounded", u.grounded, u.global_position)
	u.cmd.move = Vector2(0, 1); await wait(2.2)
	ok("run speed", absf(-u.velocity.z - 6.2) < 0.4 or u.global_position.y > 0.5, u.velocity); await wait(1.4)
	ok("climbs stairs", u.global_position.y > 1.9, u.global_position)
	u.cmd.move = Vector2.ZERO; await wait(0.4)
	u = unit("fer_driller", Vector3(10, 0.1, 0)); u.cmd.move = Vector2(0, 1); await wait(2.4); ok("climbs 35 degree slope", u.global_position.y > 1.2 and u.grounded, u.global_position); u.cmd.move = Vector2.ZERO; await wait(0.6); var hold: Vector3 = u.global_position; await wait(1.0); ok("no sliding on slope", hold.distance_to(u.global_position) < 0.05)
	u = unit("tid_eel", Vector3(20, 0.1, 0)); u.cmd.move = Vector2(0, 1); await wait(1.5); ok("wall stops", u.global_position.z > -4.4 and u.global_position.y < 0.2, u.global_position)
	u.cmd.move = Vector2.ZERO; u.cmd.jump = true; var top := 0.0
	for i in 70: await get_tree().physics_frame; top = maxf(top, u.global_position.y)
	ok("jump once while held", top > 1.0 and top < 1.6 and u.grounded, top); u.cmd.jump = false
	# low gap needs crouch and refuses to stand
	u = unit("cho_echo", Vector3(30, 0.1, 0)); u.cmd.move = Vector2(0, 1); await wait(0.8); ok("low gap blocks standing", u.global_position.z > -2.8, u.global_position.z)
	u.cmd.crouch = true; await wait(1.0); ok("crouch fits", u.global_position.z < -2.8 and u.crouching, u.global_position.z); u.cmd.crouch = false; u.cmd.move = Vector2.ZERO; await wait(0.3); ok("cannot stand under roof", u.crouching)
	# sprint, stamina, roll
	u = unit("hero_tansy", Vector3(60, 0.1, 60)); u.cmd.move = Vector2(0, 1); u.cmd.sprint = true; await wait(1.0); ok("sprint", u.sprinting and -u.velocity.z > 10.0 and u.energy < 95.0, [u.velocity.z, u.energy])
	u.cmd.crouch = true; await wait(0.1); ok("roll", u.rolling and u.height_now() < 1.4); u.cmd.crouch = false; await wait(1.0); ok("roll ends", not u.rolling)
	await wait(7.0); ok("exhausted", not u.sprinting or u.energy < 40.0, u.energy); u.cmd.sprint = false; u.cmd.move = Vector2.ZERO; await wait(3.0); ok("stamina returns", u.energy > 50.0, u.energy)
	# weapons
	u = unit("con_skyseed", Vector3(-20, 0.1, 0)); u.pitch = 0.3; await wait(0.2); m.combat.shots.clear(); u.cmd.fire = true; await wait(2.0)
	ok("700 rpm", absf(m.combat.shots.size() - 23.3) < 2.1, m.combat.shots.size()); ok("aim", (m.combat.shots[0][1] as Vector3).dot(u.aim_dir()) > 0.999)
	await wait(2.4); ok("auto reload", u.is_reloading(), [u.current_weapon().mag, u.reload_progress()]); u.cmd.fire = false; await wait(2.2); ok("reloaded", u.current_weapon().mag == 45 and u.current_weapon().reserve == 135, u.current_weapon().mag)
	u.cmd.weapon = 1; await wait(0.5); u.cmd.weapon = -1; m.combat.shots.clear(); u.cmd.fire = true; await wait(1.0); u.cmd.fire = false; ok("semi auto", m.combat.shots.size() == 1 and u.weapon_index == 1, m.combat.shots)
	u.cmd.grenade = true; await wait(1.0); u.cmd.grenade = false; ok("grenade once", m.combat.nades == 1 and u.grenades == 1, u.grenades)
	u.cmd.ability = true; await wait(0.1); u.cmd.ability = false; await wait(0.1); u.cmd.ability = true; await wait(0.1); ok("ability cooldown", m.combat.abil == 1); u.cmd.ability = false
	ok("add_ammo", u.add_ammo() and u.grenades == 2); u.add_buff("hover", 1.5, 6.0); u.cmd.jump = true; await wait(1.0); ok("hover lifts", u.global_position.y > 3.0, u.global_position.y); u.cmd.jump = false
	u = unit("hero_oldnine", Vector3(-30, 0.1, 0)); m.combat.shots.clear(); u.cmd.fire = true; await wait(2.0); u.cmd.fire = false; ok("melee rhythm", m.combat.shots.size() == 2, m.combat.shots)
	# soft separation
	var a = unit("fer_riveter", Vector3(-40, 0.1, 0)); var b = unit("fer_riveter", Vector3(-39.9, 0.1, 0)); await wait(1.5); ok("separate", a.global_position.distance_to(b.global_position) > 0.6, a.global_position.distance_to(b.global_position))
	# riding
	var car := FakeCar.new(); car.position = Vector3(-40, 0, 4); add_child(car); m.vehicles.append(car); a.cmd.use = true; await wait(0.2); var in_car: bool = a.vehicle == car and not a.model.visible; car.position.x = -50; await wait(0.2)
	ok("ride follows", in_car and a.vehicle == car and a.global_position.distance_to(car.position) < 0.1); a.cmd.use = false; await wait(0.1); a.cmd.use = true; await wait(0.2); ok("exits", a.vehicle == null and a.model.visible and a.collision_layer == 2, a.global_position)
	# damage, shield, heal, launch, fall, death
	var whole: float = b.hp; b.take_damage(50, a, "rivet_gun", b.global_position + Vector3.UP); ok("damage", is_equal_approx(b.hp, whole - 50.0), "%s of %s" % [b.hp, whole]); b.heal(500, a); ok("heal clamps", b.hp == b.max_hp)
	b.launch(Vector3(0, 22, 0)); await wait(3.2); ok("fall damage", b.hp < b.max_hp and b.alive, b.hp)
	b.take_damage(500, a, "rivet_gun", b.global_position + Vector3.UP); ok("dies", not b.alive and b.collision_layer == 0); await wait(7.6); ok("corpse freed", not is_instance_valid(b) and m.units.size() > 0)
	# cost of a crowd
	for i in 40: unit((Data.CLASSES.keys() as Array)[i % 20], Vector3(-15 + (i % 10) * 3, 0.1, 40 + (i / 10) * 3)).cmd.move = Vector2(0.5, 0.5)
	var cam := Camera3D.new(); cam.position = Vector3(0, 6, 62); add_child(cam); cam.look_at(Vector3(0, 0, 40)); await wait(0.5)
	await wait(1.5); var phys := 0; var anim := 0; var live := m.units.filter(func(x): return is_instance_valid(x) and x.alive)
	for i in 60:
		await get_tree().physics_frame
		var t0 := Time.get_ticks_usec(); for x in live: x._physics_process(1.0 / 60.0)
		var t1 := Time.get_ticks_usec(); for x in live: x._process(1.0 / 60.0)
		phys += t1 - t0; anim += Time.get_ticks_usec() - t1
	var c0 := Time.get_ticks_usec()
	for i in 60: for x in live: x.move_and_slide()
	var c1 := Time.get_ticks_usec(); var acc := 0.0
	for i in 1000000: acc += i * 0.5
	var c2 := Time.get_ticks_usec(); print("move_and_slide alone %.2f ms per tick; million-loop calibration %.0f ms" % [(c1 - c0) / 60000.0, (c2 - c1) / 1000.0])
	print("%d units: movement %.2f ms per tick, animation %.2f ms per frame, fps %d" % [live.size(), phys / 60000.0, anim / 60000.0, Engine.get_frames_per_second()])
	print("FAILS=", fails); get_tree().quit()
