extends Node3D
## Visual effects for combat. Particles are "stateless": each one is a MultiMesh instance written once at birth and
## animated entirely in the vertex shader, so hundreds can be alive with no per-frame script cost. Every layer is a
## fixed-size ring buffer: when it is full the oldest particle is recycled.
## Flavours (one per faction, plus neutral): amber, slag, crystal, brine, neutral.

const FLAVOUR := {
	"amber": {"hot": Color("ffd08a"), "col": Color("f0992e"), "deep": Color("6a4420"), "smoke": Color("7c7a74"), "bit": Color("5a5650"), "bit2": Color("2e2a27")},
	"slag": {"hot": Color("ffd9a0"), "col": Color("ff6424"), "deep": Color("7a240c"), "smoke": Color("4a4a4c"), "bit": Color("565c64"), "bit2": Color("7a3a22")},
	"crystal": {"hot": Color("e6d6ff"), "col": Color("a877ff"), "deep": Color("3a2c66"), "smoke": Color("6e6c80"), "bit": Color("5a5478"), "bit2": Color("8a7ab8")},
	"brine": {"hot": Color("d2f2f0"), "col": Color("5cd0c8"), "deep": Color("1c4a50"), "smoke": Color("a2b0b4"), "bit": Color("5f827e"), "bit2": Color("38423f")},
	"neutral": {"hot": Color("fff0d8"), "col": Color("ffc07a"), "deep": Color("4a4440"), "smoke": Color("808284"), "bit": Color("6c6e72"), "bit2": Color("4a4c50")},
}
const FACTION_FLAVOUR := {"concord": "amber", "syndicate": "slag", "choir": "crystal", "tidebound": "brine",
	"mycel": "amber", "kiln": "slag", "aumer": "amber", "tarrow": "amber", "nhar": "crystal", "curate": "brine", "thulen": "brine", "vask": "slag"}
const WEAPON_FLAVOUR := {
	"amber_repeater": "amber", "thorn_mortar": "amber", "longbough": "amber", "sporecaster": "amber", "hornet_vine": "amber", "root_maul": "amber", "seedstorm": "amber",
	"rivet_gun": "slag", "slag_thrower": "slag", "survey_rifle": "slag", "scrap_blunderbuss": "slag", "rotary_drill": "slag", "arc_welder": "slag", "piledriver": "slag",
	"cantor_lance": "crystal", "shatter_bell": "crystal", "prism_needle": "crystal", "tuning_fork": "crystal", "echo_shards": "crystal", "requiem": "crystal", "facet_slam": "crystal",
	"harpoon_carbine": "brine", "depth_launcher": "brine", "angler_rifle": "brine", "brine_sprayer": "brine", "eel_coil": "brine", "anchor_chain": "brine", "lamp_cannon": "brine"}
enum Beam { STREAK, ARC, WAVE, SPRAY, THREAD, CORD }
enum Ring { PLAIN, CHORD, SWEEP, PETAL, COG }
enum Spark { SOFT, STAR, BUBBLE, DROP }

class Layer:
	var node: MultiMeshInstance3D
	var mm: MultiMesh
	var mat: ShaderMaterial
	var cap := 0
	var cursor := 0
	var expiry := 0.0

## Flat-shaded vertex-coloured mesh builder shared by projectiles and deployables. Colour alpha = self-illumination.
class MeshB:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	func face(p: Array, mid: Vector3, col: Color) -> void:
		var fc := Vector3.ZERO
		for q: Vector3 in p: fc += q
		fc /= p.size()
		for i in range(1, p.size() - 1):
			var a: Vector3 = p[0]; var b: Vector3 = p[i]; var d: Vector3 = p[i + 1]
			var nn := (d - a).cross(b - a)
			if nn.length_squared() < 1e-12: continue
			nn = nn.normalized()
			if nn.dot(fc - mid) < 0.0:
				nn = -nn; var t := b; b = d; d = t
			for q: Vector3 in [a, b, d]:
				v.append(q); n.append(nn); c.append(col)
	func box(center: Vector3, size: Vector3, col: Color, rot := Vector3.ZERO, taper := 1.0) -> MeshB:
		var h := size * 0.5; var xf := Transform3D(Basis.from_euler(rot), center); var p := []
		for s: Vector3 in [Vector3(-1, -1, -1), Vector3(1, -1, -1), Vector3(1, -1, 1), Vector3(-1, -1, 1)]: p.append(xf * (s * h))
		for s: Vector3 in [Vector3(-taper, 1, -taper), Vector3(taper, 1, -taper), Vector3(taper, 1, taper), Vector3(-taper, 1, taper)]: p.append(xf * (s * h))
		for f in [[0, 1, 2, 3], [4, 5, 6, 7], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]]:
			face([p[f[0]], p[f[1]], p[f[2]], p[f[3]]], center, col)
		return self
	func rod(a: Vector3, b: Vector3, r0: float, r1: float, col: Color, sides := 6) -> MeshB:
		var ax := (b - a).normalized()
		var x := ax.cross(Vector3.RIGHT if absf(ax.x) < 0.8 else Vector3.UP).normalized(); var y := ax.cross(x)
		var lo := []; var hi := []; var mid := (a + b) * 0.5
		for i in sides:
			var t := TAU * i / sides; var d := x * cos(t) + y * sin(t)
			lo.append(a + d * r0); hi.append(b + d * r1)
		for i in sides: face([lo[i], lo[(i + 1) % sides], hi[(i + 1) % sides], hi[i]], mid, col)
		if r0 > 0.001: face(lo, mid, col)
		if r1 > 0.001: face(hi, mid, col)
		return self
	func blob(center: Vector3, r: Vector3, col: Color, sides := 8, rings := 5) -> MeshB:
		var rows := []
		for j in rings + 1:
			var row := []; var t := PI * j / rings
			for i in sides:
				var a := TAU * (i + 0.5 * (j % 2)) / sides
				row.append(center + Vector3(sin(t) * cos(a) * r.x, cos(t) * r.y, sin(t) * sin(a) * r.z))
			rows.append(row)
		for j in rings:
			for i in sides:
				var k := (i + 1) % sides
				if j % 2 == 0:
					face([rows[j][i], rows[j][k], rows[j + 1][i]], center, col); face([rows[j][k], rows[j + 1][k], rows[j + 1][i]], center, col)
				else:
					face([rows[j][i], rows[j][k], rows[j + 1][k]], center, col); face([rows[j][i], rows[j + 1][k], rows[j + 1][i]], center, col)
		return self
	func gem(a: Vector3, b: Vector3, r: float, col: Color, sides := 5, belly := 0.35) -> MeshB:
		var m := a.lerp(b, belly)
		rod(a, m, 0.0, r, col, sides); rod(m, b, r, 0.0, col.lightened(0.12), sides)
		return self
	func leaf(a: Vector3, b: Vector3, w: float, up: Vector3, col: Color) -> MeshB:
		var m := a.lerp(b, 0.45) + up * w * 0.5; var s := (b - a).cross(up).normalized() * w
		face([a, m + s, b], m - up, col); face([a, m - s, b], m - up, col.darkened(0.12))
		face([a, m + s, b], m + up * 9.0, col.darkened(0.3)); face([a, m - s, b], m + up * 9.0, col.darkened(0.3))
		return self
	func build(mat: Material = null) -> ArrayMesh:
		var arr := []; arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v; arr[Mesh.ARRAY_NORMAL] = n; arr[Mesh.ARRAY_COLOR] = c
		var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		if mat: m.surface_set_material(0, mat)
		return m

var game: Node
var now := 0.0
## Set by combat.gd just before it emits a signal for a shared weapon, so the look matches the shooter's faction.
var ctx_flavour := ""
var _smoke: Layer
var _spark: Layer
var _beam: Layer
var _cord: Layer
var _ring: Layer
var _shell: Layer
var _mark: Layer
var _bits := {}
var _layers: Array[Layer] = []
var _lights: Array[OmniLight3D] = []
var _light_state: Array[Vector3] = [] # birth, life, energy
var _decals: Array[Decal] = []
var _decal_state: Array[Vector3] = [] # birth, life, heat
var _light_i := 0
var _decal_i := 0
var _columns: Array[Dictionary] = []
var _cam_pos := Vector3.ZERO
var _cam_fwd := Vector3.FORWARD
var _ray := PhysicsRayQueryParameters3D.new()
var _heal_next := {}
var _floor_n := Vector3.UP          # normal found by the last _floor_below()
var _muzzle_light_next := 0.0
static var _solid_mat: ShaderMaterial

func setup(match_node: Node) -> void:
	game = match_node

func _ready() -> void:
	_ray.collision_mask = 1
	var noise := _noise_tex()
	_smoke = _layer("Smoke", _quad(), SMOKE, 900, 0); _smoke.mat.set_shader_parameter("noise", noise)
	_spark = _layer("Spark", _quad(), SPARK, 1300, 3)
	_beam = _layer("Beam", _strip(96), BEAM_HEAD_ADD + BEAM, 170, 2); _beam.mat.set_shader_parameter("noise", noise)
	_cord = _layer("Cord", _strip(24), BEAM_HEAD_MIX + BEAM, 40, 1); _cord.mat.set_shader_parameter("noise", noise)
	_ring = _layer("Ring", _flat(), RING, 90, 1)
	var sm := SphereMesh.new(); sm.radial_segments = 20; sm.rings = 10; sm.radius = 1.0; sm.height = 2.0
	_shell = _layer("Shell", sm, SHELL, 40, 1)
	_mark = _layer("Mark", _flat(), MARK, 260, -1); _mark.mat.set_shader_parameter("noise", noise)
	var gem := MeshB.new().gem(Vector3(0, -1, 0), Vector3(0, 1, 0), 0.34, Color.WHITE, 5)
	var lump := MeshB.new().box(Vector3.ZERO, Vector3(1.3, 0.9, 1.1), Color.WHITE, Vector3(0.2, 0.3, 0.1), 0.62)
	var leaf := MeshB.new().leaf(Vector3(0, 0, -1), Vector3(0, 0, 1), 0.42, Vector3.UP, Color.WHITE)
	var stud := MeshB.new().rod(Vector3(0, -0.8, 0), Vector3(0, 0.5, 0), 0.26, 0.26, Color.WHITE).rod(Vector3(0, 0.5, 0), Vector3(0, 0.85, 0), 0.52, 0.34, Color.WHITE)
	var drop := MeshB.new().blob(Vector3.ZERO, Vector3(0.6, 0.8, 0.6), Color.WHITE, 6, 4)
	for e in [["gem", gem], ["lump", lump], ["leaf", leaf], ["stud", stud], ["drop", drop]]:
		_bits[e[0]] = _layer("Bit_" + e[0], e[1].build(), BIT, 220, 0)
	for i in 10:
		var l := OmniLight3D.new(); l.visible = false; l.shadow_enabled = false; l.omni_attenuation = 1.4; l.light_specular = 0.2
		add_child(l); _lights.append(l); _light_state.append(Vector3.ZERO)
	var splat := _splat_tex(false); var hot := _splat_tex(true)
	for i in 28:
		var d := Decal.new(); d.visible = false; d.texture_albedo = splat; d.texture_emission = hot; d.upper_fade = 0.6; d.lower_fade = 0.6
		d.distance_fade_enabled = true; d.distance_fade_begin = 70.0; d.distance_fade_length = 20.0
		add_child(d); _decals.append(d); _decal_state.append(Vector3.ZERO)
	_read_light()
	Bus.shot_fired.connect(_on_shot); Bus.impact.connect(_on_impact); Bus.explosion.connect(_on_explosion)
	Bus.unit_killed.connect(_on_killed); Bus.unit_healed.connect(_on_healed); Bus.vehicle_destroyed.connect(_on_vehicle_destroyed)
	Bus.landed.connect(_on_landed); Bus.unit_spawned.connect(_on_spawned); Bus.post_captured.connect(_on_captured)

func _read_light() -> void:
	var o := {}
	if game and game.get("kit"): o = game.kit.env_opts
	var amb: Color = o.get("ambient", o.get("sky_horizon", Color("c9d3d0")))
	var sun: Color = o.get("sun_color", Color("fff0d6"))
	var a := amb.srgb_to_linear() * float(o.get("ambient_energy", 0.4)); var s := sun.srgb_to_linear() * float(o.get("sun_energy", 1.1)) * 0.55
	var l := Vector3(a.r + s.r, a.g + s.g, a.b + s.b)
	l = l.clamp(Vector3.ONE * 0.12, Vector3.ONE * 1.1)
	_smoke.mat.set_shader_parameter("light_col", l)

func _process(delta: float) -> void:
	now += delta
	var cam := get_viewport().get_camera_3d()
	if cam: _cam_pos = cam.global_position; _cam_fwd = -cam.global_basis.z
	for l in _layers:
		var on := now < l.expiry
		if l.node.visible != on: l.node.visible = on
		if on: l.mat.set_shader_parameter("now", now)
	for i in _lights.size():
		var s := _light_state[i]
		if s.y <= 0.0: continue
		var k := (now - s.x) / s.y
		if k >= 1.0: _lights[i].visible = false; _light_state[i].y = 0.0
		else: _lights[i].light_energy = s.z * (1.0 - k) * (1.0 - k)
	for i in _decals.size():
		var s := _decal_state[i]
		if s.y <= 0.0: continue
		var age := now - s.x
		if age >= s.y: _decals[i].visible = false; _decal_state[i].y = 0.0; continue
		_decals[i].emission_energy = s.z * maxf(0.0, 1.0 - age / 3.5)
		_decals[i].albedo_mix = clampf((s.y - age) / 4.0, 0.0, 0.9)
	for i in range(_columns.size() - 1, -1, -1):
		var c := _columns[i]
		if now > c.until: _columns.remove_at(i); continue
		if now >= c.next:
			c.next = now + 0.13
			var f: Dictionary = FLAVOUR[c.flavour]
			smoke(c.pos + _rv(0.8), Vector3(randf_range(-0.3, 0.6), randf_range(2.2, 3.4), randf_range(-0.3, 0.3)), (f.smoke as Color).darkened(0.45), randf_range(2.4, 3.6), 0.7, 2.8, 0.35 if randf() < 0.4 else 0.0, 0.55, f.col)
			if randf() < 0.6: spark(c.pos + _rv(0.7), Vector3(randf_range(-1, 1), randf_range(2, 5), randf_range(-1, 1)), f.col, randf_range(0.5, 1.1), 0.05, 0.05, -1.0, 2.0)

# ---------------------------------------------------------------- primitives

func near(pos: Vector3, dist: float) -> bool:
	return pos.distance_squared_to(_cam_pos) < dist * dist

func _put(l: Layer, xf: Transform3D, col: Color, cust: Color) -> void:
	var i := l.cursor
	l.cursor = (i + 1) % l.cap
	l.mm.set_instance_transform(i, xf); l.mm.set_instance_color(i, col); l.mm.set_instance_custom_data(i, cust)
	l.expiry = maxf(l.expiry, cust.r + cust.g)

## Soft billboard puff. heat > 0 starts as fire of colour `fire` and cools to `col`.
func smoke(pos: Vector3, vel: Vector3, col: Color, life: float, s0: float, s1: float, heat := 0.0, alpha := 0.6, fire := Color("ff7a28"), rise := 0.0, drag := 1.6) -> void:
	var packed := float(int(fire.r * 31) * 1024 + int(fire.g * 31) * 32 + int(fire.b * 31))
	var lc := col.srgb_to_linear(); lc.a = alpha
	_put(_smoke, Transform3D(Basis(vel, Vector3(rise, drag, heat), Vector3(s0, s1, packed)), pos), lc, Color(now, life, randf() * TAU, randf_range(-0.8, 0.8)))

## Additive speck; stretch makes it a streak along its velocity. grav in m/s2 (positive falls).
func spark(pos: Vector3, vel: Vector3, col: Color, life: float, size: float, stretch := 0.03, grav := 9.0, power := 2.5, shape := Spark.SOFT, drag := 0.8) -> void:
	_put(_spark, Transform3D(Basis(vel, Vector3(grav, drag, stretch), Vector3(size, power, 0)), pos), col.srgb_to_linear(), Color(now, life, float(shape), randf()))

func flash(pos: Vector3, col: Color, size: float, life: float, power := 2.0, shape := Spark.SOFT) -> void:
	spark(pos, Vector3.ZERO, col, life, size, 0.0, 0.0, power, shape)

## Solid tumbling fragment that lands `floor_h` metres below its start. kind: gem lump leaf stud drop
func bit(kind: String, pos: Vector3, vel: Vector3, col: Color, life: float, size: float, floor_h := 1.0, grav := 12.0, glow := 0.0) -> void:
	_put(_bits[kind], Transform3D(Basis(vel, Vector3(grav, size, glow), _rv(9.0)), pos), col.srgb_to_linear(), Color(now, life, maxf(floor_h, 0.02), randf()))

func beam(a: Vector3, b: Vector3, col: Color, width: float, life: float, style := Beam.STREAK, power := 2.0) -> void:
	if a.distance_squared_to(b) < 0.01: return
	_put(_cord if style == Beam.CORD else _beam, Transform3D(Basis(b - a, Vector3(width, float(style), randf() * 50.0), Vector3(power, 0, 0)), a), col.srgb_to_linear(), Color(now, life, 0, 0))

func ring(pos: Vector3, normal: Vector3, col: Color, r0: float, r1: float, life: float, width := 0.25, style := Ring.PLAIN, power := 1.6, fwd := Vector3.ZERO) -> void:
	var b := _basis_up(normal, fwd).scaled_local(Vector3.ONE * r1)
	var lc := col.srgb_to_linear(); lc.a = power
	_put(_ring, Transform3D(b, pos + normal * 0.06), lc, Color(now, life, width, float(style) + clampf(r0 / r1, 0.0, 0.95)))

func shell(pos: Vector3, col: Color, r0: float, r1: float, life: float, power := 1.2) -> void:
	var lc := col.srgb_to_linear(); lc.a = power
	_put(_shell, Transform3D(Basis.from_scale(Vector3.ONE * r1), pos), lc, Color(now, life, r0 / r1, 0))

func mark(pos: Vector3, normal: Vector3, col: Color, size: float, glow := 0.0, life := 14.0) -> void:
	var lc := col.srgb_to_linear(); lc.a = 0.75
	_put(_mark, Transform3D(_basis_up(normal, _rv(1.0)).scaled_local(Vector3.ONE * size), pos + normal * 0.025), lc, Color(now, life, glow, randf()))

func light(pos: Vector3, col: Color, radius: float, energy: float, life: float) -> void:
	if not near(pos, 90.0): return
	var l := _lights[_light_i]
	l.position = pos; l.light_color = col; l.omni_range = radius; l.light_energy = energy; l.visible = true
	_light_state[_light_i] = Vector3(now, life, energy)
	_light_i = (_light_i + 1) % _lights.size()

func scorch(pos: Vector3, normal: Vector3, col: Color, size: float, heat: float, hot: Color, life := 24.0) -> void:
	var d := _decals[_decal_i]
	d.transform = Transform3D(_basis_up(normal, _rv(1.0)), pos); d.size = Vector3(size * 2.0, 2.0, size * 2.0)
	d.modulate = Color(col.lerp(hot, 0.05), 0.85); d.emission_energy = heat; d.visible = true
	_decal_state[_decal_i] = Vector3(now, life, heat)
	_decal_i = (_decal_i + 1) % _decals.size()

func smoke_column(pos: Vector3, seconds: float, flavour: String) -> void:
	if _columns.size() > 6: _columns.pop_front()
	_columns.append({"pos": pos, "until": now + seconds, "next": now, "flavour": flavour})

func _rv(s: float) -> Vector3:
	return Vector3(randf_range(-s, s), randf_range(-s, s), randf_range(-s, s))

func _hemi(n: Vector3, spread: float) -> Vector3:
	return (n + _rv(1.0).normalized() * spread).normalized()

func _basis_up(n: Vector3, fwd := Vector3.ZERO) -> Basis:
	var y := n.normalized() if n.length_squared() > 0.0001 else Vector3.UP
	var z := -fwd
	z = z - y * z.dot(y)
	if z.length_squared() < 0.0001: z = y.cross(Vector3.RIGHT if absf(y.x) < 0.9 else Vector3.FORWARD)
	z = z.normalized()
	return Basis(y.cross(z), y, z)

func _floor_below(pos: Vector3, reach := 6.0) -> float:
	_ray.from = pos + Vector3.UP * 0.2; _ray.to = pos + Vector3.DOWN * reach
	var r := get_world_3d().direct_space_state.intersect_ray(_ray)
	_floor_n = Vector3.UP if r.is_empty() else r.normal
	return reach if r.is_empty() else maxf(pos.y - r.position.y, 0.02)

## Ring laid on the slope under `pos`.
func ground_ring(pos: Vector3, col: Color, r0: float, r1: float, life: float, width := 0.25, style := Ring.PLAIN, power := 1.6, fwd := Vector3.ZERO) -> void:
	var h := _floor_below(pos, 4.0)
	ring(pos + Vector3.DOWN * (h if h < 4.0 else 0.0) + _floor_n * 0.12, _floor_n, col, r0, r1, life, width, style, power, fwd)

# ---------------------------------------------------------------- flavour lookup

func flavour_of(node) -> String:
	if node == null or not is_instance_valid(node): return "neutral"
	var fac = node.get("faction")
	if fac == null:
		var d = node.get("def")
		if d is Dictionary: fac = d.get("faction")
	if fac == null and game and game.has_method("faction_of"):
		var t = node.get("team")
		if t is int and t >= 0: fac = game.faction_of(t)
	return FACTION_FLAVOUR.get(fac, "neutral")

func weapon_flavour(weapon_id: String, node = null) -> String:
	if WEAPON_FLAVOUR.has(weapon_id): return WEAPON_FLAVOUR[weapon_id]
	if weapon_id.contains("_gun") or weapon_id.contains("_relic"):
		var fl_: String = FACTION_FLAVOUR.get(weapon_id.get_slice("_", 0), ""); if fl_ != "": return fl_
	if node != null: return flavour_of(node)
	return ctx_flavour if ctx_flavour != "" else "neutral"

func _flavour_of_color(c: Color) -> String:
	var best := "neutral"; var bd := 0.35
	for k in FLAVOUR:
		for key in ["col", "bit"]:
			var f: Color = FLAVOUR[k][key]
			var d := Vector3(f.r - c.r, f.g - c.g, f.b - c.b).length()
			if d < bd: bd = d; best = k
	return best

# ---------------------------------------------------------------- bus reactions

func _on_shot(shooter, weapon_id: String, pos: Vector3, dir: Vector3) -> void:
	if not near(pos, 95.0): return
	var d: Dictionary = Data.WEAPONS[weapon_id]
	if d.kind == "melee" or d.kind == "thrown": return
	if shooter != null and is_instance_valid(shooter) and shooter.get("is_player") == true and shooter.get("model") != null and shooter.model.get("gun_hidden") == true: return # the muzzle is right against the lens
	var fl := weapon_flavour(weapon_id, shooter); var f: Dictionary = FLAVOUR[fl]
	var big: float = 1.0 + (1.2 if d.splash > 0.0 or d.pellets > 5 else 0.0) + (0.6 if d.damage > 60 else 0.0) + (1.6 if weapon_id == "v_cannon" else 0.0)
	var close := near(pos, 40.0)
	if d.kind == "beam":
		if close: flash(pos, f.col, 0.16, 0.12, 1.4)
		return
	var p := pos + dir * 0.12
	match fl:
		"amber":
			flash(p, f.hot, 0.17 * big, 0.07, 1.6)
			if close:
				for i in int(2 * big): spark(p, dir * randf_range(3, 8) + _rv(1.6), f.col, 0.28, 0.03, 0.02, 7.0, 2.0)
				smoke(p, dir * 2.0 + _rv(0.3), Color("9a9890"), 0.45, 0.05 * big, 0.28 * big, 0.0, 0.28)
		"slag":
			flash(p + dir * 0.1, f.col, 0.2 * big, 0.06, 2.2)
			spark(p, dir * 9.0, f.hot, 0.06, 0.09 * big, 0.05, 0.0, 2.4)
			if close:
				for i in int(2 * big): spark(p, dir * randf_range(5, 12) + _rv(2.4), f.col, 0.22, 0.022, 0.03, 9.0, 3.0)
				smoke(p, dir * 1.6 + Vector3.UP * 0.6, f.smoke, 0.6, 0.06 * big, 0.36 * big, 0.0, 0.34)
		"crystal":
			flash(p, f.hot, 0.26 * big, 0.09, 1.5, Spark.STAR)
			if close: ring(p, dir, f.col, 0.04, 0.24 * big, 0.16, 0.3, Ring.PLAIN, 1.0)
		"brine":
			flash(p, f.hot, 0.13 * big, 0.06, 1.2)
			if close:
				for i in int(2 * big): spark(p, dir * randf_range(3, 7) + _rv(1.0), f.hot, 0.3, 0.03, 0.02, 6.0, 1.1, Spark.DROP)
				smoke(p, dir * 2.4, f.smoke, 0.4, 0.05 * big, 0.3 * big, 0.0, 0.3)
		_:
			flash(p, f.hot, 0.18 * big, 0.06, 1.8)
			if close: smoke(p, dir * 1.8, f.smoke, 0.4, 0.05 * big, 0.26 * big, 0.0, 0.25)
	if big > 1.5 and close:
		for i in 3: smoke(p, dir * randf_range(1.5, 5.0) + _rv(0.8), f.smoke, randf_range(0.6, 1.0), 0.12 * big, 0.5 * big, 0.0, 0.35)
	if close and (big > 1.5 or now > _muzzle_light_next):
		_muzzle_light_next = now + 0.07
		light(p, f.col, 4.0 + big, 0.9 * big, 0.09)

func _on_impact(pos: Vector3, normal: Vector3, weapon_id: String, hit_node) -> void:
	if not near(pos, 85.0): return
	var fl := weapon_flavour(weapon_id); var f: Dictionary = FLAVOUR[fl]
	if normal == Vector3.ZERO: normal = Vector3.UP
	var close := near(pos, 45.0)
	var on_unit: bool = hit_node != null and is_instance_valid(hit_node) and hit_node.has_method("take_damage")
	if on_unit:
		_chips(flavour_of(hit_node), pos, normal, 3 if close else 1)
		flash(pos, f.hot, 0.15, 0.07, 1.4)
		return
	flash(pos, f.col, 0.14, 0.09, 1.5)
	var floor_h := 0.05 if normal.y > 0.5 else 1.2
	match fl:
		"amber":
			mark(pos, normal, Color("7a5226"), 0.12, 0.5)
			if close:
				for i in 2: bit("drop", pos, _hemi(normal, 0.9) * randf_range(1.5, 3.5), f.col, 0.7, randf_range(0.02, 0.045), floor_h, 11.0, 0.7)
		"slag":
			mark(pos, normal, Color("1a1614"), 0.1, 2.2)
			for i in (4 if close else 2): spark(pos, _hemi(normal, 0.9) * randf_range(3, 8), f.col, randf_range(0.2, 0.42), 0.018, 0.035, 14.0, 3.2)
		"crystal":
			mark(pos, normal, Color("3a3450"), 0.11, 0.8)
			flash(pos + normal * 0.03, f.hot, 0.2, 0.12, 1.2, Spark.STAR)
			if close:
				for i in 2: bit("gem", pos, _hemi(normal, 0.9) * randf_range(2, 4), f.bit, 0.6, randf_range(0.03, 0.06), floor_h, 11.0, 0.6)
		"brine":
			mark(pos, normal, Color("24464a"), 0.16)
			for i in (3 if close else 1): spark(pos, _hemi(normal, 0.8) * randf_range(1.5, 4), f.col, randf_range(0.25, 0.45), 0.03, 0.02, 10.0, 1.3, Spark.DROP)
		_:
			mark(pos, normal, Color("2a2420"), 0.09)
			for i in 2: spark(pos, _hemi(normal, 0.9) * randf_range(3, 6), f.col, 0.25, 0.016, 0.03, 12.0, 2.6)
	if close: smoke(pos + normal * 0.05, normal * 1.1 + _rv(0.2), Color("8b8d8e") if fl != "brine" else f.smoke, 0.55, 0.06, 0.34, 0.0, 0.4)

## Fragments that fly off a struck body, by what the body is made of.
func _chips(fl: String, pos: Vector3, normal: Vector3, count: int) -> void:
	var f: Dictionary = FLAVOUR[fl]
	for i in count:
		var v := _hemi(normal, 0.9) * randf_range(1.5, 4.0) + Vector3.UP
		match fl:
			"amber": bit("leaf" if i % 2 == 0 else "lump", pos, v, f.bit if i % 2 == 0 else f.bit2, 0.8, 0.055, 1.0, 9.0)
			"slag": spark(pos, v * 1.6, f.col, 0.3, 0.02, 0.03, 13.0, 3.0)
			"crystal": bit("gem", pos, v, f.bit if i % 2 == 0 else f.bit2, 0.7, 0.06, 1.0, 11.0, 0.5)
			"brine": spark(pos, v, f.col, 0.4, 0.035, 0.02, 9.0, 1.2, Spark.DROP)
			_: spark(pos, v, f.col, 0.3, 0.02, 0.03, 12.0, 2.0)

func _on_explosion(pos: Vector3, radius: float, color: Color, attacker) -> void:
	var fl := flavour_of(attacker)
	if fl == "neutral": fl = ctx_flavour if ctx_flavour != "" else _flavour_of_color(color)
	burst(pos, radius, fl)

func burst(pos: Vector3, radius: float, fl: String) -> void:
	var f: Dictionary = FLAVOUR[fl]; var s := radius / 5.0
	var full := near(pos, 110.0)
	var gh := _floor_below(pos, 5.0)
	var grounded := gh < 1.4
	var gp := pos + Vector3.DOWN * gh
	light(pos + Vector3.UP * 0.6, f.col, radius * 2.4, 5.0, 0.4)
	flash(pos, f.hot, radius * 0.42, 0.11, 2.0)
	flash(pos, f.col, radius * 0.7, 0.2, 0.7)
	if not full:
		for i in 5: smoke(pos + _rv(s), _rv(2.0) + Vector3.UP * 1.5, f.smoke, 1.4, 0.8 * s, 2.4 * s, 0.8, 0.7, f.col)
		return
	match fl:
		"amber":
			for i in 11:
				smoke(pos + _rv(0.5 * s), _hemi(Vector3.UP, 1.1) * randf_range(2.5, 7.0) * s, f.smoke.darkened(0.15), randf_range(0.9, 1.7), 0.5 * s, randf_range(1.3, 2.1) * s, randf_range(0.7, 1.0), 0.75, f.col, 0.8, 2.4)
			for i in 14: bit("drop", pos, _hemi(Vector3.UP, 0.9) * randf_range(5, 11) * s, f.col, randf_range(1.0, 1.9), randf_range(0.05, 0.12), gh, 14.0, 0.9)
			for i in 14: bit("leaf", pos, _hemi(Vector3.UP, 1.0) * randf_range(3, 8) * s, f.bit if i % 3 else Color("3c3834"), randf_range(1.4, 2.6), randf_range(0.08, 0.17), gh, 5.0)
			for i in 14: spark(pos + _rv(s), _rv(2.5) + Vector3.UP * 1.5, Color("ffc070"), randf_range(1.0, 2.2), 0.035, 0.0, -0.4, 1.8)
			ring(gp, _floor_n, f.hot, radius * 0.15, radius * 1.05, 0.32, 0.3, Ring.PETAL, 0.6)
		"slag":
			for i in 14:
				smoke(pos + _rv(0.5 * s), _hemi(Vector3.UP, 1.0) * randf_range(2.5, 8.0) * s, f.smoke.darkened(0.35), randf_range(1.1, 2.3), 0.5 * s, randf_range(1.4, 2.5) * s, 1.0, 0.85, f.col, 1.4, 2.2)
			for i in 18: spark(pos, _hemi(Vector3.UP, 0.9) * randf_range(8, 20) * s, f.hot, randf_range(0.5, 1.1), 0.04, 0.035, 16.0, 3.5)
			for i in 9: bit("lump", pos, _hemi(Vector3.UP, 0.9) * randf_range(5, 11) * s, f.col, randf_range(1.6, 2.8), randf_range(0.07, 0.17), gh, 15.0, 1.6)
			for i in 6: bit("stud", pos, _hemi(Vector3.UP, 0.9) * randf_range(5, 10) * s, f.bit, 2.0, 0.09, gh, 14.0)
			ring(gp, _floor_n, f.col, radius * 0.2, radius * 1.05, 0.3, 0.22, Ring.COG, 1.2)
		"crystal":
			shell(pos, f.col, radius * 0.1, radius * 0.6, 0.22, 0.7)
			for i in 2: ring(pos, _hemi(Vector3.UP, 0.5), [f.col, f.bit2, f.hot][i], radius * 0.1, radius * (0.75 + 0.2 * i), 0.26 + 0.08 * i, 0.16, Ring.CHORD, 0.6)
			for i in 20: bit("gem", pos, _hemi(Vector3.UP, 1.0) * randf_range(4, 12) * s, f.bit if i % 2 else f.bit2, randf_range(1.0, 2.0), randf_range(0.08, 0.24), gh, 13.0, 0.7)
			for i in 12: spark(pos + _rv(1.4 * s), _rv(2.0), f.hot, randf_range(0.4, 1.3), randf_range(0.1, 0.22), 0.0, 0.3, 1.5, Spark.STAR)
			for i in 6: smoke(pos + _rv(0.6 * s), _rv(3.0) * s + Vector3.UP, f.smoke, randf_range(0.8, 1.4), 0.5 * s, 1.9 * s, 0.5, 0.45, f.col)
		"brine":
			for i in 13:
				smoke(pos + _rv(0.4 * s), (Vector3.UP * randf_range(3, 9) + _rv(3.2)) * s, f.smoke, randf_range(0.7, 1.4), 0.4 * s, randf_range(1.2, 2.0) * s, 0.35, 0.7, f.col, -4.0, 1.8)
			for i in 26: spark(pos, (Vector3.UP * randf_range(5, 13) + _rv(5.0)) * s, f.hot if i % 3 else f.col, randf_range(0.6, 1.2), randf_range(0.05, 0.1), 0.018, 15.0, 1.3, Spark.DROP)
			for i in 6: spark(pos + _rv(1.2 * s), _rv(1.6) + Vector3.UP * 1.4, f.bit, randf_range(0.7, 1.5), randf_range(0.04, 0.1), 0.0, -1.0, 1.3, Spark.BUBBLE)
			ring(gp, _floor_n, f.hot, radius * 0.1, radius * 1.1, 0.5, 0.2, Ring.CHORD, 1.0)
		_:
			for i in 11: smoke(pos + _rv(0.5 * s), _hemi(Vector3.UP, 1.0) * randf_range(2, 7) * s, f.smoke.darkened(0.2), randf_range(0.9, 1.7), 0.5 * s, 2.0 * s, 0.9, 0.75, f.col)
			for i in 14: spark(pos, _hemi(Vector3.UP, 0.9) * randf_range(6, 14) * s, f.hot, 0.7, 0.03, 0.03, 15.0, 3.0)
			ring(gp, _floor_n, f.col, radius * 0.2, radius, 0.3, 0.25)
	if grounded:
		for i in 9:
			var a := TAU * i / 9.0 + randf()
			smoke(gp + Vector3(cos(a), 0.15, sin(a)) * s, Vector3(cos(a) * 5.5, 0.7, sin(a) * 5.5) * s, Color("858687").lerp(f.smoke, 0.4), randf_range(0.8, 1.5), 0.4 * s, 1.4 * s, 0.0, 0.5, f.col, 0.2, 2.6)
		var stain: Color = {"amber": Color("1e1814"), "slag": Color("0c0a0a"), "crystal": Color("1c1a26"), "brine": Color("1c2628")}.get(fl, Color("1c1612"))
		scorch(gp, _floor_n, stain, radius * 0.55, {"slag": 14.0, "amber": 6.0, "crystal": 3.0}.get(fl, 0.0), f.col)

func _on_killed(unit, _killer, _weapon_id) -> void:
	if unit == null or not is_instance_valid(unit) or not (unit is Node3D): return
	var fl := flavour_of(unit); var f: Dictionary = FLAVOUR[fl]
	var p: Vector3 = unit.global_position + Vector3.UP * 1.0
	if not near(p, 90.0): return
	var k := 2.0 if unit.get("is_hero") else 1.0
	match fl:
		"amber": # sap runs, leaves let go
			for i in int(12 * k): bit("leaf", p + _rv(0.35), _rv(1.8) + Vector3.UP * randf_range(1, 3.5), f.bit if i % 3 else Color("3c3834"), randf_range(1.6, 3.0), randf_range(0.07, 0.14), 1.0, 3.2)
			for i in int(8 * k): spark(p + _rv(0.4), Vector3(0, randf_range(0.5, 1.6), 0) + _rv(0.4), Color("ffd070"), randf_range(1.0, 2.0), 0.04, 0.0, -0.3, 1.8)
			smoke(p, Vector3.UP * 0.4, Color("8e8c86"), 1.1, 0.4, 1.3 * k, 0.0, 0.4)
		"slag": # seals blow, steam and rivets
			for i in int(6 * k): smoke(p + _rv(0.2), _hemi(Vector3.UP, 1.0) * randf_range(2, 5), Color("c4c8cc"), randf_range(0.6, 1.1), 0.12, 0.8, 0.0, 0.5, f.col, 0.6, 3.0)
			for i in int(7 * k): bit("stud", p, _hemi(Vector3.UP, 0.9) * randf_range(2.5, 5.5), Color("8a8a92"), 1.8, 0.055, 1.0, 13.0)
			for i in int(8 * k): spark(p, _hemi(Vector3.UP, 1.0) * randf_range(3, 8), f.col, 0.5, 0.022, 0.03, 13.0, 3.0)
		"crystal": # comes apart along its facets, on a last chord
			for i in int(16 * k): bit("gem", p + _rv(0.4), _hemi(Vector3.UP, 1.1) * randf_range(1.5, 5), f.bit if i % 2 else f.bit2, randf_range(1.2, 2.4), randf_range(0.07, 0.2), 1.0, 11.0, 0.6)
			flash(p, f.hot, 0.9 * k, 0.25, 1.4, Spark.STAR)
			ring(p, Vector3.UP, f.col, 0.2, 1.8 * k, 0.5, 0.18, Ring.CHORD, 1.0)
		"brine": # the rig floods and lets go of its air
			for i in int(8 * k): spark(p + _rv(0.3), Vector3(0, randf_range(0.8, 2.4), 0) + _rv(0.6), f.bit, randf_range(0.8, 1.5), randf_range(0.03, 0.08), 0.0, -0.8, 1.2, Spark.BUBBLE)
			for i in int(10 * k): spark(p, _hemi(Vector3.UP, 1.0) * randf_range(2, 5), f.col, 0.7, 0.045, 0.02, 12.0, 1.2, Spark.DROP)
			smoke(p, Vector3.UP * 0.6, f.smoke, 1.0, 0.3, 1.2 * k, 0.0, 0.45)
		_:
			smoke(p, Vector3.UP * 0.5, f.smoke, 1.0, 0.3, 1.2, 0.0, 0.5)

func _on_healed(unit, _amount, _healer) -> void:
	if unit == null or not is_instance_valid(unit): return
	var id: int = unit.get_instance_id()
	if _heal_next.get(id, 0.0) > now: return
	if _heal_next.size() > 200: _heal_next.clear()
	_heal_next[id] = now + 0.25
	var p: Vector3 = unit.global_position
	if not near(p, 60.0): return
	var f: Dictionary = FLAVOUR[flavour_of(unit)]
	for i in 3: spark(p + Vector3(randf_range(-0.45, 0.45), randf_range(0.2, 1.1), randf_range(-0.45, 0.45)), Vector3(0, randf_range(0.9, 1.7), 0), f.hot.lerp(Color("cfe8ff"), 0.55), randf_range(0.5, 0.9), 0.06, 0.03, 0.0, 1.6)

func _on_vehicle_destroyed(vehicle, _killer) -> void:
	if vehicle == null or not is_instance_valid(vehicle) or not (vehicle is Node3D): return
	var fl := flavour_of(vehicle); var p: Vector3 = vehicle.global_position + Vector3.UP * 0.8
	var gh := _floor_below(p, 12.0); var f: Dictionary = FLAVOUR[fl]
	var size: float = 3.0
	var d = vehicle.get("def")
	if d is Dictionary and d.has("size"): size = d.size.z
	flash(p, f.hot, size * 1.2, 0.2, 3.0)
	for i in 18: bit("lump" if fl != "crystal" else "gem", p + _rv(size * 0.3), _hemi(Vector3.UP, 0.9) * randf_range(6, 14), f.bit if i % 3 else f.bit2, randf_range(2.0, 3.6), randf_range(0.12, 0.4), gh, 13.0, 0.25)
	for i in 10: smoke(p + _rv(size * 0.3), _hemi(Vector3.UP, 0.8) * randf_range(2, 7), f.smoke.darkened(0.5), randf_range(1.8, 3.2), size * 0.25, size * 0.7, 1.0, 0.85, f.col, 1.0, 1.8)
	smoke_column(p + Vector3.DOWN * minf(gh, 0.6), 9.0, fl)

func _on_landed(unit, speed) -> void:
	if absf(speed) < 6.0 or not is_instance_valid(unit) or not near(unit.global_position, 40.0): return
	for i in 5:
		var a := TAU * i / 5.0 + randf()
		smoke(unit.global_position + Vector3.UP * 0.1, Vector3(cos(a) * 2.2, 0.3, sin(a) * 2.2), Color("8b8d8e"), 0.6, 0.12, 0.5, 0.0, 0.35)

func _on_spawned(unit) -> void:
	if not is_instance_valid(unit) or not near(unit.global_position, 60.0): return
	var f: Dictionary = FLAVOUR[flavour_of(unit)]
	for i in 6: spark(unit.global_position + Vector3(randf_range(-0.5, 0.5), 0.1, randf_range(-0.5, 0.5)), Vector3(0, randf_range(1.2, 3.0), 0), f.col, 0.7, 0.05, 0.04, 0.0, 1.6)

func _on_captured(post, team) -> void:
	if not is_instance_valid(post) or not (post is Node3D) or game == null: return
	var fl: String = FACTION_FLAVOUR.get(game.faction_of(team), "neutral") if team >= 0 else "neutral"
	var f: Dictionary = FLAVOUR[fl]; var p: Vector3 = post.global_position + Vector3.UP * 0.3
	ring(p, Vector3.UP, f.col, 0.5, 9.0, 1.1, 0.14, {"amber": Ring.PETAL, "slag": Ring.COG}.get(fl, Ring.CHORD), 1.4)
	for i in 24:
		var a := TAU * i / 24.0
		spark(p + Vector3(cos(a), 0, sin(a)) * 1.2, Vector3(cos(a) * 1.5, randf_range(3, 7), sin(a) * 1.5), f.hot, randf_range(0.9, 1.6), 0.07, 0.03, 3.0, 2.0)

# ---------------------------------------------------------------- resources

func _layer(nm: String, mesh: Mesh, code: String, cap: int, priority: int) -> Layer:
	var l := Layer.new(); l.cap = cap
	var sh := Shader.new(); sh.code = code
	l.mat = ShaderMaterial.new(); l.mat.shader = sh; l.mat.render_priority = priority
	l.mm = MultiMesh.new(); l.mm.transform_format = MultiMesh.TRANSFORM_3D; l.mm.use_colors = true; l.mm.use_custom_data = true
	l.mm.mesh = mesh; l.mm.instance_count = cap
	var zero := PackedFloat32Array(); zero.resize(cap * 20); l.mm.buffer = zero
	l.mm.custom_aabb = AABB(Vector3.ONE * -1500.0, Vector3.ONE * 3000.0)
	l.node = MultiMeshInstance3D.new(); l.node.name = nm; l.node.multimesh = l.mm; l.node.material_override = l.mat
	l.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; l.node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	l.node.top_level = true; l.node.visible = false
	add_child(l.node); _layers.append(l)
	return l

func _quad() -> Mesh:
	var q := QuadMesh.new(); q.size = Vector2(2, 2); return q
func _flat() -> Mesh:
	var q := PlaneMesh.new(); q.size = Vector2(2, 2); return q
func _strip(segs: int) -> Mesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in segs:
		var a := float(i) / segs; var b := float(i + 1) / segs
		for u: Vector2 in [Vector2(a, 0), Vector2(b, 0), Vector2(b, 1), Vector2(a, 0), Vector2(b, 1), Vector2(a, 1)]:
			st.set_uv(u); st.add_vertex(Vector3(u.x, u.y, 0))
	return st.commit()

func _noise_tex() -> ImageTexture:
	var n := FastNoiseLite.new(); n.seed = 11; n.frequency = 0.035; n.fractal_octaves = 4
	var img := n.get_seamless_image(128, 128); img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

## Star-shaped stain. The hot variant is premultiplied because decals ignore alpha for emission.
func _splat_tex(hot: bool) -> ImageTexture:
	var n := FastNoiseLite.new(); n.seed = 5; n.frequency = 0.05; n.fractal_octaves = 3
	var img := Image.create(96, 96, true, Image.FORMAT_RGBA8)
	for y in 96:
		for x in 96:
			var u := Vector2(x - 47.5, y - 47.5) / 48.0; var r := u.length(); var a := u.angle()
			var spokes := n.get_noise_2d(cos(a) * 40.0, sin(a) * 40.0) * 0.55
			var v := clampf((0.78 + spokes - r) * 2.6 + n.get_noise_2d(x * 1.7, y * 1.7) * 0.5, 0.0, 1.0) * clampf((1.0 - r) * 6.0, 0.0, 1.0)
			var g := 0.75 + 0.25 * n.get_noise_2d(x * 3.0, y * 3.0)
			if hot: var e := v * v * clampf(1.1 - r * 1.5, 0.0, 1.0); img.set_pixel(x, y, Color(e, e * 0.75, e * 0.55, 1.0))
			else: img.set_pixel(x, y, Color(g, g, g, v))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

## Lit material for MeshB meshes: vertex colour, alpha = glow. Also used with per-instance MultiMesh tint.
static func solid_material() -> ShaderMaterial:
	if _solid_mat == null:
		var sh := Shader.new(); sh.code = SOLID
		_solid_mat = ShaderMaterial.new(); _solid_mat.shader = sh
	return _solid_mat

const SOLID := """
shader_type spatial;
render_mode cull_back;
varying float glow;
void vertex() { glow = COLOR.a; COLOR.rgb = mix(pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(0.04045))); }
void fragment() { ALBEDO = COLOR.rgb * (1.0 - glow * 0.6); EMISSION = COLOR.rgb * glow * 1.15; ROUGHNESS = 0.7; SPECULAR = 0.35; }
"""

const SMOKE := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled;
uniform float now = 0.0;
uniform vec3 light_col = vec3(0.8);
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
varying vec4 col; varying vec4 prm; varying vec3 fire; varying float upness;
void vertex() {
	float life = INSTANCE_CUSTOM.y; float t = now - INSTANCE_CUSTOM.x; float k = t / max(life, 0.001);
	if (life <= 0.0 || k < 0.0 || k >= 1.0) { VERTEX = vec3(0.0, 0.0, 1000.0); }
	else {
		vec3 vel = MODEL_MATRIX[0].xyz; vec3 g = MODEL_MATRIX[1].xyz; vec3 s = MODEL_MATRIX[2].xyz;
		vec3 p = MODEL_MATRIX[3].xyz + vel * (1.0 - exp(-g.y * t)) / g.y + vec3(0.0, 0.5 * g.x * t * t, 0.0);
		float size = mix(s.x, s.y, 1.0 - pow(1.0 - k, 2.2));
		float a = INSTANCE_CUSTOM.z + INSTANCE_CUSTOM.w * t; mat2 r = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
		vec2 q = r * VERTEX.xy; upness = q.y;
		VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz + vec3(q * size, 0.0);
		fire = pow(vec3(floor(s.z / 1024.0), mod(floor(s.z / 32.0), 32.0), mod(s.z, 32.0)) / 31.0, vec3(2.2));
		col = COLOR; prm = vec4(k, g.z, INSTANCE_CUSTOM.z, COLOR.a);
	}
}
void fragment() {
	vec2 u = UV * 2.0 - 1.0; float k = prm.x;
	float n = texture(noise, UV * 0.55 + prm.z * 3.7).r; float n2 = texture(noise, UV * 1.3 + prm.z * 1.3 + k * 0.12).r;
	float d = 1.0 - length(u);
	float body = d * 1.25 + (n - 0.5) * 0.9 + (n2 - 0.5) * 0.5;
	float cut = mix(0.08, 0.62, k * k);
	float a = smoothstep(cut, cut + 0.28, body) * smoothstep(0.0, 0.12, d);
	float shade = 0.72 + 0.28 * upness + (n2 - 0.5) * 0.5;
	vec3 sm = col.rgb * light_col * shade;
	float h = prm.y * clamp(1.0 - k * 2.6 + (n - 0.5) * 0.9, 0.0, 1.0);
	vec3 hot = mix(fire * 1.7, vec3(2.4, 2.0, 1.4) * (0.4 + fire), clamp(h * 1.5 - 0.75 + (n2 - 0.5), 0.0, 1.0));
	ALBEDO = mix(sm, hot, smoothstep(0.0, 0.45, h));
	float z = textureLod(depth_tex, SCREEN_UV, 0.0).r; vec4 w = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	float soft = clamp((VERTEX.z - w.z / w.w) / 0.45, 0.0, 1.0) * clamp((-VERTEX.z - 0.25) / 0.6, 0.0, 1.0);
	ALPHA = a * prm.w * soft * min(1.0, (1.0 - k) * 2.2) * min(1.0, k * 14.0 + 0.35);
}
"""

const SPARK := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled, fog_disabled;
uniform float now = 0.0;
varying vec4 col; varying vec3 prm;
void vertex() {
	float life = INSTANCE_CUSTOM.y; float t = now - INSTANCE_CUSTOM.x; float k = t / max(life, 0.001);
	if (life <= 0.0 || k < 0.0 || k >= 1.0) { VERTEX = vec3(0.0, 0.0, 1000.0); }
	else {
		vec3 vel = MODEL_MATRIX[0].xyz; vec3 g = MODEL_MATRIX[1].xyz; vec3 s = MODEL_MATRIX[2].xyz;
		float e = exp(-g.y * t);
		vec3 p = MODEL_MATRIX[3].xyz + vel * (1.0 - e) / g.y - vec3(0.0, 0.5 * g.x * t * t, 0.0);
		vec3 cv = (VIEW_MATRIX * vec4(vel * e - vec3(0.0, g.x * t, 0.0), 0.0)).xyz; vec3 pv = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
		float sp = length(cv); float len = s.x + g.z * sp;
		if (g.z > 0.0 && sp > 0.2) {
			vec3 ax = cv / sp; vec3 side = cross(ax, normalize(pv)); side = side / max(length(side), 0.05);
			VERTEX = pv + ax * VERTEX.y * len + side * VERTEX.x * s.x;
		} else {
			float wob = INSTANCE_CUSTOM.z == 2.0 ? 1.0 + 0.12 * sin(t * 14.0 + INSTANCE_CUSTOM.w * 20.0) : 1.0;
			VERTEX = pv + vec3(VERTEX.x * s.x * wob, VERTEX.y * s.x / wob, 0.0);
		}
		col = vec4(COLOR.rgb * s.y, 1.0); prm = vec3(k, INSTANCE_CUSTOM.z, INSTANCE_CUSTOM.w);
	}
}
void fragment() {
	vec2 u = UV * 2.0 - 1.0; float r = length(u); float a;
	if (prm.y < 0.5) { a = pow(max(0.0, 1.0 - r), 1.8) * 1.4; }
	else if (prm.y < 1.5) { vec2 q = abs(u); a = max(0.0, 1.0 - (q.x + q.y + 14.0 * q.x * q.y)) + 0.35 * pow(max(0.0, 1.0 - r), 3.0); }
	else if (prm.y < 2.5) { a = smoothstep(0.62, 0.86, r) * smoothstep(1.0, 0.9, r) * 0.7 + smoothstep(0.24, 0.06, length(u - vec2(-0.35, -0.38))) * 0.9 + 0.07 * step(r, 0.9); }
	else { a = smoothstep(1.0, 0.55, r) * 0.55 + smoothstep(0.35, 0.0, length(u - vec2(-0.2, -0.2))) * 0.7; }
	float fade = prm.y > 1.5 && prm.y < 2.5 ? smoothstep(1.0, 0.93, prm.x) : 1.0 - prm.x * prm.x;
	ALBEDO = col.rgb * (prm.y < 0.5 ? 1.0 + pow(max(0.0, 1.0 - r), 6.0) * 1.5 : 1.0);
	ALPHA = clamp(a * fade, 0.0, 1.0);
}
"""

const BIT := """
shader_type spatial;
render_mode cull_back, skip_vertex_transform, shadows_disabled;
uniform float now = 0.0;
varying vec4 col; varying float glow;
void vertex() {
	float life = INSTANCE_CUSTOM.y; float t = now - INSTANCE_CUSTOM.x; float k = t / max(life, 0.001);
	if (life <= 0.0 || k < 0.0 || k >= 1.0) { VERTEX = vec3(0.0, 0.0, 1000.0); }
	else {
		vec3 vel = MODEL_MATRIX[0].xyz; vec3 g = MODEL_MATRIX[1].xyz; vec3 spin = MODEL_MATRIX[2].xyz;
		float land = (vel.y + sqrt(max(vel.y * vel.y + 2.0 * g.x * INSTANCE_CUSTOM.z, 0.0))) / g.x;
		float tt = min(t, land);
		vec3 p = MODEL_MATRIX[3].xyz + vel * tt - vec3(0.0, 0.5 * g.x * tt * tt - g.y * 0.35, 0.0);
		float an = length(spin); vec3 ax = spin / max(an, 0.001); an = an * tt + INSTANCE_CUSTOM.w * 6.28; float c = cos(an); float s = sin(an);
		vec3 v = VERTEX * g.y * smoothstep(1.0, 0.78, k); vec3 n = NORMAL;
		v = v * c + cross(ax, v) * s + ax * dot(ax, v) * (1.0 - c); n = n * c + cross(ax, n) * s + ax * dot(ax, n) * (1.0 - c);
		VERTEX = (VIEW_MATRIX * vec4(p + v, 1.0)).xyz; NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
		col = COLOR; glow = g.z * (1.0 - k);
	}
}
void fragment() { ALBEDO = col.rgb; EMISSION = col.rgb * glow * 0.9; ROUGHNESS = 0.55; }
"""

const BEAM_HEAD_ADD := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled, fog_disabled;
"""
const BEAM_HEAD_MIX := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_opaque, cull_disabled, skip_vertex_transform, shadows_disabled;
"""
## Styles: 0 streak, 1 arc, 2 wave, 3 spray, 4 thread, 5 cord
const BEAM := """
uniform float now = 0.0;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
varying vec3 col; varying vec4 prm; varying float seed;
float h1(float x) { return fract(sin(x * 91.7) * 4371.3); }
void vertex() {
	float life = INSTANCE_CUSTOM.y; float t = now - INSTANCE_CUSTOM.x; float k = t / max(life, 0.001);
	if (life <= 0.0 || k < 0.0 || k >= 1.0) { VERTEX = vec3(0.0, 0.0, 1000.0); }
	else {
		vec3 d = MODEL_MATRIX[0].xyz; vec3 pr = MODEL_MATRIX[1].xyz; float L = length(d); float x = UV.x; float st = pr.y;
		vec3 c = MODEL_MATRIX[3].xyz + d * x; vec3 to = CAMERA_POSITION_WORLD - c;
		vec3 side = cross(d / L, to); side /= max(length(side), 0.001); vec3 up2 = cross(side, d / L);
		float w = pr.x; float env = sin(3.1416 * x); vec3 off = vec3(0.0);
		if (st == 1.0) { float n = clamp(L * 1.3, 5.0, 60.0); float q = floor(x * n) + pr.z + floor(now * 34.0) * 7.0; float fr = fract(x * n); float am = min(0.26, L * 0.05); off = (side * (mix(h1(q), h1(q + 1.0), fr) - 0.5) + up2 * (mix(h1(q + 3.3), h1(q + 4.3), fr) - 0.5)) * 2.0 * am * min(1.0, env * 3.0); }
		else if (st == 2.0) { float ph = x * min(L * 2.4, 72.0) - now * 34.0 + pr.z; off = (side * sin(ph) + up2 * cos(ph)) * 0.055 * min(1.0, env * 4.0); }
		else if (st == 3.0) { w *= mix(0.35, 3.2, x); off = side * sin(x * L * 1.1 - now * 16.0 + pr.z) * 0.12 * x; }
		else if (st == 4.0) { off = side * sin(x * 19.0 + pr.z) * 0.05 * k * env * 3.0; w *= 1.0 + k * 2.0; }
		else if (st == 5.0) { off = vec3(0.0, -env * L * 0.03, 0.0) + side * sin(x * L * 1.6 - now * 26.0) * 0.07 * env; }
		VERTEX = (VIEW_MATRIX * vec4(c + off + side * (UV.y - 0.5) * 2.0 * w, 1.0)).xyz;
		col = COLOR.rgb * MODEL_MATRIX[2].x; prm = vec4(k, st, L, x); seed = pr.z;
	}
}
void fragment() {
	float y = abs(UV.y - 0.5) * 2.0; float k = prm.x; float x = prm.w; float L = prm.z; float a = 0.0; vec3 c = col;
	if (prm.y < 0.5) { float head = k * 1.5; float body = smoothstep(head - 0.45, head, x) * step(x, head); a = exp(-y * y * 5.0) * (body + 0.12 * (1.0 - k)); }
	else if (prm.y < 1.5) { a = (exp(-y * y * 40.0) + 0.3 * (1.0 - y) * (1.0 - y)) * (1.0 - k); c *= 1.0 + exp(-y * y * 60.0); }
	else if (prm.y < 2.5) { a = (exp(-y * y * 9.0)) * (0.6 + 0.4 * sin(x * L * 5.0 - now * 60.0)) * (1.0 - k); }
	else if (prm.y < 3.5) { float n = texture(noise, vec2(x * L * 0.09 - now * 1.9 + seed, UV.y * 0.35 + seed)).r; float n2 = texture(noise, vec2(x * L * 0.3 - now * 4.2, UV.y * 0.8 - seed)).r;
		a = smoothstep(0.36, 0.72, n * 0.6 + n2 * 0.5 + 0.18 - y * 0.42) * (1.0 - y) * smoothstep(1.0, 0.75, x) * (1.0 - k * 0.8) * 1.2; c = mix(c, vec3(1.1), smoothstep(0.55, 0.8, n2) * 0.5); }
	else if (prm.y < 4.5) { float bead = smoothstep(0.42, 0.62, texture(noise, vec2(x * L * 0.22 + seed, 0.4 + y * 0.03)).r); a = exp(-y * y * 4.0) * (1.0 - k) * (1.0 - k) * (0.08 + 0.92 * bead); }
	else { float q = fract(x * L * 3.2); float alt = step(0.5, fract(x * L * 1.6)); float link = alt > 0.5 ? step(y, 0.95) * step(0.0, y) * (1.0 - step(y, 0.45) * step(abs(q - 0.5), 0.28)) : step(y, 0.32);
		a = link * step(abs(q - 0.5), 0.47) * smoothstep(1.0, 0.8, k); c *= 0.7 + 0.5 * (1.0 - y); }
	ALBEDO = c; ALPHA = clamp(a, 0.0, 1.0);
}
"""

## Styles: 0 plain, 1 chord (standing-wave circles), 2 sweep (114 degree fan toward -Z), 3 petal, 4 cog
const RING := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform float now = 0.0;
varying vec4 col; varying vec3 prm;
void vertex() {
	float life = INSTANCE_CUSTOM.y; float k = (now - INSTANCE_CUSTOM.x) / max(life, 0.001);
	if (life <= 0.0 || k < 0.0 || k >= 1.0) { VERTEX = vec3(0.0); }
	else { float st = floor(INSTANCE_CUSTOM.w); float r0 = fract(INSTANCE_CUSTOM.w); float e = 1.0 - pow(1.0 - k, 2.4); if (st == 2.0) { e = 1.0; }
		VERTEX *= mix(r0, 1.0, e); col = COLOR; prm = vec3(k, INSTANCE_CUSTOM.z, st); }
}
void fragment() {
	vec2 u = UV * 2.0 - 1.0; float r = length(u); float an = atan(u.x, -u.y); float k = prm.x; float w = prm.y; float a = 0.0; float st = prm.z;
	if (st == 3.0) { r += 0.07 * abs(sin(an * 7.0)) ; }
	if (st == 4.0) { r += 0.05 * smoothstep(-0.2, 0.2, sin(an * 18.0)); }
	a = smoothstep(1.0 - w, 1.0 - w * 0.25, r) * smoothstep(1.0, 0.96, r);
	if (st == 3.0) { a = smoothstep(1.0 - w * 0.5, 0.97, r) * smoothstep(1.03, 0.98, r) * (0.55 + 0.45 * sin(an * 63.0 + r * 30.0)); }
	if (st == 1.0) { a = pow(abs(sin(r * 17.0)), 40.0) * smoothstep(1.0, 0.9, r) * smoothstep(0.15, 1.0, r); }
	if (st == 2.0) { float sw = mix(-1.0, 1.0, min(k * 1.7, 1.0)); float tail = smoothstep(sw - 0.8, sw, an) * step(an, sw); a = tail * smoothstep(1.0, 0.86, r) * smoothstep(0.3, 0.9, r) * (0.7 + 0.3 * sin(r * 40.0)); }
	ALBEDO = col.rgb * col.a; ALPHA = clamp(a * (1.0 - k) * 1.2, 0.0, 1.0);
}
"""

const SHELL := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform float now = 0.0;
varying vec4 col; varying float kk; varying vec3 op;
void vertex() {
	float life = INSTANCE_CUSTOM.y; float k = (now - INSTANCE_CUSTOM.x) / max(life, 0.001);
	if (life <= 0.0 || k < 0.0 || k >= 1.0) { VERTEX = vec3(0.0); }
	else { op = VERTEX; VERTEX *= mix(INSTANCE_CUSTOM.z, 1.0, 1.0 - pow(1.0 - k, 2.0)); col = COLOR; kk = k; }
}
void fragment() {
	float f = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.5); float band = 0.75 + 0.25 * sin(op.y * 22.0 - kk * 18.0);
	ALBEDO = col.rgb * col.a; ALPHA = clamp(f * band * (1.0 - kk), 0.0, 1.0);
}
"""

const MARK := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform float now = 0.0;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
varying vec4 col; varying vec3 prm;
void vertex() {
	float life = INSTANCE_CUSTOM.y; float t = now - INSTANCE_CUSTOM.x; float k = t / max(life, 0.001);
	if (life <= 0.0 || k < 0.0 || k >= 1.0) { VERTEX = vec3(0.0); }
	else { col = COLOR; prm = vec3(k, INSTANCE_CUSTOM.z * max(0.0, 1.0 - t * 1.2), INSTANCE_CUSTOM.w); }
}
void fragment() {
	vec2 u = UV * 2.0 - 1.0; float n = texture(noise, UV * 0.4 + prm.z * 5.0).r;
	float a = smoothstep(0.0, 0.3, 1.0 - length(u) + (n - 0.6) * 0.7);
	ALBEDO = col.rgb * 0.6 + col.rgb * prm.y * 2.0 + vec3(1.0, 0.45, 0.12) * prm.y * 0.25; ALPHA = a * col.a * min(1.0, (1.0 - prm.x) * 5.0);
}
"""
