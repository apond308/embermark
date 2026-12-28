extends RefCounted
## Archive Ring: a dead circular library station. South dock vs north dock.
## Lanes: west half-ring, the hub with its frozen garden and petrified tree, east half-ring. Upper galleries over both rings and the hub.
const Parts := preload("res://scripts/maps/kit_parts.gd")
const R_IN := 40.0
const R_OUT := 54.0
const HUB := 22.0
const STEEL := Color("a87a3c")
const PANEL := Color("8a4a2c")
const DARK := Color("3a2420")
const FLOOR := Color("b89468")
const FROST := Color("f2e2bc")
const LAMP := Color("ffd48a")
const WARN := Color("2f8a5a")
var k
var p: Parts

func build(kit) -> void:
	k = kit; p = Parts.new(kit)
	kit.env({"indoor": true, "stars": true, "fog_color": Color("1a1420"), "fog_density": 0.0025, "sun_dir": Vector3(-46, 38, 0), "sun_color": Color("ffe6b8"), "sun_energy": 1.35, "ambient": Color("b09a88"), "ambient_energy": 1.15})
	kit.ambience = "station"; kit.kill_y = -16.0; kit.bounds = AABB(Vector3(-78, -40, -78), Vector3(156, 120, 156))
	_ring(); _hub(); _spokes(); _dock(1.0); _dock(-1.0); _hull(); p.stars(900)
	var pl := MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = 190; sm.height = 380; pl.mesh = sm; pl.position = Vector3(-250, -200, -320) # ice giant below
	var m := StandardMaterial3D.new(); m.albedo_color = Color("55636f"); m.roughness = 1.0; m.disable_fog = true; m.albedo_texture = kit._noise("grit"); m.uv1_scale = Vector3(1, 4, 1); pl.material_override = m; pl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; kit.root.add_child(pl)
	kit.post("south", "Arrivals Dock", Vector3(0, 0, 65), 0); kit.post("north", "Returns Dock", Vector3(0, 0, -65), 1)
	kit.post("atrium", "The Atrium", Vector3(0, -2.4, 7.4), -1); kit.post("maps", "Cartography Hall", Vector3(47, 0, 0), -1); kit.post("records", "Hall of Records", Vector3(-47, 0, 0), -1)
	kit.post("stacks", "Cold Stacks", Parts.polar(47, -PI / 4 - 0.1), -1); kit.post("reading", "Reading Gallery", Parts.polar(47, PI * 0.75 - 0.1), -1)
	p.motes(Color("a9b6c2"), 350, Vector3(60, 5, 60), Vector3(0.1, 0.06, 0.05), 0.05, false, Vector3(0, 4, 0))

func _ring() -> void:
	p.arc(Vector3.ZERO, R_IN - 0.5, R_OUT + 0.5, 0, TAU, 0, 0, FLOOR, {"thick": 1.4, "segs": 72, "vary": 0.1})
	p.arc(Vector3.ZERO, 46.6, 47.4, 0, TAU, 0.03, 0.03, DARK, {"thick": 0.04, "segs": 72, "collide": false})
	var inner := []; var outer := []
	for i in 4: inner.append([TAU * i / 4, 6.4, 4.6])
	for s in [-1.0, 1.0]: outer.append([s * PI / 2, 8.0, 5.0])
	outer.append([PI + 0.42, 10.0, 9.0]); outer.append([0.95, 8.0, 9.0]) # hull breaches
	p.arc_wall(Vector3.ZERO, R_IN, 0, TAU, 9, 0.6, PANEL, inner, {"segs": 80, "windows": [1.2, 5.2], "glass": Color("7f97a8")}); p.arc_wall(Vector3.ZERO, R_OUT, 0, TAU, 9, 0.6, PANEL, outer, {"segs": 104, "windows": [4.6, 7.4], "glass": Color("7f97a8")})
	for i in 64: # ribs, roof and lamps
		var a := TAU * (i + 0.5) / 64
		for r in [R_IN + 0.5, R_OUT - 0.5]: k.box(Parts.polar(r, a, 4.5), Vector3(0.5, 9, 0.7), p.vary(STEEL), {"yaw": -a, "collide": false})
		if i % 2 == 0: k.box(Parts.polar(47, a, 8.8), Vector3(14, 0.5, 0.5), DARK, {"yaw": -a, "collide": false})
		if i % 8 == 3: k.box(Parts.polar(47, a, 8.3), Vector3(5, 0.14, 0.3), LAMP, {"yaw": -a, "mat": "glow", "collide": false})
		if i % 8 == 7: k.light(Parts.polar(47, a, 6.5), Color("b9cede"), 20, 3.4)
		var b := TAU * (i + 1.5) / 64
		if i % 5 != 2: # broken roof panels leave some bays open to the stars
			var q := [Parts.polar(R_IN, a, 9), Parts.polar(R_OUT, a, 9), Parts.polar(R_OUT, b, 9), Parts.polar(R_IN, b, 9)]
			p.tri(q[0], q[1], q[2], Vector3.DOWN, p.vary(DARK, 0.2)); p.tri(q[0], q[2], q[3], Vector3.DOWN, p.vary(DARK, 0.2))
	for i in 8: # bulkheads with offset doorways
		var a := PI / 8 + TAU * i / 8; var d := 4.2 if i % 2 == 0 else 9.4
		p.wall(Parts.polar(R_IN + 0.3, a), Parts.polar(R_OUT - 0.3, a), 9, 0.7, p.vary(STEEL), [[d, 4.0, 0, 3.6]] if i % 3 else [[3.6, 3.4, 0, 3.6], [9.8, 3.4, 0, 3.6]])
		k.box(Parts.polar(R_IN + 0.3 + d, a, 4.0), Vector3(1.6, 0.22, 0.9), WARN if i % 4 == 0 else LAMP, {"yaw": -a, "mat": "glow", "collide": false})
	for q in [0, 1]: # upper galleries on the outer wall of the two halls, a ramp at each end
		var m: float = PI * q; var g := 4.4
		p.arc(Vector3.ZERO, 49.6, 53.6, m - 0.13, m + 0.13, g, g, STEEL, {"thick": 0.35, "segs": 5})
		p.arc(Vector3.ZERO, 50.2, 53.6, m - 0.36, m - 0.13, 0, g, STEEL, {"thick": 0.5, "segs": 6}); p.arc(Vector3.ZERO, 50.2, 53.6, m + 0.36, m + 0.13, 0, g, STEEL, {"thick": 0.5, "segs": 6})
		for i in 5: var a: float = m - 0.12 + i * 0.06; k.cyl(Parts.polar(49.9, a, 2.1), 0.2, 4.2, DARK, {"sides": 6})
		for i in 4: var a: float = m - 0.09 + i * 0.06; k.box(Parts.polar(49.7, a, g + 0.5), Vector3(0.15, 1.0, 2.4), DARK, {"yaw": -a})
	_shelves()

func _shelf(c: Vector3, yaw: float, L: float, h: float, roll := 0.0) -> void: # record drums in a steel frame
	k.box(c + Vector3.UP * h / 2 * cos(roll), Vector3(1.0, h, L), DARK, {"yaw": yaw, "roll": roll})
	for lv in int(h / 1.1):
		var y := 0.6 + lv * 1.1 - h / 2
		for s: float in [-1.0, 1.0]:
			var n := int(L / 0.9)
			for i in n:
				if k.rng.randf() < 0.45: continue
				var l := Basis(Vector3(0, 0, 1), roll) * Vector3(s * 0.52, y, -L / 2 + (i + 0.5) * L / n); k.box(Parts.at(c + Vector3.UP * h / 2 * cos(roll), yaw, l), Vector3(0.2, 0.8, 0.6), p.vary([PANEL, STEEL, Color("59626b"), Color("6b5f58")][k.rng.randi() % 4], 0.2), {"yaw": yaw, "roll": roll, "collide": false})

func _shelves() -> void:
	for sec in 16: # rows between bulkheads; bays holding posts, gallery ramps and gates stay open
		var a := TAU * (sec + 0.5) / 16
		var clear := false
		for q in [0.0, PI / 2, PI, -PI / 2, -PI / 4 - 0.1, PI * 0.75 - 0.1]: if absf(angle_difference(a, q)) < 0.21: clear = true
		if clear:
			for q in [[-0.14, 42.6], [0.13, 51.6]]: p.crates(Parts.polar(q[1], a + q[0]), Color("5a6068"), 3, 1.15)
			continue
		for j in 3:
			var aa := a - 0.12 + j * 0.11; var r := 44.2 if (j + sec) % 2 == 0 else 50.2
			if j == 1 and sec % 3 == 0: _shelf(Parts.polar(r, aa, 0.5), -aa + 0.5, 4.0, 4.6, 1.25)
			else: _shelf(Parts.polar(r, aa), -aa + PI / 2 + p.rf(-0.1, 0.1), 4.4, 4.4)
	for i in 26:
		var a := p.rf(0, TAU); var r := p.rf(42, 52); var q := Parts.polar(r, a); var ok := true
		for t in [0.0, PI / 2, PI, -PI / 2, -PI / 4 - 0.1, PI * 0.75 - 0.1]: if absf(angle_difference(a, t)) < 0.14: ok = false
		if ok: k.box(q + Vector3.UP * 0.55, Vector3(2.4, 1.1, 0.9), p.vary(STEEL), {"yaw": p.rf(0, PI), "top": PANEL})
	for i in 90: k.box(Parts.polar(p.rf(41, 53), p.rf(0, TAU), 0.06), Vector3(p.rf(0.3, 1.1), 0.1, p.rf(0.3, 0.9)), p.vary(PANEL, 0.25), {"yaw": p.rf(0, 3), "collide": false})
	var c := Vector3(47, 0, 0) # cartography hall: broken armillary overhead
	for i in 3: p.arc_wall(c + Vector3(-1, 5.4 + i * 0.5, 0), 3.4 - i * 0.8, 0.4 * i, TAU * 0.86, 0.22, 0.2, PANEL, [], {"segs": 18, "collide": false})
	k.cyl(c + Vector3(-1, 7.6, 0), 0.15, 3.0, DARK, {"sides": 6, "collide": false})
	for s in [-1.0, 1.0]: k.box(Vector3(-47 + 5.0, 1.0, s * 4.8), Vector3(2.2, 2.0, 1.2), STEEL, {"top": PANEL}); k.box(Vector3(47 - 5.0, 0.6, s * 4.6), Vector3(3.0, 1.2, 1.6), STEEL, {"top": LAMP.darkened(0.4)})

func _hub() -> void:
	var o := Vector3.ZERO; var g := 4.7
	k.cyl(Vector3(0, -2.9, 0), 14.5, 1.0, DARK, {"sides": 28, "top": Color("7f878d")}); p.arc(o, 12.5, HUB + 1, 0, TAU, 0, 0, FLOOR, {"thick": 2.9, "segs": 40, "vary": 0.08})
	var gates := []
	for i in 4: gates.append([TAU * i / 4, 6.0, 4.0])
	p.arc_wall(o, HUB, 0, TAU, 9.5, 0.7, PANEL, gates, {"segs": 52, "windows": [5.8, 8.4], "glass": Color("7f97a8")})
	for i in 4: # four ramps down into the garden
		var a := PI / 4 + TAU * i / 4; p.incline(Parts.polar(8.6, a, -2.4), Parts.polar(12.6, a, 0), 3.4, STEEL, {"sink": 0.4})
	for i in 28: # parapet of the garden rim
		var a := TAU * (i + 0.5) / 28
		if absf(angle_difference(fposmod(a, PI / 2), PI / 4)) > 0.2 and i % 3 != 0: k.box(Parts.polar(12.9, a, 0.45), Vector3(0.5, 0.9, 2.6), STEEL, {"yaw": -a, "top": FROST})
	for s in [1.0, -1.0]: # balconies over the north and south gates
		p.arc(o, 18.2, HUB - 0.3, s * 0.42, s * 1.1, 0, g, STEEL, {"thick": 0.5, "segs": 8}); p.arc(o, 17.2, HUB - 0.3, s * 1.1, s * (PI - 1.1), g, g, STEEL, {"thick": 0.4, "segs": 9}); p.arc(o, 18.2, HUB - 0.3, s * (PI - 0.42), s * (PI - 1.1), 0, g, STEEL, {"thick": 0.5, "segs": 8})
		for i in 6: var a: float = s * (1.2 + i * 0.148); k.box(Parts.polar(17.4, a, g + 0.5), Vector3(0.2, 1.0, 1.8), DARK, {"yaw": -a})
		for i in 4: var a: float = s * (1.12 + i * 0.3); k.cyl(Parts.polar(17.7, a, 2.15), 0.25, 4.3, DARK, {"sides": 6})
	# petrified tree, grown through a dome that has mostly gone
	var bark := Color("6a4a30"); p.limb(Vector3(0, -3, -1.5), Vector3(0.6, 5, -1.8), 1.7, 1.1, bark); p.limb(Vector3(0.6, 5, -1.8), Vector3(-0.6, 13, -0.6), 1.15, 0.6, bark, {"collide": false})
	for i in 9:
		var a := TAU * i / 9 + p.rf(-0.2, 0.2); var b := Vector3(0.3, 3.5 + i * 1.0, -1.6); var e := b + Parts.polar(p.rf(6, 10), a, p.rf(2.5, 5.5)); p.limb(b, e, 0.45, 0.14, bark, {"collide": false, "sides": 5})
		for j in 3: p.rock(b.lerp(e, 0.5 + j * 0.25) + Parts.polar(p.rf(0.5, 1.6), a + p.rf(-1.2, 1.2), p.rf(0.2, 1.2)), p.rf(1.1, 1.9), Color("4f9a3c").darkened(p.rf(0.0, 0.25)), {"collide": false})
		p.limb(Vector3(0, -2.2, -1.5), Vector3(0, -2.5, -1.5) + Parts.polar(p.rf(2.5, 4.5), a), 0.5, 0.12, bark, {"collide": false, "sides": 5})
	for i in 12: # dome ribs, some snapped short
		var a := TAU * (i + 0.5) / 12; var n := 6 if i % 4 != 1 else 3
		for j in n: var t0 := PI / 2 * j / 6.0; var t1 := PI / 2 * (j + 1) / 6.0; p.beam(Parts.polar(HUB * cos(t0), a, 9.5 + 11 * sin(t0)), Parts.polar(HUB * cos(t1), a, 9.5 + 11 * sin(t1)), 0.4, STEEL, {"collide": false})
		if i % 3 == 0: p.tri(Parts.polar(HUB, a, 9.5), Parts.polar(HUB * 0.8, a, 16.1), Parts.polar(HUB, a + 0.5, 9.5), Vector3.DOWN, Color("7f97a8"), "glass")
	for q in [[5.5, -6.5], [-7, -5], [8.5, 3], [-9, 2.5], [2, -9]]: k.box(Vector3(q[0], -1.95, q[1]), Vector3(2.8, 0.9, 1.4), STEEL, {"yaw": p.rf(0, 3), "top": FROST})
	for i in 260: p.tuft(Parts.polar(p.rf(3, 12), p.rf(0, TAU), -2.42), p.rf(0.3, 0.7), 0.08, Color("5fa83e").darkened(p.rf(0, 0.3)))
	for i in 30: p.fern(Parts.polar(p.rf(4, 11.5), p.rf(0, TAU), -2.4), p.rf(0.5, 1.0), Color("3f8f3a"))
	for i in 4: k.light(Parts.polar(16, PI / 4 + TAU * i / 4, 3.6), Color("b9cede"), 17, 3.2); k.box(Parts.polar(HUB - 0.5, PI / 4 + TAU * i / 4, 3.4), Vector3(0.12, 0.25, 2.2), LAMP, {"yaw": -(PI / 4 + TAU * i / 4), "mat": "glow", "collide": false})
	for i in 8: var a := PI / 8 + TAU * i / 8; k.box(Parts.polar(15.6, a, 0.55), Vector3(1.0, 1.1, 2.6), p.vary(STEEL), {"yaw": -a, "top": PANEL})

func _spokes() -> void:
	for i in 4:
		var a := TAU * i / 4; var u := Parts.polar(1, a); var n := Vector3(-u.z, 0, u.x); var L := R_IN - HUB
		p.plank(u * (HUB - 0.3), u * (R_IN + 0.3), 8.0, FLOOR, {"thick": 1.2})
		for s: float in [-1.0, 1.0]:
			for j in 7:
				if (j + i + int(s)) % 4 == 1: continue # torn-out parapet: mind the drop
				k.box(u * (HUB + 1.6 + j * (L / 7)) + n * s * 3.8 + Vector3.UP * 0.6, Vector3(L / 7 - 0.1, 1.2, 0.35), p.vary(PANEL), {"yaw": -a})
			for j in 3: p.beam(u * (HUB + 3 + j * 6) + n * s * 4.2, u * (HUB + 3 + j * 6) + n * s * 2.2 + Vector3.UP * 5.6, 0.35, STEEL, {"collide": false})
			p.beam(u * HUB + n * s * 2.2 + Vector3.UP * 5.6, u * R_IN + n * s * 2.2 + Vector3.UP * 5.6, 0.3, STEEL, {"collide": false})
		for q in [[5.0, -1.8], [9.5, 1.7], [14.0, -1.4]]: k.box(u * (HUB + q[0]) + n * q[1] + Vector3.UP * 0.65, Vector3(1.1, 1.3, 2.6), p.vary(STEEL), {"yaw": -a, "top": PANEL})
		k.box(u * (HUB + L / 2) + Vector3.DOWN * 2.2, Vector3(L, 2.4, 3.0), DARK, {"yaw": -a, "collide": false})

func _dock(s: float) -> void:
	p.slab(-15, s * 53.2, 15, s * 75, 0, 1.4, FLOOR, {})
	for q in [[Vector3(-15, 0, s * 54.5), Vector3(-15, 0, s * 75)], [Vector3(15, 0, s * 54.5), Vector3(15, 0, s * 75)]]: p.wall(q[0], q[1], 8, 0.7, PANEL, [[6.0, 3.0, 1.2, 4.0], [14.5, 3.0, 1.2, 4.0]])
	p.wall(Vector3(-15, 0, s * 75), Vector3(15, 0, s * 75), 8, 0.7, PANEL, [[15.0, 12.0, 1.0, 6.0]]); k.box(Vector3(0, 3.5, s * 75), Vector3(12, 5, 0.1), Color("7f97a8"), {"mat": "glass"})
	for x in [-9.0, 0.0, 9.0]:
		k.box(Vector3(x, 7.8, s * 65), Vector3(0.6, 0.6, 20), DARK, {"collide": false}); k.box(Vector3(x, 7.4, s * 65), Vector3(0.3, 0.14, 6), LAMP, {"mat": "glow", "collide": false})
	k.light(Vector3(-8, 6, s * 64), Color("b9cede"), 20, 3.2); k.light(Vector3(8, 6, s * 68), Color("b9cede"), 20, 3.2)
	var sh := Vector3(-10.4 * s, 0, s * 69.5) # stripped cargo tender against the wall
	k.box(sh + Vector3.UP * 1.6, Vector3(4.2, 2.6, 7.6), DARK, {"taper": 0.8}); k.box(sh + Vector3(0, 3.1, 1.2 * s), Vector3(2.6, 0.9, 3.4), STEEL, {"taper": 0.7})
	for q in [[-2.3, 0.7], [2.3, 0.7]]: k.cyl(sh + Vector3(q[0], q[1], 0), 0.7, 5.4, STEEL, {"sides": 9, "pitch": PI / 2})
	for q in [[10.5, 71], [11, 59], [-11, 58.5]]: p.crates(Vector3(q[0] * s, 0, s * q[1]), Color("5a6068"), 4, 1.4)
	for x in [-7.0, 7.0]: p.sandbags(Vector3(x - 2, 0, s * 58.6), Vector3(x + 2, 0, s * 58.6), 3)
	k.box(Vector3(0, 6.2, s * 54.2), Vector3(7, 0.4, 0.3), WARN if s > 0 else Color("3f7f8c"), {"mat": "glow", "collide": false})

func _hull() -> void: # what you see outside the windows
	p.arc(Vector3.ZERO, 42, 52, 0, TAU, -1.4, -1.4, DARK, {"thick": 3.4, "segs": 48, "collide": false}); k.cyl(Vector3(0, -8, 0), 9, 9, DARK, {"sides": 14, "top_radius": 14, "collide": false}); k.cyl(Vector3(0, -22, 0), 1.0, 20, STEEL, {"sides": 7, "top_radius": 5, "collide": false})
	for i in 12:
		var a := TAU * (i + 0.5) / 12
		if absf(sin(a)) > 0.9: continue
		p.beam(Parts.polar(R_OUT, a, -2), Parts.polar(74, a, 3), 0.7, STEEL, {"collide": false})
		for j in 4: if (i + j) % 5 != 0: k.box(Parts.polar(62 + j * 4.2, a, 0.6 + j * 1.1), Vector3(3.8, 0.12, 9.0 - j), Color("3f4c5c"), {"yaw": -a, "roll": 0.26, "collide": false})
