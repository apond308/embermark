extends RefCounted
## Windmill Steppe: a frozen grey battlefield of seized turbines. West farm vs east silos.
## Lanes: sunken farmstead (north, -4), the fallen giant turbine and dry ford (middle), turbine hill (south, +8).
const Parts := preload("res://scripts/maps/kit_parts.gd")
const GRASS := Color("c08a2e")
const GRASS_HI := Color("e8b84a")
const EARTH := Color("8a4a2c")
const PALE := Color("f0dcb0")
const TEAL := Color("2f7f86")
const WOOD := Color("7a4a2c")
const STONE := Color("a8906e")
var k
var p: Parts

func _h(x: float, z: float) -> float:
	var h: float = 1.5 + p.noise.get_noise_2d(x * 0.9, z * 0.9) * 5.5 + p.noise.get_noise_2d(x * 3.0, z * 3.0) * 0.6
	h += 7.0 * exp(-(pow((x - 18.0) / 34.0, 2) + pow((z - 68.0) / 24.0, 2))) # turbine hill
	var bed := absf(x - 14.0 * sin(z * 0.03) - 4.0) # dry stream winding north to south
	h -= 2.6 * smoothstep(13.0, 4.0, bed)
	var e := maxf(absf(x), absf(z)) + p.noise.get_noise_2d(x * 1.5, z * 1.5) * 9.0 - 114.0 # bluffs
	if e > 0.0: h += minf(e * 1.9, 24.0)
	return h

func _c(x: float, z: float, y: float, slope: float) -> Color:
	var n: float = p.noise.get_noise_2d(x * 1.6 + 40.0, z * 1.6)
	var c := GRASS.lerp(GRASS_HI, clampf(n * 1.2 + 0.4 + 0.12 * sin(x * 0.35 + z * 0.2), 0, 1))
	if absf(x - 14.0 * sin(z * 0.03) - 4.0) < 4.5: c = c.lerp(Color("b3c0c8"), 0.8)
	c = c.lerp(Color("c2ccd3"), smoothstep(0.05, 0.3, n) * 0.8) # snow lies in patches
	if p.road_d(x, z) < 2.8: c = c.lerp(Color("4d4b4b"), 0.75)
	if p.cut_d(x, z) < 2.6: c = Color("3f3e40")
	if slope > 0.16: c = c.lerp(EARTH.lerp(Color("6b7178"), 0.5 + 0.5 * sin(y * 1.6)), clampf((slope - 0.16) * 7.0, 0, 1))
	return c

func build(kit) -> void:
	k = kit; p = Parts.new(kit)
	kit.env({"sky_top": Color("4a86c4"), "sky_horizon": Color("ffc67a"), "ground": Color("a8752e"), "fog_color": Color("f2c088"), "fog_density": 0.0016, "sun_dir": Vector3(-24, 58, 0),
		"sun_color": Color("ffcf86"), "sun_energy": 1.8, "ambient": Color("9aa8c8"), "ambient_energy": 0.55, "hills": Color("a05a34"), "hill_tops": Color("d98f4e")})
	kit.ambience = "wind"; kit.kill_y = -20.0
	p.pad(-100, 12, 17, 2.0, 10); p.pad(100, -12, 17, 2.0, 10); p.pad(-14, -64, 15, -3.0, 9); p.pad(8, 68, 13, 9.0, 12); p.pad(6, 0, 8, 0.0, 9); p.pad(52, 26, 11, 2.0, 8); p.pad(-50, -26, 9, 2.0, 8); p.pad(-52, 40, 9, 3.0, 8); p.pad(52, -46, 9, 2.0, 8)
	p.road(Vector3(-84, 2, 10), Vector3(6, 0, 4), 4.0); p.road(Vector3(6, 0, 4), Vector3(84, 2, -10), 4.0)
	p.road(Vector3(-86, 2, 2), Vector3(-26, -3, -60), 3.6); p.road(Vector3(0, -3, -64), Vector3(88, 2, -20), 3.6)
	p.road(Vector3(-88, 2, 22), Vector3(6, 9, 70), 3.6); p.road(Vector3(30, 9, 66), Vector3(90, 2, 2), 3.6)
	p.trench([Vector2(-72, -34), Vector2(-58, -40), Vector2(-46, -40), Vector2(-34, -52)]); p.trench([Vector2(-34, 16), Vector2(-22, 24), Vector2(-8, 24), Vector2(4, 34), Vector2(4, 48)]); p.trench([Vector2(24, -52), Vector2(34, -38), Vector2(30, -26), Vector2(20, -20)])
	p.trench([Vector2(66, -44), Vector2(74, -52), Vector2(86, -48)]); p.trench([Vector2(-68, 42), Vector2(-78, 34), Vector2(-76, 26)]); p.trench([Vector2(38, 42), Vector2(46, 48), Vector2(58, 44)])
	for i in 34:
		var x := p.rf(-95, 95); var z := p.rf(-95, 95)
		if not p.busy(x, z, 12.0): var r := p.rf(2.6, 6.0); p.crater(x, z, r, r * 0.3)
	p.terrain(272.0, 160, _h, _c)
	kit.bounds = AABB(Vector3(-122, -40, -122), Vector3(244, 160, 244))
	p.backdrop(132.0, 330.0, 3, 56, func(a, t): return -3.0 + sin(a * 9.0) * 3.0 * t, Color("565c62"), Color("6f7880"))
	_giant(); _farm(); _hill(); _homes(); _outposts(); _fields()
	for q in [[-62.0, -88.0, 42.0], [70.0, -84.0, 38.0], [-84.0, 82.0, 40.0], [88.0, 78.0, 36.0], [18.0, 86.0, 34.0]]: _turbine(k.on_ground(q[0], q[1]), q[2], -p.rf(0.1, 2.0))
	kit.post("barn", "Black Barn Rise", kit.on_ground(-100, 12), 0); kit.post("silos", "Silo Nine", kit.on_ground(100, -12), 1)
	kit.post("giant", "The Fallen Giant", kit.on_ground(0, 0), -1); kit.post("farm", "Sunken Farmstead", kit.on_ground(-14, -64), -1)
	kit.post("hill", "Turbine Hill", kit.on_ground(8, 66), -1); kit.post("granary", "The Granary", kit.on_ground(52, 26), -1); kit.post("well", "Drover's Well", kit.on_ground(-50, -26), -1)
	kit.vehicle_pad("scout", kit.on_ground(-90, 24), -PI / 2, 0); kit.vehicle_pad("heavy", kit.on_ground(-88, 3), -PI / 2, 0); kit.vehicle_pad("flyer", kit.on_ground(-106, 27), -PI / 2, 0)
	kit.vehicle_pad("scout", kit.on_ground(90, -24), PI / 2, 1); kit.vehicle_pad("heavy", kit.on_ground(88, -3), PI / 2, 1); kit.vehicle_pad("flyer", kit.on_ground(106, -27), PI / 2, 1)
	kit.vehicle_pad("scout", kit.on_ground(44, 22), 0.0, -1)
	kit.turret(kit.on_ground(30, 58), -2.4); kit.turret(kit.on_ground(-26, -54), 0.4)
	p.motes(Color("c9d3da"), 900, Vector3(100, 14, 100), Vector3(2.2, -0.7, 0.6), 0.08, false, Vector3(0, 12, 0))

func _turbine(c: Vector3, h: float, period: float) -> void:
	k.cyl(c + Vector3.UP * 0.8, 4.2, 2.4, STONE, {"sides": 10, "top_radius": 3.6, "top": STONE.lightened(0.15)})
	k.cyl(c + Vector3.UP * h / 2, 2.1, h, PALE, {"sides": 10, "top_radius": 1.1})
	for y in [0.3, 0.62]: k.cyl(c + Vector3.UP * h * y, 2.0 - y * 0.8, 1.2, TEAL, {"sides": 10, "collide": false})
	var yaw := 0.5; var hub: Vector3 = c + Vector3.UP * h
	k.box(Parts.at(hub, yaw, Vector3(0, 0.4, 0.6)), Vector3(2.4, 2.4, 6.0), PALE.darkened(0.08), {"yaw": yaw, "taper": 0.8})
	var parts := [[Vector3(1.8, 1.8, 1.4), Vector3.ZERO, TEAL, 0.0]]
	for i in 3: parts.append([Vector3(1.7, h * 0.42, 0.25), Vector3(0.35, h * 0.23, 0), PALE, TAU * i / 3.0]); parts.append([Vector3(1.7, h * 0.05, 0.27), Vector3(0.35, h * 0.44, 0), Color("6a4038"), TAU * i / 3.0])
	p.rotor(Parts.at(hub, yaw, Vector3(0, 0.4, -3.2)), yaw, parts, period)

func _giant() -> void: # a toppled turbine: tower is a raised walkway, hub is the shelter at mid map
	var c: Vector3 = k.on_ground(6, 0); var a := c + Vector3(-34, 1.6, -13); var b := c + Vector3(-7, 1.6, -8.5)
	p.limb(a, b, 2.9, 2.3, PALE.darkened(0.06), {"sides": 10}); p.limb(c + Vector3(8.5, 1.4, -5.5), c + Vector3(30, 1.4, -2), 2.1, 1.6, PALE.darkened(0.1), {"sides": 10})
	for t in [0.15, 0.5, 0.85]: var q := a.lerp(b, t); k.cyl(q, 3.0 - t * 0.4, 0.9, TEAL, {"sides": 10, "yaw": -atan2(4.5, 27.0), "roll": PI / 2, "collide": false})
	p.incline(c + Vector3(-42, -0.3, -15.6), c + Vector3(-34, 4.1, -13.3), 3.0, EARTH.lightened(0.1), {"sink": 2.0})
	p.plank(c + Vector3(-34.4, 4.3, -13.1), c + Vector3(-7, 3.9, -8.5), 2.2, WOOD, {"thick": 0.3})
	p.incline(c + Vector3(0.5, 0, -14.8), c + Vector3(-6.4, 3.9, -9.4), 2.8, WOOD, {"sink": 0.4})
	k.box(c + Vector3(-1, 6.6, 9.5), Vector3(7, 0.6, 5), PALE, {"roll": 0.12}) # nacelle shell stood on end as a roof
	for q in [[-4, 7.4], [2, 7.4], [-4, 11.6], [2, 11.6]]: k.box(c + Vector3(q[0], 3.2, q[1]), Vector3(0.6, 6.6, 0.6), TEAL.darkened(0.15))
	p.house(c + Vector3(-1, 0.05, 9.5) , Vector3(7, 4.2, 5), 0.0, Color("8a9ea0"), {"doors": "ew", "roof": "", "win": false})
	for i in 3: # blades speared into the ground
		var q: Array = [[15.0, 10.0, 0.5, 0.35], [-16.0, 13.0, -0.6, -0.4], [22.0, -17.0, 1.2, 0.3]][i]; var g: Vector3 = k.on_ground(c.x + q[0], c.z + q[1])
		k.box(g + Vector3.UP * 6, Vector3(3.0, 17, 0.7), PALE, {"yaw": q[2], "roll": q[3], "taper": 0.6, "plain": true}); k.box(g + Vector3(-sin(q[3]) * 7.6 * cos(q[2]), 13.2, sin(q[3]) * 7.6 * sin(q[2])), Vector3(2.0, 2.0, 0.8), Color("6a4038"), {"yaw": q[2], "roll": q[3], "collide": false})
		p.rock(g + Vector3(1.5, 0, 0.5), 1.8, EARTH)
	k.cyl(c + Vector3(9.5, 1.8, 6.0), 2.4, 3.4, TEAL, {"sides": 12, "roll": 1.35, "yaw": 0.6}); k.cyl(c + Vector3(-8.6, 0.7, 2.0), 1.2, 1.5, Color("55636a"), {"sides": 8})
	for q in [[-5, -5], [6, -6], [8, -2], [-4, 5]]: p.crates(k.on_ground(c.x + q[0] * 1.3, c.z + q[1] * 1.3), Color("555b5e"), 3)

func _farm() -> void: # dug-in homes with sod roofs around a yard
	var c := Vector3(-14, -3, -64)
	for q in [[-15.0, -8.0, PI / 2, "s"], [0.0, -18.0, 0.0, "s"], [16.0, -9.0, -PI / 2, "s"], [15.0, 9.0, -PI / 2, "s"]]:
		var o := c + Vector3(q[0], 0.05, q[1]); p.house(o, Vector3(10, 4.0, 7), q[2], Color("858b90"), {"doors": "se" if q[1] < -10 else "s", "roof_col": GRASS, "trim": TEAL, "floor_col": Color("55585c")})
		for i in 10: p.tuft(Parts.at(o, q[2], Vector3(p.rf(-4.5, 4.5), 4.4, p.rf(-3, 3))), 0.8, 0.3, GRASS_HI)
		k.cyl(Parts.at(o, q[2], Vector3(3.2, 5.0, -2)), 0.4, 1.8, STONE, {"sides": 6}); k.light(o + Vector3.UP * 3.0, Color("ffb070"), 9, 1.2)
	p.incline(Vector3(-37.2, -2.95, -72), Vector3(-30.4, 1.4, -72), 3.0, WOOD, {"sink": 0.6}); p.plank(Vector3(-30.4, 1.4, -72), Vector3(-29.0, 1.4, -72), 3.0, WOOD)
	for i in 9:
		if i != 4 and i != 5: p.box_wall(k.on_ground(-23 + i * 2.6, -49.5 + sin(i * 1.0) * 0.6), STONE)
	k.cyl(c + Vector3(-7, 0.5, 6), 1.5, 1.1, STONE, {"sides": 10, "top": Color("8fa3ae")}); p.crates(c + Vector3(7, 0, -9), Color("555b5e"), 4); p.crates(c + Vector3(-7, 0, -9), Color("555b5e"), 3)
	_plough(c + Vector3(8.5, 0, 7.5), 0.8)

func _plough(c: Vector3, yaw: float) -> void: # broad-wheeled field machine, long dead
	k.box(Parts.at(c, yaw, Vector3(0, 1.7, 0)), Vector3(2.4, 1.3, 4.6), Color("4c4a4a"), {"yaw": yaw, "top": Color("62625f")}); k.box(Parts.at(c, yaw, Vector3(0, 2.9, 1.2)), Vector3(2.0, 1.3, 1.8), TEAL, {"yaw": yaw, "taper": 0.8})
	for s in [[-1.5, -1.4, 1.0], [1.5, -1.4, 1.0], [-1.6, 1.3, 1.4], [1.6, 1.3, 1.4]]: k.cyl(Parts.at(c, yaw, Vector3(s[0], s[2], s[1])), s[2], 0.6, Color("4a3a36"), {"sides": 10, "yaw": yaw, "roll": PI / 2})
	for i in 5: k.box(Parts.at(c, yaw, Vector3(-2 + i, 0.6, 3.4)), Vector3(0.15, 1.3, 1.0), Color("6a6460"), {"yaw": yaw, "pitch": 0.4})

func _hill() -> void:
	var c: Vector3 = k.on_ground(8, 66)
	p.house(c + Vector3(-10, 0.05, -4), Vector3(6, 4.0, 7), 0.15, STONE, {"doors": "ew", "roof_col": TEAL, "trim": PALE})
	for i in 14: # ring of low sandbag-like stones, open west, east and south
		var a := TAU * i / 14.0
		if i % 5 == 0 or i % 7 == 3: continue
		k.box(k.on_ground(c.x + cos(a) * 11.5, c.z + sin(a) * 11.0, 0.5), Vector3(4.2, 1.5, 0.9), p.vary(STONE), {"yaw": -a + PI / 2, "top": STONE.lightened(0.2)})
	k.box(c + Vector3(9, 1.6, 6), Vector3(3, 3.2, 3), TEAL, {"yaw": 0.3, "top": PALE}); p.crates(c + Vector3(8, 0, -6), Color("555b5e"), 4)

func _homes() -> void:
	for s: float in [-1.0, 1.0]:
		var c: Vector3 = k.on_ground(100 * s, -12 * s); var f := PI / 2 * s
		if s < 0:
			p.house(c + Vector3(-3, 0.05, -18), Vector3(12, 5.6, 16), PI / 2, Color("5c4a48"), {"doors": "ns", "door_w": 4.0, "roof": "gable", "roof_h": 4.6, "roof_col": Color("3c4046"), "trim": PALE, "floor_col": WOOD}); k.light(c + Vector3(-3, 4, -18), Color("ffb070"), 14, 1.5)
			p.house(c + Vector3(3, 0.05, 21), Vector3(8, 4, 6), 0.0, Color("858b90"), {"doors": "ne", "roof": "gable", "roof_col": TEAL, "trim": PALE})
		else:
			for i in 4:
				var q := c + Vector3(-8 + i * 6.4, 0, 18 + (i % 2) * 2.0); k.cyl(q + Vector3.UP * 6.5, 2.7, 13.5, p.vary(PALE, 0.06), {"sides": 12}); k.cyl(q + Vector3.UP * 14.3, 2.9, 2.2, Color("6a4038") if i % 2 else TEAL, {"sides": 12, "top_radius": 0.5})
				for y in [3.0, 6.0, 9.0]: k.cyl(q + Vector3.UP * y, 2.8, 0.25, STONE.darkened(0.2), {"sides": 12, "collide": false})
			p.beam(c + Vector3(-8, 11, 18), c + Vector3(12, 11, 20), 0.8, TEAL); p.house(c + Vector3(2, 0.05, -21), Vector3(9, 4.4, 7), 0.0, Color("8a9ea0"), {"doors": "sw", "roof_col": Color("3c4046"), "trim": PALE})
		for q in [[-4.0, -11.5], [-16.0, -15.0], [-3.0, 16.0]]: k.box(k.on_ground(c.x - s * -q[0], c.z + q[1], 0.6), Vector3(1.0, 1.7, 4.4), p.vary(STONE), {"yaw": p.rf(-0.2, 0.2), "top": STONE.lightened(0.2)})
		_plough(k.on_ground(c.x + 13 * s, c.z - 6 * s), f); p.crates(k.on_ground(c.x + 8 * s, c.z - 6), Color("555b5e"), 4)

func _outposts() -> void:
	var c: Vector3 = k.on_ground(52, 26) # granary: raised timber store with ramp
	var o := c + Vector3(11, 0, 4); p.slab(o.x - 4.5, o.z - 6, o.x + 4.5, o.z + 6, o.y + 2.2, 0.4, WOOD)
	for q in [[-4, -5.5], [4, -5.5], [-4, 0], [4, 0], [-4, 5.5], [4, 5.5]]: k.cyl(o + Vector3(q[0], 0.6, q[1]), 0.5, 3.0, STONE, {"sides": 7})
	p.house(o + Vector3(0, 2.25, -1), Vector3(8, 3.8, 9), 0.0, Color("5b5856"), {"doors": "sw", "roof": "gable", "roof_col": Color("3c4046"), "trim": PALE, "win": true}); p.incline(o + Vector3(0, 0, 10.4), o + Vector3(0, 2.2, 6), 3.0, WOOD, {"sink": 0.6})
	p.incline(o + Vector3(-9.5, 0, -1), o + Vector3(-4.5, 2.2, -1), 2.8, WOOD, {"sink": 0.6}); p.crates(c + Vector3(-7, 0, 6), Color("555b5e"), 4)
	c = k.on_ground(-50, -26); k.cyl(c + Vector3(5, 0.6, -5), 1.9, 1.3, STONE, {"sides": 10, "top": Color("8fa3ae")}) # drovers' well under a frame
	for s in [-1.0, 1.0]: k.box(c + Vector3(5 + s * 1.9, 2.2, -5), Vector3(0.4, 4.4, 0.4), WOOD)
	k.box(c + Vector3(5, 4.5, -5), Vector3(5.4, 0.3, 3.4), TEAL, {"pitch": 0.15}); p.house(c + Vector3(-9, 0.05, 2), Vector3(7, 4, 6), 0.3, Color("858b90"), {"doors": "e", "roof_col": GRASS})
	for i in 4: k.cyl(k.on_ground(c.x - 3 + i * 2.6, c.z + 8.0, 0.7), 0.9, 1.8, Color("5d5f5e"), {"sides": 9, "roll": PI / 2, "yaw": p.rf(-0.3, 0.3)})
	for q in [[-52.0, 40.0], [52.0, -46.0]]: # ruined crofts used as strongpoints
		c = k.on_ground(q[0], q[1]); p.wall(c + Vector3(-6, 0, -5), c + Vector3(6, 0, -5), 3.4, 0.6, p.vary(STONE), [[4.0, 2.6, 0, 3.0], [9.0, 1.6, 1.1, 3.4]]); p.wall(c + Vector3(-6, 0, -5), c + Vector3(-6, 0, 5), 2.4, 0.6, p.vary(STONE), [[6.0, 3.0, 0, 2.4]])
		p.wall(c + Vector3(6, 0, 1), c + Vector3(6, 0, 6), 1.4, 0.6, p.vary(STONE)); p.wall(c + Vector3(-3, 0, 6), c + Vector3(6, 0, 6), 1.3, 0.6, p.vary(STONE), [[5.0, 2.8, 0, 1.3]]); k.box(c + Vector3(3, 2.0, -3), Vector3(1.6, 4.4, 1.6), STONE)

func _fields() -> void:
	for c in p.cuts: # revetments, duckboards and firing steps
		var a: Vector2 = c[0]; var b: Vector2 = c[1]; var u := (b - a).normalized(); var n := Vector2(-u.y, u.x); var L := a.distance_to(b)
		for i in int(L / 2.4):
			var m := a + u * (1.2 + i * 2.4); k.box(k.on_ground(m.x, m.y, 0.05), Vector3(1.5, 0.12, 1.9), p.vary(WOOD, 0.15), {"yaw": atan2(-u.x, -u.y), "collide": false})
			for s: float in [-1.0, 1.0]:
				var e := m + n * s * 2.1; k.box(k.on_ground(e.x, e.y, -0.1), Vector3(0.12, 1.3, 1.9), p.vary(WOOD, 0.2), {"yaw": atan2(-u.x, -u.y), "collide": false})
		if L > 9.0:
			var m2 := (a + b) / 2 + n * 3.6; p.sandbags(k.on_ground(m2.x - u.x * 2.4, m2.y - u.y * 2.4, -0.1), k.on_ground(m2.x + u.x * 2.4, m2.y + u.y * 2.4, -0.1), 2)
	for q in [[-80, -30, 0.2, 7], [-64, 60, 0.9, 8], [66, 56, -0.4, 7], [70, -62, 0.7, 7], [-20, 40, 0.1, 5], [40, -14, -0.3, 6], [-34, -8, 1.3, 5], [76, -32, 1.5, 4], [22, -88, 0.0, 9], [-44, 88, 0.1, 9]]: # broken field walls
		for i in q[3]:
			var x: float = q[0] + cos(q[2]) * i * 3.1; var z: float = q[1] - sin(q[2]) * i * 3.1
			if not p.busy(x, z, 4.0): var h := p.rf(0.8, 1.9); k.box(k.on_ground(x, z, h / 2 - 0.4), Vector3(3.2, h, 0.8), p.vary(STONE, 0.14), {"yaw": q[2] + p.rf(-0.06, 0.06), "top": Color("aeb8bf")})
	for q in [[-66.0, -14.0, 0.6, true], [30.0, 14.0, 2.2, true], [-30.0, 52.0, 1.1, false], [64.0, -28.0, -0.7, true], [-22.0, -30.0, 2.8, false], [78.0, 40.0, 0.3, false], [-84.0, 56.0, 1.9, false]]:
		if not p.busy(q[0], q[1], 5.0): p.wreck(k.on_ground(q[0], q[1], -0.1), q[2], 1.15, q[3])
	for q in [[-70.0, -100.0], [102.0, 60.0], [-20.0, 104.0]]: p.smoke(k.on_ground(q[0], q[1]), 55.0, 4.5)
	for i in 70:
		var x := p.rf(-106, 106); var z := p.rf(-106, 106)
		if p.busy(x, z, 7.0): continue
		if i % 5 == 0: p.rock(k.on_ground(x, z, 0.1), p.rf(0.9, 2.4), Color("5a6068"))
		elif i % 5 == 1: p.hedgehog(k.on_ground(x, z))
		else: p.dead_tree(k.on_ground(x, z), p.rf(4.0, 8.0))
	for i in 60: # boundary boulders
		var a := TAU * i / 60.0; var r := 119.0 / maxf(absf(cos(a)), absf(sin(a))); var q := Parts.polar(r, a); p.rock(k.on_ground(q.x, q.z), p.rf(2, 5), Color("5a6068"))
	for i in 3000: # frozen grass
		var x := p.rf(-114, 114); var z := p.rf(-114, 114)
		if absf(x - 14.0 * sin(z * 0.03) - 4.0) > 5.0 and not p.busy(x, z, 2.0): p.tuft(k.on_ground(x, z, -0.1), p.rf(0.4, 1.0), 0.09, Color("747b78") if i % 3 else Color("a3adb0"), 3)
