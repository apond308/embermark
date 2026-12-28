extends RefCounted
## The Frostworks: ice quarry. South haul depot vs north boiler yard.
## Lanes: crane terrace (west, +5), the stepped pit under the hanging block (middle, -10), steam tunnels in the ice ridge (east).
const Parts := preload("res://scripts/maps/kit_parts.gd")
const ICE := Color("5cc0f0")
const ICE_D := Color("1f78c0")
const SNOW := Color("f2faff")
const ROCK := Color("3a4a6a")
const STEEL := Color("d0602c")
const DARK := Color("26304a")
const CONC := Color("8aa0b8")
var k
var p: Parts

func _h(x: float, z: float) -> float:
	var n: float = p.noise.get_noise_2d(x, z)
	var j := floorf(p.noise.get_noise_2d(roundf(x / 9.0) * 40.0, roundf(z / 9.0) * 40.0) * 5.0) # saw-cut stagger in the pit walls
	var h := 0.4 + n * 1.6
	var d := maxf(absf(x) - 46.0, absf(z) - 40.0) + j
	h = lerpf(h, -5.0, smoothstep(0.6, -0.8, d)); h = lerpf(h, -10.0, smoothstep(-13.4, -14.8, d))
	h += 5.0 * smoothstep(-58.0, -62.0, x) * smoothstep(-46.0, -40.0, z) * smoothstep(48.0, 42.0, z)
	var e := maxf(absf(x), absf(z)) + p.noise.get_noise_2d(x * 1.3 + 50, z * 1.3) * 10.0 - 107.0
	if e > 0.0: h += minf(e * 2.4, 34.0) + p.noise.get_noise_2d(x * 4.0, z * 4.0) * minf(e, 5.0)
	return h

func _c(x: float, z: float, y: float, slope: float) -> Color:
	var n: float = p.noise.get_noise_2d(x * 2.0, z * 2.0)
	var c := SNOW.lerp(Color("9aa6af"), clampf(0.35 + n, 0, 1))
	if y < -8.0: c = Color("8397a5").lerp(Color("a9bac6"), clampf(0.5 + n, 0, 1))
	if p.road_d(x, z) < 3.8: c = c.lerp(Color("5a5f64"), 0.7)
	if slope > 0.2: c = (ICE.lerp(ICE_D, 0.5 + 0.5 * sin(y * 2.2)) if maxf(absf(x), absf(z)) < 62.0 else ROCK.lerp(ICE_D, clampf(0.4 + n, 0, 1)))
	return c

func build(kit) -> void:
	k = kit; p = Parts.new(kit)
	kit.env({"sky_top": Color("1f74d0"), "sky_horizon": Color("d2f0ff"), "fog_color": Color("c0e4f8"), "fog_density": 0.0013, "sun_dir": Vector3(-34, -52, 0), "sun_color": Color("fffaf0"), "sun_energy": 1.55, "ambient": Color("8abcf0"), "ambient_energy": 0.6, "hills": Color("3f6fa0"), "hill_tops": Color("f4fbff")})
	kit.ambience = "wind"; kit.kill_y = -26.0
	p.road(Vector3(14, 0.5, 72), Vector3(14, -10, 24), 4.6, 2.5); p.road(Vector3(-14, 0.5, -72), Vector3(-14, -10, -24), 4.6, 2.5)
	p.road(Vector3(-60, 0.4, 24), Vector3(-34, -5, 24), 3.8, 2.0); p.road(Vector3(60, 0.4, -24), Vector3(34, -5, -24), 3.8, 2.0)
	p.road(Vector3(-39, -5, -14), Vector3(-20, -10, -14), 3.4, 2.0); p.road(Vector3(39, -5, 14), Vector3(20, -10, 14), 3.4, 2.0)
	p.road(Vector3(-54, 0.5, 62), Vector3(-74, 5.5, 34), 3.8, 4.0); p.road(Vector3(-54, 0.5, -62), Vector3(-74, 5.5, -34), 3.8, 4.0)
	p.road(Vector3(0, 0.5, 80), Vector3(66, 0.5, 58), 4.0); p.road(Vector3(66, 0.5, 58), Vector3(72, 0.5, 30), 4.0); p.road(Vector3(0, 0.5, -80), Vector3(66, 0.5, -58), 4.0); p.road(Vector3(66, 0.5, -58), Vector3(72, 0.5, -30), 4.0)
	p.road(Vector3(0, 0.5, 80), Vector3(-54, 0.5, 62), 4.0); p.road(Vector3(0, 0.5, -80), Vector3(-54, 0.5, -62), 4.0)
	p.pad(0, 90, 18, 0.5, 5); p.pad(0, -90, 18, 0.5, 5); p.pad(0, 0, 10, -10.0, 5); p.pad(-76, 4, 11, 5.4, 4); p.pad(74, 0, 22, 0.5, 4); p.pad(40, 58, 9, 0.5, 5); p.pad(-38, -58, 9, 0.5, 5)
	for i in 20:
		var x := p.rf(-88, 88); var z := p.rf(-88, 88)
		if maxf(absf(x) - 50, absf(z) - 44) > 5.0 and not p.busy(x, z, 12.0): var r := p.rf(2.4, 4.6); p.crater(x, z, r, r * 0.3)
	p.terrain(248.0, 156, _h, _c)
	kit.bounds = AABB(Vector3(-113, -40, -113), Vector3(226, 160, 226))
	p.backdrop(120.0, 320.0, 3, 56, func(a, t): return -3.0 + sin(a * 9.0) * 3.0 * t, Color("8a96a0"), Color("aab5bd"))
	_gantry(); _pit(); _ridge(); _terrace(); _homes(); _mid(); _scatter()
	kit.post("depot", "Haul Depot", k.on_ground(0, 90), 0); kit.post("boilers", "Boiler Yard", k.on_ground(0, -90), 1); kit.post("cut", "The Cut", k.on_ground(0, 0), -1)
	kit.post("crane", "Crane Terrace", k.on_ground(-76, 4), -1); kit.post("steam", "Steam Works", k.on_ground(74, 0), -1); kit.post("weigh", "Weighbridge", k.on_ground(40, 58), -1); kit.post("blast", "Blast Shed", k.on_ground(-38, -58), -1)
	for s: float in [1.0, -1.0]:
		var t := 0 if s > 0 else 1; var yw := 0.0 if s > 0 else PI
		kit.vehicle_pad("scout", k.on_ground(11 * s, 82 * s), yw, t); kit.vehicle_pad("heavy", k.on_ground(-10 * s, 81 * s), yw, t); kit.vehicle_pad("flyer", k.on_ground(14 * s, 95 * s), yw, t)
	kit.vehicle_pad("scout", k.on_ground(-82, -4), 0.0, -1); kit.turret(k.on_ground(-66, 12), -1.5); kit.turret(k.on_ground(9, -5), 0.8)
	p.motes(Color("dbe3e9"), 1300, Vector3(95, 16, 95), Vector3(1.4, -1.3, 0.5), 0.09, false, Vector3(0, 8, 0))

func _block(c: Vector3, s: Vector3, yaw := 0.0) -> void: # sawn ice block, banded, snow on top
	k.box(c + Vector3.UP * s.y / 2, s, p.vary(ICE, 0.14), {"yaw": yaw, "top": SNOW})
	k.box(c + Vector3.UP * s.y * 0.55, Vector3(s.x + 0.06, s.y * 0.12, s.z + 0.06), ICE_D, {"yaw": yaw, "collide": false})

func _gantry() -> void: # landmark: crane bridge across the pit with an uncut block still hanging
	for x: float in [-52.0, 52.0]:
		for z: float in [-7.0, 7.0]:
			var g: Vector3 = k.on_ground(x, z); k.box(g + Vector3.UP * 0.6, Vector3(3.4, 2.6, 3.4), CONC); p.beam(g + Vector3.UP * 1.5, Vector3(x * 0.98, 27, z * 0.5), 1.3, STEEL)
		for y in [8.0, 15.0, 22.0]: p.beam(Vector3(x * 0.99, y, -5.4 + y * 0.08), Vector3(x * 0.99, y, 5.4 - y * 0.08), 0.6, STEEL, {"collide": false}); p.beam(Vector3(x * 0.99, y, -5.4 + y * 0.08), Vector3(x * 0.99, y + 6, 4.6 - y * 0.08), 0.35, DARK, {"collide": false})
	for z: float in [-3.4, 3.4]:
		k.box(Vector3(0, 28, z), Vector3(116, 1.6, 0.9), STEEL); k.box(Vector3(0, 32, z), Vector3(108, 0.7, 0.7), STEEL, {"collide": false})
		for i in 18: p.beam(Vector3(-54 + i * 6, 28.6, z), Vector3(-51 + i * 6, 32, z), 0.35, DARK, {"collide": false}); p.beam(Vector3(-51 + i * 6, 32, z), Vector3(-48 + i * 6, 28.6, z), 0.35, DARK, {"collide": false})
	k.box(Vector3(3, 30, 0), Vector3(9, 3.0, 8.4), DARK); k.box(Vector3(-34, 25.5, 0), Vector3(5, 4, 4.6), CONC, {"top": SNOW}); k.box(Vector3(-34, 25.7, 2.4), Vector3(3.4, 1.2, 0.1), Color("a5622c"), {"mat": "glow", "collide": false})
	k.box(Vector3(3, 6.5, 0), Vector3(15, 11, 12), ICE, {"yaw": 0.16, "roll": 0.05, "top": SNOW})
	for y in [2.5, 5.5, 8.5]: k.box(Vector3(3, y, 0), Vector3(15.1, 0.5, 12.1), ICE_D, {"yaw": 0.16, "roll": 0.05, "collide": false})
	for q in [[-3, -4], [9, -4], [-3, 4], [9, 4]]: p.beam(Vector3(q[0], 12, q[1]), Vector3(3 + (q[0] - 3) * 0.4, 29, q[1] * 0.6), 0.22, DARK, {"collide": false})
	for i in 9: k.cyl(Vector3(-3.5 + i * 1.6, 0.4 - (i % 3) * 0.3, p.rf(-4, 4)), 0.04, 1.8 + (i % 3), SNOW, {"sides": 5, "top_radius": 0.3, "collide": false})

func _pit() -> void:
	for i in 34: # cut blocks: loose cover on the floor and benches
		var x := p.rf(-42, 42); var z := p.rf(-36, 36); var y: float = k.height(x, z)
		if p.busy(x, z, 7.0) or (absf(x) < 19 and absf(z) < 24) or absf(k.height(x + 2, z) - y) > 0.8 or absf(k.height(x, z + 2) - y) > 0.8: continue
		var s := Vector3(p.rf(1.8, 3.8), p.rf(1.1, 3.2), p.rf(1.6, 3.0)); var yw := p.rf(-0.3, 0.3); _block(Vector3(x, y - 0.2, z), s, yw)
		if i % 3 == 0 and s.y > 1.6: _block(Vector3(x + 0.3, y + s.y - 0.2, z), s * 0.6, yw + 0.4)
	for q in [[-24, 20], [24, -20], [-26, -4], [27, 3], [6, 21], [-6, -21]]: _block(k.on_ground(q[0], q[1], -0.2), Vector3(4.6, 3.6, 3.4), 0.1)
	for s in [1.0, -1.0]: # saw sledges and floodlights
		p.wreck(k.on_ground(-24 * s, 9 * s), 0.7 * s, 1.1, s > 0); p.lamp(k.on_ground(22 * s, -9 * s), 5.5, STEEL, Color("8fa6b4"), 18, 2.6); p.sandbags(k.on_ground(-4 * s, 14 * s), k.on_ground(1 * s, 14 * s)); p.crates(k.on_ground(-12 * s, -9 * s), DARK.lightened(0.15), 4)
	for i in 10: p.rock(k.on_ground(-29 + p.rf(-1, 1), -20 + i * 4.2), p.rf(0.5, 1.2), ICE)

func _ridge() -> void: # ice ridge with machine-cut tunnels: a spine along z, two cross cuts, a boiler chamber in the middle
	var c := Vector3(74, 0.5, 0); var H := 6.4
	var blocks := [[-13, -34, -4, -20], [4, -34, 13, -20], [-13, -14.5, -10.4, -4.0], [10.4, -14.5, 13, -4.0], [-13, 4.0, -10.4, 14.5], [10.4, 4.0, 13, 14.5], [-13, 20, -4, 34], [4, 20, 13, 34]]
	for b in blocks: # stacked courses
		var y := 0.0
		for h in [2.2, 2.2, 2.0]: p.slab(c.x + b[0] + p.rf(-0.12, 0.12), c.z + b[1], c.x + b[2], c.z + b[3], c.y + y + h, h, p.vary(ICE, 0.1), {}); y += h
	for z: float in [-17.25, 17.25]: # cross-cut lintels
		p.slab(c.x - 13, z - 2.75, c.x - 4, z + 2.75, c.y + H, 2.0, ICE_D); p.slab(c.x + 4, z - 2.75, c.x + 13, z + 2.75, c.y + H, 2.0, ICE_D)
	p.slab(c.x - 4, -34, c.x + 4, 34, c.y + H + 0.02, 1.8, p.vary(ICE_D), {"top": SNOW}); p.slab(c.x - 13, -14.5, c.x - 4, 14.5, c.y + H, 1.6, ICE_D, {"top": SNOW}); p.slab(c.x + 4, -14.5, c.x + 13, 14.5, c.y + H, 1.6, ICE_D, {"top": SNOW})
	for s: float in [-1.0, 1.0]:
		p.incline(Vector3(c.x + 8.5 * s, c.y, 46 * s), Vector3(c.x + 8.5 * s, c.y + H, 34 * s), 5.0, ICE, {"top": SNOW}) # up onto the ridge
		for x in [-4.6, 4.6]: p.limb(Vector3(c.x + x * 0.76, c.y + 3.9, 33 * s), Vector3(c.x + x * 0.76, c.y + 3.9, 6 * s), 0.32, 0.32, STEEL, {"collide": false})
		for z in [10.0, 26.0]: k.box(Vector3(c.x, c.y + 4.45, z * s), Vector3(1.4, 0.16, 0.3), Color("a5622c"), {"mat": "glow", "collide": false}); k.light(Vector3(c.x, c.y + 3.8, z * s), Color("ffb070"), 13, 1.8)
		k.cyl(Vector3(c.x + 7.6 * s, c.y + 1.9, -8.8 * s), 1.6, 3.8, STEEL, {"sides": 12}); k.box(Vector3(c.x + 7.6 * s, c.y + 1.5, -7.1 * s), Vector3(0.8, 0.5, 0.2), Color("d8541c"), {"mat": "glow", "collide": false}) # boilers
		k.box(Vector3(c.x - 7.4 * s, c.y + 0.6, -8.6 * s), Vector3(2.6, 1.3, 1.6), CONC); p.crates(Vector3(c.x - 8.2 * s, c.y, 8.8 * s), DARK.lightened(0.15), 3)
		k.cyl(Vector3(c.x + 9 * s, c.y + H + 3, -9 * s), 0.9, 6, STEEL, {"sides": 10}); p.smoke(Vector3(c.x + 9 * s, c.y + H + 6, -9 * s), 26, 2.6, Color(0.62, 0.68, 0.73, 0.34))
		_block(Vector3(c.x - 6 * s, c.y + H, 22 * s), Vector3(3.4, 1.4, 1.6)); _block(Vector3(c.x + 1.5 * s, c.y + H, 9 * s), Vector3(1.6, 1.4, 3.4)); _block(Vector3(c.x - 8 * s, c.y + H, -3 * s), Vector3(3.0, 1.4, 1.4))
		p.crates(Vector3(c.x - 2.7, c.y, 24 * s), DARK.lightened(0.15), 2, 1.1)

func _terrace() -> void:
	var c: Vector3 = k.on_ground(-76, 4) # ruined tower crane and winch house
	p.house(c + Vector3(-6, 0.05, -20), Vector3(9, 4.2, 8), 0.1, CONC, {"doors": "se", "t": 0.6, "roof_col": SNOW, "trim": STEEL}); k.light(c + Vector3(-6, 3.2, -20), Color("ffb070"), 9, 1.4)
	var b := c + Vector3(-9, 0, 13); k.box(b + Vector3.UP * 0.6, Vector3(5, 1.8, 5), CONC, {"top": SNOW})
	for q in [[-1, -1], [1, -1], [-1, 1], [1, 1]]: p.beam(b + Vector3(q[0] * 1.5, 1, q[1] * 1.5), b + Vector3(q[0] * 1.2, 24, q[1] * 1.2), 0.4, STEEL)
	for i in 7: p.beam(b + Vector3(-1.4, 2 + i * 3.1, -1.4), b + Vector3(1.4, 5 + i * 3.1, -1.4), 0.2, DARK, {"collide": false}); p.beam(b + Vector3(1.4, 2 + i * 3.1, 1.4), b + Vector3(-1.4, 5 + i * 3.1, 1.4), 0.2, DARK, {"collide": false})
	p.beam(b + Vector3(-9, 24, 3), b + Vector3(26, 27, -9), 1.0, STEEL, {"collide": false}); p.beam(b + Vector3(0, 30, 0), b + Vector3(22, 27, -8), 0.18, DARK, {"collide": false}); p.beam(b + Vector3(0, 24, 0), b + Vector3(0, 30, 0), 0.5, STEEL, {"collide": false}); k.box(b + Vector3(-8, 23, 3), Vector3(3.4, 3, 2.6), CONC, {"collide": false})
	p.beam(b + Vector3(24, 26.6, -8.4), b + Vector3(24, 11, -8.4), 0.14, DARK, {"collide": false}); k.box(b + Vector3(24, 9.6, -8.4), Vector3(3, 2.6, 3), ICE, {"yaw": 0.5})
	for i in 7: # breastwork on the pit side, gaps for firing and leaving
		if i != 3: p.sandbags(k.on_ground(-63.5, -28 + i * 8.6), k.on_ground(-63.5, -23 + i * 8.6), 3)
	for q in [[-70, 24], [-84, 22], [-68, -8], [-80, -30], [-88, 2]]: _block(k.on_ground(q[0], q[1], -0.2), Vector3(3.6, 1.7, 1.8), p.rf(0, 3))

func _homes() -> void:
	for s: float in [1.0, -1.0]:
		var c: Vector3 = k.on_ground(0, 90 * s)
		if s > 0: # haul depot: sheds and a dead crawler
			p.house(c + Vector3(-22, 0.05, 3), Vector3(12, 5.6, 16), 0.0, CONC, {"doors": "ne", "door_w": 4.0, "t": 0.5, "roof": "gable", "roof_h": 2.6, "roof_col": SNOW, "trim": STEEL}); k.light(c + Vector3(-22, 4.2, 3), Color("ffb070"), 13, 1.6)
			p.house(c + Vector3(24, 0.05, 6), Vector3(8, 4, 7), 0.0, CONC, {"doors": "w", "t": 0.6, "roof_col": SNOW}); p.wreck(c + Vector3(24, 0, -8), 0.6, 1.3)
		else: # boiler yard: tanks, chimneys, smoke
			for i in 3: var q := c + Vector3(-24 + i * 0.5, 0, -8 + i * 8.0); k.cyl(q + Vector3.UP * 3.4, 3.0, 7.0, p.vary(STEEL), {"sides": 14, "top": SNOW}); k.cyl(q + Vector3.UP * 5.2, 3.1, 0.4, DARK, {"sides": 14, "collide": false}); k.box(q + Vector3(3.0, 1.4, 0), Vector3(0.2, 0.7, 0.9), Color("d8541c"), {"mat": "glow", "collide": false})
			for x in [18.0, 25.0]: k.cyl(c + Vector3(x, 11, -9), 1.8, 23, CONC, {"sides": 12, "top_radius": 1.1}); p.smoke(c + Vector3(x, 22, -9), 46, 4.4)
			p.house(c + Vector3(22, 0.05, 5), Vector3(9, 4.6, 9), 0.0, CONC, {"doors": "sw", "t": 0.6, "roof_col": SNOW})
		for x: float in [-15.0, 4.0]: p.sandbags(k.on_ground(x * s - 2.6, 74.5 * s), k.on_ground(x * s + 2.6, 74.5 * s), 3)
		for q in [[-9, 9], [9, 10.5], [-14, -2]]: p.crates(c + Vector3(q[0], 0, q[1] * s), DARK.lightened(0.15), 4, 1.4)
		p.lamp(c + Vector3(7, 0, 7 * s), 5.0, STEEL, Color("a5622c"), 16, 2.4); p.lamp(c + Vector3(-7, 0, 7 * s), 5.0, STEEL, Color("a5622c"), 0)

func _mid() -> void:
	var c: Vector3 = k.on_ground(40, 58) # weighbridge
	for z in [-3.0, 3.0]: k.box(c + Vector3(-9, 3.2, z * 1.6), Vector3(0.8, 6.4, 0.8), STEEL); k.box(c + Vector3(-9, 6.5, 0), Vector3(1.0, 1.0, 11), STEEL)
	p.house(c + Vector3(3, 0.05, 11), Vector3(8, 4, 6), 0.1, CONC, {"doors": "ne", "t": 0.6, "roof_col": SNOW}); _block(c + Vector3(8, -0.2, -6), Vector3(4, 2.4, 2), 0.4); _block(c + Vector3(-6, -0.2, -8), Vector3(3.6, 1.5, 1.6), 0.1); p.sandbags(c + Vector3(7.5, 0, 1), c + Vector3(7.5, 0, 6))
	c = k.on_ground(-38, -58); p.ruin(c + Vector3(1, 0, 0), 17, 14, 5.5, 0.12, CONC); _block(c + Vector3(-12, -0.2, 6), Vector3(3.6, 1.7, 1.8), 0.6); p.wreck(c + Vector3(16, 0, -8), 1.2, 1.1, true)
	for q in [[34, -60, 0.2], [-36, 60, 0.1], [58, 40, 1.4], [-56, -44, 1.3]]: p.ruin(k.on_ground(q[0], q[1]), 9, 8, 4.0, q[2], CONC)
	for q in [[52, 34], [-52, -34], [52, -36], [-50, 38]]: # stockpiles on the rim corners
		for i in 5: var o := Vector3((i % 3) * 3.3, (2.4 if i > 2 else 0.0), 0); _block(k.on_ground(q[0], q[1]) + o + Vector3((1.6 if i > 2 else 0.0), -0.2, 0), Vector3(3.1, 2.4, 3.0), 0.0)

func _scatter() -> void:
	for i in 60:
		var x := p.rf(-98, 98); var z := p.rf(-98, 98)
		if maxf(absf(x) - 48, absf(z) - 42) < 2.0 or p.busy(x, z, 7.0) or (x > 56 and absf(z) < 50): continue
		match i % 4:
			0: p.rock(k.on_ground(x, z), p.rf(0.8, 2.2), ROCK)
			1: p.hedgehog(k.on_ground(x, z))
			2: _block(k.on_ground(x, z, -0.2), Vector3(p.rf(2.4, 4), p.rf(1.2, 2.2), p.rf(1.4, 2.4)), p.rf(0, 3))
			3: p.lamp(k.on_ground(x, z), 5.0, STEEL, Color("8fa6b4"), 0.0)
	for i in 44: var a := TAU * i / 44.0; var r := 111.0 / maxf(absf(cos(a)), absf(sin(a))); var q := Parts.polar(r, a); p.rock(k.on_ground(q.x, q.z), p.rf(2.5, 6), ICE_D if i % 2 else ROCK)
