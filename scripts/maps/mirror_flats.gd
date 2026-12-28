extends RefCounted
## Mirror Flats (Ossuar): a brine-filmed salt pan that reflects the sky, littered with the ribs of a crashed ark.
## The reflection is real geometry: everything built here is mirrored below a thin translucent brine sheet at y = 0.
const Lib := preload("res://scripts/maps/shared/lib_a.gd")
const SALT := Color("fbe0e2"); const SALT_D := Color("d6a8c0"); const HULL := Color("3f6a94"); const HULL_D := Color("26456e"); const BONE := Color("fff0dc")
const RUST := Color("d0653c"); const STEEL := Color("5f8cb0"); const CONC := Color("d8c2c4"); const CRATE := Color("b0784a")
const HX := 118.0; const HZ := 106.0
var kit; var l
const A := Vector2(-50, -66); const B := Vector2(50, 66)  # ark spine, prow at A, engines at B

func build(k) -> void:
	kit = k; l = Lib.new(k)
	kit.env({"sky_top": Color("3560b8"), "sky_horizon": Color("ff9fa8"), "ground": Color("e0a8b8"), "fog_color": Color("e8bcc4"), "fog_density": 0.0014,
		"sun_dir": Vector3(-17, 118, 0), "sun_color": Color("ffc79a"), "sun_energy": 1.55, "ambient": Color("a0a8e0"), "ambient_energy": 0.65, "hills": Color("5a5a9a"), "hill_tops": Color("e6a0b4")})
	kit.ambience = "wind"; kit.kill_y = -8.0
	kit.bounds = AABB(Vector3(-HX, -10, -HZ), Vector3(HX * 2, 110, HZ * 2))
	var floor_shape := BoxShape3D.new(); floor_shape.size = Vector3(HX * 2 + 60, 4, HZ * 2 + 60); kit._shape(floor_shape, Transform3D(Basis.IDENTITY, Vector3(0, -2, 0)))
	kit.post("brine", "Salt Camp", Vector3(-98, 0, 16), 0)
	kit.post("salvage", "Salvage Line", Vector3(98, 0, -16), 1)
	kit.post("keel", "The Ribs", Vector3(0, 0, 0), -1)
	kit.post("prow", "Broken Prow", Vector3(-34, 0, -70), -1)
	kit.post("bells", "Engine Bells", Vector3(34, 0, 72), -1)
	kit.post("stacks", "Salt Stacks", Vector3(-46, 4.0, 40), -1)
	kit.post("still", "The Still", Vector3(48, 0, -42), -1)
	for s: float in [-1.0, 1.0]:
		var tm := 0 if s < 0 else 1; var yaw := -PI / 2 if s < 0 else PI / 2
		for v: Array in [["heavy", 90.0, 2.0], ["scout", 94.0, 13.0], ["scout", 94.0, 22.0], ["flyer", 95.0, 37.0]]: kit.vehicle_pad(v[0], Vector3(v[1] * s, 0, v[2] * s), yaw, tm)
	kit.turret(Vector3(-82, 0, 20), -PI / 2, 0); kit.turret(Vector3(82, 0, -20), PI / 2, 1)
	l.keep_objectives(8.0, 6.5)
	_ark(); _prow(); _engines(); _stacks(); _still(); _homes(); _rim(); _dressing()
	kit.set_meta("probe", [_sp(0.33, 0, 6.0), _sp(0.67, 0, 6.0), Vector3(-46, 4, 40), Vector3(-62, 7, 50)])
	_mirror()

## Point on the ark: t along the spine, side offset, height.
func _sp(t: float, side: float, y: float) -> Vector3:
	var d := (B - A).normalized(); var p := A.lerp(B, t); return Vector3(p.x - d.y * side, y, p.y + d.x * side)
func _yaw() -> float: var d := (B - A).normalized(); return atan2(-d.x, -d.y)

func rib(t: float, r: float, h: float, broken: int) -> void: # paired curved frame, r = half beam
	for s: float in [-1.0, 1.0]:
		var n := 7; var stop := n - (broken if s > 0 else (broken * 2) % 5); var prev := _sp(t, s * r * 0.82, -0.6)
		for i in range(1, stop + 1):
			var a := PI * 0.5 * i / n; var q := _sp(t, s * r * (1.12 * cos(a) + 0.12 * sin(a * 2.0)) * (0.98 if i < n else 0.0), h * sin(a))
			var w := lerpf(1.7, 0.9, float(i) / n); l.beam(prev, q + (q - prev) * 0.04, w, w * 1.2, l.vary(BONE.lerp(HULL, 0.35), 0.08), {"collide": i < 4, "plain": true}); prev = q
		if stop < n: kit.box(prev, Vector3(1.0, 1.8, 0.5), HULL_D, {"yaw": t * 9.0, "roll": 0.5, "collide": false})
func plate(t: float, s: float, r: float, h: float, a0: float, w: float, c: Color) -> void: # hull skin between ribs
	var p := _sp(t, s * r * 1.12 * cos(a0), h * sin(a0)); var q := _sp(t, s * r * 1.12 * cos(a0 + 0.3), h * sin(a0 + 0.3)); var m := (p + q) / 2
	var out := (q - p).normalized(); var along := (_sp(t + 0.01, 0, 0) - _sp(t, 0, 0)).normalized(); var b := Basis(along, out, along.cross(out)).orthonormalized(); var e := b.get_euler()
	kit.box(m, Vector3(w, p.distance_to(q) * 1.02, 0.35), c, {"pitch": e.x, "yaw": e.y, "roll": e.z})
func _ark() -> void:
	for i in 13:
		var t := 0.06 + i * 0.073; var env := sin(PI * clampf(0.16 + t * 0.72, 0, 1)); rib(t, 17.0 * env, 27.0 * env, [0, 2, 0, 3, 1, 0, 4, 0, 1, 3, 0, 2, 0][i])
		if i < 12:
			for s: float in [-1.0, 1.0]:
				for j in 4: # skin: dense high up, open at ground so lanes cross the hull
					if kit.rng.randf() < (0.35 if j > 1 else 0.12): plate(t + 0.036, s, 16.6 * env, 26.6 * env, 0.12 + j * 0.31, 11.6, l.vary(HULL if j % 2 else RUST.lerp(HULL, 0.5), 0.12))
	# surviving mid-deck: two raised sections (6 m) linked by a fallen girder, ramps at each end
	var y := _yaw()
	for r: Array in [[0.2, 0.40], [0.60, 0.8]]:
		var a := _sp(r[0], 0, 6.0); var b := _sp(r[1], 0, 6.0); l.slab(a, b, 9.0, 0.7, HULL_D); var n := int(a.distance_to(b) / 4.0)
		for i in n:
			var m := a.lerp(b, (i + 0.5) / n); kit.box(m + Vector3(0, 0.03, 0), Vector3(8.6, 0.06, 3.7), l.vary(HULL, 0.14), {"yaw": y, "collide": false})
			for s: float in [-1.0, 1.0]:
				var e := m + Basis(Vector3.UP, y) * Vector3(s * 4.2, 0, 0)
				if (i + int(s)) % 3: kit.box(e + Vector3(0, 0.55, 0), Vector3(0.35, 1.1, 3.2), l.vary(HULL), {"yaw": y})
				if i % 2 == 0: kit.box(Vector3(e.x, 2.8, e.z), Vector3(0.7, 5.8, 0.7), HULL_D, {"yaw": y}); l.beam(Vector3(e.x, 2.6, e.z), m - Vector3(0, 0.7, 0), 0.3, 0.3, HULL_D, {"collide": false})
	l.steps(_sp(0.085, 0, 0), _sp(0.2, 0, 6.0), 4.6, HULL, HULL_D); l.steps(_sp(0.915, 0, 0), _sp(0.8, 0, 6.0), 4.6, HULL, HULL_D)
	l.steps(_sp(0.492, 11.5, 0), _sp(0.41, 0, 5.98), 4.0, RUST, HULL_D); l.steps(_sp(0.508, -11.5, 0), _sp(0.59, 0, 5.98), 4.0, RUST, HULL_D)
	for r: float in [0.27, 0.34, 0.66, 0.73]: kit.box(_sp(r, 2.0 if r < 0.3 or r > 0.7 else -2.0, 6.7), Vector3(2.2, 1.5, 1.6), STEEL, {"yaw": y})
	l.keep_seg(Vector2(_sp(0.06, 0, 0).x, _sp(0.06, 0, 0).z), Vector2(_sp(0.94, 0, 0).x, _sp(0.94, 0, 0).z), 7.0)
	for i in 13: for s: float in [-1.0, 1.0]: var t := 0.06 + i * 0.073; var q := _sp(t, s * 15.0 * sin(PI * clampf(0.16 + t * 0.72, 0, 1)), 0); l.keep(q.x, q.z, 2.6)
	for r: float in [0.3, 0.7]: kit.light(_sp(r, 0, 3.6), Color("9fc4e6"), 14, 1.4)
	l.smoke(_sp(0.72, 6, 8), 46, 2.2); l.fire(_sp(0.72, 8.5, 0), 1.1)

func _prow() -> void: # Broken Prow: the nose, snapped off and standing on its flank
	var o := Vector3(-58, 0, -84)
	for i in 6:
		var t := i / 6.0; var w := lerpf(13.0, 2.4, t); var c := o + Vector3(-i * 1.9, 2.6 + i * 5.4, -i * 0.6)
		kit.box(c, Vector3(w, 6.4, w * 0.62), l.vary(HULL if i % 2 else BONE.lerp(HULL, 0.5), 0.08), {"yaw": 0.5, "roll": 0.33, "taper": 0.84}); kit.box(c + Vector3(0, 2.7, 0), Vector3(w * 0.96, 0.5, w * 0.66), HULL_D, {"yaw": 0.5, "roll": 0.33, "collide": false})
	for i in 5: kit.box(o + Vector3(6.6 - i * 1.4, 4.4 + i * 4.6, 4.6 - i * 0.6), Vector3(0.9, 0.9, 0.4), Color("aee0f0") if i == 1 else Color("1a2026"), {"mat": "glow", "yaw": 0.5, "collide": false})
	l.keep(-60, -84, 11)
	for p: Vector4 in [Vector4(-46, -78, 0.4, 5), Vector4(-24, -78, -0.6, 6), Vector4(-22, -63, 1.2, 5)]: kit.box(Vector3(p.x, 1.3, p.y), Vector3(p.w, 3.0, 0.5), l.vary(HULL), {"yaw": p.z, "pitch": 0.25}); l.keep(p.x, p.y, 3)
	l.sandbags(Vector3(-36, 0, -60), 0.1, 5.5)
func _engines() -> void: # Engine Bells: three nozzles you can shelter in
	for e: Array in [[Vector3(52, 0, 84), 0.5, 7.0], [Vector3(66, 0, 72), 1.2, 6.0], [Vector3(48, 0, 97), -0.1, 5.0]]:
		var o: Vector3 = e[0]; var r: float = e[2]; var y: float = e[1]
		for k in 12: # ring of staves, open mouth facing the map; floor stave removed
			var a := TAU * k / 12; if sin(a) < -0.75: continue
			for j in 2:
				var rr := r * (1.0 if j == 0 else 0.72); var z := -r * 0.4 + j * r * 0.85; kit.box(o + Vector3(0, r * 0.82, 0) + Basis(Vector3.UP, y) * Vector3(cos(a) * rr, sin(a) * rr, z), Vector3(0.55, rr * 0.56, r * 0.95), l.vary(RUST if (k + j) % 3 == 0 else HULL_D.lightened(0.1), 0.1), {"yaw": y, "roll": a})
		kit.box(o + Vector3(0, r * 0.8, 0) + Basis(Vector3.UP, y) * Vector3(0, 0, r * 1.05), Vector3(r * 1.5, r * 1.6, 1.0), HULL_D, {"yaw": y})
		kit.light(o + Vector3(0, r * 0.7, 0), Color("ff9a5c"), 9, 0.9); l.keep(o.x, o.z, r + 2)
	l.tube(Vector3(20, 0.9, 82), Vector3(34, 1.4, 90), 1.3, 1.0, HULL, {"sides": 10}); l.tube(Vector3(22, 0.7, 60), Vector3(28, 0.8, 62), 0.9, 0.9, RUST, {"sides": 10}); l.keep(27, 86, 7); l.keep(25, 61, 4); l.sandbags(Vector3(42, 0, 63), -0.5, 5)

func _block(x0: float, z0: float, x1: float, z1: float, y: float) -> void: # sawn salt terrace
	kit.box(Vector3((x0 + x1) / 2, y / 2 - 0.3, (z0 + z1) / 2), Vector3(x1 - x0, y + 0.6, z1 - z0), l.vary(SALT_D, 0.05), {"top": SALT})
	for i in int(y / 1.3): kit.box(Vector3((x0 + x1) / 2, 1.1 + i * 1.3, (z0 + z1) / 2), Vector3(x1 - x0 + 0.06, 0.08, z1 - z0 + 0.06), HULL_D, {"collide": false})
func _stacks() -> void: # Salt Stacks: cut terraces at 4 m and 7 m
	_block(-58, 28, -34, 52, 4.0); _block(-72, 42, -56, 60, 7.0); _block(-34, 44, -24, 54, 2.2)
	l.steps(Vector3(-46, 0, 18), Vector3(-46, 4, 28), 5.0, SALT_D, HULL_D); l.steps(Vector3(-23, 0, 34), Vector3(-34, 4, 34), 4.6, SALT_D, HULL_D); l.steps(Vector3(-50, 4, 45), Vector3(-56, 7, 45), 3.6, SALT_D, HULL_D); l.steps(Vector3(-64, 0, 73), Vector3(-64, 7, 60), 4.4, SALT_D, HULL_D)
	for p: Vector3 in [Vector3(-55, 4, 30.5), Vector3(-37, 4, 49), Vector3(-41, 4, 30), Vector3(-37, 4, 39), Vector3(-59, 7, 57), Vector3(-69, 7, 45), Vector3(-29, 2.2, 49), Vector3(-59, 7, 50)]: kit.box(p + Vector3(0, 0.65, 0), Vector3(2.4, 1.4, 1.6), l.vary(SALT, 0.06), {"yaw": p.x})
	for s: float in [-1.0, 1.0]: l.beam(Vector3(-68 + s * 2.5, 7, 55 + s), Vector3(-68, 19, 55), 0.4, 0.4, STEEL)
	l.beam(Vector3(-68, 19, 55), Vector3(-52, 23, 48), 0.5, 0.6, STEEL, {"collide": false}); l.beam(Vector3(-52, 23, 48), Vector3(-52, 13, 48), 0.09, 0.09, HULL_D, {"collide": false}); kit.box(Vector3(-52, 12.3, 48), Vector3(2.2, 1.4, 1.6), SALT, {"collide": false})
	l.keep(-46, 40, 21); l.keep(-64, 56, 18); l.keep(-28, 48, 9); l.keep(-46, 20, 6)

func _still() -> void: # The Still: brine tanks round a yard with a catwalk (4.5 m)
	for e: Array in [[60, -52, 4.6, 9], [62, -38, 3.8, 7], [38, -56, 4.2, 8], [49, -61, 3.4, 11]]:
		var p := Vector3(e[0], 0, e[1]); var r: float = e[2]; var h: float = e[3]
		kit.cyl(p + Vector3(0, h / 2 - 0.2, 0), r, h, l.vary(STEEL), {"sides": 14}); kit.cyl(p + Vector3(0, h + 0.4, 0), r, 1.2, HULL_D, {"sides": 14, "top_radius": r * 0.5})
		for y in int(h / 2.4): kit.cyl(p + Vector3(0, 1.4 + y * 2.4, 0), r + 0.1, 0.25, RUST, {"sides": 14, "collide": false})
		l.keep(p.x, p.z, r + 2)
	l.slab(Vector3(38, 4.5, -49.5), Vector3(56, 4.5, -47), 2.8, 0.3, HULL); l.slab(Vector3(56, 4.5, -48.2), Vector3(57, 4.5, -36), 2.8, 0.3, HULL); l.steps(Vector3(26, 0, -51), Vector3(38, 4.5, -49.5), 2.8, HULL, HULL_D); l.steps(Vector3(58, 0, -25), Vector3(57, 4.5, -36), 2.8, HULL, HULL_D)
	for p: Vector3 in [Vector3(40, 0, -49), Vector3(54, 0, -47), Vector3(56.6, 0, -38)]: kit.box(p + Vector3(0, 2.1, 0), Vector3(0.4, 4.4, 0.4), HULL_D)
	for i in 3: l.tube(Vector3(38 + i * 6, 7 + i, -56), Vector3(56 + i * 2, 6 + i, -46), 0.3, 0.3, RUST, {"sides": 8, "collide": false})
	l.sandbags(Vector3(40, 0, -36), 0.9, 5.5); l.keep_seg(Vector2(26, -51), Vector2(56, -47), 3); l.keep_seg(Vector2(58, -25), Vector2(57, -48), 3); l.keep(40, -36, 3); kit.light(Vector3(49, 7, -47), Lib.LAMP, 15, 1.5)

func _homes() -> void:
	for s: float in [-1.0, 1.0]:
		var c := Vector3(s * 98, 0, -s * 16)
		l.room(c + Vector3(s * 11, 0, -s * 6), Vector3(8, 4.0, 11), 0.0, CONC, ["door", "windows", "door", "door"] if s > 0 else ["door", "door", "door", "windows"], {"roof": HULL, "trim": STEEL, "floor": SALT_D, "eave": 0.4}); l.keep(c.x + s * 11, c.z - s * 6, 8)
		for i in 3: # pressurised salt tents: half-drum shelters
			var p := c + Vector3(s * (4 - i * 8.0), 0, -s * 21); kit.cyl(p, 3.4, 6.4, l.vary(STEEL if s < 0 else RUST.lerp(STEEL, 0.4)), {"pitch": PI / 2, "sides": 14}); kit.box(p + Vector3(0, 1.0, s * 3.22), Vector3(1.8, 2.2, 0.16), HULL_D, {"collide": false}); l.keep(p.x, p.z, 5)
		for z: float in [-9.0, 0.0, 9.0]: l.sandbags(c + Vector3(-s * 13.5, 0, z), PI / 2, 5.5, 3); l.keep(c.x - s * 13.5, c.z + z, 3)
		l.lamp(c + Vector3(-s * 6, 0, 8), 5, Lib.LAMP, true); l.lamp(c + Vector3(-s * 6, 0, -8), 5, Lib.LAMP, true); l.crates(c + Vector3(s * 5, 0, s * 9), 4, CRATE, HULL_D); l.keep(c.x + s * 5, c.z + s * 9, 3)
		for k in 3: l.beam(c + Vector3(s * 11 + 2.0 * cos(k * 2.1), 4, -s * 6 + 2.0 * sin(k * 2.1)), c + Vector3(s * 11, 20, -s * 6), 0.2, 0.2, STEEL, {"collide": false})

func _rim() -> void: # pressure ridge of heaved salt plates closes the pan
	for i in 96:
		var a := TAU * i / 96; var k := 1.0 / maxf(absf(cos(a)) / (HX + 3), absf(sin(a)) / (HZ + 3)); var p := Vector3(cos(a) * k, 0, sin(a) * k)
		var h: float = 7.0 + 4.0 * sin(i * 0.9) + l.rnd(0, 4); kit.box(p + Vector3(0, h * 0.4, 0), Vector3(9.5, h, 4.0), l.vary(SALT_D, 0.1), {"yaw": -a + PI / 2 + l.rnd(-0.25, 0.25), "pitch": l.rnd(-0.25, 0.25), "taper": 0.62, "top": SALT})
		if i % 2: kit.box(p * 1.03 + Vector3(0, h * 0.7, 0), Vector3(5, h * 1.3, 2.2), l.vary(SALT), {"yaw": -a + PI / 2 + l.rnd(-0.5, 0.5), "roll": l.rnd(-0.4, 0.4), "taper": 0.4, "collide": false})
	for w: float in [-1.0, 1.0]: # invisible stop just behind the ridge
		var sx := BoxShape3D.new(); sx.size = Vector3(2, 60, HZ * 2 + 20); kit._shape(sx, Transform3D(Basis.IDENTITY, Vector3(w * (HX + 5), 30, 0))); var sz := BoxShape3D.new(); sz.size = Vector3(HX * 2 + 20, 60, 2); kit._shape(sz, Transform3D(Basis.IDENTITY, Vector3(0, 30, w * (HZ + 5))))

func _dressing() -> void:
	l.wreck(Vector3(-58, 0, -14), 1.3, true); l.wreck(Vector3(62, 0, 18), 2.0, true); l.wreck(Vector3(20, 0, -84), 0.3); l.keep(-58, -14, 5); l.keep(62, 18, 5); l.keep(20, -84, 5)
	for i in 120:
		var x: float = l.rnd(-108, 108); var z: float = l.rnd(-97, 97)
		if not l.clear(x, z, 3.0): continue
		match i % 7:
			0, 1: # heaved salt plates: hard cover
				var y: float = l.rnd(0, TAU); for j in 3: kit.box(Lib.loc(Vector3(x, 0.55, z), y, Vector3(j * 1.5 - 1.5, 0, l.rnd(-0.4, 0.4))), Vector3(2.3, 2.4, 0.7), l.vary(SALT, 0.08), {"yaw": y + l.rnd(-0.3, 0.3), "pitch": l.rnd(0.25, 0.65), "taper": 0.75})
			2: kit.box(Vector3(x, 0.8, z), Vector3(l.rnd(3, 6), 2.2, 0.5), l.vary(HULL, 0.12), {"yaw": l.rnd(0, PI), "pitch": l.rnd(-0.35, 0.35), "roll": l.rnd(-0.2, 0.2)})
			3: l.hedgehog(Vector3(x, 0, z), 1.15)
			4: l.sandbags(Vector3(x, 0, z), PI / 2 + l.rnd(-0.5, 0.5), 5.0)
			5: # half-buried frame
				l.beam(Vector3(x - 2, -0.3, z), Vector3(x, 4.4, z + 0.6), 0.6, 0.7, BONE); l.beam(Vector3(x, 4.4, z + 0.6), Vector3(x + 2.6, 5.2, z + 1.2), 0.5, 0.6, BONE); kit.box(Vector3(x - 1.4, 0.7, z + 1.5), Vector3(2.4, 1.6, 1.4), RUST, {"yaw": 0.4, "roll": 0.15})
			6: l.crates(Vector3(x, 0, z), 4, CRATE, HULL_D)
		l.keep(x, z, 3.2)
	for i in 90: # matte crust islands so the mirror breaks up
		var x: float = l.rnd(-112, 112); var z: float = l.rnd(-100, 100); kit.cyl(Vector3(x, 0.012, z), l.rnd(1.5, 6.5), 0.03 + 0.0004 * i, l.vary(SALT, 0.08), {"collide": false, "sides": 6, "yaw": i})

## Reflect every triangle built so far (original normals kept so the lighting matches), then lay the brine film on top.
func _mirror() -> void:
	kit._backdrop(); kit.env_opts["backdrop"] = false
	var holder := Node3D.new(); holder.name = "Reflection"; kit.root.add_child(holder)
	for key: Array in kit._chunks:
		var c: Dictionary = kit._chunks[key]; var src: PackedVector3Array = c.v; var ns: PackedVector3Array = c.n; var cs: PackedColorArray = c.c
		var v := PackedVector3Array(); var n := PackedVector3Array(); var co := PackedColorArray(); var flip := Vector3(1, -1, 1)
		for i in range(0, src.size(), 3):
			if src[i].y < 0.06 and src[i + 1].y < 0.06 and src[i + 2].y < 0.06: continue
			for j: int in [i, i + 2, i + 1]: v.append(src[j] * flip); n.append(ns[j]); co.append(cs[j].darkened(0.12))
		if v.is_empty(): continue
		var arr := []; arr.resize(Mesh.ARRAY_MAX); arr[Mesh.ARRAY_VERTEX] = v; arr[Mesh.ARRAY_NORMAL] = n; arr[Mesh.ARRAY_COLOR] = co
		var mesh := ArrayMesh.new(); mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr); _reflect(mesh, kit.material(key[0]), holder)
	var bd := kit.root.get_node_or_null("Backdrop") as MeshInstance3D
	if bd != null: var m := _reflect(bd.mesh, bd.material_override, holder); m.scale.y = -1.0
	var sun := kit.root.get_node_or_null("Sun") as DirectionalLight3D
	if sun != null: # the reflected world gets its own shadowless copy of the sun
		sun.light_cull_mask = 1; var s2 := DirectionalLight3D.new(); s2.name = "SunReflected"; s2.rotation = sun.rotation; s2.light_color = sun.light_color; s2.light_energy = sun.light_energy; s2.light_cull_mask = 2; s2.shadow_enabled = false; s2.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY; kit.root.add_child(s2)
	var film := MeshInstance3D.new(); film.name = "Brine"; var pm := PlaneMesh.new(); pm.size = Vector2(1600, 1600); film.mesh = pm
	var mat := ShaderMaterial.new(); mat.shader = load("res://scripts/world/brine.gdshader")
	for n: String in ["grit", "cracks"]: mat.set_shader_parameter(n, kit._noise(n))
	film.material_override = mat; film.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; kit.root.add_child(film)
func _reflect(mesh: Mesh, mat: Material, holder: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); mi.mesh = mesh; mi.material_override = mat; mi.layers = 2; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; holder.add_child(mi); return mi
