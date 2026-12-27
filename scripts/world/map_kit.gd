extends RefCounted
## Procedural level builder. Low-poly, flat-shaded, vertex-coloured geometry merged into chunks, plus matching collision.
## Usage from a map script: func build(kit): kit.env({...}); kit.terrain(...); kit.box(...); kit.post(...) ...
## Y is up, metres. Playable area should be centred on the origin.
const CHUNK := 48.0
var root: Node3D
var body: StaticBody3D
var posts: Array = []         # {id,name,pos,team,radius}
var vehicle_pads: Array = []  # {class,pos,yaw,team}  class: scout|heavy|flyer
var turrets: Array = []       # {pos,yaw,team}
var bounds := AABB(Vector3(-100, -20, -100), Vector3(200, 100, 200))
var kill_y := -30.0           # units below this die
var env_opts := {}
var ambience := "wind"        # wind|sea|cave|machine|night|station
var rng := RandomNumberGenerator.new()
var _height: Callable
var _chunks := {}
var _mats := {}

## Global art direction: cold, worn, low saturation. Applied to every solid surface, sky, fog and light on every map.
const GRADE_SAT := 0.55
const GRADE_TINT := Color(0.96, 0.99, 1.03)
const GRADE_DARKEN := 0.84
static func grade(c: Color, sat := GRADE_SAT) -> Color:
	var l := c.r * 0.3 + c.g * 0.59 + c.b * 0.11
	return Color(clampf(lerpf(l, c.r, sat) * GRADE_TINT.r * GRADE_DARKEN, 0, 1), clampf(lerpf(l, c.g, sat) * GRADE_TINT.g * GRADE_DARKEN, 0, 1),
		clampf(lerpf(l, c.b, sat) * GRADE_TINT.b * GRADE_DARKEN, 0, 1), c.a)

func _init(r: Node3D, seed_ := 1) -> void:
	root = r
	rng.seed = seed_
	body = StaticBody3D.new(); body.name = "WorldBody"; body.collision_layer = 1; body.collision_mask = 0
	root.add_child(body)

## opts: sky_top, sky_horizon, ground, fog_color, fog_density, sun_dir(Vector3 degrees), sun_color, sun_energy, ambient, ambient_energy, stars(bool), indoor(bool)
func env(o: Dictionary) -> void:
	o = o.duplicate()
	for k in ["sky_top", "sky_horizon", "ground", "fog_color", "ambient"]:
		if o.has(k): o[k] = grade(o[k])
	if o.has("sun_color"): o["sun_color"] = (o["sun_color"] as Color).lerp(Color("d5e2f0"), 0.6)
	env_opts = o
	var e := Environment.new()
	var top: Color = o.get("sky_top", Color("4d5a68")); var hor: Color = o.get("sky_horizon", Color("98a5ae"))
	if o.get("indoor", false):
		e.background_mode = Environment.BG_COLOR; e.background_color = o.get("fog_color", Color.BLACK)
	else:
		var sm := ShaderMaterial.new(); sm.shader = load("res://scripts/world/overcast.gdshader")
		sm.set_shader_parameter("top_col", top); sm.set_shader_parameter("hor_col", hor); sm.set_shader_parameter("clouds", _noise("grit"))
		var sky := Sky.new(); sky.sky_material = sm; sky.radiance_size = Sky.RADIANCE_SIZE_64; sky.process_mode = Sky.PROCESS_MODE_QUALITY
		e.background_mode = Environment.BG_SKY; e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = o.get("ambient", hor); e.ambient_light_energy = o.get("ambient_energy", 0.4)
	e.fog_enabled = true; e.fog_light_color = o.get("fog_color", hor); e.fog_density = o.get("fog_density", 0.0025); e.fog_sky_affect = 0.25
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.ssao_enabled = true; e.ssao_radius = 1.6; e.ssao_intensity = 2.6
	e.adjustment_enabled = true; e.adjustment_contrast = 1.12; e.adjustment_saturation = 0.92
	e.glow_enabled = true; e.glow_intensity = 0.5; e.glow_hdr_threshold = 1.1
	var we := WorldEnvironment.new(); we.environment = e; root.add_child(we)
	var sun := DirectionalLight3D.new(); sun.name = "Sun"
	sun.rotation_degrees = o.get("sun_dir", Vector3(-48, 35, 0))
	sun.light_color = o.get("sun_color", Color("d5e2f0")); sun.light_energy = o.get("sun_energy", 1.1)
	sun.light_specular = 0.35                                     # wet ground glints, it never blows out to white
	sun.shadow_enabled = true; sun.directional_shadow_max_distance = 110.0
	root.add_child(sun)

## height_fn(x,z)->float ; color_fn(x,z,h,slope 0..1)->Color. size = full width, cells = quads per side (<=160).
func terrain(size: float, cells: int, height_fn: Callable, color_fn: Callable) -> void:
	_height = height_fn
	bounds = AABB(Vector3(-size / 2, -40, -size / 2), Vector3(size, 160, size))
	var s := size / cells
	var w := cells + 1
	var hs := PackedFloat32Array(); hs.resize(w * w)
	for iz in w:
		for ix in w: hs[iz * w + ix] = height_fn.call(-size / 2 + ix * s, -size / 2 + iz * s)
	var ns := PackedVector3Array(); ns.resize(w * w)
	var cs := PackedColorArray(); cs.resize(w * w)
	for iz in w:
		for ix in w:
			var x0 := maxi(ix - 1, 0); var x1 := mini(ix + 1, cells); var z0 := maxi(iz - 1, 0); var z1 := mini(iz + 1, cells)
			var n := Vector3((hs[iz * w + x0] - hs[iz * w + x1]) / ((x1 - x0) * s), 1.0, (hs[z0 * w + ix] - hs[z1 * w + ix]) / ((z1 - z0) * s)).normalized()
			ns[iz * w + ix] = n
			cs[iz * w + ix] = grade(color_fn.call(-size / 2 + ix * s, -size / 2 + iz * s, hs[iz * w + ix], 1.0 - n.y))
	var faces := PackedVector3Array()
	for iz in cells:
		for ix in cells:
			var a := iz * w + ix; var b := a + 1; var d := a + w; var c := d + 1
			var ids := [a, b, c, a, c, d] if (ix + iz) % 2 == 0 else [a, b, d, b, c, d]
			var ch := _chunk("solid", -size / 2 + (ix + 0.5) * s, -size / 2 + (iz + 0.5) * s)
			for k: int in ids:
				var v := Vector3(-size / 2 + (k % w) * s, hs[k], -size / 2 + (k / w) * s)
				ch.v.append(v); ch.n.append(ns[k]); ch.c.append(cs[k]); faces.append(v)
	var sh := ConcavePolygonShape3D.new(); sh.set_faces(faces)
	_shape(sh, Transform3D.IDENTITY)

## Terrain height at x,z (0 if no terrain). Use it to seat props.
func height(x: float, z: float) -> float:
	return _height.call(x, z) if _height.is_valid() else 0.0
func on_ground(x: float, z: float, lift := 0.0) -> Vector3:
	return Vector3(x, height(x, z) + lift, z)

## Box by CENTRE. opts: yaw(rad), pitch, roll, collide(true), mat("solid"|"glow"|"glass"), top(Color), taper(0..1 top scale)
func box(center: Vector3, size: Vector3, color: Color, o := {}) -> void:
	var h := size / 2; var t: float = o.get("taper", 1.0)
	var p := [Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, -h.y, h.z), Vector3(-h.x, -h.y, h.z),
		Vector3(-h.x * t, h.y, -h.z * t), Vector3(h.x * t, h.y, -h.z * t), Vector3(h.x * t, h.y, h.z * t), Vector3(-h.x * t, h.y, h.z * t)]
	if o.get("mat", "solid") == "solid" and maxf(size.y, maxf(size.x, size.z)) > 2.2 and minf(size.x, size.z) > 0.25:
		color.a = 0.5; o = o.duplicate(); o["top"] = Color(o.get("top", color), 0.5)     # alpha tells the surface shader this is built, see surface.gdshader
	_convex(p, [[0, 1, 2, 3], [4, 5, 6, 7], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]], center, color, o, 1, size if t == 1.0 else Vector3.ZERO)

## Walkable ramp. base = centre of the footprint at ground level; rises toward local -Z from 0 to size.y.
func ramp(base: Vector3, size: Vector3, color: Color, yaw := 0.0, o := {}) -> void:
	var x := size.x / 2; var z := size.z / 2
	var p := [Vector3(-x, 0, -z), Vector3(x, 0, -z), Vector3(x, 0, z), Vector3(-x, 0, z), Vector3(-x, size.y, -z), Vector3(x, size.y, -z)]
	var oo: Dictionary = o.duplicate(); oo["yaw"] = yaw
	_convex(p, [[0, 1, 2, 3], [4, 5, 2, 3], [0, 1, 5, 4], [1, 2, 5], [3, 0, 4]], base, color, oo, 1, Vector3.ZERO)

## Prism/cylinder/cone by CENTRE. opts as box plus sides(8), top_radius(=radius)
func cyl(center: Vector3, radius: float, h: float, color: Color, o := {}) -> void:
	var n: int = o.get("sides", 12); n = maxi(n, 12) if n >= 7 else n
	var tr: float = maxf(o.get("top_radius", radius), 0.01)
	var p := []; var bot := []; var top := []; var f := []
	for i in n:
		var a := TAU * i / n; p.append(Vector3(cos(a) * radius, -h / 2, sin(a) * radius)); bot.append(i)
	for i in n:
		var a := TAU * i / n; p.append(Vector3(cos(a) * tr, h / 2, sin(a) * tr)); top.append(n + i)
	f.append(bot); f.append(top)
	for i in n: f.append([i, (i + 1) % n, n + (i + 1) % n, n + i])
	if n >= 7:
		var vn := PackedVector3Array()
		for i in 2 * n: vn.append(Vector3(cos(TAU * i / n), (radius - tr) / maxf(h, 0.01), sin(TAU * i / n)).normalized())
		o = o.duplicate(); o["_vn"] = vn
	_convex(p, f, center, color, o, 1, Vector3.ZERO)

## Low-poly ellipsoid by CENTRE. opts as box plus sides(8), rings(5)
func blob(center: Vector3, radii: Vector3, color: Color, o := {}) -> void:
	var n: int = maxi(o.get("sides", 12), 12); var r: int = maxi(o.get("rings", 8), 8)
	var p := []; var f := []
	for j in range(1, r):
		var v := PI * j / r
		for i in n:
			var a := TAU * i / n; p.append(Vector3(sin(v) * cos(a) * radii.x, cos(v) * radii.y, sin(v) * sin(a) * radii.z))
	p.append(Vector3(0, radii.y, 0)); p.append(Vector3(0, -radii.y, 0))
	var vn := PackedVector3Array()
	for i in p.size():
		var q: Vector3 = p[i]
		vn.append(Vector3(q.x / (radii.x * radii.x), q.y / (radii.y * radii.y), q.z / (radii.z * radii.z)).normalized())
		p[i] = q * (1.0 + 0.09 * sin(q.x * 2.3 + center.z) * cos(q.z * 2.1 + center.x) + 0.05 * sin(q.y * 4.1 + center.x))
	o = o.duplicate(); o["_vn"] = vn
	var last := (r - 2) * n
	for i in n:
		f.append([p.size() - 2, i, (i + 1) % n]); f.append([p.size() - 1, last + i, last + (i + 1) % n])
		for j in r - 2: f.append([j * n + i, j * n + (i + 1) % n, (j + 1) * n + (i + 1) % n, (j + 1) * n + i])
	_convex(p, f, center, color, o, 1, Vector3.ZERO)

## Transparent liquid sheet, no collision.
func water(y: float, size: float, color: Color, glow := 0.0) -> void:
	var m := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(size, size); m.mesh = pm
	var mat := StandardMaterial3D.new(); mat.albedo_color = color; mat.roughness = 0.12; mat.metallic = 0.3
	if color.a < 1.0: mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if glow > 0.0: mat.emission_enabled = true; mat.emission = color; mat.emission_energy_multiplier = glow
	m.material_override = mat; m.position.y = y; root.add_child(m)

## Ribbon of cooling slag laid on the terrain along points (x,z). No collision. A single point makes a round pool.
func molten(points: Array, width: float, lift := 0.15) -> void:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); const ACROSS := 8
	var rows := []
	if points.size() == 1:
		var o: Vector2 = points[0]
		for r in 7:
			var row := []
			for i in 33:
				var q := o + Vector2.from_angle(TAU * i / 32.0) * width * 0.5 * r / 6.0
				row.append([on_ground(q.x, q.y, lift), q - o, 1.0 - smoothstep(0.55, 1.0, r / 6.0)])
			rows.append(row)
	else:
		var line := PackedVector2Array(); var n := points.size()
		for i in n - 1:
			var steps := maxi(2, int(points[i].distance_to(points[i + 1]) / 1.5))
			for j in steps: line.append((points[i] as Vector2).cubic_interpolate(points[i + 1], points[maxi(i - 1, 0)], points[mini(i + 2, n - 1)], float(j) / steps))
		line.append(points[n - 1])
		var along := 0.0
		for i in line.size():
			if i > 0: along += line[i].distance_to(line[i - 1])
			var side := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized().orthogonal()
			var w := width * (1.0 + 0.1 * sin(along * 0.31) + 0.06 * sin(along * 0.83)); var row := []
			for k in ACROSS + 1:
				var u := (float(k) / ACROSS - 0.5) * w; var q := line[i] + side * u
				row.append([on_ground(q.x, q.y, lift), Vector2(u, along), 1.0 - smoothstep(0.5, 1.0, absf(u) * 2.0 / w)])
			rows.append(row)
	for i in rows.size() - 1:
		for k in rows[i].size() - 1:
			for v: Array in [rows[i][k], rows[i + 1][k], rows[i][k + 1], rows[i][k + 1], rows[i + 1][k], rows[i + 1][k + 1]]:
				st.set_color(Color(v[2], 0, 0)); st.set_uv(v[1]); st.set_normal(Vector3.UP); st.add_vertex(v[0])
	if not _mats.has("molten"):
		var sm := ShaderMaterial.new(); sm.shader = load("res://scripts/world/molten.gdshader"); _mats["molten"] = sm
	var mi := MeshInstance3D.new(); mi.mesh = st.commit(); mi.material_override = _mats["molten"]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mi.add_to_group("map_mesh"); root.add_child(mi)

func light(pos: Vector3, color: Color, radius := 12.0, energy := 2.0) -> void:
	var l := OmniLight3D.new(); l.position = pos; l.light_color = color; l.omni_range = radius; l.light_energy = energy
	l.distance_fade_enabled = true; l.distance_fade_begin = 60.0; l.distance_fade_length = 20.0; root.add_child(l)

## Rising smoke column (no collision). size ~ width in metres, height ~ rise in metres.
func smoke(pos: Vector3, size := 5.0, rise := 30.0, color := Color(0.09, 0.095, 0.1, 0.5)) -> void:
	var g := GPUParticles3D.new(); g.position = pos; g.amount = 26; g.lifetime = 11.0; g.preprocess = 11.0
	var m := ParticleProcessMaterial.new(); m.direction = Vector3(0.25, 1, 0.1); m.spread = 7.0; m.gravity = Vector3(0.12, 0, 0.05)
	m.initial_velocity_min = rise / 13.0; m.initial_velocity_max = rise / 9.0; m.angle_min = -180.0; m.angle_max = 180.0
	m.angular_velocity_min = -9.0; m.angular_velocity_max = 9.0; m.scale_min = 0.7; m.scale_max = 1.3
	var cv := Curve.new(); cv.max_value = 2.0; cv.add_point(Vector2(0, 0.3)); cv.add_point(Vector2(1, 2.0))
	var ct := CurveTexture.new(); ct.curve = cv; m.scale_curve = ct
	var gr := Gradient.new(); gr.set_color(0, Color(1, 1, 1, 0)); gr.set_color(1, Color(1, 1, 1, 0)); gr.add_point(0.12, Color.WHITE); gr.add_point(0.5, Color(1, 1, 1, 0.55))
	var gt := GradientTexture1D.new(); gt.gradient = gr; m.color_ramp = gt; g.process_material = m
	var q := QuadMesh.new(); q.size = Vector2(size, size)
	var sm := StandardMaterial3D.new(); sm.albedo_color = color; sm.vertex_color_use_as_albedo = true; sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; sm.proximity_fade_enabled = true
	var pg := Gradient.new(); pg.set_color(0, Color.WHITE); pg.set_color(1, Color(1, 1, 1, 0))
	var pt := GradientTexture2D.new(); pt.gradient = pg; pt.fill = GradientTexture2D.FILL_RADIAL; pt.fill_from = Vector2(0.5, 0.5); pt.fill_to = Vector2(1.0, 0.5)
	sm.albedo_texture = pt; q.material = sm; g.draw_pass_1 = q
	g.visibility_aabb = AABB(Vector3(-25, -5, -25), Vector3(50, rise * 1.6 + 10, 50)); root.add_child(g)

## team: 0, 1 or -1 neutral. Keep ~5 m around it clear and flat; it is also a spawn area.
func post(id: String, name_: String, pos: Vector3, team := -1, radius := 7.0) -> void:
	posts.append({"id": id, "name": name_, "pos": pos, "team": team, "radius": radius})
func vehicle_pad(cls: String, pos: Vector3, yaw := 0.0, team := -1) -> void:
	vehicle_pads.append({"class": cls, "pos": pos, "yaw": yaw, "team": team})
func turret(pos: Vector3, yaw := 0.0, team := -1) -> void:
	turrets.append({"pos": pos, "yaw": yaw, "team": team})

## Called by the loader after build().
func finish() -> void:
	_backdrop()
	for key in _chunks:
		var c: Dictionary = _chunks[key]
		var arr := []; arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = c.v; arr[Mesh.ARRAY_NORMAL] = c.n; arr[Mesh.ARRAY_COLOR] = c.c
		var mesh := ArrayMesh.new(); mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mi := MeshInstance3D.new(); mi.mesh = mesh; mi.material_override = material(key[0]); mi.add_to_group("map_mesh")
		if key[0] != "solid": mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	_chunks.clear()

func material(kind: String) -> Material:
	if _mats.has(kind): return _mats[kind]
	if kind == "solid":
		var sm := ShaderMaterial.new(); sm.shader = load("res://scripts/world/surface.gdshader")
		for k in ["grit", "cracks", "bump"]: sm.set_shader_parameter(k, _noise(k))
		_mats[kind] = sm
		return sm
	var m := StandardMaterial3D.new(); m.vertex_color_use_as_albedo = true; m.vertex_color_is_srgb = true; m.roughness = 0.9
	if kind == "glow":
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.albedo_color = Color(1.6, 1.6, 1.6)
	elif kind == "glass":
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.albedo_color = Color(1, 1, 1, 0.45); m.roughness = 0.1; m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats[kind] = m
	return m

func _basis(o: Dictionary) -> Basis:
	return Basis.from_euler(Vector3(o.get("pitch", 0.0), o.get("yaw", 0.0), o.get("roll", 0.0)))

func _convex(p: Array, faces: Array, center: Vector3, color: Color, o: Dictionary, _unused: int, box_size: Vector3) -> void:
	var xf := Transform3D(_basis(o), center); var mat: String = o.get("mat", "solid")
	var w := PackedVector3Array(); var mid := Vector3.ZERO
	for q in p: w.append(xf * q); mid += xf * q
	mid /= p.size()
	var top: Color = o.get("top", color)
	var vn: PackedVector3Array = o.get("_vn", PackedVector3Array())
	for f in faces:
		var a: Vector3 = w[f[0]]
		var n := Vector3.ZERO; var fc := Vector3.ZERO
		for i in f: fc += w[i]
		fc /= f.size()
		for i in range(1, f.size() - 1): n += (w[f[i + 1]] - a).cross(w[f[i]] - a)
		n = n.normalized()
		var flip := n.dot(fc - mid) < 0.0
		if flip: n = -n
		var col := (top if n.y > 0.7 else color)
		for i in range(1, f.size() - 1):
			var b: Vector3 = w[f[i]]; var c: Vector3 = w[f[i + 1]]
			var ia: int = f[0]; var ib: int = f[i]; var ic: int = f[i + 1]
			if flip: _tri(a, c, b, n, col, mat, _vnorm(vn, ia, n, xf), _vnorm(vn, ic, n, xf), _vnorm(vn, ib, n, xf))
			else: _tri(a, b, c, n, col, mat, _vnorm(vn, ia, n, xf), _vnorm(vn, ib, n, xf), _vnorm(vn, ic, n, xf))
	if o.get("collide", true):
		if box_size != Vector3.ZERO:
			var bs := BoxShape3D.new(); bs.size = box_size; _shape(bs, xf)
		else:
			var cs := ConvexPolygonShape3D.new(); cs.points = PackedVector3Array(p); _shape(cs, xf)

func _shape(s: Shape3D, xf: Transform3D) -> void:
	var c := CollisionShape3D.new(); c.shape = s; c.transform = xf; body.add_child(c)

func _vnorm(vn: PackedVector3Array, i: int, n: Vector3, xf: Transform3D) -> Vector3:
	if vn.is_empty(): return n
	var v := xf.basis * vn[i]
	return v if v.dot(n) > 0.55 else n

func _chunk(mat: String, x: float, z: float) -> Dictionary:
	var key := [mat, int(floor(x / CHUNK)), int(floor(z / CHUNK))]
	if not _chunks.has(key): _chunks[key] = {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray()}
	return _chunks[key]

func _tri(a: Vector3, b: Vector3, c: Vector3, n: Vector3, col: Color, mat: String, na := Vector3.ZERO, nb := Vector3.ZERO, nc := Vector3.ZERO) -> void:
	if mat == "solid": col = grade(col)
	var ch := _chunk(mat, (a.x + b.x + c.x) / 3.0, (a.z + b.z + c.z) / 3.0)
	ch.v.append(a); ch.v.append(b); ch.v.append(c)
	ch.n.append(n if na == Vector3.ZERO else na); ch.n.append(n if nb == Vector3.ZERO else nb); ch.n.append(n if nc == Vector3.ZERO else nc)
	for i in 3: ch.c.append(col)

## Distant mountain range around the playfield. Skipped indoors, in space (stars) or with env backdrop=false.
func _backdrop() -> void:
	if env_opts.get("indoor", false) or env_opts.get("stars", false) or not env_opts.get("backdrop", true): return
	var fn := FastNoiseLite.new(); fn.seed = rng.seed & 0xffff; fn.frequency = 0.011; fn.fractal_type = FastNoiseLite.FRACTAL_RIDGED; fn.fractal_octaves = 5
	var r0 := bounds.size.x * 0.72; var seg := 144; var rows := 12
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in rows + 1:
		var t := float(j) / rows
		for i in seg + 1:
			var a := TAU * (i % seg) / seg; var r := r0 + t * r0 * 0.9
			var x := cos(a) * r; var z := sin(a) * r
			var h := -14.0 + (0.35 + 0.65 * (fn.get_noise_2d(x, z) * 0.5 + 0.5)) * sin(minf(t * 1.25, 1.0) * PI * 0.5) * bounds.size.x * 0.52
			var snow := smoothstep(0.24, 0.36, h / bounds.size.x + fn.get_noise_2d(x * 3.0, z * 3.0) * 0.06)
			st.set_color(Color("3b444d").lerp(Color("a9b6c0"), snow)); st.add_vertex(Vector3(x, h, z))
	for j in rows:
		for i in seg:
			var a := j * (seg + 1) + i; var b := a + 1; var c := a + seg + 1; var d := c + 1
			for k in [a, c, b, b, c, d]: st.add_index(k)
	st.generate_normals()
	var mi := MeshInstance3D.new(); mi.name = "Backdrop"; mi.mesh = st.commit()
	mi.material_override = material("solid"); mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)

static var _tex := {}
static func _noise(kind: String) -> NoiseTexture2D:
	if _tex.has(kind): return _tex[kind]
	var t := NoiseTexture2D.new(); t.width = 512; t.height = 512; t.seamless = true
	var f := FastNoiseLite.new(); f.seed = 11
	if kind == "cracks":
		f.noise_type = FastNoiseLite.TYPE_CELLULAR; f.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB; f.frequency = 0.014
		f.domain_warp_enabled = true; f.domain_warp_amplitude = 22.0; f.domain_warp_frequency = 0.02
	else:
		f.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH; f.frequency = 0.018; f.fractal_octaves = 6; f.fractal_gain = 0.62
	if kind == "bump": t.as_normal_map = true; t.bump_strength = 7.0
	t.noise = f; _tex[kind] = t
	return t
