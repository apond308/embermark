extends Node
## The 12 soldier abilities. use(unit) returns false when nothing could happen, and the unit then keeps its cooldown.
## Lasting effects live in _active and are ticked here. Heroes get stronger versions.
const Fx := preload("res://scripts/combat/fx.gd")
const MAX_MINES := 3
const HOOK_RANGE := 26.0
const SCAN_RADIUS := 48.0
const SCAN_TIME := 7.0

var combat: Node
var fx: Node
var _active: Array[Dictionary] = []
var _marks := {}                    # target instance id -> {node, target, until}
var _mark_mesh: Mesh
var _mark_mat: StandardMaterial3D

func setup(combat_node: Node) -> void:
	combat = combat_node; fx = combat_node.fx

## On an online guest this only shows what the host did, apart from moving our own soldier.
func use(unit) -> bool:
	if unit == null or not is_instance_valid(unit) or not unit.alive or unit.vehicle != null: return false
	var id: String = unit.def.ability; var ok := false
	fx.ctx_flavour = fx.flavour_of(unit)
	match id:
		"medkit": ok = _drop(unit, "medkit", 1.4, {"uses": 12}); if ok: unit.heal(20.0, unit)
		"ammo_crate": ok = _drop(unit, "ammo_crate", 1.4, {"uses": 10})
		"repair_turret": ok = _turret(unit)
		"shield_wall": ok = _drop(unit, "shield_wall", 1.7, {"hp": 1000.0, "scale": 1.2} if unit.is_hero else {})
		"mine": ok = _mine(unit)
		"cloak": ok = _cloak(unit)
		"dash": ok = _dash(unit)
		"hover": ok = _hover(unit)
		"shockwave": ok = _shockwave(unit)
		"scan": ok = _scan(unit)
		"heal_pulse": ok = _heal_pulse(unit)
		"drag_hook": ok = _drag_hook(unit)
		_: push_warning("abilities: unknown ability " + id)
	if ok: Bus.ability_used.emit(unit, id)
	return ok

func _physics_process(delta: float) -> void:
	for i in range(_active.size() - 1, -1, -1):
		var e := _active[i]; var u = e.unit
		if not is_instance_valid(u) or not u.alive or combat.now() >= e.until or not _tick(e, u, delta): _active.remove_at(i)

func _tick(e: Dictionary, u, _delta: float) -> bool:
	var fl: String = e.flavour; var f: Dictionary = Fx.FLAVOUR[fl]; var p: Vector3 = u.global_position
	match e.kind:
		"dash":
			for i in 2:
				var q := p + Vector3(randf_range(-0.3, 0.3), randf_range(0.3, 1.6), randf_range(-0.3, 0.3))
				if fl == "crystal": fx.bit("gem", q, -e.dir * 1.5 + fx._rv(0.8), f.bit if i else f.bit2, 0.6, 0.13, 1.0, 3.0, 0.9)
				else: fx.spark(q, -e.dir * 5.0 + fx._rv(2.0), f.hot, 0.35, 0.04, 0.03, 8.0, 3.0)
			if e.damage > 0.0:
				for n in combat.targets_near(p + Vector3.UP, 1.3, u.team):
					var id: int = n.get_instance_id()
					if e.hit.has(id): continue
					e.hit[id] = true
					fx.beam(p + Vector3.UP, combat.center_of(n), f.hot, 0.06, 0.2, Fx.Beam.ARC, 3.0)
					combat.hurt(n, e.damage, u, "dash", combat.center_of(n), false, 0.8, 1.0, u.team)
		"hover":
			if u.vehicle != null: return false
			if combat.now() < e.next: return true
			e.next = combat.now() + 0.05
			var back := Vector3(sin(u.yaw), 0, cos(u.yaw)) * 0.3
			var q := p + Vector3.UP * 1.15 + back
			if fl == "amber": # samara wings shed seed fluff in a spiral
				e.turn += 0.8
				var o := Vector3(cos(e.turn), 0, sin(e.turn)) * 0.8
				fx.bit("leaf", q + o, Vector3(-o.z, -1.2, o.x) * 1.6, Color("6a655c") if randf() < 0.5 else f.bit, 0.8, 0.09, 3.0, 2.0)
				fx.smoke(q + o * 0.6, Vector3.DOWN * 2.6 + fx._rv(0.4), Color("a8abac"), 0.5, 0.08, 0.32, 0.0, 0.26)
			else: fx.smoke(q, Vector3.DOWN * 3.5 + fx._rv(0.4), f.smoke, 0.5, 0.08, 0.35, 0.3, 0.35, f.col)
		"mend": # what a heal pulse leaves behind
			if combat.now() < e.next: return true
			e.next = combat.now() + 0.5
			for a in combat.game.units:
				if is_instance_valid(a) and a.alive and a.team == u.team and a.vehicle == null and a.global_position.distance_to(p) < e.radius: a.heal(3.0, u)
		"hook":
			var to: Vector3 = e.point
			if e.target != null:
				if not is_instance_valid(e.target): return false
				to = combat.center_of(e.target)
			fx.beam(u.muzzle_pos(), to, Color("6e7674"), 0.055, 0.05, Fx.Beam.CORD, 1.1)
	return true

func _add(kind: String, unit, seconds: float, extra := {}) -> Dictionary:
	var e := {"kind": kind, "unit": unit, "until": combat.now() + seconds, "flavour": fx.flavour_of(unit), "next": 0.0}
	e.merge(extra, true); _active.append(e)
	return e

func _forward(unit) -> Vector3:
	return Vector3(-sin(unit.yaw), 0, -cos(unit.yaw))

# ---------------------------------------------------------------- placed things

## Flat spot in front of the unit, or INF. Walls shorten the reach.
func _spot(unit, ahead: float) -> Vector3:
	var chest: Vector3 = unit.global_position + Vector3.UP * 0.9; var fwd := _forward(unit)
	var ex: Array[RID] = [unit.get_rid()]
	var hit: Dictionary = combat.cast(chest, chest + fwd * (ahead + 0.4), unit.team, ex)
	if not hit.is_empty(): ahead = maxf(0.0, chest.distance_to(hit.position) - 0.5)
	var q := PhysicsRayQueryParameters3D.create(chest + fwd * ahead, chest + fwd * ahead + Vector3.DOWN * 3.5, 1)
	var g: Dictionary = combat._space().intersect_ray(q)
	if g.is_empty() or (g.normal as Vector3).y < 0.55: return Vector3.INF
	return g.position

func _drop(unit, kind: String, ahead: float, opts := {}) -> bool:
	var p := _spot(unit, ahead)
	if p == Vector3.INF: return false
	combat.place(kind, unit.team, p, unit.yaw, unit, opts)
	var f: Dictionary = Fx.FLAVOUR[fx.flavour_of(unit)]
	fx.ground_ring(p, f.col, 0.2, 2.2 if kind == "shield_wall" else 1.0, 0.35, 0.3, Fx.Ring.PLAIN, 1.0)
	for i in 6: fx.smoke(p + Vector3.UP * 0.1, Vector3(randf_range(-2, 2), 0.5, randf_range(-2, 2)), Color("8b8d8e"), 0.6, 0.15, 0.6, 0.0, 0.4)
	return true

func _owned(unit, kind: String) -> Array:
	var out := []
	for d in combat.deployables:
		if is_instance_valid(d) and d.alive and d.kind == kind and d.owner_unit == unit: out.append(d)
	return out

func _turret(unit) -> bool:
	var old := _owned(unit, "turret")
	if not _drop(unit, "turret", 1.5): return false
	if combat.mode != combat.GHOST: for d in old: d._expire()
	return true

func _mine(unit) -> bool:
	var old := _owned(unit, "mine")
	if not _drop(unit, "mine", 1.0): return false
	if old.size() >= MAX_MINES and combat.mode != combat.GHOST: old[0]._expire()
	return true

# ---------------------------------------------------------------- self

func _cloak(unit) -> bool:
	if unit.cloaked and not unit.remote: return false
	if not unit.remote:                  # otherwise its own computer says when it is veiled
		unit.cloaked = true
		unit.add_buff("cloak", 7.0 if unit.is_hero else 8.0)
	var p: Vector3 = unit.global_position + Vector3.UP * 0.95
	# the outline breaks into dim splinters that slide upward and go dark
	for i in 14: fx.bit("gem", p + Vector3(randf_range(-0.35, 0.35), randf_range(-0.8, 0.8), randf_range(-0.35, 0.35)), Vector3(randf_range(-0.4, 0.4), randf_range(0.6, 1.8), randf_range(-0.4, 0.4)), Color("5a5478"), randf_range(0.35, 0.7), 0.09, 4.0, 0.5, 0.7)
	for i in 4: fx.smoke(p + fx._rv(0.3), fx._rv(0.5), Color("6e6c80"), 0.6, 0.3, 0.9, 0.0, 0.3)
	fx.flash(p, Color("a877ff"), 0.7, 0.16, 0.7)
	return true

func _dash(unit) -> bool:
	var mv: Vector2 = unit.cmd.get("move", Vector2.ZERO); var fwd := _forward(unit); var right := Vector3(-fwd.z, 0, fwd.x)
	var dir := (right * mv.x + fwd * mv.y)
	dir = dir.normalized() if dir.length_squared() > 0.05 else fwd
	var secs := 0.26 if unit.is_hero else 0.22
	unit.launch(dir * 19.0)
	unit.add_buff("dash", secs)
	_add("dash", unit, secs, {"dir": dir, "hit": {}, "damage": 55.0 if unit.is_hero else 0.0})
	var f: Dictionary = Fx.FLAVOUR[fx.flavour_of(unit)]
	fx.ring(unit.global_position + Vector3.UP, dir, f.col, 0.2, 1.1, 0.3, 0.2, Fx.Ring.PLAIN, 1.2)
	return true

func _hover(unit) -> bool:
	if unit.has_buff("hover"): return false
	var secs := 5.0 if unit.is_hero else 4.0
	unit.launch(Vector3(unit.velocity.x, 6.5, unit.velocity.z))
	unit.add_buff("hover", secs, 6.5)
	_add("hover", unit, secs, {"turn": 0.0})
	for i in 8:
		var a := TAU * i / 8.0
		fx.smoke(unit.global_position + Vector3.UP * 0.1, Vector3(cos(a) * 3.0, 0.3, sin(a) * 3.0), Color("9a9c9e"), 0.7, 0.15, 0.7, 0.0, 0.4)
	return true

# ---------------------------------------------------------------- area effects

func _shockwave(unit) -> bool:
	var hero: bool = unit.is_hero
	var radius := 10.0 if hero else 8.0; var damage := 95.0 if hero else 55.0
	var fl: String = fx.flavour_of(unit); var f: Dictionary = Fx.FLAVOUR[fl]; var p: Vector3 = unit.global_position + Vector3.UP * 0.2
	for n in combat.targets_near(p + Vector3.UP * 0.8, radius, unit.team):
		var c: Vector3 = combat.center_of(n)
		if not combat.line_of_sight(p + Vector3.UP, c): continue
		var k: float = 1.0 - 0.6 * clampf(combat.gap_to(n, p) / radius, 0.0, 1.0)
		combat.hurt(n, damage * k, unit, "shockwave", c, false, 1.6, 1.0, unit.team)
		if is_instance_valid(n) and n.has_method("launch") and n.get("alive") and combat.mode != combat.GHOST:
			var away := c - p; away.y = 0.0
			n.launch(away.normalized() * 11.0 * k + Vector3.UP * 5.5 * k)
			if n.has_method("add_buff") and not n.is_hero: n.add_buff("slow", 1.6, 0.6)
	fx.light(p + Vector3.UP, f.col, radius * 1.6, 4.0, 0.45)
	if fl == "crystal": # a struck chord: standing waves and a ring of rising splinters
		fx.ground_ring(p, f.col, 0.4, radius, 0.55, 0.2, Fx.Ring.CHORD, 0.8)
		for i in 1: fx.ring(p + Vector3.UP * (0.8 + i * 0.7), Vector3.UP, [f.bit2, f.hot][i], 0.4, radius * (0.8 - i * 0.2), 0.6, 0.2, Fx.Ring.CHORD, 0.5)
		for i in 26:
			var a := TAU * i / 26.0; var r := randf_range(1.5, radius * 0.85); fx.bit("gem", p + Vector3(cos(a) * r, 0, sin(a) * r), Vector3(cos(a), randf_range(3, 6), sin(a)), f.bit if i % 2 else f.bit2, randf_range(0.8, 1.3), randf_range(0.12, 0.3), 0.15, 12.0, 0.8)
	else: # the ground itself heaves: spokes of soil and root
		fx.ground_ring(p, f.deep, 0.5, radius, 0.45, 0.1, Fx.Ring.PLAIN, 1.0)
		for i in 9:
			var a := TAU * i / 9.0; var d := Vector3(cos(a), 0, sin(a))
			for j in 4:
				var q := p + d * (1.2 + j * radius * 0.2)
				fx.bit("lump", q, d * 2.0 + Vector3(0, randf_range(3.5, 6.5), 0), f.bit2, 1.3, randf_range(0.1, 0.24), 0.15)
				if j % 2 == 0: fx.bit("leaf", q, d * 2.0 + Vector3(0, randf_range(2, 5), 0) + fx._rv(1.0), f.bit, 1.9, 0.14, 0.15, 4.0)
				fx.smoke(q, d * 2.5 + Vector3.UP * randf_range(0.8, 2.4), Color("76777a"), randf_range(0.7, 1.2), 0.25, 1.2, 0.0, 0.55)
		fx.scorch(p, Vector3.UP, Color("201e1e"), 3.0, 0.8, f.col, 14.0)
	return true

func _heal_pulse(unit) -> bool:
	var hero: bool = unit.is_hero
	var radius := 12.0 if hero else 9.0; var amount := 75.0 if hero else 45.0; var any := false
	for a in combat.game.units:
		if not is_instance_valid(a) or not a.alive or a.team != unit.team or a.vehicle != null: continue
		if a.hp < a.max_hp and a.global_position.distance_to(unit.global_position) <= radius: any = true
	if not any and combat.mode != combat.GHOST: return false
	for a in combat.game.units.duplicate():
		if is_instance_valid(a) and a.alive and a.team == unit.team and a.vehicle == null and a.global_position.distance_to(unit.global_position) <= radius: a.heal(amount, unit)
	_add("mend", unit, 4.0, {"radius": radius})
	var f: Dictionary = Fx.FLAVOUR[fx.flavour_of(unit)]; var p: Vector3 = unit.global_position + Vector3.UP * 0.15
	if hero: # lamplight spreading over the sea floor
		fx.light(p + Vector3.UP * 2.0, Color("ffd9a0"), radius * 1.8, 5.0, 1.4)
		fx.ground_ring(p, Color("ffd9a0"), 0.4, radius, 0.9, 0.13, Fx.Ring.PLAIN, 0.8)
		for i in 22: fx.spark(p + Vector3(randf_range(-1, 1), 0.1, randf_range(-1, 1)) * radius * 0.6, Vector3(0, randf_range(0.8, 2.0), 0), Color("ffe2bc"), randf_range(1.0, 2.0), randf_range(0.03, 0.07), 0.0, -0.2, 2.0)
	else:
		for i in 2: fx.ring(p + Vector3.UP * i * 0.9, Vector3.UP, [f.hot, f.bit2][i], 0.3, radius * (1.0 - i * 0.25), 0.8, 0.2, Fx.Ring.CHORD, 1.1)
		for i in 20:
			var a := TAU * i / 20.0; fx.spark(p + Vector3(cos(a), 0, sin(a)) * radius * randf_range(0.2, 0.8), Vector3(0, randf_range(1, 2.4), 0), f.hot, randf_range(0.7, 1.4), 0.15, 0.0, 0.0, 1.4, Fx.Spark.STAR)
		fx.light(p + Vector3.UP, f.col, radius, 2.5, 0.6)
	return true

func _scan(unit) -> bool:
	var t: float = combat.now() + SCAN_TIME; var p: Vector3 = unit.global_position; var f: Dictionary = Fx.FLAVOUR[fx.flavour_of(unit)]
	for n in combat.targets_near(p, SCAN_RADIUS, unit.team, false):
		if n.has_method("add_buff"): n.add_buff("scanned", SCAN_TIME)
		if n.get("cloaked") and n.global_position.distance_to(p) < 24.0 and combat.mode != combat.GHOST:
			n.cloaked = false
			if n.get("remote"): combat.game.net.tell(["unveil"], 0, n.person)
		var id: int = n.get_instance_id()
		if _marks.has(id): _marks[id].until = t; _marks[id].team = unit.team
		else: _marks[id] = {"node": null, "target": n, "until": t, "team": unit.team}
	var fwd := _forward(unit)
	fx.ground_ring(p + Vector3.UP * 0.2, f.col, 1.0, 14.0, 0.9, 0.4, Fx.Ring.SWEEP, 1.0, fwd)
	fx.beam(p + Vector3.UP * 1.6, p + Vector3.UP * 7.0, f.hot, 0.06, 0.8, Fx.Beam.THREAD, 1.6)
	return true

func _process(_delta: float) -> void:
	if _marks.is_empty(): return
	var t: float = combat.now(); var pl = combat.game.get("player")
	var viewer: int = pl.team if pl != null and is_instance_valid(pl) else -1
	for id in _marks.keys():
		var m: Dictionary = _marks[id]
		var gone: bool = not is_instance_valid(m.target) or not m.target.alive or t > m.until
		if gone:
			if m.node: m.node.queue_free()
			_marks.erase(id); continue
		if m.team != viewer:
			if m.node: m.node.visible = false
			continue
		if m.node == null: m.node = _make_mark()
		m.node.visible = m.target.get("vehicle") == null
		var h: float = 2.3
		if m.target.def.has("size"): h = m.target.def.size.y + 0.9
		m.node.global_position = m.target.global_position + Vector3.UP * (h + 0.08 * sin(t * 5.0)); m.node.rotation.y = t * 2.0

func _make_mark() -> MeshInstance3D:
	if _mark_mesh == null:
		_mark_mesh = Fx.MeshB.new().gem(Vector3(0, -0.22, 0), Vector3(0, 0.16, 0), 0.12, Color.WHITE, 3, 0.75).build()
		_mark_mat = StandardMaterial3D.new(); _mark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; _mark_mat.no_depth_test = true
		_mark_mat.albedo_color = Color(1.0, 0.62, 0.2); _mark_mat.disable_fog = true; _mark_mat.render_priority = 5
	var mi := MeshInstance3D.new(); mi.mesh = _mark_mesh; mi.material_override = _mark_mat; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi); mi.top_level = true
	return mi

# ---------------------------------------------------------------- hook

## Reels a soldier in. Walls and vehicles do not budge, so the caster is pulled to them instead.
func _drag_hook(unit) -> bool:
	var origin: Vector3 = unit.eye_pos(); var dir: Vector3 = unit.aim_dir(); var ex: Array[RID] = [unit.get_rid()]
	var hit: Dictionary = combat.cast(origin, origin + dir * HOOK_RANGE, unit.team, ex)
	var node = hit.get("collider")
	if node == null or not combat._is(node, 2):
		var best = null; var ba := 0.07
		for n in combat.targets_near(origin, HOOK_RANGE, unit.team, false):
			if not combat._is(n, 2): continue
			var a := dir.angle_to(combat.center_of(n) - origin)
			if a < ba and combat.line_of_sight(origin, combat.center_of(n)): ba = a; best = n
		if best != null: node = best; hit = {"position": combat.center_of(best), "normal": -dir}
	var f: Dictionary = Fx.FLAVOUR[fx.flavour_of(unit)]
	if hit.is_empty():
		_add("hook", unit, 0.16, {"target": null, "point": origin + dir * HOOK_RANGE * 0.6})
		unit.ability_ready_at = combat.now() + 1.5       # a miss only costs a moment
		return true
	var p: Vector3 = hit.position
	for i in 10: fx.spark(p, fx._rv(4.0), f.col, 0.4, 0.045, 0.02, 9.0, 1.4, Fx.Spark.DROP)
	fx.flash(p, f.hot, 0.5, 0.12, 1.5)
	if combat._is(node, 2):
		var to: Vector3 = unit.global_position - node.global_position; var dist := to.length()
		combat.hurt(node, 45.0 if unit.is_hero else 25.0, unit, "drag_hook", p, false, 1.0, 1.0, unit.team)
		if is_instance_valid(node) and node.alive and combat.mode != combat.GHOST:
			node.launch(to.normalized() * clampf((dist - 1.8) * 2.0, 0.0, 34.0) + Vector3.UP * (3.5 + maxf(to.y, 0.0) * 1.2))
			if node.has_method("add_buff"): node.add_buff("stun", 0.55 if not node.is_hero else 0.2)
		_add("hook", unit, 0.4, {"target": node, "point": p})
	else:
		var to: Vector3 = p - unit.global_position; var dist := to.length()
		var flat := Vector3(to.x, 0, to.z)
		combat.shove(unit, flat.normalized() * clampf(flat.length() * 1.7, 0.0, 26.0) + Vector3.UP * clampf(5.0 + maxf(to.y, 0.0) * 1.5, 5.0, 15.0))
		_add("hook", unit, clampf(dist * 0.03, 0.2, 0.6), {"target": null, "point": p})
	return true
