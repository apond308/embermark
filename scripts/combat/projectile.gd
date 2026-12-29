extends Node3D
## All projectiles in flight. One node simulates every shot with swept raycasts (no physics bodies) and draws them with one
## MultiMesh per shape plus one for trails. Shot records are pooled and reused.
const Fx := preload("res://scripts/combat/fx.gd")
const MAX_SHOTS := 420
const MAX_STEP_BOUNCES := 3

class Shot:
	var pos := Vector3.ZERO
	var prev := Vector3.ZERO
	var born := Vector3.ZERO
	var vel := Vector3.ZERO
	var grav := 0.0
	var left := 0.0          # metres of range left
	var fuse := -1.0         # seconds, -1 = explode on contact
	var age := 0.0
	var team := 0
	var weapon := ""
	var def := {}
	var attacker = null
	var exclude: Array[RID] = []
	var flavour := "neutral"
	var color := Color.WHITE
	var look := 0
	var size := 1.0
	var spin := Vector3.ZERO
	var angle := 0.0
	var puff_at := 0.0
	var resting := false
	var mode := 0            # see combat.mode

enum Look { BEAD, RIVET, SHARD, HARPOON, POD, INGOT, BELL, CHARGE, LANTERN, SEEDCASE, CANISTER, PRISM, FLOAT }

var combat: Node
var fx: Node
var shots: Array[Shot] = []
var _free: Array[Shot] = []
var _mms: Array[MultiMesh] = []
var _nodes: Array[MultiMeshInstance3D] = []
var _counts := PackedInt32Array()
var _trail: MultiMesh
var _trail_node: MultiMeshInstance3D

func setup(combat_node: Node, fx_node: Node) -> void:
	combat = combat_node; fx = fx_node

func _ready() -> void:
	for l in Look.size():
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true
		mm.mesh = _mesh(l); mm.instance_count = 256 if l <= Look.HARPOON else 48; mm.visible_instance_count = 0
		_mms.append(mm); _nodes.append(_holder(mm, Fx.solid_material())); _counts.append(0)
	_trail = MultiMesh.new(); _trail.transform_format = MultiMesh.TRANSFORM_3D; _trail.use_colors = true; _trail.use_custom_data = true
	var q := QuadMesh.new(); q.size = Vector2(1, 1); _trail.mesh = q; _trail.instance_count = MAX_SHOTS; _trail.visible_instance_count = 0
	var sh := Shader.new(); sh.code = TRAIL; var m := ShaderMaterial.new(); m.shader = sh; m.render_priority = 2
	_trail_node = _holder(_trail, m)

func _holder(mm: MultiMesh, mat: Material) -> MultiMeshInstance3D:
	mm.custom_aabb = AABB(Vector3.ONE * -1500.0, Vector3.ONE * 3000.0)
	var n := MultiMeshInstance3D.new(); n.multimesh = mm; n.material_override = mat; n.top_level = true
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(n)
	return n

func launch(weapon_id: String, def: Dictionary, pos: Vector3, vel: Vector3, team: int, attacker, exclude: Array[RID], flavour: String, color: Color) -> Shot:
	if shots.size() >= MAX_SHOTS: _retire(0)
	var s: Shot = _free.pop_back() if not _free.is_empty() else Shot.new()
	s.pos = pos; s.prev = pos; s.born = pos; s.vel = vel; s.grav = def.gravity; s.age = 0.0; s.resting = false
	s.left = 900.0 if def.gravity > 0.0 else float(def.range)
	s.fuse = def.fuse if def.fuse > 0.0 else -1.0
	s.team = team; s.weapon = weapon_id; s.def = def; s.attacker = attacker; s.exclude = exclude.duplicate()
	s.flavour = flavour; s.color = color; s.angle = randf() * TAU; s.puff_at = 0.03
	s.spin = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized() * randf_range(5, 11)
	_choose_look(s)
	s.mode = combat.mode if "mode" in combat else 0
	shots.append(s)
	return s

func _choose_look(s: Shot) -> void:
	s.size = 1.0
	if s.def.kind == "thrown":
		s.look = {"amber": Look.SEEDCASE, "slag": Look.CANISTER, "crystal": Look.PRISM, "brine": Look.FLOAT}.get(s.flavour, Look.CANISTER); return
	match Data.base_id(s.weapon):
		"thorn_mortar": s.look = Look.POD; return
		"slag_thrower": s.look = Look.INGOT; return
		"shatter_bell": s.look = Look.BELL; return
		"depth_launcher": s.look = Look.CHARGE; return
		"lamp_cannon": s.look = Look.LANTERN; return
		"seedstorm": s.look = Look.HARPOON; return
		"v_cannon", "v_bomb":
			s.look = {"amber": Look.POD, "slag": Look.INGOT, "crystal": Look.BELL, "brine": Look.CHARGE}.get(s.flavour, Look.INGOT); s.size = 1.7; return
	s.look = {"amber": Look.BEAD, "slag": Look.RIVET, "crystal": Look.SHARD, "brine": Look.BEAD}.get(s.flavour, Look.RIVET)
	if s.weapon == "sidearm" or s.weapon == "turret_gun": s.size = 0.8
	elif s.weapon.begins_with("v_"): s.size = 1.6

func _retire(i: int) -> void:
	var s := shots[i]
	shots[i] = shots[-1]; shots.pop_back()
	s.attacker = null
	_free.append(s)

func clear() -> void:
	while not shots.is_empty(): _retire(shots.size() - 1)

func _physics_process(delta: float) -> void:
	var i := shots.size() - 1
	while i >= 0:
		if i < shots.size() and _step(shots[i], delta): _retire(i)
		i -= 1

## Advance one shot; true when it is finished.
func _step(s: Shot, dt: float) -> bool:
	s.age += dt; s.prev = s.pos
	if s.fuse > 0.0 and s.age >= s.fuse:
		_land(s, {}); return true
	if s.resting: return false
	if s.attacker != null and not is_instance_valid(s.attacker): s.attacker = null
	s.vel.y -= s.grav * dt
	var move := s.vel * dt
	var budget := move.length()
	if s.left < budget: move *= s.left / budget; budget = s.left
	for b in MAX_STEP_BOUNCES:
		var hit: Dictionary = combat.cast(s.pos, s.pos + move, s.team, s.exclude)
		if hit.is_empty():
			s.pos += move; break
		if s.fuse < 0.0:
			s.pos = hit.position
			_land(s, hit); return true
		# grenades bounce until the fuse runs out
		var n: Vector3 = hit.normal
		s.pos = hit.position + n * 0.06
		var into := s.vel.dot(n)
		if absf(into) > 3.0: Bus.impact.emit(s.pos, n, s.weapon, null)
		s.vel = (s.vel - n * into) * 0.72 - n * into * 0.36
		if n.y > 0.6 and s.vel.length() < 1.4: s.resting = true; break
		move = s.vel * dt * 0.4
	s.left -= budget
	if s.left <= 0.0 or s.age > 12.0 or s.pos.y < -200.0:
		if s.def.splash > 0.0 and s.age <= 12.0 and s.pos.y >= -200.0: _land(s, {})
		return true
	if s.look >= Look.POD and s.age > s.puff_at and fx: _trail_puff(s)
	return false

func _land(s: Shot, hit: Dictionary) -> void:
	var was: int = combat.mode; combat.mode = s.mode
	if hit.is_empty(): combat.shot_fused(s)
	else: combat.shot_hit(s, hit)
	combat.mode = was

func _trail_puff(s: Shot) -> void:
	s.puff_at = s.age + 0.035
	if not fx.near(s.pos, 120.0): return
	var f: Dictionary = Fx.FLAVOUR[s.flavour]
	if s.def.kind == "thrown":
		if fmod(s.age, 0.14) < 0.04: fx.spark(s.pos, Vector3.UP * 0.4, f.col, 0.35, 0.05, 0.0, 0.0, 1.6)
		return
	match s.flavour:
		"amber":
			fx.smoke(s.pos, fx._rv(0.3), Color("8a8884"), 0.8, 0.12 * s.size, 0.42 * s.size, 0.0, 0.42)
			if randf() < 0.4: fx.bit("leaf", s.pos, fx._rv(1.2), f.bit, 0.9, 0.06, 3.0, 3.0)
		"slag":
			fx.smoke(s.pos, fx._rv(0.3), f.smoke, 1.0, 0.14 * s.size, 0.55 * s.size, 0.55, 0.55, f.col)
			fx.spark(s.pos, fx._rv(1.4), f.col, 0.5, 0.035, 0.03, 9.0, 3.0)
		"crystal":
			fx.spark(s.pos + fx._rv(0.12), fx._rv(0.4), f.hot, 0.5, 0.13, 0.0, 0.0, 1.4, Fx.Spark.STAR)
			if fmod(s.age, 0.12) < 0.04: fx.ring(s.pos, s.vel.normalized(), f.col, 0.1, 0.55 * s.size, 0.4, 0.22, Fx.Ring.PLAIN, 1.0)
		"brine":
			for k in 2: fx.spark(s.pos + fx._rv(0.12), fx._rv(0.5), f.col, 0.7, randf_range(0.04, 0.1), 0.0, -1.0, 1.2, Fx.Spark.BUBBLE)
			fx.smoke(s.pos, fx._rv(0.3), f.smoke, 0.6, 0.1 * s.size, 0.35 * s.size, 0.0, 0.3)

func _process(_delta: float) -> void:
	var a := Engine.get_physics_interpolation_fraction()
	for l in _counts.size(): _counts[l] = 0
	var tn := 0
	for s in shots:
		var c := _counts[s.look]
		var p := s.prev.lerp(s.pos, a)
		if c < _mms[s.look].instance_count:
			var b: Basis
			if s.look >= Look.POD: b = Basis(s.spin.normalized(), s.angle + (0.0 if s.resting else s.age * s.spin.length()))
			else:
				var d := s.vel.normalized()
				b = Basis.looking_at(d, Vector3.UP if absf(d.y) < 0.98 else Vector3.RIGHT)
			_mms[s.look].set_instance_transform(c, Transform3D(b.scaled_local(Vector3.ONE * s.size), p))
			_mms[s.look].set_instance_color(c, Color(1, 1, 1, 1.0))
			_counts[s.look] = c + 1
		if s.look <= Look.HARPOON or s.look == Look.LANTERN:
			var len_ := minf(s.vel.length() * 0.028, s.born.distance_to(p))
			if len_ > 0.05:
				_trail.set_instance_transform(tn, Transform3D(Basis(-s.vel.normalized() * len_, Vector3(0.045 * s.size * (2.4 if s.look == Look.LANTERN else 1.0), 0, 0), Vector3.ZERO), p))
				_trail.set_instance_color(tn, s.color.srgb_to_linear())
				_trail.set_instance_custom_data(tn, Color({"amber": 0.0, "slag": 1.0, "crystal": 2.0, "brine": 3.0}.get(s.flavour, 1.0), s.age, len_, 0))
				tn += 1
	for l in _counts.size():
		_mms[l].visible_instance_count = _counts[l]; _nodes[l].visible = _counts[l] > 0
	_trail.visible_instance_count = tn; _trail_node.visible = tn > 0

## Shapes point along -Z. Colour alpha = glow.
func _mesh(l: int) -> ArrayMesh:
	var m := Fx.MeshB.new()
	match l:
		Look.BEAD: # drop of hardened amber with a dark pip inside the tail
			m.gem(Vector3(0, 0, 0.26), Vector3(0, 0, -0.16), 0.05, Color(Color("ffae35"), 0.8), 6, 0.68)
		Look.RIVET: # domed head, shank, white-hot tip
			m.rod(Vector3(0, 0, 0.12), Vector3(0, 0, -0.1), 0.026, 0.026, Color(Color("ff8a3a"), 0.9))
			m.rod(Vector3(0, 0, 0.17), Vector3(0, 0, 0.11), 0.03, 0.055, Color(Color("c8481c"), 0.5)); m.rod(Vector3(0, 0, -0.1), Vector3(0, 0, -0.17), 0.026, 0.008, Color(Color("ffe6a8"), 1.0))
		Look.SHARD: # two unequal crystals grown together
			m.gem(Vector3(0, 0, 0.2), Vector3(0, 0, -0.26), 0.05, Color(Color("b48cff"), 0.75), 4, 0.4)
			m.gem(Vector3(0.05, 0.02, 0.2), Vector3(0.02, 0.01, -0.08), 0.028, Color(Color("a88aff"), 0.75), 4, 0.4)
		Look.HARPOON: # long shaft, barbed copper head
			m.rod(Vector3(0, 0, 0.42), Vector3(0, 0, -0.3), 0.014, 0.014, Color(Color("3c4644"), 0.15))
			m.gem(Vector3(0, 0, -0.26), Vector3(0, 0, -0.5), 0.045, Color(Color("6ff5e2"), 0.7), 3, 0.25)
			for i in 3:
				var d := Vector3(cos(TAU * i / 3.0), sin(TAU * i / 3.0), 0); m.rod(Vector3(0, 0, 0.38) + d * 0.012, Vector3(0, 0, 0.5) + d * 0.06, 0.01, 0.002, Color(Color("5f827e"), 0.3), 3)
		Look.POD, Look.SEEDCASE: # thorny seed pod
			var r := 0.15 if l == Look.POD else 0.1
			m.blob(Vector3.ZERO, Vector3(r, r, r * 1.35), Color(Color("2e2a27"), 0.0), 7, 5)
			for i in 11:
				var d := Vector3.UP.rotated(Vector3.RIGHT, i * 1.1 + 0.3).rotated(Vector3.FORWARD, i * 2.4)
				m.rod(d * r * 0.8, d * r * 1.9, r * 0.2, 0.0, Color(Color("ffb13d"), 0.7), 4)
		Look.INGOT: # ragged lump of slag, half crusted
			m.box(Vector3.ZERO, Vector3(0.24, 0.2, 0.28), Color(Color("ff6a22"), 1.0), Vector3(0.3, 0.2, 0.1), 0.7)
			m.box(Vector3(0.05, 0.06, 0.02), Vector3(0.2, 0.14, 0.2), Color(Color("3a2c28"), 0.0), Vector3(0.7, 0.5, 0.2), 0.8); m.box(Vector3(-0.07, -0.06, 0.05), Vector3(0.14, 0.14, 0.16), Color(Color("52382e"), 0.0), Vector3(0.1, 0.9, 0.5), 0.7)
		Look.BELL: # open faceted bell with a bright clapper
			m.rod(Vector3(0, 0.16, 0), Vector3(0, -0.12, 0), 0.05, 0.19, Color(Color("4c4570"), 0.35), 6)
			m.gem(Vector3(0, -0.02, 0), Vector3(0, -0.3, 0), 0.06, Color(Color("d8c0ff"), 1.0), 5)
		Look.CHARGE, Look.FLOAT: # banded copper drum or ball
			if l == Look.CHARGE:
				m.rod(Vector3(0, 0, 0.17), Vector3(0, 0, -0.17), 0.13, 0.13, Color(Color("4e6660"), 0.0), 8)
				for z: float in [-0.12, 0.12]: m.rod(Vector3(0, 0, z - 0.025), Vector3(0, 0, z + 0.025), 0.15, 0.15, Color(Color("2a302f"), 0.0), 8)
				m.rod(Vector3(0, 0, 0.03), Vector3(0, 0, -0.03), 0.14, 0.14, Color(Color("4ff0dc"), 0.9), 8)
			else:
				m.blob(Vector3.ZERO, Vector3.ONE * 0.11, Color(Color("4e6660"), 0.0), 8, 6)
				m.rod(Vector3(0, -0.02, 0), Vector3(0, 0.02, 0), 0.118, 0.118, Color(Color("4ff0dc"), 0.9), 8); m.rod(Vector3(0, 0.1, 0), Vector3(0, 0.16, 0), 0.03, 0.045, Color(Color("2a302f"), 0.0), 6)
		Look.LANTERN: # caged lamp
			m.blob(Vector3.ZERO, Vector3(0.1, 0.13, 0.1), Color(Color("ffe28a"), 1.0), 7, 5)
			for i in 4:
				var d := Vector3(cos(TAU * i / 4.0), 0, sin(TAU * i / 4.0)); m.rod(d * 0.06 + Vector3.DOWN * 0.17, d * 0.14, 0.014, 0.014, Color(Color("3c4644"), 0.0), 4); m.rod(d * 0.14, d * 0.06 + Vector3.UP * 0.17, 0.014, 0.014, Color(Color("3c4644"), 0.0), 4)
		Look.CANISTER: # squat riveted tin with a lit collar
			m.rod(Vector3(0, -0.12, 0), Vector3(0, 0.08, 0), 0.085, 0.085, Color(Color("5a5a62"), 0.0), 8); m.rod(Vector3(0, -0.03, 0), Vector3(0, 0.02, 0), 0.092, 0.092, Color(Color("ff7a22"), 0.8), 8)
			m.box(Vector3(0, 0.12, 0), Vector3(0.06, 0.08, 0.1), Color(Color("8a8c90"), 0.0))
		Look.PRISM: # twinned crystal
			m.gem(Vector3(0, -0.16, 0), Vector3(0, 0.16, 0), 0.09, Color(Color("5a5088"), 0.55), 5, 0.5); m.gem(Vector3(-0.13, 0, 0), Vector3(0.13, 0.02, 0), 0.055, Color(Color("a88aff"), 0.6), 4, 0.5)
	return m.build()

const TRAIL := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled, fog_disabled;
varying vec3 col; varying vec3 prm;
void vertex() {
	vec3 d = MODEL_MATRIX[0].xyz; vec3 c = MODEL_MATRIX[3].xyz + d * UV.x;
	vec3 side = cross(normalize(d), CAMERA_POSITION_WORLD - c); side /= max(length(side), 0.001);
	VERTEX = (VIEW_MATRIX * vec4(c + side * (UV.y - 0.5) * 2.0 * MODEL_MATRIX[1].x, 1.0)).xyz;
	col = COLOR.rgb; prm = INSTANCE_CUSTOM.xyz;
}
void fragment() {
	float y = abs(UV.y - 0.5) * 2.0; float x = UV.x; float fade = (1.0 - x) * (1.0 - x); float a;
	if (prm.x < 0.5) { a = smoothstep(1.0 - x * 0.7, 0.0, y) * fade; }
	else if (prm.x < 1.5) { a = exp(-y * y * 7.0) * fade * (0.8 + 0.2 * sin(x * 40.0 + prm.y * 90.0)); }
	else if (prm.x < 2.5) { float g = abs(y - 0.55 * abs(sin(x * 7.0 + prm.y * 20.0))); a = smoothstep(0.3, 0.0, g) * fade; }
	else { float q = fract(x * prm.z * 2.6 + prm.y * 3.0); a = smoothstep(0.5, 0.2, length(vec2((q - 0.5) * 1.4, y * 0.6))) * fade; }
	ALBEDO = col * 1.8; ALPHA = clamp(a, 0.0, 1.0);
}
"""
