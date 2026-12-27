extends RefCounted
## Slag Terraces (Corrod): stepped open-pit mine. A dead bucket excavator bridges the pit; rivers of cooling slag cross the benches.
const Lib := preload("res://scripts/maps/shared/lib_a.gd")
const RUST := Color("a86a4c"); const RUST_D := Color("74503f"); const IRON := Color("5d6165"); const IRON_L := Color("8b9094")
const YELLOW := Color("c99c48"); const SOOT := Color("2e2a2c"); const HOT := Color("ff6a1c"); const CONC := Color("8f8377"); const SULPH := Color("c9b04a")
const ROADS := [161.0, -17.0, 72.0, 252.0, 205.0, 25.0, 118.0, -62.0]  # degrees of radial haul ramps
const RIVER := [Vector2(-34, -112), Vector2(-26, -84), Vector2(-14, -58), Vector2(-24, -36), Vector2(-27, -12), Vector2(-20, 12), Vector2(0, 24), Vector2(22, 18), Vector2(30, 2)]
var kit; var l
var _dirs := []
var sites := [[-98.0, 34.0, 23.0, 30.0, 15.0], [98.0, -34.0, 23.0, 30.0, 15.0], [-90.0, 63.0, 8.0, 14.0, 15.0], [90.0, -63.0, 8.0, 14.0, 15.0], [-52.0, -50.0, 10.0, 15.0, 10.0], [22.0, 42.0, 10.0, 13.0, 5.0], [56.0, -46.0, 10.0, 15.0, 10.0], [-32.0, 62.0, 10.0, 14.0, 10.0]]

static func rad(x: float, z: float) -> float:
	return sqrt(x * x / 1.3225 + z * z) + 1.8 * sin(atan2(z, x) * 5.0) + 1.0 * sin(atan2(z, x) * 11.0)
static func _step(t: float) -> float:
	var f := floorf(t); return f + clampf((t - f - 0.85) / 0.15, 0.0, 1.0)
func river(x: float, z: float) -> float:
	var d := 99.0
	if x < -44 or x > 42 or z > 36: return d
	var p := Vector2(x, z)
	for i in RIVER.size() - 1: d = minf(d, p.distance_to(Geometry2D.get_closest_point_to_segment(p, RIVER[i], RIVER[i + 1])))
	return d
func height(x: float, z: float) -> float:
	var r := rad(x, z); var t := clampf((r - 14.0) / 20.0, 0.0, 3.0)
	var h := _step(t)
	if t > 0.8 and t < 3.0:
		var k := 0.0
		for d in _dirs:
			if x * d.x + z * d.y > 0.0: k = maxf(k, 1.0 - Lib.lin(5.0, 8.0, absf(x * d.y - z * d.x)))
		h = lerpf(h, t, k)
	elif t <= 0.8:
		for d in _dirs:
			if x * d.x + z * d.y > 0.0: h = maxf(h, lerpf(h, t, 1.0 - Lib.lin(5.0, 8.0, absf(x * d.y - z * d.x))))
	h = h * 5.0 + 0.22 * sin(x * 0.31) * cos(z * 0.27)
	for s in sites:
		if absf(x - s[0]) < s[3] and absf(z - s[1]) < s[3]: h = Lib.flat(h, x, z, s[0], s[1], s[2], s[3], s[4])
	var rv := river(x, z)
	if rv < 7.0: h -= (1.0 - Lib.lin(3.4, 7.0, rv)) * 1.1
	var e := r - 108.0 - 3.0 * sin(x * 0.11) * cos(z * 0.13)
	if e > 0.0: h += Lib.lin(0.0, 8.0, e) * 17.0 + _step(minf(e / 13.0, 2.0)) * 7.0
	return h
func color(x: float, z: float, y: float, slope: float) -> Color:
	var n := sin(x * 0.17 + z * 0.09) * sin(z * 0.21 - x * 0.05)
	var g := Color("7a5c4c").lerp(Color("515356"), clampf(0.5 + n * 0.9, 0, 1))
	if slope > 0.1:
		var band := sin(y * 2.1 + sin(x * 0.06) * 1.2)
		var c := Color("3f4144").lerp(Color("8a6857"), 0.5 + 0.5 * band)
		if band > 0.8: c = Color("b9b8ae").lerp(c, 0.35)
		g = g.lerp(c, clampf((slope - 0.1) * 6.0, 0, 1))
	var rv := river(x, z)
	if rv < 9.0: g = g.lerp(SOOT, 1.0 - Lib.lin(3.0, 9.0, rv))
	return g

func build(k) -> void:
	kit = k; l = Lib.new(k)
	for a in ROADS: _dirs.append(Vector2(cos(deg_to_rad(a)), sin(deg_to_rad(a))))
	kit.env({"sky_top": Color("4d555f"), "sky_horizon": Color("a39c98"), "ground": Color("3c3a3b"), "fog_color": Color("8f8b8c"), "fog_density": 0.0024,
		"sun_dir": Vector3(-31, -128, 0), "sun_color": Color("e6e4e2"), "sun_energy": 1.6, "ambient": Color("a2abb8"), "ambient_energy": 0.7})
	kit.ambience = "machine"; kit.kill_y = -15.0
	kit.terrain(300.0, 150, height, color)
	kit.bounds = AABB(Vector3(-126, -20, -110), Vector3(252, 120, 220))
	kit.post("yard", "Shift Yard", Vector3(-98, 15, 32), 0)
	kit.post("smelter", "Smelter Row", Vector3(98, 15, -30), 1)
	kit.post("digger", "Dead Excavator", Vector3(0, 8, 0), -1)
	kit.post("crusher", "The Crusher", Vector3(-52, 10, -50), -1)
	kit.post("assay", "Assay Shed", Vector3(22, 5, 42), -1)
	kit.post("junction", "Belt Junction", Vector3(56, 10, -46), -1)
	kit.post("blast", "Blast Locker", Vector3(-32, 10, 62), -1)
	for s: float in [-1.0, 1.0]:
		var tm := 0 if s < 0 else 1; var yaw := -PI / 2 if s < 0 else PI / 2
		for v: Array in [["heavy", 101.0, 51.5], ["scout", 93.0, 13.0], ["scout", 89.0, 52.0], ["flyer", 90.0, 65.0]]:
			kit.vehicle_pad(v[0], kit.on_ground(s * v[1], -s * v[2]), yaw, tm)
	l.keep_objectives(8.5, 6.5); l.keep(0, 0, 20)
	for a: Vector2 in _dirs: l.keep_seg(a * 26.0, a * 84.0, 5.0)
	for i in RIVER.size() - 1: l.keep_seg(RIVER[i], RIVER[i + 1], 5.0)
	kit.turret(kit.on_ground(-84, 33), -PI / 2, 0); kit.turret(kit.on_ground(84, -31), PI / 2, 1)
	_slag(); _excavator(); _homes(); _crusher(); _sites(); _belts(); _dressing(); _rim()
	kit.set_meta("probe", [Vector3(0, 8, -4), Vector3(24, 9, -27)])

func _slag() -> void:
	for i in RIVER.size() - 1:
		var a: Vector2 = RIVER[i]; var b: Vector2 = RIVER[i + 1]; var n := int(ceil(a.distance_to(b) / 2.2))
		for j in n:
			var p := a.lerp(b, float(j) / n); var q := a.lerp(b, (j + 1.0) / n)
			if p.y < -103: continue
			var pa := kit.on_ground(p.x, p.y, 0.16) as Vector3; var qa := kit.on_ground(q.x, q.y, 0.16) as Vector3
			var hot := Color("c8300a").lerp(Color("f06010"), kit.rng.randf() * 0.7)
			l.beam(pa, qa + (qa - pa) * 0.12, 7.2, 0.16, hot, {"mat": "glow", "collide": false})
			var side := Vector3(-(b - a).y, 0, (b - a).x).normalized()
			for m in 3: # cooling crust plates
				if kit.rng.randf() < 0.12: continue
				var o: Vector3 = side * ((m - 1) * 2.25 + l.rnd(-0.3, 0.3))
				l.beam(pa + o + Vector3(0, 0.1, 0), qa + o + Vector3(0, 0.1, 0) - (qa - pa) * 0.1, l.rnd(1.5, 2.1), 0.14, l.vary(SOOT, 0.25), {"collide": false})
	for p in [Vector2(-26, -84), Vector2(-14, -58), Vector2(-26, -20), Vector2(0, 24), Vector2(28, 8)]: kit.light(kit.on_ground(p.x, p.y, 2.5), HOT, 20, 3.0)
	# end pool
	kit.cyl(kit.on_ground(30, 2, 0.12), 7.0, 0.2, HOT, {"mat": "glow", "collide": false, "sides": 12})
	for i in 14:
		var a := i * 2.4; var r := 1.6 * sqrt(i + 0.5); kit.cyl(Vector3(30 + cos(a) * r, height(30, 2) + 0.28, 2 + sin(a) * r), l.rnd(0.7, 1.1), 0.12, l.vary(SOOT, 0.2), {"collide": false, "sides": 6, "yaw": a})

func truss(a: Vector3, b: Vector3, w: float, h: float, c: Color, panels: int) -> void:
	var side := (b - a).cross(Vector3.UP).normalized() * w / 2; var up := Vector3(0, h, 0)
	for s: float in [-1.0, 1.0]:
		l.beam(a + side * s + up, b + side * s + up, 0.35, 0.35, c, {"collide": false}); l.beam(a + side * s, b + side * s, 0.4, 0.5, c, {"collide": false})
		for i in panels:
			var p := a.lerp(b, float(i) / panels) + side * s; var q := a.lerp(b, (i + 1.0) / panels) + side * s
			l.beam(p, p + up, 0.22, 0.22, c, {"collide": false}); l.beam(p if i % 2 else p + up, q + up if i % 2 else q, 0.18, 0.18, c, {"collide": false})
	for i in range(1, panels): var p := a.lerp(b, float(i) / panels) + up; l.beam(p - side, p + side, 0.18, 0.18, c, {"collide": false})

## Landmark: slumped excavator. Its deck (8 m) is a post; the digging boom and tail belt make bridges to the benches.
func _excavator() -> void:
	for s: float in [-1.0, 1.0]: # crawler frames
		kit.box(Vector3(s * 8.5, 1.7, 0), Vector3(4.2, 3.4, 19), IRON, {"top": RUST_D})
		for i in 9:
			kit.box(Vector3(s * 8.5, 1.7, -8.6 + i * 2.15), Vector3(4.7, 3.7, 0.7), SOOT, {"collide": false})
			kit.cyl(Vector3(s * 10.7, 1.5, -8 + i * 2), 0.8, 0.3, IRON_L, {"roll": PI / 2, "sides": 8, "collide": false})
	kit.cyl(Vector3(0, 4.9, 0), 6.5, 4.6, RUST_D, {"sides": 12, "top_radius": 7.5}); kit.cyl(Vector3(0, 3.0, 0), 7.0, 1.0, YELLOW, {"sides": 12, "collide": false})
	kit.box(Vector3(0, 7.6, 0), Vector3(20, 0.8, 18), IRON, {"top": Color("6f625a")})
	for i in 10: kit.box(Vector3(-9 + i * 2, 7.6, 9.05), Vector3(1.0, 0.85, 0.1), YELLOW if i % 2 else SOOT, {"collide": false}); kit.box(Vector3(-9 + i * 2, 7.6, -9.05), Vector3(1.0, 0.85, 0.1), YELLOW if i % 2 else SOOT, {"collide": false})
	# engine house on the west edge, open both ends, plus A-frame mast and stays
	l.room(Vector3(-7.2, 8, 0), Vector3(5.2, 4, 12), 0.0, RUST, ["open", "windows", "open", "windows"], {"roof": YELLOW.darkened(0.2), "roof_t": 0.5, "floor": Color("6f625a"), "eave": 0.4})
	kit.cyl(Vector3(-8, 14, -3), 0.7, 4, SOOT, {"sides": 8}); kit.cyl(Vector3(-8, 14, 3), 0.7, 4, SOOT, {"sides": 8})
	var mast := Vector3(1, 25, -3)
	for s: float in [-1.0, 1.0]: l.beam(Vector3(8 * s, 8, 6), mast + Vector3(s, 0, 0), 0.7, 0.7, YELLOW); l.beam(Vector3(8 * s, 8, -7), mast + Vector3(s, 0, 0), 0.6, 0.6, YELLOW.darkened(0.15))
	kit.box(mast, Vector3(3.4, 1.2, 1.6), IRON)
	# digging boom to the north-east bench (10 m)
	var d := Vector2(0.62, -0.785); var b0 := Vector3(6, 8, -8.6); var b1 := Vector3(6 + d.x * 47, 0, -8.6 + d.y * 47); b1.y = height(b1.x, b1.z) + 0.05
	l.slab(b0, b1, 4.0, 0.5, Color("7a675c")); truss(b0, b1, 4.4, 3.6, YELLOW, 11)
	l.beam(mast, b0.lerp(b1, 0.75) + Vector3(0, 3.6, 0), 0.16, 0.16, SOOT, {"collide": false}); l.beam(mast, b0.lerp(b1, 0.45) + Vector3(0, 3.6, 0), 0.16, 0.16, SOOT, {"collide": false})
	l.keep_seg(Vector2(b0.x, b0.z), Vector2(b1.x, b1.z), 4.0); l.keep(b1.x, b1.z, 5)
	# bucket wheel, fallen beside the boom
	var wc := Vector3(45, 0, -20); wc.y = height(45, -20) + 6.0
	kit.cyl(wc, 7.4, 1.6, RUST, {"sides": 16, "roll": PI / 2 - 0.2, "yaw": 0.6}); kit.cyl(wc, 3.0, 2.8, IRON, {"sides": 10, "roll": PI / 2 - 0.2, "yaw": 0.6, "collide": false})
	var wb := Basis.from_euler(Vector3(0, 0.6, PI / 2 - 0.2))
	for i in 12:
		var a := TAU * i / 12; var p: Vector3 = wc + wb * Vector3(cos(a) * 8.0, 0, sin(a) * 8.0)
		kit.blob(p, Vector3(1.5, 1.3, 1.5), YELLOW.darkened(0.1 * (i % 3)), {"sides": 6, "rings": 4, "yaw": a, "collide": i % 2 == 0})
		l.beam(wc, p, 0.3, 0.3, IRON_L, {"collide": false})
	l.keep(45, -20, 9)
	# tail belt down to the southern bench (5 m)
	var t0 := Vector3(-3, 8, 8.8); var t1 := Vector3(-11, 0, 42); t1.y = height(-11, 42) + 0.05
	l.slab(t0, t1, 3.6, 0.4, SOOT.lightened(0.12)); truss(t0, t1, 4.0, 1.1, IRON_L, 9); l.keep_seg(Vector2(-3, 8), Vector2(-11, 42), 4.0)
	kit.box(t0.lerp(t1, 0.55) - Vector3(0, 3.6, 0), Vector3(1, 7, 1), IRON)
	# side stairs from the pit floor
	var fl := height(20, -3)
	l.steps(Vector3(24.5, height(24.5, -3), -3), Vector3(10, 8, -3), 3.4, IRON_L, YELLOW, {"depth": 0.5}); l.steps(Vector3(-24.5, height(-24.5, 4) - 0.1, 7.6), Vector3(-10, 8, 7.6), 3.0, IRON_L, YELLOW, {"depth": 0.8})
	for i in 5: # deck cover
		kit.box([Vector3(8.2, 8.6, 5), Vector3(6, 8.6, -4.5), Vector3(-2, 8.6, 7.6), Vector3(-1.5, 8.6, -7.6), Vector3(8.6, 8.6, 1.4)][i], Vector3(1.4, 1.2, 1.8), RUST if i % 2 else IRON_L)
	kit.light(Vector3(0, 13, 0), Color("ffc46a"), 18, 1.4)

func lamp(x: float, z: float, h := 6.0) -> void:
	var p := kit.on_ground(x, z) as Vector3
	kit.cyl(p + Vector3(0, h / 2, 0), 0.16, h, IRON, {"sides": 5}); kit.box(p + Vector3(0, h, 0), Vector3(1.6, 0.3, 0.6), IRON, {"collide": false}); kit.box(p + Vector3(0, h - 0.2, 0), Vector3(1.4, 0.12, 0.45), Color("ffd27a"), {"mat": "glow", "collide": false})

func _homes() -> void:
	for s: float in [-1.0, 1.0]:
		var c := Vector3(s * 98, 15, -s * 32) if s < 0 else Vector3(98, 15, -30)
		var wall := Color("7f8a86") if s < 0 else RUST
		l.room(c + Vector3(s * 13, 0, 1), Vector3(9, 5.5, 22), 0.0, wall, ["door", "wall", "door", [[-6.0, 4.0, 0.0, 3.8], [6.0, 4.0, 0.0, 3.8]]] if s > 0 else ["door", [[-6.0, 4.0, 0.0, 3.8], [6.0, 4.0, 0.0, 3.8]], "door", "wall"], {"roof": IRON, "trim": YELLOW, "floor": CONC, "eave": 0.7})
		for i in 5: kit.box(c + Vector3(s * 13, 6.2, -9 + i * 5), Vector3(8, 1.0, 1.2), IRON_L, {"collide": false})
		kit.light(c + Vector3(s * 13, 4, 1), Color("ffc46a"), 14, 1.6)
		for i in 4: # corrugated cover facing the pit
			var p := kit.on_ground(c.x - s * 11, c.z - 12 + i * 8) as Vector3
			if i == 1 and s < 0 or i == 2 and s > 0: continue
			kit.box(p + Vector3(0, 0.7, 0), Vector3(1.0, 1.8, 4.6), CONC, {"taper": 0.8, "top": YELLOW})
		l.crates(kit.on_ground(c.x + s * 4, c.z + 13 * s), 5, Color("7a5a3a"), SOOT, 1.5); l.barrels(kit.on_ground(c.x + s * 5, c.z - 11.5 * s), 4, YELLOW, SOOT)
		lamp(c.x - s * 6, c.z + 9); lamp(c.x - s * 6, c.z - 9); l.keep(c.x + s * 13, c.z, 15); l.keep(c.x, c.z, 15)
	# smelter furnaces glowing behind the east home
	for i in 3:
		var p := Vector3(117, 15, -44 + i * 13)
		kit.cyl(p + Vector3(0, 6, 0), 4.4, 14, RUST_D, {"sides": 10, "top_radius": 3.0}); kit.cyl(p + Vector3(0, 13.4, 0), 2.6, 0.6, HOT, {"mat": "glow", "collide": false, "sides": 10}); kit.box(p + Vector3(-4.2, 1.6, 0), Vector3(0.6, 2.0, 2.0), HOT, {"mat": "glow", "collide": false})
		for y: float in [3.0, 7.0, 11.0]: kit.cyl(p + Vector3(0, y, 0), 4.35 - y * 0.08, 0.5, IRON, {"sides": 10, "collide": false})
	kit.light(Vector3(110, 19, -31), HOT, 24, 3.0)

func _crusher() -> void:
	var c := Vector3(-66, 10, -58)
	c.y = height(c.x, c.z)
	for x: float in [-4.0, 4.0]:
		for z: float in [-4.0, 4.0]: kit.box(c + Vector3(x, 4, z), Vector3(1.0, 9, 1.0), IRON)
	kit.box(c + Vector3(0, 10.5, 0), Vector3(11, 5, 11), RUST, {"taper": 1.0}); kit.box(c + Vector3(0, 15, 0), Vector3(12, 4, 12), RUST_D, {"collide": false}); kit.cyl(c + Vector3(0, 6.4, 0), 1.4, 4, IRON, {"sides": 8, "top_radius": 4.2})
	for i in 4: kit.box(c + Vector3(-4.5 + i * 3, 10.5, 5.6), Vector3(0.5, 5, 0.3), YELLOW, {"collide": false})
	kit.cyl(c + Vector3(0, 2.0, 0), 3.4, 4.2, Color("5c4a44"), {"sides": 8, "top_radius": 0.3})
	for s: float in [-1.0, 1.0]:
		kit.cyl(c + Vector3(9.5, 2.6, s * 3.4), 2.6, 2.2, IRON_L, {"sides": 12, "roll": PI / 2}); kit.cyl(c + Vector3(9.5, 2.6, s * 3.4), 0.7, 3.0, YELLOW, {"sides": 8, "roll": PI / 2, "collide": false})
	l.keep(c.x, c.z, 13)

func _sites() -> void:
	# Assay Shed
	l.room(Vector3(35.5, height(35.5, 45), 45), Vector3(8, 4, 9), 0.25, Color("7f8a86"), ["door", "windows", "door", "door"], {"roof": RUST, "trim": YELLOW, "floor": CONC, "eave": 0.6}); l.keep(35, 45, 8)
	for i in 5: # core-sample racks
		kit.box(Vector3(15 + i * 3.4, 5.55, 51.5), Vector3(2.4, 1.1, 1.1), IRON_L); for j in 3: kit.cyl(Vector3(14.4 + i * 3.4 + j * 0.6, 6.2, 51.5), 0.2, 1.4, [SULPH, RUST, Color("b9b0a4")][j], {"pitch": PI / 2, "collide": false, "sides": 6})
	# Blast Locker: thick bunkers with earth berm
	for p in [Vector3(-43, 10, 67), Vector3(-22, 10, 70)]:
		p.y = height(p.x, p.z)
		l.room(p, Vector3(7, 3.6, 7), 0.0, CONC, ["door", "door", "wall", "door"], {"roof": CONC.darkened(0.2), "th": 0.7, "roof_t": 0.8, "trim": HOT, "floor": CONC.darkened(0.3)}); l.keep(p.x, p.z, 6)
		kit.box(p + Vector3(0, 5.3, 0), Vector3(1.6, 1.8, 0.2), YELLOW, {"roll": PI / 4, "collide": false})
		l.barrels(p + Vector3(0, 0, 1), 3, HOT.darkened(0.15), SOOT)
	for i in 5: kit.box(kit.on_ground(-38 + i * 3.2, 52.5 + absf(i - 2.0), 0.5), Vector3(2.8, 1.3, 1.2), Color("a08a66"), {"yaw": (i - 2) * -0.25, "taper": 0.8})
	# Belt Junction: open gantry shed over the post
	var c := Vector3(56, 10, -46)
	for x: float in [-8.5, 8.5]:
		for z: float in [-8.5, 0.0, 8.5]: kit.box(c + Vector3(x, 3.4, z), Vector3(0.7, 7.2, 0.7), IRON)
	kit.box(c + Vector3(0, 7.2, 0), Vector3(19, 0.5, 19), RUST, {"top": RUST.lightened(0.05)}); for i in 6: kit.box(c + Vector3(0, 7.6, -8 + i * 3.2), Vector3(19, 0.3, 0.5), RUST_D, {"collide": false})
	for p in [Vector3(-7, 0, -6), Vector3(7, 0, 6)]: l.crates(c + p, 4, Color("7a5a3a"), SOOT, 1.4)
	kit.light(c + Vector3(0, 6, 0), Color("ffc46a"), 16, 1.8)

func belt(a: Vector3, b: Vector3) -> void: # raised conveyor on trestles; walkable
	l.slab(a, b, 3.0, 0.5, SOOT.lightened(0.1)); truss(a - Vector3(0, 0.3, 0), b - Vector3(0, 0.3, 0), 3.4, 0.9, YELLOW.darkened(0.2), int(a.distance_to(b) / 4))
	var n := int(a.distance_to(b) / 8.0)
	for i in range(0, n + 1):
		var p := a.lerp(b, float(i) / n); var g := height(p.x, p.z)
		if p.y - g > 1.6: kit.box(Vector3(p.x, (p.y + g) / 2 - 0.4, p.z), Vector3(0.6, p.y - g, 0.6), IRON)
		if i % 2: l.rock(p + Vector3(0, 0.3, 0), 0.8, Color("7c5a48"), {"collide": false})
	l.keep_seg(Vector2(a.x, a.z), Vector2(b.x, b.z), 2.6)
func _belts() -> void:
	belt(kit.on_ground(74, -53, 0.1), Vector3(60, 0, 0) + Vector3(18, height(78, -78) + 0.1, -78))
	belt(kit.on_ground(-40, -72, 0.1), kit.on_ground(6, -86, 0.1))
	belt(kit.on_ground(-60, 66, 0.1), kit.on_ground(-58, 88, 0.1))
	belt(kit.on_ground(46, 58, 0.1), kit.on_ground(54, 86, 0.1))

func _dressing() -> void:
	for i in 60: # ore heaps, boulders, cut blocks
		var a: float = l.rnd(0, TAU); var r: float = l.rnd(20, 104); var x := cos(a) * r * 1.12; var z := sin(a) * r
		if not l.clear(x, z, 3.0) or absf(height(x + 2, z) - height(x - 2, z)) > 1.0 or absf(height(x, z + 2) - height(x, z - 2)) > 1.0: continue
		match i % 4:
			0:
				var s: float = l.rnd(2.0, 3.6); kit.cyl(kit.on_ground(x, z, s * 0.42), s, s * 1.0, l.vary([Color("5c4a44"), SULPH, RUST][i % 3], 0.1), {"sides": 8, "top_radius": 0.3})
			1: l.rock(kit.on_ground(x, z, 0.8), l.rnd(1.4, 2.4), Color("82533c"))
			2: l.crates(kit.on_ground(x, z), 3 + i % 3, Color("7a5a3a"), SOOT, 1.45)
			3: # ore wagon
				var y: float = l.rnd(0, TAU); var p := kit.on_ground(x, z) as Vector3
				kit.box(p + Vector3(0, 1.25, 0), Vector3(3.6, 1.5, 2.2), IRON_L if i % 8 == 3 else YELLOW.darkened(0.1), {"yaw": y}); kit.box(p + Vector3(0, 2.0, 0), Vector3(3.1, 0.5, 1.8), Color("5c4a44"), {"yaw": y, "taper": 0.6, "collide": false})
				for q in [Vector3(-1.1, 0.45, 1.1), Vector3(1.1, 0.45, 1.1), Vector3(-1.1, 0.45, -1.1), Vector3(1.1, 0.45, -1.1)]: kit.cyl(Lib.loc(p, y, q), 0.5, 0.25, SOOT, {"yaw": y, "pitch": PI / 2, "sides": 8, "collide": false})
		l.keep(x, z, 3)
	for a: Vector2 in _dirs: # marker posts along the haul ramps
		for i in 6:
			for s: float in [-1.0, 1.0]:
				var r := 32.0 + i * 9; var p := Vector2(a.x * r - a.y * 6.2 * s, a.y * r + a.x * 6.2 * s)
				if river(p.x, p.y) < 5 or not l.clear(p.x, p.y, 0.0): continue
				kit.box(kit.on_ground(p.x, p.y, 0.6), Vector3(0.3, 1.3, 0.3), YELLOW if i % 2 else HOT, {"collide": false})
	for i in 40: # bench edge barriers
		var a := TAU * i / 40; var r := 50.0 + 20.0 * (i % 2); var x := cos(a) * r * 1.15; var z := sin(a) * r
		for q in 12:
			if rad(x, z) < r + 5.5: x *= 1.012; z *= 1.012
		if l.clear(x, z, 1.5): kit.box(kit.on_ground(x, z, 0.55), Vector3(1.0, 1.4, 4.4), l.vary(CONC), {"yaw": -a, "taper": 0.75, "top": YELLOW if i % 3 == 0 else CONC})
	for p in [[-66, 0], [66, 6], [0, 66], [10, -70], [-70, 40], [70, -60], [-20, -30], [34, 28]]: lamp(p[0], p[1], 7.0)
	for i in 3: # big pipes along the south wall
		l.tube(kit.on_ground(-10, 98 - i * 1.8, 1.0 + (i % 2) * 1.6), kit.on_ground(44, 96 - i * 1.8, 1.0 + (i % 2) * 1.6), 0.9, 0.9, [RUST, IRON_L, RUST_D][i], {"sides": 8})

func _rim() -> void: # skyline: stacks, headframes, spoil, war damage
	l.wreck(kit.on_ground(-60, 26), 1.1, true); l.wreck(kit.on_ground(70, -8), 2.6, true); l.wreck(kit.on_ground(6, 74), 0.4); l.smoke(kit.on_ground(-26, -30, 2), 30, 1.8)
	for p: Vector2 in [Vector2(-70, 12), Vector2(-72, 18), Vector2(74, -24), Vector2(78, -16), Vector2(-8, 62), Vector2(40, -66), Vector2(-14, -72)]: l.hedgehog(kit.on_ground(p.x, p.y), 1.2)
	for p: Vector3 in [Vector3(-80, 26, PI / 2), Vector3(-80, 48, PI / 2), Vector3(80, -26, PI / 2), Vector3(80, -48, PI / 2), Vector3(12, 34, 0.2), Vector3(48, -36, 0.6), Vector3(-42, -42, 0.7)]: l.sandbags(kit.on_ground(p.x, p.y), p.z, 5.5, 3)
	for i in 16:
		var a := TAU * i / 16 + 0.1; var x := cos(a) * 142.0; var z := sin(a) * 128.0; var g := height(clampf(x, -148, 148), clampf(z, -148, 148))
		if i % 3 == 0:
			for j in 2: kit.cyl(Vector3(x + j * 9, g + 14, z), 2.6, 34, IRON.lerp(RUST_D, 0.4), {"sides": 8, "top_radius": 1.8, "collide": false}); kit.cyl(Vector3(x + j * 9, g + 30.6, z), 1.9, 1.0, HOT, {"mat": "glow", "sides": 8, "collide": false})
		elif i % 3 == 1:
			for s: float in [-1.0, 1.0]: l.beam(Vector3(x + s * 7, g - 1, z), Vector3(x + s, g + 22, z), 0.9, 0.9, IRON, {"collide": false})
			kit.cyl(Vector3(x, g + 22, z), 3.4, 0.8, RUST, {"sides": 12, "pitch": PI / 2, "collide": false}); kit.box(Vector3(x, g + 9, z), Vector3(8, 0.7, 0.7), IRON, {"collide": false})
		else: kit.cyl(Vector3(x, g + 6, z), 20, 16, Color("6e4636"), {"sides": 8, "top_radius": 2.0, "collide": false})
