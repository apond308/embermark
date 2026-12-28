extends Node3D
## Procedural vehicle bodies: 12 original designs, one per Data.VEHICLES entry.
## build(vid, team_color) ; animate(delta, vehicle_or_null) ; aim(yaw, pitch) ; aim_gunner(yaw, pitch) ; kick(slot) ; set_team_color ; set_wreck
## Origin = ground contact point under the centre, forward = -Z. Geometry is cached per vehicle id and shared by every instance.

const MIRROR := Transform3D(Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)), Vector3.ZERO)

static var _mesh_cache := {}
static var _mat_cache := {}
static var _belt_cache := {}
static var _noise: FastNoiseLite

var vid := ""
var def := {}
var faction := ""
var team_color := Color.WHITE
## Aim nodes. Each entry {yaw:Node3D, pitch:Node3D, home:Vector3}. All guns of one seat move together.
var guns: Array = []
var gunner_guns: Array = []
var muzzles: Array[Node3D] = []
var alt_muzzle: Node3D
var gunner_muzzles: Array[Node3D] = []
var smoke_point := Vector3.ZERO

var _parts: Array = []
var _legs: Array = []
var _wings: Array = []
var _belts: Array = []
var _wheels: Array = []
var _flames: Array = []
var _spin: Array = []
var _float: Array = []
var _chain: Array = []
var _pulse: Array = []
var _loose: Array = []
var _t := 0.0
var _gait := 0.0
var _gait_amt := 0.0
var _power := 0.0
var _recoil := 0.0
var _gun_recoil := 0.0
var _wreck := false

# ------------------------------------------------------------------ mesh builder
class Builder:
	var node: MeshInstance3D
	var key := ""
	var skip := false
	var surf := {}
	var noise: FastNoiseLite
	var rng := RandomNumberGenerator.new()
	var _top := Color(0, 0, 0, 0)  # weathering that settles on upward faces; alpha = strength

	## Options: k material kind, m mirror copy across x=0, s smooth, c2 underside colour, mot mottling colour (ma amount, ms scale),
	## pos/rot(deg) placement, jit per-face brightness jitter, ao 0..1 shading by normal
	func add(p: PackedVector3Array, faces: Array, col: Color, o: Dictionary, flat_from := 1 << 30) -> void:
		if skip: return
		var t := Transform3D(Basis.from_euler(Vector3(o.get("rot", Vector3.ZERO)) * (PI / 180.0)), o.get("pos", Vector3.ZERO))
		_emit(p, faces, col, o, t, flat_from)
		if o.get("m", false): _emit(p, faces, col, o, MIRROR * t, flat_from)

	func _emit(p: PackedVector3Array, faces: Array, col: Color, o: Dictionary, t: Transform3D, flat_from: int) -> void:
		var kind: String = o.get("k", "solid")
		if not surf.has(kind): surf[kind] = {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray()}
		var s: Dictionary = surf[kind]
		var w := PackedVector3Array(); w.resize(p.size())
		var mid := Vector3.ZERO
		for i in p.size(): w[i] = t * p[i]; mid += w[i]
		mid /= p.size()
		var vol := 0.0
		for f in faces:
			for i in range(1, f.size() - 1):
				vol += (w[f[0]] - mid).dot((w[f[i]] - mid).cross(w[f[i + 1]] - mid))
		var flip := vol > 0.0
		var smooth: bool = o.get("s", false)
		var fn := PackedVector3Array(); fn.resize(faces.size())
		var vn := PackedVector3Array(); vn.resize(p.size())
		for fi in faces.size():
			var f = faces[fi]
			var n := Vector3.ZERO
			for i in range(1, f.size() - 1): n += (w[f[i + 1]] - w[f[0]]).cross(w[f[i]] - w[f[0]])
			if flip: n = -n
			if smooth and fi < flat_from:
				for i in f: vn[i] += n
			fn[fi] = n.normalized()
		var jit: float = o.get("jit", 0.05)
		var under: Color = o.get("c2", col); var mot: Color = o.get("mot", col)
		var top: Color = o.get("top", _top); var ta: float = o.get("ta", 0.75 if kind in ["solid", "metal"] else 0.0) * _top.a
		var ma: float = o.get("ma", 0.8 if o.has("mot") else 0.0); var ms: float = o.get("ms", 1.0); var ao: float = o.get("ao", 0.34)
		if kind == "glow" or kind == "tglow": ao = 0.0; jit = 0.0
		for fi in faces.size():
			var f = faces[fi]
			var j := 1.0 + rng.randf_range(-jit, jit)
			for i in range(1, f.size() - 1):
				var tri := [f[0], f[i + 1], f[i]] if flip else [f[0], f[i], f[i + 1]]
				for q in tri:
					var n: Vector3 = vn[q].normalized() if smooth and fi < flat_from else fn[fi]
					var c := col
					if under != col: c = c.lerp(under, clampf(0.25 - n.y * 1.3, 0.0, 1.0))
					if ma > 0.0: c = c.lerp(mot, clampf((noise.get_noise_3dv(w[q] * 55.0 * ms) + 0.12) * 2.4, 0.0, 1.0) * ma)
					if ta > 0.0 and n.y > 0.35: c = c.lerp(Color(top, c.a), clampf((n.y - 0.35) * 1.6, 0.0, 1.0) * clampf((noise.get_noise_3dv(w[q] * 70.0 + Vector3(90, 0, 40)) + 0.22) * 2.6, 0.0, 1.0) * ta)
					var b := j * (1.0 - ao * (0.5 - 0.5 * n.y))
					s.v.append(w[q]); s.n.append(n); s.c.append(Color(c.r * b, c.g * b, c.b * b, c.a))

	func grid(rows: Array, col: Color, o: Dictionary, wrap := false) -> void:
		if skip: return
		var n: int = rows[0].size(); var p := PackedVector3Array(); var f := []
		for r in rows: p.append_array(r)
		var rc := rows.size()
		for r in (rc if wrap else rc - 1):
			var r2 := (r + 1) % rc
			for i in n: f.append([r * n + i, r * n + (i + 1) % n, r2 * n + (i + 1) % n, r2 * n + i])
		var ff := f.size()
		if not wrap:
			var a := []; var b := []
			for i in n: a.append(n - 1 - i); b.append((rc - 1) * n + i)
			f.append(a); f.append(b)
		add(p, f, col, o, ff)

	## Box by centre. taper = Vector2 scale of the top face in x and z; shear = z offset of the top face.
	func box(c: Vector3, size: Vector3, col: Color, o := {}) -> void:
		if skip: return
		var h := size * 0.5; var tp: Vector2 = o.get("taper", Vector2.ONE); var sh: float = o.get("shear", 0.0)
		var p := PackedVector3Array([Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, -h.y, h.z), Vector3(-h.x, -h.y, h.z),
			Vector3(-h.x * tp.x, h.y, -h.z * tp.y + sh), Vector3(h.x * tp.x, h.y, -h.z * tp.y + sh), Vector3(h.x * tp.x, h.y, h.z * tp.y + sh), Vector3(-h.x * tp.x, h.y, h.z * tp.y + sh)])
		var oo := o.duplicate(); oo["pos"] = c
		add(p, [[0, 1, 2, 3], [7, 6, 5, 4], [0, 4, 5, 1], [1, 5, 6, 2], [2, 6, 7, 3], [3, 7, 4, 0]], col, oo)

	## Revolved shape: a = start, axis = direction, profile = [[distance along axis, radius], ...]. squash scales one cross axis.
	func lathe(a: Vector3, axis: Vector3, profile: Array, col: Color, o := {}) -> void:
		if skip: return
		var sides: int = o.get("sides", 10); var tw: float = o.get("twist", 0.0); var sq: float = o.get("squash", 1.0)
		var d := axis.normalized(); var u := (Vector3.UP if absf(d.y) < 0.9 else Vector3.FORWARD).cross(d).normalized(); var v := d.cross(u)
		var rows := []
		for q in profile:
			var r := PackedVector3Array()
			for i in sides:
				var an := TAU * i / sides + tw
				r.append(a + d * float(q[0]) + u * cos(an) * float(q[1]) + v * sin(an) * float(q[1]) * sq)
			rows.append(r)
		grid(rows, col, o)

	func cyl(a: Vector3, b: Vector3, r1: float, r2: float, col: Color, o := {}) -> void:
		lathe(a, b - a, [[0.0, r1], [a.distance_to(b), r2]], col, o)

	func pipe(a: Vector3, b: Vector3, r: float, wall: float, col: Color, o := {}) -> void:
		var l := a.distance_to(b)
		lathe(a, b - a, [[0.0, r], [l, r], [l, r - wall], [l - minf(l * 0.5, r * 1.6), r - wall]], col, o)

	func blob(c: Vector3, r: Vector3, col: Color, o := {}) -> void:
		if skip: return
		var sides: int = o.get("sides", 10); var rings: int = o.get("rings", 7); var rows := []
		for j in range(rings + 1):
			var a := PI * clampf(float(j) / rings, 0.002, 0.998); var row := PackedVector3Array()
			for i in sides:
				var an := TAU * i / sides; row.append(Vector3(sin(a) * cos(an) * r.x, cos(a) * r.y, sin(a) * sin(an) * r.z))
			rows.append(row)
		var oo := o.duplicate(); oo["pos"] = c
		grid(rows, col, oo)

	## Hull lofted along Z. sections = [z, half_width, half_height, centre_y, exponent(2 = ellipse, 6 = boxy), centre_x]
	func loft(sections: Array, col: Color, o := {}) -> void:
		if skip: return
		var sides: int = o.get("sides", 14); var rows := []
		for q in sections:
			var e: float = 2.0 / (q[4] if q.size() > 4 else 2.0); var cx: float = q[5] if q.size() > 5 else 0.0
			var row := PackedVector3Array()
			for i in sides:
				var a := TAU * (i + 0.5) / sides; var ca := cos(a); var sa := sin(a)
				row.append(Vector3(cx + signf(ca) * pow(absf(ca), e) * q[1], q[3] + signf(sa) * pow(absf(sa), e) * q[2], q[0]))
			rows.append(row)
		grid(rows, col, o)

	func tube(pts: Array, r1: float, r2: float, col: Color, o := {}) -> void:
		if skip: return
		var sides: int = o.get("sides", 6); var rows := []; var u := Vector3.ZERO
		for i in pts.size():
			var d: Vector3 = (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
			if u == Vector3.ZERO: u = (Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).cross(d)
			u = (u - d * u.dot(d)).normalized()
			var v := d.cross(u); var r := lerpf(r1, r2, float(i) / (pts.size() - 1)); var row := PackedVector3Array()
			for k in sides:
				var an := TAU * k / sides; row.append(pts[i] + u * cos(an) * r + v * sin(an) * r)
			rows.append(row)
		grid(rows, col, o)

	func ring(c: Vector3, axis: Vector3, big: float, small: float, col: Color, o := {}) -> void:
		if skip: return
		var seg: int = o.get("seg", 14); var sides: int = o.get("sides", 6)
		var d := axis.normalized(); var u := (Vector3.UP if absf(d.y) < 0.9 else Vector3.FORWARD).cross(d).normalized(); var v := d.cross(u); var rows := []
		for i in seg:
			var a := TAU * i / seg; var out := u * cos(a) + v * sin(a); var row := PackedVector3Array()
			for k in sides:
				var b := TAU * k / sides; row.append(c + out * (big + cos(b) * small) + d * sin(b) * small)
			rows.append(row)
		grid(rows, col, o, true)

	## Flat slab from an XZ outline, bent by lift(x) = bend * x^2
	func plate(outline: Array, thick: float, col: Color, o := {}) -> void:
		if skip: return
		var poly := PackedVector2Array(outline)
		if Geometry2D.is_polygon_clockwise(poly): poly.reverse()
		var idx := Geometry2D.triangulate_polygon(poly); var n := poly.size(); var bend: float = o.get("bend", 0.0)
		var p := PackedVector3Array(); var f := []
		for q in poly: p.append(Vector3(q.x, bend * q.x * q.x + thick * 0.5, q.y))
		for q in poly: p.append(Vector3(q.x, bend * q.x * q.x - thick * 0.5, q.y))
		for i in range(0, idx.size(), 3):
			var a := idx[i]; var b := idx[i + 1]; var c := idx[i + 2]
			if (poly[b] - poly[a]).cross(poly[c] - poly[a]) < 0.0: var s := b; b = c; c = s
			f.append([a, b, c]); f.append([n + a, n + c, n + b])
		for i in n: var k: int = (i + 1) % n; f.append([k, i, n + i, n + k])
		add(p, f, col, o)

	## Cloth panel stretched between a leading and a trailing edge (equal point counts), sagging by belly
	func sail(lead: Array, trail: Array, col: Color, o := {}) -> void:
		if skip: return
		var cols := 5; var n := lead.size(); var belly: float = o.get("belly", 0.0); var p := PackedVector3Array(); var f := []; var w := cols + 1
		for layer in 2:
			for i in n:
				for k in w:
					var t := float(k) / cols; var span := float(i) / (n - 1)
					p.append(lead[i].lerp(trail[i], t) + Vector3(0, sin(t * PI) * belly * (1.0 - 0.5 * span) + (0.012 if layer == 0 else -0.012), 0))
		var l := n * w
		for i in n - 1:
			for k in cols:
				var a: int = i * w + k
				f.append([a, a + 1, a + w + 1, a + w]); f.append([l + a, l + a + w, l + a + w + 1, l + a + 1])
			f.append([i * w, (i + 1) * w, l + (i + 1) * w, l + i * w]); f.append([i * w + cols, l + i * w + cols, l + (i + 1) * w + cols, (i + 1) * w + cols])
		for k in cols:
			f.append([k, l + k, l + k + 1, k + 1]); var e := (n - 1) * w + k; f.append([e, e + 1, l + e + 1, l + e])
		add(p, f, col, o)

	## Crystal: pointed both ends, forward reach a, rear reach b, waist radius r
	func shard(c: Vector3, dir: Vector3, a: float, b: float, r: float, col: Color, o := {}) -> void:
		var oo := {"k": "crystal", "sides": 6, "jit": 0.16, "ao": 0.25}; oo.merge(o, true)
		lathe(c - dir.normalized() * b, dir, [[0.0, 0.006], [b * 0.62, r * 0.86], [b, r], [b + a * 0.35, r * 0.72], [b + a, 0.006]], col, oo)

	func rivets(a: Vector3, b: Vector3, n: int, normal: Vector3, col: Color, r := 0.035, o := {}) -> void:
		if skip: return
		var oo := {"sides": 5, "k": "metal", "jit": 0.0}; oo.merge(o, true)
		for i in n:
			var c := a.lerp(b, float(i) / maxi(n - 1, 1)); lathe(c, normal, [[-0.01, r], [r * 0.7, r * 0.6]], col, oo)

	func rivet_ring(c: Vector3, axis: Vector3, big: float, n: int, col: Color, r := 0.03, o := {}) -> void:
		if skip: return
		var d := axis.normalized(); var u := (Vector3.UP if absf(d.y) < 0.9 else Vector3.FORWARD).cross(d).normalized(); var v := d.cross(u)
		var oo := {"sides": 5, "k": "metal", "jit": 0.0}; oo.merge(o, true)
		for i in n:
			var a := TAU * i / n; lathe(c + (u * cos(a) + v * sin(a)) * big, d, [[-0.01, r], [r * 0.7, r * 0.6]], col, oo)

	func leaf(pos: Vector3, rot: Vector3, length: float, width: float, col: Color, o := {}) -> void:
		if skip: return
		var oo := {"pos": pos, "rot": rot}; oo.merge(o)
		var p := PackedVector3Array(); var f := []; var n := 6
		for i in n + 1:
			var t := float(i) / n; var w := width * 0.5 * pow(sin(PI * pow(t, 0.75)), 0.8) + 0.004; var y := sin(t * PI * 0.8) * length * 0.16
			p.append(Vector3(-w, y + w * 0.35, -t * length)); p.append(Vector3(0, y, -t * length)); p.append(Vector3(w, y + w * 0.35, -t * length)); p.append(Vector3(0, y - 0.03, -t * length))
		for i in n:
			var a := i * 4; var b := a + 4
			f.append([a, a + 1, b + 1, b]); f.append([a + 1, a + 2, b + 2, b + 1]); f.append([a + 2, a + 3, b + 3, b + 2]); f.append([a + 3, a, b, b + 3])
		f.append([3, 2, 1, 0]); f.append([n * 4, n * 4 + 1, n * 4 + 2, n * 4 + 3])
		add(p, f, col, oo)

# ------------------------------------------------------------------ public API
func build(vehicle_id: String, team_col: Color) -> void:
	for c in get_children(): c.free()
	for a in [guns, gunner_guns, muzzles, gunner_muzzles, _parts, _legs, _wings, _belts, _wheels, _flames, _spin, _float, _chain, _pulse, _loose]: a.clear()
	alt_muzzle = null; _wreck = false
	vid = vehicle_id; def = Data.VEHICLES[vid]; faction = def.faction; team_color = team_col
	if _noise == null:
		_noise = FastNoiseLite.new(); _noise.seed = 11; _noise.frequency = 0.02; _noise.fractal_octaves = 3
	call("_" + String(def.get("chassis", vid)))
	for b in _parts: _commit(b)
	_parts.clear()
	if alt_muzzle == null and not muzzles.is_empty(): alt_muzzle = muzzles[0]
	aim(0, 0); aim_gunner(0, 0)
	animate(0.0, null)

## Set true by vehicle.gd, which calls animate() itself. Otherwise (codex, previews) the model idles on its own.
var driven := false
func _process(delta: float) -> void:
	if not driven and vid != "": animate(delta, null)

func set_team_color(col: Color) -> void:
	team_color = col
	if _wreck: return
	for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var k: String = mi.mesh.surface_get_name(i)
			if k == "team" or k == "tglow": mi.set_surface_override_material(i, _material(k, faction, col))

## Local (vehicle space) angles for the driver's guns
func aim(yaw_: float, pitch_: float) -> void:
	for g in guns: g.yaw.rotation.y = yaw_; g.pitch.rotation.x = pitch_
func aim_gunner(yaw_: float, pitch_: float) -> void:
	for g in gunner_guns: g.yaw.rotation.y = yaw_; g.pitch.rotation.x = pitch_
## slot 0 main gun, 1 alternate, 2 gunner
func kick(slot: int) -> void:
	if slot == 0: _recoil = 1.0
	elif slot == 2: _gun_recoil = 1.0

func set_wreck() -> void:
	_wreck = true
	var char_mat := _material("char", faction, Color.BLACK)
	for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		mi.material_override = char_mat
		if mi.has_meta("fx"): mi.visible = false
	for mm: MultiMeshInstance3D in find_children("*", "MultiMeshInstance3D", true, false): mm.material_override = char_mat
	var r := RandomNumberGenerator.new(); r.randomize()
	var throw := []
	for g in guns:
		if not throw.has(g.yaw): throw.append(g.yaw)
	for w in _wings:
		if w.get("root", true) and r.randf() < 0.6: throw.append(w.node)
	for f in _float: throw.append(f.node)
	for n: Node3D in throw:
		_loose.append({"node": n, "vel": Vector3(r.randf_range(-4, 4), r.randf_range(5, 10), r.randf_range(-4, 4)), "spin": Vector3(r.randf_range(-5, 5), r.randf_range(-4, 4), r.randf_range(-5, 5))})

func animate(delta: float, v = null) -> void:
	_t += delta
	if _wreck: _animate_wreck(delta); return
	var speed := 0.0; var turn := 0.0; var on := 0.35; var ratio := 0.0; var air := false
	if v != null:
		speed = v.forward_speed; turn = v.yaw_rate; on = 1.0 if v.has_driver() else 0.0
		ratio = clampf(absf(speed) / maxf(def.speed, 1.0), 0.0, 1.4); air = v.airborne()
	_power = move_toward(_power, on * (0.35 + 0.65 * minf(ratio + (0.25 if air else 0.0), 1.0)), delta * 1.6)
	_recoil = move_toward(_recoil, 0.0, delta * (2.2 if def["class"] == "heavy" else 9.0)); _gun_recoil = move_toward(_gun_recoil, 0.0, delta * 9.0)
	for g in guns: g.pitch.position = g.home + g.pitch.basis.z * _recoil * _recoil * float(g.kick)
	for g in gunner_guns: g.pitch.position = g.home + g.pitch.basis.z * _gun_recoil * float(g.kick)
	for i in _flames.size():
		var f: Dictionary = _flames[i]
		var s := _power * (0.86 + 0.14 * sin(_t * 41.0 + i * 1.9))
		f.node.visible = s > 0.04; f.node.scale = Vector3(0.6 + 0.4 * s, 0.6 + 0.4 * s, maxf(s * f.len, 0.01))
	for s in _spin: s.node.rotate_object_local(s.axis, delta * (s.idle + s.gain * _power))
	for f in _float:
		f.node.position = f.home + Vector3(0, sin(_t * f.rate + f.phase) * f.amp, 0)
	for p in _pulse: p.node.scale = Vector3.ONE * (1.0 + 0.09 * sin(_t * 3.0 + p.phase) + _recoil * 0.25)
	for w in _wings:
		var amp: float = w.amp * (0.25 + 0.75 * _power); var a: float = w.base + sin(_t * w.rate * (0.6 + 0.6 * _power) - w.phase) * amp
		if air and w.bank != 0.0: a += clampf(turn, -1.5, 1.5) * w.bank
		w.node.rotation = w.rot + Vector3(0, 0, a * w.side)
	for c in _chain:
		for i in c.nodes.size():
			var k: float = 0.12 + 0.05 * i
			c.nodes[i].rotation = Vector3(c.droop * (1.0 - 0.7 * minf(ratio, 1.0)) + sin(_t * c.rate * 0.7 - i * 0.9 + c.phase) * k * 0.5, sin(_t * c.rate - i * 0.8 + c.phase) * k + clampf(turn, -2, 2) * 0.14, 0)
	for w in _wheels: w.node.rotate_x(-(speed - turn * w.x) * delta / w.r)
	for b in _belts: _move_belt(b, (speed - turn * b.x) * delta)
	if not _legs.is_empty(): _walk(delta, speed, turn)

func _animate_wreck(delta: float) -> void:
	for l in _loose:
		if l.vel == Vector3.ZERO: continue
		l.vel.y -= 18.0 * delta
		l.node.position += l.vel * delta
		l.node.rotation += l.spin * delta
		if l.vel.y < 0.0 and to_local(l.node.global_position).y < 0.25: l.vel = Vector3.ZERO

# ------------------------------------------------------------------ part helpers
func _mount(parent: Node3D, pos := Vector3.ZERO, rot := Vector3.ZERO) -> Node3D:
	var n := Node3D.new(); n.position = pos; n.rotation_degrees = rot; parent.add_child(n)
	return n

func _part(nm: String, parent: Node3D, pos := Vector3.ZERO, rot := Vector3.ZERO) -> Builder:
	var mi := MeshInstance3D.new(); mi.position = pos; mi.rotation_degrees = rot; parent.add_child(mi)
	var b := Builder.new(); b.node = mi; b.key = vid + "/" + nm; b.noise = _noise; b.rng.seed = hash(b.key)
	b.skip = _mesh_cache.has(b.key)
	for q in _parts: if q.key == b.key: b.skip = true
	b._top = {"concord": Color(FROST, 0.85), "syndicate": Color(0.13, 0.13, 0.14, 0.55), "tidebound": Color(VERD.lightened(0.25), 0.6)}.get(faction, Color(0, 0, 0, 0))
	_parts.append(b)
	return b

func _commit(b: Builder) -> void:
	if not _mesh_cache.has(b.key):
		var mesh := ArrayMesh.new()
		for k in b.surf:
			var s: Dictionary = b.surf[k]; var arr := []; arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = s.v; arr[Mesh.ARRAY_NORMAL] = s.n; arr[Mesh.ARRAY_COLOR] = s.c
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			mesh.surface_set_name(mesh.get_surface_count() - 1, k)
		_mesh_cache[b.key] = mesh
	b.node.mesh = _mesh_cache[b.key]
	for i in b.node.mesh.get_surface_count(): b.node.set_surface_override_material(i, _material(b.node.mesh.surface_get_name(i), faction, team_color))
	if b.node.has_meta("fx"): b.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _gun(list: Array, yaw_node: Node3D, pitch_node: Node3D, recoil: float) -> void:
	list.append({"yaw": yaw_node, "pitch": pitch_node, "home": pitch_node.position, "kick": recoil})

func _flame(parent: Node3D, pos: Vector3, dir_rot: Vector3, r: float, length: float, col: Color) -> void:
	var b := _part("flame%d" % _flames.size(), parent, pos, dir_rot)
	b.node.set_meta("fx", true)
	b.lathe(Vector3.ZERO, Vector3.BACK, [[0.0, r * 0.7], [0.12, r], [0.45, r * 0.62], [1.0, 0.01]], Color(col, 0.55), {"k": "flame", "sides": 8, "s": true, "ao": 0.0, "jit": 0.0})
	b.lathe(Vector3.ZERO, Vector3.BACK, [[0.0, r * 0.4], [0.1, r * 0.5], [0.6, 0.01]], Color(1, 1, 1, 0.7), {"k": "flame", "sides": 6, "s": true, "ao": 0.0, "jit": 0.0})
	_flames.append({"node": b.node, "len": length})

func _wing(node: Node3D, side: float, base: float, amp: float, rate: float, phase: float, root := true, bank := 0.12) -> void:
	_wings.append({"node": node, "side": side, "base": base, "amp": amp, "rate": rate, "phase": phase, "rot": node.rotation, "root": root, "bank": bank})

func _floater(node: Node3D, amp: float, rate: float, phase: float) -> void:
	_float.append({"node": node, "home": node.position, "amp": amp, "rate": rate, "phase": phase})

## Continuous track: links ride a smoothed closed loop of (z, y) points
func _belt(x: float, width: float, loop: Array, links: int, col: Color) -> void:
	var key := "%s/belt" % vid
	if not _belt_cache.has(key):
		var pts := PackedVector2Array(); var n := loop.size()
		for i in n:
			for s in 12: pts.append(loop[i].cubic_interpolate(loop[(i + 1) % n], loop[(i - 1 + n) % n], loop[(i + 2) % n], s / 12.0))
		var len_ := PackedFloat32Array([0.0]); var total := 0.0
		for i in pts.size(): total += pts[i].distance_to(pts[(i + 1) % pts.size()]); len_.append(total)
		var frames: Array[Transform3D] = []; var seg := 0; var count := links * 8; var mid := Vector2.ZERO
		for q in pts: mid += q / pts.size()
		for i in count:
			var d := total * i / count
			while seg < pts.size() - 1 and len_[seg + 1] < d: seg += 1
			var a := pts[seg]; var b := pts[(seg + 1) % pts.size()]
			var q := a.lerp(b, (d - len_[seg]) / maxf(len_[seg + 1] - len_[seg], 0.0001)); var t := (b - a).normalized()
			var up := Vector3(0, -t.x, t.y)
			if up.dot(Vector3(0, q.y - mid.y, q.x - mid.x)) < 0.0: up = -up
			var fwd := Vector3(0, t.y, t.x)
			frames.append(Transform3D(Basis(up.cross(fwd), up, fwd).orthonormalized(), Vector3(0, q.y, q.x)))
		var lb := Builder.new(); lb.noise = _noise; lb.key = key; var sp := total / links
		lb.box(Vector3(0, 0, 0), Vector3(width, 0.07, sp * 0.86), col, {"k": "metal"})
		lb.box(Vector3(0, 0.055, 0), Vector3(width * 0.96, 0.06, sp * 0.3), col.lightened(0.12), {"k": "metal"})
		var holder := MeshInstance3D.new(); lb.node = holder; _commit(lb); holder.free()
		_belt_cache[key] = {"frames": frames, "mesh": _mesh_cache[key], "spacing": sp}
	var bc: Dictionary = _belt_cache[key]
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = bc.mesh; mm.instance_count = links
	var node := MultiMeshInstance3D.new(); node.multimesh = mm; node.position.x = x; node.material_override = _material("metal", faction, team_color); add_child(node)
	var belt := {"mm": mm, "x": x, "frames": bc.frames, "step": bc.spacing / 8.0, "offset": 0.0, "last": -1, "links": links}
	_belts.append(belt); _move_belt(belt, 0.0)

func _move_belt(b: Dictionary, dist: float) -> void:
	b.offset = fposmod(b.offset + dist, b.step * b.frames.size())
	var k := int(b.offset / b.step)
	if k == b.last: return
	b.last = k
	for i in b.links: b.mm.set_instance_transform(i, b.frames[(i * 8 + k) % b.frames.size()])

func _wheel(nm: String, pos: Vector3, r: float) -> Builder:
	var b := _part(nm, self, pos); _wheels.append({"node": b.node, "x": pos.x, "r": r})
	return b

## Four-legged gait with two-bone legs. Feet stay planted while the body travels over them.
func _walk(delta: float, speed: float, turn: float) -> void:
	var move := absf(speed) + absf(turn) * 1.8
	_gait_amt = move_toward(_gait_amt, clampf(move / 2.0, 0.0, 1.0), delta * 2.5)
	_gait = fposmod(_gait + (speed + (0.0 if absf(speed) > 0.5 else absf(turn) * 1.8)) * delta / 3.4, 1.0)
	for l in _legs:
		var ph := fposmod(_gait + l.phase, 1.0); var reach := clampf(move * 0.12, 0.25, 0.75) * _gait_amt
		var z := 0.0; var lift := 0.0
		if ph < 0.68: z = lerpf(-reach, reach, ph / 0.68)
		else:
			var s := (ph - 0.68) / 0.32; z = lerpf(reach, -reach, smoothstep(0.0, 1.0, s)); lift = sin(s * PI) * 0.5 * _gait_amt
		if absf(speed) <= 0.5: z *= signf(l.hip.position.x) * signf(turn)
		var down: float = l.hip.position.y - lift; var d := clampf(sqrt(down * down + z * z), 0.5, l.a + l.b - 0.02)
		var base := atan2(-z, down)
		var hip_in := acos(clampf((l.a * l.a + d * d - l.b * l.b) / (2.0 * l.a * d), -1.0, 1.0))
		var knee_in := acos(clampf((l.a * l.a + l.b * l.b - d * d) / (2.0 * l.a * l.b), -1.0, 1.0))
		l.hip.rotation.x = base * -1.0 + hip_in * l.bend; l.knee.rotation.x = (knee_in - PI) * l.bend
		l.foot.rotation.x = -(l.hip.rotation.x + l.knee.rotation.x)

# ------------------------------------------------------------------ materials
static func _detail_texture(fac: String) -> ImageTexture:
	var key := "tex/" + fac
	if _mat_cache.has(key): return _mat_cache[key]
	var img := Image.create(128, 128, true, Image.FORMAT_RGB8)
	var n := FastNoiseLite.new(); n.seed = hash(fac); n.fractal_octaves = 4; n.frequency = 0.035
	for y in 128:
		for x in 128:
			# seamless by folding the noise on a torus
			var ax := TAU * x / 128.0; var ay := TAU * y / 128.0; var v := 1.0
			var p := Vector3(cos(ax) * 20.0, sin(ax) * 20.0 + cos(ay) * 20.0, sin(ay) * 20.0)
			match fac:
				"concord":
					p = Vector3(cos(ax) * 34.0, sin(ax) * 34.0 + cos(ay) * 6.0, sin(ay) * 6.0)
					var f := absf(n.get_noise_3dv(p * 1.6)); v = 0.62 + 0.42 * smoothstep(0.0, 0.16, f) + n.get_noise_3dv(p * 5.0) * 0.12
				"syndicate":
					v = 0.92 + n.get_noise_3dv(p * 1.5) * 0.28
					var gx := x % 64; var gy := (y + (32 if x >= 64 else 0)) % 64
					if gx < 2 or gy < 2: v *= 0.6
					elif gx == 2 or gy == 2: v *= 1.12
					if Vector2(gx % 16 - 8, gy - 6).length() < 1.7 or Vector2(gx - 6, gy % 16 - 8).length() < 1.7: v *= 1.22
				"tidebound":
					v = 0.86 + n.get_noise_3dv(p * 2.0) * 0.35
					if y % 64 < 2: v *= 0.7
				_:
					v = 0.94 + n.get_noise_3dv(p) * 0.12
			v = clampf(v, 0.0, 1.0); img.set_pixel(x, y, Color(v, v, v))
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img); _mat_cache[key] = t
	return t

static func _material(kind: String, fac: String, team_col: Color) -> Material:
	var key := kind + "/" + fac
	if kind == "team" or kind == "tglow": key += team_col.to_html()
	if _mat_cache.has(key): return _mat_cache[key]
	if kind == "crystal":
		var sh := Shader.new()
		sh.code = "shader_type spatial;\nvarying vec3 vc;\nvarying vec3 lp;\nvoid vertex(){ vc = pow(COLOR.rgb, vec3(2.2)); lp = VERTEX; }\nvoid fragment(){ float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2); float band = 0.5 + 0.5 * sin(lp.y * 7.0 + lp.z * 3.0 + lp.x * 4.0); float core = smoothstep(0.55, 1.0, dot(NORMAL, VIEW)) * band; ALBEDO = vc * (0.5 + 0.25 * band); ROUGHNESS = 0.14; METALLIC = 0.3; SPECULAR = 0.75; EMISSION = vec3(0.16, 0.09, 0.42) * core * 0.16 + vec3(0.42, 0.48, 0.66) * f * 0.32; }"
		var s := ShaderMaterial.new(); s.shader = sh; _mat_cache[key] = s
		return s
	var m := StandardMaterial3D.new(); m.vertex_color_use_as_albedo = true; m.vertex_color_is_srgb = true; m.roughness = 0.85
	match kind:
		"glow": m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.albedo_color = Color(1.35, 1.35, 1.35)
		"tglow": m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.albedo_color = Color(team_col.r * 0.95, team_col.g * 0.95, team_col.b * 0.95)
		"flame":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			m.cull_mode = BaseMaterial3D.CULL_DISABLED; m.albedo_color = Color(1.5, 1.5, 1.5)
		"glass":
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.cull_mode = BaseMaterial3D.CULL_DISABLED; m.roughness = 0.12; m.metallic_specular = 0.8
			m.albedo_color = Color(1, 1, 1, 0.62)
		"membrane":
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.cull_mode = BaseMaterial3D.CULL_DISABLED; m.roughness = 0.6; m.albedo_color = Color(1, 1, 1, 0.86)
			m.backlight_enabled = true; m.backlight = Color(0.2, 0.22, 0.24)
		"char": m.vertex_color_use_as_albedo = false; m.albedo_color = Color(0.075, 0.065, 0.06); m.roughness = 1.0; m.albedo_texture = _detail_texture(fac); m.uv1_triplanar = true
		_:
			m.albedo_texture = _detail_texture(fac); m.uv1_triplanar = true; m.uv1_scale = Vector3.ONE * (0.55 if fac == "syndicate" else 0.8)
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			if kind == "metal": m.metallic = 0.45; m.roughness = 0.42
			if kind == "team": m.albedo_color = team_col
	if Data.Races.RACES.has(fac) and kind not in ["glow", "tglow", "flame", "team", "char"]: # races that share a hull repaint it in their own colour
		var paint: Color = Data.FACTIONS[fac].color; var a := m.albedo_color.a; m.albedo_color = Color.WHITE.lerp(paint.lightened(0.25), 0.72) * 1.35; m.albedo_color.a = a
	_mat_cache[key] = m
	return m

# ------------------------------------------------------------------ Verdant Concord
const BARK := Color("45464a"); const BARK_D := Color("212326"); const WOOD := Color("74736f"); const HUSK := Color("4f5455")
const MOSS := Color("2f3335"); const LEAF := Color("46514f"); const LEAF_D := Color("2f3837"); const AMBER := Color("f0a65a"); const FROST := Color("a9b6bf")

## A split seed pod: rider sits in the husk, a row of glowing seeds underneath keeps it off the ground.
func _con_skipper() -> void:
	var b := _part("body", self)
	b.loft([[-1.72, 0.03, 0.03, 1.02], [-1.45, 0.17, 0.15, 0.93], [-1.0, 0.36, 0.29, 0.8], [-0.4, 0.48, 0.36, 0.72], [0.3, 0.5, 0.37, 0.7], [0.9, 0.38, 0.31, 0.76], [1.3, 0.2, 0.19, 0.9], [1.55, 0.05, 0.06, 1.06]],
		LEAF_D, {"s": true, "sides": 14, "c2": BARK_D, "mot": Color("5b6264"), "ma": 0.6})
	# peeled husk halves
	for sx in [-1.0, 1.0]:
		b.loft([[-1.3, 0.02, 0.05, 0.98, 2.0, 0.24 * sx], [-0.85, 0.06, 0.22, 1.0, 2.0, 0.47 * sx], [-0.1, 0.07, 0.32, 0.98, 2.0, 0.63 * sx], [0.6, 0.06, 0.26, 1.02, 2.0, 0.55 * sx], [1.25, 0.02, 0.05, 1.1, 2.0, 0.26 * sx]],
			HUSK, {"s": true, "sides": 10, "mot": MOSS, "ma": 0.5})
		b.loft([[-0.95, 0.02, 0.02, 1.16, 2.0, 0.47 * sx], [-0.1, 0.035, 0.05, 1.28, 2.0, 0.66 * sx], [0.85, 0.02, 0.02, 1.22, 2.0, 0.49 * sx]], Color.WHITE, {"k": "team", "sides": 6})
	b.blob(Vector3(0, 1.0, 0.12), Vector3(0.36, 0.16, 0.62), BARK_D, {"s": true})
	b.loft([[0.32, 0.22, 0.07, 1.14], [0.52, 0.27, 0.3, 1.28], [0.66, 0.2, 0.26, 1.24]], WOOD, {"s": true, "sides": 10})
	b.blob(Vector3(0, 1.12, -0.62), Vector3(0.33, 0.3, 0.34), Color("59666c"), {"k": "glass", "s": true, "sides": 10})
	b.tube([Vector3(-0.3, 1.2, -0.28), Vector3(0, 1.24, -0.38), Vector3(0.3, 1.2, -0.28)], 0.03, 0.03, WOOD)
	for i in 5: # keel seeds
		var z := -0.95 + i * 0.47; b.blob(Vector3(0, 0.36 + absf(i - 2) * 0.05, z), Vector3(0.1, 0.09, 0.12), AMBER, {"k": "glow", "s": true, "sides": 8, "rings": 5})
		b.ring(Vector3(0, 0.42 + absf(i - 2) * 0.05, z), Vector3.UP, 0.18, 0.035, BARK, {"seg": 10, "sides": 5})
	# stern tendril and leaves
	b.tube([Vector3(0, 1.0, 1.45), Vector3(0, 1.2, 1.72), Vector3(0, 1.45, 1.78), Vector3(0, 1.58, 1.62), Vector3(0, 1.5, 1.47), Vector3(0, 1.4, 1.54)], 0.055, 0.02, LEAF_D)
	b.leaf(Vector3(0.12, 0.98, 1.2), Vector3(14, -140, 12), 0.85, 0.42, LEAF, {"m": true})
	b.leaf(Vector3(0.2, 0.8, 1.15), Vector3(-8, -118, 0), 0.6, 0.3, LEAF_D, {"m": true})
	b.cyl(Vector3(0.21, 0.9, -1.36), Vector3(0.24, 0.9, -1.48), 0.05, 0.04, AMBER, {"k": "glow", "m": true, "sides": 8})
	var y := _mount(self, Vector3(0, 0.55, -1.15)); var g := _part("gun", y)
	g.blob(Vector3.ZERO, Vector3(0.13, 0.13, 0.2), BARK, {"s": true, "sides": 8, "rings": 5})
	g.pipe(Vector3(0, 0, -0.1), Vector3(0, 0, -0.85), 0.06, 0.025, WOOD, {"sides": 7})
	for i in 3: g.ring(Vector3(0, 0, -0.3 - i * 0.2), Vector3.FORWARD, 0.062, 0.022, BARK_D, {"seg": 8, "sides": 4})
	g.blob(Vector3(0, 0.12, 0.02), Vector3(0.07, 0.09, 0.12), AMBER, {"k": "glow", "sides": 6, "rings": 4})
	_gun(guns, y, g.node, 0.12); muzzles.append(_mount(g.node, Vector3(0, 0, -0.9)))
	_flame(self, Vector3(0, 0.8, 1.38), Vector3(-12, 0, 0), 0.13, 0.9, AMBER)
	smoke_point = Vector3(0, 1.0, 0.9)

func _on_shell(c: Vector3, r: Vector3, az: float, el: float) -> Transform3D:
	var p := Vector3(cos(el) * sin(az) * r.x, sin(el) * r.y, -cos(el) * cos(az) * r.z); var n := Vector3(p.x / (r.x * r.x), p.y / (r.y * r.y), p.z / (r.z * r.z)).normalized()
	var side := Vector3.UP.cross(n).normalized() if absf(n.y) < 0.99 else Vector3.RIGHT
	return Transform3D(Basis(side, n, side.cross(n)), c + p)

## A walking hill: bark scutes over a root-legged frame with a hollow log gun on top.
func _con_tortoise() -> void:
	var b := _part("body", self); var c := Vector3(0, 1.62, 0.1); var r := Vector3(1.95, 1.3, 2.65)
	b.blob(c, r * 0.97, BARK_D, {"s": true, "sides": 18, "rings": 10, "mot": MOSS, "ma": 0.7})
	b.loft([[-2.4, 1.2, 0.2, 1.35, 3.0], [-1.6, 1.75, 0.34, 1.3, 3.0], [1.7, 1.75, 0.34, 1.3, 3.0], [2.5, 1.2, 0.2, 1.38, 3.0]], BARK, {"sides": 14, "c2": BARK_D})
	if not b.skip:
		var rows := [[0.12, 14, 0.44, 0.0], [0.5, 11, 0.5, 0.3], [0.92, 7, 0.56, 0.0]]
		for q in rows:
			for i in q[1]:
				var az: float = TAU * (i + q[3]) / q[1]; var t := _on_shell(c, r, az, q[0]); var col := BARK.lerp(WOOD, b.rng.randf() * 0.4).lerp(BARK_D, b.rng.randf() * 0.5)
				var e := t.basis.get_euler() * (180.0 / PI)
				b.lathe(Vector3.ZERO, Vector3.UP, [[-0.1, q[2] * 1.02], [0.09, q[2] * 0.92], [0.17, q[2] * 0.62], [0.2, q[2] * 0.3]], col, {"sides": 6, "pos": t.origin, "rot": e, "jit": 0.1, "ao": 0.45})
	for i in 5: # marginal root ropes
		b.tube([Vector3(1.55, 1.0 - 0.04 * i, -1.9 + i * 0.9), Vector3(1.95, 1.02, -1.55 + i * 0.9), Vector3(1.8, 1.2, -1.1 + i * 0.9)], 0.13, 0.07, WOOD.darkened(0.25), {"m": true})
	# head: a blunt burl with an amber viewing band
	b.loft([[-2.3, 0.62, 0.42, 1.42, 2.5], [-2.8, 0.66, 0.46, 1.42, 2.6], [-3.2, 0.52, 0.36, 1.36, 2.6], [-3.42, 0.3, 0.2, 1.3, 2.4]], BARK, {"s": true, "sides": 14, "mot": BARK_D, "ma": 0.6})
	b.box(Vector3(0, 1.5, -3.2), Vector3(0.94, 0.16, 0.36), Color("0c0e10")); b.box(Vector3(0, 1.5, -3.36), Vector3(0.62, 0.035, 0.06), AMBER, {"k": "glow"})
	b.box(Vector3(0.52, 1.3, -2.95), Vector3(0.34, 0.62, 0.85), WOOD, {"m": true, "rot": Vector3(0, 24, 0), "taper": Vector2(0.7, 0.8)})
	b.loft([[-2.5, 0.72, 0.13, 1.76, 2.4], [-3.05, 0.64, 0.12, 1.7, 2.4], [-3.4, 0.36, 0.08, 1.6, 2.4]], WOOD, {"sides": 12, "mot": MOSS})
	for i in 3: # oilcloth rolls and dead branches lashed to the flanks
		b.cyl(Vector3(1.6, 2.02, -0.55 + i * 0.62), Vector3(1.6, 2.02, -0.02 + i * 0.62), 0.17, 0.17, LEAF, {"m": true, "sides": 9})
		b.tube([Vector3(1.05, 2.35, 1.5 + i * 0.22), Vector3(1.4, 2.75 + i * 0.12, 1.8 + i * 0.2), Vector3(1.45 + i * 0.1, 3.1 + i * 0.16, 1.75 + i * 0.35)], 0.045, 0.012, BARK_D, {"m": true, "sides": 5})
		for sx in [-1.0, 1.0]: b.box(Vector3(1.86 * sx, 1.5, 0.1), Vector3(0.07, 0.5, 1.25), Color.WHITE, {"k": "team", "rot": Vector3(0, 0, 14 * sx)})
	b.cyl(Vector3(0, 2.72, 0.0), Vector3(0, 2.98, 0.0), 0.95, 0.82, BARK, {"sides": 12})
	# turret
	var y := _mount(self, Vector3(0, 2.98, 0.0)); var tb := _part("turret", y)
	tb.lathe(Vector3.ZERO, Vector3.UP, [[0.0, 0.8], [0.2, 0.86], [0.42, 0.7], [0.52, 0.45]], BARK, {"sides": 12, "s": true, "mot": MOSS, "ma": 0.7})
	tb.box(Vector3(0.44, 0.34, -0.32), Vector3(0.2, 0.46, 0.8), WOOD, {"m": true, "taper": Vector2(0.7, 0.8)})
	tb.ring(Vector3(0, 0.12, 0), Vector3.UP, 0.87, 0.06, Color.WHITE, {"k": "team", "seg": 14})
	var g := _part("gun", y, Vector3(0, 0.36, -0.4))
	g.lathe(Vector3(0, 0, 0.55), Vector3.FORWARD, [[0.0, 0.2], [0.15, 0.34], [0.9, 0.3], [1.0, 0.36], [1.12, 0.29], [2.0, 0.25], [2.12, 0.32], [2.75, 0.29], [2.75, 0.19], [2.2, 0.17]], BARK, {"sides": 11, "mot": BARK_D, "ma": 0.6})
	g.cyl(Vector3(0, 0, -1.8), Vector3(0, 0, -1.86), 0.17, 0.17, Color("3a1c10"), {"k": "glow"})
	for i in 3: g.box(Vector3(0, 0.3, 0.1 - i * 0.42), Vector3(0.16, 0.09, 0.26), BARK_D)
	g.tube([Vector3(0.25, 0.1, 0.3), Vector3(0.34, -0.06, -0.3), Vector3(0.3, 0.1, -0.9), Vector3(0.26, 0.16, -1.5)], 0.06, 0.03, LEAF_D, {"m": true, "sides": 5})
	_gun(guns, y, g.node, 0.7); muzzles.append(_mount(g.node, Vector3(0, 0, -2.3)))
	# gunner blossom
	var gy := _mount(self, Vector3(0, 2.72, 1.5)); var gb := _part("gunner", gy)
	gb.cyl(Vector3(0, -0.3, 0), Vector3(0, 0.12, 0), 0.34, 0.4, LEAF_D, {"sides": 9})
	for i in 6: gb.leaf(Vector3(0, 0.05, 0), Vector3(48, 30 + i * 60, 0), 0.62, 0.44, HUSK if i % 2 == 0 else BARK)
	var gg := _part("gungun", gy, Vector3(0, 0.42, 0))
	_twig_gun(gg); _gun(gunner_guns, gy, gg.node, 0.1); gunner_muzzles.append(_mount(gg.node, Vector3(0, 0, -1.0)))
	for i in 4: # legs
		var sx := -1.0 if i % 2 == 0 else 1.0; var front := i < 2
		var hip := _mount(self, Vector3(1.5 * sx, 1.55, -1.65 if front else 1.75)); var th := _part("thigh", hip)
		th.lathe(Vector3(0, 0.22, 0), Vector3.DOWN, [[0.0, 0.25], [0.15, 0.48], [0.6, 0.44], [1.1, 0.33]], BARK, {"sides": 9, "s": true, "mot": MOSS, "ma": 0.6})
		th.tube([Vector3(0.36, 0.1, 0.1), Vector3(0.44, -0.4, -0.12), Vector3(0.28, -0.85, 0.12)], 0.09, 0.05, WOOD.darkened(0.2), {"m": true, "sides": 5})
		var knee := _mount(hip, Vector3(0, -0.88, 0)); var shn := _part("shin", knee)
		shn.blob(Vector3.ZERO, Vector3(0.38, 0.34, 0.38), WOOD.darkened(0.15), {"sides": 9, "rings": 5})
		shn.lathe(Vector3.ZERO, Vector3.DOWN, [[0.0, 0.3], [0.45, 0.3], [0.85, 0.42]], BARK, {"sides": 9, "s": true, "mot": BARK_D, "ma": 0.6})
		var foot := _mount(knee, Vector3(0, -0.9, 0)); var ft := _part("foot", foot)
		ft.lathe(Vector3(0, 0.0, 0), Vector3.UP, [[0.0, 0.58], [0.12, 0.56], [0.32, 0.36]], BARK_D, {"sides": 9})
		ft.box(Vector3(0, 0.16, -0.42), Vector3(0.62, 0.24, 0.34), WOOD, {"taper": Vector2(0.75, 0.5), "shear": 0.08}); ft.box(Vector3(0, 0.16, 0.42), Vector3(0.62, 0.24, 0.34), WOOD, {"taper": Vector2(0.75, 0.5), "shear": -0.08}); ft.ring(Vector3(0, 0.3, 0), Vector3.UP, 0.38, 0.05, BARK_D, {"seg": 10, "sides": 4})
		_legs.append({"hip": hip, "knee": knee, "foot": foot, "a": 0.88, "b": 0.9, "bend": 1.0 if front else -1.0, "phase": [0.0, 0.5, 0.75, 0.25][i]})
	smoke_point = Vector3(0, 2.6, 1.0)

func _twig_gun(g: Builder) -> void:
	g.blob(Vector3.ZERO, Vector3(0.14, 0.14, 0.24), BARK, {"s": true, "sides": 8, "rings": 5})
	g.pipe(Vector3(0.09, 0, -0.1), Vector3(0.09, 0, -0.95), 0.055, 0.022, WOOD, {"sides": 7, "m": true})
	g.box(Vector3(0, 0, -0.55), Vector3(0.24, 0.06, 0.09), BARK_D); g.box(Vector3(0, 0, -0.8), Vector3(0.24, 0.06, 0.07), BARK_D)
	g.blob(Vector3(0, 0.15, 0.02), Vector3(0.08, 0.1, 0.13), AMBER, {"k": "glow", "sides": 6, "rings": 4})

## Twin maple seeds with papery veined wings.
func _con_samara() -> void:
	var b := _part("body", self)
	b.blob(Vector3(0.44, 0.92, 0.1), Vector3(0.52, 0.44, 1.35), HUSK, {"m": true, "s": true, "sides": 12, "rings": 9, "c2": BARK, "mot": MOSS, "ma": 0.45})
	b.loft([[-2.0, 0.05, 0.05, 0.86], [-1.6, 0.25, 0.2, 0.9], [-1.0, 0.44, 0.34, 0.98], [-0.2, 0.42, 0.36, 1.02], [0.7, 0.26, 0.26, 1.0], [1.5, 0.12, 0.12, 1.05], [2.3, 0.03, 0.04, 1.3]], BARK, {"s": true, "sides": 12, "mot": BARK_D, "ma": 0.5})
	b.blob(Vector3(0, 1.2, -0.75), Vector3(0.33, 0.3, 0.7), Color("59666c"), {"k": "glass", "s": true, "sides": 12})
	b.blob(Vector3(0, 1.12, -0.6), Vector3(0.24, 0.16, 0.45), BARK_D, {"s": true})
	for i in 3: b.ring(Vector3(0, 1.17, -1.15 + i * 0.4), Vector3.FORWARD, 0.31 + 0.03 * i, 0.025, WOOD, {"seg": 12, "sides": 4})
	for i in 3: b.ring(Vector3(0.44, 0.92, -0.45 + i * 0.55), Vector3.FORWARD, [0.45, 0.48, 0.4][i], 0.05, Color.WHITE if i == 1 else WOOD, {"m": true, "seg": 12, "sides": 5, "k": "team" if i == 1 else "solid"})
	b.leaf(Vector3(0.05, 1.18, 1.7), Vector3(32, -150, 20), 1.0, 0.46, LEAF, {"m": true}); b.leaf(Vector3(0, 1.3, 1.9), Vector3(68, 180, 0), 0.85, 0.42, LEAF_D)
	for q in [[0.0, -1.3], [0.55, 0.95], [-0.55, 0.95]]:
		b.tube([Vector3(q[0] * 0.7, 0.62, q[1]), Vector3(q[0] * 1.15, 0.32, q[1] + 0.12), Vector3(q[0] * 1.25, 0.04, q[1] - 0.05)], 0.07, 0.05, BARK_D); b.blob(Vector3(q[0] * 1.25, 0.05, q[1] - 0.05), Vector3(0.16, 0.05, 0.2), WOOD, {"sides": 7, "rings": 4})
	for i in 4: b.blob(Vector3(0.13 * (1 if i % 2 == 0 else -1), 0.55, -0.35 + 0.28 * i), Vector3(0.14, 0.17, 0.18), Color("393c3f"), {"sides": 7, "rings": 5, "s": true})
	for sx in [-1.0, 1.0]:
		var w := _part("wing" + ("L" if sx < 0 else "R"), self, Vector3(0.62 * sx, 1.02, 0.0))
		var le := []; var te := []
		for q in [Vector2(0, -0.5), Vector2(0.7, -0.9), Vector2(1.6, -0.94), Vector2(2.35, -0.6), Vector2(2.75, 0.0), Vector2(2.87, 0.5)]: le.append(Vector3(q.x * sx, 0.05 * q.x * q.x, q.y))
		for q in [Vector2(0, 0.45), Vector2(0.55, 1.05), Vector2(1.2, 1.6), Vector2(1.9, 1.72), Vector2(2.5, 1.45), Vector2(2.86, 0.8)]: te.append(Vector3(q.x * sx, 0.05 * q.x * q.x, q.y))
		w.sail(le, te, Color("5d6664"), {"k": "membrane", "belly": 0.1, "s": true, "mot": Color("33393a"), "ma": 0.8, "ms": 1.3})
		var lead := []
		for q in [Vector2(0, -0.45), Vector2(0.7, -0.9), Vector2(1.6, -0.94), Vector2(2.35, -0.6), Vector2(2.8, 0.1)]: lead.append(Vector3(q.x * sx, 0.05 * q.x * q.x + 0.02, q.y))
		w.tube(lead, 0.13, 0.04, HUSK, {"s": true, "sides": 7})
		for i in 6:
			var e: Vector2 = [Vector2(2.75, 0.5), Vector2(2.65, 1.1), Vector2(2.3, 1.55), Vector2(1.75, 1.7), Vector2(1.2, 1.5), Vector2(0.7, 1.15)][i]; var s := Vector2(0.15 + (5 - i) * 0.16, -0.5 - (5 - i) * 0.05); var m := s.lerp(e, 0.55) + Vector2(0.12, -0.2); var pts := []
			for q in [s, m, e]: pts.append(Vector3(q.x * sx, 0.05 * q.x * q.x + 0.015, q.y))
			w.tube(pts, 0.04, 0.012, BARK, {"sides": 4})
		w.plate([Vector2(1.75 * sx, -0.7), Vector2(2.2 * sx, -0.5), Vector2(1.75 * sx, 0.9), Vector2(1.3 * sx, 0.8)], 0.05, Color.WHITE, {"k": "team", "bend": 0.05, "pos": Vector3(0, 0.1, 0)})
		_wing(w.node, sx, 0.13, 0.13, 7.0, 0.0)
		var gy := _mount(self, Vector3(0.44 * sx, 0.6, -0.9)); var g := _part("gun", gy)
		g.pipe(Vector3.ZERO, Vector3(0, 0, -0.8), 0.06, 0.025, WOOD, {"sides": 7}); g.blob(Vector3.ZERO, Vector3(0.11, 0.11, 0.2), BARK, {"sides": 7, "rings": 5}); g.ring(Vector3(0, 0, -0.6), Vector3.FORWARD, 0.062, 0.025, AMBER, {"k": "glow", "seg": 8, "sides": 4})
		_gun(guns, gy, g.node, 0.1); muzzles.append(_mount(g.node, Vector3(0, 0, -0.85)))
		b.lathe(Vector3(0.44 * sx, 0.93, 1.2), Vector3.BACK, [[0.0, 0.26], [0.3, 0.24], [0.3, 0.17], [0.1, 0.15]], BARK_D, {"sides": 9})
		_flame(self, Vector3(0.44 * sx, 0.93, 1.42), Vector3.ZERO, 0.19, 1.5, AMBER)
	alt_muzzle = _mount(self, Vector3(0, 0.4, 0.0)); smoke_point = Vector3(0.3, 1.1, 0.8)

# ------------------------------------------------------------------ Ferrum Syndicate
const IRON := Color("565c64"); const IRON_D := Color("24272b"); const RUST := Color("4e4643"); const HAZ := Color("626970"); const MARK := Color("a84e2c"); const LAMP := Color("ffe2b0"); const SLAG := Color("ff6a22"); const STEEL := Color("8a9199"); const YEL := Color("787a78")

func _stripes(b: Builder, a: Vector3, e: Vector3, n: int, size: Vector3) -> void:
	for i in n: b.box(a.lerp(e, (i + 0.5) / n), Vector3(a.distance_to(e) / n * 1.001 if absf(e.x - a.x) > 0.1 else size.x, size.y, size.z if absf(e.x - a.x) > 0.1 else a.distance_to(e) / n * 1.001), MARK if i % 2 == 0 else IRON_D, {"jit": 0.08, "mot": IRON_D, "ma": 0.7, "ms": 3.0})

func _riveter_gun(g: Builder, l := 0.95) -> void:
	g.box(Vector3(0, 0, 0.06), Vector3(0.24, 0.24, 0.46), IRON, {"k": "metal"})
	g.pipe(Vector3(0, 0.02, -0.15), Vector3(0, 0.02, -l), 0.07, 0.03, STEEL, {"k": "metal", "sides": 8})
	for i in 4: g.cyl(Vector3(0, 0.02, -0.25 - i * 0.1), Vector3(0, 0.02, -0.29 - i * 0.1), 0.11, 0.11, IRON_D, {"k": "metal", "sides": 8})
	g.cyl(Vector3(0.12, 0.0, 0.05), Vector3(0.24, 0.0, 0.05), 0.15, 0.15, IRON_D, {"sides": 9}); g.box(Vector3(0, 0.13, 0.08), Vector3(0.1, 0.03, 0.3), MARK)

## An ore tub on treads, still half full.
func _fer_cart() -> void:
	var loop := [Vector2(-1.72, 0.52), Vector2(-1.45, 0.2), Vector2(-0.95, 0.05), Vector2(0.0, 0.04), Vector2(0.95, 0.05), Vector2(1.45, 0.2), Vector2(1.72, 0.52), Vector2(1.45, 0.8), Vector2(0.6, 0.82), Vector2(-0.6, 0.82), Vector2(-1.45, 0.8)]
	var b := _part("body", self)
	for sx in [-1.0, 1.0]:
		_belt(0.86 * sx, 0.44, loop, 26, IRON_D)
		for i in 5:
			var w := _wheel("wheel", Vector3(0.86 * sx, 0.3 if i > 0 and i < 4 else 0.5, -1.36 + i * 0.68), 0.25)
			w.cyl(Vector3(-0.17, 0, 0), Vector3(0.17, 0, 0), 0.25, 0.25, RUST, {"sides": 10}); w.cyl(Vector3(-0.2, 0, 0), Vector3(0.2, 0, 0), 0.1, 0.1, STEEL, {"k": "metal", "sides": 6})
			for k in 5: w.box(Vector3(0, cos(TAU * k / 5) * 0.17, sin(TAU * k / 5) * 0.17), Vector3(0.37, 0.05, 0.05), IRON_D)
	b.box(Vector3(0, 0.55, 0), Vector3(1.24, 0.42, 3.0), IRON_D, {"k": "metal"})
	b.box(Vector3(0.87, 0.94, -0.1), Vector3(0.52, 0.06, 3.0), IRON, {"m": true, "k": "metal"})
	# ore tub, wider at the lip
	b.box(Vector3(0, 1.05, 0.85), Vector3(1.0, 0.72, 1.2), HAZ, {"taper": Vector2(1.5, 1.28), "mot": RUST, "ma": 0.8})
	for sx in [-1.0, 1.0]: b.box(Vector3(0.74 * sx, 1.42, 0.85), Vector3(0.09, 0.1, 1.62), IRON, {"k": "metal"})
	for sz in [-1.0, 1.0]: b.box(Vector3(0, 1.42, 0.85 + 0.76 * sz), Vector3(1.56, 0.1, 0.09), IRON, {"k": "metal"})
	for i in 3: b.box(Vector3(0.63, 1.06, 0.42 + i * 0.43), Vector3(0.06, 0.72, 0.08), IRON, {"rot": Vector3(0, 0, -19), "m": true, "k": "metal"})
	b.rivets(Vector3(0.79, 1.42, 0.15), Vector3(0.79, 1.42, 1.55), 8, Vector3.RIGHT, STEEL, 0.03, {"m": true})
	if not b.skip:
		for i in 22: b.blob(Vector3(b.rng.randf_range(-0.55, 0.55), b.rng.randf_range(1.34, 1.52), b.rng.randf_range(0.25, 1.42)), Vector3.ONE * b.rng.randf_range(0.1, 0.22), Color("3d3e42").lerp(RUST, b.rng.randf()), {"sides": 5, "rings": 3, "rot": Vector3(b.rng.randf() * 90, b.rng.randf() * 90, 0), "jit": 0.15})
		for i in 5: b.blob(Vector3(b.rng.randf_range(-0.5, 0.5), 1.53, b.rng.randf_range(0.3, 1.3)), Vector3.ONE * 0.07, SLAG, {"k": "glow", "sides": 5, "rings": 3})
	# engine nose, driver scoop and roll cage
	b.box(Vector3(0, 0.98, -1.12), Vector3(1.05, 0.46, 0.95), IRON, {"taper": Vector2(0.86, 0.72), "shear": 0.1, "k": "metal"})
	for i in 4: b.box(Vector3(0, 0.84 + i * 0.09, -1.58 + i * 0.03), Vector3(0.62, 0.035, 0.1), IRON_D)
	b.box(Vector3(0, 0.98, -0.32), Vector3(1.0, 0.4, 0.72), RUST); b.box(Vector3(0, 1.15, -0.05), Vector3(0.6, 0.5, 0.12), IRON_D, {"rot": Vector3(-8, 0, 0)})
	b.box(Vector3(0.34, 1.2, -0.7), Vector3(0.26, 0.03, 0.4), Color.WHITE, {"m": true, "k": "team"}); b.box(Vector3(0.53, 1.0, -0.32), Vector3(0.03, 0.34, 0.66), Color.WHITE, {"m": true, "k": "team"})
	b.tube([Vector3(0.52, 1.1, -0.72), Vector3(0.5, 1.72, -0.55), Vector3(0.48, 1.76, -0.05), Vector3(0.52, 1.1, 0.12)], 0.04, 0.04, YEL, {"m": true, "sides": 6})
	for z in [-0.55, -0.05]: b.cyl(Vector3(-0.49, 1.74, z), Vector3(0.49, 1.74, z), 0.04, 0.04, YEL, {"sides": 6})
	_stripes(b, Vector3(-0.98, 0.66, -1.76), Vector3(0.98, 0.66, -1.76), 9, Vector3(0, 0.2, 0.1))
	b.lathe(Vector3(0.36, 1.02, -1.5), Vector3.FORWARD, [[0.0, 0.1], [0.14, 0.16], [0.2, 0.16]], IRON_D, {"k": "metal"}); b.cyl(Vector3(0.36, 1.02, -1.7), Vector3(0.36, 1.02, -1.72), 0.13, 0.12, LAMP, {"k": "glow"})
	b.pipe(Vector3(-0.62, 0.95, -0.95), Vector3(-0.62, 1.5, -0.9), 0.07, 0.025, STEEL, {"k": "metal", "sides": 8})
	var y := _mount(self, Vector3(0, 1.26, -0.95)); var g := _part("gun", y, Vector3(0, 0.1, 0))
	_riveter_gun(g); _gun(guns, y, g.node, 0.14); muzzles.append(_mount(g.node, Vector3(0, 0.02, -1.0)))
	var gy := _mount(self, Vector3(0, 1.5, 0.85)); var gp := _part("post", gy); gp.cyl(Vector3(0, -0.1, 0), Vector3(0, 0.3, 0), 0.09, 0.06, IRON, {"k": "metal", "sides": 7}); gp.box(Vector3(0, 0.42, -0.2), Vector3(0.62, 0.42, 0.05), HAZ, {"rot": Vector3(-10, 0, 0), "mot": RUST})
	var gg := _part("gungun", gy, Vector3(0, 0.42, 0)); _riveter_gun(gg); _gun(gunner_guns, gy, gg.node, 0.14); gunner_muzzles.append(_mount(gg.node, Vector3(0, 0.02, -1.0)))
	smoke_point = Vector3(0, 1.2, -1.0)

## A foundry ladle bolted to a crawler. The gun is the pour spout.
func _fer_crucible() -> void:
	var loop := [Vector2(-3.05, 0.86), Vector2(-2.7, 0.35), Vector2(-2.0, 0.05), Vector2(-0.7, 0.04), Vector2(0.7, 0.04), Vector2(2.0, 0.05), Vector2(2.7, 0.35), Vector2(3.05, 0.86), Vector2(2.6, 1.22), Vector2(1.0, 1.2), Vector2(-1.0, 1.2), Vector2(-2.6, 1.22)]
	var b := _part("body", self)
	for sx in [-1.0, 1.0]:
		_belt(1.58 * sx, 0.78, loop, 34, IRON_D)
		for i in 6:
			var w := _wheel("wheel", Vector3(1.58 * sx, 0.44 if i > 0 and i < 5 else 0.78, -2.6 + i * 1.04), 0.36)
			w.cyl(Vector3(-0.32, 0, 0), Vector3(0.32, 0, 0), 0.36, 0.36, IRON, {"sides": 12, "k": "metal"}); w.cyl(Vector3(-0.36, 0, 0), Vector3(0.36, 0, 0), 0.16, 0.16, RUST, {"sides": 8})
			for k in 6: w.cyl(Vector3(-0.34, cos(TAU * k / 6) * 0.25, sin(TAU * k / 6) * 0.25), Vector3(0.34, cos(TAU * k / 6) * 0.25, sin(TAU * k / 6) * 0.25), 0.04, 0.04, IRON_D, {"sides": 5})
	b.box(Vector3(0, 0.86, 0), Vector3(2.36, 0.8, 5.6), IRON_D, {"k": "metal"})
	b.box(Vector3(0, 1.4, 0.15), Vector3(2.5, 0.42, 5.0), IRON, {"taper": Vector2(0.94, 0.92), "k": "metal", "mot": RUST, "ma": 0.6})
	b.box(Vector3(0, 1.12, -2.78), Vector3(2.4, 0.62, 0.7), HAZ, {"taper": Vector2(0.96, 0.35), "shear": 0.18, "mot": RUST, "ma": 0.7})
	for sx in [-1.0, 1.0]:
		b.box(Vector3(1.62 * sx, 1.42, 0.0), Vector3(0.86, 0.1, 5.2), RUST, {"mot": IRON}); b.box(Vector3(1.98 * sx, 1.18, 0.0), Vector3(0.08, 0.44, 4.4), HAZ, {"mot": RUST, "ma": 0.9}); b.rivets(Vector3(2.02 * sx, 1.32, -2.1), Vector3(2.02 * sx, 1.32, 2.1), 12, Vector3(sx, 0, 0), STEEL, 0.045)
		b.box(Vector3(2.03 * sx, 1.14, 0.55), Vector3(0.02, 0.3, 1.5), Color.WHITE, {"k": "team"})
	_stripes(b, Vector3(-1.2, 0.86, -3.08), Vector3(1.2, 0.86, -3.08), 10, Vector3(0, 0.24, 0.14)); b.rivets(Vector3(-1.05, 1.28, -2.93), Vector3(1.05, 1.28, -2.93), 9, Vector3(0, 0.3, -1), STEEL, 0.045)
	for sx in [-1.0, 1.0]: b.lathe(Vector3(0.85 * sx, 1.42, -2.52), Vector3.FORWARD, [[0.0, 0.12], [0.2, 0.2], [0.3, 0.2]], IRON_D, {"k": "metal"}); b.cyl(Vector3(0.85 * sx, 1.42, -2.82), Vector3(0.85 * sx, 1.42, -2.84), 0.17, 0.16, LAMP, {"k": "glow"})
	# furnace and stacks at the rear
	b.box(Vector3(0, 1.95, 2.25), Vector3(2.1, 0.8, 0.95), IRON, {"taper": Vector2(0.86, 0.8), "k": "metal", "mot": RUST, "ma": 0.7})
	for i in 5: b.box(Vector3(-0.6 + i * 0.3, 1.9, 2.73), Vector3(0.16, 0.42, 0.06), SLAG, {"k": "glow", "rot": Vector3(-5, 0, 0)})
	for i in 6: b.box(Vector3(-0.75 + i * 0.3, 1.9, 2.75), Vector3(0.08, 0.5, 0.1), IRON_D)
	for sx in [-1.0, 1.0]: b.lathe(Vector3(0.72 * sx, 2.2, 2.3), Vector3.UP, [[0.0, 0.24], [0.3, 0.2], [0.75, 0.2], [0.78, 0.26], [0.92, 0.26], [0.92, 0.17], [0.7, 0.15]], RUST, {"mot": IRON_D, "sides": 10}); b.cyl(Vector3(0.72 * sx, 2.92, 2.3), Vector3(0.72 * sx, 2.94, 2.3), 0.15, 0.15, SLAG, {"k": "glow"})
	b.cyl(Vector3(0, 1.56, -0.25), Vector3(0, 1.78, -0.25), 1.12, 1.05, IRON_D, {"sides": 16, "k": "metal"}); b.rivet_ring(Vector3(0, 1.78, -0.25), Vector3.UP, 0.98, 16, STEEL, 0.045)
	# crucible turret
	var y := _mount(self, Vector3(0, 1.78, -0.25)); var t := _part("turret", y)
	t.lathe(Vector3(0, 0.02, 0), Vector3.UP, [[0.0, 0.55], [0.12, 0.78], [0.55, 0.98], [1.02, 1.06], [1.05, 1.16], [1.2, 1.16], [1.2, 0.98], [1.06, 0.95]], Color("4a4644"), {"sides": 16, "s": true, "mot": IRON_D, "ma": 0.9})
	t.cyl(Vector3(0, 1.08, 0), Vector3(0, 1.12, 0), 0.97, 0.97, SLAG, {"k": "glow", "sides": 16})
	if not t.skip:
		for i in 19: var a := i * 2.4; var d := 0.2 * sqrt(float(i)); t.cyl(Vector3(cos(a) * d, 1.1, sin(a) * d), Vector3(cos(a) * d, 1.17, sin(a) * d), t.rng.randf_range(0.17, 0.24), 0.14, Color("1f1c1c"), {"sides": 6})
	for i in 7: # heat cracks
		var a := TAU * (i + 0.5) / 7; var h := 0.35 + 0.12 * (i % 3); t.box(Vector3(cos(a) * 0.99, h + 0.2, sin(a) * 0.99), Vector3(0.05, 0.42, 0.05), SLAG, {"k": "glow", "rot": Vector3(0, 0, 9 * (i % 3 - 1))})
	for sx in [-1.0, 1.0]:
		t.box(Vector3(1.2 * sx, 0.48, 0), Vector3(0.18, 1.0, 0.5), HAZ, {"mot": RUST, "taper": Vector2(1, 0.7)}); t.cyl(Vector3(1.0 * sx, 0.72, 0), Vector3(1.42 * sx, 0.72, 0), 0.26, 0.26, STEEL, {"k": "metal", "sides": 10}); t.rivet_ring(Vector3(1.42 * sx, 0.72, 0), Vector3(sx, 0, 0), 0.18, 6, IRON_D, 0.035)
	t.ring(Vector3(0, 0.28, 0), Vector3.UP, 0.9, 0.05, Color.WHITE, {"k": "team", "seg": 16, "sides": 5})
	var g := _part("gun", y, Vector3(0, 0.55, -0.82))
	g.box(Vector3(0, 0, -0.05), Vector3(0.74, 0.62, 0.42), IRON, {"k": "metal", "taper": Vector2(0.85, 0.85)}); g.lathe(Vector3(0, 0, -0.2), Vector3.FORWARD, [[0.0, 0.3], [0.5, 0.26], [0.5, 0.21], [1.5, 0.19], [1.5, 0.27], [1.95, 0.31], [1.95, 0.18], [1.5, 0.15]], IRON, {"k": "metal", "sides": 12, "mot": RUST, "ma": 0.6})
	for i in 5: g.cyl(Vector3(0, 0, -0.8 - i * 0.17), Vector3(0, 0, -0.86 - i * 0.17), 0.29, 0.29, IRON_D, {"k": "metal", "sides": 12})
	g.cyl(Vector3(0, 0, -1.9), Vector3(0, 0, -1.93), 0.16, 0.16, Color("7a2c10"), {"k": "glow"}); g.cyl(Vector3(0.2, -0.24, -0.1), Vector3(0.12, -0.2, -1.2), 0.07, 0.05, STEEL, {"k": "metal", "m": true, "sides": 7})
	_gun(guns, y, g.node, 0.6); muzzles.append(_mount(g.node, Vector3(0, 0, -2.25)))
	# gunner's crow cage
	b.cyl(Vector3(0, 2.3, 1.75), Vector3(0, 2.9, 1.55), 0.12, 0.1, IRON, {"k": "metal", "sides": 7})
	var gy := _mount(self, Vector3(0, 2.92, 1.5)); var c := _part("cage", gy)
	c.cyl(Vector3(0, -0.04, 0), Vector3(0, 0.04, 0), 0.46, 0.46, IRON, {"k": "metal", "sides": 10}); c.ring(Vector3(0, 0.42, 0), Vector3.UP, 0.48, 0.035, YEL, {"seg": 12, "sides": 5})
	for i in 6: c.cyl(Vector3(cos(TAU * i / 6) * 0.46, 0, sin(TAU * i / 6) * 0.46), Vector3(cos(TAU * i / 6) * 0.48, 0.42, sin(TAU * i / 6) * 0.48), 0.025, 0.025, YEL, {"sides": 5})
	c.box(Vector3(0, 0.45, -0.4), Vector3(0.7, 0.46, 0.06), HAZ, {"mot": RUST, "rot": Vector3(-8, 0, 0)})
	var gg := _part("gungun", gy, Vector3(0, 0.5, -0.1)); _riveter_gun(gg, 1.05); _gun(gunner_guns, gy, gg.node, 0.14); gunner_muzzles.append(_mount(gg.node, Vector3(0, 0.02, -1.1)))
	smoke_point = Vector3(0, 2.2, 1.6)

## A prospecting lander that bounces between asteroids on four gimballed rockets.
func _fer_hopper() -> void:
	var b := _part("body", self)
	b.loft([[-1.75, 0.5, 0.36, 1.3, 6.0], [-1.35, 0.78, 0.56, 1.34, 6.0], [0.5, 0.86, 0.62, 1.38, 6.0], [1.15, 0.7, 0.5, 1.38, 6.0]], IRON, {"sides": 16, "k": "metal", "mot": RUST, "ma": 0.6})
	b.box(Vector3(0, 1.4, -0.35), Vector3(1.78, 0.4, 1.0), HAZ, {"mot": RUST, "ma": 0.6}); b.box(Vector3(0, 1.4, 0.45), Vector3(1.8, 0.3, 0.32), Color.WHITE, {"k": "team"})
	b.box(Vector3(0, 1.58, -1.62), Vector3(1.24, 0.46, 0.5), IRON_D, {"taper": Vector2(0.86, 0.7), "shear": 0.12, "k": "metal"})
	for i in 3: b.box(Vector3(-0.36 + i * 0.36, 1.6, -1.83), Vector3(0.29, 0.24, 0.05), Color("4d5b66"), {"k": "glass", "rot": Vector3(27, 0, 0)}); b.box(Vector3(-0.36 + i * 0.36, 1.86, -1.62), Vector3(0.12, 0.06, 0.1), LAMP if i == 1 else IRON, {"k": "glow" if i == 1 else "solid"})
	b.box(Vector3(0.6, 1.7, -0.9), Vector3(0.05, 0.12, 0.5), MARK, {"m": true, "rot": Vector3(0, 0, 24)})
	b.lathe(Vector3(0, 1.08, -1.7), Vector3.FORWARD, [[0.0, 0.26], [0.12, 0.26], [0.3, 0.17], [0.34, 0.2], [0.5, 0.11], [0.54, 0.13], [0.8, 0.01]], STEEL, {"k": "metal", "sides": 7, "twist": 0.4})
	_stripes(b, Vector3(-0.7, 0.84, -1.52), Vector3(0.7, 0.84, -1.52), 7, Vector3(0, 0.12, 0.14))
	b.box(Vector3(0, 2.02, 0.1), Vector3(0.9, 0.12, 1.3), IRON_D, {"k": "metal"}); b.cyl(Vector3(-0.32, 2.14, 0.35), Vector3(0.32, 2.14, 0.35), 0.15, 0.15, YEL, {"sides": 9}); b.rivets(Vector3(0.4, 2.08, -0.45), Vector3(0.4, 2.08, 0.65), 6, Vector3.UP, STEEL, 0.035, {"m": true})
	b.blob(Vector3(0.62, 1.45, 1.35), Vector3(0.46, 0.46, 0.46), Color("5a6067"), {"m": true, "s": true, "sides": 12, "mot": IRON_D, "ma": 0.5}); b.ring(Vector3(0.62, 1.45, 1.35), Vector3.RIGHT, 0.46, 0.04, IRON, {"m": true, "k": "metal"})
	b.lathe(Vector3(0, 1.4, 1.1), Vector3.BACK, [[0.0, 0.18], [0.3, 0.2], [0.62, 0.34], [0.62, 0.28], [0.35, 0.14]], IRON_D, {"k": "metal", "sides": 10})
	_flame(self, Vector3(0, 1.4, 1.6), Vector3.ZERO, 0.26, 1.7, Color("ff9a5a"))
	for i in 4:
		var sx := -1.0 if i % 2 == 0 else 1.0; var sz := -1.0 if i < 2 else 1.0; var tip := Vector3(2.15 * sx, 1.5, 1.55 * sz)
		var root_ := Vector3(0.8 * sx, 1.5, 0.45 * sz)
		for q in [Vector3(0, 0.14, 0), Vector3(0, -0.14, 0.13), Vector3(0, -0.14, -0.13)]: b.cyl(root_ + q, tip + q * 0.7, 0.045, 0.04, YEL, {"sides": 6})
		for k in 4: var q0 := root_.lerp(tip, 0.1 + k * 0.22); var q1 := root_.lerp(tip, 0.21 + k * 0.22); b.cyl(q0 + Vector3(0, 0.13, 0), q1 + Vector3(0, -0.13, 0.1), 0.022, 0.022, IRON, {"sides": 4}); b.cyl(q0 + Vector3(0, 0.13, 0), q1 + Vector3(0, -0.13, -0.1), 0.022, 0.022, IRON, {"sides": 4})
		# spring leg
		b.cyl(tip + Vector3(0.18 * sx, -0.1, 0.18 * sz), Vector3(2.35 * sx, 0.12, 1.75 * sz), 0.05, 0.05, STEEL, {"k": "metal", "sides": 6}); b.cyl(Vector3(2.35 * sx, 0.0, 1.75 * sz), Vector3(2.35 * sx, 0.12, 1.75 * sz), 0.26, 0.18, IRON_D, {"k": "metal", "sides": 9})
		for k in 5: b.ring(tip.lerp(Vector3(2.35 * sx, 0.12, 1.75 * sz), 0.35 + k * 0.1) + Vector3(0.12 * sx, 0, 0.12 * sz), Vector3.UP, 0.1, 0.022, STEEL, {"seg": 8, "sides": 4})
		var p := _part("pod", self, tip)
		p.lathe(Vector3(0, 0.42, 0), Vector3.DOWN, [[0.0, 0.12], [0.08, 0.27], [0.45, 0.3], [0.55, 0.2], [0.68, 0.24], [0.95, 0.4], [0.95, 0.34], [0.7, 0.17]], IRON, {"k": "metal", "sides": 12, "mot": RUST, "ma": 0.5})
		p.ring(Vector3(0, 0.1, 0), Vector3.UP, 0.32, 0.045, MARK, {"seg": 12, "sides": 5}); p.cyl(Vector3(0, -0.36, 0), Vector3(0, -0.38, 0), 0.2, 0.2, SLAG, {"k": "glow"})
		_flame(p.node, Vector3(0, -0.5, 0), Vector3(90, 0, 0), 0.27, 1.0, Color("ff9a5a")); _wing(p.node, 1.0, 0.0, 0.03, 9.0, i * 1.3, false, 0.0)
	for sx in [-1.0, 1.0]:
		var gy := _mount(self, Vector3(0.68 * sx, 0.86, -1.0)); var g := _part("gun", gy); _riveter_gun(g, 1.1); _gun(guns, gy, g.node, 0.14); muzzles.append(_mount(g.node, Vector3(0, 0.02, -1.15)))
	b.box(Vector3(0, 0.72, 0.1), Vector3(0.7, 0.22, 1.1), IRON_D, {"k": "metal"})
	for i in 3: b.cyl(Vector3(-0.22 + i * 0.22, 0.6, -0.35), Vector3(-0.22 + i * 0.22, 0.6, 0.5), 0.1, 0.1, RUST, {"sides": 8})
	alt_muzzle = _mount(self, Vector3(0, 0.45, -0.2)); smoke_point = Vector3(0, 1.8, 0.6)

# ------------------------------------------------------------------ Choir of Glass
const VIO := Color("40435a"); const VIO_D := Color("1d1e2b"); const PINK := Color("9b7cf0"); const LILAC := Color("6d728f"); const GLASS_B := Color("8b9bb0")

## One long note of crystal with splinters travelling beside it.
func _cho_shard() -> void:
	var b := _part("body", self)
	b.shard(Vector3(0, 0.86, 0.35), Vector3.FORWARD, 2.15, 1.2, 0.46, VIO, {"squash": 0.82}); b.shard(Vector3(0, 1.08, 0.5), Vector3(0, 0.16, -1), 1.35, 0.85, 0.26, LILAC, {"sides": 5}); b.shard(Vector3(0, 0.62, 0.2), Vector3(0, -0.1, -1), 1.5, 0.8, 0.26, VIO_D, {"sides": 5})
	b.shard(Vector3(0, 1.16, 0.95), Vector3(0, 0.75, 0.66), 0.65, 0.3, 0.16, PINK, {"sides": 4}); b.shard(Vector3(0.2, 1.02, 0.95), Vector3(0.45, 0.45, 0.8), 0.6, 0.3, 0.12, LILAC, {"sides": 4, "m": true})
	b.box(Vector3(0, 1.22, 0.12), Vector3(0.12, 0.05, 0.75), Color.WHITE, {"k": "tglow", "rot": Vector3(-8, 0, 0)})
	b.shard(Vector3(0, 0.5, 0.1), Vector3.DOWN, 0.36, 0.2, 0.13, PINK, {"k": "glow", "sides": 4})
	for i in 4:
		var sx := -1.0 if i % 2 == 0 else 1.0; var f := _part("split%d" % (i / 2), self, Vector3(0.52 * sx, 0.78 if i < 2 else 1.0, 0.1 if i < 2 else 0.95), Vector3(0, 0, 0))
		if i < 2: f.shard(Vector3.ZERO, Vector3.FORWARD, 1.15, 0.7, 0.14, LILAC, {"sides": 5})
		else: f.shard(Vector3.ZERO, Vector3.FORWARD, 0.6, 0.6, 0.1, PINK, {"sides": 4})
		_floater(f.node, 0.05, 2.3, i * 1.4)
	var r := _part("halo", self, Vector3(0, 0.88, 1.15))
	r.ring(Vector3.ZERO, Vector3.FORWARD, 0.55, 0.022, PINK, {"k": "glow", "seg": 24, "sides": 4})
	for i in 3: r.shard(Vector3(cos(TAU * i / 3), sin(TAU * i / 3), 0) * 0.55, Vector3.BACK, 0.34, 0.2, 0.07, LILAC, {"sides": 4})
	_spin.append({"node": r.node, "axis": Vector3.BACK, "idle": 0.6, "gain": 7.0})
	var y := _mount(self, Vector3(0, 0.5, -1.0)); var g := _part("gun", y); g.shard(Vector3.ZERO, Vector3.FORWARD, 0.8, 0.3, 0.09, GLASS_B, {"sides": 4}); g.ring(Vector3(0, 0, -0.2), Vector3.FORWARD, 0.15, 0.018, PINK, {"k": "glow", "seg": 12, "sides": 4})
	_gun(guns, y, g.node, 0.1); muzzles.append(_mount(g.node, Vector3(0, 0, -0.85)))
	_flame(self, Vector3(0, 0.88, 1.4), Vector3.ZERO, 0.17, 1.1, Color("9d86ff")); smoke_point = Vector3(0, 1.0, 0.6)

func _hex_pipe(b: Builder, p: Vector3, h: float, r: float, col: Color, lean := Vector3.ZERO) -> void:
	b.lathe(p, Vector3.UP + lean, [[0.0, r * 0.7], [0.18, r], [h - 0.12, r], [h - 0.12, r * 1.12], [h, r * 1.12], [h, r * 0.72], [h - 0.35, r * 0.6]], col, {"k": "crystal", "sides": 6, "jit": 0.13})
	b.cyl(p + (Vector3.UP + lean).normalized() * (h - 0.2), p + (Vector3.UP + lean).normalized() * (h - 0.17), r * 0.66, r * 0.66, PINK, {"k": "glow", "sides": 6})

## A pipe organ that floats to war. Ranks of pipes wrap around the great horizontal bass pipe.
func _cho_organ() -> void:
	var b := _part("body", self)
	b.loft([[-2.6, 0.7, 0.12, 1.12, 3.0], [-1.9, 1.55, 0.3, 1.14, 4.0], [0.4, 1.95, 0.36, 1.16, 4.0], [2.0, 1.6, 0.32, 1.16, 4.0], [2.6, 0.8, 0.16, 1.16, 3.0]], VIO_D, {"k": "crystal", "sides": 10, "jit": 0.12})
	b.loft([[-2.3, 0.7, 0.04, 1.42, 4.0], [-1.7, 1.4, 0.06, 1.47, 4.0], [0.4, 1.72, 0.07, 1.52, 4.0], [1.9, 1.4, 0.06, 1.48, 4.0], [2.35, 0.7, 0.04, 1.42, 4.0]], LILAC, {"k": "crystal", "sides": 10})
	b.loft([[-2.45, 0.85, 0.03, 1.28, 3.5], [-1.85, 1.62, 0.035, 1.3, 4.0], [0.4, 2.0, 0.04, 1.32, 4.0], [2.0, 1.66, 0.035, 1.3, 4.0], [2.55, 0.85, 0.03, 1.28, 3.5]], Color.WHITE, {"k": "tglow", "sides": 10})
	for i in 13:
		var a := deg_to_rad(-118.0 + i * (236.0 / 12.0)); var h := 1.05 + 1.65 * pow(cos(a * 0.42), 2.0) * (0.86 + 0.14 * (i % 2)); _hex_pipe(b, Vector3(sin(a) * 1.5, 1.45, cos(a) * 1.55 + 0.35), h, 0.2 + 0.05 * cos(a), [VIO, LILAC, Color("555a75")][i % 3], Vector3(sin(a) * 0.08, 0, cos(a) * 0.08))
	for i in 7:
		var a := deg_to_rad(-75.0 + i * 25.0); _hex_pipe(b, Vector3(sin(a) * 1.06, 1.5, cos(a) * 1.02 + 0.5), 0.75 + 0.35 * cos(a), 0.13, PINK.lerp(LILAC, 0.5), Vector3.ZERO)
	for i in 5: b.box(Vector3(-0.4 + i * 0.2, 1.58, -2.0 + 0.04 * absf(i - 2)), Vector3(0.13, 0.05, 0.55), Color("8f95a8") if i % 2 == 0 else VIO_D, {"k": "crystal"})
	for i in 5: # lift crystals
		var q: Vector3 = [Vector3(0, 0.75, 0), Vector3(1.05, 0.8, -1.2), Vector3(-1.05, 0.8, -1.2), Vector3(1.05, 0.8, 1.3), Vector3(-1.05, 0.8, 1.3)][i]; var f := _part("lift0" if i == 0 else "lift", self, q)
		f.shard(Vector3.ZERO, Vector3.DOWN, 0.55 if i == 0 else 0.42, 0.35, 0.5 if i == 0 else 0.28, VIO); f.shard(Vector3(0, -0.2, 0), Vector3.DOWN, 0.42 if i == 0 else 0.3, 0.05, 0.16, PINK, {"k": "glow", "sides": 4}); _floater(f.node, 0.06, 1.8, i * 1.2)
	var y := _mount(self, Vector3(0, 2.0, -0.35)); var t := _part("turret", y)
	t.lathe(Vector3(0, -0.5, 0), Vector3.UP, [[0.0, 0.35], [0.25, 0.62], [0.6, 0.55], [0.85, 0.3]], VIO, {"k": "crystal", "sides": 8, "jit": 0.14}); t.shard(Vector3(0.6, 0.15, 0.1), Vector3(0.25, 0.3, -1), 0.7, 0.5, 0.16, LILAC, {"m": true})
	var g := _part("gun", y, Vector3(0, 0.28, 0))
	g.lathe(Vector3(0, 0, 0.75), Vector3.FORWARD, [[0.0, 0.02], [0.35, 0.3], [1.6, 0.27], [1.65, 0.34], [2.6, 0.38], [2.85, 0.44], [2.85, 0.3], [2.3, 0.24]], VIO, {"k": "crystal", "sides": 8, "jit": 0.12}); g.cyl(Vector3(0, 0, -1.75), Vector3(0, 0, -1.78), 0.25, 0.25, PINK, {"k": "glow", "sides": 8})
	for i in 4: var a := TAU * (i + 0.5) / 4; g.lathe(Vector3(cos(a) * 0.36, sin(a) * 0.36, 0.45), Vector3.FORWARD, [[0.0, 0.02], [0.2, 0.11], [1.5 + 0.18 * i, 0.1], [1.5 + 0.18 * i, 0.06], [1.2, 0.05]], LILAC, {"k": "crystal", "sides": 6})
	var hr := _part("collar", g.node, Vector3(0, 0, -1.1)); hr.ring(Vector3.ZERO, Vector3.FORWARD, 0.62, 0.03, PINK, {"k": "glow", "seg": 24, "sides": 4}); hr.shard(Vector3(0, 0.62, 0), Vector3.FORWARD, 0.3, 0.3, 0.08, GLASS_B, {"sides": 4}); hr.shard(Vector3(0, -0.62, 0), Vector3.FORWARD, 0.3, 0.3, 0.08, GLASS_B, {"sides": 4})
	_spin.append({"node": hr.node, "axis": Vector3.BACK, "idle": 0.5, "gain": 1.5}); _pulse.append({"node": hr.node, "phase": 0.0})
	_gun(guns, y, g.node, 0.55); muzzles.append(_mount(g.node, Vector3(0, 0, -2.2)))
	var gy := _mount(self, Vector3(0, 1.72, -1.5)); var gb := _part("gunbase", gy); gb.shard(Vector3(0, 0.02, 0), Vector3.UP, 0.2, 0.25, 0.22, LILAC, {"sides": 5})
	var gg := _part("gungun", gy, Vector3(0, 0.2, 0)); gg.shard(Vector3(0.11, 0, 0), Vector3.FORWARD, 0.9, 0.35, 0.08, GLASS_B, {"sides": 4, "m": true}); gg.ring(Vector3(0, 0, -0.2), Vector3.FORWARD, 0.22, 0.018, PINK, {"k": "glow", "seg": 14, "sides": 4})
	_gun(gunner_guns, gy, gg.node, 0.1); gunner_muzzles.append(_mount(gg.node, Vector3(0, 0, -0.95))); smoke_point = Vector3(0, 2.2, 1.2)

## Bird-idea in crystal: a needle body with loose feather blades that fan and beat.
func _cho_lark() -> void:
	var b := _part("body", self)
	b.shard(Vector3(0, 0.95, 0.3), Vector3.FORWARD, 3.0, 1.7, 0.42, VIO, {"squash": 0.85}); b.shard(Vector3(0, 1.15, 0.1), Vector3(0, 0.05, -1), 1.6, 1.1, 0.25, LILAC, {"sides": 5}); b.shard(Vector3(0, 0.72, 0.1), Vector3(0, -0.05, -1), 1.7, 1.2, 0.24, VIO_D, {"sides": 5})
	b.shard(Vector3(0, 1.26, -0.25), Vector3(0, 0.6, 0.9), 0.85, 0.3, 0.1, PINK, {"sides": 4}); b.box(Vector3(0, 1.36, 0.45), Vector3(0.1, 0.05, 0.9), Color.WHITE, {"k": "tglow", "rot": Vector3(4, 0, 0)})
	b.shard(Vector3(0.34, 0.88, -0.55), Vector3(0.12, 0, -1), 0.9, 0.6, 0.16, Color("555a75"), {"sides": 5, "m": true})
	for i in 3: b.shard(Vector3((i - 1) * 0.18, 0.98, 1.6), Vector3((i - 1) * 0.36, 0.12 if i == 1 else 0.04, 1), 1.25 if i == 1 else 1.05, 0.35, 0.17, [LILAC, PINK, LILAC][i], {"squash": 0.35, "sides": 4})
	for q in [Vector3(0, 0.35, -1.0), Vector3(0.42, 0.35, 0.9), Vector3(-0.42, 0.35, 0.9)]: b.shard(q, Vector3.DOWN, 0.34, 0.45, 0.09, LILAC, {"sides": 4})
	for sx in [-1.0, 1.0]:
		for i in 5: # feathers, each its own floating blade
			var sweep := 8.0 + i * 15.0; var l: float = [2.65, 2.55, 2.25, 1.8, 1.3][i]; var f := _part("feather%d%s" % [i, "L" if sx < 0 else "R"], self, Vector3(0.42 * sx, 1.0 + 0.02 * i, -0.45 + i * 0.3), Vector3(0, -sweep * sx, 0))
			f.lathe(Vector3(0.1 * sx, 0, 0), Vector3(sx, 0, 0), [[0.0, 0.03], [l * 0.3, 0.24], [l * 0.62, 0.2], [l, 0.006]], VIO.lerp(PINK, i * 0.2), {"k": "crystal", "sides": 4, "squash": 5.2 if false else 1.0, "jit": 0.18})
			f.lathe(Vector3(0.3 * sx, 0.1, 0), Vector3(sx, 0.0, 0), [[0.0, 0.01], [l * 0.3, 0.03], [l * 0.7, 0.006]], Color.WHITE if i == 1 else PINK, {"k": "tglow" if i == 1 else "glow", "sides": 4})
			f.node.scale = Vector3(1, 0.32, 1); _wing(f.node, sx, 0.12 + 0.03 * i, 0.16, 6.0, i * 0.45)
		var gy := _mount(self, Vector3(0.36 * sx, 0.72, -1.0)); var g := _part("gun", gy); g.shard(Vector3.ZERO, Vector3.FORWARD, 0.75, 0.35, 0.075, GLASS_B, {"sides": 4}); g.ring(Vector3(0, 0, -0.15), Vector3.FORWARD, 0.12, 0.015, PINK, {"k": "glow", "seg": 12, "sides": 4})
		_gun(guns, gy, g.node, 0.1); muzzles.append(_mount(g.node, Vector3(0, 0, -0.8))); _flame(self, Vector3(0.26 * sx, 0.95, 1.35), Vector3.ZERO, 0.13, 1.6, Color("9d86ff"))
	var c := _part("core", self, Vector3(0, 0.52, 0.15)); c.shard(Vector3.ZERO, Vector3.DOWN, 0.22, 0.22, 0.2, PINK, {"k": "glow", "sides": 6}); c.ring(Vector3.ZERO, Vector3.UP, 0.36, 0.02, LILAC, {"k": "glow", "seg": 18, "sides": 4})
	_spin.append({"node": c.node, "axis": Vector3.UP, "idle": 0.8, "gain": 5.0}); alt_muzzle = _mount(self, Vector3(0, 0.3, 0.1)); smoke_point = Vector3(0, 1.1, 0.8)

# ------------------------------------------------------------------ Tidebound
const COPPER := Color("56544f"); const COPPER_D := Color("2f2d2b"); const VERD := Color("567a76"); const BRASS := Color("77735f"); const TEAL := Color("8fe6dd"); const CORAL := Color("8b908c"); const EMBER := Color("ff8a5a"); const ABYSS := Color("151b1f"); const CANVAS := Color("2a383d")

func _porthole(b: Builder, p: Vector3, n: Vector3, r: float, m := false) -> void:
	b.lathe(p - n.normalized() * 0.1, n, [[0.0, r * 1.3], [0.14, r * 1.3], [0.18, r * 1.1], [0.18, r * 0.95], [0.12, r * 0.9]], BRASS, {"k": "metal", "sides": 14, "m": m})
	b.lathe(p, n, [[0.0, r * 0.94], [0.03, r * 0.9], [r * 0.3, r * 0.5], [r * 0.36, 0.01]], Color("1b2b30"), {"k": "metal", "ta": 0.0, "sides": 12, "s": true, "m": m}); b.lathe(p, n, [[0.0, r * 0.3], [r * 0.36, r * 0.3], [r * 0.4, 0.01]], TEAL, {"k": "glow", "sides": 8, "m": m}); b.rivet_ring(p + n.normalized() * 0.05, n, r * 1.18, 8, COPPER_D, r * 0.1, {"m": m})

func _coral(b: Builder, p: Vector3, s: float, col := CORAL) -> void:
	if b.skip: return
	for i in 6:
		var a := TAU * i / 6 + b.rng.randf(); var o := Vector3(cos(a), 0, sin(a)); var h := s * b.rng.randf_range(0.6, 1.1)
		var e := p + o * s * 0.34 + Vector3.UP * h; b.tube([p, p + o * s * 0.22 + Vector3.UP * h * 0.5, e], s * 0.11, s * 0.055, col.darkened(b.rng.randf() * 0.25), {"sides": 5}); b.blob(e, Vector3.ONE * s * 0.1, col.lightened(0.3), {"sides": 5, "rings": 4})

func _harpoon_gun(g: Builder) -> void:
	g.cyl(Vector3(0, 0, 0.24), Vector3(0, 0, -0.25), 0.12, 0.13, COPPER, {"k": "metal", "sides": 9}); g.pipe(Vector3(0, 0, -0.2), Vector3(0, 0, -0.85), 0.07, 0.025, BRASS, {"k": "metal", "sides": 9})
	g.cyl(Vector3(0, 0, -0.8), Vector3(0, 0, -1.0), 0.03, 0.03, Color("d8dcd8"), {"k": "metal", "sides": 5}); g.lathe(Vector3(0, 0, -0.96), Vector3.FORWARD, [[0.0, 0.065], [0.16, 0.004]], Color("d8dcd8"), {"k": "metal", "sides": 4}); g.ring(Vector3(0, 0, -0.5), Vector3.FORWARD, 0.085, 0.022, COPPER_D, {"seg": 10, "sides": 4}); g.cyl(Vector3(0, 0.12, 0.12), Vector3(0, 0.24, 0.12), 0.09, 0.07, COPPER_D, {"k": "metal", "sides": 8}); g.blob(Vector3(0, 0.25, 0.12), Vector3.ONE * 0.035, TEAL, {"k": "glow", "sides": 6, "rings": 4})

## Flat, quick and slightly alive: a riveted disc that swims just above the ground.
func _tid_ray() -> void:
	var b := _part("body", self)
	b.loft([[-1.5, 0.28, 0.06, 0.62], [-1.25, 0.62, 0.15, 0.62], [-0.8, 0.95, 0.25, 0.64], [-0.1, 1.08, 0.31, 0.66], [0.6, 0.88, 0.27, 0.66], [1.1, 0.5, 0.17, 0.66], [1.45, 0.2, 0.09, 0.68]], COPPER, {"k": "metal", "s": true, "sides": 18, "c2": ABYSS, "mot": VERD, "ma": 0.75})
	for q in [[-0.82, 0.98, 0.27, 0.64], [0.58, 0.92, 0.29, 0.66]]: b.loft([[q[0] - 0.05, q[1], q[2], q[3]], [q[0] + 0.05, q[1], q[2], q[3]]], BRASS, {"k": "metal", "sides": 18})
	b.box(Vector3(0.62, 0.9, -0.1), Vector3(0.24, 0.03, 0.85), Color.WHITE, {"k": "team", "m": true, "rot": Vector3(0, 8, -17)})
	b.blob(Vector3(0, 0.92, -0.42), Vector3(0.4, 0.36, 0.44), Color("4b6a70"), {"k": "glass", "s": true, "sides": 14}); b.ring(Vector3(0, 0.9, -0.42), Vector3.UP, 0.43, 0.06, BRASS, {"k": "metal", "seg": 16}); b.rivet_ring(Vector3(0, 0.95, -0.42), Vector3.UP, 0.43, 12, COPPER_D, 0.025)
	b.ring(Vector3(0, 0.92, -0.42), Vector3.RIGHT, 0.38, 0.025, BRASS, {"k": "metal", "seg": 16, "sides": 4}); b.blob(Vector3(0, 0.92, -0.36), Vector3(0.2, 0.22, 0.22), ABYSS, {"s": true, "sides": 8})
	b.lathe(Vector3(0.44, 0.7, -1.28), Vector3(0.2, 0.1, -1), [[0.0, 0.13], [0.14, 0.15], [0.18, 0.12]], BRASS, {"k": "metal", "m": true}); b.cyl(Vector3(0.468, 0.715, -1.42), Vector3(0.476, 0.72, -1.46), 0.11, 0.09, TEAL, {"k": "glow", "m": true})
	for i in 4: b.box(Vector3(0.45 - 0.05 * absf(i - 1.5), 0.4, -0.75 + i * 0.42), Vector3(0.4, 0.03, 0.05), TEAL, {"k": "glow", "m": true, "rot": Vector3(0, 0, 10)})
	_coral(b, Vector3(0.62, 0.86, 0.5), 0.26); _coral(b, Vector3(-0.42, 0.86, 0.72), 0.2, Color("a3a8a2"))
	for sx in [-1.0, 1.0]:
		var w := _part("fin" + ("L" if sx < 0 else "R"), self, Vector3(0.85 * sx, 0.66, -0.1)); var o := []
		for q in [Vector2(0, -0.75), Vector2(0.35, -0.62), Vector2(0.68, -0.1), Vector2(0.72, 0.2), Vector2(0.4, 0.42), Vector2(0, 0.75)]: o.append(Vector2(q.x * sx, q.y))
		w.plate(o, 0.09, CANVAS, {"mot": ABYSS}); w.tube([Vector3(0.02 * sx, 0, -0.75), Vector3(0.36 * sx, 0, -0.63), Vector3(0.7 * sx, 0, -0.1), Vector3(0.73 * sx, 0, 0.2)], 0.07, 0.04, BRASS, {"k": "metal"})
		for i in 3: w.tube([Vector3(0, 0.05, -0.35 + i * 0.35), Vector3((0.58 - 0.1 * absf(i - 1)) * sx, 0.05, -0.25 + i * 0.25)], 0.035, 0.02, COPPER, {"k": "metal", "sides": 5})
		_wing(w.node, sx, 0.05, 0.24, 5.0, 0.0)
	var parent: Node3D = self; var pos := Vector3(0, 0.68, 1.4); var chain := []
	for i in 4:
		var t := _part("tail%d" % i, parent, pos); var r := 0.1 - i * 0.02; t.cyl(Vector3.ZERO, Vector3(0, 0, 0.42), r, r - 0.018, COPPER if i % 2 == 0 else ABYSS, {"k": "metal", "s": true, "sides": 8}); t.ring(Vector3.ZERO, Vector3.FORWARD, r, 0.025, BRASS, {"k": "metal", "seg": 8, "sides": 4})
		if i == 3: t.blob(Vector3(0, 0, 0.48), Vector3(0.06, 0.06, 0.08), EMBER, {"k": "glow", "sides": 8, "rings": 5})
		chain.append(t.node); parent = t.node; pos = Vector3(0, 0, 0.41)
	_chain.append({"nodes": chain, "rate": 4.0, "phase": 0.0, "droop": -0.05})
	var y := _mount(self, Vector3(0, 0.5, -1.2)); var g := _part("gun", y); _harpoon_gun(g); _gun(guns, y, g.node, 0.14); muzzles.append(_mount(g.node, Vector3(0, 0, -1.1)))
	var gy := _mount(self, Vector3(0, 0.98, 0.42)); var gb := _part("gunner", gy); gb.cyl(Vector3(0, -0.1, 0), Vector3(0, 0.08, 0), 0.32, 0.27, BRASS, {"k": "metal", "sides": 12}); gb.cyl(Vector3(0, 0.05, 0), Vector3(0, 0.24, 0), 0.08, 0.06, COPPER, {"k": "metal", "sides": 7})
	var gg := _part("gungun", gy, Vector3(0, 0.3, 0)); _harpoon_gun(gg); _gun(gunner_guns, gy, gg.node, 0.14); gunner_muzzles.append(_mount(gg.node, Vector3(0, 0, -1.1))); smoke_point = Vector3(0, 0.95, 0.7)

## A pressure hull on tracks: banded copper, deep portholes and a bell turret.
func _tid_leviathan() -> void:
	var loop := [Vector2(-3.25, 0.74), Vector2(-2.95, 0.28), Vector2(-2.3, 0.05), Vector2(-0.8, 0.04), Vector2(0.8, 0.04), Vector2(2.3, 0.05), Vector2(2.95, 0.28), Vector2(3.25, 0.74), Vector2(2.8, 1.04), Vector2(1.0, 1.0), Vector2(-1.0, 1.0), Vector2(-2.8, 1.04)]
	var b := _part("body", self)
	for sx in [-1.0, 1.0]:
		_belt(1.6 * sx, 0.7, loop, 36, Color("3b3f42"))
		for i in 7:
			var w := _wheel("wheel", Vector3(1.6 * sx, 0.36 if i > 0 and i < 6 else 0.66, -2.82 + i * 0.94), 0.3)
			w.cyl(Vector3(-0.28, 0, 0), Vector3(0.28, 0, 0), 0.3, 0.3, COPPER_D, {"sides": 12, "k": "metal"}); w.ring(Vector3(0.29, 0, 0), Vector3.RIGHT, 0.2, 0.04, BRASS, {"m": true, "k": "metal", "seg": 10, "sides": 4}); w.box(Vector3.ZERO, Vector3(0.62, 0.42, 0.07), BRASS, {"k": "metal"})
		b.loft([[-2.9, 0.12, 0.1, 1.12, 3.0, 1.62 * sx], [-2.4, 0.42, 0.16, 1.2, 3.0, 1.6 * sx], [2.4, 0.42, 0.16, 1.2, 3.0, 1.6 * sx], [2.95, 0.12, 0.1, 1.12, 3.0, 1.62 * sx]], COPPER, {"k": "metal", "sides": 10, "mot": VERD, "ma": 0.85})
	b.loft([[-3.5, 0.42, 0.34, 1.42], [-3.2, 0.86, 0.68, 1.46], [-2.5, 1.18, 0.92, 1.54], [-0.8, 1.3, 1.02, 1.6], [1.2, 1.28, 1.0, 1.6], [2.4, 1.02, 0.8, 1.56], [3.1, 0.6, 0.48, 1.56], [3.4, 0.3, 0.24, 1.58]], COPPER, {"k": "metal", "s": true, "sides": 20, "c2": ABYSS, "mot": VERD, "ma": 0.8})
	for q in [[-2.5, 1.18, 0.92, 1.54], [-1.35, 1.27, 0.99, 1.58], [0.2, 1.3, 1.02, 1.6], [1.5, 1.23, 0.96, 1.59], [2.45, 1.01, 0.79, 1.56]]:
		b.loft([[q[0] - 0.08, q[1] + 0.05, q[2] + 0.05, q[3]], [q[0] + 0.08, q[1] + 0.05, q[2] + 0.05, q[3]]], BRASS.darkened(0.12), {"k": "metal", "sides": 20})
		for i in 9: var a := PI * (i + 0.5) / 9.0; b.rivets(Vector3(cos(a) * (q[1] + 0.05), q[3] + sin(a) * (q[2] + 0.05), q[0]), Vector3.ZERO, 1, Vector3(cos(a), sin(a), 0), COPPER_D, 0.045)
	b.loft([[0.72, 1.32, 1.04, 1.6], [1.0, 1.31, 1.03, 1.6]], Color.WHITE, {"k": "team", "sides": 20})
	for z in [-1.92, -0.58, 1.95]: _porthole(b, Vector3(1.18 if z < 1.0 else 1.05, 1.92, z), Vector3(1, 0.32, 0.0 if z < 1.0 else 0.2), 0.25, true)
	_porthole(b, Vector3(0, 1.5, -3.46), Vector3(0, 0.05, -1), 0.4); _porthole(b, Vector3(0.68, 1.6, -3.12), Vector3(0.62, 0.1, -1), 0.19, true)
	for i in 5: b.tube([Vector3(-0.7 + i * 0.35, 1.0, -3.05 - 0.16 * (2 - absf(i - 2))), Vector3(-0.74 + i * 0.37, 0.7, -3.3 - 0.16 * (2 - absf(i - 2))), Vector3(-0.7 + i * 0.35, 0.42, -3.1 - 0.12 * (2 - absf(i - 2)))], 0.09, 0.05, BRASS, {"k": "metal", "sides": 6})
	b.box(Vector3(0, 0.62, -2.9), Vector3(1.9, 0.5, 0.5), ABYSS, {"taper": Vector2(0.9, 0.8)}); b.box(Vector3(0, 0.72, 0), Vector3(2.4, 0.5, 5.4), ABYSS)
	b.tube([Vector3(0.7, 2.3, 1.7), Vector3(1.25, 2.1, 1.1), Vector3(1.42, 1.5, 0.6), Vector3(1.36, 1.25, -0.4), Vector3(1.3, 1.5, -1.3), Vector3(0.95, 2.1, -1.5)], 0.075, 0.075, Color("2c2a2c"), {"m": true, "s": true, "sides": 7})
	_coral(b, Vector3(0.95, 2.15, 1.35), 0.42); _coral(b, Vector3(-0.8, 2.3, -1.5), 0.34, Color("a3a8a2")); _coral(b, Vector3(-1.15, 1.95, 1.1), 0.36, Color("6f7873")); _coral(b, Vector3(0.5, 2.28, 2.1), 0.28, Color("a3a8a2"))
	b.leaf(Vector3(0.35, 1.6, 2.7), Vector3(0, -128, 0), 1.15, 0.8, VERD, {"m": true, "k": "metal"})
	b.cyl(Vector3(0, 2.5, -0.5), Vector3(0, 2.7, -0.5), 0.98, 0.92, BRASS.darkened(0.15), {"k": "metal", "sides": 18}); b.rivet_ring(Vector3(0, 2.7, -0.5), Vector3.UP, 0.86, 16, COPPER_D, 0.04)
	var sc := _part("screw", self, Vector3(0, 1.58, 3.42)); sc.cyl(Vector3(0, 0, -0.1), Vector3(0, 0, 0.22), 0.13, 0.05, BRASS, {"k": "metal", "sides": 8})
	for i in 4: sc.box(Vector3(cos(TAU * i / 4), sin(TAU * i / 4), 0) * 0.33, Vector3(0.44, 0.2, 0.04), BRASS, {"k": "metal", "rot": Vector3(28, 0, 90 * i)})
	_spin.append({"node": sc.node, "axis": Vector3.BACK, "idle": 0.0, "gain": 9.0})
	# bell turret
	var y := _mount(self, Vector3(0, 2.68, -0.5)); var t := _part("turret", y)
	t.lathe(Vector3.ZERO, Vector3.UP, [[0.0, 0.84], [0.1, 0.86], [0.14, 0.78], [0.38, 0.74], [0.6, 0.55], [0.72, 0.28], [0.75, 0.02]], COPPER, {"k": "metal", "s": true, "sides": 18, "mot": VERD, "ma": 0.8}); t.rivet_ring(Vector3(0, 0.12, 0), Vector3.UP, 0.82, 16, COPPER_D, 0.035)
	_porthole(t, Vector3(0.68, 0.36, 0.1), Vector3(1, 0.3, 0.1), 0.15, true); t.ring(Vector3(0, 0.24, 0), Vector3.UP, 0.78, 0.045, Color.WHITE, {"k": "team", "seg": 18, "sides": 4}); t.cyl(Vector3(0, 0.7, 0), Vector3(0, 0.86, 0), 0.16, 0.13, BRASS, {"k": "metal", "sides": 8})
	var g := _part("gun", y, Vector3(0, 0.34, -0.6))
	g.blob(Vector3.ZERO, Vector3(0.34, 0.3, 0.34), BRASS, {"k": "metal", "s": true, "sides": 12}); g.lathe(Vector3.ZERO, Vector3.FORWARD, [[0.0, 0.24], [0.9, 0.2], [0.9, 0.25], [1.1, 0.25], [1.1, 0.19], [2.0, 0.17], [2.0, 0.24], [2.3, 0.28], [2.3, 0.18], [1.9, 0.14]], COPPER, {"k": "metal", "sides": 12, "mot": VERD, "ma": 0.5})
	for i in 6: g.ring(Vector3(0, 0, -0.35 - i * 0.09), Vector3.FORWARD, 0.24, 0.035, BRASS, {"k": "metal", "seg": 12, "sides": 4})
	g.cyl(Vector3(0, 0, -2.1), Vector3(0, 0, -2.55), 0.07, 0.07, Color("d8dcd8"), {"k": "metal", "sides": 6}); g.lathe(Vector3(0, 0, -2.5), Vector3.FORWARD, [[0.0, 0.19], [0.1, 0.17], [0.5, 0.005]], Color("d8dcd8"), {"k": "metal", "sides": 4}); g.cyl(Vector3(0.24, 0.14, -0.1), Vector3(0.2, 0.12, -1.7), 0.06, 0.05, VERD, {"k": "metal", "m": true, "sides": 6})
	_gun(guns, y, g.node, 0.6); muzzles.append(_mount(g.node, Vector3(0, 0, -2.6)))
	var gy := _mount(self, Vector3(0, 2.62, 1.35)); var gb := _part("gunner", gy); gb.cyl(Vector3(0, -0.25, 0), Vector3(0, 0.1, 0), 0.42, 0.36, BRASS, {"k": "metal", "sides": 12}); gb.cyl(Vector3(0, 0.1, 0), Vector3(0, 0.34, 0), 0.1, 0.08, COPPER, {"k": "metal", "sides": 7}); gb.box(Vector3(0, 0.44, -0.2), Vector3(0.6, 0.4, 0.05), COPPER, {"k": "metal", "mot": VERD, "rot": Vector3(-8, 0, 0)})
	var gg := _part("gungun", gy, Vector3(0, 0.46, 0)); _harpoon_gun(gg); _gun(gunner_guns, gy, gg.node, 0.14); gunner_muzzles.append(_mount(gg.node, Vector3(0, 0, -1.1))); smoke_point = Vector3(0, 2.4, 1.8)

## A deep-water glider: slim pressure body between two long rippling sails, trailing hoses.
func _tid_mantle() -> void:
	var b := _part("body", self)
	b.loft([[-2.45, 0.26, 0.24, 0.95], [-2.2, 0.48, 0.42, 0.97], [-1.5, 0.66, 0.52, 1.0], [-0.3, 0.68, 0.52, 1.02], [0.9, 0.5, 0.4, 1.02], [1.7, 0.28, 0.24, 1.04], [2.0, 0.2, 0.17, 1.05]], COPPER, {"k": "metal", "s": true, "sides": 18, "c2": ABYSS, "mot": VERD, "ma": 0.75})
	for q in [[-1.5, 0.66, 0.52, 1.0], [-0.55, 0.69, 0.53, 1.02], [0.4, 0.6, 0.47, 1.02], [1.2, 0.42, 0.35, 1.03]]: b.loft([[q[0] - 0.06, q[1] + 0.03, q[2] + 0.03, q[3]], [q[0] + 0.06, q[1] + 0.03, q[2] + 0.03, q[3]]], BRASS.darkened(0.1), {"k": "metal", "sides": 18})
	b.loft([[-0.2, 0.71, 0.55, 1.02], [0.05, 0.69, 0.53, 1.02]], Color.WHITE, {"k": "team", "sides": 18})
	_porthole(b, Vector3(0, 0.98, -2.4), Vector3(0, 0.02, -1), 0.27); _porthole(b, Vector3(0.52, 1.24, -1.85), Vector3(0.9, 0.5, -0.5), 0.14, true)
	b.blob(Vector3(0, 1.42, -1.0), Vector3(0.34, 0.27, 0.5), Color("4b6a70"), {"k": "glass", "s": true, "sides": 14}); b.ring(Vector3(0, 1.45, -1.0), Vector3.RIGHT, 0.28, 0.03, BRASS, {"k": "metal", "seg": 14, "sides": 4}); b.blob(Vector3(0, 1.4, -0.95), Vector3(0.2, 0.18, 0.3), ABYSS, {"s": true, "sides": 8})
	for i in 3: b.leaf(Vector3(0, 1.45 - i * 0.12, 0.1 + i * 0.55), Vector3(58, 180, 0), 0.6 - i * 0.1, 0.18, CORAL)
	for sx in [-1.0, 1.0]:
		b.tube([Vector3(0.36 * sx, 0.6, -1.35), Vector3(0.46 * sx, 0.12, -1.3), Vector3(0.46 * sx, 0.06, 0.6), Vector3(0.34 * sx, 0.66, 0.8)], 0.05, 0.05, BRASS, {"k": "metal"})
		var parent: Node3D = self; var pos := Vector3(0.6 * sx, 1.0, -0.2); var edge := [[-1.35, 1.35], [-1.15, 1.5], [-0.6, 1.45], [0.35, 1.15]]
		for i in 3: # three hinged sail panels per side pass a ripple outward
			var w := _part("sail%d%s" % [i, "L" if sx < 0 else "R"], parent, pos); var a: Array = edge[i]; var c: Array = edge[i + 1]; var l := 1.04
			w.plate([Vector2(0, a[0]), Vector2(l * sx, c[0]), Vector2(l * sx, c[1]), Vector2(l * 0.5 * sx, (a[1] + c[1]) * 0.5 - 0.16), Vector2(0, a[1])], 0.05, CANVAS.lerp(ABYSS, i * 0.22), {"mot": Color("3f5559"), "ma": 0.6, "ms": 0.6})
			w.tube([Vector3(0, 0, a[0]), Vector3(l * sx, 0, c[0])], 0.1 - i * 0.022, 0.08 - i * 0.022, BRASS, {"k": "metal", "sides": 7}); w.tube([Vector3(0, 0.03, a[0]), Vector3(0, 0.03, a[1])], 0.055, 0.03, COPPER, {"k": "metal", "sides": 6}); w.tube([Vector3(0, 0.03, a[0]), Vector3(l * sx, 0.03, c[1])], 0.035, 0.02, COPPER, {"k": "metal", "sides": 5})
			for k in 2: w.cyl(Vector3((0.35 + 0.34 * k) * sx, 0.035, 0.75 - 0.3 * k), Vector3((0.35 + 0.34 * k) * sx, 0.05, 0.75 - 0.3 * k), 0.09 - 0.02 * i, 0.07 - 0.02 * i, TEAL, {"k": "glow", "sides": 8})
			if i == 1: w.plate([Vector2(0.3 * sx, -0.95), Vector2(0.62 * sx, -0.8), Vector2(0.62 * sx, 1.2), Vector2(0.3 * sx, 1.24)], 0.065, Color.WHITE, {"k": "team"})
			_wing(w.node, sx, [0.12, -0.04, -0.08][i], [0.1, 0.16, 0.22][i], 4.0, i * 0.9, i == 0, 0.08 if i == 0 else 0.0); parent = w.node; pos = Vector3(l * sx, 0, 0)
		b.lathe(Vector3(0.42 * sx, 0.86, 1.0), Vector3.BACK, [[0.0, 0.1], [0.15, 0.22], [0.5, 0.2], [0.62, 0.24], [0.62, 0.18], [0.3, 0.14]], BRASS, {"k": "metal", "sides": 10}); _flame(self, Vector3(0.42 * sx, 0.86, 1.55), Vector3.ZERO, 0.18, 1.5, TEAL)
		var gy := _mount(self, Vector3(0.44 * sx, 0.62, -1.55)); var g := _part("gun", gy); _harpoon_gun(g); _gun(guns, gy, g.node, 0.14); muzzles.append(_mount(g.node, Vector3(0, 0, -1.1)))
		for h in 2: # trailing hoses
			var hp: Node3D = self; var hpos := Vector3((0.09 + h * 0.1) * sx, 1.02 - h * 0.12, 1.9); var chain := []
			for i in 4:
				var t := _part("hose%d" % i, hp, hpos); t.cyl(Vector3.ZERO, Vector3(0, 0, 0.36), 0.05 - i * 0.008, 0.042 - i * 0.008, Color("2c2a2c") if i % 2 == 0 else COPPER_D, {"s": true, "sides": 6})
				if i == 3: t.blob(Vector3(0, 0, 0.38), Vector3.ONE * 0.03, EMBER, {"k": "glow", "sides": 6, "rings": 4})
				chain.append(t.node); hp = t.node; hpos = Vector3(0, 0, 0.35)
			_chain.append({"nodes": chain, "rate": 3.2, "phase": h * 1.7 + sx, "droop": 0.12})
	for i in 3: b.cyl(Vector3(-0.22 + i * 0.22, 0.42, -0.9), Vector3(-0.22 + i * 0.22, 0.42, -0.2), 0.1, 0.1, COPPER_D, {"k": "metal", "sides": 8})
	alt_muzzle = _mount(self, Vector3(0, 0.3, -0.5)); smoke_point = Vector3(0, 1.3, 0.8)
