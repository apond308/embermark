extends StaticBody3D
## Things soldiers leave on the battlefield: turret, emplacement (map turret), mine, medkit, ammo_crate, shield_wall.
## Create them with combat.place(...). Physics layer 8. Each faction builds its own version of each shape.
const Fx := preload("res://scripts/combat/fx.gd")

## hp, life in seconds (0 = permanent), collision box size
const SPEC := {
	"turret": {"hp": 240.0, "life": 45.0, "box": Vector3(0.9, 1.35, 0.9)},
	"emplacement": {"hp": 520.0, "life": 0.0, "box": Vector3(1.1, 1.5, 1.1)},
	"mine": {"hp": 15.0, "life": 100.0, "box": Vector3(0.6, 0.18, 0.6)},
	"medkit": {"hp": 60.0, "life": 22.0, "box": Vector3(0.55, 0.6, 0.55)},
	"ammo_crate": {"hp": 90.0, "life": 30.0, "box": Vector3(0.85, 0.6, 0.6)},
	"shield_wall": {"hp": 650.0, "life": 10.0, "box": Vector3(4.0, 2.3, 0.4)},
}
const SIGHT := 36.0
const SENTRY_WAKE := 0.6      # seconds between spotting somebody and the first shot
const SENTRY_SPREAD := 1.6    # multiplies the weapon spread, so distance is some protection
const AID_RADIUS := 3.6
const SEALANT := 8.0          # health per half second beside a Syndicate supply crate
const REBUILD_TIME := 45.0
const MINE_ARM := 1.1

var combat: Node
var kind := ""
var team := -1
var hp := 1.0
var max_hp := 1.0
var alive := true
var owner_unit = null
var faction := ""
var flavour := "neutral"
var half_height := 0.5
var scale_mul := 1.0
var uses := 0
var nid := 0                  # number shared by all computers in an online battle

var _born := 0.0
var _next := 0.0
var _next_shot := 0.0
var _burst := 0
var _target = null
var _yaw := 0.0
var _pitch := 0.0
var _fixed_team := -1
var _rebuild_at := 0.0
var _given := {}
var _visual: Node3D
var _head: Node3D
var _glow: MeshInstance3D
var _shape: CollisionShape3D
static var _cache := {}

func setup(combat_node: Node, kind_: String, team_: int, pos: Vector3, yaw: float, owner_, opts := {}) -> void:
	combat = combat_node; kind = kind_; team = team_; _fixed_team = team_; owner_unit = owner_
	position = pos; rotation.y = yaw
	var s: Dictionary = SPEC[kind]
	scale_mul = opts.get("scale", 1.0); max_hp = opts.get("hp", s.hp); hp = max_hp
	half_height = s.box.y * 0.5 * scale_mul
	uses = opts.get("uses", 0)
	collision_layer = 8; collision_mask = 0

func _ready() -> void:
	_born = combat.now(); _next = _born + randf() * 0.2
	_shape = CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = SPEC[kind].box * scale_mul; _shape.shape = b
	_shape.position.y = b.size.y * 0.5 - (0.35 if kind == "shield_wall" else 0.0)
	add_child(_shape)
	if kind == "emplacement": _claim()
	_dress()
	if kind in ["medkit", "ammo_crate", "mine", "shield_wall"]:
		for u in combat.game.units: _let_through(u)
		Bus.unit_spawned.connect(_let_through)
	_visual.scale = Vector3.ONE * 0.15
	var tw := create_tween(); tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_visual, "scale", Vector3.ONE * scale_mul, 0.35)

func _exit_tree() -> void:
	if combat and is_instance_valid(combat): combat.deployables.erase(self)

## Soldiers walk through small items, and through their own side's wall.
func _let_through(u) -> void:
	if not is_instance_valid(u) or not (u is PhysicsBody3D): return
	if kind == "shield_wall" and u.team != team: return
	u.add_collision_exception_with(self)

func _dress() -> void:
	if faction == "" and team >= 0: faction = combat.game.faction_of(team)
	flavour = Fx.FACTION_FLAVOUR.get(faction, "neutral")
	if _visual: _visual.queue_free()
	_visual = Node3D.new(); add_child(_visual)
	var look := "turret" if kind == "emplacement" else kind
	var parts: Array = _meshes(look, flavour)
	_mesh_node(parts[0], _visual)
	_head = null
	if parts.size() > 1:
		_head = Node3D.new(); _head.position.y = 1.02; _visual.add_child(_head); _mesh_node(parts[1], _head)
	if kind == "emplacement": _visual.scale = Vector3.ONE * 1.15; scale_mul = 1.15
	# a small lamp in the team colour, so both sides can tell whose it is
	var tc: Color = combat.game.team_color(team) if team >= 0 else Color("cdc6b6")
	if team >= 0: tc = Fx.FLAVOUR[flavour].col
	_glow = MeshInstance3D.new(); _glow.mesh = Fx.MeshB.new().blob(Vector3.ZERO, Vector3.ONE * 0.05, Color(tc, 1.0), 6, 4).build()
	_glow.material_override = Fx.solid_material(); _glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glow.position = {"turret": Vector3(0, 0.62, 0.24), "mine": Vector3(0, 0.2, 0), "medkit": Vector3(0, 0.68, 0), "ammo_crate": Vector3(0, 0.68, 0), "shield_wall": Vector3(0, 2.02, 0.12)}[look]
	_visual.add_child(_glow)

func _mesh_node(m: Mesh, parent: Node3D) -> void:
	var mi := MeshInstance3D.new(); mi.mesh = m; mi.material_override = Fx.solid_material(); parent.add_child(mi)

# ---------------------------------------------------------------- behaviour

func _physics_process(delta: float) -> void:
	var t: float = combat.now(); var guest := _guest()      # a guest is told what happens to it
	if not alive:
		if kind == "emplacement" and t >= _rebuild_at and not guest: _rebuild()
		return
	var life: float = SPEC[kind].life
	if not guest and life > 0.0 and t - _born > life: _expire(); return
	if owner_unit != null and not is_instance_valid(owner_unit): owner_unit = null
	match kind:
		"turret", "emplacement": _sentry(delta, t)
		"mine":
			if t >= _next:
				_next = t + 0.1
				_glow.visible = t - _born < MINE_ARM or fmod(t, 1.2) < 0.15
				if not guest and t - _born > MINE_ARM and not combat.targets_near(global_position + Vector3.UP * 0.4, 1.3, team, false).is_empty(): _detonate()
		"medkit", "ammo_crate":
			if t >= _next and not guest: _next = t + 0.5; _aid(t)

func _guest() -> bool: return combat.game != null and combat.game.get("guest") == true
func _say(how: String) -> void:
	if combat.game != null and combat.game.get("net") != null: combat.game.net.deploy_off(self, how)

## Turn a sentry's head toward a shot the host says it fired.
func face(dir: Vector3) -> void:
	if _head == null: return
	var l := global_basis.inverse() * dir; _yaw = atan2(-l.x, -l.z); _pitch = asin(clampf(l.y, -1.0, 1.0)); _head.rotation = Vector3(_pitch, _yaw, 0)

func _aid(t: float) -> void:
	for u in combat.game.units:
		if not is_instance_valid(u) or not u.alive or u.team != team or u.vehicle != null: continue
		if u.global_position.distance_squared_to(global_position) > AID_RADIUS * AID_RADIUS: continue
		if kind == "medkit":
			if u.hp < u.max_hp:
				u.heal(14.0, owner_unit); uses -= 1
		else:
			if u.hp < u.max_hp: u.heal(SEALANT, owner_unit)     # the crate also carries suit patches
			var id: int = u.get_instance_id()
			if t < _given.get(id, 0.0): continue
			if u.add_ammo():
				_given[id] = t + 4.0; uses -= 1
				for i in 5: combat.fx.bit("stud", global_position + Vector3.UP * 0.6, (u.global_position - global_position) * 1.3 + Vector3(randf_range(-0.6, 0.6), 3.2, randf_range(-0.6, 0.6)), Fx.FLAVOUR[flavour].hot, 0.7, 0.05, 0.6, 9.0, 0.6)
		if uses <= 0: _expire(); return

func _sentry(delta: float, t: float) -> void:
	if t >= _next:
		_next = t + 0.3
		if kind == "emplacement": _claim()
		else: _mend_hulls()
		_acquire()
	if _target != null and (not is_instance_valid(_target) or not _target.alive): _target = null
	var idle_yaw := sin(t * 0.6 + _born) * 0.9
	var want_y := idle_yaw; var want_p := 0.0; var aimed := false
	var from := _head.global_position
	if _target != null:
		var c: Vector3 = combat.center_of(_target)
		var vel = _target.get("velocity")
		if vel is Vector3: c += vel * from.distance_to(c) / 130.0
		var l := (global_basis.inverse() * (c - from))
		want_y = atan2(-l.x, -l.z); want_p = atan2(l.y, Vector2(l.x, l.z).length())
	_yaw = rotate_toward(_yaw, want_y, delta * 4.2); _pitch = move_toward(_pitch, clampf(want_p, -0.7, 1.0), delta * 3.0)
	_head.rotation = Vector3(_pitch, _yaw, 0)
	if flavour == "crystal": _head.position.y = 1.08 + sin(t * 2.2) * 0.05
	aimed = _target != null and absf(angle_difference(_yaw, want_y)) < 0.07 and absf(_pitch - want_p) < 0.1
	if aimed and t >= _next_shot and not _guest():
		_burst += 1
		_next_shot = t + 0.2 + (0.55 if _burst % 6 == 0 else 0.0)
		var dir := -_head.global_basis.z.normalized()
		combat.fire(self, "turret_gun", from + dir * 0.75 * scale_mul, dir, team, {"attacker": owner_unit, "spread_mult": SENTRY_SPREAD * (1.0 + 3.0 * _slack(_target))})

## Sentries go easier on a person, by the same rule as the bots; 0 against bots and on the hardest setting.
func _slack(e) -> float:
	var ai = combat.game.get("ai")
	return ai.human_delay(e) if ai != null and is_instance_valid(ai) and ai.has_method("human_delay") and ai.is_human(e) else 0.0

func _acquire() -> void:
	var from := _head.global_position
	if _target != null and is_instance_valid(_target) and _target.alive and not _target.get("cloaked") and _target.get("vehicle") == null \
		and from.distance_to(_target.global_position) < SIGHT and combat.line_of_sight(from, combat.center_of(_target)): return
	_target = null
	if team < 0: return
	var seen: Array = combat.targets_near(global_position, SIGHT, team, false)
	seen.sort_custom(func(a, b): return a.global_position.distance_squared_to(from) < b.global_position.distance_squared_to(from))
	for i in mini(seen.size(), 4):
		if seen[i].get("cloaked"): continue
		var seats = seen[i].get("seats")
		if seats is Array and seats.count(null) == seats.size(): continue
		if combat.line_of_sight(from, combat.center_of(seen[i])): _target = seen[i]; _next_shot = maxf(_next_shot, combat.now() + SENTRY_WAKE + 2.0 * _slack(_target)); return

## Engineers' sentries also patch nearby hulls.
func _mend_hulls() -> void:
	for v in combat.game.vehicles:
		if is_instance_valid(v) and v.alive and v.team == team and v.hp < v.max_hp and combat.gap_to(v, global_position + Vector3.UP * 0.8) < 7.0:
			if not _guest(): v.repair(6.0)
			var f: Dictionary = Fx.FLAVOUR[flavour]
			combat.fx.beam(global_position + Vector3.UP * 0.6, combat.center_of(v), f.col, 0.05, 0.32, Fx.Beam.WAVE if flavour == "crystal" else Fx.Beam.THREAD, 1.6)
			return

## Map turrets belong to whoever holds the nearest post, unless the map fixed their side.
func _claim() -> void:
	if _fixed_team >= 0 or combat.game.get("posts") == null: return
	var best := INF; var holder := -1
	for p in combat.game.posts:
		if not is_instance_valid(p): continue
		var d: float = p.global_position.distance_squared_to(global_position)
		if d < best: best = d; holder = p.team
	if holder == team: return
	team = holder; faction = ""; _target = null
	if _visual: _dress()

func _detonate() -> void:
	if not alive: return
	alive = false; _say("blow")
	combat.fx.ctx_flavour = flavour
	combat.explode(global_position + Vector3.UP * 0.25, 4.8, 150.0, owner_unit, team, "mine", 3.2)
	queue_free()

func take_damage(amount: float, attacker, _weapon_id: String, _hit_pos := Vector3.ZERO, _headshot := false) -> void:
	if not alive or amount <= 0.0: return
	if attacker != null and is_instance_valid(attacker) and attacker.get("team") == team and attacker != owner_unit: return
	if _guest(): combat.game.net.report_hit(self, amount, attacker, _weapon_id, _hit_pos, false); return
	hp -= amount
	if hp > 0.0: return
	hp = 0.0
	if kind == "mine": _detonate.call_deferred(); return
	_down()

## Broken by enemies.
func _down(quiet := false) -> void:
	alive = false; hp = 0.0; _say("down")
	var p := global_position + Vector3.UP * half_height; var f: Dictionary = Fx.FLAVOUR[flavour]
	combat.fx.flash(p, f.hot, 1.4, 0.15, 2.0)
	for i in 12: combat.fx.bit("gem" if flavour == "crystal" else "lump", p, combat.fx._hemi(Vector3.UP, 1.0) * randf_range(2, 6), f.bit if i % 2 else f.bit2, 1.8, randf_range(0.08, 0.18), half_height)
	for i in 6: combat.fx.smoke(p, combat.fx._rv(1.5) + Vector3.UP, f.smoke, 1.2, 0.3, 1.2, 0.8, 0.7, f.col)
	if kind == "emplacement":
		_rebuild_at = combat.now() + REBUILD_TIME; _visual.visible = false; _shape.disabled = true; _target = null
		if not quiet: combat.fx.smoke_column(global_position + Vector3.UP * 0.3, 6.0, flavour)
	else: queue_free()

func repair(amount: float) -> void:
	if alive and not _guest(): hp = minf(max_hp, hp + amount)

func _rebuild() -> void:
	alive = true; hp = max_hp; _visual.visible = true; _shape.disabled = false; _born = combat.now(); _say("up")

func _expire() -> void:
	if not alive: return
	alive = false; collision_layer = 0; _say("expire")
	for i in 5: combat.fx.smoke(global_position + Vector3.UP * half_height, combat.fx._rv(1.0) + Vector3.UP * 0.5, Fx.FLAVOUR[flavour].smoke, 0.8, 0.2, 0.8, 0.0, 0.4)
	var tw := create_tween(); tw.tween_property(_visual, "scale", Vector3.ONE * 0.05, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(queue_free)

# ---------------------------------------------------------------- looks

static func _meshes(k: String, fl: String) -> Array:
	var key := k + fl
	if _cache.has(key): return _cache[key]
	var out := []
	match k:
		"turret": out = [_turret_base(fl).build(), _turret_head(fl).build()]
		"mine": out = [_mine(fl).build()]
		"medkit": out = [_medkit(fl).build()]
		"ammo_crate": out = [_crate(fl).build()]
		"shield_wall": out = [_wall(fl).build()]
	_cache[key] = out
	return out

static func _c(hex: String, glow := 0.0) -> Color:
	return Color(Color(hex), glow)

static func _turret_base(fl: String) -> Fx.MeshB:
	var m := Fx.MeshB.new()
	match fl:
		"amber": # charred splint tripod with an iron collar
			for i in 3:
				var a := TAU * i / 3.0 + 0.5; var d := Vector3(cos(a), 0, sin(a))
				m.rod(Vector3.UP * 0.72, d * 0.5 + Vector3.UP * 0.02, 0.055, 0.04, _c("45474d"), 4); m.box(d * 0.27 + Vector3.UP * 0.36, Vector3(0.09, 0.26, 0.05), _c("5f636a"), Vector3(-0.6, PI / 2 - a, 0)); m.rod(d * 0.5 + Vector3.UP * 0.05, d * 0.53 + Vector3.DOWN * 0.08, 0.05, 0.01, _c("2b2d32"), 5)
			m.rod(Vector3.UP * 0.62, Vector3.UP * 0.8, 0.13, 0.13, _c("2f3237"), 8); m.rod(Vector3.UP * 0.8, Vector3.UP * 0.96, 0.06, 0.06, _c("4a4d53"), 7)
		"crystal": # broken ring of slabs, nothing touches the head
			for i in 6:
				var a := TAU * i / 6.0; var d := Vector3(cos(a), 0, sin(a)); m.gem(d * 0.42 + Vector3.DOWN * 0.1, d * 0.3 + Vector3.UP * (0.45 + 0.12 * (i % 3)), 0.1, _c("3c3854", 0.12), 4, 0.4)
			m.gem(Vector3.UP * 0.05, Vector3.UP * 0.72, 0.09, _c("9a7cf0", 0.8), 5, 0.3)
		"brine": # three anchor legs and a pressure drum
			for i in 3:
				var a := TAU * i / 3.0; var d := Vector3(cos(a), 0, sin(a))
				m.rod(Vector3.UP * 0.5, d * 0.45 + Vector3.UP * 0.04, 0.045, 0.045, _c("3c4a47"), 6); m.box(d * 0.47 + Vector3.UP * 0.05, Vector3(0.18, 0.08, 0.18), _c("23292a"), Vector3(0, -a, 0))
			m.rod(Vector3.UP * 0.36, Vector3.UP * 0.86, 0.17, 0.17, _c("55706a"), 9); m.rod(Vector3.UP * 0.58, Vector3.UP * 0.64, 0.19, 0.19, _c("5cc0b8", 0.7), 9); m.rod(Vector3.UP * 0.86, Vector3.UP * 0.96, 0.1, 0.1, _c("2a302f"), 8)
		_: # riveted tripod with ballast box
			for i in 3:
				var a := TAU * i / 3.0 + 0.5; var d := Vector3(cos(a), 0, sin(a))
				m.rod(Vector3.UP * 0.66, d * 0.46, 0.05, 0.04, _c("44454e"), 4); m.rod(d * 0.46 + Vector3.UP * 0.05, d * 0.46 + Vector3.DOWN * 0.04, 0.1, 0.12, _c("2e2f38"), 6)
			m.box(Vector3(0, 0.62, 0), Vector3(0.36, 0.26, 0.36), _c("5c5d66"), Vector3.ZERO, 0.85); m.box(Vector3(0, 0.62, 0), Vector3(0.38, 0.07, 0.38), _c("8a4226"))
			m.rod(Vector3.UP * 0.74, Vector3.UP * 0.96, 0.08, 0.08, _c("3a3b44"), 6)
	return m

static func _turret_head(fl: String) -> Fx.MeshB:
	var m := Fx.MeshB.new()
	match fl:
		"amber": # laminated housing, one long barrel, drum below, narrow lit slot
			m.box(Vector3(0, 0.07, 0.06), Vector3(0.27, 0.24, 0.46), _c("4b4e54"), Vector3.ZERO, 0.82); m.box(Vector3(0, 0.21, 0.04), Vector3(0.24, 0.05, 0.5), _c("666b72"), Vector3(0.06, 0, 0))
			for x: float in [-0.145, 0.145]: m.box(Vector3(x, 0.07, 0.02), Vector3(0.035, 0.2, 0.34), _c("5d6168"), Vector3(0, 0, -x * 0.6))
			m.rod(Vector3(0, 0.07, -0.16), Vector3(0, 0.07, -0.72), 0.04, 0.034, _c("2f3237"), 8); m.rod(Vector3(0, 0.07, -0.68), Vector3(0, 0.07, -0.78), 0.052, 0.052, _c("26282c"), 8); m.rod(Vector3(0, 0.07, -0.18), Vector3(0, 0.07, -0.3), 0.075, 0.06, _c("3a3d42"), 8)
			m.rod(Vector3(-0.1, -0.11, 0.02), Vector3(0.1, -0.11, 0.02), 0.12, 0.12, _c("33363b"), 10); m.box(Vector3(0, 0.12, -0.175), Vector3(0.13, 0.025, 0.02), _c("ffb45a", 0.9))
		"crystal":
			m.gem(Vector3(0, 0.06, 0.34), Vector3(0, 0.06, -0.7), 0.15, _c("4a4468", 0.1), 5, 0.4)
			for i in 3:
				var d := Vector3(cos(TAU * i / 3.0 + 0.5), sin(TAU * i / 3.0 + 0.5), 0) * 0.27; m.gem(d + Vector3(0, 0.06, 0.24), d * 0.8 + Vector3(0, 0.06, -0.34), 0.06, _c("9a7cf0", 0.5), 4, 0.5)
		"brine": # one great lens and a harpoon tube
			m.blob(Vector3(0, 0.06, 0), Vector3(0.25, 0.25, 0.25), _c("55706a"), 10, 7); m.rod(Vector3(-0.0, 0.1, -0.2), Vector3(0, 0.1, -0.29), 0.14, 0.12, _c("2a302f"), 10); m.rod(Vector3(0, 0.1, -0.28), Vector3(0, 0.1, -0.3), 0.1, 0.09, _c("9fdcd8", 0.9), 10)
			m.rod(Vector3(0, -0.13, 0.1), Vector3(0, -0.13, -0.6), 0.06, 0.06, _c("3c4a47"), 7); m.gem(Vector3(0, -0.13, -0.56), Vector3(0, -0.13, -0.76), 0.05, _c("a8b4b4", 0.1), 4, 0.3)
			for x: float in [-0.25, 0.25]: m.rod(Vector3(x, 0.06, 0), Vector3(x * 1.25, 0.06, 0), 0.09, 0.07, _c("23292a"), 7)
			m.rod(Vector3(0.08, 0.25, 0.1), Vector3(0.14, 0.42, 0.14), 0.035, 0.05, _c("7a4a3a"), 5)
		_: # rivet hopper over two stubby barrels
			m.box(Vector3(0, 0.0, 0.04), Vector3(0.38, 0.24, 0.42), _c("55565f")); m.box(Vector3(0, 0.25, 0.1), Vector3(0.42, 0.26, 0.3), _c("5a6068"), Vector3(PI, 0, 0), 0.6); m.box(Vector3(0, 0.36, 0.1), Vector3(0.36, 0.05, 0.24), _c("8a4226"))
			for x: float in [-0.1, 0.1]:
				m.rod(Vector3(x, 0, -0.14), Vector3(x, 0, -0.6), 0.055, 0.055, _c("34353e"), 7); m.rod(Vector3(x, 0, -0.52), Vector3(x, 0, -0.64), 0.075, 0.07, _c("6a6b74"), 7); m.rod(Vector3(x, 0, -0.635), Vector3(x, 0, -0.65), 0.04, 0.04, _c("ff7a22", 0.8), 6)
			for x: float in [-0.2, 0.2]:
				for z: float in [-0.08, 0.16]: m.rod(Vector3(x, 0, z), Vector3(x * 1.12, 0, z), 0.035, 0.03, _c("a8a8b0"), 5)
	return m

static func _mine(fl: String) -> Fx.MeshB:
	var m := Fx.MeshB.new()
	match fl:
		"amber":
			m.blob(Vector3(0, 0.05, 0), Vector3(0.22, 0.13, 0.22), _c("303338"), 8, 5)
			for i in 9: m.rod(Vector3(0, 0.05, 0), Vector3(cos(i * 0.7) * 0.32, 0.12 + 0.09 * (i % 2), sin(i * 0.7) * 0.32), 0.05, 0.0, _c("5b5f66"), 4)
		"crystal":
			for i in 5: m.gem(Vector3.ZERO, Vector3(cos(i * 1.26) * 0.26, 0.1 + 0.05 * (i % 2), sin(i * 1.26) * 0.26), 0.07, _c("4a4468", 0.1), 4, 0.6)
		"brine":
			m.blob(Vector3(0, 0.03, 0), Vector3(0.24, 0.17, 0.24), _c("4c635e"), 9, 6); m.rod(Vector3(0, 0.02, 0), Vector3(0, 0.05, 0), 0.26, 0.26, _c("23292a"), 9)
			for i in 5: m.rod(Vector3(cos(i * 1.26) * 0.16, 0.12, sin(i * 1.26) * 0.16), Vector3(cos(i * 1.26) * 0.25, 0.21, sin(i * 1.26) * 0.25), 0.03, 0.022, _c("7a4a3a"), 5)
		_:
			m.rod(Vector3(0, -0.03, 0), Vector3(0, 0.08, 0), 0.29, 0.26, _c("44454e"), 8); m.rod(Vector3(0, 0.08, 0), Vector3(0, 0.12, 0), 0.17, 0.14, _c("8a4226", 0.25), 8)
			for i in 8: m.box(Vector3(cos(i * PI / 4) * 0.22, 0.09, sin(i * PI / 4) * 0.22), Vector3(0.05, 0.05, 0.05), _c("9a9aa2"))
	return m

static func _medkit(fl: String) -> Fx.MeshB:
	var m := Fx.MeshB.new()
	match fl:
		"amber": # splint-sided field chest with a blanket roll and a small lamp
			m.box(Vector3(0, 0.2, 0), Vector3(0.56, 0.36, 0.36), _c("4b4e54"))
			for x: float in [-0.2, 0.0, 0.2]: m.box(Vector3(x, 0.2, 0), Vector3(0.05, 0.38, 0.38), _c("2f3237"))
			m.rod(Vector3(-0.27, 0.44, 0.02), Vector3(0.27, 0.44, 0.02), 0.085, 0.085, _c("7b8082"), 9); m.box(Vector3(0, 0.25, -0.19), Vector3(0.16, 0.16, 0.02), _c("c9cdc8", 0.15)); m.box(Vector3(0, 0.275, -0.203), Vector3(0.11, 0.028, 0.01), _c("b8552b", 0.3)); m.box(Vector3(0, 0.225, -0.203), Vector3(0.11, 0.028, 0.01), _c("b8552b", 0.3))
			m.box(Vector3(0.34, 0.12, 0.0), Vector3(0.07, 0.04, 0.07), _c("2b2d32")); m.rod(Vector3(0.34, 0.14, 0), Vector3(0.34, 0.24, 0), 0.028, 0.028, _c("ffb45a", 0.9), 7); m.box(Vector3(0.34, 0.26, 0.0), Vector3(0.07, 0.03, 0.07), _c("2b2d32"))
		"brine": # diver's flask with a sponge collar
			m.rod(Vector3(0, 0, 0), Vector3(0, 0.44, 0), 0.22, 0.2, _c("55706a"), 9); m.rod(Vector3(0, 0.16, 0), Vector3(0, 0.3, 0), 0.225, 0.22, _c("8fd4ce", 0.7), 9); m.rod(Vector3(0, 0.44, 0), Vector3(0, 0.56, 0), 0.12, 0.08, _c("2a302f"), 7)
			for i in 7: m.blob(Vector3(cos(i * 0.9) * 0.2, 0.44, sin(i * 0.9) * 0.2), Vector3.ONE * 0.08, _c("7a4a3a"), 6, 4)
		"crystal":
			for i in 5: m.gem(Vector3(cos(i * 1.26) * 0.14, 0, sin(i * 1.26) * 0.14), Vector3(cos(i * 1.26) * 0.2, 0.34 + 0.1 * (i % 2), sin(i * 1.26) * 0.2), 0.1, _c("8a78c8", 0.5), 5, 0.4)
		_:
			m.box(Vector3(0, 0.24, 0), Vector3(0.5, 0.44, 0.36), _c("7c8288")); m.box(Vector3(0, 0.24, 0), Vector3(0.52, 0.1, 0.38), _c("bfe0ea", 0.6)); m.rod(Vector3(-0.12, 0.52, 0), Vector3(0.12, 0.52, 0), 0.03, 0.03, _c("3a3b44"), 5)
	return m

static func _crate(fl: String) -> Fx.MeshB:
	var m := Fx.MeshB.new(); var f: Dictionary = Fx.FLAVOUR[fl]
	var wall := _c("55565f") if fl == "slag" else Color((f.bit2 as Color).darkened(0.45 if fl == "crystal" else 0.2), 0.0)
	m.box(Vector3(0, 0.24, 0), Vector3(0.8, 0.44, 0.52), wall, Vector3.ZERO, 0.94)
	for x: float in [-0.3, 0.3]: m.box(Vector3(x, 0.24, 0), Vector3(0.07, 0.48, 0.56), _c("8a4226") if fl == "slag" else Color((f.bit as Color).lightened(0.1), 0.0))
	m.box(Vector3(0, 0.45, 0), Vector3(0.44, 0.06, 0.4), _c("2a2a30"))
	for i in 6: # rows of rounds in the open top
		for z: float in [-0.1, 0.08]: m.rod(Vector3(-0.17 + i * 0.068, 0.42, z), Vector3(-0.17 + i * 0.068, 0.58, z), 0.026, 0.016, Color(f.hot, 0.45), 5)
	m.box(Vector3(0, 0.52, 0.32), Vector3(0.72, 0.04, 0.4), wall.lightened(0.1), Vector3(-1.1, 0, 0))
	for x: float in [-0.36, 0.36]:
		for y: float in [0.1, 0.38]: m.rod(Vector3(x, y, 0.26), Vector3(x, y, 0.29), 0.03, 0.022, _c("a8a8b0"), 5)
	return m

static func _wall(fl: String) -> Fx.MeshB:
	var m := Fx.MeshB.new()
	for i in 3:
		var x := (i - 1) * 1.32; var yaw := -(i - 1) * 0.16; var z := absf(i - 1) * 0.1; var c := Vector3(x, 0.8, z); var r := Vector3(0, yaw, 0); var b := Basis.from_euler(r)
		match fl:
			"amber":
				m.box(c, Vector3(1.32, 2.3, 0.2), _c("3f4247"), r, 0.93)
				for k in 4: m.rod(c + b * Vector3(-0.5 + k * 0.33, -1.1, -0.12), c + b * Vector3(-0.42 + k * 0.29, 1.2, -0.12), 0.09, 0.05, _c("565a61"), 5)
				m.box(c + Vector3.UP * 0.45, Vector3(0.5, 0.07, 0.24), _c("ffb45a", 0.6), r)
			"crystal":
				for k in 4: m.gem(c + b * Vector3(-0.48 + k * 0.32, -1.15, 0), c + b * Vector3(-0.44 + k * 0.3, 1.0 + 0.3 * (k % 2), 0), 0.24, _c("46405f", 0.25), 5, 0.4)
			"brine":
				m.box(c, Vector3(1.3, 2.2, 0.16), _c("4c635e"), r)
				m.rod(c + b * Vector3(0, 0.35, -0.13), c + b * Vector3(0, 0.35, 0.13), 0.34, 0.34, _c("2a302f"), 12); m.rod(c + b * Vector3(0, 0.35, -0.15), c + b * Vector3(0, 0.35, 0.15), 0.25, 0.25, _c("8fd4ce", 0.55), 12)
			_: # folding steel bulkhead: ribbed plate, orange hazard slats, rivets, back struts
				m.box(c, Vector3(1.3, 2.3, 0.14), _c("5c5d66"), r); m.box(c + b * Vector3(0, 1.1, 0), Vector3(1.34, 0.14, 0.24), _c("34353e"), r); m.box(c + b * Vector3(0, -0.5, -0.02), Vector3(1.34, 0.12, 0.2), _c("34353e"), r)
				for k in 5: m.box(c + b * Vector3(-0.5 + k * 0.25, 0.86, -0.09), Vector3(0.12, 0.3, 0.05), _c("9a4a28") if k % 2 == 0 else _c("26262c"), r + Vector3(0, 0, -0.4))
				m.box(c + b * Vector3(0, 0.2, -0.08), Vector3(0.9, 0.7, 0.08), _c("6e6f78"), r, 0.9)
				for k in 8: m.rod(c + b * Vector3(-0.54 + (k % 4) * 0.36, 0.62 if k < 4 else -0.32, -0.07), c + b * Vector3(-0.54 + (k % 4) * 0.36, 0.62 if k < 4 else -0.32, -0.13), 0.045, 0.03, _c("a8a8b0"), 6)
				m.rod(c + b * Vector3(0, 0.7, 0.06), c + b * Vector3(0, -0.85, 0.75), 0.05, 0.05, _c("44454e"), 5)
	return m
