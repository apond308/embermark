extends RefCounted
## Lantern Deep: a cavern city wrapped around a bottomless well. West gate vs east gate.
## Lanes: high dwellings terrace (north, +6), the well and its three bridges (middle), sunken glow gardens (south, -4).
const ROCK := Color("2a3a5a")
const ROCK_LIT := Color("3f6a86")
const CLAY := Color("6a5a94")
const TIMBER := Color("4a3050")
const AMBER := Color("ff9a3a")
const CYAN := Color("1fd0c8")
const PINK := Color("c050e0")
const WELL := 18.0
const Parts := preload("res://scripts/maps/kit_parts.gd")
var k
var p: Parts

func _rim(a: float) -> float: return 66.0 + 4.0 * sin(a * 3.0 + 1.0) + 2.5 * sin(a * 7.0)

func _h(x: float, z: float) -> float:
	var d := Vector2(x, z).length(); var a := atan2(z, x)
	if d < WELL + 0.4: return -70.0
	var h := p.noise.get_noise_2d(x * 2.0, z * 2.0) * 0.5
	h += 6.0 * smoothstep(-31.0, -33.0, z)
	h -= 4.0 * smoothstep(26.0, 37.0, z)
	var o := d - _rim(a)
	if o > 0.0: h += minf(o * 3.2, 34.0) + p.noise.get_noise_2d(x * 5.0, z * 5.0) * minf(o, 6.0)
	return h

func _c(x: float, z: float, y: float, slope: float) -> Color:
	var n: float = p.noise.get_noise_2d(x * 3.0 + 90.0, z * 3.0)
	var c := Color("857488").lerp(Color("5c5a86"), clampf(n + 0.5, 0, 1))
	if z > 31.0 and slope < 0.3: c = c.lerp(Color("2f7a6e"), clampf(0.55 + n, 0, 0.9))
	if Vector2(x, z).length() < 30.0 and slope < 0.2: c = c.lerp(Color("b39a92"), 0.65)
	if slope > 0.35: c = ROCK.lerp(Color("6a4a86"), clampf(sin(y * 0.9 + n * 3.0) * 0.5 + 0.3, 0, 1))
	return c

func build(kit) -> void:
	k = kit; p = Parts.new(kit)
	kit.env({"indoor": true, "rubble": 0.7, "fog_color": Color("0e2438"), "fog_density": 0.0070, "sun_dir": Vector3(-70, 25, 0), "sun_color": Color("7fc4e8"), "sun_energy": 0.8,
		"ambient": Color("6a80d0"), "ambient_energy": 0.85})
	kit.ambience = "cave"; kit.kill_y = -22.0
	p.pad(-55, 13, 7, 0.0); p.pad(55, -13, 7, 0.0); p.pad(2, -46, 8, 6.0); p.pad(-6, 48, 8, -4.0); p.pad(-36, -13, 7, 0.0); p.pad(37, 13, 7, 0.0)
	for q in [[-24.0, -46.0], [25.0, -47.0], [-44.0, -40.0], [45.0, -40.0]]: p.pad(q[0], q[1], 6, 6.0, 3)
	p.terrain(172.0, 136, _h, _c)
	kit.bounds = AABB(Vector3(-76, -40, -76), Vector3(152, 100, 152))
	p.ceiling(168.0, 34, func(x, z): return 40.0 - maxf(0.0, Vector2(x, z).length() - 30.0) * 0.28 + p.noise.get_noise_2d(x * 4.0, z * 4.0) * 9.0,
		func(_x, _z, y): return p.vary(Color("332c58").lerp(Color("54407e"), clampf((38.0 - y) / 16.0, 0, 1)), 0.12))
	_well(); _terrace(); _gardens(); _west(); _east(); _gate(Vector3(-55, 0, 13), 0); _gate(Vector3(55, 0, -13), 1); _columns(); _dressing()
	kit.post("gate_w", "Drip Gate", kit.on_ground(-55, 13), 0)
	kit.post("gate_e", "Echo Stair", kit.on_ground(55, -13), 1)
	kit.post("well", "The Wellhead", Vector3(0, 0.0, 0), -1, 7.0)
	kit.post("terrace", "Lamplighter Terrace", kit.on_ground(2, -46), -1)
	kit.post("gardens", "Drowned Gardens", kit.on_ground(-6, 48), -1)
	kit.post("weavers", "Weavers' Row", kit.on_ground(-36, -13), -1)
	kit.post("pumps", "Pump Court", kit.on_ground(37, 13), -1)
	p.motes(Color("56646c"), 400, Vector3(60, 11, 60), Vector3(0.15, 0.25, 0.1), 0.08, true, Vector3(0, 9, 0))

func _well() -> void:
	var o := Vector3.ZERO
	p.arc(o, WELL - 1.5, WELL + 3.0, 0, TAU, 0.08, 0.08, Color("a08a90"), {"thick": 3.0, "segs": 36})
	for ring in 5: # glowing courses going down the shaft
		p.arc_wall(Vector3(0, -7.0 - ring * 8.0, 0), WELL + 0.2, 0, TAU, 0.35, 0.5, CYAN.lerp(PINK, ring / 5.0), [], {"segs": 30, "mat": "glow", "collide": false, "vary": 0.25})
	k.cyl(Vector3(0, -0.6, 0), 8.6, 1.2, Color("8d7480"), {"sides": 18, "top": Color("b39a94")})
	k.cyl(Vector3(0, -4.2, 0), 2.0, 6.0, ROCK_LIT, {"sides": 9, "top_radius": 7.6})
	p.arc(o, 5.4, 6.0, 0, TAU, 0.06, 0.06, Color("33373c"), {"collide": false, "thick": 0.05, "segs": 24})
	for i in 3:
		var a := TAU * i / 3.0 + 0.55; var u: Vector3 = p.polar(1.0, a)
		p.plank(u * 8.2, u * (WELL - 1.0), 4.4, Color("8a6358"), {"rail": Color("c9986a"), "thick": 0.5})
		for s in [-1.0, 1.0]:
			var side: Vector3 = Vector3(-u.z, 0, u.x) * s * 2.6
			k.cyl(u * (WELL + 0.4) + side + Vector3.UP * 2.6, 0.5, 5.2, Color("7f6a86"), {"sides": 6, "top_radius": 0.35}); k.box(u * (WELL + 0.4) + side + Vector3.UP * 5.6, Vector3(0.7, 0.9, 0.7), AMBER if i == 0 else Color("23262a"), {"mat": "glow" if i == 0 else "solid", "collide": false})
	for i in 9: # low parapets on the platform, open at the bridges
		var a := TAU * i / 9.0 + 0.55
		if i % 3 != 0: k.box(p.polar(8.0, a, 0.55), Vector3(2.6, 1.1, 0.5), Color("7b6478"), {"yaw": -a + PI / 2, "top": Color("bda39a")})
	# the great lantern: an iron cage the size of a house, hung from the roof. Its glass is gone and one lamp still burns.
	var L := Vector3(0, 19, 0); var iron := Color("2c3036")
	k.cyl(L + Vector3.UP * 15, 0.5, 18, iron, {"sides": 6, "top_radius": 2.4, "collide": false})
	for i in 10:
		var a := TAU * i / 10.0; var prev: Vector3 = p.polar(2.2, a, L.y + 7.0)
		for q in [[5.6, 4.6], [7.2, 0.5], [6.4, -4.0], [3.4, -7.0]]:
			var e: Vector3 = p.polar(q[0], a, L.y + q[1])
			if not (i in [3, 4] and q[1] < 0.0): p.beam(prev, e, 0.42, iron, {"collide": false})
			prev = e
	for q in [[5.7, 4.6], [7.3, 0.5], [6.5, -4.0]]: p.arc(L + Vector3.UP * q[1], q[0] - 0.35, q[0] + 0.25, 0.0 if q[1] > 0.0 else 2.9, TAU, 0, 0, iron.lightened(0.08), {"thick": 0.4, "segs": 20, "collide": false})
	k.cyl(L + Vector3.UP * 7.2, 2.8, 1.2, Color("3a3230"), {"sides": 14, "top_radius": 1.2, "collide": false})
	k.cyl(L + Vector3.UP * 1.5, 0.9, 5.0, Color("8fa9b8"), {"sides": 8, "mat": "glow", "collide": false}); k.cyl(L + Vector3.UP * 4.6, 1.3, 1.2, iron, {"sides": 8, "collide": false})
	for i in 5: # chains that once held its counterweights
		var a := TAU * i / 5.0 + 0.3; p.beam(p.polar(6.2, a, L.y - 4.0), p.polar(6.4, a, L.y - 8.0 - i * 1.3), 0.14, iron, {"collide": false})
	k.light(L + Vector3.DOWN * 5, Color("a9c6d6"), 60, 4.6); k.light(Vector3(0, -12, 0), CYAN, 26, 2.5)

## Round clay dwelling with real doorways. doors = angles.
func _bell_house(c: Vector3, r: float, h: float, doors: Array, col: Color, glow: Color) -> void:
	var gaps := []
	for d in doors: gaps.append([d, 3.0, 3.1])
	k.cyl(c + Vector3.DOWN * 0.7, r + 0.3, 1.5, col.darkened(0.3), {"sides": 14, "top": col.darkened(0.12)})
	p.arc_wall(c, r, 0, TAU, h, 0.5, col, gaps, {"segs": 16, "windows": [1.3, 2.5]})
	k.cyl(c + Vector3.UP * (h + 1.2), r + 0.9, 2.4, p.vary(Color("6e4a78"), 0.1), {"sides": 14, "top_radius": r * 0.42}); k.cyl(c + Vector3.UP * (h + 2.7), r * 0.42, 0.8, Color("2a2d31"), {"sides": 10, "collide": false, "top_radius": r * 0.3})
	k.cyl(c + Vector3.UP * (h + 3.4), r * 0.5, 0.9, Color("5a3d5e"), {"sides": 10, "top_radius": 0.1, "collide": false})
	p.arc_wall(c + Vector3.UP * (h - 0.55), r + 0.3, 0, TAU, 0.18, 0.2, Color("33363b"), [], {"segs": 16, "collide": false})
	for d in doors: k.box(c + p.polar(r, d, 3.25), Vector3(3.6, 0.3, 1.1), TIMBER, {"yaw": -d + PI / 2, "collide": false})
	k.light(c + Vector3.UP * (h - 0.8), glow, r * 2.4, 1.8)

func _terrace() -> void:
	for x: float in [-37.0, 0.0, 37.0]:
		p.incline(Vector3(x, 0, -21.6), Vector3(x, 6.0, -33.4), 5.0, Color("8a7688"))
		for s in [-1.0, 1.0]: p.plank(Vector3(x + s * 2.7, 0.9, -22.0), Vector3(x + s * 2.7, 6.9, -33.4), 0.5, Color("6d5c7c"), {"thick": 2.6})
	var x := -58.0 # retaining wall face with coping and lit niches
	while x < 58.0:
		if absf(absf(x + 2) - 37.0) > 4.8 and absf(x + 2) > 4.8:
			var bal := absf(absf(x + 2) - 17.0) < 5.6 # flush under the balconies
			k.box(Vector3(x + 2, 2.8 if bal else 3.2, -32.4), Vector3(4.05, 6.5 if bal else 6.9, 1.4), p.vary(Color("6f6088"), 0.08), {"top": Color("a08c9c")})
			if int(x) % 3 == 0: k.box(Vector3(x + 2, 2.6, -31.65), Vector3(1.0, 1.8, 0.12), AMBER if int(x) % 2 == 0 else Color("17191d"), {"mat": "glow" if int(x) % 2 == 0 else "solid", "collide": false})
			elif not bal: k.box(Vector3(x + 2, 7.2, -32.4), Vector3(4.05, 1.1, 0.7), Color("84708f"))
		x += 4.0
	_bell_house(Vector3(-24, 6, -46), 5.2, 4.2, [0.2, 2.3], CLAY, AMBER); _bell_house(Vector3(25, 6, -47), 5.4, 4.4, [PI - 0.2, 1.0], Color("a8846a"), AMBER)
	_bell_house(Vector3(-44, 6, -40), 4.2, 3.8, [0.0, PI / 2 - 0.4], Color("8a6a78"), PINK); _bell_house(Vector3(45, 6, -40), 4.2, 3.8, [PI, PI / 2 + 0.4], Color("8a6a78"), CYAN)
	# overlook balconies toward the well
	for s: float in [-1.0, 1.0]:
		p.slab(s * 17 - 3.5, -33, s * 17 + 3.5, -25.5, 6.15, 0.5, TIMBER, {"top": Color("a37a62")})
		k.box(Vector3(s * 17, 6.7, -25.7), Vector3(7, 1.1, 0.3), Color("8f6a58"))
		for e: float in [-3.2, 3.2]: k.cyl(Vector3(s * 17 + e, 3, -26), 0.25, 6, TIMBER, {"sides": 6}); k.box(Vector3(s * 17 + e, 6.7, -28.6), Vector3(0.3, 1.1, 5.6), Color("8f6a58"))
	for q in [[-10, -39], [12, -40], [-12, -54], [14, -55], [-33, -52], [34, -38], [-3, -58]]: p.crates(k.on_ground(q[0], q[1]), Color("8a5f4e"), 3 + k.rng.randi() % 2)

func _gardens() -> void:
	for i in 34: # glowing cap fungi
		var a := p.rf(0.1, PI - 0.1); var r := p.rf(38, 62); var q: Vector3 = p.polar(r, a)
		if q.z < 33 or Vector2(q.x + 6, q.z - 48).length() < 8.5: continue
		var h := p.rf(1.4, 5.5); var c: Color = [CYAN, PINK, Color("51668a"), Color("4a8a86")][i % 4]
		var b: Vector3 = k.on_ground(q.x, q.z, h / 2 - 0.2)
		k.cyl(b, h * 0.11 + 0.1, h, Color("8d9196"), {"sides": 6, "top_radius": h * 0.07 + 0.05}); k.cyl(b + Vector3.UP * (h / 2 + h * 0.08), h * 0.42, h * 0.24, c.darkened(0.25), {"sides": 9, "top_radius": h * 0.12, "collide": h > 3.0})
		if i % 4 == 0: k.cyl(b + Vector3.UP * (h / 2 - h * 0.05), h * 0.3, 0.08, c, {"sides": 9, "mat": "glow", "collide": false})
	for q in [[-26, 46, 5.0], [16, 52, 6.0], [30, 42, 4.0], [-38, 40, 3.4], [4, 38, 3.0]]: # pools
		var c: Vector3 = k.on_ground(q[0], q[1]); c.y = -3.86
		k.cyl(c, q[2], 0.1, Color("12303a"), {"sides": 14, "mat": "glow", "collide": false})
		p.arc_wall(Vector3(c.x, -4.3, c.z), q[2] + 0.2, 0, TAU, 0.95, 0.6, Color("6a628e"), [[p.rf(0, TAU), 4.0, 5.0]], {"segs": 14})
		k.light(c + Vector3.UP * 1.6, CYAN, 13, 1.6)
	for i in 7: # planter walls across the slope: staggered cover
		var xx := -39.0 + i * 13.0; k.box(k.on_ground(xx, 33 + (i % 2) * 5, 0.5), Vector3(6.5, 1.7, 1.2), Color("75698f"), {"yaw": p.rf(-0.3, 0.3), "top": Color("3f9a80")})
		for j in 5: p.tuft(k.on_ground(xx + p.rf(-2.8, 2.8), 33 + (i % 2) * 5, 1.2), 1.2, 0.35, Color("4a5a58"), 3)
	# arbour over the post
	var c0: Vector3 = k.on_ground(-6, 48)
	for i in 6:
		var a := TAU * i / 6.0; p.limb(c0 + p.polar(7.6, a, -0.3), c0 + p.polar(6.2, a, 5.2), 0.45, 0.25, Color("7c6aa8")); p.beam(c0 + p.polar(6.2, a, 5.2), c0 + p.polar(6.2, a + TAU / 6, 5.2), 0.3, Color("9384c0"), {"collide": false})
		p.beam(c0 + p.polar(6.2, a, 5.2), c0 + Vector3.UP * 6.6, 0.2, Color("9384c0"), {"collide": false}); k.blob(c0 + p.polar(6.2, a, 4.6), Vector3.ONE * 0.35, PINK, {"mat": "glow", "collide": false})
	k.light(c0 + Vector3.UP * 4.5, PINK, 15, 1.8)

func _west() -> void: # looms, awnings, a carved hall
	p.house(Vector3(-46, 0.06, -20), Vector3(9, 5.2, 11), 0.25, CLAY, {"doors": "se", "roof_col": Color("6e4a78"), "trim": AMBER}); k.light(Vector3(-46, 3.6, -20), AMBER, 11, 1.6)
	for q in [[-28, -19, 0.5, 0], [-30, -5, -0.4, 1], [-44, -3, 1.4, 2], [-27, 8, 0.2, 3], [-40, 23, 0.9, 1], [-30, 19, -0.6, 0]]:
		var c: Vector3 = k.on_ground(q[0], q[1]); var yw: float = q[2]; var cloth: Color = [Color("4a4f55"), Color("5d605f"), Color("3f4c55"), Color("55505a")][q[3]]
		for s in [[-1.9, -1.4], [1.9, -1.4], [-1.9, 1.4], [1.9, 1.4]]: k.cyl(p.at(c, yw, Vector3(s[0], 1.5, s[1])), 0.12, 3.1, TIMBER, {"sides": 5})
		k.box(p.at(c, yw, Vector3(0, 3.15, 0)), Vector3(4.8, 0.12, 3.8), cloth, {"yaw": yw, "roll": 0.12}); k.box(p.at(c, yw, Vector3(0, 0.55, -0.9)), Vector3(3.8, 1.15, 0.9), Color("8a6350"), {"yaw": yw, "top": cloth.darkened(0.2)})
		k.blob(p.at(c, yw, Vector3(0, 2.6, 0.6)), Vector3.ONE * 0.28, AMBER, {"mat": "glow", "collide": false, "sides": 6})

func _east() -> void: # pumps, pipes, tanks
	p.house(Vector3(47, 0.06, 23), Vector3(10, 5.4, 9), -0.5, Color("7a6f94"), {"doors": "wn", "roof_col": Color("4d4670"), "trim": CYAN}); k.light(Vector3(47, 3.6, 23), CYAN, 11, 1.8)
	for q in [[29, 21], [45, 4], [29, 3]]:
		var c: Vector3 = k.on_ground(q[0], q[1]); k.cyl(c + Vector3.UP * 1.6, 1.7, 3.6, Color("a8664a"), {"sides": 10, "top": Color("c98a5c")}); k.blob(c + Vector3.UP * 3.5, Vector3(1.6, 0.9, 1.6), Color("8a4f40"), {"sides": 10})
		for h in [0.7, 2.6]: k.cyl(c + Vector3.UP * h, 1.8, 0.2, Color("5c3a3c"), {"sides": 10, "collide": false})
		k.box(c + Vector3(0, 2, 1.68), Vector3(0.7, 0.5, 0.15), CYAN, {"mat": "glow", "collide": false})
	for q in [[Vector3(29, 0.7, 19), Vector3(29, 0.7, 5)], [Vector3(31, 0.7, 3), Vector3(43, 0.7, 4)], [Vector3(24, 0.7, 24), Vector3(16, 0.7, 24)]]: p.limb(q[0], q[1], 0.55, 0.55, Color("96604c"))
	for i in 4: p.limb(Vector3(52 + i * 1.6, 0, 2 + i * 1.5), Vector3(52 + i * 1.6, 24, 2 + i * 1.5), 0.5, 0.5, Color("7c5048"))

func _gate(c: Vector3, team: int) -> void: # carved arch in the cavern wall and a screening wall in front of the spawn
	var s := signf(c.x); var glow := AMBER if team == 0 else CYAN
	for i in 4:
		var o := c + Vector3(s * (8.5 + i * 1.3), 0, 0); var w := 5.2 - i * 0.5
		for e in [-1.0, 1.0]: k.box(o + Vector3(0, 3.5, e * w), Vector3(1.4, 8.0, 1.5), p.vary(Color("7a6a98"), 0.1))
		k.box(o + Vector3(0, 7.9, 0), Vector3(1.4, 1.6, w * 2 + 1.5), p.vary(Color("8676a4"), 0.1))
	k.box(c + Vector3(s * 11.6, 3, 0), Vector3(0.3, 7, 8), glow, {"mat": "glow", "collide": false}); k.light(c + Vector3(s * 5, 4.5, 0), glow, 20, 2.4)
	for q in [[-9.5, -6.5, 5.0], [-10.5, 4.5, 4.0], [-2.0, 11.0, 5.0], [-1.0, -11.5, 5.0]]:
		k.box(k.on_ground(c.x + s * q[0], c.z + q[1], 0.9), Vector3(1.0, 2.0, q[2]) if absf(q[1]) < 9 else Vector3(q[2], 1.8, 1.0), Color("75688f"), {"top": Color("a594b0")})
	for q in [[-5, -9], [-6, 8.5]]: p.lamp(k.on_ground(c.x + s * q[0], c.z + q[1]), 3.6, TIMBER, glow, 0.0)

func _columns() -> void: # living rock towers carved into homes, roof to floor
	var spots := [[-24, -26, 2.4], [25, -27, 2.6], [-21, 24, 2.8], [23, 32, 2.4], [-47, 34, 3.2], [48, 36, 3.0], [-54, -8, 2.6], [56, 6, 2.2], [-34, 42, 1.8], [9, 62, 2.6], [-15, -60, 2.8], [50, -28, 2.0]]
	for q in spots:
		var c: Vector3 = k.on_ground(q[0], q[1], -1.0); var r: float = q[2]
		k.cyl(c + Vector3.UP * 6, r * 1.25, 14, p.vary(ROCK_LIT, 0.1), {"sides": 9, "top_radius": r * 0.8, "yaw": p.rf(0, 3)}); k.cyl(c + Vector3.UP * 23, r * 0.8, 20, p.vary(ROCK, 0.1), {"sides": 9, "top_radius": r * 2.0, "collide": false})
		for j in 7:
			var a := p.rf(0, TAU); var y := p.rf(5.0, 14.0); var lit := j == 0; k.box(c + p.polar(r * 0.98 - (y - 5) * 0.01, a, y), Vector3(0.7, 1.1, 0.7), AMBER if lit else Color("15171a"), {"mat": "glow" if lit else "solid", "collide": false, "yaw": -a + PI / 2})   # one window in seven still has a light
		p.arc(c + Vector3.UP * 10, r * 0.8, r * 1.5, 0, TAU, 0, 0, TIMBER, {"thick": 0.3, "segs": 9, "collide": false})
	for q in [[0, 2], [2, 4], [1, 11], [3, 5], [0, 10], [6, 0], [3, 7], [1, 0]]: # lantern strings
		var a: Vector3 = Vector3(spots[q[0]][0], 11, spots[q[0]][1]); var b: Vector3 = Vector3(spots[q[1]][0], 11, spots[q[1]][1]); var n := int(a.distance_to(b) / 5.0)
		p.cable(a, b, 2.5, Color("4a3a55"), 0.07)
		for i in range(1, n):
			var t := float(i) / n; var on: bool = (i + int(q[0])) % 6 == 1; k.box(a.lerp(b, t) - Vector3.UP * (10.0 * t * (1.0 - t) + 0.45), Vector3(0.34, 0.6, 0.34), AMBER if on else Color("23262a"), {"mat": "glow" if on else "solid", "collide": false, "taper": 0.7})

func _dressing() -> void:
	for i in 46: # stalactites
		var a := p.rf(0, TAU); var r := p.rf(14, 60); var l := p.rf(4, 13); var q: Vector3 = p.polar(r, a, 40 - maxf(0, r - 30) * 0.28 - l * 0.3)
		k.cyl(q, 0.05, l, p.vary(Color("463c70"), 0.12), {"sides": 5, "top_radius": l * 0.16, "collide": false})
	for i in 70: # rubble at the cavern edge
		var a := TAU * i / 70.0 + p.rf(-0.03, 0.03); var r := _rim(a) + p.rf(-1.0, 1.0); var q: Vector3 = p.polar(r, a)
		if absf(q.z - signf(q.x) * -13) < 7 and absf(q.x) > 50: continue
		p.rock(k.on_ground(q.x, q.z), p.rf(1.4, 3.4), ROCK_LIT)
		if i % 3 == 0: k.cyl(k.on_ground(q.x * 0.95, q.z * 0.95, 0.9), 0.45, 2.0, p.vary(Color("7a6cb4")), {"sides": 5, "top_radius": 0.02})
	for q in [[-22, -9], [-25, 1], [23, 9], [25, -4], [-14, 27], [12, 27], [18, -21], [-18, -20.5], [44, -20], [-44, 4], [40, -6]]:
		var c: Vector3 = k.on_ground(q[0], q[1]); k.box(c + Vector3.UP * 0.6, Vector3(3.6, 1.4, 1.0), p.vary(Color("7b6b8e")), {"yaw": p.rf(0, PI), "top": Color("ab98ac")})
	for q in [[-23, -4], [24, 3], [-41, 11], [42, -14], [3, 25], [-19, 14], [20, -12], [51, -2]]: p.crates(k.on_ground(q[0], q[1]), Color("8a5f4e"), 2 + k.rng.randi() % 3, 1.2)
	for q in [[-29, -31], [30, -30], [-50, 24], [33, 27], [-13, 33], [52, -25]]:
		for j in 3: p.barrel(k.on_ground(q[0] + j * 1.1, q[1] + (j % 2) * 0.8), Color("a0603f"))
	for q in [[-23, -13], [24, 14], [-24, 16], [22, -17], [-10, -23], [10, 23]]: p.lamp(k.on_ground(q[0], q[1]), 4.0, TIMBER, AMBER, 16.0, 3.2)
	for q in [[-20, 5, 0.4], [21, -6, 2.0], [-10, 30, 1.2]]: p.wreck(k.on_ground(q[0] * 1.2, q[1] * 1.2), q[2], 0.8)
	for q in [[-46, 24, 0.5], [46, -26, 0.5], [-26, -14, 0.9], [27, 26, 0.3]]: var c: Vector3 = k.on_ground(q[0], q[1]); p.sandbags(c, c + Vector3(cos(q[2]), 0, sin(q[2])) * 5.0)
	for q in [[-44, 10], [43, -10], [20, 24], [-20, -26]]: p.barrel(k.on_ground(q[0], q[1]), Color("3a3d42")); p.fire(k.on_ground(q[0], q[1], 1.2), 0.55)
	for i in 60: # pale lichen, a few tufts still faintly alight
		var a := p.rf(0, TAU); var r := p.rf(24, 64); var q: Vector3 = p.polar(r, a)
		p.tuft(k.on_ground(q.x, q.z, -0.05), 0.5, 0.2, [Color("59666a"), Color("6a7074"), Color("4d5a60")][i % 3], 3)
