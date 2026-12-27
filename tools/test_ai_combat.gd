extends Node
## Minimal stand-in for scripts/combat/combat.gd, used by tools/test_ai.gd only while the real file is absent.
var m
func setup(x) -> void: m = x
func fire(shooter, wid: String, origin: Vector3, dir: Vector3, team: int, extra := {}) -> void:
	var w: Dictionary = Data.WEAPONS[wid]
	Bus.shot_fired.emit(shooter, wid, origin, dir)
	var who = extra.get("attacker", shooter)
	for i in int(w.pellets):
		var s := deg_to_rad(float(w.spread)) * float(extra.get("spread_mult", 1.0))
		var d := (dir + Vector3(randfn(0, s), randfn(0, s), randfn(0, s)) * 0.5).normalized()
		var q := PhysicsRayQueryParameters3D.create(origin, origin + d * float(w.range), 1 | 2 | 4 | 8, [shooter.get_rid()])
		var h: Dictionary = m.get_world_3d().direct_space_state.intersect_ray(q)
		if h.is_empty(): continue
		if w.splash > 0.0: explode(h.position, w.splash, w.splash_damage, who, team, wid, w.vs_vehicle)
		if h.collider.has_method("take_damage") and h.collider.team != team: h.collider.take_damage(w.damage, who, wid, h.position)
func explode(pos: Vector3, r: float, dmg: float, who, team: int, wid: String, _vs := 1.0, _ex = null) -> void:
	Bus.explosion.emit(pos, r, Color.WHITE, who)
	for u in m.units.duplicate():
		if is_instance_valid(u) and u.alive and u.team != team and u.global_position.distance_to(pos) < r:
			u.take_damage(dmg * (1.0 - u.global_position.distance_to(pos) / r), who, wid, pos)
func throw_grenade(u) -> void:
	await get_tree().create_timer(1.2).timeout
	if is_instance_valid(u): explode(u.global_position + u.forward() * 15.0, 6.0, 120.0, u, u.team, "frag")
func use_ability(u) -> bool:
	Bus.ability_used.emit(u, u.def.ability)
	if u.def.ability in ["medkit", "heal_pulse"]: u.heal(60, u)
	return true
func line_of_sight(a: Vector3, b: Vector3) -> bool:
	return m.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1)).is_empty()
