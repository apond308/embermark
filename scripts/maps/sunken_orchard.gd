extends RefCounted
## Drowned Timberline (Pell): a shelled winter valley of burnt giant trunks and frozen floodwater. Three lanes: north terraces, ice channel, south rows.
const Lib := preload("res://scripts/maps/shared/lib_a.gd")
const BARK := Color("45403d"); const BARK_D := Color("282625"); const MOSS := Color("dfe7ec"); const STONE := Color("8f9396")
const STONE_D := Color("62676b"); const PLANK := Color("625b55"); const AMBER := Color("a9c4d4"); const ROSE := Color("5d5552")
const SNOW := Color("e6edf2"); const MUD := Color("5e4a38")
const LEAVES := [Color("6f6b60"), Color("7d786b"), Color("5e5b54"), Color("6a675f"), Color("767268")]
const N_RAMPS := [-64.0, -8.0, 60.0]; const S_RAMPS := [-56.0, 22.0, 74.0]
const CRATERS := [[-58.0, 8.0, 5.0], [60.0, 10.0, 6.0], [-34.0, -14.0, 5.5], [33.0, 13.0, 5.0], [-70.0, 40.0, 5.0], [16.0, -46.0, 5.0], [56.0, 46.0, 6.0], [-16.0, 36.0, 4.5], [70.0, -40.0, 5.5], [-68.0, -44.0, 5.0]]
var kit; var l; var mud := FastNoiseLite.new()
# flattened sites: x, z, inner radius, outer radius, level
var sites := [[-92.0, 4.0, 19.0, 32.0, 1.6], [92.0, -4.0, 19.0, 32.0, 1.6], [0.0, 0.0, 21.0, 32.0, 1.0],
	[-34.0, -62.0, 11.0, 15.0, 6.4], [40.0, -58.0, 11.0, 15.0, 6.4], [-14.0, 62.0, 11.0, 15.0, 2.6]]

static func _step(t: float) -> float:
	var f := floorf(t); return f + clampf((t - f - 0.86) / 0.14, 0.0, 1.0)
func tn(x: float, z: float) -> float: return (-z - 24.0 + 5.0 * sin(x * 0.031 + 1.0) + 2.5 * sin(x * 0.083)) / 19.0
func ts(x: float, z: float) -> float: return (z - 26.0 + 5.0 * sin(x * 0.034 + 2.2) + 2.0 * sin(x * 0.09)) / 21.0
func _corr(x: float, list: Array) -> float:
	var d := 99.0
	for r in list: d = minf(d, absf(x - r))
	return 1.0 - Lib.lin(4.5, 7.0, d)
func height(x: float, z: float) -> float:
	var h := -0.75 + 0.55 * sin(x * 0.11 + 0.6) * cos(z * 0.13 + x * 0.03)
	var isl := sin(x * 0.075 + 2.0) * sin(z * 0.16 + x * 0.05)
	h += maxf(0.0, isl - 0.35) * 2.6
	var t := tn(x, z)
	if t > 0.0:
		var k := _corr(x, N_RAMPS)
		h = lerpf(h, 0.0, clampf(t * 4.0, 0, 1)) + lerpf(_step(minf(t, 3.2)), minf(t, 3.0), k) * 3.2 + 0.2 * sin(x * 0.2) * clampf(t, 0, 1)
	else:
		t = ts(x, z)
		if t > 0.0:
			var k := _corr(x, S_RAMPS)
			h = lerpf(h, 0.0, clampf(t * 4.0, 0, 1)) + lerpf(_step(minf(t, 2.2)), minf(t, 2.0), k) * 2.6 + 0.2 * sin(x * 0.17) * clampf(t, 0, 1)
	for c in CRATERS:
		var d: float = Vector2(x - c[0], z - c[1]).length() / c[2]
		if d < 1.6: h += -1.1 * (1.0 - smoothstep(0.0, 1.0, d)) + 0.4 * smoothstep(0.6, 1.0, d) * (1.0 - smoothstep(1.0, 1.6, d))
	for s in sites:
		if absf(x - s[0]) < s[3] and absf(z - s[1]) < s[3]: h = Lib.flat(h, x, z, s[0], s[1], s[2], s[3], s[4])
	var e := maxf(absf(x) - 113.0 - 4.0 * sin(z * 0.09), absf(z) - 88.0 - 4.0 * sin(x * 0.07))
	if e > 0.0: h += Lib.lin(0.0, 9.0, e) * (20.0 + 7.0 * sin(x * 0.05) * cos(z * 0.06)) + minf(e, 40.0) * 0.25
	return h
func color(x: float, z: float, y: float, slope: float) -> Color:
	var n := mud.get_noise_2d(x * 0.6, z * 0.6) * 1.6; var m := mud.get_noise_2d(x * 1.5 + 300.0, z * 1.5) * 1.7
	var g := SNOW.lerp(Color("a7afb4"), clampf(0.35 + n * 0.5, 0, 1)).lerp(MUD, smoothstep(0.12, 0.6, m + n * 0.35) * 0.85)
	if y < 0.35: g = Color("4c5156").lerp(g, clampf((y + 0.6) / 0.95, 0, 1))
	for c in CRATERS:
		var d: float = Vector2(x - c[0], z - c[1]).length() / c[2]
		if d < 1.5: g = Color("35322f").lerp(g, smoothstep(0.7, 1.5, d))
	if slope > 0.1: g = g.lerp(STONE_D.lerp(STONE, 0.5 + 0.5 * sin(y * 5.0 + x)), clampf((slope - 0.1) * 5.0, 0, 1))
	return g

func build(k) -> void:
	kit = k; l = Lib.new(k); mud.seed = 5; mud.frequency = 0.03; mud.fractal_octaves = 4
	kit.env({"sat": 0.5, "vivid": 0.92, "sky_top": Color("3a3d44"), "sky_horizon": Color("b3aca4"), "ground": Color("5a636b"), "fog_color": Color("a09d9a"), "fog_density": 0.0021,
		"sun_dir": Vector3(-27, 52, 0), "sun_color": Color("dfe9f5"), "sun_energy": 1.4, "ambient": Color("8f949c"), "ambient_energy": 0.42})
	kit.ambience = "wind"; kit.kill_y = -15.0
	kit.terrain(280.0, 140, height, color)
	kit.bounds = AABB(Vector3(-122, -20, -98), Vector3(244, 110, 196))
	kit.water(0.0, 300.0, Color(0.30, 0.37, 0.43, 0.86))
	kit.post("west", "Press House", Vector3(-94, 1.6, 4), 0)
	kit.post("east", "Seed Vault", Vector3(94, 1.6, -4), 1)
	kit.post("matriarch", "The Matriarch", Vector3(10.5, 1.0, 14.5), -1)
	kit.post("loft", "Cider Loft", Vector3(-34, 6.4, -61), -1)
	kit.post("graft", "Grafting Court", Vector3(40, 6.4, -57), -1)
	kit.post("sluice", "The Sluice", Vector3(-14, 2.6, 62), -1)
	for s: float in [-1.0, 1.0]:
		var tm := 0 if s < 0 else 1; var yaw := -PI / 2 if s < 0 else PI / 2
		kit.vehicle_pad("heavy", Vector3(s * 78, 1.6, s * -11.0), yaw, tm)
		kit.vehicle_pad("scout", Vector3(s * 77, 1.6, s * -1.0), yaw, tm)
		kit.vehicle_pad("scout", Vector3(s * 79, 1.6, s * 7.0), yaw, tm)
	l.keep_objectives(8.0, 5.0); l.keep(0, 0, 14)
	kit.turret(Vector3(-70, height(-70, 14), 14), -PI / 2, 0); kit.turret(Vector3(70, height(70, -14), -14), PI / 2, 1)
	_matriarch(); _bridges(); _homes(); _sites(); _terrace_walls()
	for r in N_RAMPS: l.keep_seg(Vector2(r, -20), Vector2(r, -84), 4.0)
	for r in S_RAMPS: l.keep_seg(Vector2(r, 20), Vector2(r, 72), 4.0)
	l.keep_seg(Vector2(-80, 0), Vector2(-26, 14), 5.0); l.keep_seg(Vector2(80, 0), Vector2(26, -14), 5.0); l.keep_seg(Vector2(-26, 14), Vector2(-26, -22), 5); l.keep_seg(Vector2(-26, -22), Vector2(26, -22), 5); l.keep_seg(Vector2(26, -22), Vector2(26, -14), 5)
	_ruins(); _trees(); _dressing(); _far()
	for q in [[-58, 8, 5, 34], [60, 10, 6, 42], [16, -46, 5, 30], [-68, -44, 6, 46], [56, 46, 5, 36]]: _fire(kit.on_ground(q[0], q[1], 0.3), q[2], q[3])
	kit.set_meta("probe", [Vector3(9.5, 9.0, 0), Vector3(-9.5, 9.0, 0), Vector3(-30, 9.6, -84), Vector3(30, 5.2, 78), Vector3(-44.5, 5.0, 0)])

func snag(p: Vector3, dir: Vector3, len: float, r: float, c: Color, depth := 2) -> void: # broken bare branch with a snow line on top
	var e := p + dir.normalized() * len
	l.tube(p, e, r, r * 0.35, c, {"sides": 6, "collide": false})
	if absf(dir.normalized().y) < 0.75: l.tube(p.lerp(e, 0.1) + Vector3(0, r * 0.75, 0), e + Vector3(0, r * 0.3, 0), r * 0.55, r * 0.15, SNOW, {"sides": 4, "collide": false})
	if depth > 0:
		for i in 2: snag(p.lerp(e, l.rnd(0.45, 0.85)), dir.normalized() + Vector3(l.rnd(-0.9, 0.9), l.rnd(-0.1, 0.7), l.rnd(-0.9, 0.9)), len * l.rnd(0.35, 0.55), r * 0.45, c, depth - 1)

## The central landmark: a colossal hollowed fruit tree with a plank gallery at 9 m and a spiral root to climb.
func _matriarch() -> void:
	kit.cyl(Vector3(0, 10, 0), 6.6, 20, BARK, {"top_radius": 4.4, "sides": 12})
	kit.cyl(Vector3(0, 27, 0), 4.4, 14, BARK, {"top_radius": 3.0, "sides": 10, "roll": 0.05})
	for i in 12: # bark ribs
		var a := TAU * i / 12 + 0.13
		l.tube(Vector3(cos(a) * 7.0, 0.5, sin(a) * 7.0), Vector3(cos(a + 0.25) * 4.4, 22, sin(a + 0.25) * 4.4), 0.8, 0.35, BARK_D if i % 2 else BARK.lightened(0.08), {"sides": 5, "collide": false})
	for i in 9: # root flares
		var a := TAU * i / 9 + 0.3; var r: float = l.rnd(12, 17)
		if absf(angle_difference(a, 0.95)) < 0.7: continue
		l.tube(Vector3(cos(a) * 5, 4.4, sin(a) * 5), Vector3(cos(a) * 9.5, 1.9, sin(a) * 9.5), 1.3, 0.9, BARK, {"sides": 6})
		l.tube(Vector3(cos(a) * 9.3, 2.0, sin(a) * 9.3), Vector3(cos(a + 0.2) * r, 0.4, sin(a + 0.2) * r), 0.9, 0.35, BARK_D, {"sides": 6})
	for i in 12: # gallery at 9 m
		var a := TAU * (i + 0.5) / 12
		kit.box(Vector3(cos(a) * 9.1, 8.8, sin(a) * 9.1), Vector3(6.0, 0.4, 6.9), l.vary(PLANK, 0.1), {"yaw": -a})
		l.beam(Vector3(cos(a) * 5.6, 4.6, sin(a) * 5.6), Vector3(cos(a) * 11.4, 8.7, sin(a) * 11.4), 0.4, 0.4, BARK_D, {"collide": false})
	for i in 24:
		var a := TAU * i / 24
		var gap := false
		for g in [-PI / 2, PI / 2 + 0.35, 0.0, PI]:
			if absf(angle_difference(a, g)) < 0.3: gap = true
		if not gap: kit.box(Vector3(cos(a) * 12.0, 9.5, sin(a) * 12.0), Vector3(0.3, 1.0, 2.7), l.vary(PLANK.darkened(0.15)), {"yaw": -a})
	# two climbing roots, one facing each home side
	for s in [0.0, PI]:
		var pts := []
		for i in 9:
			var a: float = s - 1.35 + i * 0.17; var r: float = lerpf(20.5, 13.2, i / 8.0)
			pts.append(Vector3(cos(a) * r, lerpf(1.0, 9.0, i / 8.0), sin(a) * r))
		pts.append(Vector3(cos(s) * 10.5, 9.0, sin(s) * 10.5))
		for i in pts.size() - 1:
			var d: Vector3 = (pts[i + 1] - pts[i]).normalized()
			l.slab(pts[i], pts[i + 1] + d * 0.4 * float(i < 8), 3.4, 0.6, l.vary(BARK.lightened(0.12), 0.06))
			var side := d.cross(Vector3.UP).normalized() * 1.7
			l.tube(pts[i] + side, pts[i + 1] + side, 0.32, 0.32, BARK_D, {"sides": 5, "collide": false}); l.tube(pts[i] - side, pts[i + 1] - side, 0.32, 0.32, BARK_D, {"sides": 5, "collide": false})
			if i > 2: l.tube(pts[i] - Vector3(0, 0.4, 0), Vector3(pts[i].x * 1.06, 0.6, pts[i].z * 1.06), 0.4, 0.7, BARK_D, {"sides": 5})
	# shell-torn crown: splintered rim and a few surviving limbs
	for i in 11:
		var a := TAU * i / 11; var hh: float = l.rnd(3.0, 11.0)
		l.tube(Vector3(cos(a) * 2.6, 32, sin(a) * 2.6), Vector3(cos(a) * 3.3, 33.5 + hh, sin(a) * 3.3), 0.95, 0.08, BARK if i % 2 else BARK_D, {"sides": 5, "collide": false})
	for i in 6:
		var a := TAU * i / 6 + 0.4
		snag(Vector3(cos(a) * 3, 20 + i * 2.1, sin(a) * 3), Vector3(cos(a), l.rnd(0.15, 0.6), sin(a)), l.rnd(10, 17), 1.1, BARK, 3)
	kit.light(Vector3(0, 13, 13), AMBER, 20, 1.2); kit.light(Vector3(0, 13, -13), AMBER, 20, 1.2)

func _bridge(a: Vector3, b: Vector3, rise: float, n: int) -> void:
	var pts: Array = l.arc_bridge(a, b, rise, n, 3.2, 0.7, BARK.lightened(0.14))
	var side := (b - a).cross(Vector3.UP).normalized() * 1.65
	for i in n:
		for s: float in [-1.0, 1.0]:
			var w0 := 0.35 * sin(i * 1.3 + s); var w1 := 0.35 * sin((i + 1) * 1.3 + s)
			l.tube(pts[i] + side * s + Vector3(0, w0, 0), pts[i + 1] + side * s + Vector3(0, w1, 0), 0.38, 0.38, BARK_D, {"sides": 5, "collide": false})
		if i > 0 and i % 2 == 0:
			var g: float = height(pts[i].x, pts[i].z) - 0.6
			l.tube(pts[i] - Vector3(0, 0.5, 0) + side * 0.4, Vector3(pts[i].x + side.x * 1.3, g, pts[i].z + side.z * 1.3), 0.5, 0.75, BARK, {"sides": 6})
			l.tube(pts[i] - Vector3(0, 0.5, 0) - side * 0.4, Vector3(pts[i].x - side.x * 1.3, g, pts[i].z - side.z * 1.3), 0.45, 0.65, BARK_D, {"sides": 6})
			for j in 3: # hanging rootlets
				var q: Vector3 = pts[i] + side * l.rnd(-1, 1) - Vector3(0, 0.5, 0)
				var ln: float = l.rnd(0.8, 2.2); kit.cyl(q - Vector3(0, ln / 2, 0), 0.03, ln, MOSS, {"collide": false, "sides": 4, "top_radius": 0.09})
	l.keep_seg(Vector2(a.x, a.z), Vector2(b.x, b.z), 3.0)
func _bridges() -> void:
	_bridge(Vector3(0, 9.0, -11.0), Vector3(-6, height(-6, -64) + 0.05, -64), 1.2, 9)
	_bridge(Vector3(-4, 9.0, 10.6), Vector3(4, height(4, 56) + 0.05, 56), 1.6, 9)
	for x: float in [-46.0, 50.0]:
		var zn := -30.0
		while tn(x, zn) < 1.12: zn -= 0.5
		var zs := 30.0
		while ts(x, zs) < 1.12: zs += 0.5
		_bridge(Vector3(x, height(x, zn) + 0.05, zn), Vector3(x + 3, height(x + 3, zs) + 0.05, zs), 2.2, 12)

func lantern(p: Vector3) -> void:
	kit.cyl(p + Vector3(0, 1.5, 0), 0.12, 3.0, BARK_D, {"sides": 5}); l.beam(p + Vector3(0, 2.9, 0), p + Vector3(0.9, 3.2, 0), 0.1, 0.1, BARK_D, {"collide": false})
	kit.blob(p + Vector3(0.9, 2.75, 0), Vector3(0.13, 0.2, 0.13), AMBER, {"mat": "glow", "collide": false})

func _homes() -> void:
	for s: float in [-1.0, 1.0]:
		var c := Vector3(s * 94, 1.6, -s * 4.0); var yaw := -PI / 2 if s < 0 else PI / 2
		var wall := Color("85898c") if s < 0 else Color("7b8286")
		# long hall behind the post, open toward it
		l.room(c + Vector3(s * 13.5, 0, 0), Vector3(20, 5.2, 9), yaw, wall, [[[-6.0, 3.2, 0.0, 3.4], [0.0, 3.2, 0.0, 3.4], [6.0, 3.2, 0.0, 3.4]], "door", "wall", "door"], {"roof": Color("3f4448"), "trim": BARK_D, "eave": 0.9, "floor": STONE_D})
		for i in 3: kit.box(c + Vector3(s * 13.5, 6.0 + i * 0.75, 0), Vector3(8.6 - i * 2.6, 0.8, 21 - i * 1.5), l.vary(Color("4a5055"), 0.06), {"collide": i == 0})
		for i in 5: kit.box(c + Vector3(s * 8.85, 2.6, -9.9 + i * 4.95), Vector3(0.5, 5.2, 0.5), BARK_D, {"collide": false})
		if s < 0: # cider press: screw, plate, vat
			kit.cyl(c + Vector3(-13.5, 1.0, 0), 1.7, 2.0, PLANK, {"sides": 10}); kit.cyl(c + Vector3(-13.5, 2.4, 0), 1.5, 0.3, STONE, {"sides": 10}); kit.cyl(c + Vector3(-13.5, 3.7, 0), 0.3, 2.6, BARK_D, {"sides": 6})
		else: # seed racks
			for i in 4:
				kit.box(c + Vector3(14.5, 1.1, -6 + i * 4), Vector3(2.2, 2.2, 0.8), PLANK); for j in 3: kit.blob(c + Vector3(13.8 + j * 0.7, 2.4, -6 + i * 4), Vector3(0.26, 0.36, 0.26), STONE_D if j % 2 else ROSE, {"collide": false})
		kit.light(c + Vector3(s * 13, 4, 0), AMBER, 13, 1.6)
		# curved stone breastworks facing the valley
		for i in 7:
			if i == 3: continue
			var a := (i - 3) * 0.36; var p := c + Vector3(-s * cos(a) * 22, 0, sin(a) * 22)
			if absf(p.z - s * -4) < 15 and absf(p.z) < 13.5 and absf(p.x) < 80: continue
			p.y = height(p.x, p.z) + 0.5
			kit.box(p, Vector3(1.0, 1.7, 5.4), l.vary(STONE), {"yaw": -a * -s, "top": MOSS})
		for z: float in [-15.5, 15.5]:
			l.crates(c + Vector3(-s * 1, 0, z), 5, PLANK, BARK_D); l.barrels(c + Vector3(s * 5, 0, z * 0.95), 3, Color("4c5358"), STONE_D)
			lantern(c + Vector3(-s * 6, 0, z * 0.72))
		l.keep(c.x + s * 13, c.z, 13); l.keep(c.x, c.z + 15.5, 3); l.keep(c.x, c.z - 15.5, 3)

func _sites() -> void:
	# Cider Loft: two-storey vat house, upper floor reached from the terrace behind
	var c := Vector3(-46, 6.4, -61)
	kit.cyl(c + Vector3(0, 3.6, 0), 4.2, 7.2, Color("565d62"), {"sides": 12, "top_radius": 4.6}); kit.cyl(c + Vector3(0, 9.0, 0), 5.4, 3.6, Color("3f4448"), {"sides": 12, "top_radius": 0.5})
	for y: float in [1.2, 3.6, 6.0]: kit.cyl(c + Vector3(0, y, 0), 4.55, 0.3, BARK_D, {"sides": 12, "collide": false})
	l.room(Vector3(-24, 6.4, -65), Vector3(8, 4.2, 9), 0.0, Color("85898c"), ["windows", "door", [[-0.5, 3.0, 0.0, 3.1]], "door"], {"roof": Color("4a5055"), "trim": BARK_D, "eave": 0.6})
	for i in 4: l.tube(Vector3(-41.5, 7.6 + i * 0.6, -58 + i), Vector3(-28, 9.4, -66 + i * 1.6), 0.14, 0.14, Color("4a4f53"), {"collide": false, "sides": 5})
	# Grafting Court: ring of potting benches and trellis
	c = Vector3(40, 6.4, -57)
	for i in 8:
		if i % 4 == 1: continue
		var a := TAU * i / 8; var p := c + Vector3(cos(a) * 9.0, 0, sin(a) * 9.0)
		kit.box(p + Vector3(0, 0.55, 0), Vector3(1.4, 1.1, 4.4), PLANK, {"yaw": -a, "top": Color("3d3a37")})
		for j in 3: kit.cyl(p + Basis(Vector3.UP, -a) * Vector3(0, 1.7, (j - 1) * 1.4), 0.5, 1.3, LEAVES[(i + j) % 4], {"collide": false, "sides": 5, "top_radius": 0.0})
	for i in 5:
		var x := 28.0 + i * 6
		kit.box(Vector3(x, 8.4, -69.5), Vector3(0.35, 4.4, 0.35), BARK_D); kit.box(Vector3(x, 8.4, -46.5), Vector3(0.35, 4.4, 0.35), BARK_D) if x < 36 or x > 46 else null
	l.beam(Vector3(27, 10.5, -69.5), Vector3(53, 10.5, -69.5), 0.3, 0.3, BARK_D, {"collide": false})
	for i in 9: l.rope(Vector3(28 + i * 3, 10.5, -69.5), Vector3(28 + i * 3, 11.5, -58), 1.2, 4, 0.09, MOSS)
	# The Sluice: stone gate with wheel, water spill to the channel
	c = Vector3(-14, 2.6, 62)
	for s: float in [-1.0, 1.0]: kit.box(c + Vector3(s * 12, 2.2, 3), Vector3(2.6, 5.4, 5), STONE, {"taper": 0.85, "top": MOSS})
	kit.box(c + Vector3(0, 5.6, 10.5), Vector3(20, 1.2, 1.4), STONE_D); kit.box(c + Vector3(0, 2.4, 10.8), Vector3(14, 5.2, 0.8), PLANK.darkened(0.2))
	kit.cyl(c + Vector3(-19, 3.4, 0), 4.6, 1.4, BARK, {"sides": 12, "roll": PI / 2, "collide": false}); kit.cyl(c + Vector3(-19, 3.4, 0), 3.4, 1.6, BARK_D, {"sides": 12, "roll": PI / 2, "collide": false})
	for i in 12:
		var a := TAU * i / 12; kit.box(c + Vector3(-19, 3.4 + sin(a) * 4.8, cos(a) * 4.8), Vector3(2.0, 0.25, 1.5), PLANK, {"pitch": -a, "collide": false})
	kit.box(c + Vector3(-19, 1.2, 0), Vector3(1.2, 4, 1.4), STONE)
	l.keep(-46, -61, 7); l.keep(-24, -65, 8); l.keep(40, -57, 13); l.keep(-14, 62, 13); l.keep(-33, 62, 6)

func _terrace_walls() -> void:
	# broken coping stones on terrace lips: knee and chest cover with gaps
	for x in range(-104, 106, 6):
		for lev: float in [1.0, 2.0]:
			for side in 2:
				if side == 1 and lev > 1.5 and x % 4 == 0: continue
				if _corr(x, N_RAMPS if side == 0 else S_RAMPS) > 0.0 or kit.rng.randf() < 0.3: continue
				var z := -20.0 if side == 0 else 20.0; var guard := 0
				while (tn(x, z) if side == 0 else ts(x, z)) < lev + 0.05 and guard < 200: z += -0.4 if side == 0 else 0.4; guard += 1
				if not l.clear(x, z, 1.0) or absf(z) > 84 or (absf(x) > 74 and absf(z) < 34): continue
				kit.box(Vector3(x, height(x, z) + 0.35, z), Vector3(l.rnd(3.0, 5.2), 1.5, 0.9), l.vary(STONE), {"yaw": l.rnd(-0.15, 0.15), "top": MOSS if kit.rng.randf() < 0.6 else STONE.lightened(0.1)})

func tree(x: float, z: float, s: float) -> void:
	var b := Vector3(x, height(x, z), z); var hgt: float = 13.0 * s * l.rnd(0.45, 1.25); var bark: Color = l.vary(BARK if kit.rng.randf() < 0.5 else BARK_D, 0.12)
	var top := b + Vector3(l.rnd(-1.8, 1.8), hgt, l.rnd(-1.8, 1.8)); var r := 0.95 * s
	l.tube(b - Vector3(0, 0.8, 0), top, r, r * 0.5, bark, {"sides": 8})
	for i in 4: # splintered tip
		var a := TAU * i / 4 + x; var o := Vector3(cos(a), 0, sin(a)) * r * 0.3
		l.tube(top + o - Vector3(0, 0.6, 0), top + o * 1.4 + Vector3(0, l.rnd(0.5, 2.6) * s, 0), r * 0.26, 0.03, bark.lightened(0.1), {"sides": 4, "collide": false})
	var a0: float = l.rnd(0, TAU)
	for i in 3:
		var a := a0 + TAU * i / 3
		l.tube(b + Vector3(0, 1.3 * s, 0), b + Vector3(cos(a) * 2.4 * s, -0.5, sin(a) * 2.4 * s), 0.5 * s, 0.2 * s, bark.darkened(0.12), {"sides": 5, "collide": false})
	for i in 4:
		var a := a0 + i * 1.9
		snag(b.lerp(top, l.rnd(0.45, 0.95)), Vector3(cos(a), l.rnd(-0.1, 0.8), sin(a)), l.rnd(2.2, 5.0) * s, 0.26 * s, bark, 1)

func _trees() -> void:
	var n := 0
	for gz in range(-92, 98, 15):
		for gx in range(-108, 112, 15):
			var x: float = gx + l.rnd(-4, 4); var z: float = gz + l.rnd(-4, 4)
			if absf(x) > 108 or absf(z) > 86 or not l.clear(x, z, 3.0): continue
			if absf(z) < 26 and kit.rng.randf() < 0.55: continue
			if absf(x) > 70 and absf(z) < 24: continue
			tree(x, z, l.rnd(0.85, 1.35)); l.keep(x, z, 3.0); n += 1

func _dressing() -> void:
	for i in 34: # frost-split boulders and fallen trunks: cover
		var x: float = l.rnd(-100, 100); var z: float = l.rnd(-80, 78)
		if not l.clear(x, z, 2.6): continue
		var r: float = l.rnd(0.9, 1.7)
		if i % 2:
			kit.blob(kit.on_ground(x, z, r * 0.4), Vector3(r * 1.5, r, r * 1.1), l.vary(STONE_D), {"yaw": l.rnd(0, TAU), "top": SNOW})
			kit.box(kit.on_ground(x + r, z + 0.6, 0.3), Vector3(r, r * 0.9, r * 1.2), l.vary(STONE), {"yaw": l.rnd(0, TAU), "roll": l.rnd(-0.5, 0.5), "taper": 0.7, "top": SNOW})
		else:
			var a: float = l.rnd(0, TAU); var d := Vector3(cos(a), 0, sin(a)) * 3.2
			l.tube(kit.on_ground(x - d.x, z - d.z, 0.5), kit.on_ground(x + d.x, z + d.z, 0.5), 0.75, 0.55, BARK_D, {"sides": 8})
			l.tube(kit.on_ground(x - d.x, z - d.z, 1.05), kit.on_ground(x + d.x, z + d.z, 0.92), 0.4, 0.28, SNOW, {"sides": 5, "collide": false})
		l.keep(x, z, r + 1.2)
	for i in 26: # baskets, crates
		var x: float = l.rnd(-98, 98); var z: float = l.rnd(-80, 78)
		if not l.clear(x, z, 2.5) or height(x, z) < 0.3: continue
		if i % 2: l.crates(kit.on_ground(x, z), 3, PLANK, BARK_D, 1.25)
		else:
			kit.cyl(kit.on_ground(x, z, 0.5), 0.9, 1.3, Color("4f565c"), {"sides": 9, "top_radius": 1.15}); for j in 4: kit.blob(kit.on_ground(x + cos(j * 1.6) * 0.5, z + sin(j * 1.6) * 0.5, 1.25), Vector3.ONE * 0.42, ROSE if j % 2 else Color("6b6460"), {"collide": false, "sides": 6, "rings": 4})
		l.keep(x, z, 2)
	for i in 70: # reeds and lily pads
		var x: float = l.rnd(-108, 108); var z: float = l.rnd(-30, 32); var g := height(x, z)
		if g > 0.15: continue
		if i % 3 == 0 or g < -0.9: kit.cyl(Vector3(x, 0.04, z), l.rnd(0.7, 1.6), 0.07, l.vary(Color("c3ced6")), {"collide": false, "sides": 8})
		else:
			for j in 4: kit.cyl(Vector3(x + l.rnd(-0.7, 0.7), g + 0.95, z + l.rnd(-0.7, 0.7)), 0.09, l.rnd(1.8, 2.8), l.vary(Color("3c3a38")), {"collide": false, "sides": 4, "top_radius": 0.0, "roll": l.rnd(-0.15, 0.15)})
	for i in 60: # tufts
		var x: float = l.rnd(-108, 108); var z: float = l.rnd(-86, 84)
		if height(x, z) < 0.4 or not l.clear(x, z, -4.0): continue
		for j in 7: # dead grass blades
			var a := TAU * j / 7; kit.cyl(kit.on_ground(x + cos(a) * 0.22, z + sin(a) * 0.22, 0.3), 0.035, l.rnd(0.6, 1.1), l.vary(LEAVES[j % 5], 0.15), {"collide": false, "sides": 3, "top_radius": 0.0, "roll": -cos(a) * 0.4, "pitch": sin(a) * 0.4})
	for x: float in [-84.0, -30.0, 14.0, 76.0]: lantern(kit.on_ground(x, -30.0 if x < 0 else 33.0))

func _far() -> void: # burnt treeline on the valley rim
	for i in 60:
		var a := TAU * i / 60; var x: float = cos(a) * 131.0 + l.rnd(-5, 5); var z: float = sin(a) * 108.0 + l.rnd(-5, 5)
		var b := Vector3(x, height(x, z) - 0.5, z); var hh: float = l.rnd(9, 24)
		l.tube(b, b + Vector3(l.rnd(-2, 2), hh, l.rnd(-2, 2)), 1.1, 0.12, BARK_D, {"sides": 5, "collide": false})
		for j in 3: snag(b + Vector3(0, hh * l.rnd(0.4, 0.8), 0), Vector3(l.rnd(-1, 1), 0.4, l.rnd(-1, 1)), l.rnd(2, 5), 0.25, BARK_D, 0)

func _ruins() -> void: # shelled timber-works: stepped concrete stubs, bent rebar, fallen slabs
	var n := 0
	for i in 160:
		if n >= 20: break
		var x: float = l.rnd(-96, 96); var z: float = l.rnd(-78, 76)
		if not l.clear(x, z, 5.5) or height(x, z) < -0.7: continue
		n += 1; var yaw: float = l.rnd(0, TAU); var bs := Basis(Vector3.UP, yaw)
		for side in 2:
			var parts: int = 3 + kit.rng.randi() % 2
			for k in parts:
				var hh: float = lerpf(l.rnd(3.4, 5.0), 0.9, float(k) / (parts - 1)); var q := Vector3(0.9 + k * 1.8, 0, 0) if side == 0 else Vector3(0, 0, 0.9 + k * 1.8)
				var wp: Vector3 = Vector3(x, 0, z) + bs * q; wp.y = height(wp.x, wp.z) + hh / 2 - 0.5
				kit.box(wp, Vector3(1.85, hh + 1.0, 0.6) if side == 0 else Vector3(0.6, hh + 1.0, 1.85), l.vary(STONE, 0.08), {"yaw": yaw, "top": SNOW})
				if k % 2: l.tube(wp + Vector3(0, hh / 2, 0), wp + Vector3(l.rnd(-0.5, 0.5), hh / 2 + 1.5, l.rnd(-0.5, 0.5)), 0.05, 0.04, BARK_D, {"sides": 4, "collide": false})
		var sp: Vector3 = Vector3(x, 0, z) + bs * Vector3(3.2, 0, 3.2)
		kit.box(kit.on_ground(sp.x, sp.z, 0.35), Vector3(2.6, 0.5, 1.9), l.vary(STONE_D), {"yaw": yaw + 0.6, "roll": 0.22, "top": SNOW})
		l.keep(x, z, 6.0)

func _fire(p: Vector3, size: float, rise: float) -> void: # burning wreckage: small hot accent in a cold place
	kit.smoke(p + Vector3(0, 1.0, 0), size, rise); kit.light(p + Vector3(0, 1.6, 0), Color("ff7a2e"), 15, 3.0)
	for i in 6:
		var a: float = TAU * i / 6 + l.rnd(-0.3, 0.3); var d := Vector3(cos(a), 0, sin(a))
		l.beam(p + d * 0.4, p + d * l.rnd(1.6, 2.6) + Vector3(0, l.rnd(0.2, 1.5), 0), 0.28, 0.28, BARK_D, {"collide": false})
		kit.cyl(p + d * l.rnd(0.2, 0.9) + Vector3(0, 0.6, 0), 0.22, l.rnd(0.8, 1.5), Color("ff6a1c") if i % 2 else Color("ffa53a"), {"mat": "glow", "collide": false, "sides": 5, "top_radius": 0.0})
