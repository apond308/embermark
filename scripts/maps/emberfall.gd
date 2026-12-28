extends RefCounted
## Emberfall: siege of the last wall on a caldera rim. Attackers camp on the south ash plain, defenders hold the north keep (+14).
## Lanes: west postern and vault, the breach and causeway (middle), the collapsed wall and lava-lake overlook (east).
const Parts := preload("res://scripts/maps/kit_parts.gd")
const ROCK := Color("3a2024")
const ASH := Color("8a7c78")
const ASH_D := Color("48383a")
const WALL := Color("6c6068")
const WALL_D := Color("443c46")
const STEEL := Color("50424a")
const EMBER := Color("ff5a1c")
const LAVA_Y := -4.2
var k
var p: Parts

func _moat(x: float) -> float: return 26.0 + 5.0 * sin(x * 0.035)

func _h(x: float, z: float) -> float:
	var n: float = p.noise.get_noise_2d(x, z)
	var h := n * 2.2 + p.noise.get_noise_2d(x * 3.5, z * 3.5) * 0.5
	h = lerpf(h, 3.0 + n * 0.6, smoothstep(14.0, 6.0, z)); h += 6.0 * smoothstep(-38.5, -40.5, z); h += 5.0 * smoothstep(-70.5, -72.5, z)
	h = lerpf(h, -9.0, smoothstep(6.4, 3.8, absf(z - _moat(x))))
	var lake := Vector2((x - 118.0) / 34.0, (z + 30.0) / 46.0).length() # caldera lake bites into the east side
	h = lerpf(h, -11.0, smoothstep(1.06, 0.94, lake))
	var e := maxf(absf(x), absf(z)) + p.noise.get_noise_2d(x * 1.4 + 20, z * 1.4) * 9.0 - 111.0
	if e > 0.0: h += minf(e * 2.0, 30.0) * smoothstep(0.9, 1.3, lake) + p.noise.get_noise_2d(x * 5.0, z * 5.0) * minf(e, 4.0)
	return h

func _c(x: float, z: float, y: float, slope: float) -> Color:
	var n: float = p.noise.get_noise_2d(x * 2.0 + 70.0, z * 2.0)
	var c := ASH_D.lerp(ASH, smoothstep(-0.25, 0.3, n))
	if p.road_d(x, z) < 3.8: c = c.lerp(Color("383a3d"), 0.7)
	if p.cut_d(x, z) < 2.6: c = Color("303236")
	if slope > 0.18: c = c.lerp(ROCK, clampf((slope - 0.18) * 6.0, 0, 1))
	if y < -1.6 and (absf(z - _moat(x)) < 9.0 or x > 78): c = Color("1d1c1e").lerp(Color("6a2a18"), smoothstep(-2.6, -5.0, y))
	return c

func build(kit) -> void:
	k = kit; p = Parts.new(kit)
	kit.env({"sky_top": Color("38101c"), "sky_horizon": Color("c85a34"), "fog_color": Color("7a4a4c"), "fog_density": 0.0015, "sun_dir": Vector3(-28, 28, 0), "sun_color": Color("ffd0a8"), "sun_energy": 1.55, "ambient": Color("7c7890"), "ambient_energy": 0.7, "hills": Color("2a1218"), "hill_tops": Color("6a2820")})
	kit.ambience = "wind"; kit.kill_y = -6.5
	p.road(Vector3(0, 0, 84), Vector3(0, 0.6, 40), 4.6); p.road(Vector3(0, 0.6, 40), Vector3(0, 3, 8), 5.0, 3.0); p.road(Vector3(0, 3, 8), Vector3(0, 3, -24), 5.0); p.road(Vector3(0, 3, -24), Vector3(18, 9, -46), 4.4); p.road(Vector3(18, 9, -46), Vector3(21, 9, -58), 4.4); p.road(Vector3(21, 9, -58), Vector3(5, 14, -81), 4.4)
	p.road(Vector3(-4, 0, 82), Vector3(-52, 0, 58), 4.0); p.road(Vector3(-52, 0, 58), Vector3(-60, 0.5, 36), 4.0); p.road(Vector3(-60, 0.5, 36), Vector3(-60, 3, 8), 4.0, 3.0); p.road(Vector3(-60, 3, 8), Vector3(-60, 3, -28), 4.0); p.road(Vector3(-60, 3, -28), Vector3(-39, 9, -48), 4.0); p.road(Vector3(-39, 9, -48), Vector3(-39, 14, -76), 4.0)
	p.road(Vector3(4, 0, 82), Vector3(58, 0.5, 56), 4.0); p.road(Vector3(58, 0.5, 56), Vector3(62, 0.8, 38), 4.0); p.road(Vector3(62, 3, 14), Vector3(62, 3.4, -24), 4.0); p.road(Vector3(62, 3.4, -24), Vector3(56, 9, -48), 4.0); p.road(Vector3(56, 9, -48), Vector3(34, 14, -78), 4.0)
	p.road(Vector3(-60, 3, -20), Vector3(62, 3.4, -20), 4.0)
	p.pad(0, 96, 17, 0, 6); p.pad(0, -94, 18, 14, 5); p.pad(-52, 58, 10, 0, 5); p.pad(0, -15, 11, 3, 4); p.pad(-62, -26, 9, 3, 4); p.pad(68, -30, 10, 5, 6); p.pad(-2, -56, 11, 9, 4); p.pad(-19, -58, 10, 9, 3)
	p.trench([Vector2(-84, 48), Vector2(-70, 44), Vector2(-66, 52)]); p.trench([Vector2(-42, 48), Vector2(-30, 44), Vector2(-18, 48), Vector2(-9, 44)]); p.trench([Vector2(9, 46), Vector2(22, 50), Vector2(34, 44), Vector2(48, 48)]); p.trench([Vector2(-22, 48), Vector2(-24, 62)]); p.trench([Vector2(26, 48), Vector2(28, 62)])
	for i in 34:
		var x := p.rf(-92, 92); var z := p.rf(38, 86)
		if not p.busy(x, z, 11.0): var r := p.rf(2.4, 5.6); p.crater(x, z, r, r * 0.32)
	p.terrain(252.0, 158, _h, _c)
	kit.bounds = AABB(Vector3(-115, -40, -115), Vector3(230, 170, 230))
	p.backdrop(122.0, 330.0, 3, 56, func(a, t): return -3.0 + sin(a * 9.0) * 3.0 * t, Color("404449"), Color("5a6067"))
	_lava(); _wall(); _crossings(); _inner(); _keep(); _camp(); _dress()
	kit.post("camp", "Ash Camp", k.on_ground(0, 96), 0); kit.post("keep", "Last Keep", k.on_ground(0, -94), 1); kit.post("siege", "Siege Line", k.on_ground(-52, 58), -1); kit.post("breach", "The Breach", k.on_ground(0, -15), -1)
	kit.post("vault", "Postern Vault", k.on_ground(-62, -26), -1); kit.post("overlook", "Caldera Overlook", k.on_ground(68, -30), -1); kit.post("beacon", "Beacon Court", k.on_ground(-2, -56), -1)
	kit.vehicle_pad("scout", k.on_ground(-11, 87), 0.0, 0); kit.vehicle_pad("heavy", k.on_ground(10, 87), 0.0, 0); kit.vehicle_pad("flyer", k.on_ground(16, 99), 0.0, 0)
	kit.vehicle_pad("scout", k.on_ground(-13, -84), PI, 1); kit.vehicle_pad("heavy", k.on_ground(6, -83), PI, 1); kit.vehicle_pad("flyer", k.on_ground(-16, -97), PI, 1); kit.vehicle_pad("scout", k.on_ground(-44, 62), 0.0, -1)
	kit.turret(k.on_ground(-7, -6), PI, 1); kit.turret(k.on_ground(-8, 51), 0.0, 0); kit.turret(k.on_ground(12, -52), PI, 1)
	p.motes(Color("8d9196"), 1500, Vector3(100, 18, 100), Vector3(0.7, -1.0, 0.3), 0.1, false, Vector3(0, 10, 0)); p.motes(Color("c8501c"), 160, Vector3(70, 5, 12), Vector3(0.4, 1.5, 0), 0.07, true, Vector3(0, 0, 26))

func _lava() -> void:
	kit_water(); var crust := Color("232327") # cooled plates leave only thin glowing seams
	for i in 222:
		var x := -108 + i * 0.98; k.cyl(Vector3(x, LAVA_Y + 0.04, _moat(x) + p.rf(-2.6, 2.6)), p.rf(1.1, 2.0), 0.3, p.vary(crust, 0.25), {"sides": 6, "yaw": p.rf(0, 3), "collide": false})
	for i in 460:
		var a := p.rf(0, TAU); var r := sqrt(k.rng.randf()); k.cyl(Vector3(118 + cos(a) * r * 34, LAVA_Y + 0.05, -30 + sin(a) * r * 44), p.rf(1.5, 3.6), 0.4, p.vary(crust, 0.25), {"sides": 6, "yaw": p.rf(0, 3), "collide": false})
	for x in [-88, -40, -18, 20, 42, 84]: k.light(Vector3(x, -1.8, _moat(x)), Color("ff6a2a"), 13, 2.2)
	for z in [-55, -30, -5]: k.light(Vector3(94, -1, z), Color("ff6a2a"), 20, 2.4)
func kit_water() -> void: k.water(LAVA_Y, 232.0, Color("7a2208"), 0.7)

func _wall_run(x0: float, x1: float, h: float, ragged := false) -> void: # stepped curtain wall with buttresses
	var n := maxi(1, int(absf(x1 - x0) / 5.0)); var w := (x1 - x0) / n
	for i in n:
		var x := x0 + (i + 0.5) * w; var hh := h if not ragged else h * p.rf(0.45, 0.85)
		k.box(Vector3(x, hh / 2 - 0.5 + 2.0, 0), Vector3(absf(w) + 0.02, hh + 3.0, 7.0), p.vary(WALL, 0.07), {"top": ASH})
		if not ragged:
			k.box(Vector3(x, 1.8 + hh * 0.35, 3.9), Vector3(1.5, hh * 0.8 + 3, 1.6), WALL_D, {"taper": 0.75}); k.box(Vector3(x, hh + 3.6 + 0.2, 3.1), Vector3(absf(w) * 0.55, 1.5, 0.8), p.vary(WALL_D))
			if i % 3 == 1: k.box(Vector3(x + w * 0.5, hh * 0.62 + 2, 3.52), Vector3(0.5, 1.6, 0.1), EMBER, {"mat": "glow", "collide": false})

func _wall() -> void:
	_wall_run(-112, -66, 10); _wall_run(-54, -11, 10); _wall_run(11, 50, 10); _wall_run(50, 56, 9, true); _wall_run(70, 78, 9, true); _wall_run(78, 92, 10)
	k.box(Vector3(-60, 10, 0), Vector3(12.1, 7.0, 7.0), WALL, {"top": ASH}); for s in [-1.0, 1.0]: k.box(Vector3(-60 + s * 5.4, 4.7, 0), Vector3(1.4, 4.4, 8.4), WALL_D) # postern: 9 m wide, 3.5 m tall
	for s: float in [-1.0, 1.0]: # broken gate towers either side of the breach
		var x := 14.5 * s; k.box(Vector3(x, 10, 0), Vector3(9, 23, 11), WALL_D, {"taper": 0.86, "top": ASH}); k.box(Vector3(x + 1.2 * s, 24 if s < 0 else 22.5, 0.5), Vector3(5.5, 7 if s < 0 else 3, 7), WALL_D, {"taper": 0.7, "roll": 0.06 * s})
		for i in 3: k.box(Vector3(x - 0.5 * s, 8.0 + i * 4.2, 5.35 - i * 0.28), Vector3(0.6, 2.0, 0.15), EMBER, {"mat": "glow", "collide": false})
		for i in 5: k.box(Vector3((9.3 - i * 0.9) * s, 14.5 - i * 0.2 + i * i * 0.5, 0), Vector3(2.2, 3.0, 6.2 - i * 0.7), p.vary(WALL), {"roll": p.rf(-0.2, 0.2)}) if i < 3 else p.rock(Vector3((8.4 + i * 0.3) * s, 3, (i - 3.5) * 9), 1.6, WALL)
		p.incline(Vector3(38 * s, 3, -8.6), Vector3(22.5 * s, 13, -8.6), 3.6, WALL_D, {"sink": 1.0}); p.slab(minf(22.5 * s, 18.6 * s), -10.4, maxf(22.5 * s, 18.6 * s), -3.3, 13.0, 1.0, WALL_D); for z in [-10.0]: k.box(Vector3(20.5 * s, 7.7, z), Vector3(3.6, 9.6, 0.8), WALL_D) # stair ramps to the wall walk
	p.incline(Vector3(63, 0.6, 9.5), Vector3(63, 4.6, 1.5), 9.0, ROCK.lightened(0.12), {"sink": 3}); p.incline(Vector3(63, 3.0, -7.5), Vector3(63, 4.6, -1.0), 9.0, ROCK.lightened(0.12), {"sink": 3}); p.slab(58.5, -1.2, 67.5, 1.7, 4.6, 5, ROCK.lightened(0.12)) # rubble saddle where the wall fell
	for i in 22: p.rock(Vector3(p.rf(52, 57.5) if i % 2 else p.rf(68.5, 76), k.height(63, 6 if i % 3 else -6), p.rf(-9, 9)), p.rf(0.8, 2.2), WALL)

func _crossings() -> void: # the road grid carries the middle and west; the east is a steel span
	for s: float in [-1.0, 1.0]:
		for i in 6: if (i + int(s)) % 3 != 0: k.box(k.on_ground(4.7 * s, 17 + i * 3.2, 0.45), Vector3(0.7, 1.2, 2.6), p.vary(WALL), {})
		for i in 5: if i % 3 != 1: k.box(k.on_ground(-60 + 3.9 * s, 18 + i * 3.4, 0.45), Vector3(0.7, 1.2, 2.6), p.vary(WALL), {})
	p.plank(Vector3(62, 0.85, 40), Vector3(62, 3.0, 13), 7.0, STEEL, {"rail": WALL_D, "thick": 0.7}); for z in [22, 31]: for x in [59.5, 64.5]: k.cyl(Vector3(x, -3, z), 0.6, 9, WALL_D, {"sides": 8})
	p.plank(Vector3(-28, k.height(-28, 38) + 0.1, 38), Vector3(-28, 3.05, 11), 2.2, STEEL, {"thick": 0.3}); p.plank(Vector3(30, k.height(30, 42) + 0.1, 42), Vector3(30, 3.05, 13), 2.2, STEEL, {"thick": 0.3}) # assault planks

func _inner() -> void:
	var c: Vector3 = k.on_ground(0, -15)
	for q in [[-9.5, -21, -5, -23], [6, -8.5, 10, -7]]: p.sandbags(k.on_ground(q[0], q[1]), k.on_ground(q[2], q[3]), 3)
	for q in [[-24, -18], [30, -28], [-36, -30], [40, -14]]: p.ruin(k.on_ground(q[0], q[1] - 6), 11, 8, 5, p.rf(-0.1, 0.1), WALL)
	c = k.on_ground(-62, -26); p.house(c + Vector3(-12, 0.05, -2), Vector3(10, 4.4, 12), 0.0, WALL, {"doors": "es", "t": 0.9, "roof_col": WALL_D}); k.light(c + Vector3(-12, 3.2, -2), Color("ff9a55"), 11, 1.8); p.house(c + Vector3(-14, 0.05, 13), Vector3(8, 4.0, 7), 0.0, WALL, {"doors": "e", "t": 0.8, "roof_col": WALL_D}); p.sandbags(c + Vector3(7.5, 0, 0), c + Vector3(7.5, 0, 5), 3); p.crates(c + Vector3(-4, 0, 8), STEEL, 3)
	c = k.on_ground(68, -30); for i in 7: var a := -0.9 + i * 0.32; k.box(c + Parts.polar(9.0, a, 0.5), Vector3(0.9, 1.5 if i % 3 else 3.4, 2.7), p.vary(WALL), {"yaw": -a}) # overlook parapet
	p.house(c + Vector3(-3, 0.05, -11.5), Vector3(7, 3.9, 5), 0.0, WALL, {"doors": "sw", "t": 0.7, "roof_col": WALL_D}); p.crates(c + Vector3(-7.5, 0, 4), STEEL, 3)
	# the Ember Stack: a squat kiln chimney, split down one side, its last coals still warm. The fort was built around it.
	c = k.on_ground(-19, -58, -0.4); var courses := [[8.6, 5.0], [7.7, 5.0], [7.0, 5.0], [6.6, 5.0], [6.6, 4.0], [7.0, 3.4]]; var y := 0.0
	for i in courses.size():
		var r: float = courses[i][0]; var h: float = courses[i][1]; var split := 0.25 + i * 0.05; var gaps := [[split, 3.6 + i * 1.5, 4.0 if i == 0 else 99.0]]
		if i == 0: gaps.append([split + PI * 0.9, 3.6, 3.6])
		if i >= 4: gaps.append([2.4, 5.0 + (i - 4) * 6.0, 99.0])
		p.arc_wall(c + Vector3.UP * y, r, 0, TAU, h + 0.05, 1.3, WALL_D.lightened(0.04 * (i % 2)), gaps, {"segs": 22, "vary": 0.12}); p.arc_wall(c + Vector3.UP * (y + h - 0.5), r + 0.75, split + 0.5, split + TAU - 0.5, 0.6, 0.4, STEEL, [], {"segs": 20, "collide": false}); y += h
	for i in 8: p.rock(c + Parts.polar(p.rf(9.5, 12), 0.25 + p.rf(-0.45, 0.45), 0.2), p.rf(0.5, 1.1), WALL_D, {"collide": false})
	k.cyl(c + Vector3.UP * 0.75, 2.6, 1.3, ROCK, {"sides": 10}); p.fire(c + Vector3.UP * 1.3, 1.3); k.light(c + Vector3.UP * 12, Color("ff7a33"), 20, 3.0); p.smoke(c + Vector3.UP * 24, 46, 6.0)
	c = k.on_ground(-2, -56); p.sandbags(c + Vector3(-8, 0, 7), c + Vector3(-3, 0, 9), 3); p.crates(c + Vector3(-2, 0, -9), STEEL, 4); p.lamp(c + Vector3(5, 0, 8), 4.5, STEEL, Color("a5622c"), 15, 2.4)
	for x in range(-100, 84, 7): # terrace retaining walls, open where the roads climb
		for q in [[-39.6, 9.0, 6.4], [-71.6, 14.0, 5.4]]:
			if p.road_d(x, q[0]) > 7.5 and Vector2((x - 118.0) / 34.0, (q[0] + 30) / 46.0).length() > 1.35: k.box(Vector3(x, q[1] - q[2] / 2 + 0.7, q[0]), Vector3(7.05, q[2] + 1.8, 1.8), p.vary(WALL, 0.07), {"top": ASH})

func _keep() -> void:
	var c: Vector3 = k.on_ground(0, -94)
	for x in [-26.0, 26.0]:
		k.box(c + Vector3(x, 6, -3), Vector3(9, 14, 22), WALL_D, {"taper": 0.88, "top": ASH}); k.box(c + Vector3(x, 15.5, -8), Vector3(6, 6, 8), WALL_D, {"taper": 0.8})
		for i in 3: k.box(c + Vector3(x - signf(x) * 4.45, 5.0, -9 + i * 6), Vector3(0.12, 1.8, 0.5), EMBER, {"mat": "glow", "collide": false})
	k.box(c + Vector3(0, 7.5, -17), Vector3(46, 17, 6), WALL, {"taper": 0.93, "top": ASH}); for i in 5: k.box(c + Vector3(-18 + i * 9, 6, -13.6), Vector3(2.0, 14, 1.6), WALL_D, {"taper": 0.7})
	k.box(c + Vector3(0, 3, -13.7), Vector3(5.5, 6, 0.4), Color("26282b")); p.house(c + Vector3(13, 0.05, 7), Vector3(7, 4, 6), 0.0, WALL, {"doors": "sw", "t": 0.7, "roof_col": WALL_D})
	for q in [[-8, 15.5], [18, 17]]: p.sandbags(k.on_ground(q[0] - 3, c.z + q[1]), k.on_ground(q[0] + 3, c.z + q[1]), 3)
	for q in [[-9, -7], [9, -8]]: p.crates(c + Vector3(q[0], 0, q[1]), STEEL, 4, 1.4)
	for x in [-6.5, 6.5]: k.cyl(c + Vector3(x, 0.7, -6), 0.6, 1.6, STEEL, {"sides": 8, "top_radius": 0.95}); p.fire(c + Vector3(x, 1.4, -6), 0.8)

func _camp() -> void:
	var c: Vector3 = k.on_ground(0, 96)
	for q in [[-24, 0, 0.1], [25, 2, -0.1], [-24, 11, 0.0]]: p.house(c + Vector3(q[0], 0.05, q[1]), Vector3(9, 3.8, 7), q[2], STEEL, {"doors": "ne" if q[0] < 0 else "nw", "t": 0.5, "roof_col": ASH_D})
	k.light(c + Vector3(-24, 3, 0), Color("ff9a55"), 10, 1.5); p.lamp(c + Vector3(7, 0, 6), 4.6, STEEL, Color("a5622c"), 16, 2.4); p.crates(c + Vector3(-9, 0, 8), STEEL, 4, 1.4); p.crates(c + Vector3(9, 0, 11), STEEL, 3, 1.4)
	c = k.on_ground(-52, 58); p.sandbags(c + Vector3(-8, 0, -7), c + Vector3(-3, 0, -9), 3); p.sandbags(c + Vector3(-9, 0, 2), c + Vector3(-9, 0, 7), 3); p.house(c + Vector3(-13, 0.05, 11), Vector3(8, 3.6, 6), 0.3, WALL, {"doors": "e", "t": 0.8, "roof_col": ASH_D})
	for q in [[-38, 70, 0.5], [40, 66, -0.3]]: # siege mortars: squat barrels on sledges
		var m: Vector3 = k.on_ground(q[0], q[1]); k.box(m + Vector3.UP * 0.5, Vector3(3.6, 1.0, 6.0), STEEL, {"yaw": q[2]}); p.limb(m + Vector3(0, 0.9, 1.2), m + Vector3(-sin(q[2]) * 2.6, 5.4, -cos(q[2]) * 2.6), 1.25, 1.0, WALL_D, {"sides": 10}); k.cyl(m + Vector3(0, 1.2, 1.4), 1.5, 3.0, ROCK, {"sides": 10, "roll": PI / 2, "yaw": q[2]})

func _dress() -> void:
	for q in [[-20, 70, 0.6, true], [20, 62, 2.4, false], [44, 38, 0.2, true], [-78, 66, 1.2, false], [80, 60, 2.0, true], [10, 30, 0.3, false], [-46, -12, 1.0, true], [34, -56, 0.4, false]]:
		if p.road_d(q[0], q[1]) > 4.5: p.wreck(k.on_ground(q[0], q[1], -0.1), q[2], 1.2, q[3])
	for q in [[-90, 96], [96, 84], [-104, -40]]: p.smoke(k.on_ground(q[0], q[1]), 60, 5.0)
	for c in p.cuts:
		var a: Vector2 = c[0]; var b: Vector2 = c[1]; var u := (b - a).normalized(); var L := a.distance_to(b); var nn := Vector2(-u.y, u.x)
		for i in int(L / 2.6): var m := a + u * (1.3 + i * 2.6); k.box(k.on_ground(m.x, m.y, 0.05), Vector3(1.5, 0.12, 2.0), p.vary(STEEL, 0.15), {"yaw": atan2(-u.x, -u.y), "collide": false})
		if L > 9: var e := (a + b) / 2 + nn * (3.5 if nn.y < 0 else -3.5); p.sandbags(k.on_ground(e.x - u.x * 2.4, e.y - u.y * 2.4), k.on_ground(e.x + u.x * 2.4, e.y + u.y * 2.4), 2)
	for i in 110:
		var x := p.rf(-104, 104); var z := p.rf(-100, 100)
		if p.busy(x, z, 7.0) or absf(z - _moat(x)) < 9 or absf(z) < 13 or (x > 74 and z < 24) or absf(z + 40) < 4 or absf(z + 72) < 4 or (z < -74 and absf(x) < 34): continue
		match i % 4:
			0: p.rock(k.on_ground(x, z), p.rf(0.8, 2.2), ROCK)
			1: p.hedgehog(k.on_ground(x, z), 1.7) if z > 30 else p.crates(k.on_ground(x, z), STEEL, 3)
			2: p.dead_tree(k.on_ground(x, z), p.rf(3, 6), Color("1e1f22"))
			3: k.box(k.on_ground(x, z, 0.4), Vector3(p.rf(2.4, 4), p.rf(1.2, 2.0), 1.0), p.vary(WALL), {"yaw": p.rf(0, 3), "roll": p.rf(-0.1, 0.1)})
	for i in 48: var a := TAU * i / 48; var r := 114.0 / maxf(absf(cos(a)), absf(sin(a))); var q := Parts.polar(r, a); if not (q.x > 80 and q.z < 30 and q.z > -90): p.rock(k.on_ground(q.x, q.z), p.rf(2.5, 6), ROCK)
