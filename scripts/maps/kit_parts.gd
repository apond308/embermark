extends RefCounted
## Shared building parts for map scripts, layered on MapKit. Usage: var p = preload("res://scripts/maps/kit_parts.gd").new(kit)
const MAX_SLOPE := 0.7 # tan(35 degrees)
var k
var noise := FastNoiseLite.new()
var pads: Array = []  # flattened discs: [x, z, radius, height, blend]
var roads: Array = [] # flattened strips: [from:Vector3, to:Vector3, half_width, blend]
var cuts: Array = []  # trenches: [from, to, half_width, blend, depth], relative to the ground
var craters: Array = [] # [x, z, radius, depth]
var _grid := PackedFloat32Array()
var _gn := 0
var _gs := 0.0
var _half := 0.0

func _init(kit) -> void:
	k = kit
	noise.seed = 11; noise.frequency = 0.02; noise.fractal_octaves = 3

# ---------- small helpers ----------
func rf(a: float, b: float) -> float: return k.rng.randf_range(a, b)
func vary(c: Color, amt := 0.1) -> Color:
	var f := rf(-amt, amt)
	return c.lightened(f) if f > 0.0 else c.darkened(-f)
static func polar(r: float, a: float, y := 0.0) -> Vector3: return Vector3(cos(a) * r, y, sin(a) * r)
static func at(c: Vector3, yaw: float, l: Vector3) -> Vector3: return c + Basis(Vector3.UP, yaw) * l
func g(x: float, z: float, lift := 0.0) -> Vector3: return k.on_ground(x, z, lift)
func with(o: Dictionary, extra: Dictionary) -> Dictionary:
	var d := o.duplicate(); d.merge(extra, true); return d

# ---------- terrain ----------
func pad(x: float, z: float, r: float, h: float, blend := 6.0) -> void: pads.append([x, z, r, h, blend])
func road(a: Vector3, b: Vector3, half_w: float, blend := 5.0) -> void: roads.append([a, b, half_w, blend])

func trench(pts: Array, half_w := 1.5, depth := 1.7, blend := 1.6) -> void:
	for i in pts.size() - 1: cuts.append([pts[i], pts[i + 1], half_w, blend, depth])
func crater(x: float, z: float, r: float, depth: float) -> void: craters.append([x, z, r, depth])
func _apply_cuts() -> void:
	if cuts.is_empty() and craters.is_empty(): return
	var low := PackedFloat32Array(); low.resize(_grid.size())
	for q in cuts:
		var a: Vector2 = q[0]; var ab: Vector2 = q[1] - a; var ll := maxf(ab.length_squared(), 0.01); var m: float = q[2] + q[3]
		for iz in range(_ix(minf(a.y, a.y + ab.y) - m), _ix(maxf(a.y, a.y + ab.y) + m) + 1):
			for ix in range(_ix(minf(a.x, a.x + ab.x) - m), _ix(maxf(a.x, a.x + ab.x) + m) + 1):
				var pt := Vector2(-_half + ix * _gs, -_half + iz * _gs) - a; var d := (pt - ab * clampf(pt.dot(ab) / ll, 0, 1)).length()
				if d < m: low[iz * _gn + ix] = maxf(low[iz * _gn + ix], q[4] * (1.0 - smoothstep(q[2], m, d)))
	for q in craters:
		var m: float = q[2] * 1.5
		for iz in range(_ix(q[1] - m), _ix(q[1] + m) + 1):
			for ix in range(_ix(q[0] - m), _ix(q[0] + m) + 1):
				var d: float = Vector2(-_half + ix * _gs - q[0], -_half + iz * _gs - q[1]).length() / q[2]
				if d < 1.5: low[iz * _gn + ix] += q[3] * ((1.0 - d * d) if d < 1.0 else -0.35 * sin((d - 1.0) * TAU))
	for i in _grid.size(): _grid[i] -= low[i]
## Is (x,z) on a road, pad or trench? margin in metres.
func busy(x: float, z: float, margin: float) -> bool:
	for q in pads:
		if Vector2(x - q[0], z - q[1]).length() < q[2] + margin * 0.5: return true
	for q in roads:
		if _seg_d(x, z, q[0].x, q[0].z, q[1].x, q[1].z) < q[2] + margin * 0.4: return true
	for q in cuts:
		if _seg_d(x, z, q[0].x, q[0].y, q[1].x, q[1].y) < q[2] + margin * 0.5: return true
	return false
func road_d(x: float, z: float) -> float:
	var m := 999.0
	for q in roads: m = minf(m, _seg_d(x, z, q[0].x, q[0].z, q[1].x, q[1].z))
	return m
func cut_d(x: float, z: float) -> float:
	var m := 999.0
	for q in cuts: m = minf(m, _seg_d(x, z, q[0].x, q[0].y, q[1].x, q[1].y))
	return m
static func _seg_d(x: float, z: float, ax: float, az: float, bx: float, bz: float) -> float:
	var ab := Vector2(bx - ax, bz - az); var pt := Vector2(x - ax, z - az)
	return (pt - ab * clampf(pt.dot(ab) / maxf(ab.length_squared(), 0.01), 0, 1)).length()

## Terrain through a cached grid: fn runs once per vertex, roads then pads are cut into it, props sit exactly on the surface.
func terrain(size: float, cells: int, fn: Callable, color_fn: Callable) -> void:
	_gn = cells + 1; _gs = size / cells; _half = size / 2.0
	_grid.resize(_gn * _gn)
	for iz in _gn:
		for ix in _gn:
			var x := -_half + ix * _gs; var z := -_half + iz * _gs
			_grid[iz * _gn + ix] = fn.call(x, z)
	for q in roads:
		var a: Vector3 = q[0]; var b: Vector3 = q[1]; var ab := Vector2(b.x - a.x, b.z - a.z); var ll := ab.length_squared(); var m: float = q[2] + q[3]
		for iz in range(_ix(minf(a.z, b.z) - m), _ix(maxf(a.z, b.z) + m) + 1):
			for ix in range(_ix(minf(a.x, b.x) - m), _ix(maxf(a.x, b.x) + m) + 1):
				var pt := Vector2(-_half + ix * _gs - a.x, -_half + iz * _gs - a.z)
				var t := clampf(pt.dot(ab) / ll, 0, 1); var d := (pt - ab * t).length()
				if d < m: _grid[iz * _gn + ix] = lerpf(lerpf(a.y, b.y, t), _grid[iz * _gn + ix], smoothstep(q[2], m, d))
	_apply_cuts()
	for q in pads:
		var m2: float = q[2] + q[4]
		for iz in range(_ix(q[1] - m2), _ix(q[1] + m2) + 1):
			for ix in range(_ix(q[0] - m2), _ix(q[0] + m2) + 1):
				var d := Vector2(-_half + ix * _gs - q[0], -_half + iz * _gs - q[1]).length()
				if d < m2: _grid[iz * _gn + ix] = lerpf(q[3], _grid[iz * _gn + ix], smoothstep(q[2], m2, d))
	k.terrain(size, cells, _sampler(_grid, _gn, _gs, _half), color_fn)
func _ix(v: float) -> int: return clampi(roundi((v + _half) / _gs), 0, _gn - 1)
## Static lambda over copied data: stays valid after this helper is freed, so kit.height() keeps working during the match.
static func _sampler(grid: PackedFloat32Array, gn: int, gs: float, half: float) -> Callable:
	return func(x: float, z: float) -> float:
		var fx := clampf((x + half) / gs, 0, gn - 1.001); var fz := clampf((z + half) / gs, 0, gn - 1.001)
		var ix := int(fx + 0.0005); var iz := int(fz + 0.0005); var tx := clampf(fx - ix, 0, 1); var tz := clampf(fz - iz, 0, 1)
		var i := iz * gn + ix; var jx := 1 if ix < gn - 1 else 0; var jz := gn if iz < gn - 1 else 0
		return lerpf(lerpf(grid[i], grid[i + jx], tx), lerpf(grid[i + jz], grid[i + jz + jx], tx), tz)

## Single-sided triangle facing `want`.
func tri(a: Vector3, b: Vector3, c: Vector3, want: Vector3, col: Color, mat := "solid") -> void:
	var n := (c - a).cross(b - a).normalized()
	if n.dot(want) < 0.0: k._tri(a, c, b, -n, col, mat)
	else: k._tri(a, b, c, n, col, mat)

## Ceiling seen only from below, so overhead views stay clear. fn(x,z)->height ; skip where it returns above 900.
func ceiling(size: float, cells: int, fn: Callable, color_fn: Callable) -> void:
	var s := size / cells
	for iz in cells:
		for ix in cells:
			var x := -size / 2 + ix * s; var z := -size / 2 + iz * s
			var a := Vector3(x, fn.call(x, z), z); var b := Vector3(x + s, fn.call(x + s, z), z)
			var c := Vector3(x + s, fn.call(x + s, z + s), z + s); var d := Vector3(x, fn.call(x, z + s), z + s)
			if maxf(maxf(a.y, b.y), maxf(c.y, d.y)) > 900.0: continue
			tri(a, b, c, Vector3.DOWN, color_fn.call(x, z, a.y), "solid"); tri(a, c, d, Vector3.DOWN, color_fn.call(x + s, z, c.y), "solid")

# ---------- solids ----------
## Box from footprint corners, top height and thickness.
func slab(x0: float, z0: float, x1: float, z1: float, top: float, thick: float, col: Color, o := {}) -> void:
	k.box(Vector3((x0 + x1) / 2, top - thick / 2, (z0 + z1) / 2), Vector3(absf(x1 - x0), thick, absf(z1 - z0)), col, o)
## Solid walkable incline from the middle of the low edge to the middle of the high edge.
func incline(from: Vector3, to: Vector3, w: float, col: Color, o := {}) -> void:
	_sloped(from, to, w, col, o.get("sink", 1.5), true, o)
## Sloped or level walkway of constant thickness. opts: rail(Color), thick
func plank(from: Vector3, to: Vector3, w: float, col: Color, o := {}) -> void:
	_sloped(from, to, w, col, o.get("thick", 0.4), false, o)
	if o.has("rail"):
		var d := to - from; var side := Vector3(-d.z, 0, d.x).normalized() * (w / 2 - 0.08); var n := maxi(1, int(d.length() / 3.0))
		for s: float in [-1.0, 1.0]:
			for i in n + 1: k.box(from.lerp(to, float(i) / n) + side * s + Vector3.UP * 0.5, Vector3(0.12, 1.0, 0.12), o.rail, {"collide": false})
			_sloped(from + side * s + Vector3.UP, to + side * s + Vector3.UP, 0.14, o.rail, 0.95 if o.get("solid_rail", false) else 0.14, false, {"steep": true})
func _sloped(from: Vector3, to: Vector3, w: float, col: Color, thick: float, solid: bool, o: Dictionary) -> void:
	var d := to - from; var run := Vector2(d.x, d.z).length(); var sl := d.y / maxf(run, 0.01)
	if absf(sl) > MAX_SLOPE and not o.get("steep", false): push_warning("slope too steep %.1f deg at %s" % [rad_to_deg(atan(sl)), from])
	if solid: # start slightly underground so there is no lip
		var e := 0.35; from -= Vector3(d.x, d.y, d.z) / maxf(run, 0.01) * e; run += e; d = to - from
	var x := w / 2; var b0 := -thick; var b1 := (-thick if solid else d.y - thick)
	var q := [Vector3(-x, b0, 0), Vector3(x, b0, 0), Vector3(x, b1, -run), Vector3(-x, b1, -run), Vector3(-x, 0, 0), Vector3(x, 0, 0), Vector3(x, d.y, -run), Vector3(-x, d.y, -run)]
	k._convex(q, [[0, 1, 2, 3], [4, 5, 6, 7], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]], from, Color(col, 0.5), with(o, {"yaw": atan2(-d.x, -d.z), "top": Color(o.get("top", col), 0.5)}), 1, Vector3.ZERO)

## Annular sector slab. y0->y1 lets it climb (spiral ramps). opts: thick, segs + box opts
func arc(c: Vector3, r0: float, r1: float, a0: float, a1: float, y0: float, y1: float, col: Color, o := {}) -> void:
	var n: int = o.get("segs", maxi(1, ceili(absf(a1 - a0) * r1 / 4.0))); var th: float = o.get("thick", 0.6)
	var inner := absf(y1 - y0) / maxf(absf(a1 - a0) * (r0 + r1) * 0.5, 0.01)
	if inner > MAX_SLOPE: push_warning("arc too steep at %s" % c)
	for i in n:
		var a := lerpf(a0, a1, float(i) / n); var b := lerpf(a0, a1, float(i + 1) / n); var ya := lerpf(y0, y1, float(i) / n); var yb := lerpf(y0, y1, float(i + 1) / n)
		var q := [polar(r0, a, ya - th), polar(r1, a, ya - th), polar(r1, b, yb - th), polar(r0, b, yb - th), polar(r0, a, ya), polar(r1, a, ya), polar(r1, b, yb), polar(r0, b, yb)]
		var cc: Color = vary(col, o.get("vary", 0.03))
		if o.get("mat", "solid") == "solid": cc.a = 0.5
		k._convex(q, [[0, 1, 2, 3], [4, 5, 6, 7], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]], c, cc, o, 1, Vector3.ZERO)

## Straight wall between two base points. openings: [distance to centre, width, bottom, top]
func wall(a: Vector3, b: Vector3, h: float, t: float, col: Color, openings := [], o := {}) -> void:
	var d := b - a; var L := Vector2(d.x, d.z).length(); var yaw := atan2(-d.z, d.x); var u := d / L; var cur := 0.0
	var ops := openings.duplicate(); ops.sort_custom(func(p, q): return p[0] < q[0])
	var seg := func(s0: float, s1: float, y0: float, y1: float) -> void:
		if s1 - s0 > 0.02 and y1 - y0 > 0.02: k.box(a + u * (s0 + s1) / 2 + Vector3.UP * (y0 + y1) / 2, Vector3(s1 - s0, y1 - y0, t), col, with(o, {"yaw": yaw}))
	for w in ops:
		var s0: float = w[0] - w[1] / 2; var s1: float = w[0] + w[1] / 2
		seg.call(cur, s0, 0.0, h); seg.call(s0, s1, 0.0, w[2]); seg.call(s0, s1, w[3], h); cur = s1
	seg.call(cur, L, 0.0, h)

## Curved wall. gaps: [angle, width m, height m]; windows: [sill, top] applied to every other segment when set
func arc_wall(c: Vector3, r: float, a0: float, a1: float, h: float, t: float, col: Color, gaps := [], o := {}) -> void:
	var n: int = o.get("segs", maxi(3, ceili(absf(a1 - a0) * r / 3.0))); var L := absf(a1 - a0) / n * (r + t / 2) + 0.02
	for i in n:
		var a := lerpf(a0, a1, (i + 0.5) / n); var y0 := 0.0
		for q in gaps:
			if absf(angle_difference(a, q[0])) * r < q[1] / 2: y0 = q[2]
		if y0 >= h: continue
		var yaw := -a + PI / 2; var cc := vary(col, o.get("vary", 0.04))
		if y0 == 0.0 and o.has("windows") and i % 2 == 0:
			var w: Array = o.windows
			k.box(c + polar(r, a, w[0] / 2), Vector3(L, w[0], t), cc, with(o, {"yaw": yaw}))
			k.box(c + polar(r, a, (w[1] + h) / 2), Vector3(L, h - w[1], t), cc, with(o, {"yaw": yaw}))
			if o.has("glass"): k.box(c + polar(r, a, (w[0] + w[1]) / 2), Vector3(L, w[1] - w[0], 0.12), o.glass, {"yaw": yaw, "mat": "glass"})
		else: k.box(c + polar(r, a, (y0 + h) / 2), Vector3(L, h - y0, t), cc, with(o, {"yaw": yaw}))

## Rectangular building on a flat floor at c. opts: doors("nsew" letters), roof("flat"|"gable"|""), roof_col, floor_col, t, door_w, win(bool), trim
func house(c: Vector3, size: Vector3, yaw: float, col: Color, o := {}) -> void:
	var x := size.x / 2; var z := size.z / 2; var t: float = o.get("t", 0.4); var doors: String = o.get("doors", "s"); var dw: float = o.get("door_w", 2.6)
	var rc: Color = o.get("roof_col", col.darkened(0.3)); var h := size.y
	k.box(c + Vector3.UP * -0.7, Vector3(size.x, 1.5, size.z), o.get("floor_col", col.darkened(0.25)), {"yaw": yaw})
	var sides := {"n": [Vector3(x, 0, -z), Vector3(-x, 0, -z), size.x], "s": [Vector3(-x, 0, z), Vector3(x, 0, z), size.x], "e": [Vector3(x, 0, z - t), Vector3(x, 0, -z + t), size.z - t * 2], "w": [Vector3(-x, 0, -z + t), Vector3(-x, 0, z - t), size.z - t * 2]}
	for s: String in sides:
		var q: Array = sides[s]; var L: float = q[2]; var ops := []
		var inn: Vector3 = {"n": Vector3(0, 0, t / 2), "s": Vector3(0, 0, -t / 2), "e": Vector3(-t / 2, 0, 0), "w": Vector3(t / 2, 0, 0)}[s]
		if doors.contains(s): ops.append([L / 2, dw, 0.0, 3.0])
		if o.get("win", true):
			for f: float in ([0.18, 0.82] if doors.contains(s) else [0.3, 0.7]):
				if L > 7.0: ops.append([L * f, 1.4, 1.2, 2.4])
		wall(at(c, yaw, q[0] + inn), at(c, yaw, q[1] + inn), h, t, vary(col, 0.05), ops)
		if o.has("trim") and doors.contains(s):
			var mid: Vector3 = (q[0] + q[1]) / 2; k.box(at(c, yaw, mid + Vector3.UP * 3.15), Vector3(dw + 0.8, 0.3, t + 0.5) if s in "ns" else Vector3(t + 0.5, 0.3, dw + 0.8), o.trim, {"yaw": yaw, "collide": false})
	match o.get("roof", "flat"):
		"flat": k.box(at(c, yaw, Vector3(0, h + 0.2, 0)), Vector3(size.x + 0.6, 0.4, size.z + 0.6), rc, {"yaw": yaw})
		"gable":
			var xx := x + 0.6; var zz := z + 0.6; var rh: float = o.get("roof_h", size.x * 0.35)
			k._convex([Vector3(-xx, 0, -zz), Vector3(xx, 0, -zz), Vector3(xx, 0, zz), Vector3(-xx, 0, zz), Vector3(0, rh, -zz), Vector3(0, rh, zz)], [[0, 1, 2, 3], [0, 1, 4], [2, 3, 5], [1, 2, 5, 4], [3, 0, 4, 5]], at(c, yaw, Vector3(0, h, 0)), Color(rc, 0.25), {"yaw": yaw}, 1, Vector3.ZERO)

# ---------- props ----------
func rock(pos: Vector3, s: float, col: Color, o := {}) -> void: # angular shattered stone
	var n := 6; var q := []; var yaw := rf(0, TAU); var h := s * rf(0.9, 1.7); var lean := polar(s * rf(0, 0.35), rf(0, TAU))
	for ring in [[-0.35, 1.0], [0.35, rf(0.8, 1.05)], [1.0, rf(0.3, 0.6)]]:
		for i in n: q.append(polar(s * ring[1] * rf(0.78, 1.15), TAU * i / n, h * ring[0] + (rf(-0.1, 0.1) * s if ring[0] > 0 else 0.0)) + lean * maxf(ring[0], 0))
	var f := [[0, 1, 2, 3, 4, 5], [12, 13, 14, 15, 16, 17]]
	for j in 2:
		for i in n: f.append([j * n + i, j * n + (i + 1) % n, (j + 1) * n + (i + 1) % n, (j + 1) * n + i])
	k._convex(q, f, pos, vary(col, 0.12), with(o, {"yaw": yaw}), 1, Vector3.ZERO)
## Bare black tree: trunk and forked limbs. No collision above the trunk.
func dead_tree(pos: Vector3, h: float, col := Color("26262a")) -> void:
	var lean := polar(h * rf(0.05, 0.22), rf(0, TAU)); var top := pos + lean + Vector3.UP * h
	var w := h * 0.035 + 0.1; limb(pos - Vector3.UP * 0.4, top, w * 1.5, w * 0.35, col, {"sides": 5})
	for i in 5:
		var t := rf(0.4, 0.95); var b := pos.lerp(top, t); var a := TAU * i / 5.0 + rf(-0.5, 0.5); var l := h * rf(0.2, 0.42) * (1.25 - t)
		var e := b + polar(l, a, l * rf(0.35, 0.9)); beam(b, e, w * 0.6, col, {"collide": false})
		beam(b.lerp(e, 0.6), b.lerp(e, 0.6) + polar(l * 0.5, a + rf(-1.0, 1.0), l * rf(0.2, 0.6)), w * 0.35, col, {"collide": false})
## Living broadleaf tree: solid trunk, forked limbs and overlapping leaf masses. Leaves never block movement or shots.
func leaf_tree(pos: Vector3, h: float, leaf: Color, bark := Color("5a4230")) -> void:
	var top := pos + polar(h * rf(0.02, 0.1), rf(0, TAU)) + Vector3.UP * h * 0.72; var w := h * 0.028 + 0.14
	limb(pos - Vector3.UP * 0.5, top, w * 1.5, w * 0.6, bark, {"sides": 7})
	for i in 3: var a := TAU * i / 3.0 + rf(-0.4, 0.4); limb(pos + Vector3.UP * w * 1.6, pos + polar(w * 4.0, a, -0.3), w * 0.8, w * 0.25, bark, {"sides": 5, "collide": false})
	for i in 5:
		var a := TAU * i / 5.0 + rf(-0.4, 0.4); var b := pos.lerp(top, rf(0.6, 0.95)); var e := b + polar(h * rf(0.16, 0.26), a, h * rf(0.06, 0.18))
		limb(b, e, w * 0.5, w * 0.2, bark, {"sides": 5, "collide": false}); rock(e - Vector3.UP * h * 0.04, h * rf(0.13, 0.19), leaf.darkened(rf(0.0, 0.25)), {"collide": false})
	rock(top - Vector3.UP * h * 0.04, h * rf(0.18, 0.24), leaf.lightened(0.08), {"collide": false})
## Fern: a ring of broad arching fronds.
func fern(pos: Vector3, s: float, col: Color) -> void:
	var a0 := rf(0, TAU)
	for i in 6:
		var a := a0 + TAU * i / 6.0; var c := vary(col, 0.14); var side := polar(s * 0.16, a + PI / 2); var mid := pos + polar(s * 0.5, a, s * rf(0.45, 0.6)); var tip := pos + polar(s * rf(0.95, 1.15), a, s * 0.2)
		k._tri(pos, mid - side, mid + side, Vector3.UP, c, "solid"); k._tri(mid - side, tip, mid + side, Vector3.UP, c.lightened(0.08), "solid")
		k._tri(pos, mid + side, mid - side, Vector3.UP, c, "solid"); k._tri(mid + side, tip, mid - side, Vector3.UP, c, "solid")
## Two or three courses of sandbags between two ground points.
func sandbags(a: Vector3, b: Vector3, courses := 3, col := Color("6f7378")) -> void:
	var L := a.distance_to(b); var n := maxi(1, int(L / 0.95)); var yaw := atan2(-(b - a).z, (b - a).x)
	for c in courses:
		for i in n - (c % 2):
			var t := (i + 0.5 + (c % 2) * 0.5) / n; var q := a.lerp(b, t)
			k.box(q + Vector3.UP * (0.2 + c * 0.38), Vector3(L / n * 0.97, 0.4, 0.75 - c * 0.08), vary(col, 0.14), {"yaw": yaw + rf(-0.07, 0.07), "collide": false})
	k.box((a + b) / 2 + Vector3.UP * courses * 0.19, Vector3(L, courses * 0.4, 0.65), col.darkened(0.4), {"yaw": yaw})
## Crossed steel beams that stop vehicles and give thin cover.
func hedgehog(pos: Vector3, s := 1.5, col := Color("4a4e54")) -> void:
	var y := rf(0, TAU)
	for i in 3:
		var a := y + TAU * i / 3.0; beam(pos + polar(s * 0.75, a, 0.0), pos + polar(s * 0.75, a + PI, s * 1.05), 0.22, vary(col), {"collide": i == 0})
## Burnt-out hull: slab body, torn plates, broken wheels, optional smoke.
func wreck(pos: Vector3, yaw: float, s := 1.0, smoking := false, col := Color("3a3d42")) -> void:
	var w := func(l: Vector3) -> Vector3: return at(pos, yaw, l * s)
	k.box(w.call(Vector3(0, 0.95, 0)), Vector3(2.7, 1.3, 5.4) * s, col, {"yaw": yaw, "roll": 0.1, "pitch": -0.05, "top": col.lightened(0.12)})
	k.box(w.call(Vector3(0.1, 1.95, 0.9)), Vector3(2.1, 1.1, 2.2) * s, col.darkened(0.2), {"yaw": yaw + 0.25, "roll": 0.16, "taper": 0.75})
	for q in [[-1.5, -1.7], [1.5, -1.6], [-1.5, 1.7], [1.5, 1.8]]: k.cyl(w.call(Vector3(q[0], 0.5, q[1])), 0.75 * s, 0.45 * s, Color("202226"), {"sides": 9, "yaw": yaw, "roll": PI / 2 + rf(-0.25, 0.25), "collide": false})
	for i in 5: k.box(w.call(Vector3(rf(-2.6, 2.6), rf(0.1, 0.3), rf(-3.8, 3.8))), Vector3(rf(0.6, 1.5), 0.12, rf(0.5, 1.2)) * s, vary(col, 0.2), {"yaw": rf(0, 3), "roll": rf(-0.4, 0.4), "collide": false})
	beam(w.call(Vector3(0.1, 2.2, -0.2)), w.call(Vector3(0.5, 1.6, -3.6)), 0.22 * s, col.darkened(0.3), {"collide": false})
	if smoking: smoke(w.call(Vector3(0, 2.0, 0.5)), 16.0); fire(w.call(Vector3(0.2, 2.2, 0.6)), 0.7)
## Ruined rectangular shell: walls broken to jagged heights, gaps on two sides, rubble.
func ruin(c: Vector3, sx: float, sz: float, h: float, yaw: float, col: Color) -> void:
	for sd in 4:
		var hor := sd % 2 == 0; var L := sx if hor else sz; var n := maxi(3, int(L / 1.9)); var gap := n / 2 if sd < 3 else 0
		for i in n:
			if i == gap or (n > 5 and i == gap + 1): continue
			var u := (i + 0.5) / n * L - L / 2; var l: Vector3 = [Vector3(u, 0, -sz / 2), Vector3(sx / 2, 0, u), Vector3(u, 0, sz / 2), Vector3(-sx / 2, 0, u)][sd]
			var hh := h * rf(0.35, 1.0); k.box(at(c, yaw, l + Vector3.UP * (hh / 2 - 0.2)), Vector3(L / n + 0.03, hh + 0.4, 0.5) if hor else Vector3(0.5, hh + 0.4, L / n + 0.03), vary(col, 0.08), {"yaw": yaw})
	for i in 5: rock(at(c, yaw, Vector3(rf(-0.45, 0.45) * sx, 0, rf(-0.45, 0.45) * sz)), rf(0.3, 0.6), col, {"collide": false})
## Tall drifting smoke column and a small fire.
static var _puff: GradientTexture2D
func smoke(pos: Vector3, height := 30.0, width := 2.0, col := Color(0.09, 0.1, 0.11, 0.55)) -> void:
	var gp := GPUParticles3D.new(); gp.amount = 22; gp.lifetime = height / 3.4; gp.preprocess = gp.lifetime; gp.position = pos
	var pm := ParticleProcessMaterial.new(); pm.direction = Vector3(0.35, 1, 0.12); pm.spread = 6.0; pm.initial_velocity_min = 3.0; pm.initial_velocity_max = 3.8; pm.gravity = Vector3(0.12, 0, 0.04)
	pm.scale_min = 0.8; pm.scale_max = 1.3; pm.angle_min = 0; pm.angle_max = 360
	var cu := Curve.new(); cu.max_value = 5.0; cu.add_point(Vector2(0, 0.8)); cu.add_point(Vector2(1, 4.6)); var ct := CurveTexture.new(); ct.curve = cu; pm.scale_curve = ct
	var gr := Gradient.new(); gr.set_color(0, Color(1, 1, 1, 0)); gr.add_point(0.12, Color.WHITE); gr.set_color(gr.get_point_count() - 1, Color(1.6, 1.6, 1.6, 0)); var gt := GradientTexture1D.new(); gt.gradient = gr; pm.color_ramp = gt
	gp.process_material = pm
	if _puff == null:
		_puff = GradientTexture2D.new(); _puff.fill = GradientTexture2D.FILL_RADIAL; _puff.fill_from = Vector2(0.5, 0.5); _puff.fill_to = Vector2(0.96, 0.5); _puff.width = 64; _puff.height = 64
		var pg := Gradient.new(); pg.set_color(0, Color.WHITE); pg.set_color(1, Color(1, 1, 1, 0)); _puff.gradient = pg
	var q := QuadMesh.new(); q.size = Vector2.ONE * width; var m := StandardMaterial3D.new(); m.albedo_color = col; m.albedo_texture = _puff; m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	q.material = m; gp.draw_pass_1 = q; gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; gp.visibility_aabb = AABB(Vector3(-15, -2, -15), Vector3(40, height * 1.4, 40)); k.root.add_child(gp)
func fire(pos: Vector3, s := 1.0, lit := true) -> void:
	k.fire(pos + Vector3.UP * 0.15, s, lit)
func crates(pos: Vector3, col: Color, n := 3, s := 1.3) -> void:
	var yaw := rf(0, TAU)
	for i in n:
		var l := Vector3((i % 2) * (s + 0.08), s / 2 + (s if i >= 2 else 0.0), 0.0 if i < 2 else rf(-0.1, 0.1))
		if i >= 2: l.x = s * 0.5
		k.box(at(pos, yaw, l), Vector3.ONE * s, vary(col), {"yaw": yaw + rf(-0.12, 0.12), "top": vary(col.lightened(0.12))})
## Short rough stone wall block, waist high.
func box_wall(pos: Vector3, col: Color) -> void:
	k.box(pos + Vector3.UP * 0.55, Vector3(2.7, 1.3, 0.8), vary(col, 0.12), {"yaw": rf(-0.08, 0.08), "top": col.lightened(0.15)})
func barrel(pos: Vector3, col: Color, r := 0.5, h := 1.3) -> void:
	var c := vary(col); k.cyl(pos + Vector3.UP * h / 2, r, h, c, {"sides": 8, "top": c.lightened(0.15)})
	k.cyl(pos + Vector3.UP * h * 0.7, r * 1.08, 0.1, c.darkened(0.35), {"collide": false})
func lamp(pos: Vector3, h: float, pole: Color, glow: Color, radius := 13.0, energy := 1.8) -> void:
	k.cyl(pos + Vector3.UP * h / 2, 0.12, h, pole, {"sides": 5}); k.box(pos + Vector3.UP * (h + 0.38), Vector3(0.3, 0.42, 0.3), glow, {"mat": "glow", "collide": false})
	k.box(pos + Vector3.UP * (h + 0.1), Vector3(0.5, 0.12, 0.5), pole, {"collide": false}); k.box(pos + Vector3.UP * (h + 0.7), Vector3(0.7, 0.16, 0.7), pole, {"collide": false})
	if radius > 0.0: k.light(pos + Vector3.UP * (h - 0.4), glow, radius, energy)
## Grass or reed tuft from single triangles; no collision.
func tuft(pos: Vector3, h: float, w: float, col: Color, blades := 3, mat := "solid") -> void:
	for i in blades:
		var a := rf(0, TAU); var s := polar(w * 0.5, a); var lean := polar(h * rf(0.1, 0.45), rf(0, TAU)); var c := vary(col, 0.14)
		var base := pos + polar(w * 0.6, rf(0, TAU)); var tip := base + lean + Vector3.UP * h * rf(0.7, 1.1)
		k._tri(base - s, tip, base + s, Vector3.UP, c, mat); k._tri(base + s, tip, base - s, Vector3.UP, c, mat)
## Hanging cable of small segments between two points.
func cable(a: Vector3, b: Vector3, sag: float, col: Color, w := 0.08, n := 8) -> void:
	var prev := a
	for i in range(1, n + 1):
		var t := float(i) / n; var q := a.lerp(b, t) - Vector3.UP * sag * 4.0 * t * (1.0 - t)
		beam(prev, q, w, col, {"collide": false}); prev = q
## Thin hexagonal hoop used to brace masts.
func cyl_ring(c: Vector3, r: float, col: Color, w := 0.18) -> void:
	for i in 6: beam(c + polar(r, TAU * i / 6), c + polar(r, TAU * (i + 1) / 6), w, col, {"collide": false})
## Square beam between any two points.
func beam(a: Vector3, b: Vector3, w: float, col: Color, o := {}) -> void:
	var d := b - a; var L := d.length(); var yaw := atan2(-d.x, -d.z); var pitch := asin(clampf(d.y / maxf(L, 0.001), -1, 1))
	k.box((a + b) / 2, Vector3(w, o.get("w2", w), L), col, with(o, {"yaw": yaw, "pitch": pitch}))
## Tapered round limb between any two points.
func limb(a: Vector3, b: Vector3, r0: float, r1: float, col: Color, o := {}) -> void:
	var d := b - a; var L := d.length(); var yaw := atan2(-d.x, -d.z); var pitch := -acos(clampf(d.y / maxf(L, 0.001), -1, 1))
	k.cyl((a + b) / 2, r0, L, col, with({"sides": 7, "top_radius": r1, "yaw": yaw, "pitch": pitch}, o))

# ---------- scenery nodes ----------
func _mesh(st: SurfaceTool, mat: Material, shadow := false) -> MeshInstance3D:
	var m := MeshInstance3D.new(); m.mesh = st.commit(); m.material_override = mat
	if not shadow: m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m
func flat_mat(unshaded := false, fog := true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.vertex_color_use_as_albedo = true; m.vertex_color_is_srgb = true; m.roughness = 0.95; m.disable_fog = not fog
	if unshaded: m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m
## Distant land ring outside the terrain, one draw call. fn(angle, ring 0..1)->height
func backdrop(r0: float, r1: float, rings: int, segs: int, fn: Callable, near: Color, far: Color) -> void:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in rings:
		var t0 := float(j) / rings; var t1 := float(j + 1) / rings
		for i in segs:
			var a := TAU * i / segs; var b := TAU * (i + 1) / segs; var q0 := lerpf(r0, r1, t0); var q1 := lerpf(r0, r1, t1)
			var v := [polar(q0, a, fn.call(a, t0)), polar(q1, a, fn.call(a, t1)), polar(q1, b, fn.call(b, t1)), polar(q0, b, fn.call(b, t0))]
			for f in [[0, 1, 2], [0, 2, 3]]:
				var n: Vector3 = (v[f[2]] - v[f[0]]).cross(v[f[1]] - v[f[0]]).normalized(); var up := n.y >= 0.0
				st.set_color(k.grade(vary(near.lerp(far, t0), 0.06))); st.set_normal(n if up else -n)
				for idx in ([0, 1, 2] if up else [0, 2, 1]): st.add_vertex(v[f[idx]])
	k.root.add_child(_mesh(st, k.material("solid")))
func stars(count: int, radius := 460.0, col := Color("dfe8ff")) -> void:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in count:
		var d := Vector3(rf(-1, 1), rf(-1, 1), rf(-1, 1)).normalized(); var s := rf(0.4, 1.5); var u := d.cross(Vector3(0.3, 1, 0.2)).normalized() * s; var w := d.cross(u).normalized() * s
		st.set_color(vary(col, 0.35)); st.add_vertex(d * radius + u); st.add_vertex(d * radius - u * 0.5 + w); st.add_vertex(d * radius - u * 0.5 - w)
	var m := flat_mat(true, false); m.cull_mode = BaseMaterial3D.CULL_DISABLED
	k.root.add_child(_mesh(st, m))
## Drifting motes: ash, snow, spores. One particle system for the whole map.
func motes(col: Color, amount: int, ext: Vector3, vel: Vector3, size := 0.09, glow := false, centre := Vector3(0, 8, 0)) -> void:
	var gp := GPUParticles3D.new(); gp.amount = amount; gp.lifetime = 9.0; gp.preprocess = 9.0; gp.position = centre
	var pm := ParticleProcessMaterial.new(); pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX; pm.emission_box_extents = ext
	pm.direction = vel.normalized(); pm.spread = 25.0; pm.initial_velocity_min = vel.length() * 0.6; pm.initial_velocity_max = vel.length() * 1.3; pm.gravity = Vector3.ZERO
	pm.scale_min = 0.5; pm.scale_max = 1.6; gp.process_material = pm
	var q := QuadMesh.new(); q.size = Vector2.ONE * size; var m := StandardMaterial3D.new(); m.albedo_color = col
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if glow else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	if glow: m.albedo_color = Color(col.r * 1.8, col.g * 1.8, col.b * 1.8)
	q.material = m; gp.draw_pass_1 = q; gp.visibility_aabb = AABB(-ext - Vector3.ONE * 20, ext * 2 + Vector3.ONE * 40); gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	k.root.add_child(gp)
## Slowly turning rotor made of boxes: parts = [[size, offset, Color, roll]]. Spins about local Z.
func rotor(pos: Vector3, yaw: float, parts: Array, period: float) -> void:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for q in parts:
		var bm := BoxMesh.new(); bm.size = q[0]; var arr := bm.get_mesh_arrays(); var xf := Transform3D(Basis(Vector3(0, 0, 1), q[3]), Vector3.ZERO)
		for i in arr[Mesh.ARRAY_INDEX]:
			st.set_color(k.grade(q[2])); st.set_normal(xf.basis * arr[Mesh.ARRAY_NORMAL][i]); st.add_vertex(xf * (arr[Mesh.ARRAY_VERTEX][i] + q[1]))
	var base := Node3D.new(); base.position = pos; base.rotation.y = yaw; k.root.add_child(base)
	var m := _mesh(st, flat_mat(), true); base.add_child(m)
	if period <= 0.0: m.rotation.z = -period; return # seized
	var an := Animation.new(); an.length = period; an.loop_mode = Animation.LOOP_LINEAR
	var t := an.add_track(Animation.TYPE_VALUE); an.track_set_path(t, NodePath(".:rotation:z")); an.track_insert_key(t, 0.0, 0.0); an.track_insert_key(t, period, TAU)
	var lib := AnimationLibrary.new(); lib.add_animation("spin", an); var ap := AnimationPlayer.new(); ap.add_animation_library("", lib); ap.autoplay = "spin"; m.add_child(ap)
