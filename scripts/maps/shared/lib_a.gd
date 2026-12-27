extends RefCounted
## Geometry helpers shared by several map scripts. Every function takes the MapKit as `kit`.
var kit
var _circles: Array = []   # [x, z, r]
var _segs: Array = []      # [Vector2 a, Vector2 b, r]

func _init(k) -> void:
	kit = k

# ---- maths ----
static func ss(a: float, b: float, x: float) -> float:
	var t := clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)
static func lin(a: float, b: float, x: float) -> float:
	return clampf((x - a) / (b - a), 0.0, 1.0)
## Blend h to `level` inside radius r0, untouched beyond r1.
static func flat(h: float, x: float, z: float, cx: float, cz: float, r0: float, r1: float, level: float) -> float:
	var d := sqrt((x - cx) * (x - cx) + (z - cz) * (z - cz))
	return h if d >= r1 else lerpf(level, h, lin(r0, r1, d))
static func flat_rect(h: float, x: float, z: float, cx: float, cz: float, hx: float, hz: float, blend: float, level: float) -> float:
	var dx := maxf(absf(x - cx) - hx, 0.0); var dz := maxf(absf(z - cz) - hz, 0.0)
	var d := sqrt(dx * dx + dz * dz)
	return h if d >= blend else lerpf(level, h, d / blend)
static func seg_d(px: float, pz: float, a: Vector2, b: Vector2) -> float:
	var ab := b - a; var p := Vector2(px, pz)
	return p.distance_to(a + ab * clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0))
static func seg_t(px: float, pz: float, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	return clampf((Vector2(px, pz) - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
static func loc(base: Vector3, yaw: float, v: Vector3) -> Vector3:
	return base + Basis(Vector3.UP, yaw) * v
static func opt(o: Dictionary, more: Dictionary) -> Dictionary:
	var d := o.duplicate(); d.merge(more, true); return d
func vary(c: Color, amt := 0.08) -> Color:
	var k: float = 1.0 + kit.rng.randf_range(-amt, amt)
	return Color(clampf(c.r * k, 0, 1), clampf(c.g * k, 0, 1), clampf(c.b * k, 0, 1))
func rnd(a: float, b: float) -> float:
	return kit.rng.randf_range(a, b)

# ---- placement masks ----
func keep(x: float, z: float, r: float) -> void: _circles.append([x, z, r])
func keep_seg(a: Vector2, b: Vector2, r: float) -> void: _segs.append([a, b, r])
func clear(x: float, z: float, r := 0.0) -> bool:
	for c in _circles:
		if Vector2(x - c[0], z - c[1]).length() < c[2] + r: return false
	for s in _segs:
		if seg_d(x, z, s[0], s[1]) < s[2] + r: return false
	return true
## Marks posts and vehicle pads as keep-clear.
func keep_objectives(r_post := 7.0, r_pad := 5.5) -> void:
	for p in kit.posts: keep(p.pos.x, p.pos.z, r_post)
	for p in kit.vehicle_pads: keep(p.pos.x, p.pos.z, r_pad)

# ---- oriented pieces ----
static func _yp(a: Vector3, b: Vector3) -> Vector2:
	var d := (b - a).normalized()
	return Vector2(atan2(-d.x, -d.z), asin(clampf(d.y, -1, 1)))
## Square beam along the axis a-b.
func beam(a: Vector3, b: Vector3, w: float, t: float, color: Color, o := {}) -> void:
	var r := _yp(a, b)
	kit.box((a + b) / 2, Vector3(w, t, a.distance_to(b)), color, opt(o, {"yaw": r.x, "pitch": r.y}))
## Walkway whose TOP surface runs from a to b.
func slab(a: Vector3, b: Vector3, w: float, t: float, color: Color, o := {}) -> void:
	var r := _yp(a, b)
	var up := Basis.from_euler(Vector3(r.y, r.x, 0)) * Vector3.UP
	beam(a - up * t / 2, b - up * t / 2, w, t, color, o)
## Round tube along a-b. r1 = radius at b.
func tube(a: Vector3, b: Vector3, r0: float, r1: float, color: Color, o := {}) -> void:
	var d := (b - a).normalized()
	kit.cyl((a + b) / 2, r0, a.distance_to(b), color, opt(o, {"top_radius": r1, "yaw": atan2(d.x, d.z), "pitch": acos(clampf(d.y, -1, 1))}))
func rope(a: Vector3, b: Vector3, sag: float, n: int, w: float, color: Color, o := {}) -> void:
	var prev := a; var oo := opt({"collide": false}, o)
	for i in range(1, n + 1):
		var t := float(i) / n
		var p := a.lerp(b, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0)
		beam(prev, p, w, w, color, oo); prev = p
## Solid ramp from low point to high point (centre line of its surface), with tread lines.
func steps(low: Vector3, high: Vector3, w: float, color: Color, tread: Color, o := {}) -> void:
	var f := Vector2(high.x - low.x, high.z - low.z); var l := f.length(); var dy := high.y - low.y
	var yaw := atan2(-f.x, -f.y)
	var mid := (low + high) / 2; mid.y = low.y
	kit.ramp(mid, Vector3(w, dy, l), color, yaw, o)
	var depth: float = o.get("depth", 0.0)
	if depth > 0.0: kit.box(mid - Vector3(0, depth / 2, 0), Vector3(w, depth, l), color, {"yaw": yaw})
	var n := int(l / float(o.get("gap", 0.9)))
	var pitch := atan2(dy, l)
	for i in range(1, n):
		var p := low.lerp(high, float(i) / n)
		kit.box(p, Vector3(w * 0.94, 0.07, 0.28), tread, {"yaw": yaw, "pitch": pitch, "collide": false})
## Decorative post-and-rail edge (no collision, so nobody is trapped behind it).
func rail(a: Vector3, b: Vector3, h: float, color: Color, spacing := 3.0) -> void:
	var n := maxi(1, int(round(a.distance_to(b) / spacing)))
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		kit.box(p + Vector3(0, h / 2, 0), Vector3(0.14, h, 0.14), color, {"collide": false})
	beam(a + Vector3(0, h, 0), b + Vector3(0, h, 0), 0.12, 0.12, color, {"collide": false})
	beam(a + Vector3(0, h * 0.55, 0), b + Vector3(0, h * 0.55, 0), 0.08, 0.1, color, {"collide": false})
func arc_bridge(a: Vector3, b: Vector3, rise: float, n: int, w: float, t: float, color: Color, o := {}) -> Array:
	var pts := []
	for i in n + 1:
		var k := float(i) / n
		pts.append(a.lerp(b, k) + Vector3(0, rise * sin(PI * k), 0))
	for i in n: slab(pts[i], pts[i + 1] + (pts[i + 1] - pts[i]).normalized() * 0.12, w, t, vary(color, 0.05), o)
	return pts

# ---- buildings ----
## Wall centred at `base` (floor level), running along local X, with openings [[offset, width, y0, y1], ...] sorted by offset.
func wall(base: Vector3, yaw: float, length: float, h: float, th: float, openings: Array, color: Color, o := {}) -> void:
	var x := -length / 2
	for op in openings:
		var l: float = op[0] - op[1] / 2; var r: float = op[0] + op[1] / 2
		if l - x > 0.05: kit.box(loc(base, yaw, Vector3((x + l) / 2, h / 2, 0)), Vector3(l - x, h, th), color, opt(o, {"yaw": yaw}))
		if op[2] > 0.05: kit.box(loc(base, yaw, Vector3(op[0], op[2] / 2, 0)), Vector3(op[1], op[2], th), color, opt(o, {"yaw": yaw}))
		if h - op[3] > 0.05: kit.box(loc(base, yaw, Vector3(op[0], (h + op[3]) / 2, 0)), Vector3(op[1], h - op[3], th), color, opt(o, {"yaw": yaw}))
		x = r
	if length / 2 - x > 0.05: kit.box(loc(base, yaw, Vector3((x + length / 2) / 2, h / 2, 0)), Vector3(length / 2 - x, h, th), color, opt(o, {"yaw": yaw}))
## Hollow room. sides = 4 entries for local -Z, +X, +Z, -X: "wall" | "door" | "windows" | "open" | Array of openings.
## opts: roof(Color), floor(Color), th, trim(Color), roof_t, eave, no_roof
func room(base: Vector3, size: Vector3, yaw: float, color: Color, sides: Array, o := {}) -> void:
	var th: float = o.get("th", 0.4); var h := size.y
	var cfg := [[Vector3(0, 0, -size.z / 2 + th / 2), 0.0, size.x], [Vector3(size.x / 2 - th / 2, 0, 0), PI / 2, size.z - th * 2], [Vector3(0, 0, size.z / 2 - th / 2), 0.0, size.x], [Vector3(-size.x / 2 + th / 2, 0, 0), PI / 2, size.z - th * 2]]
	for i in 4:
		var s = sides[i]
		if s is String and s == "open": continue
		var l: float = cfg[i][2]; var op := []
		if s is Array: op = s
		elif s == "door": op = [[0.0, 3.0, 0.0, minf(3.1, h - 0.3)]]
		elif s == "windows":
			var n := maxi(1, int(l / 4.5))
			for k in n: op.append([-l / 2 + l * (k + 0.5) / n, 1.5, 1.1, 2.3])
		elif s == "door_windows":
			op = [[-l * 0.33, 1.4, 1.1, 2.3], [0.0, 3.0, 0.0, minf(3.1, h - 0.3)], [l * 0.33, 1.4, 1.1, 2.3]]
		wall(loc(base, yaw, cfg[i][0]), yaw + cfg[i][1], l, h, th, op, color)
		if o.has("trim"):
			for q in op:
				if q[2] < 0.1: kit.box(loc(base, yaw + 0.0, cfg[i][0]) + Basis(Vector3.UP, yaw + cfg[i][1]) * Vector3(q[0], q[3] + 0.12, 0), Vector3(q[1] + 0.5, 0.26, th + 0.3), o.trim, {"yaw": yaw + cfg[i][1], "collide": false})
	kit.box(loc(base, yaw, Vector3(0, -0.46, 0)), Vector3(size.x, 1.0, size.z), o.get("floor", color.darkened(0.25)), {"yaw": yaw})
	if not o.get("no_roof", false):
		var rt: float = o.get("roof_t", 0.4); var e: float = o.get("eave", 0.3)
		kit.box(loc(base, yaw, Vector3(0, h + rt / 2, 0)), Vector3(size.x + e * 2, rt, size.z + e * 2), o.get("roof", color.lightened(0.1)), {"yaw": yaw})
## Low wall ring around a flat roof, with optional gaps [side, offset, width].
func parapet(base: Vector3, size: Vector2, yaw: float, h: float, color: Color, gaps := []) -> void:
	var cfg := [[Vector3(0, 0, -size.y / 2), 0.0, size.x], [Vector3(size.x / 2, 0, 0), PI / 2, size.y], [Vector3(0, 0, size.y / 2), 0.0, size.x], [Vector3(-size.x / 2, 0, 0), PI / 2, size.y]]
	for i in 4:
		var op := []
		for g in gaps:
			if g[0] == i: op.append([g[1], g[2], 0.0, h])
		wall(loc(base, yaw, cfg[i][0]), yaw + cfg[i][1], cfg[i][2], h, 0.3, op, color)
func crates(pos: Vector3, n: int, color: Color, band: Color, s := 1.3) -> void:
	var yaw := rnd(0, TAU)
	for i in n:
		var sz := s * rnd(0.85, 1.1)
		var off := Vector3((i % 2) * s * 1.12, 0, int(i / 2.0) % 2 * s * 1.12) if i < 4 else Vector3(s * 0.55, s * 1.02, s * 0.5)
		var p := loc(pos, yaw, off) + Vector3(0, sz / 2, 0)
		if i < 4: p.y = kit.height(p.x, p.z) + sz / 2 - 0.05 if absf(kit.height(p.x, p.z) - pos.y) < 1.0 else p.y
		var y := yaw + rnd(-0.15, 0.15)
		kit.box(p, Vector3(sz, sz, sz), vary(color), {"yaw": y})
		kit.box(p, Vector3(sz * 1.03, sz * 0.14, sz * 1.03), band, {"yaw": y, "collide": false})
func barrels(pos: Vector3, n: int, color: Color, band: Color) -> void:
	for i in n:
		var a := TAU * i / maxi(n, 3) + pos.x
		var p := pos + Vector3(cos(a), 0, sin(a)) * (0.0 if n == 1 else 0.75)
		kit.cyl(p + Vector3(0, 0.65, 0), 0.5, 1.4, vary(color), {"sides": 9})
		kit.cyl(p + Vector3(0, 0.75, 0), 0.53, 0.14, band, {"sides": 9, "collide": false})
func rock(pos: Vector3, r: float, color: Color, o := {}) -> void:
	kit.blob(pos, Vector3(r * rnd(0.8, 1.25), r * rnd(0.6, 1.0), r * rnd(0.8, 1.25)), vary(color), opt({"sides": 6, "rings": 4, "yaw": rnd(0, TAU), "roll": rnd(-0.3, 0.3)}, o))

# ---- war debris ----
const BAG := Color("8b8878"); const CHAR := Color("35373a"); const LAMP := Color("ffb060")
func sandbags(pos: Vector3, yaw: float, length: float, rows := 3) -> void:
	kit.box(pos + Vector3(0, rows * 0.19, 0), Vector3(length, rows * 0.4, 0.75), BAG, {"yaw": yaw, "taper": 0.92})
	for r in rows:
		var n := int(length / 0.85)
		for i in n:
			var x := -length / 2 + (i + 0.5 + 0.25 * (r % 2)) * length / n
			kit.box(loc(pos, yaw, Vector3(x, 0.18 + r * 0.38, 0)), Vector3(0.78, 0.34, 0.92 - r * 0.08), vary(BAG, 0.16), {"yaw": yaw + rnd(-0.08, 0.08), "taper": 0.86, "collide": false})
func hedgehog(pos: Vector3, s := 1.0, c := Color("5d6166")) -> void:
	var y := rnd(0, TAU)
	for i in 3:
		var a := y + TAU * i / 3; var d := Vector3(cos(a) * 0.95, 1.0, sin(a) * 0.95) * s
		beam(pos + Vector3(-d.x, -0.1, -d.z), pos + Vector3(d.x, 1.75 * s, d.z), 0.24 * s, 0.24 * s, vary(c), {"collide": i == 0})
	kit.box(pos + Vector3(0, 0.8 * s, 0), Vector3(0.7, 0.7, 0.7) * s, c, {"yaw": y})
func bare_tree(b: Vector3, h: float, r: float, bark: Color, limbs := 5, snap := false) -> void:
	var lean := Vector3(rnd(-1, 1), 0, rnd(-1, 1)) * h * 0.08; var top := b + lean + Vector3(0, h, 0)
	tube(b - Vector3(0, 0.8, 0), top, r, r * (0.6 if snap else 0.22), bark, {"sides": 6})
	for i in 3:
		var a := TAU * i / 3 + b.x
		tube(b + Vector3(0, r * 1.5, 0), b + Vector3(cos(a) * r * 2.6, -0.4, sin(a) * r * 2.6), r * 0.55, r * 0.2, bark, {"sides": 4, "collide": false})
	if snap:
		for i in 4: kit.cyl(top + Vector3(rnd(-0.4, 0.4) * r, rnd(0.2, 0.8), rnd(-0.4, 0.4) * r), r * 0.22, rnd(1.0, 2.4), bark.lightened(0.18), {"sides": 4, "top_radius": 0.01, "collide": false, "roll": rnd(-0.3, 0.3)})
		limbs = limbs / 2
	for i in limbs:
		var t := lerpf(0.42, 0.94, float(i) / maxi(limbs, 1)); var a := i * 2.4 + b.z; var l := h * rnd(0.22, 0.4) * (1.25 - t * 0.6)
		var p := b + lean * t + Vector3(0, h * t, 0); var q := p + Vector3(cos(a) * l, l * rnd(0.25, 0.7), sin(a) * l); var w := r * (1.0 - t * 0.7) * 0.6
		tube(p, q, w, w * 0.45, bark, {"sides": 4, "collide": false})
		for k in 2:
			var a2 := a + (0.8 if k == 0 else -0.9); var m := p.lerp(q, 0.55 + 0.4 * k)
			tube(m, m + Vector3(cos(a2) * l * 0.5, l * rnd(0.15, 0.5), sin(a2) * l * 0.5), w * 0.42, 0.03, bark, {"sides": 3, "collide": false})
func log_(a: Vector3, b: Vector3, r: float, bark: Color) -> void:
	tube(a, b, r, r * 0.85, bark, {"sides": 7}); var d := (b - a).normalized()
	tube(a - d * 0.03, a, r * 0.9, r * 0.9, bark.lightened(0.25), {"sides": 7, "collide": false})
static var _smoke_mesh: QuadMesh
## Drifting smoke column: one particle node (one draw call), visual only.
func smoke(pos: Vector3, h: float, r: float, c := Color("23262a")) -> void:
	if _smoke_mesh == null:
		var g := Gradient.new(); g.set_color(0, Color(1, 1, 1, 0.75)); g.set_color(1, Color(1, 1, 1, 0)); g.add_point(0.45, Color(1, 1, 1, 0.42))
		var gt := GradientTexture2D.new(); gt.gradient = g; gt.fill = GradientTexture2D.FILL_RADIAL; gt.fill_from = Vector2(0.5, 0.5); gt.fill_to = Vector2(0.5, 0.02); gt.width = 64; gt.height = 64
		var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.albedo_texture = gt
		m.vertex_color_use_as_albedo = true; m.vertex_color_is_srgb = true; m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_smoke_mesh = QuadMesh.new(); _smoke_mesh.size = Vector2(2, 2); _smoke_mesh.material = m
	var p := CPUParticles3D.new(); p.mesh = _smoke_mesh; p.amount = 26; p.lifetime = 9.0; p.preprocess = 9.0; p.position = pos
	p.direction = Vector3(0.25, 1, 0.1); p.spread = 6.0; p.gravity = Vector3(0.12, 0, 0.05); p.initial_velocity_min = h / 9.5; p.initial_velocity_max = h / 8.0
	p.angle_max = 360.0; p.scale_amount_min = r * 0.9; p.scale_amount_max = r * 1.3
	var sc := Curve.new(); sc.max_value = 4.0; sc.add_point(Vector2(0, 0.5)); sc.add_point(Vector2(1, 3.4)); p.scale_amount_curve = sc
	var ramp := Gradient.new(); ramp.set_color(0, Color(c, 0.0)); ramp.set_color(1, Color(c.lightened(0.3), 0.0)); ramp.add_point(0.12, Color(c, 0.85)); ramp.add_point(0.6, Color(c.lightened(0.15), 0.45)); p.color_ramp = ramp
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; p.visibility_aabb = AABB(Vector3(-h, -4, -h), Vector3(h * 2, h * 1.6, h * 2))
	kit.root.add_child(p)
func fire(pos: Vector3, s := 1.0) -> void:
	for i in 4: kit.cyl(pos + Vector3(rnd(-0.5, 0.5), 0.45, rnd(-0.5, 0.5)) * s, 0.28 * s, rnd(0.8, 1.5) * s, Color("ff7a24") if i % 2 else Color("ffb84a"), {"mat": "glow", "collide": false, "sides": 5, "top_radius": 0.0})
	kit.light(pos + Vector3(0, 1.6, 0), Color("ff8a3c"), 12.0 * s, 2.2)
## Burnt-out hull: slab-sided carrier with peeled plates. Solid cover about 2.4 m high.
func wreck(pos: Vector3, yaw: float, burning := false) -> void:
	var c: Color = vary(CHAR.lightened(0.12)); var up := Vector3(0, 1, 0)
	kit.box(pos + up * 1.0, Vector3(3.0, 1.5, 6.2), c, {"yaw": yaw, "roll": 0.08}); kit.box(loc(pos, yaw, Vector3(0.2, 2.1, -0.6)), Vector3(2.3, 1.1, 3.0), c.darkened(0.15), {"yaw": yaw + 0.12, "roll": 0.1, "taper": 0.75})
	for s: float in [-1.0, 1.0]:
		for i in 4: kit.cyl(loc(pos, yaw, Vector3(s * 1.7, 0.5, -2.3 + i * 1.5)), 0.6, 0.5, CHAR, {"yaw": yaw, "roll": PI / 2, "sides": 8, "collide": false})
	kit.box(loc(pos, yaw, Vector3(-1.9, 1.3, 2.5)), Vector3(0.12, 1.9, 1.6), Color("6f5648"), {"yaw": yaw + 0.5, "roll": 0.5, "collide": false})
	kit.box(loc(pos, yaw, Vector3(0.6, 1.95, 2.3)), Vector3(1.8, 0.12, 1.5), Color("7a5c4a"), {"yaw": yaw, "pitch": 0.6, "collide": false})
	if burning: fire(loc(pos, yaw, Vector3(0, 1.8, 1.6)), 0.8); smoke(loc(pos, yaw, Vector3(0, 3, 1.6)), 26, 1.5)
func rubble(pos: Vector3, r: float, n: int, c: Color) -> void:
	for i in n:
		var a := i * 2.4; var d := r * sqrt((i + 0.5) / n); var s := rnd(0.4, 1.1) * (1.4 - d / r * 0.7)
		kit.box(pos + Vector3(cos(a) * d, s * 0.3, sin(a) * d), Vector3(s * 1.5, s, s * 1.1), vary(c, 0.14), {"yaw": rnd(0, TAU), "pitch": rnd(-0.5, 0.5), "roll": rnd(-0.4, 0.4), "collide": s > 0.8})
func lamp(pos: Vector3, h: float, c: Color = LAMP, lit := false) -> void:
	kit.cyl(pos + Vector3(0, h / 2, 0), 0.11, h, CHAR, {"sides": 5}); kit.box(pos + Vector3(0.35, h, 0), Vector3(1.0, 0.16, 0.36), CHAR, {"collide": false})
	kit.box(pos + Vector3(0.6, h - 0.14, 0), Vector3(0.45, 0.12, 0.28), c, {"mat": "glow", "collide": false})
	if lit: kit.light(pos + Vector3(0.6, h - 0.6, 0), c, 13.0, 1.8)
func crater(x: float, z: float, r: float, c: Color) -> void: # raised lip of thrown earth, usable as low cover
	for i in 7:
		var a := TAU * i / 7 + x
		if i == 2: continue
		kit.box(kit.on_ground(x + cos(a) * r, z + sin(a) * r, 0.15), Vector3(1.3, 1.1, r * 0.95), vary(c, 0.12), {"yaw": -a, "roll": rnd(-0.2, 0.2), "taper": 0.5})
