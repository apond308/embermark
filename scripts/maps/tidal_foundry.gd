extends RefCounted
## Tidal Foundry (Hesk): foundry piers on a drained seabed, the sea held back in standing walls. Lanes: pier deck, furnace hall row, reef of wrecks.
const Lib := preload("res://scripts/maps/shared/lib_a.gd")
const SAND := Color("e6bd5c"); const SILT := Color("b98a3e"); const STEEL := Color("d8a83c"); const STEEL_D := Color("2f6f9c"); const VERD := Color("3fb0a4")
const CONC := Color("d9c79a"); const HOT := Color("ff8a2a"); const HULL := Color("c9562f"); const WEED := Color("3f9a72"); const BONE := Color("fff0cc")
const HX := 112.0; const HZ := 86.0; const DECK := 6.0
var kit; var l
var sites := [[-93.0, 0.0, 19.0, 26.0, 0.0], [93.0, 0.0, 19.0, 26.0, 0.0], [-20.0, -54.0, 15.0, 22.0, 0.6], [50.0, -52.0, 12.0, 18.0, 0.6], [16.0, 56.0, 11.0, 17.0, 1.6], [-50.0, 50.0, 11.0, 17.0, 0.4]]

func height(x: float, z: float) -> float:
	var h := 0.35 * sin(x * 0.10 + z * 0.05) + 0.25 * sin(z * 0.22 - x * 0.04) + 0.10 * sin(x * 0.7 + z * 0.3)
	if z > 14.0: h += maxf(0.0, sin(x * 0.075 + 0.6) * sin(z * 0.09 + 0.4)) * 4.2 * Lib.lin(14.0, 34.0, z)
	if z < -14.0: h += maxf(0.0, sin(x * 0.09 + 2.0) * sin(z * 0.12)) * 1.8 * Lib.lin(14.0, 30.0, -z)
	for s in sites:
		if absf(x - s[0]) < s[3] and absf(z - s[1]) < s[3]: h = Lib.flat(h, x, z, s[0], s[1], s[2], s[3], s[4])
	if absf(z) < 14.0: h = lerpf(0.0, h, Lib.lin(7.0, 14.0, absf(z)))
	var e := maxf(absf(x) - HX + 7.0, absf(z) - HZ + 7.0)
	if e > 0.0: h += Lib.lin(0.0, 7.0, e) * (1.6 + 0.8 * sin(x * 0.3 + z * 0.25))
	return h
func color(x: float, z: float, y: float, slope: float) -> Color:
	var n := sin(x * 0.19 + z * 0.12) * sin(z * 0.23 - x * 0.08)
	var g := SAND.lerp(SILT, clampf(0.5 + n * 0.8 - y * 0.12, 0, 1))
	if y < -0.12: g = g.lerp(Color("2a7f8c"), clampf(-y * 1.6, 0, 0.8))
	return g.lerp(Color("a87c40"), clampf(slope * 4.0, 0, 0.8))

func build(k) -> void:
	kit = k; l = Lib.new(k)
	kit.env({"sky_top": Color("2f8fe0"), "sky_horizon": Color("c4ecf5"), "ground": Color("c9a04e"), "fog_color": Color("a8dcea"), "fog_density": 0.0020,
		"sun_dir": Vector3(-52, 28, 0), "sun_color": Color("fff3cf"), "sun_energy": 1.75, "ambient": Color("9fd0e8"), "ambient_energy": 0.6, "backdrop": false})
	kit.ambience = "sea"; kit.kill_y = -12.0
	kit.terrain(252.0, 126, height, color)
	kit.bounds = AABB(Vector3(-HX, -20, -HZ), Vector3(HX * 2, 110, HZ * 2))
	kit.post("lock", "Lockgate", Vector3(-95, 0, 0), 0)
	kit.post("dock", "Crane Yard", Vector3(95, 0, 0), 1)
	kit.post("crucible", "The Crucible", Vector3(0, DECK, 11), -1)
	kit.post("hall", "Furnace Hall", Vector3(-20, 0.6, -54), -1)
	kit.post("mould", "Mould Yard", Vector3(50, 0.6, -52), -1)
	kit.post("keel", "Slip Pits", Vector3(16, 1.6, 56), -1)
	kit.post("weed", "Clay Stacks", Vector3(-50, 0.4, 50), -1)
	for s: float in [-1.0, 1.0]:
		var tm := 0 if s < 0 else 1; var yaw := -PI / 2 if s < 0 else PI / 2
		for v: Array in [["heavy", 92.0, 16.0], ["scout", 90.0, -15.0], ["scout", 98.0, -16.0]]: kit.vehicle_pad(v[0], kit.on_ground(v[1] * s, v[2] * s), yaw, tm)
	kit.turret(kit.on_ground(-78, 9), -PI / 2, 0); kit.turret(kit.on_ground(78, -9), PI / 2, 1)
	l.keep_objectives(8.0, 6.5); l.keep_seg(Vector2(-80, 0), Vector2(80, 0), 9.0); l.keep_seg(Vector2(0, -36), Vector2(0, 36), 8.0)
	_sea_walls(); _pier(); _crucible(); _homes(); _hall(); _mould(); _keel(); _weed(); _dressing()
	kit.set_meta("probe", [Vector3(-40, DECK, 0), Vector3(40, DECK, 0), Vector3(0, DECK, -26), Vector3(-9, DECK, 0)])

## The held-back tide: glassy sheets in front of a dim lit depth with drifting silhouettes, foam at foot and crest.
func _sea_walls() -> void:
	for side in 4:
		var along := HX if side < 2 else HZ; var sgn := 1.0 if side % 2 == 0 else -1.0; var n := 14 if side < 2 else 11
		for i in n:
			var t := -along + (i + 0.5) * along * 2.0 / n; var w := along * 2.0 / n + 0.3; var bulge := 0.35 * sin(i * 1.7)
			var mk := func(off: float, y: float) -> Vector3: return Vector3(t, y, sgn * (HZ + off + bulge)) if side < 2 else Vector3(sgn * (HX + off + bulge), y, t)
			var dims := func(h: float, th: float) -> Vector3: return Vector3(w, h, th) if side < 2 else Vector3(th, h, w)
			var hh := 44.0 + 0.7 * sin(i * 0.9 + side)
			kit.box(mk.call(1.0, hh / 2), dims.call(hh, 1.2), Color("35595f"), {"mat": "glass"})
			for b in 9: # depth gradient: darkest at the bottom
				var bd: Vector3 = mk.call(9.0 - bulge, 44.6 * (b + 0.5) / 9.0); var bs: Vector3 = dims.call(44.6 / 9.0 + 0.05, 0.6)
				if i == 0 or i == n - 1: # close the corners
					var ext := 10.0 * (-1.0 if i == 0 else 1.0)
					if side < 2: bd.x += ext / 2; bs.x += 10.0
					else: bd.z += ext / 2; bs.z += 10.0
				kit.box(bd, bs, Color("081216").lerp(Color("24454b"), pow(b / 8.0, 1.3)), {"mat": "glow", "collide": false})
			kit.box(mk.call(3.0, hh + 0.4), dims.call(1.4, 7.0), Color("8ea3a7"), {"collide": false})
			for f in 4: # foam
				var p: Vector3 = mk.call(-0.6 - f * 0.4, 0.0); p.x += l.rnd(-w, w) * 0.5 if side < 2 else 0.0; p.z += 0.0 if side < 2 else l.rnd(-w, w) * 0.5
				kit.blob(Vector3(p.x, height(p.x, p.z) + 0.3, p.z), Vector3(l.rnd(1.6, 3.2), l.rnd(0.25, 0.6), l.rnd(1.6, 3.2)), l.vary(BONE.darkened(0.12)), {"collide": false})
			if i % 3 == 1: # large silhouettes in the water
				var q: Vector3 = mk.call(6.0, l.rnd(9, 34)); var ln: float = l.rnd(3, 7)
				kit.blob(q, Vector3(ln, ln * 0.24, 0.9) if side < 2 else Vector3(0.9, ln * 0.24, ln), Color("050a0c"), {"mat": "glow", "collide": false})
				var tail := Vector3(ln * 1.05, 0, 0) if side < 2 else Vector3(0, 0, ln * 1.05); kit.box(q + tail, Vector3(0.6, ln * 0.5, 0.6), Color("050a0c"), {"mat": "glow", "collide": false})
			if i % 4 == 2: # dead hull looming inside the wall
				var q: Vector3 = mk.call(6.5, l.rnd(6, 12)); kit.box(q, dims.call(7.0, 3.0), Color("060d10"), {"mat": "glow", "collide": false})
	# field pylons that hold the sea back
	for i in 22:
		var a := TAU * i / 22; var x := clampf(cos(a) * 160, -HX + 4, HX - 4); var z := clampf(sin(a) * 130, -HZ + 4, HZ - 4)
		if absf(z) < 9: continue
		var g := height(x, z); kit.box(Vector3(x, g + 6, z), Vector3(2.2, 13, 2.2), STEEL_D, {"taper": 0.45}); kit.cyl(Vector3(x, g + 13.4, z), 1.5, 0.5, VERD, {"sides": 10, "collide": false}); kit.box(Vector3(x, g + 14.2, z), Vector3(0.5, 1.2, 0.5), Color("8fd8d6"), {"mat": "glow", "collide": false}); l.keep(x, z, 2.5)

func _deck(a: Vector3, b: Vector3, w: float) -> void: # level pier with plates, kerbs, trestles
	var d := b - a; var n := int(d.length() / 5.0); var dir := d.normalized(); var side := dir.cross(Vector3.UP) * w / 2; var yaw := atan2(-dir.x, -dir.z)
	l.slab(a, b, w, 0.8, STEEL_D)
	for i in n:
		var m := a + d * (i + 0.5) / n
		kit.box(m + Vector3(0, 0.02, 0), Vector3(w * 0.96, 0.06, 4.6), l.vary(STEEL, 0.14), {"yaw": yaw, "collide": false})
		for s: float in [-1.0, 1.0]:
			if (i + int(s)) % 5 != 0: kit.box(m + side * s * 0.97 + Vector3(0, 0.5, 0), Vector3(0.5, 1.0, 3.9), l.vary(CONC), {"yaw": yaw})
			if i % 2 == 0:
				var p := m + side * s * 0.72; var g := height(p.x, p.z)
				l.tube(Vector3(p.x, g - 0.5, p.z) + side * s * 0.12, Vector3(p.x, DECK - 0.7, p.z), 0.75, 0.6, l.vary(HULL.lerp(STEEL_D, 0.5)), {"sides": 8}); kit.cyl(Vector3(p.x, g + 0.5, p.z) + side * s * 0.1, 1.0, 1.4, VERD.darkened(0.25), {"sides": 8, "collide": false})
		if i % 2 == 0: l.beam(m - side * 0.8 - Vector3(0, 1.2, 0), m + side * 0.8 - Vector3(0, 1.2, 0), 0.5, 0.6, STEEL_D, {"collide": false})
	for s: float in [-0.6, 0.6]: l.beam(a + side * s - Vector3(0, 1.0, 0), b + side * s - Vector3(0, 1.0, 0), 0.35, 0.5, HULL, {"collide": false})
func _pier() -> void:
	for s: float in [-1.0, 1.0]:
		_deck(Vector3(s * 16, DECK, 0), Vector3(s * 58, DECK, 0), 11.0)
		l.steps(Vector3(s * 75, 0, 0), Vector3(s * 58, DECK, 0), 10.0, CONC, STEEL_D)
		_deck(Vector3(0, DECK, s * 16), Vector3(0, DECK, s * 30), 8.0)
		l.steps(Vector3(0, height(0, s * 45), s * 45), Vector3(0, DECK, s * 30), 6.0, CONC, STEEL_D, {"depth": 1.0})
		for x: float in [26.0, 38.0, 50.0]: # deck cover
			var z := 2.6 if int(x) % 4 == 2 else -2.6
			kit.box(Vector3(s * x, DECK + 0.75, z * s), Vector3(2.6, 1.5, 1.8), l.vary(STEEL), {"taper": 0.9}); if x == 38.0: l.crates(Vector3(s * (x + 3.5), DECK, -z * s * 0.8), 3, CONC, STEEL_D, 1.2)
		l.lamp(Vector3(s * 32, DECK, 5.1), 5, Lib.LAMP, true); l.lamp(Vector3(s * 55, DECK, -5.1), 5, Lib.LAMP, true)
		for i in 3: l.tube(Vector3(s * 17, 3.0 - i * 0.2, -4.2 + i * 1.1), Vector3(s * 60, 3.0 - i * 0.2, -4.2 + i * 1.1), 0.42, 0.42, [VERD, HULL, STEEL][i], {"collide": false, "sides": 8})

## Landmark: a tilted crucible the size of a house, frozen mid-pour above the casting pit.
func _crucible() -> void:
	for c: Array in [[0, 11, 32, 10], [0, -11, 32, 10], [-11, 0, 10, 12], [11, 0, 10, 12]]:
		kit.box(Vector3(c[0], DECK - 0.4, c[1]), Vector3(c[2], 0.8, c[3]), STEEL_D, {"top": STEEL})
	for s: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			kit.box(Vector3(s * 14.2, 2.6, z * 14.2), Vector3(2.4, 6.0, 2.4), CONC); l.beam(Vector3(s * 14.4, DECK, z * 14.4), Vector3(s * 8.5, 33, z * 3.4), 1.3, 1.3, STEEL)
			for j in 3:
				var t0 := 0.2 + j * 0.27; var p := Vector3(s * 14.4, DECK, z * 14.4).lerp(Vector3(s * 8.5, 33, z * 3.4), t0)
				l.beam(p, Vector3(p.x, p.y, -p.z), 0.4, 0.4, STEEL_D, {"collide": false}) if z < 0 else l.beam(p, Vector3(-p.x, p.y, p.z), 0.4, 0.4, STEEL_D, {"collide": false})
		kit.box(Vector3(s * 8.5, 33, 0), Vector3(2.0, 2.0, 10), STEEL); kit.cyl(Vector3(s * 8.4, 21, 0), 1.6, 3.2, VERD, {"roll": PI / 2, "sides": 12, "collide": false}); l.beam(Vector3(s * 8.4, 21, 0), Vector3(s * 8.4, 33, 0), 0.5, 0.5, STEEL_D, {"collide": false})
	kit.box(Vector3(0, 33.6, 0), Vector3(22, 2.2, 3.4), STEEL_D); kit.box(Vector3(3, 36, 0), Vector3(6, 3.4, 4.2), HULL)
	var roll := 0.0; var pitch := 0.32; var b := Basis.from_euler(Vector3(pitch, 0, roll)); var o := Vector3(0, 19.5, 0)
	kit.cyl(o, 5.2, 9.5, HULL, {"top_radius": 7.2, "pitch": pitch, "sides": 16}); kit.cyl(o - b.y * 5.6, 3.2, 2.0, STEEL_D, {"top_radius": 5.2, "pitch": pitch, "sides": 16, "collide": false})
	for y: float in [-3.0, 0.4, 3.8]: kit.cyl(o + b.y * y, 6.4 + y * 0.21, 0.7, STEEL, {"pitch": pitch, "sides": 16, "collide": false})
	kit.cyl(o + b.y * 4.65, 6.6, 0.4, HOT, {"mat": "glow", "pitch": pitch, "sides": 16, "collide": false})
	for i in 7: var a := i * 2.4; kit.cyl(o + b * Vector3(cos(a) * i * 0.75, 4.95, sin(a) * i * 0.75), l.rnd(1.0, 1.7), 0.2, Color("30282a"), {"pitch": pitch, "sides": 6, "collide": false})
	# pour stream into the mould below; the pit is open between the deck rings
	var lip := o + b * Vector3(0, 4.6, 7.0)
	kit.box(lip, Vector3(2.4, 1.0, 1.6), STEEL_D, {"collide": false})
	kit.cyl(Vector3(0, 2.6, 0), 4.0, 3.8, HULL, {"sides": 12, "top_radius": 4.6}); kit.cyl(Vector3(0, 4.56, 0), 4.0, 0.16, HOT, {"mat": "glow", "sides": 12, "collide": false})
	for i in 5: var a := i * 1.3; kit.cyl(Vector3(cos(a) * 2.2, 4.68, sin(a) * 2.2), 1.1, 0.12, Color("30282a"), {"sides": 6, "collide": false})
	l.rope(o - b.y * 6.5, Vector3(0, 4.7, 0), 0.0, 4, 0.55, HOT, {"mat": "glow"})
	kit.light(Vector3(0, 9, 0), HOT, 26, 3.0); kit.light(Vector3(0, 27, 4), HOT, 20, 1.8)
	for p: Vector3 in [Vector3(-13, DECK, 9.5), Vector3(13, DECK, 12), Vector3(-12, DECK, -11), Vector3(12, DECK, -10)]: kit.box(p + Vector3(0, 0.7, 0), Vector3(2.2, 1.4, 2.2), l.vary(CONC), {"taper": 0.85})
	for s: float in [-1.0, 1.0]:
		for q: float in [-5.0, 5.0]: l.rail(Vector3(-5.8, DECK, q * 1.16), Vector3(5.8, DECK, q * 1.16), 1.1, STEEL, 2.9) if s > 0 else l.rail(Vector3(q * 1.16, DECK, -5.8), Vector3(q * 1.16, DECK, 5.8), 1.1, STEEL, 2.9)

func _homes() -> void:
	for s: float in [-1.0, 1.0]:
		var c := Vector3(s * 95, 0, 0)
		if s < 0: # lock gate: two huge leaves holding a seam in the sea
			for z: float in [-1.0, 1.0]:
				kit.box(Vector3(-109, 12, z * 6.2), Vector3(2.6, 26, 11.6), STEEL, {"yaw": z * 0.14}); for y in 6: kit.box(Vector3(-107.4, 2 + y * 4, z * 6.2), Vector3(0.9, 0.8, 11.0), STEEL_D, {"yaw": z * 0.14, "collide": false})
				kit.box(Vector3(-108, 13, z * 14), Vector3(5, 28, 4), CONC, {"taper": 0.85})
			kit.box(Vector3(-107.0, 13, 0), Vector3(0.4, 22, 0.35), Color("9fe4e2"), {"mat": "glow", "collide": false})
		else: # derrick crane
			for x: float in [-3.0, 3.0]:
				for z: float in [-3.0, 3.0]: l.beam(Vector3(106 + x, 0, z), Vector3(106 + x * 0.4, 24, z * 0.4), 0.6, 0.6, STEEL)
			kit.box(Vector3(106, 25, 0), Vector3(4, 3, 4), HULL); l.beam(Vector3(110, 27, 4), Vector3(74, 36, -14), 1.1, 1.4, STEEL, {"collide": false}); l.beam(Vector3(76, 35.4, -13), Vector3(76, 20, -13), 0.14, 0.14, STEEL_D, {"collide": false}); kit.box(Vector3(76, 18.6, -13), Vector3(4, 2.8, 3), VERD, {"collide": false})
		l.room(c + Vector3(s * 3, 0, -s * -27), Vector3(12, 4.4, 8), 0.0, CONC, ["door", "windows", "door", "windows"], {"roof": STEEL_D, "trim": VERD, "floor": SILT}); l.keep(c.x + s * 3, c.z + s * 27, 9)
		l.room(c + Vector3(s * 3, 0, -s * 28), Vector3(10, 4.0, 7), 0.0, HULL.lightened(0.15), ["door", "windows", "door", "windows"], {"roof": STEEL_D, "trim": VERD, "floor": SILT}); l.keep(c.x + s * 3, c.z - s * 28, 8)
		for z: float in [-7.0, 7.5]: l.sandbags(kit.on_ground(c.x - s * 11, z), PI / 2, 5.5, 3); l.lamp(kit.on_ground(c.x - s * 6, z * 1.1), 5.0, Lib.LAMP, true)
		l.barrels(kit.on_ground(c.x + s * 7, 8.5), 4, VERD, STEEL_D); l.crates(kit.on_ground(c.x + s * 6.5, -8.5), 4, CONC, STEEL_D)

func _hall() -> void: # roofless furnace hall: columns, broken trusses, four furnaces
	var c := Vector3(-20, 0.6, -54)
	for i in 6:
		var x := -44.0 + i * 9.6
		for z: float in [-68.0, -41.0]:
			if i == 3 and z > -50: kit.box(Vector3(x, 2.2, z), Vector3(1.3, 4, 1.3), CONC); l.rubble(kit.on_ground(x, z + 3), 2.6, 9, CONC); continue
			kit.box(Vector3(x, 6, z), Vector3(1.3, 12, 1.3), CONC)
		if i != 3: l.beam(Vector3(x, 12, -68), Vector3(x, 15, -54.5), 0.5, 0.8, STEEL_D, {"collide": false}); l.beam(Vector3(x, 12, -41), Vector3(x, 15, -54.5), 0.5, 0.8, STEEL_D, {"collide": false})
	for x: float in [-44.0, -25.0]: kit.box(Vector3(x + 5, 12.6, -48), Vector3(9.4, 0.3, 12), HULL, {"pitch": -0.22, "collide": false})
	l.wall(Vector3(-20, 0.3, -69), 0.0, 50, 7.5, 0.8, [[-14.0, 4.0, 0.0, 3.6], [-3.0, 3.0, 2.0, 5.0], [6.0, 3.0, 2.0, 5.0], [16.0, 4.0, 0.0, 3.6]], CONC.darkened(0.1)); l.keep_seg(Vector2(-46, -69), Vector2(6, -69), 3)
	for i in 4:
		var p := Vector3(-41 + i * 14, 0.4, -63)
		kit.cyl(p + Vector3(0, 3.4, 0), 2.8, 7, HULL, {"sides": 12, "top_radius": 2.2}); kit.cyl(p + Vector3(0, 10, 0), 1.0, 8, STEEL_D, {"sides": 8}); kit.box(p + Vector3(0, 1.4, 2.6), Vector3(1.7, 1.2, 0.5), HOT if i != 2 else Color("241c1c"), {"mat": "glow", "collide": false})
		for y: float in [1.0, 3.6, 6.0]: kit.cyl(p + Vector3(0, y, 0), 3.0 - y * 0.07, 0.4, STEEL_D, {"sides": 12, "collide": false})
		if i != 2: kit.light(p + Vector3(0, 2, 4.4), HOT, 11, 2.0)
	for p: Vector3 in [Vector3(-32, 0.6, -50), Vector3(-9, 0.6, -51), Vector3(-26, 0.6, -44.5)]: kit.box(p + Vector3(0, 0.7, 0), Vector3(3.4, 1.4, 1.5), l.vary(STEEL), {"yaw": p.x}); l.keep(p.x, p.z, 2.5)
	l.keep(-20, -55, 20); l.keep(-42, -55, 9); l.keep(2, -55, 9)

func _mould() -> void: # casting moulds: bell shells, ingot rows, gantry
	var c := Vector3(50, 0.6, -52)
	for i in 5:
		var a := -0.4 + i * 1.05; var p := c + Vector3(cos(a) * 13, 0, sin(a) * 13); p.y = height(p.x, p.z)
		kit.cyl(p + Vector3(0, 2.2, 0), 2.7, 4.6, VERD if i % 2 else HULL, {"sides": 14, "top_radius": 1.6}); kit.cyl(p + Vector3(0, 0.5, 0), 3.0, 0.7, STEEL_D, {"sides": 14, "collide": false}); kit.cyl(p + Vector3(0, 4.9, 0), 0.5, 1.0, STEEL_D, {"sides": 8, "collide": false}); l.keep(p.x, p.z, 3.4)
	for i in 10: var p := kit.on_ground(66 + (i % 5) * 3.0, -58 + int(i / 5.0) * 6.0, 0.45) as Vector3; kit.box(p, Vector3(1.6, 1.0, 4.2), l.vary(STEEL), {"taper": 0.8}); l.keep(p.x, p.z, 2.4)
	for z: float in [-66.0, -38.0]:
		for x: float in [36.0, 64.0]: kit.box(Vector3(x, 5.5, z), Vector3(1.0, 11.5, 1.0), STEEL)
		l.beam(Vector3(34, 11.4, z), Vector3(66, 11.4, z), 0.9, 1.1, STEEL)
	l.beam(Vector3(48, 12.2, -67), Vector3(48, 12.2, -37), 1.3, 1.0, STEEL_D); l.sandbags(c + Vector3(-8, 0, 2), PI / 2, 5)

func _keel() -> void: # Keelbreak: a trawler hull snapped in two; walk through the gap
	for half in 2:
		var o := Vector3(4.0, 0, 62) if half == 0 else Vector3(31, 0, 60); var yaw := -1.35 if half == 0 else -1.85; var sg := 1.0 if half == 0 else -1.0
		o.y = height(o.x, o.z)
		for i in 6:
			var w := 4.4 * sqrt(maxf(0.12, 1.0 - i / 6.0)); var z := sg * -(i * 2.6)
			for s: float in [-1.0, 1.0]:
				l.beam(Lib.loc(o, yaw, Vector3(s * w * 0.35, 0, -z)), Lib.loc(o, yaw, Vector3(s * w, 5.6 + i * 0.35, -z)), 0.4, 0.4, STEEL_D, {"collide": false})
				if (i + half + int(s)) % 4 != 0:
					var p := Lib.loc(o, yaw, Vector3(s * w * 0.74, 2.8, -z - 1.3 * sg)); kit.box(p, Vector3(0.35, 5.6, 2.7), l.vary(HULL, 0.16), {"yaw": yaw, "roll": -s * 0.36 * w / 4.4})
		l.beam(Lib.loc(o, yaw, Vector3(0, 0.1, 0)), Lib.loc(o, yaw, Vector3(0, 0.3, sg * 15)), 0.9, 0.5, STEEL_D, {"collide": false})
		l.keep(o.x + (-7 if half == 0 else 7), o.z, 9)
	kit.box(Vector3(24, height(24, 70) + 2.0, 70), Vector3(6, 4.4, 5), STEEL, {"roll": 0.2, "yaw": 0.4}); kit.cyl(Vector3(26, height(26, 70) + 6, 70), 1.1, 5, HULL, {"roll": 0.2, "sides": 10}); l.keep(24, 70, 5)
	l.crates(kit.on_ground(9, 50), 4, CONC, STEEL_D); l.sandbags(kit.on_ground(20, 47.5), 0.1, 5.5)
	kit.cyl(kit.on_ground(38, 48, 2.2), 2.2, 4.6, HULL, {"sides": 3, "pitch": 1.2}); l.keep(38, 48, 3)

func _weed() -> void: # Weed Stacks: columns of dead black weed and drying racks
	for i in 12:
		var a := TAU * i / 12 + 0.2; var r := 12.0 + 5 * (i % 3); var p := kit.on_ground(-50 + cos(a) * r, 50 + sin(a) * r) as Vector3
		if not l.clear(p.x, p.z, 0.5): continue
		if i % 3 == 0:
			for x: float in [-2.6, 2.6]: kit.box(p + Vector3(x, 2, 0), Vector3(0.3, 4.4, 0.3), STEEL_D)
			l.beam(p + Vector3(-3, 4, 0), p + Vector3(3, 4, 0), 0.25, 0.25, STEEL_D, {"collide": false}); for j in 6: kit.box(p + Vector3(-2.2 + j * 0.9, 2.6, 0), Vector3(0.55, 2.7, 0.08), l.vary(WEED, 0.2), {"yaw": l.rnd(-0.4, 0.4), "collide": false})
		else: kit.cyl(p + Vector3(0, 1.3, 0), 2.0, 2.8, l.vary(WEED), {"sides": 9, "top_radius": 1.0})
		l.keep(p.x, p.z, 3)

func _kelp(x: float, z: float) -> void:
	var p := kit.on_ground(x, z) as Vector3
	for i in 3:
		var q := p + Vector3(l.rnd(-0.8, 0.8), 0, l.rnd(-0.8, 0.8)); var h: float = l.rnd(2.0, 6.0)
		for j in 3: var e := q + Vector3(l.rnd(-0.5, 0.5), h / 3, l.rnd(-0.5, 0.5)); l.beam(q, e, 0.42 - j * 0.12, 0.07, l.vary(WEED, 0.2), {"collide": false}); q = e
func _dressing() -> void:
	l.wreck(kit.on_ground(-66, -30), 1.0, true); l.wreck(kit.on_ground(64, 28), 2.2, true); l.keep(-66, -30, 5); l.keep(64, 28, 5); l.smoke(Vector3(8, 9, -62), 40, 2.0)
	for i in 130:
		var x: float = l.rnd(-102, 102); var z: float = l.rnd(-77, 77)
		if not l.clear(x, z, 2.6): continue
		match i % 7:
			0, 1: _kelp(x, z); continue
			2: l.rock(kit.on_ground(x, z, 0.5), l.rnd(1.3, 2.8), Color("616b6c"))
			3: # branching dead coral
				var p := kit.on_ground(x, z) as Vector3
				for j in 5: var a := j * 1.26 + x; l.tube(p, p + Vector3(cos(a) * 1.3, l.rnd(1.4, 2.8), sin(a) * 1.3), 0.34, 0.14, l.vary(BONE.darkened(0.15)), {"sides": 5, "collide": j == 0})
			4: # sunken pipe section
				var y: float = l.rnd(0, PI); var d := Vector3(cos(y), 0, sin(y)) * 2.6; l.tube(kit.on_ground(x, z, 0.8) - d, kit.on_ground(x, z, 0.8) + d, 1.1, 1.1, l.vary(HULL), {"sides": 10})
			5: l.sandbags(kit.on_ground(x, z), l.rnd(0.9, 2.1), 4.8)
			6: l.hedgehog(kit.on_ground(x, z), 1.1) if i % 2 else l.crates(kit.on_ground(x, z), 3, CONC, STEEL_D)
		l.keep(x, z, 2.8)
	for i in 5: # anchor chain across the south reef
		var x := -30.0 + i * 5; kit.cyl(kit.on_ground(x, 34 + sin(i * 1.3) * 3, 0.5), 1.0, 0.6, STEEL_D, {"sides": 8, "pitch": 0.4 * (i % 2)})
