extends RefCounted
## Mesh writer for soldier models. Geometry is written in the local space of the current bone (limbs hang along -Y,
## front is -Z, weapons point down -Z from the right-hand grip). Every vertex belongs to one bone.
## UV.x = emission, UV.y = team tint amount, UV2.x = material id, CUSTOM0.xyz = bone-local position for texture detail.
enum { CLOTH, BARK, PAINT, METAL, CRYSTAL, LEAF, GLOSS }

var bone := 0
var mat := 0
var em := 0.0
var team := 0.0
var shade := 0.3             # how much darker the underside of each part is
var _v := [PackedVector3Array(), PackedVector3Array()]
var _n := [PackedVector3Array(), PackedVector3Array()]
var _c := [PackedColorArray(), PackedColorArray()]
var _u := [PackedVector2Array(), PackedVector2Array()]
var _u2 := [PackedVector2Array(), PackedVector2Array()]
var _p := [PackedFloat32Array(), PackedFloat32Array()]
var _b := [PackedInt32Array(), PackedInt32Array()]
var _w := [PackedFloat32Array(), PackedFloat32Array()]
var sat := 1.0               # colour toning for everything that does not shine: saturation, brightness
var mul := 1.0
var tint := Color.WHITE      # paint wash over everything that does not shine
var frost := 0.0             # rime on surfaces that face up
var keep := false            # true = the next parts keep their exact colour (small faction marks)
var head_k := 1.0            # scale of everything on the head bone
const RIME := Color("aebac3")
const HEAD_BONE := 2
var view_bones := {}         # bones that also show in first person (arms, weapons)

func on(bone_: int, mat_: int, em_ := 0.0, team_ := 0.0) -> void:
	bone = bone_; mat = mat_; em = em_; team = team_

func tri(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	if (c - a).cross(b - a).dot(na + nb + nc) < 0.0:
		var t := b; b = c; c = t
		t = nb; nb = nc; nc = t
		var tc := cb; cb = cc; cc = tc
	var k := 1 if view_bones.has(bone) else 0
	if em < 1.0 and not keep: ca = _tone(ca, na); cb = _tone(cb, nb); cc = _tone(cc, nc)
	for i in 3:
		var q: Vector3 = [a, b, c][i]
		if bone == HEAD_BONE: q *= head_k
		_v[k].append(q); _n[k].append([na, nb, nc][i]); _c[k].append([ca, cb, cc][i])
		_u[k].append(Vector2(em, team)); _u2[k].append(Vector2(mat, 0))
		_p[k].append_array([q.x, q.y, q.z, 0.0])
		_b[k].append_array([bone, 0, 0, 0]); _w[k].append_array([1.0, 0.0, 0.0, 0.0])

func _tone(c: Color, n: Vector3) -> Color:
	var l := c.r * 0.3 + c.g * 0.59 + c.b * 0.11
	var o := Color(lerpf(l * 0.97, c.r, sat) * mul, lerpf(l, c.g, sat) * mul, lerpf(l * 1.05, c.b, sat) * mul)
	o = Color(minf(o.r * tint.r, 1.0), minf(o.g * tint.g, 1.0), minf(o.b * tint.b, 1.0))
	return o.lerp(RIME, frost * smoothstep(0.6, 0.97, n.y)) if frost > 0.0 else o

## Convex solid from points and faces, flat shaded.
func solid(p: Array, faces: Array, col: Color, xf := Transform3D.IDENTITY) -> void:
	var w := []; var mid := Vector3.ZERO; var lo := INF; var hi := -INF
	for q: Vector3 in p:
		var r := xf * q; w.append(r); mid += r; lo = minf(lo, r.y); hi = maxf(hi, r.y)
	mid /= w.size()
	for f: Array in faces:
		var fc := Vector3.ZERO
		for i: int in f: fc += w[i]
		fc /= f.size()
		var n := Vector3.ZERO
		for i in range(1, f.size() - 1): n += (w[f[i + 1]] - w[f[0]]).cross(w[f[i]] - w[f[0]])
		n = n.normalized()
		if n.dot(fc - mid) < 0.0: n = -n
		for i in range(1, f.size() - 1):
			tri(w[f[0]], w[f[i]], w[f[i + 1]], n, n, n, _sh(col, w[f[0]].y, lo, hi), _sh(col, w[f[i]].y, lo, hi), _sh(col, w[f[i + 1]].y, lo, hi))

func _sh(col: Color, y: float, lo: float, hi: float) -> Color:
	return col.darkened(shade * (1.0 - (y - lo) / maxf(hi - lo, 0.001))) if em <= 0.0 else col

## Box by centre; t = (x,z) scale of the top face, rot euler radians.
func box(c: Vector3, s: Vector3, col: Color, rot := Vector3.ZERO, t := Vector2.ONE) -> void:
	var h := s * 0.5
	solid([Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, -h.y, h.z), Vector3(-h.x, -h.y, h.z),
		Vector3(-h.x * t.x, h.y, -h.z * t.y), Vector3(h.x * t.x, h.y, -h.z * t.y), Vector3(h.x * t.x, h.y, h.z * t.y), Vector3(-h.x * t.x, h.y, h.z * t.y)],
		[[0, 1, 2, 3], [4, 5, 6, 7], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]], col, Transform3D(Basis.from_euler(rot), c))

static func _frame(dir: Vector3) -> Basis:
	var y := dir.normalized()
	var x := y.cross(Vector3.BACK if absf(y.z) < 0.9 else Vector3.UP).normalized()
	return Basis(x, y, x.cross(y))

## Tapered cylinder from a to b. flat = faceted sides. squash scales depth (local z) so torsos can be oval.
func cyl(a: Vector3, b: Vector3, ra: float, rb: float, col: Color, sides := 8, flat := false, squash := 1.0, caps := true) -> void:
	var f := _frame(b - a); var slope := (ra - rb) / maxf((b - a).length(), 0.001)
	var A := []; var B := []; var N := []
	for i in sides:
		var an := TAU * (i + 0.5) / sides
		var d := f.x * cos(an) + f.z * sin(an) * squash
		A.append(a + d * ra); B.append(b + d * rb)
		N.append((f.x * cos(an) * squash + f.z * sin(an) + f.y * slope).normalized())
	var lo := minf(a.y, b.y) - 0.001; var hi := maxf(a.y, b.y) + 0.001
	var ca := _sh(col, a.y, lo, hi); var cb := _sh(col, b.y, lo, hi)
	for i in sides:
		var j := (i + 1) % sides
		var n0: Vector3 = N[i]; var n1: Vector3 = N[j]
		if flat: n0 = (n0 + n1).normalized(); n1 = n0
		tri(A[i], A[j], B[j], n0, n1, n1, ca, ca, cb)
		if rb > 0.0005: tri(A[i], B[j], B[i], n0, n1, n0, ca, cb, cb)
	if not caps: return
	for i in range(1, sides - 1):
		if ra > 0.0005: tri(A[0], A[i], A[i + 1], -f.y, -f.y, -f.y, ca, ca, ca)
		if rb > 0.0005: tri(B[0], B[i], B[i + 1], f.y, f.y, f.y, cb, cb, cb)

func tube(pts: Array, r0: float, r1: float, col: Color, sides := 6, flat := false) -> void:
	for i in pts.size() - 1:
		cyl(pts[i], pts[i + 1], lerpf(r0, r1, float(i) / (pts.size() - 1)), lerpf(r0, r1, float(i + 1) / (pts.size() - 1)), col, sides, flat)

## Ellipsoid, optionally only the band between v0 and v1 (0 = top pole, 1 = bottom pole).
func blob(c: Vector3, r: Vector3, col: Color, sides := 10, rings := 6, flat := false, rot := Vector3.ZERO, v0 := 0.0, v1 := 1.0) -> void:
	var bs := Basis.from_euler(rot); var P := []; var N := []
	for j in rings + 1:
		var v := PI * lerpf(v0, v1, float(j) / rings)
		for i in sides:
			var a := TAU * (i + 0.5) / sides
			var u := Vector3(sin(v) * cos(a), cos(v), sin(v) * sin(a))
			P.append(c + bs * (u * r)); N.append((bs * (u / r)).normalized())
	var lo := c.y - r.y; var hi := c.y + r.y
	for j in rings:
		for i in sides:
			var k := (i + 1) % sides
			var q := [j * sides + i, j * sides + k, (j + 1) * sides + k, (j + 1) * sides + i]
			var n := [N[q[0]], N[q[1]], N[q[2]], N[q[3]]]
			if flat:
				var m: Vector3 = (n[0] + n[1] + n[2] + n[3]).normalized(); n = [m, m, m, m]
			var cc := []
			for z in 4: cc.append(_sh(col, P[q[z]].y, lo, hi))
			if v0 > 0.0 or j > 0: tri(P[q[0]], P[q[1]], P[q[2]], n[0], n[1], n[2], cc[0], cc[1], cc[2])
			if v1 < 1.0 or j < rings - 1: tri(P[q[0]], P[q[2]], P[q[3]], n[0], n[2], n[3], cc[0], cc[2], cc[3])

## Faceted crystal: a double pyramid from a to b, widest at `mid`.
func shard(a: Vector3, b: Vector3, r: float, col: Color, sides := 4, mid := 0.35, squash := 1.0, tip := Color(-1, 0, 0)) -> void:
	var f := _frame(b - a); var m := a.lerp(b, mid); var R := []
	var tc := col.lightened(0.35) if tip.r < 0.0 else tip
	for i in sides:
		var an := TAU * i / sides
		R.append(m + f.x * cos(an) * r + f.z * sin(an) * r * squash)
	for i in sides:
		var p: Vector3 = R[i]; var q: Vector3 = R[(i + 1) % sides]
		var o := (p + q) * 0.5 - m
		for e in 2:
			var t: Vector3 = [a, b][e]
			var n := (q - p).cross(t - p).normalized()
			if n.dot(o) < 0.0: n = -n
			var k := col.darkened(0.12 * ((i + e) % 3))
			tri(p, q, t, n, n, n, k, k, tc if e == 1 else col.darkened(0.35))

func ring(c: Vector3, axis: Vector3, R: float, r: float, col: Color, n := 12, m := 5, flat := false) -> void:
	var f := _frame(axis)
	for i in n:
		for j in m:
			var q := []; var nn := []
			for e: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
				var a := TAU * (i + e.x) / n; var b := TAU * (j + e.y) / m
				var d := f.x * cos(a) + f.z * sin(a); var u := d * cos(b) + f.y * sin(b)
				q.append(c + d * R + u * r); nn.append(u)
			if flat:
				var s: Vector3 = (nn[0] + nn[1] + nn[2] + nn[3]).normalized(); nn = [s, s, s, s]
			tri(q[0], q[1], q[2], nn[0], nn[1], nn[2], col, col, col); tri(q[0], q[2], q[3], nn[0], nn[2], nn[3], col, col, col)

## Two-sided creased blade: leaves, fins, cloth strips.
func leaf(base: Vector3, tip: Vector3, w: float, col: Color, face := Vector3.BACK, wide := 0.4, crease := 0.25) -> void:
	var y := (tip - base).normalized(); var x := y.cross(face).normalized(); var z := x.cross(y).normalized()
	var m := base.lerp(tip, wide); var l := m - x * w * 0.5; var r := m + x * w * 0.5; m += z * w * crease
	var d := col.darkened(0.25); var t := col.lightened(0.12)
	for s: Array in [[base, m, l], [m, tip, l], [base, r, m], [m, r, tip]]:
		var n: Vector3 = (s[1] - s[0]).cross(s[2] - s[0]).normalized()
		for q: Vector3 in [n, -n]: tri(s[0], s[1], s[2], q, q, q, d if s[0] == base else col, col, t if s[1] == tip or s[2] == tip else col)

## Two-sided cloth panel through rows of [y, half width, z] hanging from the bone origin.
func drape(rows: Array, col: Color, hem: Color, curve := 0.35) -> void:
	for i in rows.size() - 1:
		var a: Array = rows[i]; var b: Array = rows[i + 1]
		var ca := col.lerp(hem, float(i) / (rows.size() - 1)); var cb := col.lerp(hem, float(i + 1) / (rows.size() - 1))
		for k in 4:
			var u0 := -1.0 + k * 0.5; var u1 := u0 + 0.5
			var p := [Vector3(u0 * a[1], a[0], a[2] - u0 * u0 * a[1] * curve), Vector3(u1 * a[1], a[0], a[2] - u1 * u1 * a[1] * curve),
				Vector3(u1 * b[1], b[0], b[2] - u1 * u1 * b[1] * curve), Vector3(u0 * b[1], b[0], b[2] - u0 * u0 * b[1] * curve)]
			var n: Vector3 = (p[1] - p[0]).cross(p[2] - p[0]).normalized()
			var fold := 0.12 if k % 2 == 0 else 0.0
			for q: Vector3 in [n, -n]:
				tri(p[0], p[1], p[2], q, q, q, ca.darkened(fold), ca.darkened(fold), cb.darkened(fold)); tri(p[0], p[2], p[3], q, q, q, ca.darkened(fold), cb.darkened(fold), cb.darkened(fold))

func finish(k: int) -> ArrayMesh:
	var m := ArrayMesh.new()
	if _v[k].is_empty(): return m
	var a := []; a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _v[k]; a[Mesh.ARRAY_NORMAL] = _n[k]; a[Mesh.ARRAY_COLOR] = _c[k]
	a[Mesh.ARRAY_TEX_UV] = _u[k]; a[Mesh.ARRAY_TEX_UV2] = _u2[k]; a[Mesh.ARRAY_CUSTOM0] = _p[k]
	a[Mesh.ARRAY_BONES] = _b[k]; a[Mesh.ARRAY_WEIGHTS] = _w[k]
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return m
func tris() -> int: return (_v[0].size() + _v[1].size()) / 3
