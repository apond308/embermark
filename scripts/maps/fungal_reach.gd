extends RefCounted
## Fungal Reach: petrified fungal towers in ash fog. West salvage camp vs east relay camp.
## Lanes: cap walk (north, up on broken caps at +8), the hollow Old Mother (middle), the rotted log and spore sinks (south).
const Parts := preload("res://scripts/maps/kit_parts.gd")
const ASH := Color("4f8a35")
const ASH_D := Color("27501f")
const STALK := Color("7a6244")
const CAP := Color("3f7f34")
const GILL := Color("2c5a2a")
const STEEL := Color("5f6b58")
const CONC := Color("83896f")
const LAMP := Color("ffc46a")
const WALK := Vector3(14, 8, -48)
var k
var p: Parts

func _h(x: float, z: float) -> float:
	var h: float = 1.0 + p.noise.get_noise_2d(x * 1.1, z * 1.1) * 4.5 + p.noise.get_noise_2d(x * 3.5, z * 3.5) * 0.8
	h += 3.5 * smoothstep(-20.0, -70.0, z) - 3.0 * smoothstep(20.0, 44.0, z) * smoothstep(96.0, 70.0, z)
	var e := Vector2(x, z).length() + p.noise.get_noise_2d(x * 1.6 + 9.0, z * 1.6) * 14.0 - 99.0
	if e > 0.0: h += minf(e * 1.8, 30.0) + p.noise.get_noise_2d(x * 5.0, z * 5.0) * minf(e, 4.0)
	return h

func _c(x: float, z: float, y: float, slope: float) -> Color:
	var n: float = p.noise.get_noise_2d(x * 2.2 + 30.0, z * 2.2)
	var c := ASH.lerp(Color("7fae45"), smoothstep(-0.05, 0.35, n)).lerp(ASH_D, smoothstep(0.05, 0.4, -n) * 0.8)
	if y < -2.2: c = c.lerp(Color("4a3a22"), 0.7)
	if p.road_d(x, z) < 3.2: c = c.lerp(Color("7a5c38"), 0.65)
	if p.cut_d(x, z) < 2.6: c = Color("4a3622")
	if slope > 0.2: c = c.lerp(Color("5d5a44"), clampf((slope - 0.2) * 5.0, 0, 1))
	return c

func build(kit) -> void:
	k = kit; p = Parts.new(kit)
	kit.env({"sky_top": Color("5fa0b8"), "sky_horizon": Color("dcebe0"), "ground": Color("3c5a2c"), "fog_color": Color("c2d8c0"), "fog_density": 0.0013, "sun_dir": Vector3(-44, -24, 0), "sun_color": Color("fff0b8"), "sun_energy": 1.6, "ambient": Color("a4b8b0"), "ambient_energy": 0.6, "hills": Color("2f5f35"), "hill_tops": Color("5d8f4a")})
	kit.ambience = "night"; kit.kill_y = -20.0
	p.road(Vector3(-84, 1.5, 24), Vector3(-30, 0.5, 12), 4.0); p.road(Vector3(-30, 0.5, 12), Vector3(-14, 0.5, -8), 4.0); p.road(Vector3(84, 1.5, -24), Vector3(30, 0.5, -12), 4.0); p.road(Vector3(30, 0.5, -12), Vector3(14, 0.5, 8), 4.0)
	p.road(Vector3(-14, 0.5, -8), Vector3(0, 0.5, -20), 4.0); p.road(Vector3(0, 0.5, -20), Vector3(30, 0.5, -12), 4.0); p.road(Vector3(14, 0.5, 8), Vector3(0, 0.5, 20), 4.0); p.road(Vector3(0, 0.5, 20), Vector3(-30, 0.5, 12), 4.0)
	p.road(Vector3(-80, 1.5, 32), Vector3(-42, -2.0, 62), 3.8); p.road(Vector3(-42, -2.0, 62), Vector3(38, -2.0, 72), 3.8); p.road(Vector3(38, -2.0, 72), Vector3(84, 1.5, -10), 3.8)
	p.road(Vector3(-84, 1.5, 14), Vector3(-46, 3.0, -40), 3.6); p.road(Vector3(-46, 3.0, -40), Vector3(-10, 4.0, -72), 3.6); p.road(Vector3(-10, 4.0, -72), Vector3(48, 3.0, -62), 3.6); p.road(Vector3(48, 3.0, -62), Vector3(82, 1.5, -32), 3.6)
	p.pad(-84, 24, 15, 1.5, 7); p.pad(84, -24, 15, 1.5, 7); p.pad(0, 0, 15, 0.5, 5); p.pad(-8, 50, 13, -2.0, 6); p.pad(-46, -40, 9, 3.0, 6); p.pad(44, 34, 10, -0.5, 6); p.pad(WALK.x, WALK.z, 9, 2.0, 7)
	p.trench([Vector2(-58, -8), Vector2(-46, -14), Vector2(-36, -6), Vector2(-24, -12)]); p.trench([Vector2(58, 8), Vector2(48, 14), Vector2(36, 8), Vector2(26, 16)]); p.trench([Vector2(28, 40), Vector2(18, 38), Vector2(12, 32)])
	for q in [[-52, 40, 7, 2.4], [-34, 36, 6, 2.2], [20, 58, 6, 2.0], [60, 56, 7, 2.4], [-24, -44, 4, 1.2], [58, -44, 4, 1.4], [-66, -30, 5, 1.6]]: p.crater(q[0], q[1], q[2], q[3])
	p.terrain(236.0, 156, _h, _c)
	kit.bounds = AABB(Vector3(-105, -40, -105), Vector3(210, 120, 210))
	p.backdrop(114.0, 300.0, 3, 56, func(a, t): return -3.0 + sin(a * 9.0) * 3.0 * t, Color("3c6a3a"), Color("6f9c78"))
	_mother(); _cap_walk(); _log(); _camps(); _outposts(); _forest()
	kit.post("salvage", "Salvage Camp", k.on_ground(-84, 24), 0); kit.post("relay", "Relay Camp", k.on_ground(84, -24), 1); kit.post("mother", "The Old Mother", k.on_ground(0, 0), -1)
	kit.post("caps", "Cap Walk", WALK, -1); kit.post("log", "The Rotted Log", k.on_ground(-8, 50), -1); kit.post("sinks", "Spore Sinks", k.on_ground(-46, -40), -1); kit.post("ossuary", "Ash Bunker", k.on_ground(44, 34), -1)
	for s: float in [-1.0, 1.0]:
		var t := 0 if s < 0 else 1; kit.vehicle_pad("scout", k.on_ground(76 * s, -33 * s), PI / 2 * s, t); kit.vehicle_pad("heavy", k.on_ground(73 * s, -22 * s), PI / 2 * s, t)
	kit.vehicle_pad("scout", k.on_ground(-38, -46), 0.0, -1); kit.turret(k.on_ground(36, 28), 2.0); kit.turret(k.on_ground(-3, -14), 0.0)
	p.motes(Color("f0e8a0"), 1100, Vector3(90, 14, 90), Vector3(0.7, -0.5, 0.3), 0.08, false, Vector3(0, 9, 0))

## Broken stone cap: separate wedges with ragged rims, some fallen away. top = walking height.
func _cap(c: Vector3, r: float, th: float, sag: float, o := {}) -> void:
	var n: int = o.get("n", 11); var missing: int = o.get("missing", 1); var gone := []; var yaw := p.rf(0, TAU); var solid: bool = o.get("collide", true)
	for i in missing: gone.append(k.rng.randi() % n)
	var core := r * 0.3; k.cyl(c - Vector3.UP * th * 0.5, core * 0.75, th, CAP, {"sides": 11, "top_radius": core, "yaw": yaw, "collide": solid})
	var rad := []
	for i in n: rad.append(r * p.rf(0.84, 1.08))
	for i in n:
		if gone.has(i): continue
		var a := yaw + TAU * i / n; var b := yaw + TAU * (i + 1) / n; var ra: float = rad[i]; var rb: float = rad[(i + 1) % n]; var ci := core * 0.9
		var q := [Parts.polar(ci, a, -th), Parts.polar(ra * 0.97, a, -sag - th * 0.35), Parts.polar(rb * 0.97, b, -sag - th * 0.35), Parts.polar(ci, b, -th), Parts.polar(ci, a, 0), Parts.polar(ra, a, -sag), Parts.polar(rb, b, -sag), Parts.polar(ci, b, 0)]
		k._convex(q, [[0, 1, 2, 3], [4, 5, 6, 7], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]], c, p.vary(CAP, 0.12), {"collide": solid, "top": Color("6fae3f")}, 1, Vector3.ZERO)
		for j in 2: # gill plates
			var g := a + (j + 0.5) * TAU / n / 2; p.beam(c + Parts.polar(ci, g, -th * 1.15), c + Parts.polar(minf(ra, rb) * 0.9, g, -sag - th * 0.55), 0.14, GILL, {"w2": th * 0.7, "collide": false})
func _stalk(base: Vector3, top: Vector3, r: float) -> void:
	var mid := base.lerp(top, 0.55) + Parts.polar(r * 0.5, p.rf(0, TAU)); p.limb(base - Vector3.UP * 0.8, mid, r * 1.3, r * 0.85, p.vary(STALK), {"sides": 9}); p.limb(mid - (mid - base).normalized() * 0.2, top, r * 0.86, r, p.vary(STALK), {"sides": 9})
	k.cyl(top.lerp(mid, 0.3), r * 1.5, 0.3, GILL, {"sides": 9, "top_radius": r * 1.1, "collide": false})

func _mother() -> void: # hollow giant: post chamber in the base, bracket ramp outside, bridge north to the caps
	var c: Vector3 = k.on_ground(0, 0); var doors := [[-0.5, 4.4, 3.6], [1.2, 4.4, 3.6], [3.3, 4.4, 3.6]]
	p.arc_wall(c - Vector3.UP * 0.3, 8.6, 0, TAU, 8.6, 1.1, STALK, doors, {"segs": 26, "vary": 0.1})
	k.cyl(c + Vector3.UP * 8.9, 9.6, 1.6, GILL, {"sides": 16, "top_radius": 8.2}); p.limb(c + Vector3.UP * 9, c + Vector3(1.5, 25, -1), 8.0, 4.4, STALK, {"sides": 14}); p.limb(c + Vector3(1.5, 24.5, -1), c + Vector3(1, 38, 0), 4.6, 5.2, STALK, {"sides": 12})
	for i in 13: # buttress roots
		var a := TAU * i / 13.0; var near := false
		for d in doors: if absf(angle_difference(a, d[0])) < 0.42: near = true
		if not near and (a < 4.5 or a > 5.9): p.limb(c + Parts.polar(8.4, a, 3.4), c + Parts.polar(12.4 if a < 1.6 else 10.5, a, -0.6), 0.9, 0.6, STALK.darkened(0.1), {"sides": 6})
	_cap(c + Vector3(1, 41, 0), 30, 5.0, 5.0, {"n": 17, "missing": 3, "collide": false})
	# bracket-shelf ramp climbing anticlockwise from the south-west to the north side
	var a0 := 1.75; var a1 := 4.3; var y := c.y
	for i in 1: p.arc(Vector3(c.x, 0, c.z), 9.3, 13.0, a0, a1, y - 0.05, 8.0, CAP, {"thick": 0.9, "segs": 18, "vary": 0.12, "top": Color("6fae3f")})
	p.arc(Vector3(c.x, 0, c.z), 9.0, 14.5, a1, 5.6, 8.0, 8.0, CAP, {"thick": 0.9, "segs": 8, "vary": 0.12, "top": Color("6fae3f")})
	for i in 6: k.box(c + Parts.polar(14.1, a1 + 0.12 + i * 0.22, 8.0 - y + 0.5), Vector3(0.4, 1.0, 1.7), STEEL, {"yaw": -(a1 + 0.12 + i * 0.22)}) if absf(a1 + 0.12 + i * 0.22 - 5.0) > 0.25 else p.barrel(c + Parts.polar(9.9, 5.5, 8.0 - y), STEEL)
	k.light(c + Vector3.UP * 5.5, Color("c4b49e"), 15, 1.7); k.box(c + Vector3.UP * 7.4, Vector3(1.2, 0.3, 1.2), LAMP, {"mat": "glow", "collide": false})
	for q in [[5.4, 0.4], [5.6, 2.3], [5.6, 4.3]]: p.crates(c + Parts.polar(q[0], q[1]), STEEL, 2, 1.1)

func _cap_walk() -> void:
	var c := WALK; var g: float = k.height(c.x, c.z); _stalk(Vector3(c.x, g, c.z), c - Vector3.UP * 1.4, 2.6)
	k.cyl(c - Vector3.UP * 0.75, 7.6, 1.5, CAP, {"sides": 13, "top_radius": 11.5, "top": Color("6fae3f")}) # flat walkable crown
	for i in 13: var a := TAU * i / 13; p.beam(c + Parts.polar(2.4, a, -2.2), c + Parts.polar(10.4, a, -0.7), 0.14, GILL, {"w2": 1.0, "collide": false})
	var hub := Vector3(0, 8, 0); var u := Vector3(c.x, 0, c.z).normalized(); p.plank(hub + u * 14.0, c - u * 11.0, 3.4, STEEL, {"rail": Color("3c4247"), "thick": 0.4}); for t in [0.33, 0.67]: var q := (hub + u * 14).lerp(c - u * 11, t); p.limb(k.on_ground(q.x, q.z, -0.4), q - Vector3.UP * 0.4, 0.5, 0.35, STALK)
	var c2 := Vector3(-14, 6.0, -58); _stalk(k.on_ground(c2.x, c2.z), c2 - Vector3.UP * 1.2, 1.8); k.cyl(c2 - Vector3.UP * 0.6, 4.4, 1.2, CAP, {"sides": 11, "top_radius": 7.0, "top": Color("6fae3f")}) # lower cap and ramps to ground
	var d := (c2 - c); d.y = 0; d = d.normalized(); p.plank(c + d * 11.0, c2 - d * 6.6, 3.2, STEEL, {"rail": Color("3c4247")})
	p.incline(k.on_ground(-31, -61), c2 + Vector3(-6.4, 0, 0), 3.4, CAP, {"sink": 3.0}) ; p.incline(k.on_ground(c.x + 23.5, c.z + 3), c + Vector3(10.8, 0, 0), 3.4, CAP, {"sink": 3.0})
	for i in 9: # cover round the crown, gaps at the three walkways
		var a := TAU * i / 9 + 0.33; var ok := true
		for t in [0.0, atan2(-u.z, -u.x), atan2(d.z, d.x)]: if absf(angle_difference(a, t)) < 0.32: ok = false
		if ok: k.box(c + Parts.polar(9.8, a, 0.55), Vector3(0.7, 1.1, 3.0), p.vary(CONC), {"yaw": -a})
	p.lamp(c + Vector3(5.6, 0, -5.6), 3.6, STEEL, LAMP, 14, 2.4); p.crates(c + Vector3(-5.5, 0, -4), STEEL, 2, 1.1)

func _log() -> void: # fallen giant, hollow, open at both ends with two breaches in its side
	var c: Vector3 = k.on_ground(-8, 50); var yaw := 0.12
	for i in 13:
		var x := -21.0 + i * 3.5; var breach := i == 4 or i == 9; var r := 6.6 + sin(i * 1.7) * 0.25
		for j in 9:
			var a := PI * (j + 0.5) / 9
			if breach and (j < 3 if i == 4 else j > 5): continue
			if (i == 0 or i == 12) and j > 3 and j < 7: continue
			var l := Vector3(x, sin(a) * r * 1.02 - 0.6, cos(a) * r); k.box(Parts.at(c, yaw, l), Vector3(3.6, 0.9, 2.5), p.vary(STALK.darkened(0.12), 0.14), {"yaw": yaw, "pitch": PI / 2 - a})
		if i % 3 == 1: k.box(Parts.at(c, yaw, Vector3(x, 5.3, 0)), Vector3(0.9, 0.14, 0.3), LAMP, {"yaw": yaw, "mat": "glow", "collide": false})
	for x in [-14.0, 0.0, 14.0]: k.light(Parts.at(c, yaw, Vector3(x, 4.4, 0)), Color("b9ab98"), 11, 1.3)
	for q in [[-15, -3.4], [-9, 3.4], [8, -3.6], [14, 3.2]]: k.box(Parts.at(c, yaw, Vector3(q[0], 0.55, q[1])), Vector3(2.6, 1.2, 1.2), p.vary(CONC), {"yaw": yaw + p.rf(-0.3, 0.3)})
	_cap(Parts.at(c, yaw, Vector3(33, 2.6, 2)), 8.5, 2.4, 1.2, {"n": 12, "missing": 3}); p.rock(Parts.at(c, yaw, Vector3(30, 0, 8)), 1.6, STALK)

func _camps() -> void:
	for s: float in [-1.0, 1.0]:
		var c: Vector3 = k.on_ground(84 * s, -24 * s); var f := func(x: float, z: float, y := 0.0) -> Vector3: return c + Vector3(x * s, y, z * s)
		p.house(f.call(8, 11, 0.05), Vector3(9, 4, 7), 0.15, CONC, {"doors": "nw" if s > 0 else "se", "t": 0.7, "roof_col": STEEL}); k.light(f.call(8, 11, 3.0), Color("c4b49e"), 10, 1.5)
		p.house(f.call(9, -10, 0.05), Vector3(7, 3.8, 6), -0.1, CONC, {"doors": "wn" if s > 0 else "es", "t": 0.7, "roof_col": STEEL})
		for q in [[-15.5, 6, -15.0, 1.5], [-12, -16, -7, -16.5], [-9, 15.5, -4, 16]]: p.sandbags(k.on_ground(c.x + q[0] * s, c.z + q[1] * s), k.on_ground(c.x + q[2] * s, c.z + q[3] * s), 3)
		p.crates(f.call(2, 9.5), STEEL, 4, 1.4); p.crates(f.call(2.5, -9.5), STEEL, 3, 1.4); p.lamp(f.call(-5, 6.5), 4.6, STEEL, LAMP, 16, 2.4)
		var m: Vector3 = f.call(12, 1) # relay mast or salvage derrick
		for i in 3: var a := TAU * i / 3; p.beam(m + Parts.polar(2.2, a, -0.3), m + Parts.polar(0.4, a, 17), 0.28, STEEL)
		for i in 5: p.cyl_ring(m + Vector3.UP * (2.5 + i * 3), 2.0 - i * 0.34, STEEL)
		if s > 0: k.cyl(m + Vector3(-0.8, 17.2, 0), 2.6, 0.7, CONC, {"sides": 12, "top_radius": 1.0, "roll": 1.1, "collide": false})
		else: p.beam(m + Vector3.UP * 17, m + Vector3(9, 14.5, -3), 0.4, STEEL, {"collide": false}); p.beam(m + Vector3(8.6, 14.5, -2.9), m + Vector3(8.6, 6, -2.9), 0.1, STEEL, {"collide": false}); p.smoke(f.call(14, -14), 34.0, 3.2)

func _outposts() -> void:
	var c: Vector3 = k.on_ground(44, 34) # ash bunker: low concrete, roof reachable from behind
	p.house(c + Vector3(9.5, 0.05, 6), Vector3(9, 3.6, 10), 0.0, CONC, {"doors": "wn", "t": 0.9, "roof_col": CONC.lightened(0.1)}); p.incline(c + Vector3(9.5, 0, 19), c + Vector3(9.5, 4.0, 11.2), 3.2, CONC); k.light(c + Vector3(9.5, 2.8, 6), Color("c4b49e"), 9, 1.5)
	for q in [[-8, 6, -4, 8.5], [-3, -8.5, 2.5, -8]]: p.sandbags(c + Vector3(q[0], 0, q[1]), c + Vector3(q[2], 0, q[3]), 3)
	p.wreck(k.on_ground(56, 22), 0.4, 1.2, true); p.ruin(k.on_ground(26, -34), 10, 8, 4.0, 0.3, CONC); p.ruin(k.on_ground(-60, 6), 9, 9, 4.0, 0.7, CONC); p.ruin(k.on_ground(66, -2), 9, 8, 4.0, 0.2, CONC)
	c = k.on_ground(-46, -40); p.house(c + Vector3(-10, 0.05, -4), Vector3(7, 3.8, 7), 0.4, CONC, {"doors": "es", "t": 0.7, "roof_col": STEEL}); p.sandbags(c + Vector3(-3, 0, 7.5), c + Vector3(3, 0, 8), 3); p.crates(c + Vector3(-3, 0, -8), STEEL, 3); p.wreck(k.on_ground(-28, -28), 2.2, 1.15, false)
	for q in [[-52, 40], [-34, 36], [20, 58], [60, 56]]: var w: Vector3 = k.on_ground(q[0], q[1], 0.35); k.cyl(w, 4.2, 0.08, Color("2c6a5a"), {"sides": 14, "mat": "glass", "collide": false}) # black melt pools

func _open(x: float, z: float, m: float) -> bool:
	if p.busy(x, z, m) or Vector2(x, z).length() > 96: return false
	if Vector2(x + 14, z + 58).length() < 11 or Vector2(x - 44, z - 45).length() < 13 or Vector2(x + 8, z - 50).length() < 27 and absf(z - 50) < 13: return false
	for q in [Vector2(-31, -61), Vector2(-24, -59), Vector2(37, -45), Vector2(31, -46), Vector2(26, -34), Vector2(-60, 6), Vector2(66, -2), Vector2(56, 22), Vector2(-28, -28)]: if Vector2(x, z).distance_to(q) < 7.5: return false
	return true

func _forest() -> void:
	var placed: Array[Vector2] = []; var tries := 0
	while placed.size() < 34 and tries < 900: # towers
		tries += 1; var a := p.rf(0, TAU); var r := p.rf(24, 95); var q := Vector2(cos(a) * r, sin(a) * r); var ok := _open(q.x, q.y, 9.0)
		for o in placed: if o.distance_to(q) < 13: ok = false; break
		if not ok: continue
		placed.append(q); var g: Vector3 = k.on_ground(q.x, q.y); var h := p.rf(9, 24); var sr := h * 0.07 + 0.35
		if placed.size() % 6 == 0: # snapped stump with its cap face-down beside it
			_stalk(g, g + Vector3(0, h * 0.3, 0), sr * 1.2)
			for i in 4: p.rock(k.on_ground(q.x + p.rf(-4, 4), q.y + p.rf(-4, 4)), p.rf(0.7, 1.7), CAP)
			continue
		var t := g + Vector3(p.rf(-1.5, 1.5), h, p.rf(-1.5, 1.5)); _stalk(g, t, sr); _cap(t + Vector3.UP * h * 0.09, h * p.rf(0.32, 0.45), h * 0.11, h * p.rf(0.04, 0.12), {"n": 9, "missing": 1 + k.rng.randi() % 3, "collide": false})
	for i in 90:
		var x := p.rf(-92, 92); var z := p.rf(-92, 92)
		if not _open(x, z, 6.0): continue
		var g: Vector3 = k.on_ground(x, z)
		match i % 5:
			0, 1: p.rock(g, p.rf(0.7, 1.9), CAP)
			2: p.leaf_tree(g, p.rf(7, 11), Color("3f8a34"))
			3: p.hedgehog(g)
			4: for j in 4: var o := g + Vector3(p.rf(-1.5, 1.5), -0.2, p.rf(-1.5, 1.5)); var h := p.rf(0.8, 2.4); p.limb(o, o + Vector3(p.rf(-0.3, 0.3), h, p.rf(-0.3, 0.3)), 0.2, 0.12, STALK, {"sides": 5}); k.cyl(o + Vector3.UP * h, h * 0.36, 0.22, CAP, {"sides": 6, "top_radius": h * 0.22, "collide": false, "roll": p.rf(-0.25, 0.25)})
	for i in 56: var a := TAU * i / 56; var q := Parts.polar(p.rf(100, 106), a); p.rock(k.on_ground(q.x, q.z), p.rf(2, 5), Color("56604a"))
	for i in 1200:
		var x := p.rf(-96, 96); var z := p.rf(-96, 96)
		if not p.busy(x, z, 2.0): p.tuft(k.on_ground(x, z, -0.1), p.rf(0.25, 0.7), 0.07, Color("7fb544") if i % 2 else ASH_D, 2)
	var grown: Array[Vector2] = []; var goes := 0
	while grown.size() < 95 and goes < 2200: # the forest proper, thickest away from the lanes
		goes += 1; var x := p.rf(-104, 104); var z := p.rf(-104, 104)
		if Vector2(x, z).length() < 92 and not _open(x, z, 4.5) or Vector2(x, z).length() > 112: continue
		var here := Vector2(x, z); var near := false
		for o in grown + placed: if o.distance_to(here) < 5.5: near = true; break
		if near: continue
		grown.append(here); p.leaf_tree(k.on_ground(x, z), p.rf(9, 18), [Color("3f8a34"), Color("5a9e3a"), Color("2c6e38"), Color("86ad3c")][grown.size() % 4])
	for i in 520:
		var x := p.rf(-98, 98); var z := p.rf(-98, 98)
		if not p.busy(x, z, 1.5): p.fern(k.on_ground(x, z, -0.05), p.rf(0.6, 1.3), Color("4c9a3a") if i % 3 else Color("8cb84a"))
