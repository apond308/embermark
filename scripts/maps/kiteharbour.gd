extends RefCounted
## Kiteharbour (Aumery): shelled cliffside port in sleet. Four stepped streets, roofs level with the street above, torn cargo kites overhead.
const Lib := preload("res://scripts/maps/shared/lib_a.gd")
const WALL := [Color("f0d8a8"), Color("e8b48a"), Color("f6ead0"), Color("d98a62")]
const ROOF := Color("c2562f"); const PAVE := Color("c9ab7e"); const PAVE_D := Color("94734f"); const WOOD := Color("9a6a3e"); const WOOD_D := Color("5c3b24")
const STEEL := Color("2f8f92"); const CLIFF := Color("b5835a"); const SNOW := Color("f6ead0"); const CLOTH := [Color("e0452c"), Color("1f8fb0"), Color("f5b82e"), Color("3fa05a")]
# street levels: quay 2, market 7, high 12, crown 17. Risers sit at these z lines.
const RISERS := [30.0, 0.0, -30.0]; const LV := [2.0, 7.0, 12.0, 17.0]
const RAMPS := [[-42.0, 8.0, 48.0], [-52.0, -20.0, 30.0], [-36.0, 14.0, 52.0]]
const RAMP_L := 13.0
var kit; var l

func height(x: float, z: float) -> float:
	var h := 2.0
	for i in 3:
		var d: float = RISERS[i] - z; var near := 99.0
		for r: float in RAMPS[i]: near = minf(near, absf(x - r))
		h += 5.0 * (Lib.lin(0.0, RAMP_L, d + RAMP_L * 0.5) if near < 3.3 else Lib.lin(0.3, 1.2, d))
	if z > 57.0: h = lerpf(2.0, -5.0, Lib.lin(57.0, 58.5, z))
	var e := maxf(absf(x) - 77.0 - 1.5 * sin(z * 0.2), -z - 61.0 - 1.5 * sin(x * 0.17))
	if e > 0.0: h += Lib.lin(0.0, 6.0, e) * (22.0 + 7.0 * sin(x * 0.09 + 1.0) * cos(z * 0.08)) * (1.0 if z < 57.0 else 1.0) + minf(e, 30.0) * 0.5
	return h
func color(x: float, z: float, y: float, slope: float) -> Color:
	var n := sin(x * 0.31 + z * 0.17) * sin(z * 0.27 - x * 0.11); var m := sin(x * 1.1) * sin(z * 1.3)
	var g := PAVE.lerp(PAVE_D, clampf(0.45 + n * 0.5 + m * 0.2, 0, 1)).lerp(SNOW, clampf((sin(x * 0.13 + sin(z * 0.21) * 1.7) * 0.6 + sin(z * 0.47 + x * 0.29) * 0.35 + m * 0.25) * 0.9 - 0.25, 0, 0.5))
	if slope > 0.25: g = CLIFF.lerp(Color("868e94"), 0.5 + 0.5 * sin(y * 2.3 + x * 0.1))
	return g

func build(k) -> void:
	kit = k; l = Lib.new(k)
	kit.env({"sky_top": Color("3a9ad8"), "sky_horizon": Color("fbe3b4"), "ground": Color("b08a5a"), "fog_color": Color("f0d9b4"), "fog_density": 0.0022,
		"sun_dir": Vector3(-42, 24, 0), "sun_color": Color("ffe6b0"), "sun_energy": 1.7, "ambient": Color("a8c8d8"), "ambient_energy": 0.6, "hills": Color("9a7350"), "hill_tops": Color("c9a878")})
	kit.ambience = "wind"; kit.kill_y = -2.5
	kit.terrain(204.0, 136, height, color)
	kit.bounds = AABB(Vector3(-82, -20, -66), Vector3(164, 100, 132))
	kit.water(0.4, 620.0, Color(0.06, 0.45, 0.62, 0.92))
	kit.post("net", "Silk Loft", Vector3(-66, 7, 14), 0)
	kit.post("winch", "Winch House", Vector3(66, 12, -15), 1)
	kit.post("mast", "Kite Mast", Vector3(-5, 12, -12), -1)
	kit.post("fish", "Market Stair", Vector3(-18, 2, 44), -1)
	kit.post("dry", "Glider Yard", Vector3(36, 2, 45), -1)
	kit.post("bell", "Bell Yard", Vector3(-20, 17, -46), -1)
	kit.post("rope", "Rope Walk", Vector3(34, 17, -46), -1)
	kit.turret(Vector3(-60, 7, 24), -PI / 2, 0); kit.turret(Vector3(60, 12, -5), PI / 2, 1)
	l.keep_objectives(7.0)
	for i in 3:
		for r: float in RAMPS[i]: l.keep_seg(Vector2(r, RISERS[i] + 10), Vector2(r, RISERS[i] - 10), 4.0); _stair(r, i)
	_retaining(); _mast(); _houses(); _quay(); _crown(); _homes(); _kites(); _dressing()
	kit.set_meta("probe", [Vector3(-30, 12.05, 5), Vector3(24, 17.05, -25), Vector3(-25, 17.05, -25), Vector3(-6, 2.2, 63)])

func _stair(x: float, i: int) -> void: # tread lines and side walls on the street ramps
	var z0: float = RISERS[i] + RAMP_L * 0.5; var y0: float = LV[i]
	for j in 14:
		var t := (j + 0.5) / 14.0; kit.box(Vector3(x, y0 + 5 * t + 0.02, z0 - RAMP_L * t), Vector3(6.2, 0.1, 0.34), PAVE.lightened(0.12), {"collide": false, "pitch": atan2(5.0, RAMP_L)})
	for s: float in [-1.0, 1.0]:
		l.beam(Vector3(x + s * 3.5, y0 + 0.3, z0), Vector3(x + s * 3.5, y0 + 5.3, z0 - RAMP_L), 0.5, 1.5, l.vary(WALL[1])); kit.box(Vector3(x + s * 3.5, y0 + 0.8, z0 + 0.3), Vector3(0.8, 1.8, 0.8), WALL[3])
func _retaining() -> void: # masonry on the risers, low parapet at each street edge with gaps where roofs and ramps meet it
	for i in 3:
		var x := -78.0
		while x < 78.0:
			var w: float = l.rnd(4.5, 6.5); var m := x + w / 2; var ok := true
			for r: float in RAMPS[i]:
				if absf(m - r) < 3.6 + w / 2: ok = false
			if ok:
				kit.box(Vector3(m, LV[i] + 2.4, RISERS[i] - 0.35), Vector3(w, 5.24, 2.7), l.vary(CLIFF, 0.12), {"top": WALL[3]})
				if int(x) % 3 == 0: kit.box(Vector3(m, LV[i] + 1.6, RISERS[i] + 1.0), Vector3(0.7, 3.4, 0.7), CLIFF.darkened(0.2), {"taper": 0.7})
			x += w

## House whose flat roof is flush with the street above it (h = 5 m). Doors on the street and side alleys.
func house(x: float, i: int, w: float, d: float, v: int, breached := false) -> void:
	var c: Color = l.vary(WALL[v % 4]); var z: float = RISERS[i] + 0.9 + d / 2; var b := Vector3(x, LV[i], z)
	var sides: Array = ["wall", "door" if v % 2 else "windows", "door_windows", "windows" if v % 2 else "door"]
	l.room(b, Vector3(w, 4.6, d), 0.0, c, sides, {"roof": ROOF, "roof_t": 0.45, "eave": 0.0, "trim": WOOD_D, "floor": PAVE_D, "no_roof": breached})
	if breached:
		kit.box(b + Vector3(-w * 0.27, 4.82, 0), Vector3(w * 0.46, 0.45, d), ROOF); l.rubble(b + Vector3(w * 0.22, 0.05, 0.5), 2.0, 10, c)
		for j in 4: l.beam(b + Vector3(0, 4.7, -d / 2 + 1 + j * d / 4), b + Vector3(w * l.rnd(0.2, 0.45), 4.4 - j * 0.3, -d / 2 + 1.2 + j * d / 4), 0.18, 0.2, WOOD_D, {"collide": false})
	else:
		for g: Array in [[2, 0.0, 0.0], [1, 0.0, 0.0], [3, 0.0, 0.0]]:
			var len := w if g[0] == 2 else d; var p := Vector3(0, 0, d / 2 - 0.2) if g[0] == 2 else Vector3((w / 2 - 0.2) * (1 if g[0] == 1 else -1), 0, 0)
			if (v + int(g[0])) % 3 == 0: continue
			kit.box(b + p + Vector3(0, 5.45, 0), Vector3(len, 0.8, 0.35) if g[0] == 2 else Vector3(0.35, 0.8, len), c.darkened(0.12))
	kit.box(b + Vector3(0, 4.62, d / 2 + 0.05), Vector3(w + 0.2, 0.3, 0.3), WOOD_D, {"collide": false})
	for s: float in [-1.0, 1.0]: # shutters
		kit.box(b + Vector3(s * w * 0.33 - 1.0, 1.7, d / 2 + 0.06), Vector3(0.5, 1.3, 0.1), CLOTH[v % 4].darkened(0.3), {"collide": false}); kit.box(b + Vector3(s * w * 0.33 + 1.0, 1.7, d / 2 + 0.06), Vector3(0.5, 1.3, 0.1), CLOTH[v % 4].darkened(0.3), {"collide": false})
	if v % 3 == 0: # torn awning
		kit.box(b + Vector3(0, 3.4, d / 2 + 0.9), Vector3(4.0, 0.08, 1.9), CLOTH[v % 4], {"pitch": 0.35, "collide": false}); for s: float in [-1.8, 1.8]: kit.box(b + Vector3(s, 1.5, d / 2 + 1.7), Vector3(0.1, 3.0, 0.1), WOOD_D, {"collide": false})
	if v % 2 == 0: kit.box(b + Vector3(w * 0.3, 6.1, -d * 0.2), Vector3(1.1, 2.4, 1.1), CLIFF); kit.box(b + Vector3(w * 0.3, 7.4, -d * 0.2), Vector3(1.4, 0.25, 1.4), WOOD_D, {"collide": false})
	if v % 4 == 1: kit.box(b + Vector3(0, 4.3, 0), Vector3(0.9, 0.12, 0.3), Lib.LAMP, {"mat": "glow", "collide": false}); kit.light(b + Vector3(0, 3.6, 0), Lib.LAMP, 9, 1.4)
	l.keep(x, z, maxf(w, d) * 0.58)
func _houses() -> void:
	# [x, tier, width, depth]; gaps between them are the alleys and ramp mouths
	var v := 0
	for e: Array in [[-60, 0, 9, 8], [-30, 0, 11, 8], [-18, 0, 8, 7], [-6, 0, 9, 8], [21, 0, 9, 8], [33, 0, 9, 7], [61, 0, 10, 8],
		[-40, 1, 10, 8], [-30, 1, 7, 8], [-7, 1, 10, 9], [7, 1, 11, 8], [19, 1, 8, 8], [41, 1, 9, 9], [53, 1, 9, 8], [66, 1, 9, 8],
		[-66, 2, 10, 8], [-54, 2, 9, 7], [-46, 2, 6, 7], [-24, 2, 9, 9], [-12, 2, 8, 7], [26, 2, 9, 8], [38, 2, 9, 8]]:
		house(e[0], e[1], e[2], e[3], v, v % 7 == 4); v += 1
	# free-standing seaward block on the market street, with roof stairs, splits it into two alleys
	for e: Array in [[-28.0, 20.0, 12.0], [22.0, 20.0, 13.0], [-22.0, -10.5, 0.0]]:
		if e[2] == 0.0: continue
		var b := Vector3(e[0], 7, e[1]); var c: Color = l.vary(WALL[v % 4]); v += 1
		l.room(b, Vector3(e[2], 3.8, 6.5), 0.0, c, ["door_windows", "windows", "door_windows", "wall"], {"roof": ROOF, "roof_t": 0.4, "eave": 0.0, "trim": WOOD_D, "floor": PAVE_D}); l.parapet(b + Vector3(0, 4.2, 0), Vector2(e[2] - 0.3, 6.2), 0.0, 0.9, c, [[3, 1.4, 2.8]])
		l.steps(Vector3(b.x - e[2] / 2 - 7.2, 7, b.z - 1.4), Vector3(b.x - e[2] / 2, 11.2, b.z - 1.4), 2.5, WOOD, WOOD_D); l.keep(b.x, b.z, e[2] * 0.6); l.keep(b.x - e[2] / 2 - 4, b.z, 4)

## Landmark: the Kite Mast. A riveted lattice tower with wheel, yards and tether lines to every roof.
func _mast() -> void:
	var o := Vector3(-5, 12, -19.5)
	for s: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			l.beam(o + Vector3(s * 4.2, 0, z * 3.4), o + Vector3(s * 0.9, 38, z * 0.9), 0.7, 0.7, STEEL); kit.box(o + Vector3(s * 4.2, 0.6, z * 3.4), Vector3(1.8, 1.6, 1.8), WALL[1])
	for j in 9:
		var t := j / 9.0; var a := lerpf(4.0, 1.0, t); var b := lerpf(3.3, 1.0, t); var a1 := lerpf(4.0, 1.0, t + 0.11); var b1 := lerpf(3.3, 1.0, t + 0.11); var y := 3.6 + t * 34; var y1 := y + 3.8
		for s: float in [-1.0, 1.0]:
			l.beam(o + Vector3(-a, y, s * b), o + Vector3(a1, y1, s * b1), 0.2, 0.2, STEEL.darkened(0.2), {"collide": false}); l.beam(o + Vector3(s * a, y, -b), o + Vector3(s * a1, y1, b1), 0.2, 0.2, STEEL.darkened(0.2), {"collide": false}); l.beam(o + Vector3(-a, y, s * b), o + Vector3(a, y, s * b), 0.24, 0.24, STEEL, {"collide": false})
	kit.cyl(o + Vector3(0, 39, 0), 2.6, 0.6, WOOD_D, {"sides": 12}); kit.cyl(o + Vector3(0, 41, 0), 0.35, 7, STEEL, {"sides": 6}); kit.box(o + Vector3(0, 44.8, 0), Vector3(0.5, 0.5, 0.5), Color("ff5236"), {"mat": "glow", "collide": false})
	for i in 6: # wind yards with rags
		var a := TAU * i / 6 + 0.2; var d := Vector3(cos(a), 0, sin(a)); l.beam(o + Vector3(0, 36, 0) + d, o + Vector3(0, 37.5, 0) + d * 11, 0.3, 0.3, WOOD_D, {"collide": false}); kit.box(o + Vector3(0, 34.8, 0) + d * 8, Vector3(0.08, 4.0, 4.4), CLOTH[i % 4], {"yaw": -a + PI / 2, "roll": l.rnd(-0.2, 0.2), "taper": 0.6, "collide": false})
	kit.cyl(o + Vector3(0, 1.7, 0), 1.8, 3.0, STEEL.darkened(0.15), {"sides": 12, "roll": PI / 2}); for s: float in [-1.0, 1.0]: kit.cyl(o + Vector3(s * 1.7, 1.9, 0), 2.3, 0.3, STEEL, {"sides": 14, "roll": PI / 2, "collide": false})
	l.keep(o.x, o.z, 7); kit.light(o + Vector3(0, 6, 6), Lib.LAMP, 16, 1.6)
	for p: Vector3 in [Vector3(-15, 12, -8), Vector3(5, 12, -8)]: l.sandbags(p, 0.3 * signf(p.x), 4.6)

func kite(p: Vector3, yaw: float, s: float, c: Color, tether: Vector3, cargo: bool) -> void: # triple-vane cargo kite, torn
	var b := Basis.from_euler(Vector3(0.45, yaw, l.rnd(-0.25, 0.25))); var e := b.get_euler(); var o := {"pitch": e.x, "yaw": e.y, "roll": e.z, "collide": false}
	kit.box(p, Vector3(5.6, 0.07, 1.9) * s, c, o); kit.box(p + b * Vector3(1.5, 0, 2.7) * s, Vector3(2.4, 0.07, 1.5) * s, c.darkened(0.12), o); kit.box(p + b * Vector3(-1.9, 0, 2.7) * s, Vector3(1.4, 0.07, 1.5) * s, c.darkened(0.2), o)
	for x: float in [-1.0, 0.0, 1.0]: kit.box(p + b * Vector3(x * 1.9, 0.9, 0) * s, Vector3(0.06, 1.8, 1.7) * s, c.lightened(0.1), o); l.beam(p + b * Vector3(x * 1.9, 0, -1.0) * s, p + b * Vector3(x * 1.4, 0, 3.4) * s, 0.12, 0.12, WOOD_D, {"collide": false})
	l.rope(p, tether, 3.0, 7, 0.07, WOOD_D)
	for j in 4: kit.box(p + b * Vector3(-0.3 * j, -0.3 * j, 4.2 + j * 1.1) * s, Vector3(0.5, 0.05, 0.7) * s, CLOTH[j % 4], o)
	if cargo: l.beam(p, p - Vector3(0, 4.6, 0), 0.07, 0.07, WOOD_D, {"collide": false}); kit.box(p - Vector3(0, 5.4, 0), Vector3(1.7, 1.5, 1.7), WOOD, {"yaw": yaw, "collide": false})
func _kites() -> void:
	var top := Vector3(-5, 50, -19.5)
	for i in 15:
		var a: float = TAU * i / 15 + l.rnd(-0.15, 0.15); var r: float = l.rnd(20, 58); var p := Vector3(3 + cos(a) * r * 1.15, l.rnd(31, 52), -10 + sin(a) * r * 0.85)
		kite(p, l.rnd(-0.5, 0.5), l.rnd(0.9, 1.6), CLOTH[i % 4], top if i % 2 else Vector3(clampf(p.x * 1.1, -74, 74), height(clampf(p.x * 1.1, -74, 74), clampf(p.z + 12, -56, 54)) + 1, clampf(p.z + 12, -56, 54)), i % 3 == 0)
	# two crashed kites draped over streets
	kite(Vector3(-47, 9.6, 12), 0.6, 1.2, CLOTH[0], Vector3(-42, 12, -4), false); kite(Vector3(50, 4.2, 52), 2.4, 1.3, CLOTH[2], Vector3(44, 5, 58), false)
	for e: Array in [[Vector3(-34, 12.8, 9), Vector3(-26, 12, 20)], [Vector3(12, 12.6, 9), Vector3(20, 12, 20)], [Vector3(-50, 17.6, -22), Vector3(-44, 12.6, 1)], [Vector3(28, 17.6, -22), Vector3(40, 12.6, 1)], [Vector3(-60, 7.4, 38), Vector3(-34, 7.4, 38)]]:
		l.rope(e[0], e[1], 0.9, 6, 0.08, WOOD_D)
		for j in 5: var t := (j + 0.7) / 6.0; kit.box((e[0] as Vector3).lerp(e[1], t) - Vector3(0, 1.1 + 3.6 * t * (1 - t) * 0.9, 0), Vector3(0.9, 0.9, 0.05), CLOTH[j % 4], {"collide": false, "yaw": 0.4 * j})

func _quay() -> void:
	for i in 26: # quay wall, bollards
		var x := -75.0 + i * 6.0; kit.box(Vector3(x, -0.6, 57.6), Vector3(5.9, 5.3, 1.4), l.vary(CLIFF), {"top": WALL[1]})
		if i % 3 == 1: kit.cyl(Vector3(x, 2.5, 56.6), 0.35, 1.1, STEEL, {"sides": 8, "top_radius": 0.45})
	for x: float in [-50.0, -6.0, 62.0]: # timber jetties
		l.slab(Vector3(x, 2.06, 57), Vector3(x, 2.06, 69), 4.0, 0.4, WOOD)
		for j in 4:
			for s: float in [-1.7, 1.7]: kit.cyl(Vector3(x + s, 0, 59.5 + j * 3), 0.28, 6.2, WOOD_D, {"sides": 6})
	# moored and sunk boats
	for e: Array in [[Vector3(-41, 0.9, 65), 0.1, 0.05], [Vector3(6, 0.2, 66), -0.2, 0.35], [Vector3(-66, 0.8, 66), 0.3, -0.1], [Vector3(24, -0.4, 72), 1.1, 0.5]]:
		var p: Vector3 = e[0]; var y: float = e[1]; var r: float = e[2]
		for j in 5: var w := 4.2 * sqrt(1.0 - pow(absf(j - 1.6) / 3.9, 2.0)); kit.box(Lib.loc(p, y, Vector3(0, 0.1 * j, -j * 2.3 + 4)), Vector3(w, 2.0, 2.4), l.vary(STEEL if p.x < 0 else Color("6e5c52"), 0.1), {"yaw": y, "roll": r, "top": WOOD})
		kit.box(Lib.loc(p, y, Vector3(0, 2.2, 2.2)), Vector3(2.4, 2.4, 2.8), WALL[1], {"yaw": y, "roll": r}); l.beam(Lib.loc(p, y, Vector3(0, 1, -1)), Lib.loc(p, y, Vector3(sin(-r) * 8, 9, -1)), 0.22, 0.22, WOOD_D, {"collide": false})
	# drydock: hull ribs on stocks
	for i in 7:
		var x := 25.0 + i * 3.4; var w := 2.7 - absf(i - 3.0) * 0.35
		if i in [2, 3, 4]: continue
		for s: float in [-1.0, 1.0]: l.beam(Vector3(x, 2.2, 52.5 + s * 0.4), Vector3(x, 4.6, 52.5 + s * w), 0.35, 0.35, WOOD, {"collide": i % 2 == 0}); l.beam(Vector3(x, 4.6, 52.5 + s * w), Vector3(x, 7.2, 52.5 + s * w * 1.05), 0.3, 0.3, WOOD, {"collide": false})
	l.beam(Vector3(24, 2.5, 52.5), Vector3(47, 2.5, 52.5), 0.6, 0.6, WOOD_D)
	# quay crane
	var c := Vector3(-34, 2, 53)
	for s: float in [-1.0, 1.0]: l.beam(c + Vector3(s * 2.4, 0, -1.5), c + Vector3(s * 0.7, 12, 0), 0.5, 0.5, STEEL); l.beam(c + Vector3(s * 2.4, 0, 1.8), c + Vector3(s * 0.7, 12, 0), 0.5, 0.5, STEEL)
	kit.box(c + Vector3(0, 12.8, 0), Vector3(2.6, 2, 3), Color("80604f")); l.beam(c + Vector3(0, 13, 0), c + Vector3(5, 20, 12), 0.6, 0.6, STEEL, {"collide": false}); l.beam(c + Vector3(5, 20, 12), c + Vector3(5, 5, 12), 0.08, 0.08, WOOD_D, {"collide": false}); l.keep(c.x, c.z, 4.5)
	for i in 7: # fish racks and tubs
		var p := Vector3(-30 + i * 4.0, 2, 51.5 if i % 2 else 37.5)
		if l.clear(p.x, p.z, 1.0): kit.box(p + Vector3(0, 0.55, 0), Vector3(2.6, 1.1, 1.5), WOOD, {"top": SNOW}); l.keep(p.x, p.z, 2)

func _crown() -> void:
	# Bell Yard: broken bell frame and shelled chapel shell
	var c := Vector3(-20, 17, -46)
	l.room(c + Vector3(-14, 0, -3), Vector3(9, 7, 12), 0.0, WALL[0], ["windows", [[0.0, 3.4, 0.0, 4.2]], "door", "wall"], {"no_roof": true, "floor": PAVE_D, "trim": WOOD_D}); l.keep(c.x - 14, c.z - 3, 8)
	for i in 4: l.beam(c + Vector3(-18, 7, -8 + i * 3.2), c + Vector3(-14 + (i % 2) * 3.0, 10.0 - (i % 2) * 1.8, -8 + i * 3.2), 0.3, 0.3, WOOD_D, {"collide": false})
	l.rubble(c + Vector3(-13, 0, -2), 3.0, 13, WALL[0])
	for s: float in [-1.0, 1.0]: l.beam(c + Vector3(s * 3, 0, -10), c + Vector3(s * 1.4, 9, -10), 0.6, 0.6, WOOD_D)
	kit.box(c + Vector3(0, 9.2, -10), Vector3(5, 0.7, 0.8), WOOD_D); kit.cyl(c + Vector3(0, 6.9, -10), 1.5, 2.4, Color("70887e"), {"sides": 14, "top_radius": 0.8}); l.keep(c.x, c.z - 10, 4)
	# Rope Walk: long open shed of twisting frames
	for i in 7:
		for z: float in [-56.0, -51.5]: kit.box(Vector3(20 + i * 5.5, 19, z), Vector3(0.4, 4, 0.4), WOOD_D)
	kit.box(Vector3(30, 21.2, -53.8), Vector3(25, 0.3, 6.4), ROOF); kit.box(Vector3(51, 20.4, -53.8), Vector3(9, 0.3, 6.4), ROOF, {"roll": -0.25, "collide": false})
	for j in 4: l.rope(Vector3(20, 18.2 + j * 0.25, -54.6 + j * 0.5), Vector3(53, 18.2 + j * 0.25, -54.6 + j * 0.5), 0.5, 6, 0.12, Color("a59c86"))
	l.keep_seg(Vector2(20, -54), Vector2(54, -54), 3.5); l.sandbags(Vector3(26, 17, -39.5), 0.1, 5); l.sandbags(Vector3(-12, 17, -39), -0.2, 5)
	# crown-street row against the cliff
	for x: float in [-66.0, -50.0, 2.0, 66.0]: l.room(Vector3(x, 17, -55), Vector3(9, 4.2, 8), 0.0, l.vary(WALL[int(absf(x)) % 4]), ["wall", "door", "door_windows", "windows"], {"roof": ROOF, "eave": 0.4, "trim": WOOD_D, "floor": PAVE_D}); l.keep(x, -55, 6.5)

func _homes() -> void:
	# Net Loft (west, market street) and Winch House (east, high street)
	l.room(Vector3(-73, 7, 5.5), Vector3(7, 4.6, 8), 0.0, WALL[2], ["wall", "door", "door", "wall"], {"roof": ROOF, "roof_t": 0.45, "eave": 0.0, "trim": WOOD_D, "floor": PAVE_D}); l.keep(-73, 5.5, 5)
	for i in 4: # nets
		kit.box(Vector3(-75.5, 9, 13 + i * 2.6), Vector3(0.2, 4, 0.2), WOOD_D); kit.box(Vector3(-75.3, 9.2, 14.2 + i * 2.6), Vector3(0.05, 2.8, 2.4), Color("5f6a6a"), {"collide": false})
	l.sandbags(Vector3(-57.5, 7, 13), PI / 2, 5.5); l.sandbags(Vector3(-60, 7, 21.5), 0.5, 4.6); l.lamp(Vector3(-70, 7, 20.5), 4.6, Lib.LAMP, true); l.crates(Vector3(-72.5, 7, 24.5), 4, WOOD, WOOD_D, 1.2)
	l.room(Vector3(73, 12, -24.8), Vector3(7, 4.6, 8), 0.0, WALL[1], ["wall", "wall", "door", "door"], {"roof": ROOF, "roof_t": 0.45, "eave": 0.0, "trim": WOOD_D, "floor": PAVE_D}); l.keep(73, -24.8, 5)
	kit.cyl(Vector3(74, 13.4, -7), 1.5, 3.4, STEEL, {"sides": 12, "roll": PI / 2}); for s: float in [-1.0, 1.0]: kit.cyl(Vector3(74 + s * 1.9, 13.6, -7), 2.1, 0.3, STEEL.darkened(0.2), {"sides": 14, "roll": PI / 2, "collide": false})
	l.sandbags(Vector3(57.5, 12, -14), PI / 2, 5.5); l.sandbags(Vector3(60, 12, -22), -0.5, 4.6); l.lamp(Vector3(70, 12, -20), 4.6, Lib.LAMP, true); l.crates(Vector3(68, 12, -5.5), 4, WOOD, WOOD_D, 1.2)
	l.keep(-57.5, 13, 3); l.keep(57.5, -14, 3); l.keep(74, -7, 3); l.keep(68, -5, 3)

func _dressing() -> void:
	for p: Vector3 in [Vector3(-26, 5.5, 34), Vector3(44, 14, -10), Vector3(-58, 19, -45)]: l.smoke(p, 34, 1.4)
	l.fire(Vector3(-26, 2.1, 34), 0.8); l.fire(Vector3(-58, 17, -47), 0.9)
	for i in 120:
		var x: float = l.rnd(-74, 74); var z: float = l.rnd(-58, 55); var g := height(x, z)
		if not l.clear(x, z, 2.2) or absf(height(x, z + 2.5) - g) > 0.3 or absf(height(x, z - 2.5) - g) > 0.3: continue
		var p := Vector3(x, g, z)
		match i % 6:
			0: l.crates(p, 3, WOOD, WOOD_D, 1.15)
			1: l.sandbags(p, l.rnd(-0.3, 0.3) + (PI / 2 if i % 4 == 1 else 0.0), 4.2)
			2: l.rubble(p, 1.8, 9, WALL[i % 4])
			3: l.barrels(p, 3, STEEL, WOOD_D)
			4: # handcart
				var y: float = l.rnd(0, TAU); kit.box(p + Vector3(0, 0.9, 0), Vector3(1.5, 0.8, 2.6), WOOD, {"yaw": y}); for s: float in [-0.85, 0.85]: kit.cyl(Lib.loc(p, y, Vector3(s, 0.55, 0.2)), 0.6, 0.14, WOOD_D, {"yaw": y, "roll": PI / 2, "sides": 10, "collide": false})
			5: l.hedgehog(p, 0.95)
		l.keep(x, z, 2.6)
	for i in 14: # street lamps
		var x := -70.0 + i * 10.8; var z: float = [36.5, 11.5, -19.5, -39.0][i % 4]
		if l.clear(x, z, 0.4): l.lamp(kit.on_ground(x, z), 4.4, Lib.LAMP, i % 2 == 0)
	for i in 9: # sea stacks and breakwater
		kit.cyl(Vector3(-86 + i * 21, 2, 92 + 9 * sin(i * 2.0)), l.rnd(3, 6), l.rnd(8, 24), l.vary(CLIFF), {"sides": 7, "top_radius": l.rnd(1.5, 3), "collide": false})
