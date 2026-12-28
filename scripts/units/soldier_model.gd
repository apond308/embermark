extends Node3D
## Procedurally built and animated soldier. One flat Skeleton3D (no parent bones: every pose is written in model space),
## two skinned meshes (body; arms + weapons, which stay visible in first person), one shared material.
##
## build(class_id, team_color) ; animate(delta, unit) ; play(name) ; muzzle ; set_cloak(b) ; set_first_person(b)
## animate() also accepts null (idle, for menus) or a Dictionary such as {"vel": Vector3 local, "pitch": .., "crouch": true,
## "sprint": true, "air": true, "aim": true, "weapon": 1, "reload": 0..1} for previews.
const Parts := preload("res://scripts/units/soldier_parts.gd")
enum { HIPS, CHEST, HEAD, UAL, FAL, UAR, FAR, THL, SHL, FTL, THR, SHR, FTR, W0, W1, A0, A1, A2, BONES }
const FAR_1 := 45.0
const FAR_2 := 95.0

var muzzle: Node3D
var class_id := ""
var rig := {}
var weapons: Array = []
var first_person := false
var death_dir := Vector3(0, 0, 1)      # local direction the body is pushed when it dies
var death_head := false

static var _mat: ShaderMaterial
static var _cloak_mat: ShaderMaterial
static var _skin: Skin

var _sk: Skeleton3D
var _body: MeshInstance3D
var _view: MeshInstance3D
var _pose: Array[Transform3D] = []
var _aux: Array = []
var _float := false
var _k := 1.0
var _arm_style := ""

# smoothed state
var _t := 0.0
var _phase := 0.0
var _vel := Vector3.ZERO
var _acc := Vector3.ZERO
var _speed := 0.0
var _pitch := 0.0
var _crouch := 0.0
var _air := 0.0
var _sprint := 0.0
var _aim := 0.0
var _ready_w := 1.0            # 1 weapon up, 0 relaxed
var _since_fire := 9.0
var _hip_yaw := 0.0
var _eye := 1.64
var _reload := -1.0
var _wi := 0
var _swap := 1.0
var _hover := 0.0
# one-shot action timers, negative = inactive
var _recoil := 0.0
var _throw := -1.0
var _melee := -1.0
var _melee_len := 0.7
var _melee_side := 1.0
var _roll := -1.0
var _ability := -1.0
var _land := 0.0
var _hit := 0.0
var _hit_dir := Vector3.ZERO
var _dead := -1.0
var _spin := 0.0
var _spin_v := 0.0
var _scatter: Array = []
var _skip := 0.0
var _lod := 1
var _frame := 0
var _flash_shown := 0.0
var _anchor := Vector3(0.45, 0.1, 0.4)

func build(id: String, team_color: Color) -> void:
	class_id = id
	for c in get_children(): c.queue_free()
	var b := Parts.get_build(id)
	rig = b.rig; weapons = b.weapons
	_float = rig.type == "float"; _k = rig.k; _arm_style = rig.style
	_eye = float(rig.height) * 0.91
	if _skin == null: _make_shared()
	_sk = Skeleton3D.new(); add_child(_sk)
	_pose.resize(BONES)
	for i in BONES:
		_sk.add_bone("b%d" % i); _pose[i] = Transform3D.IDENTITY
	_body = _mesh(b.body); _view = _mesh(b.view)
	for m: MeshInstance3D in [_body, _view]: m.set_instance_shader_parameter("team_color", team_color)
	muzzle = Node3D.new(); muzzle.name = "Muzzle"; add_child(muzzle)
	_aux.clear()
	for a: int in rig.aux:
		var d: Dictionary = rig.aux[a]
		_aux.append([a, d.parent, d.at, d.anim, float(d.get("side", 1))])
	_t = randf() * 10.0; _frame = randi() % 8
	animate(0.0, null)

func _mesh(m: ArrayMesh) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); mi.mesh = m; mi.skin = _skin
	_sk.add_child(mi); mi.skeleton = NodePath("..")
	mi.material_override = _mat
	mi.custom_aabb = AABB(Vector3(-2, -0.6, -2), Vector3(4, 4, 4))
	return mi

static func _make_shared() -> void:
	_skin = Skin.new()
	for i in BONES: _skin.add_bind(i, Transform3D.IDENTITY)
	var nt := NoiseTexture2D.new(); nt.width = 256; nt.height = 256; nt.seamless = true
	var fn := FastNoiseLite.new(); fn.seed = 11; fn.frequency = 0.045; fn.fractal_octaves = 5; nt.noise = fn
	_mat = ShaderMaterial.new(); _mat.shader = Shader.new(); _mat.shader.code = SHADER.replace("//ALPHA", ""); _mat.set_shader_parameter("grime", nt)
	_cloak_mat = ShaderMaterial.new(); _cloak_mat.shader = Shader.new()
	_cloak_mat.shader.code = SHADER.replace("//ALPHA", "ALPHA = clamp(0.035 + rim * 0.33 + step(0.985, fract(bp.y * 3.0 - TIME * 0.7)) * 0.2, 0.0, 0.5);")
	_cloak_mat.set_shader_parameter("grime", nt)

const SHADER := "
shader_type spatial;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
instance uniform vec4 team_color = vec4(1.0);
instance uniform float flash = 0.0;
instance uniform float power = 1.0;
varying vec3 bp;
varying flat float mt;
varying float hy;
void vertex() { bp = CUSTOM0.xyz; mt = UV2.x; hy = VERTEX.y; }
void fragment() {
	vec3 base = pow(COLOR.rgb, vec3(2.2));
	base = mix(base, pow(team_color.rgb, vec3(2.2)) * 0.95, UV.y * 0.85);
	vec2 uv = vec2(bp.x + bp.z * 0.93, bp.y + (bp.x - bp.z) * 0.31);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	float n = texture(grime, uv * 1.9).r;
	float fine = texture(grime, uv * 6.0 + 0.37).r;
	ROUGHNESS = 0.95; SPECULAR = 0.3;
	vec3 glow = vec3(0.0);
	if (mt < 0.5) { base *= 0.72 + 0.5 * mix(n, fine, 0.6); }
	else if (mt < 1.5) { float g = texture(grime, vec2(uv.x * 7.0, uv.y * 1.1)).r; base *= 0.5 + 0.95 * g; ROUGHNESS = 0.9; }
	else if (mt < 2.5) { float chip = smoothstep(0.68, 0.74, mix(n, fine, 0.4)); float soot = smoothstep(0.55, 0.25, n);
		base = mix(base * (0.86 + 0.25 * fine), vec3(0.2, 0.19, 0.19), chip * 0.8); base *= 1.0 - soot * 0.45; ROUGHNESS = mix(0.55, 0.4, chip); METALLIC = chip * 0.5; SPECULAR = 0.5; }
	else if (mt < 3.5) { float red = step(base.b * 1.06, base.g); float pat = smoothstep(0.5, 0.85, mix(n, fine, 0.35)) * red;
		base *= 0.72 + 0.5 * fine; base = mix(base, vec3(0.1, 0.32, 0.27), pat * 0.5); METALLIC = 0.55 * (1.0 - pat); ROUGHNESS = mix(0.36, 0.85, pat); SPECULAR = 0.6; }
	else if (mt < 4.5) { float band = 0.5 + 0.5 * sin((bp.y + bp.x * 0.6) * 38.0 + n * 9.0); base *= 0.75 + 0.35 * band * fine + 0.15; ROUGHNESS = 0.3; SPECULAR = 0.55;
		glow = base * (0.14 + rim * 0.9) * power; }
	else if (mt < 5.5) { base *= 0.68 + 0.6 * fine; ROUGHNESS = 0.8; glow = base * rim * 0.12; }
	else { base *= 0.85 + 0.25 * n; ROUGHNESS = 0.34; SPECULAR = 0.5; }
	if (mt < 3.5 && UV.x < 0.5) {
		// field wear: scratches on hard parts, grime in the hollows, mud and frost climbing from the boots, fine relief
		float hard = step(0.5, mt);
		float s1 = texture(grime, vec2(uv.x * 9.0 + uv.y * 4.0, uv.y * 0.55 - uv.x * 0.3)).r;
		float s2 = texture(grime, vec2(uv.y * 8.0 - uv.x * 3.0, uv.x * 0.7 + 0.5)).r;
		float scr = (smoothstep(0.70, 0.76, s1) + smoothstep(0.72, 0.78, s2)) * hard * smoothstep(0.35, 0.6, n);
		base = mix(base, base * 1.5 + 0.05, clamp(scr, 0.0, 1.0) * 0.6);
		base *= mix(0.58, 1.08, smoothstep(0.28, 0.62, n));
		float mud = smoothstep(0.62, 0.02, hy + (n - 0.5) * 0.7);
		base = mix(base, vec3(0.062, 0.052, 0.043) * (0.8 + 0.4 * n), mud * 0.78);
		float rime = smoothstep(0.5, 0.78, n) * smoothstep(0.7, 0.2, hy);
		base = mix(base, vec3(0.42, 0.46, 0.5), rime * 0.16);
		ROUGHNESS = mix(ROUGHNESS, 0.95, mud);
		METALLIC *= 1.0 - mud;
		float h = fine * 0.0016 + n * 0.003 - scr * 0.002;
		vec3 dx = dFdx(VERTEX); vec3 dy = dFdy(VERTEX);
		vec3 r1 = cross(dy, NORMAL); vec3 r2 = cross(NORMAL, dx);
		float det = dot(dx, r1);
		vec3 bent = abs(det) * NORMAL - sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
		if (dot(bent, bent) > 1e-20) { NORMAL = normalize(bent); }
	}
	ALBEDO = mix(base, vec3(1.0, 0.86, 0.74), flash * 0.12);
	EMISSION = base * UV.x * power + glow + vec3(1.0, 0.45, 0.25) * flash * 0.06;
	//ALPHA
}
"

# ------------------------------------------------------------------ controls

func play(n: String) -> void:
	match n:
		"fire": _recoil = minf(_recoil + _kick(), 1.3); _since_fire = 0.0; _spin_v = 26.0
		"reload": _reload = 0.0
		"throw": _throw = 0.0
		"melee":
			_melee = 0.0; _since_fire = 0.0; _melee_side = -_melee_side
			var id: String = weapons[_wi].id; _melee_len = minf(60.0 / float(Data.WEAPONS[id].rpm), 1.0)
		"ability": _ability = 0.0
		"roll": _roll = 0.0
		"jump": _land = -0.35
		"land": _land = 1.0
		"hit": _hit = minf(_hit + 0.6, 1.0)
		"swap": _swap = 0.0; _reload = -1.0
		"die": _start_death()
	_skip = 1.0      # show the start of an action at once, even far away

func _kick() -> float:
	if _wi >= weapons.size(): return 0.4
	var d: Dictionary = Data.WEAPONS[weapons[_wi].id]
	return clampf(14.0 / sqrt(maxf(float(d.rpm), 1.0)) * 0.55, 0.22, 1.1)

func hit_from(local: Vector3) -> void:
	_hit_dir = Vector3(local.x, 0, local.z).normalized()

func set_cloak(b: bool) -> void:
	if _body == null: return
	for m: MeshInstance3D in [_body, _view]:
		m.material_override = _cloak_mat if b else _mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if b else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if first_person: set_first_person(true)

## Takes the arms and gun out of the picture while the player zooms in first person.
var gun_hidden := false
func hide_gun(b: bool) -> void:
	gun_hidden = b
	if _view: _view.visible = not b

func set_first_person(b: bool) -> void:
	first_person = b
	if not b and gun_hidden: hide_gun(false)
	if _body: _body.visible = not b

# ------------------------------------------------------------------ frame

func animate(delta: float, unit = null) -> void:
	if _sk == null: return
	_frame += 1
	if not first_person and _dead < 0.0 and is_inside_tree():
		if _frame % 16 == 0 or delta == 0.0:
			var cam := get_viewport().get_camera_3d()
			if cam:
				var d := cam.global_position.distance_squared_to(global_position)
				_lod = 1 if d < FAR_1 * FAR_1 else (2 if d < FAR_2 * FAR_2 else 4)
				if _lod > 1 and not cam.is_position_in_frustum(global_position + Vector3.UP): _lod = 6
		if _lod > 1 and _skip < 0.5 and _frame % _lod != 0:
			_owed += delta; return
	delta += _owed; _owed = 0.0; _skip = 0.0
	_read(delta, unit)
	_advance(delta)
	if _dead >= 0.0 and _float: _pose_scatter(delta)
	else:
		if _float: _pose_float()
		else: _pose_biped()
		_pose_aux()
		if _dead >= 0.0: _topple()
		elif _roll >= 0.0: _tumble()
	for i in BONES: _sk.set_bone_pose(i, _pose[i])
	if _wi < weapons.size():
		var w: Dictionary = weapons[_wi]
		if w.style == "fists" or w.style == "slabs": muzzle.position = _pose[FAR] * Vector3(0, -rig.fa, 0)
		elif w.style == "twin" and _melee_side > 0.0: muzzle.position = _pose[A0] * (w.muzzle as Vector3)
		else: muzzle.position = _pose[W0 + _wi] * (w.muzzle as Vector3)
	if absf(_hit - _flash_shown) > 0.02:
		_flash_shown = _hit
		_body.set_instance_shader_parameter("flash", _hit); _view.set_instance_shader_parameter("flash", _hit)
var _owed := 0.0

func _read(delta: float, unit) -> void:
	var vel := Vector3.ZERO; var pit := 0.0; var cr := false; var sp := false; var air := false; var aim := false; var wi := _wi; var hov := false
	if unit is Node:
		vel = unit.global_basis.inverse() * unit.velocity if unit.alive else Vector3.ZERO
		pit = unit.pitch; cr = unit.crouching; sp = unit.sprinting; air = not unit.grounded; aim = unit.aiming; wi = unit.weapon_index
		hov = air and not unit.buffs.is_empty() and unit.has_buff("hover")
		_eye = lerpf(_eye, unit.height_now() * 0.91, 1.0 - exp(-delta * 16.0))
		if _reload >= 0.0:
			if unit.is_reloading(): _reload = unit.reload_progress()
			else: _reload = -1.0
	elif unit is Dictionary:
		vel = unit.get("vel", vel); pit = unit.get("pitch", 0.0); cr = unit.get("crouch", false); sp = unit.get("sprint", false)
		air = unit.get("air", false); aim = unit.get("aim", false); wi = unit.get("weapon", 0); hov = unit.get("hover", false); _reload = unit.get("reload", -1.0)
	elif _reload >= 0.0:
		_reload += delta / 2.0
		if _reload > 1.0: _reload = -1.0
	_wi = clampi(wi, 0, weapons.size() - 1)
	var q := 1.0 - exp(-delta * 11.0)
	if delta == 0.0: q = 1.0
	var old := _vel
	_vel = _vel.lerp(Vector3(vel.x, vel.y, vel.z), q)
	if delta > 0.0: _acc = _acc.lerp((_vel - old) / delta, 1.0 - exp(-delta * 6.0))
	_speed = Vector2(_vel.x, _vel.z).length()
	_pitch = lerpf(_pitch, pit, 1.0 - exp(-delta * 25.0) if delta > 0.0 else 1.0)
	if first_person: _pitch = pit
	_crouch = lerpf(_crouch, 1.0 if cr else 0.0, q)
	_sprint = lerpf(_sprint, 1.0 if sp and _speed > 3.0 else 0.0, q)
	_air = lerpf(_air, 1.0 if air else 0.0, 1.0 - exp(-delta * (9.0 if air else 18.0)))
	_aim = lerpf(_aim, 1.0 if aim else 0.0, q)
	_hover = lerpf(_hover, 1.0 if hov else 0.0, q)

func _advance(delta: float) -> void:
	_t += delta; _since_fire += delta
	if _speed > 0.4: _phase = fposmod(_phase + delta * (0.95 + _speed * 0.125) / (0.75 + 0.25 * _k), 1.0)
	else: _phase = lerp_angle(_phase * TAU, 0.0, minf(1.0, delta * 6.0)) / TAU
	_recoil *= exp(-delta * 13.0); _hit = maxf(0.0, _hit - delta * 4.5)
	_land = move_toward(_land, 0.0, delta * 3.6)
	_swap = minf(1.0, _swap + delta / 0.32)
	if _throw >= 0.0: _throw = _tick(_throw, delta / 0.6)
	if _melee >= 0.0: _melee = _tick(_melee, delta / _melee_len)
	if _roll >= 0.0: _roll = _tick(_roll, delta / 0.62)
	if _ability >= 0.0: _ability = _tick(_ability, delta / 0.7)
	if _dead >= 0.0: _dead += delta
	_spin += _spin_v * delta; _spin_v *= exp(-delta * 1.8)
	var up := 1.0 if (_since_fire < 2.5 or _aim > 0.5 or first_person) else 0.0
	_ready_w = move_toward(_ready_w, up, delta * (8.0 if up > 0.5 else 1.6))
	var legs := 0.0
	if _speed > 0.6 and _sprint < 0.5:
		var a := atan2(-_vel.x, -_vel.z)          # angle of travel from forward
		if absf(a) > 1.75: a -= signf(a) * PI     # walk backwards rather than twist round
		legs = clampf(a, -0.85, 0.85)
	_hip_yaw = lerp_angle(_hip_yaw, legs, 1.0 - exp(-delta * 9.0))

func _tick(v: float, d: float) -> float:
	v += d
	return v if v < 1.0 else -1.0

static func _e(p: float, y: float, r := 0.0) -> Basis: return Basis.from_euler(Vector3(p, y, r))

## Two-bone limb from s to t. The bones' local -Z turns toward `pole` (knee front, elbow outside).
func _limb(up: int, lo: int, s: Vector3, t: Vector3, a: float, b: float, pole: Vector3) -> Vector3:
	var d := t - s; var l := d.length(); var n := d / l if l > 0.001 else Vector3.DOWN
	l = clampf(l, absf(a - b) + 0.02, a + b - 0.001)
	var x := (a * a - b * b + l * l) / (2.0 * l); var h := sqrt(maxf(a * a - x * x, 0.0))
	var p := pole - n * n.dot(pole)
	p = p.normalized() if p.length_squared() > 0.0001 else Vector3.FORWARD
	var e := s + n * x + p * h; var end := s + n * l
	_pose[up] = Transform3D(_bone_basis((e - s).normalized(), p), s)
	_pose[lo] = Transform3D(_bone_basis((end - e).normalized(), p), e)
	return end

func _bone_basis(u: Vector3, p: Vector3) -> Basis:
	var y := -u; var z := -(p - y * y.dot(p)); z = z.normalized() if z.length_squared() > 0.0001 else Vector3.BACK
	return Basis(y.cross(z), y, z).orthonormalized()

# ------------------------------------------------------------------ bipeds

func _pose_biped() -> void:
	var leg: float = rig.thigh + rig.shin; var ankle: float = rig.ankle
	var run := clampf(_speed / 6.0, 0.0, 1.45); var ground := 1.0 - _air
	var move := clampf(_speed / 1.5, 0.0, 1.0) * ground
	var ph := _phase * TAU
	var breathe := sin(_t * 1.9) * 0.006
	var dip := maxf(_land, 0.0) * 0.17 * leg
	var hip_y: float = rig.hip - _crouch * leg * 0.4 - dip - 0.02 * leg - move * 0.05 * leg
	hip_y += absf(sin(ph + 0.6)) * 0.055 * leg * minf(run, 1.2) * ground + breathe
	var dying := clampf(_dead / 0.45, 0.0, 1.0) if _dead >= 0.0 else 0.0
	var lie := _smooth((_dead - 0.28) / 0.35) if _dead >= 0.0 else 0.0
	hip_y -= dying * leg * 0.24 * (1.0 - lie)
	var curl := _smooth(sin(maxf(_roll, 0.0) * PI) * 1.5) if _roll >= 0.0 else 0.0
	hip_y = lerpf(hip_y, leg * 0.62, curl)
	var dir := Vector3(_vel.x, 0, _vel.z) / maxf(_speed, 0.01)
	var sway := sin(ph) * 0.022 * minf(run, 1.0) * ground
	var lean_f := -dir.z * _speed * 0.012 * ground + _sprint * 0.16 + float(rig.lean) + _crouch * 0.16     # forward lean
	var lean_s := dir.x * _speed * 0.013 * ground
	var hips := Vector3(sway, hip_y, _crouch * 0.05)
	var hb := _e(-lean_f * 0.45 - _hover * 0.25, _hip_yaw + sin(ph) * 0.09 * move, -lean_s * 0.6 + sin(ph) * 0.045 * move)
	_pose[HIPS] = Transform3D(hb, hips)
	# feet
	var stride := minf(_speed * 0.105, 0.62 * leg) * (1.0 - _crouch * 0.25)
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var p := fposmod(_phase + (0.5 if i == 1 else 0.0), 1.0)
		var stance := 0.56 - 0.17 * minf(run, 1.3)
		var along := 0.0; var lift := 0.0; var toe := 0.0
		if p < stance:
			var q := p / stance; along = 1.0 - 2.0 * q; toe = -maxf(0.0, q - 0.6) * 1.5 + maxf(0.0, 0.2 - q) * 1.4
		else:
			var q := (p - stance) / (1.0 - stance); along = -cos(q * PI); lift = sin(q * PI) * (0.1 + 0.16 * run) * leg * (1.0 + (1.0 - q) * 0.5)
			toe = -0.9 * (1.0 - q) * minf(run, 1.0) + 0.3 * q
		var home := Vector3((float(rig.hipw) + 0.025 * _k) * s, 0, 0)
		# standing guard: left foot leads
		var guard := Vector3(s * 0.035, 0, -0.1 if i == 0 else 0.13) * (1.0 + _crouch * 1.1) * _k
		var f := home + guard * (1.0 - move) + dir * along * stride * move
		f.y = ankle + lift * move
		if i == 1: f.y += _crouch * (1.0 - move) * 0.05
		if _air > 0.01:
			var tuck := Vector3(home.x * 1.1, hip_y - leg * (0.74 if i == 0 else 0.88), (-0.2 if i == 0 else 0.2) * _k)
			tuck = tuck.lerp(Vector3(home.x * 0.9, hip_y - leg * (0.93 if i == 0 else 0.86), 0.24 + sin(_t * 3.0 + i) * 0.05), _hover)
			tuck += Vector3(0, clampf(-_vel.y * 0.012, -0.1, 0.12), 0)
			f = f.lerp(tuck, _air); toe = lerpf(toe, -0.55, _air)
		if dying > 0.0: f = f.lerp(home + Vector3(s * (0.07 + 0.05 * lie), ankle - 0.01, (0.05 + 0.1 * lie) * s), dying); toe = -0.5 * dying
		if curl > 0.0: f = f.lerp(Vector3(home.x, hip_y - leg * 0.3, -0.34 * _k), curl); toe = lerpf(toe, -0.5, curl)
		var socket := hips + hb * Vector3(float(rig.hipw) * s, -0.02, 0)
		var knee := hb * Vector3(s * (0.18 + 0.12 * _crouch), 0, -1)
		var end := _limb(THL if i == 0 else THR, SHL if i == 0 else SHR, socket, f, rig.thigh, rig.shin, knee)
		_pose[FTL if i == 0 else FTR] = Transform3D(_e(toe * (move * (1.0 - _air) + _air + dying), _hip_yaw * 0.8 - s * 0.14, 0), end)
	# torso and head
	var bladed := -0.42 if _style() in ["rifle", "launcher", "bow"] else (-0.15 if _style() != "fists" else 0.0)
	if _style() == "bow": bladed = -0.95 * _ready_w
	bladed *= 1.0 - _sprint * 0.7
	var flinch := _hit_dir * _hit * 0.22
	var cp := -lean_f + _pitch * 0.35 - _land * 0.12 - flinch.z
	cp -= curl * 1.25
	if _throw >= 0.0: cp += sin(_throw * PI * 2.0) * 0.22; bladed += sin(_throw * PI) * -0.3 + _throw * 0.4
	if _melee >= 0.0: bladed += _melee_twist() * _melee_side
	var cb := _e(cp - _recoil * -0.05, bladed - _hip_yaw * 0.1 - sin(ph) * 0.13 * move, -lean_s + flinch.x)
	var chest := hips + hb * (rig.chest as Vector3)
	_pose[CHEST] = Transform3D(cb, chest)
	var idle_look := (1.0 - move) * (1.0 - _ready_w)
	var neck := chest + cb * (rig.neck as Vector3)
	_pose[HEAD] = Transform3D(_e(_pitch * 0.8 - lean_f * 0.25 - flinch.z * 1.5 + sin(_t * 0.7) * 0.04 * idle_look - dying * 0.4 - curl * 1.7, sin(_t * 0.43) * 0.3 * idle_look + bladed * 0.06, flinch.x), neck)
	_arms(chest, cb, hips, hb, ph, move, dying)

func _style() -> String: return weapons[_wi].style

func _melee_twist() -> float:
	if _melee < 0.25: return -0.7 * _melee / 0.25
	if _melee < 0.45: return lerpf(-0.7, 0.75, (_melee - 0.25) / 0.2)
	return lerpf(0.75, 0.0, (_melee - 0.45) / 0.55)

static func _mix3(a: Transform3D, b: Transform3D, w: float) -> Transform3D: return a.interpolate_with(b, clampf(w, 0.0, 1.0))
static func _x(p: Vector3, e: Vector3) -> Transform3D: return Transform3D(Basis.from_euler(e), p)
static func _smooth(v: float) -> float: v = clampf(v, 0.0, 1.0); return v * v * (3.0 - 2.0 * v)

func _arms(chest: Vector3, cb: Basis, hips: Vector3, hb: Basis, ph: float, move: float, dying: float) -> void:
	var sh: Vector3 = rig.sh; var k := _k
	var ua: float = rig.ua; var fa: float = rig.fa
	var sr := chest + cb * sh; var sl := chest + cb * Vector3(-sh.x, sh.y, sh.z)
	var origin := chest + cb * Vector3(0, sh.y, 0)
	if first_person:
		origin = Vector3(0, _eye, 0); var pb := _e(_pitch, 0)
		sr = origin + pb * Vector3(0.24, -0.26, 0.12) * k; sl = origin + pb * Vector3(-0.24, -0.26, 0.12) * k
	var tuck := _smooth(sin(maxf(_roll, 0.0) * PI) * 1.5) if _roll >= 0.0 else 0.0
	var frame := Transform3D(_e(_pitch - tuck * 1.3, 0), origin)         # everything held is posed in this aim frame
	var w: Dictionary = weapons[_wi]; var st: String = w.style
	var bob := Vector3(sin(ph) * 0.012, absf(cos(ph)) * 0.014, 0) * move + Vector3(0, sin(_t * 1.9 + 0.6) * 0.005, 0)
	var up := Transform3D.IDENTITY; var low := Transform3D.IDENTITY; var run := Transform3D.IDENTITY; var fp := Transform3D.IDENTITY
	match st:
		"rifle":
			up = _x(Vector3(0.1, -0.085, -0.25), Vector3.ZERO); low = _x(Vector3(0.14, -0.24, -0.23), Vector3(-0.42, 0.42, 0)); run = _x(Vector3(0.14, -0.25, -0.2), Vector3(0.55, 0.95, 0.25))
			fp = _x(Vector3(0.2, -0.245, -0.47), Vector3(0.015, 0.03, 0)).interpolate_with(_x(Vector3(0.0, -0.185, -0.42), Vector3.ZERO), _aim)
		"launcher":
			up = _x(Vector3(0.23, -0.1, -0.2), Vector3.ZERO); low = _x(Vector3(0.24, -0.14, -0.18), Vector3(0.3, 0.05, 0)); run = _x(Vector3(0.24, -0.16, -0.16), Vector3(0.45, 0.12, 0))
			fp = _x(Vector3(0.27, -0.4, -0.36), Vector3.ZERO).interpolate_with(_x(Vector3(0.2, -0.37, -0.34), Vector3.ZERO), _aim)
		"hip":
			up = _x(Vector3(0.24, -0.38, -0.14), Vector3.ZERO); low = _x(Vector3(0.24, -0.42, -0.12), Vector3(-0.22, 0.12, 0)); run = _x(Vector3(0.22, -0.4, -0.12), Vector3(0.1, 0.5, 0)); fp = _x(Vector3(0.25, -0.34, -0.42), Vector3.ZERO)
		"pistol", "twin":
			up = _x(Vector3(0.06, -0.05, -0.44), Vector3.ZERO); low = _x(Vector3(0.12, -0.27, -0.3), Vector3(-0.6, 0.15, 0)); run = _x(Vector3(0.24, -0.3, -0.1 + sin(ph) * 0.14), Vector3(0.5, 0.0, 0))
			fp = _x(Vector3(0.16, -0.17, -0.46), Vector3.ZERO).interpolate_with(_x(Vector3(0.0, -0.12, -0.44), Vector3.ZERO), _aim)
			if st == "twin":
				up = _x(Vector3(0.21, -0.12, -0.38), Vector3(0, 0.06, 0)); low = _x(Vector3(0.27, -0.42, -0.14), Vector3(-0.7, -0.12, 0)); run = _x(Vector3(0.3, -0.42, 0.05 + sin(ph) * 0.16), Vector3(-0.9, -0.3, 0)); fp = _x(Vector3(0.2, -0.18, -0.4), Vector3.ZERO)
		"bow":
			up = _x(Vector3(-0.08, 0.0, -0.5), Vector3(0, 0, -0.22)); low = _x(Vector3(-0.2, -0.4, -0.26), Vector3(-0.75, 0.25, -0.5)); run = _x(Vector3(-0.28, -0.4, -0.1), Vector3(-1.0, 0.2, -0.4)); fp = _x(Vector3(-0.08, -0.08, -0.5), Vector3(0, 0, -0.3))
		"maul":
			up = _x(Vector3(0.34, -0.42, -0.16), Vector3(1.1, -0.45, 0)); low = _x(Vector3(0.36, -0.42, -0.08), Vector3(1.75, -0.2, -0.3)); run = _x(Vector3(0.12, -0.38, -0.14), Vector3(0.6, 1.0, 0)); fp = _x(Vector3(0.44, -0.42, -0.35), Vector3(0.95, 0.12, -0.25))
		"chain":
			up = _x(Vector3(0.32, -0.2, -0.24), Vector3(0.4, -0.2, 0)); low = _x(Vector3(0.36, -0.42, -0.02), Vector3(-0.9, -0.2, 0)); run = low; fp = _x(Vector3(0.28, -0.2, -0.4), Vector3(0.3, 0, 0))
	for x: int in 1: # scale held offsets to the rig
		up.origin *= k; low.origin *= k; run.origin *= k
		if k > 1.2: fp.origin *= 1.1
	var hold := fp if first_person else _mix3(low, up, _smooth(_ready_w))
	hold = _mix3(hold, run, _sprint * (0.75 if first_person else 1.0) * (1.0 - clampf(1.0 - _since_fire * 4.0, 0.0, 1.0)))
	hold.origin += bob
	# recoil, reload tilt, weapon swap, ability gesture
	var heavy := 1.6 if st in ["launcher", "hip"] else 1.0
	hold.origin += Vector3(0, 0.012, 0.075 * heavy) * _recoil * k; hold.basis = hold.basis * _e(_recoil * 0.1, 0)
	var rl := sin(clampf(_reload, 0.0, 1.0) * PI) if _reload >= 0.0 else 0.0
	var rls := _smooth(rl * 1.8)
	if rls > 0.0: hold.origin += Vector3(-0.02, -0.07, 0.03) * rls; hold.basis = hold.basis * _e(0.35 * rls, 0.25 * rls, -0.55 * rls)
	var sw := 1.0 - _smooth(_swap)
	if sw > 0.0: hold.origin += Vector3(0.05, -0.3, 0.12) * sw * k; hold.basis = hold.basis * _e(-1.1 * sw, 0)
	var gesture := sin(maxf(_ability, 0.0) * PI) if _ability >= 0.0 else 0.0
	var pr := cb * Vector3(0.75, -1, 0.35); var pl := cb * Vector3(-0.8, -1, 0.2)       # elbow directions
	var fists := st == "fists" or st == "slabs"
	if fists:
		_fists(frame, sr, sl, ua, fa, pr, pl, ph, move, gesture, dying); return
	if st == "maul": hold = _maul(hold)
	if st == "chain": hold = _chain(hold)
	var wt := frame * hold
	if dying > 0.0: wt = _mix3(wt, Transform3D(cb * _e(-0.6, 0.6, 0.8), chest + cb * Vector3(0.35, 0.05, -0.3) * k), dying)
	# throwing moves the weapon to the off hand
	var th := _throw
	if th >= 0.0:
		var hh := sin(th * PI); wt.origin += cb * Vector3(-0.2, -0.16, 0.06) * hh * k; wt.basis = wt.basis * _e(0.5 * hh, 0.35 * hh)
	_pose[W0 + _wi] = wt
	if weapons.size() > 1:
		if _wi == 0: _pose[W1] = Transform3D(hb * _e(-1.45, 0.0), hips + hb * Vector3(float(rig.hipw) + 0.1, 0.02, -0.02))
		else:
			var zz := 0.19 if weapons[0].style != "launcher" else 0.26
			_pose[W0] = Transform3D(cb * _e(1.35, 0.0, 0.0) * Basis(Vector3.BACK, 0.5), chest + cb * Vector3(0.12, 0.12, zz + 0.14))
	var hr := wt.origin; var hl := wt * (w.lg as Vector3)
	if st == "bow":
		hl = wt.origin; var draw := clampf(1.0 - _recoil * 1.6, 0.0, 1.0) * _ready_w
		hr = wt * Vector3(0, 0.02, 0.14 + 0.3 * draw * (1.0 - _sprint))
		if _ready_w < 0.4 or _sprint > 0.5: hr = hr.lerp(chest + cb * Vector3(0.3, -0.06, -0.08 + sin(ph) * 0.2 * move), 1.0 - _ready_w * (1.0 - _sprint))
		pr = cb * Vector3(1, 0.15, 0.6)
	elif st == "twin":
		var m := hold; m.origin.x = -m.origin.x; m.basis = Basis.from_euler(m.basis.get_euler() * Vector3(1, -1, -1))
		var lt := frame * m; _pose[A0] = lt; hl = lt.origin
	elif st == "chain":
		hl = chest + cb * Vector3(-0.34, -0.12, -0.12 + sin(ph) * 0.2 * move) * k
		if _melee >= 0.0: hl = hl.lerp(chest + cb * Vector3(-0.5, 0.3, -0.2) * k, sin(_melee * PI))
	elif st == "pistol" and (_sprint > 0.5 or (_ready_w < 0.3 and not first_person)):
		hl = chest + cb * Vector3(-0.3, -0.12, -0.06 - sin(ph) * 0.24 * maxf(_sprint, move * 0.4))
	if rls > 0.0 and st != "bow":     # off hand: belt, magazine, back to the grip
		var belt := hips + hb * Vector3(-0.16, 0.08, -0.14) * k; var mag := wt * Vector3(0, -0.06, -0.12)
		var q := _reload
		var at := belt.lerp(mag, _smooth((q - 0.32) / 0.25)) if q > 0.3 else hl.lerp(belt, _smooth(q / 0.25))
		if q > 0.72: at = mag.lerp(hl, _smooth((q - 0.72) / 0.25))
		hl = at
	if th >= 0.0:
		# wind up behind the head, whip forward, follow through
		var a := chest + cb * Vector3(0.38, sh.y - 0.1, -0.1) * k; var back := chest + cb * Vector3(0.36, sh.y + 0.26, 0.26) * k; var fwd := chest + cb * Vector3(0.1, sh.y + 0.2, -0.52) * k; var down := chest + cb * Vector3(-0.08, sh.y - 0.3, -0.42) * k
		if th < 0.3: hr = a.lerp(back, _smooth(th / 0.3))
		elif th < 0.5: hr = back.lerp(fwd, _smooth((th - 0.3) / 0.2))
		elif th < 0.7: hr = fwd.lerp(down, _smooth((th - 0.5) / 0.2))
		else: hr = down.lerp(hr, _smooth((th - 0.7) / 0.3))
		pr = cb * Vector3(1, -0.2, 0.2)
	if gesture > 0.0 and th < 0.0: hl = hl.lerp(frame * (Vector3(-0.28, 0.08, -0.5) * k), _smooth(gesture * 1.4))
	if dying > 0.0:
		var dz := 0.12 if death_dir.z >= 0.0 else -0.16       # arms settle on whichever side meets the ground
		hr = hr.lerp(chest + cb * Vector3(0.6, 0.5, dz) * k, dying); hl = hl.lerp(chest + cb * Vector3(-0.56, 0.02, dz) * k, dying)
		pr = pr.lerp(cb * Vector3(0.6, -1, signf(dz) * 0.4), dying); pl = pl.lerp(cb * Vector3(-1, 0.2, signf(dz) * 0.4), dying)
	_limb(UAR, FAR, sr, hr, ua, fa, pr)
	var lh := _limb(UAL, FAL, sl, hl, ua, fa, pl)
	if st == "twin" and dying > 0.0: _pose[A0] = Transform3D(_pose[FAL].basis * _e(-PI / 2, 0), lh)

func _maul(rest: Transform3D) -> Transform3D:
	if _melee < 0.0: return rest
	var s := _melee_side; var k := _k
	var wind := _x(Vector3(0.2 * s, 0.1, 0.02) * k, Vector3(2.0, -0.5 * s, 0)); var hit := _x(Vector3(-0.04 * s, -0.36, -0.36) * k, Vector3(-0.5, 0.25 * s, 0)); var thru := _x(Vector3(-0.14 * s, -0.42, -0.24) * k, Vector3(-0.85, 0.7 * s, 0))
	if _melee < 0.2: return _mix3(rest, wind, _smooth(_melee / 0.2))
	if _melee < 0.36:
		var q := (_melee - 0.2) / 0.16; var m := _mix3(wind, hit, q * q)
		m.basis = _e(lerpf(2.0, -0.5, q * q), lerpf(-0.5, 0.25, q) * s); return m
	if _melee < 0.55: return _mix3(hit, thru, _smooth((_melee - 0.36) / 0.19))
	var b := _smooth((_melee - 0.55) / 0.45); var r := _mix3(thru, rest, b)
	return r

func _chain(rest: Transform3D) -> Transform3D:
	if _melee < 0.0: return rest
	var s := _melee_side; var a := _x(Vector3(0.45 * s + 0.1, 0.22, 0.1), Vector3(0.5, -1.2 * s, 0)); var b := _x(Vector3(0.05, -0.02, -0.58), Vector3(0, 0, 0)); var c := _x(Vector3(-0.3 * s + 0.1, -0.12, -0.36), Vector3(0, 1.1 * s, 0))
	if _melee < 0.18: return _mix3(rest, a, _smooth(_melee / 0.18))
	if _melee < 0.34: return _mix3(a, b, (_melee - 0.18) / 0.16)
	if _melee < 0.5: return _mix3(b, c, (_melee - 0.34) / 0.16)
	return _mix3(c, rest, _smooth((_melee - 0.5) / 0.5))

func _fists(frame: Transform3D, sr: Vector3, sl: Vector3, ua: float, fa: float, pr: Vector3, pl: Vector3, ph: float, move: float, gesture: float, dying: float) -> void:
	var y := -0.5 + 0.16 * _ready_w
	var r := Vector3(sr.x, y * _k + sr.y - frame.origin.y, -0.16 - 0.1 * _ready_w); var l := Vector3(-r.x, r.y, r.z)
	r.x += 0.06; l.x -= 0.06
	if first_person: r = Vector3(0.5, -0.42, -0.95); l = Vector3(-0.5, -0.42, -0.95)
	r.z -= sin(ph) * 0.2 * move; l.z += sin(ph) * 0.2 * move
	var slam := _style() == "slabs"
	if _melee >= 0.0:
		var m := _melee
		for i in 2:
			var s := 1.0 if i == 0 else -1.0
			if not slam and s != _melee_side: continue
			var rest := r if i == 0 else l
			var wind := Vector3(sr.x * s * 1.05, 0.05, 0.42) if not slam else Vector3(sr.x * 0.8 * s, 0.85, 0.1)
			var hit := Vector3(0.12 * s, -0.12, -1.0) if not slam else Vector3(0.24 * s, -0.55, -0.86)
			var p := rest
			if m < 0.24: p = rest.lerp(wind, _smooth(m / 0.24))
			elif m < 0.4: p = wind.lerp(hit, pow((m - 0.24) / 0.16, 1.6))
			elif m < 0.56: p = hit
			else: p = hit.lerp(rest, _smooth((m - 0.56) / 0.44))
			if i == 0: r = p
			else: l = p
	if gesture > 0.0: r = r.lerp(Vector3(0.6, 0.55, -0.3), gesture); l = l.lerp(Vector3(-0.6, 0.55, -0.3), gesture)
	if dying > 0.0: r = r.lerp(Vector3(0.75, -0.9, 0.1), dying); l = l.lerp(Vector3(-0.75, -0.9, 0.1), dying)
	_limb(UAR, FAR, sr, frame * r, ua, fa, pr); _limb(UAL, FAL, sl, frame * l, ua, fa, pl)
	_pose[W0] = Transform3D(frame.basis, _pose[FAR] * Vector3(0, -fa, 0))

# ------------------------------------------------------------------ floating crystal bodies

func _pose_float() -> void:
	var k := _k; var sh: Vector3 = rig.sh
	var bob := sin(_t * 1.7) * 0.045
	var hip_y: float = rig.hip + bob - _crouch * 0.38 - maxf(_land, 0.0) * 0.14 + _air * 0.06 - move_dip()
	var lf := -_vel.z * 0.04 - _acc.z * 0.006 + float(rig.lean) + _sprint * 0.16; var ls := _vel.x * 0.035 + _acc.x * 0.005
	lf = clampf(lf, -0.5, 0.65); ls = clampf(ls, -0.4, 0.4)
	var flinch := _hit_dir * _hit * 0.3
	var hb := _e(-lf * 0.6, _hip_yaw * 0.4, -ls * 0.7); var hips := Vector3(0, hip_y, 0)
	_pose[HIPS] = Transform3D(hb, hips)
	var twist := 0.0
	if _melee >= 0.0: twist = 0.0
	var ab := 1.0 + (sin(maxf(_ability, 0.0) * PI) * 0.35 if _ability >= 0.0 else 0.0)       # shards flare outward on ability use
	var rb := sin(clampf(_reload, 0.0, 1.0) * PI) if _reload >= 0.0 else 0.0
	var cb := _e(-lf + _pitch * 0.25 - flinch.z, -0.12 + twist, -ls + flinch.x)
	var chest := hips + hb * (rig.chest as Vector3) + Vector3(0, sin(_t * 1.7 - 0.5) * 0.015, 0)
	_pose[CHEST] = Transform3D(cb, chest)
	_pose[HEAD] = Transform3D(_e(-lf * 0.4 + _pitch * 0.7, sin(_t * 0.5) * 0.25 * (1.0 - _ready_w), flinch.x), chest + cb * ((rig.neck as Vector3) * ab) + Vector3(0, sin(_t * 1.7 - 1.0) * 0.022, 0))
	# trailing shards lag behind the motion
	var drag := Vector3(-_vel.x, 0, -_vel.z) * 0.035
	for i in 2:
		var s := -1.0 if i == 0 else 1.0; var w := _t * 2.1 + i * 2.0 + _phase * TAU * 0.0
		var a := hips + hb * Vector3(float(rig.hipw) * s * ab, -0.1, 0.02) + Vector3(0, sin(w) * 0.02, 0)
		var swing := sin(_phase * TAU + i * PI) * minf(_speed * 0.05, 0.35)
		var tb := _e(clampf(-drag.z * 2.2 + swing, -1.1, 1.1) - 0.12, 0, clampf(drag.x * 2.2, -0.8, 0.8) + s * 0.1)
		_pose[THL if i == 0 else THR] = Transform3D(tb, a)
		var b := a + tb * Vector3(0, -float(rig.thigh) * (1.0 - _crouch * 0.4), 0) + drag * 0.5 + Vector3(0, sin(w - 0.7) * 0.02, 0)
		_pose[SHL if i == 0 else SHR] = Transform3D(_e(clampf(-drag.z * 3.4 + swing * 0.6, -1.3, 1.3) - 0.2, 0, clampf(drag.x * 3.0, -1.0, 1.0)), b)
		_pose[FTL if i == 0 else FTR] = Transform3D(Basis.IDENTITY, b)
	var sr := chest + cb * Vector3(sh.x * ab, sh.y, sh.z) + Vector3(0, sin(_t * 1.9) * 0.02, 0); var sl := chest + cb * Vector3(-sh.x * ab, sh.y, sh.z) + Vector3(0, sin(_t * 1.9 + 1.6) * 0.02, 0)
	var origin := chest + cb * Vector3(0, sh.y, 0)
	if first_person: origin = Vector3(0, _eye, 0); sr = origin + _e(_pitch, 0) * Vector3(0.3, -0.24, 0.0); sl = origin + _e(_pitch, 0) * Vector3(-0.3, -0.24, 0.0)
	var frame := Transform3D(_e(_pitch, 0), origin)
	var pr := cb * Vector3(0.8, -1, 0.3); var pl := cb * Vector3(-0.8, -1, 0.3)
	if _style() == "slabs":
		_fists(frame, sr, sl, rig.ua, rig.fa, pr, pl, _phase * TAU, clampf(_speed / 6.0, 0.0, 1.0), sin(maxf(_ability, 0.0) * PI), 0.0); return
	var up := _x(Vector3(0.2, -0.16, -0.34), Vector3.ZERO); var low := _x(Vector3(0.27, -0.26, -0.2), Vector3(-0.25, 0.2, 0)); var run := _x(Vector3(0.3, -0.2, -0.05), Vector3(0.35, 0.1, 0))
	var hold := _mix3(low, up, _smooth(_ready_w))
	if first_person: hold = _x(Vector3(0.19, -0.2, -0.42), Vector3.ZERO).interpolate_with(_x(Vector3(0, -0.15, -0.36), Vector3.ZERO), _aim)
	hold = _mix3(hold, run, _sprint * 0.8)
	hold.origin += Vector3(0, sin(_t * 2.3) * 0.012, 0.09 * _recoil); hold.basis = hold.basis * _e(_recoil * 0.12, 0)
	if rb > 0.0: hold.origin += Vector3(-0.08, 0.05, 0) * rb; hold.basis = hold.basis * _e(0.0, 0.0, _smooth(_reload) * TAU)
	var sw := 1.0 - _smooth(_swap)
	if sw > 0.0: hold.origin += Vector3(0.1, -0.25, 0.25) * sw; hold.basis = hold.basis * _e(-1.4 * sw, 0)
	var wt := frame * hold
	_pose[W0 + _wi] = wt
	if weapons.size() > 1:
		if _wi == 0: _pose[W1] = Transform3D(hb * _e(-1.4, 0), hips + hb * Vector3(0.24, 0.0, 0.04) + Vector3(0, sin(_t * 1.4) * 0.015, 0))
		else: _pose[W0] = Transform3D(cb * _e(1.35, 0) * Basis(Vector3.BACK, 0.5), chest + cb * Vector3(0.14, 0.2, 0.34))
	var gap := cb.x * 0.035
	var hr := wt.origin + gap; var hl := wt * (w_lg()) - gap
	if rb > 0.0: hl = hl.lerp(wt.origin + _e(0, _reload * TAU * 2.0) * Vector3(0.2, 0.04, 0), _smooth(rb * 1.6))
	if _throw >= 0.0:
		var q := _throw; var back := chest + cb * Vector3(0.42, sh.y + 0.32, 0.3); var fwd := chest + cb * Vector3(0.1, sh.y + 0.12, -0.75)
		hr = hr.lerp(back, _smooth(q / 0.3)) if q < 0.3 else (back.lerp(fwd, _smooth((q - 0.3) / 0.2)) if q < 0.5 else fwd.lerp(hr, _smooth((q - 0.5) / 0.5)))
	if _ability >= 0.0: hl = hl.lerp(frame * Vector3(-0.35, 0.15, -0.5), sin(_ability * PI))
	# hands hover free of the shoulders, so no elbows: just point each shard at its target
	_free(UAR, sr, sr + cb * Vector3(0.12, -1, -0.15)); _free(UAL, sl, sl + cb * Vector3(-0.12, -1, -0.15))
	_free(FAR, hr + (sr - hr).normalized() * 0.2, hr); _free(FAL, hl + (sl - hl).normalized() * 0.2, hl)

func move_dip() -> float: return minf(_speed * 0.008, 0.07)
func w_lg() -> Vector3: return weapons[_wi].lg
func _free(b: int, at: Vector3, to: Vector3) -> void: _pose[b] = Transform3D(_bone_basis((to - at).normalized(), Vector3.FORWARD), at)

# ------------------------------------------------------------------ attachments

func _pose_aux() -> void:
	for a: Array in _aux:
		var par := _pose[a[1]]; var at: Vector3 = par * (a[2] as Vector3); var b := par.basis
		match a[3]:
			"cape":
				var back := clampf(0.08 + maxf(-_vel.z, 0.0) * 0.095 - maxf(_vel.z, 0.0) * 0.02 + _air * 0.35 + _crouch * 0.25, 0.0, 1.25)
				var fl := sin(_t * (3.0 + _speed) ) * (0.025 + _speed * 0.009)
				_pose[a[0]] = Transform3D(Basis(Vector3.UP, b.get_euler().y * 0.7) * _e(-back - fl, 0, clampf(-_vel.x * 0.05, -0.4, 0.4) + fl * 0.4), at)
			"wing":
				var s: float = a[4]; var busy := maxf(_hover, _air * 0.5)
				var fold := lerpf(0.95, 0.0, busy) - _sprint * 0.2 * (1.0 - busy); var beat := sin(_t * 34.0) * 0.34 * _hover + sin(_t * 1.6) * 0.03
				_pose[a[0]] = Transform3D(b * _e(0.0, -s * (0.5 * (1.0 - busy) + 0.12), -s * (fold + beat)), at)
			"spinz": _pose[a[0]] = Transform3D(b * _e(0, 0, _t * 0.5 + _recoil * 0.6), at)
			"spiny": _pose[a[0]] = Transform3D(b * _e(0, _t * 1.8, 0), at)
			"orbit": _pose[a[0]] = Transform3D(_e(sin(_t) * 0.12, _t * 1.3, 0), at + Vector3(0, sin(_t * 1.3) * 0.04, 0))
			"sway": _pose[a[0]] = Transform3D(_e(clampf(_vel.z * 0.06, -0.55, 0.4) + sin(_t * 1.3) * 0.03, sin(_t * 0.6) * 0.14, clampf(-_vel.x * 0.05, -0.4, 0.4)), at)
			"tail": _pose[a[0]] = Transform3D(b * _e(-0.1 - minf(_speed * 0.05, 0.5) + _crouch * 0.3, sin(_t * 2.2 + _phase * TAU) * (0.16 + _speed * 0.03), 0), at)
			"barrel": _pose[a[0]] = Transform3D(b * Basis(Vector3.BACK, _spin), at)
			"anchor":
				var target := Vector3(0.5, 0.09, 0.45) + Vector3(sin(_phase * TAU) * 0.06, 0, 0) * minf(_speed, 1.0)
				if _dead < 0.0 and (_speed > 1.0 or _air > 0.3) and _melee < 0.0: target = at + Vector3(0.18 + sin(_t * 6.0) * 0.06, -0.62, 0.25)
				if _melee >= 0.0:
					var m := _melee; var s := _melee_side; var ang := lerpf(-1.9, 1.5, clampf((m - 0.14) / 0.36, 0.0, 1.0)) * s; var rad := 3.3 * sin(clampf(m / 0.62, 0.0, 1.0) * PI)
					target = target.lerp(Vector3(-sin(-ang) * rad, _eye * 0.62 + sin(_pitch) * rad, -cos(ang) * rad), _smooth(minf(m / 0.14, (1.0 - m) / 0.35)))
				_anchor = target if _melee >= 0.0 else _anchor.lerp(target, 0.25)
				var d := _anchor - at; var l := maxf(d.length(), 0.05); var bs := _aim_basis(d / l)
				var flat := Vector3(d.x, 0.0, d.z + 0.02).normalized()
				_pose[A0] = Transform3D(_aim_basis(flat) if _anchor.y < 0.2 else bs, _anchor); _pose[A1] = Transform3D(Basis(bs.x, bs.y, bs.z * l), at)
			_: pass

func _aim_basis(d: Vector3) -> Basis:
	var u := Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT
	return Basis.looking_at(d, u)

# ------------------------------------------------------------------ whole-body motions

func _tumble() -> void:
	# the body is already curled up by the pose code; spin it around its middle and keep it on the ground
	var a := -TAU * _smooth(_roll); var drop := _smooth(sin(_roll * PI) * 1.5); var axis := Vector3(1, 0, 0)
	if _speed > 1.0: axis = Vector3(-_vel.z, 0, _vel.x).normalized()
	var leg: float = rig.thigh + rig.shin
	var c := Vector3(0, leg * 0.74, -0.12 * _k) if not _float else Vector3(0, float(rig.hip) * 0.9, 0)
	var g := Basis(axis, a); var to := Vector3(0, lerpf(c.y, 0.46 * _k, drop), 0)
	for i in BONES:
		var p := _pose[i]
		_pose[i] = Transform3D(g * p.basis if a_chain(i) else (g * p.basis).orthonormalized(), g * (p.origin - c) + to + Vector3(0, 0, c.z) * (1.0 - drop))

func _start_death() -> void:
	if _dead >= 0.0: return
	_dead = 0.0; _throw = -1.0; _melee = -1.0; _roll = -1.0; _ability = -1.0; _reload = -1.0
	if death_dir == Vector3.ZERO: death_dir = Vector3(0, 0, 1)
	if not _float: return
	for i in BONES:
		var out := _pose[i].origin - Vector3(0, float(rig.hip), 0)
		var v := Vector3(out.x, 0, out.z) * 3.0 + death_dir * randf_range(0.6, 2.4) + Vector3(randf_range(-1, 1), randf_range(0.6, 3.2), randf_range(-1, 1))
		_scatter.append([v, Vector3(randf_range(-7, 7), randf_range(-5, 5), randf_range(-7, 7)), randf_range(0.05, 0.12) * _k])

func _topple() -> void:
	# fall as a hinged body in the pushed direction, small bounce, then lie still
	var speed := 0.52 if death_head else 0.68
	var q := clampf(_dead / speed, 0.0, 1.0); var a := q * q * 1.5
	if _dead > speed: a = 1.5 - sin(clampf((_dead - speed) / 0.22, 0.0, 1.0) * PI) * 0.09
	var axis := Vector3.UP.cross(death_dir).normalized()
	if axis.length_squared() < 0.5: axis = Vector3.RIGHT
	var g := Basis(axis, a); var rest := (0.13 + 0.05 * _k) * _k * sin(minf(a, PI / 2))
	var fade := clampf(1.0 - _dead / 1.2, 0.0, 1.0)
	for i in BONES:
		var p := _pose[i]
		if i == W0 and _style() != "fists" and _style() != "slabs":      # the weapon drops separately
			var land := Vector3(0.75, 0.06, -0.25) * _k; var s := _smooth(_dead / 0.6)
			_pose[i] = Transform3D((p.basis.orthonormalized().slerp(Basis.from_euler(Vector3(0, 0.9, PI / 2)), s)), p.origin.lerp(land, s)); continue
		p = Transform3D(g * p.basis if a_chain(i) else (g * p.basis).orthonormalized(), g * p.origin + Vector3(0, rest, 0))
		p.origin.y = maxf(p.origin.y, 0.07)
		_pose[i] = p
	for a_: Array in _aux:                                                    # keep parts that belong to the weapon with it
		if a_[1] == W0 and a_[3] == "barrel": _pose[a_[0]] = Transform3D(_pose[W0].basis, _pose[W0] * (a_[2] as Vector3))
	_dim(fade)

## The stretched chain is the one bone whose length scale must survive.
func a_chain(i: int) -> bool: return i == A1 and _arm_style == "chain"

func _pose_scatter(delta: float) -> void:
	for i in BONES:
		var s: Array = _scatter[i]; var p := _pose[i]; var v: Vector3 = s[0]; var w: Vector3 = s[1]
		if v == Vector3.ZERO: continue
		v.y -= 13.0 * delta; p.origin += v * delta
		if w.length_squared() > 0.01: p.basis = (Basis(w.normalized(), w.length() * delta) * p.basis).orthonormalized()
		if p.origin.y < s[2]:
			p.origin.y = s[2]
			if absf(v.y) < 1.2: v = Vector3.ZERO; w = Vector3.ZERO
			else: v = Vector3(v.x * 0.55, -v.y * 0.35, v.z * 0.55); w *= 0.5
		s[0] = v; s[1] = w; _pose[i] = p
	_dim(clampf(1.0 - _dead / 1.6, 0.0, 1.0))

func _dim(v: float) -> void:
	_body.set_instance_shader_parameter("power", v); _view.set_instance_shader_parameter("power", v)
