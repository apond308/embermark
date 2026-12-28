extends RefCounted
## Choral Canyon (Ninefold): a winding salt canyon under wind-bored stone spires. Lanes: canyon floor, high west mesa, broken east shelf.
const Lib := preload("res://scripts/maps/shared/lib_a.gd")
const ROCK := Color("b8607a"); const ROCK_D := Color("74375e"); const SALT := Color("f4cdb8"); const VOID := Color("1e1028"); const CONC := Color("c79a94")
const STEEL := Color("5f6f9a"); const VIOLET := Color("d49bff"); const CRATE := Color("a87850")
const W_RAMPS := [58.0, -10.0, -66.0]; const E_RAMPS := [66.0, 14.0, -58.0]; const E2_RAMPS := [36.0, -30.0]
var kit; var l
var sites := [[12.0, 96.0, 25.0, 34.0, 0.0], [-12.0, -96.0, 25.0, 34.0, 0.0], [0.0, 0.0, 15.0, 22.0, 2.6], [-62.0, -36.0, 10.0, 15.0, 10.0], [-58.0, 38.0, 10.0, 15.0, 10.0], [56.0, 34.0, 10.0, 14.0, 6.0], [50.0, -44.0, 11.0, 15.0, 12.0]]

static func cx(z: float) -> float: return 24.0 * sin(z * 0.03)
func _band(z: float, list: Array) -> float:
	var d := 99.0
	for r: float in list: d = minf(d, absf(z - r))
	return 1.0 - Lib.lin(4.5, 8.0, d)
func height(x: float, z: float) -> float:
	var d := x - cx(z); var w := 19.0 + 13.0 * exp(-z * z / 380.0) + 1.6 * sin(z * 0.23) + 0.9 * sin(z * 0.61)
	var h := 0.25 * sin(x * 0.17) * cos(z * 0.21)
	if d < -w:
		var e := -d - w; var c := Lib.lin(0.0, 4.5, e) * 10.0; var k := _band(z, W_RAMPS)
		h += lerpf(c, Lib.lin(0.0, 24.0, e) * 10.0, k) + maxf(0.0, sin(x * 0.12 + z * 0.05) * sin(z * 0.11)) * 1.6 * Lib.lin(26.0, 34.0, e)
	elif d > w:
		var e := d - w; var k := _band(z, E_RAMPS); var k2 := _band(z, E2_RAMPS)
		h += lerpf(Lib.lin(0.0, 3.5, e), Lib.lin(0.0, 15.0, e), k) * 6.0
		h += lerpf(Lib.lin(34.0, 37.5, e), Lib.lin(24.0, 39.0, e), k2) * 6.0
	for s in sites:
		if absf(x - s[0]) < s[3] and absf(z - s[1]) < s[3]: h = Lib.flat(h, x, z, s[0], s[1], s[2], s[3], s[4])
	var o := maxf(absf(x) - 102.0 - 4.0 * sin(z * 0.08), absf(z) - 114.0 - 3.0 * sin(x * 0.1))
	if o > 0.0: h += Lib.lin(0.0, 8.0, o) * (18.0 + 6.0 * sin(x * 0.07) * cos(z * 0.05)) + minf(o, 30.0) * 0.3
	return h
func color(x: float, z: float, y: float, slope: float) -> Color:
	var n := sin(x * 0.13 + z * 0.09) * sin(z * 0.17 - x * 0.06); var m := sin(x * 0.7 + z * 0.4) * sin(z * 0.6 - x * 0.3)
	var g := SALT.lerp(Color("8f98a8"), clampf(0.42 + n * 0.8 + m * 0.2, 0, 1))
	if y > 4.0: g = g.lerp(Color("707a8a"), 0.5)
	if slope > 0.1:
		var b := sin(y * 1.9 + sin(x * 0.05 + z * 0.04) * 1.5)
		g = g.lerp(ROCK_D.lerp(Color("8f95a8"), 0.5 + 0.5 * b), clampf((slope - 0.1) * 5.0, 0, 1))
	return g

func build(k) -> void:
	kit = k; l = Lib.new(k)
	kit.env({"sky_top": Color("5a4aa8"), "sky_horizon": Color("ffb48a"), "ground": Color("8a4a68"), "fog_color": Color("eaa39a"), "fog_density": 0.0018,
		"sun_dir": Vector3(-30, -58, 0), "sun_color": Color("ffd2a0"), "sun_energy": 1.65, "ambient": Color("a58ad0"), "ambient_energy": 0.6, "hills": Color("7a3a64"), "hill_tops": Color("d98a86")})
	kit.ambience = "wind"; kit.kill_y = -15.0
	kit.terrain(300.0, 150, height, color)
	kit.bounds = AABB(Vector3(-112, -20, -124), Vector3(224, 120, 248))
	kit.post("south", "Echo Camp", Vector3(12, 0, 98), 0)
	kit.post("north", "Windbreak", Vector3(-12, 0, -98), 1)
	kit.post("organ", "The Organ", Vector3(0, 2.6, 6), -1)
	kit.post("listen", "Listening Post", Vector3(-62, 10, -36), -1)
	kit.post("cairn", "Relay Cairn", Vector3(-58, 10, 38), -1)
	kit.post("salt", "Salt Works", Vector3(56, 6, 34), -1)
	kit.post("fallen", "Fallen Spire", Vector3(50, 12, -44), -1)
	for s: float in [-1.0, 1.0]:
		var tm := 1 if s < 0 else 0; var yaw := 0.0 if s > 0 else PI
		for v: Array in [["heavy", 26.0, 85.0], ["scout", -3.0, 84.0], ["scout", 0.0, 104.0], ["flyer", 29.0, 101.0]]: kit.vehicle_pad(v[0], kit.on_ground(v[1] * s, v[2] * s), yaw, tm)
	kit.turret(kit.on_ground(17, 80), 0.0, 0); kit.turret(kit.on_ground(-17, -80), PI, 1)
	l.keep_objectives(8.0, 6.0); l.keep(0, 0, 19)
	for r: float in W_RAMPS: l.keep_seg(Vector2(cx(r) - 12, r), Vector2(cx(r) - 52, r), 4.5)
	for r: float in E_RAMPS: l.keep_seg(Vector2(cx(r) + 12, r), Vector2(cx(r) + 42, r), 4.5)
	for r: float in E2_RAMPS: l.keep_seg(Vector2(cx(r) + 40, r), Vector2(cx(r) + 62, r), 4.5)
	_organ(); _arches(); _homes(); _sites(); _spires(); _dressing()
	kit.set_meta("probe", [Vector3(cx(-34) - 0.0, 9.4, -36), Vector3(cx(36), 9.4, 38), Vector3(88, height(88, 5), 5)])

## Wind-bored spire: stacked tapering drums with dark bore holes and a slanted broken mouth.
func spire(p: Vector3, h: float, r: float, c: Color, lean := 0.0) -> void:
	var n := maxi(3, int(h / 9.0)); var a := p.x * 1.7 + p.z; var q := p - Vector3(0, 1.0, 0); var dir := Vector3(cos(a) * lean, 1, sin(a) * lean).normalized()
	for i in n:
		var t0 := float(i) / n; var t1 := (i + 1.0) / n; var r0 := r * (1.0 - t0 * 0.62); var r1 := r * (1.0 - t1 * 0.62) * (0.9 if i % 2 else 1.04)
		var e: Vector3 = q + (dir + Vector3(l.rnd(-0.05, 0.05), 0, l.rnd(-0.05, 0.05))) * (h / n)
		l.tube(q, e + dir * 0.3, r0, r1, l.vary(c, 0.1) if i % 2 else l.vary(c.lerp(SALT, 0.18), 0.08), {"sides": 9, "collide": i < 2})
		for k in 2:
			var b := a + i * 1.9 + k * 2.6; var m := q.lerp(e, 0.55)
			var rr := lerpf(r0, r1, 0.55)
			kit.blob(m + Vector3(cos(b), 0, sin(b)) * rr * 0.96, Vector3(rr * 0.12, (h / n) * 0.3, rr * 0.34), VOID, {"collide": false, "yaw": -b})
		q = e
	kit.cyl(q + dir * 0.35, r * 0.27, 0.3, VOID, {"collide": false, "sides": 9})
func _organ() -> void:
	# ring of pipes, open to north, south and west; one giant master spire
	spire(Vector3(0, 2.6, -8), 62, 6.4, ROCK, 0.03)
	for i in 13:
		var a := deg_to_rad(-62.0 + i * 10.4); var rr := 17.0 + (i % 2) * 2.6; var hh := 40.0 - absf(i - 6.0) * 3.8 + (i % 3) * 3.0
		if i == 6 or i == 7: continue
		spire(Vector3(cos(a) * rr, height(cos(a) * rr, sin(a) * rr), sin(a) * rr), hh, 1.9, ROCK.lerp(ROCK_D, 0.15 * (i % 3)))
	for i in 6:
		var a := deg_to_rad(150.0 + i * 14.0); spire(Vector3(cos(a) * 19.5, height(cos(a) * 19.5, sin(a) * 19.5), sin(a) * 19.5), 14.0 + i % 3 * 7.0, 1.7, ROCK_D.lightened(0.1))
	for i in 9: # low cut-stone benches
		var a := TAU * i / 9 + 0.35
		if i == 6 or i == 7: continue
		kit.box(Vector3(cos(a) * 11.5, 3.15, sin(a) * 11.5 + 2), Vector3(1.1, 1.3, 4.2), CONC, {"yaw": -a, "top": SALT})
	for p: Vector3 in [Vector3(5, 3.4, -3.6), Vector3(-5.2, 3.4, -4.0)]: kit.box(p, Vector3(0.3, 0.9, 0.3), VIOLET, {"mat": "glow", "collide": false}); kit.light(p + Vector3(0, 1.5, 0), VIOLET, 12, 1.4)
	l.sandbags(Vector3(-3, 2.6, 14.5), 0.1, 5); l.sandbags(Vector3(6, 2.6, 13.5), -0.3, 4)

## Natural stone arches crossing the canyon: west mesa (10 m) to east shelf (6 m).
func _arches() -> void:
	for z: float in [-35.0, 37.0]:
		var c := cx(z); var a := Vector3(c - 27, 0, z - 2); var b := Vector3(c + 27, 0, z + 3)
		a.y = height(a.x, a.z) + 0.05; b.y = height(b.x, b.z) + 0.05
		var pts: Array = l.arc_bridge(a, b, 2.4, 11, 5.0, 1.8, ROCK.lerp(SALT, 0.25))
		for i in 11:
			var m: Vector3 = (pts[i] + pts[i + 1]) / 2; var k := absf(i - 5.0) / 5.0
			kit.blob(m - Vector3(0, 2.4 + k * k * 3.0, 0), Vector3(3.6, 1.6 + k * k * 4.0, 2.7), l.vary(ROCK_D.lightened(0.1)), {"collide": false})
			if i % 3 == 1: kit.box(m + Vector3(0, 0.55, 2.2 if i % 2 else -2.2), Vector3(2.6, 1.2, 0.8), l.vary(ROCK), {"yaw": l.rnd(-0.2, 0.2), "taper": 0.8})
		l.keep_seg(Vector2(a.x - 4, a.z), Vector2(b.x + 4, b.z), 4.0)

func bunker(p: Vector3, yaw: float, sz: Vector3) -> void:
	l.room(p, sz, yaw, CONC, ["door", [[0.0, sz.z * 0.5, 1.2, 2.0]], "door", "door"], {"roof": CONC.darkened(0.12), "th": 0.6, "roof_t": 0.7, "floor": ROCK_D, "trim": STEEL, "eave": 0.5})
	kit.light(Lib.loc(p, yaw, Vector3(0, sz.y - 0.6, 0)), Lib.LAMP, 9, 1.3); kit.box(Lib.loc(p, yaw, Vector3(0, sz.y - 0.12, 0)), Vector3(1.4, 0.12, 0.3), Lib.LAMP, {"yaw": yaw, "mat": "glow", "collide": false})
	l.keep(p.x, p.z, maxf(sz.x, sz.z) * 0.62)

func _homes() -> void:
	for s: float in [-1.0, 1.0]:
		var c := Vector3(12 * s, 0, 98 * s)
		bunker(c + Vector3(-7 * s, 0, 14.0 * s), 0.0, Vector3(10, 4, 7)); bunker(c + Vector3(7 * s, 0, 14.0 * s), 0.0, Vector3(9, 3.8, 7))
		for x: float in [-13.0, -3.0, 4.0]: l.sandbags(kit.on_ground(c.x + x * s, c.z - 21 * s), 0.0, 5.0, 3)
		l.crates(kit.on_ground(c.x - 7 * s, c.z - 9 * s), 4, CRATE, STEEL); l.barrels(kit.on_ground(c.x + 9.5 * s, c.z + 6 * s), 4, STEEL, ROCK_D)
		l.lamp(kit.on_ground(c.x - 8.5 * s, c.z + 5 * s), 5.5, Lib.LAMP, true); l.lamp(kit.on_ground(c.x + 7 * s, c.z - 9.5 * s), 5.5, Lib.LAMP, true)
		for x: float in [-4.0, 4.0]: # antenna masts
			kit.cyl(c + Vector3(x * 1.6 * s, 13, 19 * s), 0.18, 20, STEEL, {"sides": 5, "collide": false}); for i in 4: kit.box(c + Vector3(x * 1.6 * s, 10 + i * 3.4, 19 * s), Vector3(2.4 - i * 0.4, 0.1, 0.1), STEEL, {"collide": false})
		for x: float in [-6.0, 1.0, 8.0]: l.hedgehog(kit.on_ground(c.x + x * s, c.z - 27 * s), 1.1)

func _sites() -> void:
	# Listening Post: concrete sound mirrors on the mesa rim
	for i in 3:
		var p := Vector3(-73 + i * 1.0, 10, -48 + i * 12.0); p.y = height(p.x, p.z)
		kit.box(p + Vector3(0, 4.0, 0), Vector3(1.6, 8.4, 8.6), CONC, {"yaw": (i - 1) * 0.25}); kit.cyl(Lib.loc(p, (i - 1) * 0.25, Vector3(0.9, 4.4, 0)), 3.4, 0.3, ROCK_D, {"roll": PI / 2, "yaw": (i - 1) * 0.25, "collide": false}); kit.cyl(Lib.loc(p, (i - 1) * 0.25, Vector3(1.0, 4.4, 0)), 1.7, 0.4, VOID, {"roll": PI / 2, "yaw": (i - 1) * 0.25, "collide": false})
		l.keep(p.x, p.z, 6)
	bunker(Vector3(-62, 10, -49.5), 0.0, Vector3(9, 3.8, 6.5)); l.sandbags(Vector3(-51.5, 10, -36), PI / 2, 6); l.sandbags(Vector3(-55, 10, -27.5), 0.6, 4.6)
	# Relay Cairn: stacked slabs with a mast
	for i in 5: kit.box(Vector3(-69, 10.8 + i * 1.7, 45), Vector3(7 - i * 1.1, 1.8, 7 - i * 1.1), l.vary(ROCK), {"yaw": i * 0.3, "top": SALT})
	kit.cyl(Vector3(-69, 25, 45), 0.3, 14, STEEL, {"sides": 5}); kit.box(Vector3(-69, 31.6, 45), Vector3(0.5, 0.5, 0.5), Color("ff5a3a"), {"mat": "glow", "collide": false}); l.keep(-69, 45, 7)
	for i in 4: l.rope(Vector3(-69, 30, 45), Vector3(-69 + cos(i * 1.57 + 0.6) * 14, 10, 45 + sin(i * 1.57 + 0.6) * 14), 0.8, 5, 0.07, STEEL)
	bunker(Vector3(-58, 10, 51.5), 0.0, Vector3(8, 3.8, 6.5)); l.sandbags(Vector3(-48, 10, 36), PI / 2, 6)
	# Salt Works: evaporation pans, conveyor, silo
	for i in 6: # pans
		var p := Vector3(46 + (i % 3) * 7.5, 6, 45.5 + int(i / 3.0) * 7.5); p.y = height(p.x, p.z)
		kit.box(p + Vector3(0, 0.35, 0), Vector3(6, 0.9, 6), CONC); kit.box(p + Vector3(0, 0.82, 0), Vector3(5.2, 0.06, 5.2), SALT, {"collide": false}); l.keep(p.x, p.z, 4)
	kit.cyl(Vector3(71, 12, 30), 3.8, 13, STEEL, {"sides": 12}); kit.cyl(Vector3(71, 20, 30), 3.9, 3.2, ROCK_D, {"sides": 12, "top_radius": 0.5}); l.keep(71, 30, 5)
	l.slab(Vector3(71, 17, 30), Vector3(53, 7.4, 23), 1.6, 0.4, STEEL); kit.cyl(Vector3(52, 7.2, 22.5), 2.8, 2.8, SALT, {"sides": 10, "top_radius": 0.3}); l.keep(52, 22.5, 4)
	l.sandbags(Vector3(46.5, 6, 30), PI / 2 + 0.2, 5)
	# Fallen Spire: a toppled bore you can walk through
	var a := Vector3(61, 6, -61); var dr := Vector3(0.28, 0, 0.96)
	for i in 4:
		var m := a + dr * (i * 6.6); m.y = height(m.x, m.z); var yaw := atan2(-dr.x, -dr.z)
		for k in 8:
			var t := TAU * (k + 0.5) / 8.0
			if sin(t) < -0.8 or (i == 2 and k < 3): continue
			kit.box(m + Basis(Vector3.UP, yaw) * Vector3(cos(t) * 3.7, 2.7 + sin(t) * 3.7, 0), Vector3(1.0, 3.1, 6.2), l.vary(ROCK, 0.1), {"yaw": yaw, "roll": t})
		l.keep(m.x, m.z, 6)
	for i in 4: spire(kit.on_ground(66 + i * 5, -30 - i * 4), 9.0 + i * 3, 1.8, ROCK_D.lightened(0.15))
	l.sandbags(Vector3(41, 12, -42), PI / 2, 5); l.crates(Vector3(47, 12, -35), 3, CRATE, STEEL)

func _spires() -> void:
	for i in 70:
		var z: float = l.rnd(-112, 112); var x: float = l.rnd(-100, 100); var d := absf(x - cx(z))
		if d < 15.0 or not l.clear(x, z, 4.0): continue
		if absf(height(x + 2, z) - height(x - 2, z)) > 3.0 and i % 2: continue
		var big: bool = kit.rng.randf() < 0.3
		spire(kit.on_ground(x, z), l.rnd(20, 40) if big else l.rnd(7, 18), l.rnd(2.4, 3.6) if big else l.rnd(1.0, 1.9), ROCK.lerp(ROCK_D, l.rnd(0, 0.8)), l.rnd(0, 0.1)); l.keep(x, z, 4)
	for i in 26:
		var a := TAU * i / 26; spire(kit.on_ground(cos(a) * 124, sin(a) * 134), l.rnd(24, 52), l.rnd(3.5, 6.5), ROCK_D.lightened(0.08), 0.05)

func _dressing() -> void:
	l.wreck(kit.on_ground(cx(56) + 4, 56), 0.4, true); l.wreck(kit.on_ground(cx(-52) - 5, -52), 2.6, true); l.wreck(kit.on_ground(66, 2), 1.4); l.keep(cx(56) + 4, 56, 5); l.keep(cx(-52) - 5, -52, 5)
	for i in 90:
		var z: float = l.rnd(-108, 108); var x: float = l.rnd(-98, 98)
		if not l.clear(x, z, 2.6) or absf(height(x + 1.5, z) - height(x - 1.5, z)) > 1.2 or absf(height(x, z + 1.5) - height(x, z - 1.5)) > 1.2: continue
		if absf(x - cx(z)) < 6.0 and i % 3: continue
		match i % 6:
			0, 1: l.rock(kit.on_ground(x, z, 0.5), l.rnd(1.2, 2.6), ROCK, {"top": SALT})
			2: # upthrust salt plates
				for j in 3: kit.box(kit.on_ground(x + j * 1.1, z + l.rnd(-0.6, 0.6), 0.7), Vector3(2.2, 2.4, 0.5), l.vary(SALT), {"yaw": l.rnd(-0.5, 0.5), "pitch": l.rnd(0.2, 0.7), "taper": 0.7})
			3: l.sandbags(kit.on_ground(x, z), l.rnd(-0.4, 0.4), 4.8)
			4: l.crates(kit.on_ground(x, z), 3, CRATE, STEEL)
			5: l.hedgehog(kit.on_ground(x, z), 1.1)
		l.keep(x, z, 2.8)
