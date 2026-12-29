extends Node
## Weapons, damage and explosions. Every attack in the game goes through fire() or explode().
##
## extra keys understood by fire(): attacker (Unit to credit), spread_mult (float), muzzle (Vector3, visual origin only).
## Friends never block or take infantry fire; friendly vehicles block it unharmed. Own explosions hurt their owner at half strength.
const Fx := preload("res://scripts/combat/fx.gd")
const Shots := preload("res://scripts/combat/projectile.gd")
const Abilities := preload("res://scripts/combat/abilities.gd")
const Deployable := preload("res://scripts/combat/deployables.gd")

const WORLD := 1
const UNITS := 2
const VEHICLES := 4
const DEPLOYS := 8
const ALL := 15
const MELEE_ARC := 0.42             # cosine of the half angle
const HERO_HEADSHOT_CAP := 1.35
## Support weapons that mend friends: health per hit for soldiers, for hulls and deployables.
const MEND := {"tuning_fork": [4.5, 12.0], "brine_sprayer": [4.5, 12.0], "sporecaster": [3.0, 7.0], "scrap_blunderbuss": [0.0, 10.0]}
const BEAM_ASSIST := 0.075          # radians

var game: Node
var fx: Node3D
var shots: Node3D
var abilities: Node
var deployables: Array = []         ## live deployables, both teams
var _query := PhysicsRayQueryParameters3D.new()
var _los := PhysicsRayQueryParameters3D.new()
var _depth := 0                     # explosions caused by explosions
## What the attack being worked out now does: REAL harm; nothing, because another computer decides about it and this one only shows it
## (GHOST); or harm we report to the host, because we are an online guest (MINE). Always REAL in a battle on one computer.
enum { REAL, GHOST, MINE }
var mode := REAL
var base := REAL                    # mode outside any attack
var dice := RandomNumberGenerator.new()      # spread. Seeded per shot, so every computer draws the same tracers

func setup(match_node: Node) -> void:
	game = match_node
	if game.get("guest") == true: base = GHOST; mode = GHOST

func _ready() -> void:
	_query.collision_mask = ALL; _los.collision_mask = WORLD
	fx = Fx.new(); fx.name = "FxPool"; fx.setup(game)
	_holder("Fx").add_child(fx)
	shots = Shots.new(); shots.name = "Shots"; shots.setup(self, fx)
	_holder("Projectiles").add_child(shots)
	abilities = Abilities.new(); abilities.name = "Abilities"; abilities.setup(self)
	add_child(abilities)
	Bus.match_started.connect(_on_match_started)

func _holder(nm: String) -> Node:
	var n := game.get_node_or_null(nm) if game else null
	return n if n else self

func now() -> float:
	return float(game.elapsed) if game and "elapsed" in game else fx.now

func _on_match_started(m: Node) -> void:
	if m != game or game.get("kit") == null or game.get("guest") == true: return      # a guest hears of them from the host
	for t: Dictionary in game.kit.turrets: place("emplacement", int(t.get("team", -1)), t.pos, float(t.get("yaw", 0.0)), null)

## Create a deployable. kinds: turret, emplacement, mine, medkit, ammo_crate, shield_wall
func place(kind: String, team: int, pos: Vector3, yaw: float, owner_unit, opts := {}) -> StaticBody3D:
	if game.get("guest") == true and not opts.has("nid"): return null      # only the host places things
	var d := Deployable.new()
	d.setup(self, kind, team, pos, yaw, owner_unit, opts)
	_holder("Projectiles").add_child(d)
	deployables.append(d)
	var net = game.get("net")
	if net != null:
		if opts.has("nid"): d.nid = opts.nid; net.things[d.nid] = d; d._born -= float(opts.age)
		else: net.placed(d)
	return d

## Pushes a target, unless this attack is only for show here.
func shove(n, vel: Vector3) -> void:
	if mode != GHOST and is_instance_valid(n) and n.has_method("launch") and n.get("alive"): n.launch(vel)

# ---------------------------------------------------------------- queries

func line_of_sight(from: Vector3, to: Vector3) -> bool:
	_los.from = from; _los.to = to
	return _space().intersect_ray(_los).is_empty()

func _space() -> PhysicsDirectSpaceState3D:
	return fx.get_world_3d().direct_space_state

## First thing a shot from `team` would strike. Friendly soldiers and deployables are passed through unless hit_friends.
func cast(from: Vector3, to: Vector3, team: int, exclude: Array[RID], hit_friends := false) -> Dictionary:
	_query.from = from; _query.to = to; _query.exclude = exclude
	var ex := exclude
	for i in 10:
		var hit := _space().intersect_ray(_query)
		if hit.is_empty(): return hit
		var c = hit.collider
		if hit_friends or not (c.collision_layer & (UNITS | DEPLOYS)) or c.get("team") != team: return hit
		if ex == exclude: ex = exclude.duplicate()
		ex.append(c.get_rid()); _query.exclude = ex
	return {}

func _rids(shooter, attacker) -> Array[RID]:
	var out: Array[RID] = []
	for n in [shooter, attacker]:
		if n == null or not is_instance_valid(n): continue
		if n is CollisionObject3D: out.append(n.get_rid())
		var v = n.get("vehicle")
		if v != null and is_instance_valid(v): out.append(v.get_rid())
	return out

func _is(node, layer: int) -> bool:
	return node != null and is_instance_valid(node) and node is CollisionObject3D and (node.collision_layer & layer) != 0

func center_of(n) -> Vector3:
	if n.has_method("center_pos"): return n.center_pos()
	var d = n.get("def")
	if d is Dictionary and d.has("size"): return n.global_position + Vector3.UP * float(d.size.y) * 0.5
	return n.global_position + Vector3.UP * float(n.get("half_height") if n.get("half_height") != null else 0.9)

## Distance from a point to the surface of a target, roughly.
func gap_to(n, pos: Vector3) -> float:
	var d = n.get("def")
	if d is Dictionary and d.has("size"):
		var h: Vector3 = d.size * 0.5; var l: Vector3 = n.to_local(pos) - Vector3(0, h.y, 0)
		return Vector3(maxf(absf(l.x) - h.x, 0), maxf(absf(l.y) - h.y, 0), maxf(absf(l.z) - h.z, 0)).length()
	return maxf(0.0, center_of(n).distance_to(pos) - (0.55 if n.get("class_id") != null else 0.4))

## Living enemies of `team` (soldiers on foot, crewed or enemy-owned vehicles, deployables) within reach of a point.
func targets_near(pos: Vector3, radius: float, team: int, include_deployables := true) -> Array:
	var out := []
	for u in game.units:
		if is_instance_valid(u) and u.alive and u.team != team and u.vehicle == null and gap_to(u, pos) <= radius: out.append(u)
	for v in game.vehicles:
		if is_instance_valid(v) and v.alive and v.team != team and gap_to(v, pos) <= radius: out.append(v)
	if include_deployables:
		for d in deployables:
			if is_instance_valid(d) and d.alive and d.team != team and gap_to(d, pos) <= radius: out.append(d)
	return out

# ---------------------------------------------------------------- firing

func fire(shooter, weapon_id: String, origin: Vector3, dir: Vector3, team: int, extra := {}) -> void:
	if not Data.WEAPONS.has(weapon_id): push_warning("combat: unknown weapon " + weapon_id); return
	var d: Dictionary = Data.WEAPONS[weapon_id]
	var attacker = extra.get("attacker", shooter)
	if attacker != null and not is_instance_valid(attacker): attacker = null
	dir = dir.normalized()
	var muzzle: Vector3 = extra.get("muzzle", origin)
	var flavour: String = fx.weapon_flavour(weapon_id, shooter)
	fx.ctx_flavour = flavour if d.kind != "thrown" else fx.flavour_of(attacker)
	Bus.shot_fired.emit(shooter, weapon_id, muzzle, dir)
	var ex := _rids(shooter, attacker)
	var spread := deg_to_rad(float(d.spread)) * float(extra.get("spread_mult", 1.0))
	# scoped rifles are only precise when aimed
	if d.zoom >= 4.0 and shooter != null and shooter.get("aiming") == false: spread += deg_to_rad(2.2)
	spread = extra.get("spread", spread)
	var roll: int = extra.get("seed", randi() & 0xffff); dice.seed = roll
	var was := mode; var net = game.get("net") if game else null
	if net != null:
		mode = extra.mode if extra.has("mode") else net.mode_for(shooter, attacker)
		if not extra.has("mode") and mode != GHOST: net.fired(shooter, weapon_id, origin, dir, spread, roll, attacker)
	match d.kind:
		"projectile":
			var col: Color = d.color if d.color != Color.WHITE else Fx.FLAVOUR[flavour].col
			for i in int(d.pellets): shots.launch(weapon_id, d, origin, _scatter(dir, spread) * float(d.speed), team, attacker, ex, flavour, col)
		"hitscan": _hitscan(weapon_id, d, origin, muzzle, dir, spread, team, attacker, ex)
		"beam": _beam(weapon_id, d, origin, muzzle, _scatter(dir, spread * 0.3), team, attacker, ex)
		"melee": _melee(weapon_id, d, shooter, origin, dir, team, attacker, ex)
		"thrown":
			var fl: String = fx.flavour_of(attacker)
			shots.launch(weapon_id, d, origin, dir * float(d.speed), team, attacker, ex, fl, Fx.FLAVOUR[fl].col)
	mode = was

func _scatter(dir: Vector3, spread: float) -> Vector3:
	if spread <= 0.0: return dir
	var side := dir.cross(Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT).normalized(); var up := side.cross(dir)
	var a := dice.randf() * TAU; var r := tan(minf(spread, 1.0)) * sqrt(dice.randf())
	return (dir + side * cos(a) * r + up * sin(a) * r).normalized()

func _hitscan(id: String, d: Dictionary, origin: Vector3, muzzle: Vector3, dir: Vector3, spread: float, team: int, attacker, ex: Array[RID]) -> void:
	var tally := {}                 # victim -> [damage, pos, headshot, node]
	var pellets := int(d.pellets); var style := _tracer_style(id); var reach: float = d.range
	for i in pellets:
		var pd := _scatter(dir, spread); var to := origin + pd * reach
		var hit := cast(origin, to, team, ex, MEND.has(Data.base_id(id)))
		if not hit.is_empty(): to = hit.position
		if MEND.has(Data.base_id(id)) and not hit.is_empty() and hit.collider.get("team") == team:
			if _mend(hit.collider, id, attacker):
				Bus.impact.emit(hit.position, hit.normal, id, hit.collider)
				_draw_tracer(id, d, muzzle, to, style, pellets); continue
			hit = cast(origin, origin + pd * reach, team, ex)
			to = hit.position if not hit.is_empty() else origin + pd * reach
		_draw_tracer(id, d, muzzle, to, style, pellets)
		if hit.is_empty(): continue
		fx.ctx_flavour = fx.weapon_flavour(id)
		Bus.impact.emit(hit.position, hit.normal, id, hit.collider)
		if not hit.collider.has_method("take_damage"): continue
		var amount: float = d.damage
		if pellets > 1: amount *= lerpf(1.0, 0.35, clampf((origin.distance_to(to) / reach - 0.35) / 0.65, 0.0, 1.0))
		var head := is_headshot(hit.collider, hit.position) and pellets == 1
		var key: int = hit.collider.get_instance_id()
		if tally.has(key): tally[key][0] += amount
		else: tally[key] = [amount, hit.position, head, hit.collider]
	for k in tally:
		var t: Array = tally[k]
		hurt(t[3], t[0], attacker, id, t[1], t[2], d.vs_vehicle, d.headshot, team)

func _tracer_style(id: String) -> int:
	match Data.base_id(id):
		"cantor_lance", "requiem": return Fx.Beam.WAVE
		"eel_coil": return Fx.Beam.ARC
		"longbough", "survey_rifle", "prism_needle": return Fx.Beam.THREAD
	return Fx.Beam.STREAK

func _draw_tracer(_id: String, d: Dictionary, from: Vector3, to: Vector3, style: int, pellets: int) -> void:
	if not fx.near(from, 220.0): return
	match style:
		Fx.Beam.WAVE: fx.beam(from, to, d.color, 0.035 if d.damage < 25 else 0.06, 0.13, style, 1.8)
		Fx.Beam.ARC: fx.beam(from, to, d.color, 0.05, 0.12, style, 2.6)
		Fx.Beam.THREAD: fx.beam(from, to, d.color, 0.03, 0.75, style, 1.7)
		_: fx.beam(from, to, d.color, 0.018 if pellets > 1 else 0.03, 0.11, style, 1.8)

func _beam(id: String, d: Dictionary, origin: Vector3, muzzle: Vector3, dir: Vector3, team: int, attacker, ex: Array[RID]) -> void:
	var mends := MEND.has(Data.base_id(id)); var reach: float = d.range
	var hit := cast(origin, origin + dir * reach, team, ex, mends)
	if mends and not hit.is_empty() and hit.collider.get("team") == team and not _needs_mending(hit.collider, id):
		hit = cast(origin, origin + dir * reach, team, ex)       # healthy friends are not in the way
	var node = hit.get("collider"); var end: Vector3 = hit.get("position", origin + dir * reach)
	if not _beam_wants(node, team, mends, id):
		node = null
		var wide = _beam_assist(origin, dir, reach, team, mends, id, attacker)
		if wide != null:
			var c := center_of(wide); var h2 := cast(origin, origin + (c - origin).normalized() * (reach + 1.0), team, ex, mends)
			if not h2.is_empty() and h2.collider == wide: node = wide; end = h2.position; hit = h2
	var side := dir.cross(Vector3.UP).normalized() * 0.28
	match Data.base_id(id):
		"tuning_fork":
			for s: float in [-0.2, 0.2]: fx.beam(muzzle + side * s, end, d.color, 0.05, 0.15, Fx.Beam.WAVE, 2.0)
		"brine_sprayer": fx.beam(muzzle, end + dir * 0.4, d.color, 0.13, 0.16, Fx.Beam.SPRAY, 1.3)
		_:
			for s: float in [-1.0, 1.0]: fx.beam(muzzle + side * s, end, d.color, 0.05, 0.12, Fx.Beam.ARC, 3.0)
			fx.light(end - dir * 0.3, d.color, 5.0, 1.6, 0.12)
	if node == null:
		if not hit.is_empty(): Bus.impact.emit(end, hit.normal, id, null)
		return
	Bus.impact.emit(end, hit.normal, id, node)
	if node.get("team") == team: _mend(node, id, attacker)
	else: hurt(node, d.damage, attacker, id, end, false, d.vs_vehicle, 1.0, team)

func _beam_wants(n, team: int, mends: bool, id: String) -> bool:
	if n == null or not n.has_method("take_damage"): return false
	return n.get("team") != team or (mends and _needs_mending(n, id))

func _beam_assist(origin: Vector3, dir: Vector3, reach: float, team: int, mends: bool, id: String, attacker):
	var best = null; var ba := INF
	for list: Array in [game.units, game.vehicles, deployables]:
		for n in list:
			if not is_instance_valid(n) or not n.alive or n == attacker or n.get("vehicle") != null: continue
			if n.team == team and not (mends and _needs_mending(n, id)): continue
			var v := center_of(n) - origin; var l := v.length()
			if l > reach or l < 0.1: continue
			var a := dir.angle_to(v) - atan2(0.45, l)
			if a < BEAM_ASSIST and a < ba: ba = a; best = n
	return best

func _needs_mending(n, id: String) -> bool:
	if n.get("hp") == null or not n.get("alive") or n.hp >= n.max_hp: return false
	return MEND[Data.base_id(id)][0] > 0.0 if _is(n, UNITS) else (n.has_method("repair"))

func _mend(n, id: String, attacker) -> bool:
	if not _needs_mending(n, id): return false
	if mode == GHOST: return true
	if mode == MINE: game.net.ask(["mend", n.nid, id]); return true
	if _is(n, UNITS): n.heal(MEND[Data.base_id(id)][0], attacker)
	else: n.repair(MEND[Data.base_id(id)][1])
	return true

func _melee(id: String, d: Dictionary, shooter, origin: Vector3, dir: Vector3, team: int, attacker, ex: Array[RID]) -> void:
	var flat := Vector3(dir.x, 0, dir.z).normalized(); var reach: float = d.range; var struck := []
	var base: Vector3 = shooter.global_position if shooter is Node3D else origin - Vector3.UP * 1.5
	_draw_swing(id, base, flat, reach, dir)
	for n in targets_near(origin, reach, team):
		var v := center_of(n) - origin; v.y = 0.0
		var close: bool = v.length() < 1.2 or (n.get("def") is Dictionary and n.def.has("size"))
		if not close and v.normalized().dot(flat) < MELEE_ARC: continue
		if close and v.length() > 0.3 and v.normalized().dot(flat) < 0.0: continue
		if not line_of_sight(origin, center_of(n)): continue
		struck.append(n)
	for n in struck:
		if not is_instance_valid(n): continue
		var p := center_of(n) - flat * 0.3
		Bus.impact.emit(p, -flat, id, n)
		hurt(n, d.damage, attacker, id, p, false, d.vs_vehicle, 1.0, team)
		shove(n, flat * 7.0 + Vector3.UP * 3.0)
	if struck.is_empty():
		var hit := cast(origin, origin + dir * reach, team, ex)
		if not hit.is_empty(): Bus.impact.emit(hit.position, hit.normal, id, null)
	if d.splash > 0.0:
		var p := base + flat * minf(reach * 0.6, 2.4) + Vector3.UP * 0.3
		_radial(p, d.splash, d.splash_damage, attacker, team, id, d.vs_vehicle, struck, false)

func _draw_swing(id: String, base: Vector3, flat: Vector3, reach: float, _dir: Vector3) -> void:
	var fl: String = fx.weapon_flavour(id); var f: Dictionary = Fx.FLAVOUR[fl]
	var splash: float = Data.WEAPONS[id].splash
	var side := flat.cross(Vector3.UP)
	for i in 9:
		var a := lerpf(-1.0, 1.0, i / 8.0); var out := (flat * cos(a) + side * sin(a)); var p := base + out * reach * 0.75 + Vector3.UP * (1.3 - 0.4 * a)
		fx.smoke(p, out * 2.0 + side * 3.0, Color("8b8d8e"), 0.45, 0.12, 0.55, 0.0, 0.28)
		match fl:
			"amber": fx.bit("leaf", p, side * 5.0 + out * 2.0 + Vector3.UP, f.bit, 0.9, 0.1, 1.2, 6.0)
			"slag": fx.spark(p, side * 7.0 + out * 3.0, f.hot, 0.35, 0.03, 0.03, 10.0, 3.0)
			"crystal": fx.bit("gem", p, side * 4.0 + out * 3.0, f.bit2, 0.7, 0.1, 1.2, 9.0, 0.7)
			"brine": fx.spark(p, side * 5.0 + out * 2.0, f.col, 0.5, 0.05, 0.02, 9.0, 1.3, Fx.Spark.DROP)
	if Data.base_id(id) == "anchor_chain": fx.beam(base + Vector3.UP * 1.2, base + flat * reach + Vector3.UP * 0.7, Color("6e7674"), 0.09, 0.22, Fx.Beam.CORD, 1.0)
	if splash > 0.0:
		var p := base + flat * minf(reach * 0.6, 2.4) + Vector3.UP * 0.1
		fx.ring(p, Vector3.UP, f.col, 0.4, splash, 0.35, 0.3, Fx.Ring.COG if fl == "slag" else Fx.Ring.CHORD, 1.4)
		fx.scorch(p, Vector3.UP, Color("2a2420"), 1.3, 0.6, f.col, 10.0)
		for i in 10:
			var a := TAU * i / 10.0; fx.smoke(p, Vector3(cos(a), 0.25, sin(a)) * 5.0, Color("858687"), 0.8, 0.25, 1.0, 0.0, 0.5)

# ---------------------------------------------------------------- projectile callbacks

func shot_hit(s, hit: Dictionary) -> void:
	var c = hit.collider; var d: Dictionary = s.def
	fx.ctx_flavour = s.flavour
	Bus.impact.emit(hit.position, hit.normal, s.weapon, c)
	var direct = null
	if c.has_method("take_damage") and c.get("team") != s.team:
		direct = c
		# a direct hit replaces the blast for the thing struck, so it is counted once
		hurt(c, float(d.damage) + float(d.splash_damage) * 0.5, s.attacker, s.weapon, hit.position, is_headshot(c, hit.position), d.vs_vehicle, d.headshot if d.splash <= 0.0 else 1.0, s.team)
	if d.splash > 0.0: explode(hit.position + hit.normal * 0.15, d.splash, d.splash_damage, s.attacker, s.team, s.weapon, d.vs_vehicle, direct)

func shot_fused(s) -> void:
	fx.ctx_flavour = s.flavour
	explode(s.pos + Vector3.UP * 0.1, s.def.splash, s.def.splash_damage, s.attacker, s.team, s.weapon, s.def.vs_vehicle)

# ---------------------------------------------------------------- damage

func is_headshot(n, pos: Vector3) -> bool:
	if not _is(n, UNITS): return false
	return pos.y > (n.head_line() if n.has_method("head_line") else n.global_position.y + 1.48)

func hurt(n, amount: float, attacker, weapon_id: String, pos: Vector3, head: bool, vs_vehicle: float, head_mult: float, team: int) -> void:
	if mode == GHOST or n == null or not is_instance_valid(n) or not n.has_method("take_damage") or n.get("alive") == false: return
	if n.get("team") == team and n != attacker: return
	if attacker != null and not is_instance_valid(attacker): attacker = null
	if _is(n, VEHICLES): amount *= vs_vehicle; head = false
	elif _is(n, DEPLOYS): amount *= maxf(1.0, vs_vehicle * 0.5); head = false
	elif head: amount *= minf(head_mult, HERO_HEADSHOT_CAP) if n.get("is_hero") else head_mult
	n.take_damage(amount, attacker, weapon_id, pos, head)

func explode(pos: Vector3, radius: float, damage: float, attacker, team: int, weapon_id: String, vs_vehicle := 1.0, exclude = null) -> void:
	if attacker != null and not is_instance_valid(attacker): attacker = null
	if _depth > 6: return
	_depth += 1
	var fl: String = fx.flavour_of(attacker)
	if fl == "neutral": fl = fx.weapon_flavour(weapon_id)
	Bus.explosion.emit(pos, radius, Fx.FLAVOUR[fl].col, attacker)
	fx.ctx_flavour = ""
	_radial(pos, radius, damage, attacker, team, weapon_id, vs_vehicle, [] if exclude == null else [exclude], true)
	_depth -= 1

func _radial(pos: Vector3, radius: float, damage: float, attacker, team: int, weapon_id: String, vs_vehicle: float, skip: Array, hurts_owner: bool) -> void:
	var list := targets_near(pos, radius, team)
	if hurts_owner and attacker != null and _is(attacker, UNITS) and attacker.get("alive") and attacker.get("vehicle") == null and attacker.team == team and gap_to(attacker, pos) <= radius: list.append(attacker)
	var eye := pos + Vector3.UP * 0.35
	for n in list:
		if skip.has(n) or not is_instance_valid(n): continue
		var c := center_of(n)
		if not line_of_sight(eye, c) and not line_of_sight(eye, c + Vector3.UP * 0.7) and not line_of_sight(eye, c - Vector3.UP * 0.6): continue
		var k := 1.0 - clampf((gap_to(n, pos) - radius * 0.15) / (radius * 0.85), 0.0, 1.0)
		var amount := damage * lerpf(0.2, 1.0, k)
		if n == attacker: amount *= 0.5
		hurt(n, amount, attacker, weapon_id, pos, false, vs_vehicle, 1.0, team)
		if k > 0.35 and is_instance_valid(n) and n.has_method("launch") and n.get("alive") and not n.get("is_hero"):
			var away := c - pos; away.y = 0.0
			shove(n, away.normalized() * 6.0 * k + Vector3.UP * 4.5 * k)

# ---------------------------------------------------------------- unit actions

func throw_grenade(unit) -> void:
	var dir: Vector3 = unit.aim_dir(); var eye: Vector3 = unit.eye_pos()
	var ex := _rids(unit, unit)
	var hit := cast(eye, eye + dir * 0.6, unit.team, ex)
	var from := eye + dir * (0.5 if hit.is_empty() else maxf(0.0, eye.distance_to(hit.position) - 0.1))
	fire(unit, "frag", from, dir, unit.team, {"attacker": unit, "spread": 0.0})

## False when the ability cannot be used right now (the unit then keeps its cooldown).
func use_ability(unit) -> bool:
	if game.get("guest") == true:       # the host uses it for us, but what only moves ourselves starts at once
		game.net.ask(["ability"])
		if not unit.def.ability in game.net.LOCAL: return false
	return abilities.use(unit)
