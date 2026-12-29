extends Node3D
## A command post: an iron "ember brazier" whose flame and pennants burn in the owner's colour, ringed by ember stones that
## light up one by one as the post is neutralised (draining) and then taken (filling).
## Capture: NEUTRALISE_TIME to strip an owned post, then CAPTURE_TIME to claim it. More soldiers go faster, up to 4x.
## With both sides in the ring nothing moves, unless one side has at least OUTNUMBER times as many soldiers: then it pushes slowly.

const NEUTRALISE_TIME := 8.0
const CAPTURE_TIME := 8.0
const DECAY_TIME := 14.0
const MAX_RATE := 4.0
const RATE_PER_EXTRA := 0.6
const OUTNUMBER := 2.0
const CONTEST_RATE := 0.6       # speed of a push against outnumbered defenders
const SCAN_INTERVAL := 0.1
const HEIGHT_REACH := 5.0
const STONES := 30
const NEUTRAL_COLOR := Color("aeb4b8")
const COLLIDER_RADIUS := 1.0

var id := ""
var post_name := ""
var team := -1
var radius := 7.0
var progress := 0.0        ## 0..1 through the current phase (neutralise if owned, take if neutral)
var capturing_team := -1
var contested := false
var occupants: Array = [[], []]  ## living soldiers inside the ring, by team

var _match: Node
var _scan := 0.0
var _emit_t := 0.0
var _color := NEUTRAL_COLOR
var _shown_color := Color.BLACK
var _strength := 0.4
var _flare := 0.0
var _height := 6.5
var _flame: MeshInstance3D
var _cloth: MeshInstance3D
var _light: OmniLight3D
var _embers: GPUParticles3D
var _stones: MultiMeshInstance3D
var _stone_key := -999

static var _cache := {}

func setup(match_node: Node, data: Dictionary) -> void:
	_match = match_node
	id = str(data.id); post_name = str(data.name); team = int(data.team); radius = float(data.get("radius", 7.0))
	position = data.pos
	name = "Post_" + id

func _ready() -> void:
	_scan = randf() * SCAN_INTERVAL
	_measure_clearance()
	_build_visual()
	_color = _team_color(team)
	_strength = 1.0 if team >= 0 else 0.4
	_refresh_visual(true)

## True while enemies of the owner stand in the ring or have started to strip it. Nobody can deploy here until it is over.
func under_attack() -> bool:
	return team >= 0 and (not occupants[1 - team].is_empty() or (capturing_team == 1 - team and progress > 0.0))

func is_neutralising() -> bool:
	return team >= 0 and capturing_team >= 0 and progress > 0.0

# --- capture rules -------------------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_scan += delta
	if _match.get("guest") == true:
		if _scan >= SCAN_INTERVAL: _scan = 0.0; _collect()      # an online guest only watches
		return
	if _scan >= SCAN_INTERVAL:
		_step(_scan)
		_scan = 0.0

func _step(dt: float) -> void:
	_collect()
	if _match.over: return
	var n0: int = occupants[0].size()
	var n1: int = occupants[1].size()
	var was_contested := contested
	var before := progress
	contested = n0 > 0 and n1 > 0 and maxi(n0, n1) < mini(n0, n1) * OUTNUMBER
	if not contested:
		if n0 + n1 == 0:
			_decay(dt / DECAY_TIME)
		else:
			var t := 0 if n0 > n1 else 1
			var spare := maxi(n0, n1) - mini(n0, n1)
			_push(t, dt * minf(MAX_RATE, 1.0 + RATE_PER_EXTRA * (spare - 1)) * (CONTEST_RATE if n0 > 0 and n1 > 0 else 1.0))
	_emit_t += dt
	if contested != was_contested or (before != progress and (_emit_t >= 0.2 or progress <= 0.0)):
		_emit_t = 0.0
		Bus.post_progress.emit(self)

func _collect() -> void:
	occupants[0].clear(); occupants[1].clear()
	var r2 := radius * radius
	var here := global_position
	for u in _match.units:
		if not is_instance_valid(u) or not u.alive or u.vehicle != null: continue
		var d: Vector3 = u.global_position - here
		if absf(d.y) < HEIGHT_REACH and d.x * d.x + d.z * d.z <= r2:
			occupants[u.team].append(u)

func _decay(amount: float) -> void:
	if progress <= 0.0: return
	progress = maxf(0.0, progress - amount)
	if progress <= 0.0: capturing_team = -1

func _push(t: int, dt: float) -> void:
	if t == team:
		_decay(dt / NEUTRALISE_TIME); return
	if capturing_team != t:
		if capturing_team >= 0 and progress > 0.0:
			_decay(dt / CAPTURE_TIME); return   # undo the rival's work first
		capturing_team = t; progress = 0.0
	progress += dt / (NEUTRALISE_TIME if team >= 0 else CAPTURE_TIME)
	if progress < 1.0: return
	progress = 0.0
	if team >= 0:
		var prev := team
		team = -1
		_flare = 0.6
		Bus.post_neutralized.emit(self, prev)
	else:
		team = t; capturing_team = -1
		_flare = 1.6
		Bus.post_captured.emit(self, t)

## Online guest: the host's word on how this post stands: [team, capturing_team, progress, contested]
func hear(s: Array) -> void:
	team = s[0]; capturing_team = s[1]; progress = s[2]; contested = s[3]
	Bus.post_progress.emit(self)

## Online guest: taken by `t`, or stripped from `prev` when t is -1.
func take(t: int, prev := -1) -> void:
	team = t; progress = 0.0; _flare = 1.6 if t >= 0 else 0.6
	if t >= 0: capturing_team = -1; Bus.post_captured.emit(self, t)
	else: Bus.post_neutralized.emit(self, prev)

# --- visuals -------------------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	var target := _team_color(team)
	var strength := 1.0 if team >= 0 else 0.4
	if capturing_team >= 0:
		if team >= 0: strength = lerpf(1.0, 0.35, progress)
		else:
			target = NEUTRAL_COLOR.lerp(_team_color(capturing_team), 0.35 + 0.65 * progress)
			strength = lerpf(0.4, 0.95, progress)
	var k := 1.0 - exp(-delta * 4.0)
	_color = _color.lerp(target, k)
	_strength = lerpf(_strength, strength, k)
	_flare = maxf(0.0, _flare - delta * 0.7)
	_refresh_visual(false)

func _refresh_visual(force: bool) -> void:
	var flick := 1.0 + 0.10 * sin(Time.get_ticks_msec() * 0.011 + position.x) + 0.06 * sin(Time.get_ticks_msec() * 0.027 + position.z)
	var s := _strength * (1.0 + _flare)
	_flame.scale = Vector3(0.55 + 0.45 * s, (0.35 + 0.75 * s) * lerpf(1.0, flick, 0.5), 0.55 + 0.45 * s)
	_light.light_energy = 1.1 * s * flick
	if force or absf(_color.r - _shown_color.r) + absf(_color.g - _shown_color.g) + absf(_color.b - _shown_color.b) > 0.004:
		_shown_color = _color
		var linear := _color.srgb_to_linear()   # instance parameters reach the shader unconverted
		_flame.set_instance_shader_parameter("tint", linear)
		_cloth.set_instance_shader_parameter("tint", linear)
		_light.light_color = _color.lerp(Color.WHITE, 0.15)
		(_embers.process_material as ParticleProcessMaterial).color = _color
	_refresh_stones()

func _refresh_stones() -> void:
	var lit := int(round(progress * STONES))
	var key := lit + 100 * (capturing_team + 1) + 1000 * (team + 1) + (10000 if contested else 0)
	if key == _stone_key: return
	_stone_key = key
	var base := _team_color(team).darkened(0.1) if team >= 0 else NEUTRAL_COLOR.darkened(0.45)
	var rival := _team_color(capturing_team) if capturing_team >= 0 else base
	for i in STONES:
		var c := rival if i < lit else base
		if contested and i % 2 == 0: c = Color("fff3d0")
		_stones.multimesh.set_instance_color(i, c)

func _team_color(t: int) -> Color:
	return NEUTRAL_COLOR if t < 0 else _match.marker_color(t)

## Low ceilings get a shorter brazier.
func _measure_clearance() -> void:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.0, global_position + Vector3.UP * 10.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty(): _height = clampf(hit.position.y - global_position.y - 2.6, 2.4, 6.5)

func _build_visual() -> void:
	var iron := MeshInstance3D.new()
	iron.mesh = _iron_mesh(); iron.material_override = _iron_material()
	iron.scale.y = _height / 6.5
	add_child(iron)

	_cloth = MeshInstance3D.new()
	_cloth.mesh = _cloth_mesh(); _cloth.material_override = _shader_material("cloth")
	_cloth.scale.y = _height / 6.5
	_cloth.extra_cull_margin = 1.0
	add_child(_cloth)

	_flame = MeshInstance3D.new()
	_flame.mesh = _flame_mesh(); _flame.material_override = _shader_material("flame")
	_flame.position.y = _height - 0.15
	_flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flame.extra_cull_margin = 1.5
	add_child(_flame)

	_light = OmniLight3D.new()
	_light.position.y = _height + 0.9; _light.omni_range = 15.0; _light.shadow_enabled = false
	_light.distance_fade_enabled = true; _light.distance_fade_begin = 90.0; _light.distance_fade_length = 30.0
	add_child(_light)

	_embers = GPUParticles3D.new()
	_embers.amount = 18; _embers.lifetime = 2.4; _embers.position.y = _height + 0.3
	_embers.visibility_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, 7, 6))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE; pm.emission_sphere_radius = 0.45
	pm.direction = Vector3.UP; pm.spread = 24.0; pm.gravity = Vector3(0.25, 0.5, 0)
	pm.initial_velocity_min = 0.7; pm.initial_velocity_max = 1.9
	pm.turbulence_enabled = true; pm.turbulence_noise_strength = 0.7
	pm.scale_min = 0.5; pm.scale_max = 1.2
	_embers.process_material = pm
	_embers.draw_pass_1 = _ember_mesh()
	_embers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_embers)
	_build_stones()

func _build_stones() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true
	mm.mesh = _stone_mesh(); mm.instance_count = STONES
	var space := get_world_3d().direct_space_state
	for i in STONES:
		var a := TAU * i / STONES
		var p := Vector3(sin(a) * radius, 0, -cos(a) * radius)
		var from := global_position + p + Vector3.UP * 2.5
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 6.0, 1))
		# a stone with no floor under it (a ledge, a wall) is simply left out
		var shown := not hit.is_empty() and (hit.normal as Vector3).y > 0.5
		if shown: p.y = hit.position.y - global_position.y
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, -a).scaled(Vector3.ONE if shown else Vector3.ZERO), p))
	_stones = MultiMeshInstance3D.new()
	_stones.multimesh = mm
	_stones.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_stones)

# --- shared meshes and materials ------------------------------------------------------------------------------------

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, away_from: Vector3, col: Color) -> void:
	var n := (c - a).cross(b - a).normalized()
	var pts := [a, b, c, a, c, d]
	if n.dot((a + b + c + d) / 4.0 - away_from) < 0.0:
		n = -n; pts = [a, c, b, a, d, c]
	for p: Vector3 in pts:
		st.set_normal(n); st.set_color(col); st.add_vertex(p)

## Tapered bar with square section from p to q.
static func _bar(st: SurfaceTool, p: Vector3, q: Vector3, wp: float, wq: float, col: Color) -> void:
	var dir := (q - p).normalized()
	var side := dir.cross(Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT).normalized()
	var up := side.cross(dir)
	var mid := (p + q) / 2.0
	var a := []; var b := []
	for k in 4:
		var o: Vector3 = side * float([1, 1, -1, -1][k]) + up * float([1, -1, -1, 1][k])
		a.append(p + o * wp); b.append(q + o * wq)
	for k in 4: _quad(st, a[k], a[(k + 1) % 4], b[(k + 1) % 4], b[k], mid, col)
	_quad(st, a[0], a[1], a[2], a[3], mid, col); _quad(st, b[0], b[1], b[2], b[3], mid, col)

## Faceted ring wall between two heights and radii, optionally twisted.
static func _drum(st: SurfaceTool, y0: float, r0: float, y1: float, r1: float, sides: int, twist0: float, twist1: float, col: Color) -> void:
	for i in sides:
		var a0 := TAU * i / sides; var a1 := TAU * (i + 1) / sides
		var a := Vector3(cos(a0 + twist0) * r0, y0, sin(a0 + twist0) * r0); var b := Vector3(cos(a1 + twist0) * r0, y0, sin(a1 + twist0) * r0)
		var c := Vector3(cos(a1 + twist1) * r1, y1, sin(a1 + twist1) * r1); var d := Vector3(cos(a0 + twist1) * r1, y1, sin(a0 + twist1) * r1)
		_quad(st, a, b, c, d, Vector3(0, (y0 + y1) / 2.0, 0), col)

static func _iron_mesh() -> Mesh:
	if _cache.has("iron_mesh"): return _cache.iron_mesh
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var iron := Color("272b30"); var worn := Color("4a5158"); var brass := Color("6d767d")
	# stepped five-sided stone hearth
	_drum(st, -0.6, 1.25, 0.22, 1.15, 5, 0, 0, Color("565c61")); _drum(st, 0.22, 1.15, 0.24, 0.0, 5, 0, 0, Color("6d7479"))
	_drum(st, 0.2, 0.75, 0.55, 0.62, 5, 0.6, 0.6, Color("43494e")); _drum(st, 0.55, 0.62, 0.56, 0.0, 5, 0.6, 0.6, Color("596066"))
	# a mast of five iron rods that spiral a third of a turn and pinch at the waist
	for i in 5:
		var prev := Vector3.ZERO
		for s in 9:
			var t := s / 8.0
			var ang := TAU * i / 5.0 + t * TAU * 0.33
			var r := lerpf(0.52, 0.36, t) - 0.26 * sin(t * PI)
			var p := Vector3(cos(ang) * r, 0.5 + t * 5.0, sin(ang) * r)
			if s > 0: _bar(st, prev, p, 0.075, 0.075, iron if s % 2 == 0 else iron.lightened(0.07))
			prev = p
	# brass collars
	for c: Array in [[1.25, 0.42], [3.0, 0.24], [4.75, 0.42]]:
		_drum(st, c[0] - 0.07, c[1], c[0] + 0.07, c[1], 10, 0, 0, brass)
		_drum(st, c[0] + 0.07, c[1], c[0] + 0.08, 0.0, 10, 0, 0, brass.lightened(0.15))
		_drum(st, c[0] - 0.08, 0.0, c[0] - 0.07, c[1], 10, 0, 0, brass.darkened(0.2))
	# fire bowl
	_drum(st, 5.45, 0.22, 5.75, 0.72, 10, 0, 0, worn); _drum(st, 5.75, 0.72, 6.1, 0.92, 10, 0, 0, iron)
	_drum(st, 6.1, 0.92, 6.12, 0.8, 10, 0, 0, brass); _drum(st, 6.08, 0.8, 6.02, 0.0, 10, 0, 0, Color("121315"))
	# seven thin tines curling out of the bowl
	for i in 7:
		var a := TAU * i / 7.0
		var d := Vector3(cos(a), 0, sin(a))
		_bar(st, d * 0.85 + Vector3.UP * 5.9, d * 1.18 + Vector3.UP * 6.5, 0.07, 0.05, iron)
		_bar(st, d * 1.18 + Vector3.UP * 6.5, d * 1.02 + Vector3.UP * 7.15, 0.05, 0.015, worn)
	# three yards that carry the pennants
	for i in 3:
		var a := TAU * i / 3.0 + 0.4
		var d := Vector3(cos(a), 0, sin(a))
		_bar(st, d * 0.25 + Vector3.UP * 4.75, d * 1.75 + Vector3.UP * 5.05, 0.06, 0.035, worn)
	_cache.iron_mesh = st.commit()
	return _cache.iron_mesh

static func _iron_material() -> Material:
	if _cache.has("iron_mat"): return _cache.iron_mat
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true; m.vertex_color_is_srgb = true; m.roughness = 0.65; m.metallic = 0.25
	_cache.iron_mat = m
	return m

## Three long split-tailed pennants. COLOR.r = distance from the yard (0 pinned, 1 free).
static func _cloth_mesh() -> Mesh:
	if _cache.has("cloth_mesh"): return _cache.cloth_mesh
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const ROWS := 8
	for i in 3:
		var a := TAU * i / 3.0 + 0.4
		var d := Vector3(cos(a), 0, sin(a))
		var n := d.cross(Vector3.UP)
		for r in ROWS:
			var t0 := float(r) / ROWS; var t1 := float(r + 1) / ROWS
			for half in 2:
				var pts := []
				for t: float in [t0, t1]:
					var inner := lerpf(0.5, 0.75, t); var outer := lerpf(1.62, 1.35, t)
					var mid := (inner + outer) / 2.0
					var notch := maxf(0.0, t - 0.7) * 1.3
					var u0 := inner if half == 0 else mid + notch * 0.35
					var u1 := mid - notch * 0.35 if half == 0 else outer
					for u: float in [u0, u1]:
						var sag := 4.75 + (u - 0.25) * 0.2
						pts.append([d * u + Vector3.UP * (sag - t * 2.7), t, (u - 0.5) / 1.12])
				for idx: int in [0, 1, 3, 0, 3, 2]:
					st.set_normal(n); st.set_color(Color(pts[idx][1], 0, 0)); st.set_uv(Vector2(pts[idx][2], pts[idx][1]))
					st.add_vertex(pts[idx][0])
	_cache.cloth_mesh = st.commit()
	return _cache.cloth_mesh

## Faceted flame: a tall inner tongue plus four side tongues. UV.y = height along the tongue, UV.x = phase.
static func _flame_mesh() -> Mesh:
	if _cache.has("flame_mesh"): return _cache.flame_mesh
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tongues := [[Vector3.ZERO, 0.58, 2.7, 0.0]]
	for i in 4:
		var a := TAU * i / 4.0 + 0.3
		tongues.append([Vector3(cos(a), 0, sin(a)) * 0.42, 0.3, 1.25 + 0.35 * (i % 2), 1.7 * (i + 1)])
	const RINGS := 9
	const SIDES := 7
	for tg: Array in tongues:
		for r in RINGS:
			for i in SIDES:
				var ring := []
				for c: Array in [[r, i], [r, i + 1], [r + 1, i + 1], [r + 1, i]]:
					var t := float(c[0]) / RINGS
					var ang := TAU * float(c[1]) / SIDES + t * 1.2
					var w: float = tg[1] * sin(pow(t, 0.55) * PI * 0.97 + 0.09) * (1.0 - 0.25 * t)
					ring.append([(tg[0] as Vector3) * (1.0 - 0.3 * t) + Vector3(cos(ang) * w, t * tg[2], sin(ang) * w), t])
				var mid: Vector3 = (tg[0] as Vector3) + Vector3.UP * ((r + 0.5) / RINGS * float(tg[2]))
				var nn: Vector3 = ((ring[0][0] + ring[2][0]) / 2.0 - mid).normalized()
				for idx: int in [0, 1, 2, 0, 2, 3]:
					st.set_normal(nn); st.set_uv(Vector2(tg[3], ring[idx][1])); st.add_vertex(ring[idx][0])
	_cache.flame_mesh = st.commit()
	return _cache.flame_mesh

static func _stone_mesh() -> Mesh:
	if _cache.has("stone_mesh"): return _cache.stone_mesh
	var pm := BoxMesh.new(); pm.size = Vector3(0.36, 0.05, 0.07)          # a low bar of light set in the ground
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true; m.vertex_color_is_srgb = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.material = m
	_cache.stone_mesh = pm
	return pm

static func _ember_mesh() -> Mesh:
	if _cache.has("ember_mesh"): return _cache.ember_mesh
	var q := QuadMesh.new(); q.size = Vector2(0.09, 0.09)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; m.albedo_color = Color(1.15, 1.15, 1.15)
	q.material = m
	_cache.ember_mesh = q
	return q

static func _shader_material(kind: String) -> Material:
	if _cache.has(kind): return _cache[kind]
	var sh := Shader.new()
	sh.code = FLAME_SHADER if kind == "flame" else CLOTH_SHADER
	var m := ShaderMaterial.new(); m.shader = sh
	_cache[kind] = m
	return m

const FLAME_SHADER := "shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_opaque, cull_back, shadows_disabled;
instance uniform vec4 tint = vec4(1.0);
varying float h;
varying float seed;
void vertex() {
	h = UV.y; seed = UV.x + NODE_POSITION_WORLD.x * 0.7;
	float sway = h * h;
	float t = TIME;
	VERTEX.x += sway * (0.34 * sin(t * 3.1 + seed + h * 3.0) + 0.14 * sin(t * 7.7 + seed * 2.0 + h * 6.0));
	VERTEX.z += sway * (0.30 * cos(t * 2.7 + seed * 1.3 + h * 3.4) + 0.14 * sin(t * 6.3 + seed + h * 5.0));
	VERTEX.y *= 1.0 + 0.14 * sin(t * 5.3 + seed * 3.0);
}
void fragment() {
	float rim = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	vec3 hot = mix(tint.rgb, vec3(1.0, 0.95, 0.80), 0.42);
	float core = rim * (1.0 - smoothstep(0.05, 0.75, h));
	ALBEDO = mix(tint.rgb * 1.5, hot * 1.6, core * 0.85);
	ALPHA = clamp((0.35 + 0.65 * rim) * (1.0 - smoothstep(0.55, 1.0, h)), 0.0, 1.0);
}"

const CLOTH_SHADER := "shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
instance uniform vec4 tint = vec4(1.0);
void vertex() {
	float f = COLOR.r;
	float ph = TIME * 2.6 + NODE_POSITION_WORLD.x + VERTEX.x * 1.4 + VERTEX.z * 1.7;
	VERTEX += NORMAL * f * (0.20 * sin(ph - f * 4.0) + 0.09 * sin(ph * 2.3 - f * 7.0));
}
float h2(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y); }
void fragment() {
	// sooted canvas: stains run down it, the hem is shot through and frayed
	vec2 c = vec2(UV.x, UV.y * 2.4);
	float stain = vn(c * 5.0) * 0.55 + vn(c * 15.0) * 0.3 + vn(c * 43.0) * 0.15;
	float run = vn(vec2(UV.x * 22.0, UV.y * 1.6));
	float weave = 0.93 + 0.07 * sin(UV.x * 210.0) * sin(UV.y * 420.0);
	float edge = step(UV.x, 0.09) + step(0.91, UV.x);
	float bars = step(0.5, fract(UV.y * 9.0)) * step(0.42, UV.x) * step(UV.x, 0.58);
	float grey = dot(tint.rgb, vec3(0.3, 0.59, 0.11));
	vec3 dye = mix(vec3(grey), tint.rgb, 0.78);
	vec3 col = mix(dye * 0.62, dye * 0.2, clamp(edge + bars, 0.0, 1.0));
	col *= mix(0.42, 1.12, smoothstep(0.25, 0.7, stain)) * mix(0.62, 1.05, run) * weave;
	ALBEDO = col;
	EMISSION = col * 0.16;
	ROUGHNESS = 0.97;
	float frayed = vn(vec2(UV.x * 17.0, 3.0)) * 0.6 + vn(vec2(UV.x * 41.0, 9.0)) * 0.4;
	float hole = smoothstep(0.74, 0.8, vn(c * 7.0 + 31.0)) * smoothstep(0.3, 0.6, UV.y);
	ALPHA = (1.0 - hole) * step(UV.y, 0.86 + frayed * 0.16);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}"
