extends CharacterBody3D
## Drivable vehicle: hover, tracked, walker and flyer. Riders write `cmd`; this script moves, aims, fires, rams, burns and wrecks.
## All aim angles in cmd (aim_*, gunner_*) are WORLD yaw/pitch in radians, like Unit.yaw/pitch. Origin = ground contact point.
## Flyers with a human driver also bank toward aim_yaw when steer is idle, and climb or dive with aim_pitch when lift is idle.

const MODEL_PATH := "res://scripts/vehicles/vehicle_model.gd"
const LAYER_WORLD := 1
const LAYER_UNITS := 2
const LAYER_VEHICLES := 4
const GRAVITY := 22.0
const CLEARANCE := 0.45              ## hull bottom above the ground, so kerbs and rough terrain pass underneath
const STEP_UP := 1.1                 ## ground probes start this far above the origin
const MAX_SLOPE := 0.72              ## radians
const EXIT_ALTITUDE := 3.5           ## flyers must be this low before anyone may climb out
const WRECK_TIME := 9.0
const RAM_SPEED := 5.0
const DUST := {"concord": Color("8f9aa2"), "syndicate": Color("6d7073"), "choir": Color("9a9cb4"), "tidebound": Color("7f8d90")}
const NEUTRAL_CMD := {"throttle": 0.0, "steer": 0.0, "lift": 0.0, "fire": false, "alt_fire": false, "aim_yaw": 0.0, "aim_pitch": 0.0,
	"gunner_fire": false, "gunner_yaw": 0.0, "gunner_pitch": 0.0, "boost": false}
## [yaw limit, pitch down, pitch up, slew rad/s] in vehicle space
const DRIVER_ARC := {"scout": [1.9, -0.45, 0.6, 7.0], "heavy": [PI, -0.22, 0.5, 1.9], "flyer": [0.55, -0.75, 0.45, 6.0]}
const GUNNER_ARC := [PI, -0.4, 1.0, 5.5]

static var _smoke_mesh: QuadMesh
static var _smoke_mats := {}

var match                                        ## the Match node
var vid := ""
var def := {}
var team := -1
var hp := 1.0
var max_hp := 1.0
var alive := true
var seats: Array = []
var yaw := 0.0
var pitch := 0.0
var roll := 0.0
var aim_yaw := 0.0                               ## where the driver's guns really point (world)
var aim_pitch := 0.0
var gunner_yaw := 0.0
var gunner_pitch := 0.0
var cmd := NEUTRAL_CMD.duplicate()
var pad = null
var model: Node3D
var forward_speed := 0.0                         ## signed, m/s
var yaw_rate := 0.0                              ## rad/s, left positive
var altitude := 0.0
var landed := true
var boost_energy := 100.0
var last_attacker = null
var nid := 0                                      ## number shared by all computers in an online battle
var remote := false                              ## driven on another computer; `track` holds what it reports
var track: RefCounted = preload("res://scripts/net/track.gd").new()
var last_hit_time := -100.0

var _t := 0.0
var _start := Transform3D.IDENTITY
var _grounded := true
var _was_grounded := true
var _ground_y := 0.0
var _tilt := Vector2.ZERO
var _aim_l := Vector2.ZERO
var _gun_l := Vector2.ZERO
var _cool := [0.0, 0.0, 0.0]
var _barrel := 0
var _sway := Vector2.ZERO
var _boosting := false
var _drop_v := 0.0
var _rammed := {}
var _hull_hits := {}
var _ray := PhysicsRayQueryParameters3D.new()
var _shape: CollisionShape3D
var _smoke: GPUParticles3D
var _fire: GPUParticles3D
var _dust: GPUParticles3D
var _dead_for := 0.0
var _crashed := false
var _wreck_spin := 0.0
var _idle_ticks := 0

# ------------------------------------------------------------------ set-up

func setup(m, vehicle_id: String, team_: int, pos: Vector3, yaw_: float) -> void:
	self.match = m; vid = vehicle_id; def = Data.VEHICLES[vid]; team = team_
	max_hp = def.hp; hp = max_hp; yaw = yaw_; aim_yaw = yaw_; gunner_yaw = yaw_
	seats = []; seats.resize(int(def.seats))
	cmd.aim_yaw = yaw_; cmd.gunner_yaw = yaw_
	_start = Transform3D(Basis.from_euler(Vector3(0, yaw_, 0)), pos + Vector3.UP * 0.15)
	transform = _start
	collision_layer = LAYER_VEHICLES; collision_mask = LAYER_WORLD | LAYER_VEHICLES
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING; wall_min_slide_angle = 0.0; safe_margin = 0.04; max_slides = 5
	name = "%s_%d" % [vid, get_instance_id() % 100000]

func _ready() -> void:
	add_to_group("vehicles")
	var size: Vector3 = def.size; var box := BoxShape3D.new()
	var low := 0.25 if def.move == "flyer" else CLEARANCE
	box.size = Vector3(size.x * (0.6 if def.move == "flyer" else 0.94), size.y - low, size.z * 0.94)
	_shape = CollisionShape3D.new(); _shape.shape = box; _shape.position.y = low + box.size.y * 0.5; add_child(_shape)
	model = load(MODEL_PATH).new(); model.driven = true; add_child(model)
	model.build(vid, _team_color())
	_ray.collision_mask = LAYER_WORLD; _ground_y = global_position.y
	_smoke = _puffs(14, 2.6, Color(0.1, 0.1, 0.11, 0.62), 0.7, 2.6, 2.4); _smoke.position = model.smoke_point; add_child(_smoke)
	_fire = _puffs(12, 0.55, Color(1.0, 0.45, 0.12, 0.9), 0.55, 0.15, 2.8, true); _fire.position = model.smoke_point; add_child(_fire)
	if def.move != "flyer":
		var dc: Color = DUST.get(def.faction, Color("8d8a84")); dc.a = 0.3
		_dust = _puffs(14, 1.3, dc, 0.6, 2.2, 0.7); _dust.position = Vector3(0, 0.2, size.z * 0.42); add_child(_dust)

func _team_color() -> Color:
	if match != null and match.has_method("team_color"): return match.team_color(team)
	return Data.FACTIONS[def.faction].color

func _puffs(amount: int, life: float, col: Color, s0: float, s1: float, rise: float, add := false) -> GPUParticles3D:
	var p := GPUParticles3D.new(); p.amount = amount; p.lifetime = life; p.emitting = false; p.local_coords = false; p.visibility_aabb = AABB(Vector3(-8, -4, -8), Vector3(16, 20, 16))
	var pm := ParticleProcessMaterial.new(); pm.direction = Vector3.UP; pm.spread = 28.0; pm.initial_velocity_min = rise * 0.6; pm.initial_velocity_max = rise; pm.gravity = Vector3(0.4, 0.5, 0.2)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE; pm.emission_sphere_radius = 0.35
	pm.angle_min = -180.0; pm.angle_max = 180.0; pm.scale_min = 0.8; pm.scale_max = 1.2; pm.damping_min = 0.3; pm.damping_max = 0.8
	var cv := Curve.new(); cv.max_value = maxf(s0, s1); cv.add_point(Vector2(0, s0)); cv.add_point(Vector2(1, s1)); var ct := CurveTexture.new(); ct.curve = cv; pm.scale_curve = ct
	var g := Gradient.new(); g.set_color(0, Color(col, 0.0)); g.set_color(1, Color(col, 0.0)); g.add_point(0.12, col); g.add_point(0.55, Color(col, col.a * 0.55)); var gt := GradientTexture1D.new(); gt.gradient = g; pm.color_ramp = gt
	p.process_material = pm
	if _smoke_mesh == null: _smoke_mesh = QuadMesh.new()
	if not _smoke_mats.has(add):
		var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.vertex_color_use_as_albedo = true
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; m.billboard_keep_scale = true
		if add: m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		var gr := Gradient.new(); gr.set_color(0, Color.WHITE); gr.set_color(1, Color(1, 1, 1, 0)); gr.add_point(0.5, Color(1, 1, 1, 0.5))
		var tx := GradientTexture2D.new(); tx.gradient = gr; tx.fill = GradientTexture2D.FILL_RADIAL; tx.fill_from = Vector2(0.5, 0.5); tx.fill_to = Vector2(1.0, 0.5); tx.width = 64; tx.height = 64
		m.albedo_texture = tx; _smoke_mats[add] = m
	p.draw_pass_1 = _smoke_mesh; p.material_override = _smoke_mats[add]; p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p

# ------------------------------------------------------------------ queries

func speed_now() -> float:
	return velocity.length()
func has_driver() -> bool:
	return alive and _rider(0) != null
func airborne() -> bool:
	return def.move == "flyer" and not landed
func is_empty() -> bool:
	for i in seats.size():
		if _rider(i) != null: return false
	return true
func seat_of(unit) -> int:
	for i in seats.size():
		if is_instance_valid(seats[i]) and seats[i] == unit: return i
	return -1
func _rider(i: int):
	if i >= seats.size() or seats[i] == null or not is_instance_valid(seats[i]) or not seats[i].alive: return null
	return seats[i]
func center_pos() -> Vector3:
	return global_position + global_basis.y * float(def.size.y) * 0.5
func forward() -> Vector3:
	return Vector3(-sin(yaw), 0, -cos(yaw))
static func _dir(y: float, p: float) -> Vector3:
	return Vector3(-sin(y) * cos(p), sin(p), -cos(y) * cos(p))

## Eye point for a seat, facing where that seat aims.
func camera_anchor(seat: int) -> Transform3D:
	var size: Vector3 = def.size
	if seat > 0 and model != null and not model.gunner_guns.is_empty():
		var n: Node3D = model.gunner_guns[0].yaw
		return Transform3D(Basis.from_euler(Vector3(gunner_pitch, gunner_yaw, 0)), n.global_position + global_basis.y * 0.95 - _dir(gunner_yaw, 0.0) * 0.25)
	var local := Vector3(0, size.y + 0.25, -size.z * 0.12)
	if def["class"] == "heavy" and model != null and not model.guns.is_empty(): local = to_local(model.guns[0].yaw.global_position) + Vector3(0, 1.35, 0)
	elif def.move == "flyer": local = Vector3(0, size.y + 0.15, -size.z * 0.3)
	return Transform3D(Basis.from_euler(Vector3(aim_pitch, aim_yaw, 0)), global_transform * local)

# ------------------------------------------------------------------ riders

func can_enter(unit) -> bool:
	if not alive or unit == null or not is_instance_valid(unit) or not unit.alive or unit.vehicle != null: return false
	var free := false
	for i in seats.size():
		var r = _rider(i)
		if r == null: free = true
		elif r.team != unit.team: return false
	return free and not (airborne() and altitude > EXIT_ALTITUDE)

func enter(unit) -> bool:
	if not can_enter(unit): return false
	var seat := 0
	while _rider(seat) != null: seat += 1
	put(unit, seat)
	return true

func put(unit, seat: int) -> void:
	var fresh := is_empty()
	seats[seat] = unit
	unit.vehicle = self; unit.seat = seat
	unit.visible = false; unit.collision_layer = 0; unit.collision_mask = 0
	unit.global_position = global_position
	if fresh and unit.team != team:
		team = unit.team; model.set_team_color(_team_color())
	if seat == 0: cmd.aim_yaw = yaw; cmd.aim_pitch = 0.0; _clear_drive()
	else: cmd.gunner_yaw = yaw; cmd.gunner_pitch = 0.0; cmd.gunner_fire = false
	_hand_over()
	Bus.vehicle_entered.emit(self, unit)

## Online: whoever drives also moves the hull. Called whenever the driver changes.
func _hand_over() -> void:
	var net = match.get("net") if match != null else null
	if net == null: return
	var d = _rider(0); var was := remote
	remote = not net.runs(d) if (d != null or net.guest) else false
	if remote and not was: track.clear()
	elif was and not remote and track.at(net.time_for(self)): velocity = track.vel; forward_speed = velocity.dot(forward())

func can_exit(_unit) -> bool:
	return not (airborne() and altitude > EXIT_ALTITUDE)

## A living rider in a flyer must come down to EXIT_ALTITUDE first; until then this does nothing.
func exit(unit) -> void:
	var seat := seat_of(unit)
	if seat < 0: return
	if alive and unit.alive and not can_exit(unit): return
	seats[seat] = null
	if seat == 0: _clear_drive()
	else: cmd.gunner_fire = false
	unit.global_position = _exit_spot(); unit.visible = true
	if unit.alive: unit.collision_layer = LAYER_UNITS; unit.collision_mask = 1 | 4 | 8
	unit.yaw = aim_yaw if seat == 0 else gunner_yaw
	unit.vehicle = null; unit.seat = -1
	if alive: _hand_over()
	Bus.vehicle_exited.emit(self, unit)

func _clear_drive() -> void:
	cmd.throttle = 0.0; cmd.steer = 0.0; cmd.lift = 0.0; cmd.fire = false; cmd.alt_fire = false; cmd.boost = false

## First clear, reachable patch of ground around the hull; the roof as a last resort.
func _exit_spot() -> Vector3:
	var size: Vector3 = def.size; var space := get_world_3d().direct_space_state
	var sx := size.x * (0.3 if def.move == "flyer" else 0.5) + 0.75; var sz := size.z * 0.5 + 0.8
	var cap := CapsuleShape3D.new(); cap.radius = 0.42; cap.height = 1.75
	var q := PhysicsShapeQueryParameters3D.new(); q.shape = cap; q.collision_mask = 1 | 4 | 8; q.exclude = [get_rid()]
	var from := center_pos(); var flat := Basis.from_euler(Vector3(0, yaw, 0))
	for o: Vector3 in [Vector3(-sx, 0, 0), Vector3(sx, 0, 0), Vector3(0, 0, sz), Vector3(-sx, 0, sz), Vector3(sx, 0, sz), Vector3(-sx, 0, -sz), Vector3(sx, 0, -sz), Vector3(0, 0, -sz)]:
		var p := global_position + flat * o; var side := Vector3(p.x, from.y, p.z)
		if not _cast(from, side).is_empty(): continue
		var hit := _cast(side + Vector3.UP * 0.4, p + Vector3.DOWN * (EXIT_ALTITUDE + 2.5))
		if hit.is_empty() or hit.normal.y < 0.6: continue
		q.transform = Transform3D(Basis.IDENTITY, hit.position + Vector3.UP * 0.95)
		if space.intersect_shape(q, 1).is_empty(): return hit.position + Vector3.UP * 0.05
	return global_position + Vector3.UP * (size.y + 0.1)

func _check_riders() -> void:
	for i in seats.size():
		if seats[i] == null: continue
		if not is_instance_valid(seats[i]) or not seats[i].alive or seats[i].vehicle != self: seats[i] = null
		else: seats[i].global_position = global_position
	if seats[0] == null: _clear_drive()
	if seats.size() > 1 and seats[1] == null: cmd.gunner_fire = false

# ------------------------------------------------------------------ frame

func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam != null and cam.global_position.distance_squared_to(global_position) > 40000.0 and Engine.get_process_frames() % 4 != 0: return
	model.animate(delta, self)

func _physics_process(delta: float) -> void:
	_t += delta
	if not alive: _wreck_tick(delta); return
	_check_riders()
	for i in 3: _cool[i] = maxf(0.0, _cool[i] - delta)
	_boosting = cmd.boost and has_driver() and boost_energy > 1.0 and absf(cmd.throttle) > 0.1 and def["class"] != "heavy"
	boost_energy = clampf(boost_energy + (-28.0 if _boosting else 14.0) * delta, 0.0, 100.0)
	if remote: _follow(delta)
	elif def.move == "flyer": _fly(delta)
	elif not _asleep(): _drive(delta)
	basis = Basis.from_euler(Vector3(pitch, yaw, roll))
	_aim(delta)
	if has_driver() and _ours(0):
		if cmd.fire: _shoot(0, 0, def.guns[0])
		if cmd.alt_fire and def.guns.size() > 1: _shoot(1, 0, def.guns[1])
	if cmd.gunner_fire and def.gunner != "" and seats.size() > 1 and _rider(1) != null and _ours(1): _shoot(2, 1, def.gunner)
	if remote: _update_smoke(); return
	if velocity.length_squared() > RAM_SPEED * RAM_SPEED and (def.move != "flyer" or altitude < 4.0): _ram()
	_keep_inside()
	_update_smoke()

## Are the guns of this seat worked on this computer?
func _ours(seat: int) -> bool:
	var net = match.get("net") if match != null else null
	return net == null or net.runs(_rider(seat))

## Goes where the driver's computer (or the host) says it is.
func _follow(delta: float) -> void:
	if not track.at(match.net.time_for(self)): return
	var old := yaw
	global_position = track.pos; yaw = track.yaw; pitch = track.pitch; roll = track.roll; velocity = track.vel
	yaw_rate = lerpf(yaw_rate, wrapf(yaw - old, -PI, PI) / delta, 0.2); forward_speed = Vector3(velocity.x, 0, velocity.z).dot(forward())
	landed = track.flags & 1 != 0; _grounded = track.flags & 2 != 0; _boosting = track.flags & 4 != 0
	if def.move == "flyer":
		var hit := _cast(global_position + Vector3.UP, global_position + Vector3.DOWN * 250.0)
		altitude = global_position.y - hit.position.y if not hit.is_empty() else 250.0

## Parked and settled ground vehicles skip their physics.
func _asleep() -> bool:
	if has_driver() or velocity.length_squared() > 0.02 or absf(yaw_rate) > 0.02 or not _grounded: _idle_ticks = 0; return false
	_idle_ticks += 1
	if _idle_ticks <= 40: return false
	velocity = Vector3.ZERO; forward_speed = 0.0; yaw_rate = 0.0
	return true

func _cast(a: Vector3, b: Vector3) -> Dictionary:
	_ray.from = a; _ray.to = b
	return get_world_3d().direct_space_state.intersect_ray(_ray)

## Five downward rays give ride height and tilt. Returns false when nothing solid is close below.
func _probe(reach: float) -> bool:
	var hx: float = def.size.x * 0.36; var hz: float = def.size.z * 0.38
	var flat := Basis.from_euler(Vector3(0, yaw, 0)); var ys := [NAN, NAN, NAN, NAN, NAN]; var n := 0; var sum := 0.0
	for i in 5:
		var o := Vector3.ZERO if i == 4 else Vector3(hx if i % 2 == 1 else -hx, 0, -hz if i < 2 else hz)
		var p := global_position + flat * o; var tilt_y: float = -o.z * tan(_tilt.x) + o.x * tan(_tilt.y)
		var hit := _cast(p + Vector3.UP * (STEP_UP + maxf(tilt_y, 0.0)), p + Vector3.DOWN * (reach + maxf(-tilt_y, 0.0)))
		if not hit.is_empty(): ys[i] = hit.position.y; sum += ys[i]; n += 1
	if n == 0: return false
	var avg := sum / n
	for i in 5: if is_nan(ys[i]): ys[i] = avg
	_ground_y = maxf((ys[0] + ys[1] + ys[2] + ys[3]) * 0.25, ys[4] - 0.1) if n >= 3 else avg
	_tilt = Vector2(atan(((ys[0] + ys[1]) - (ys[2] + ys[3])) * 0.5 / (2.0 * hz)), atan(((ys[1] + ys[3]) - (ys[0] + ys[2])) * 0.5 / (2.0 * hx)))
	return true

# ------------------------------------------------------------------ ground movement

func _drive(delta: float) -> void:
	var kind: String = def.move; var heavy: bool = def["class"] == "heavy"; var hover := kind == "hover"
	var near := _probe(1.4)
	var gap := global_position.y - _ground_y
	_was_grounded = _grounded
	_grounded = near and gap < (0.75 if hover else 0.4)
	var grip := (2.4 if not heavy else 4.5) if hover else 13.0
	var f := forward(); var r := Vector3(cos(yaw), 0, -sin(yaw)); var flat := Vector3(velocity.x, 0, velocity.z)
	var fs := flat.dot(f); var ss := flat.dot(r)
	var top: float = def.speed * (1.4 if _boosting else 1.0) * (0.75 if hp < max_hp * 0.25 else 1.0)
	var want: float = clampf(cmd.throttle, -1.0, 1.0) * top
	if want < 0.0: want *= 0.5
	if _grounded:
		# steep ground steals drive, then slides the hull back
		var climb := _tilt.x * signf(want)
		want *= 1.0 - smoothstep(MAX_SLOPE * 0.7, MAX_SLOPE, climb)
		var accel: float = (def.speed * 0.9) if heavy else 17.0
		if want * fs < 0.0 or absf(want) < absf(fs): accel *= 1.7
		fs = move_toward(fs, want, accel * delta); ss *= exp(-grip * delta)
		if absf(_tilt.x) > MAX_SLOPE: fs -= signf(_tilt.x) * 14.0 * delta
		if absf(_tilt.y) > MAX_SLOPE: ss -= signf(_tilt.y) * 14.0 * delta
	var steer: float = clampf(cmd.steer, -1.0, 1.0) * def.turn
	yaw_rate = lerpf(yaw_rate, -steer if _grounded else yaw_rate * 0.98, 1.0 - exp(-(4.0 if heavy else 8.0) * delta))
	yaw = wrapf(yaw + yaw_rate * delta, -PI, PI)
	velocity = f * fs + r * ss + Vector3.UP * velocity.y
	if _grounded:
		var bob := sin(_t * 1.9) * 0.04 if hover else 0.0
		var slope_v := fs * tan(clampf(_tilt.x, -0.9, 0.9)) + ss * tan(clampf(_tilt.y, -0.9, 0.9))
		if not _was_grounded and _drop_v < -7.0: _land_hard(-_drop_v)
		velocity.y = clampf(slope_v + (_ground_y + bob - global_position.y) * (9.0 if hover else 14.0), -16.0, 16.0)
	else: velocity.y = maxf(velocity.y - GRAVITY * delta, -45.0)
	_drop_v = velocity.y
	var before := velocity
	move_and_slide()
	_bump(before)
	forward_speed = Vector3(velocity.x, 0, velocity.z).dot(forward())
	# lean: hovers bank into turns, tracks squat under power
	var acc := (want - fs) / maxf(top, 1.0)
	var target := Vector2(acc * (-0.08 if hover else 0.035), (yaw_rate / maxf(def.turn, 0.1)) * minf(absf(fs) / maxf(def.speed, 1.0), 1.0) * (0.3 if hover and not heavy else -0.03))
	_sway = _sway.lerp(target, 1.0 - exp(-5.0 * delta))
	var k := 1.0 - exp(-(9.0 if _grounded else 1.2) * delta)
	pitch = lerp_angle(pitch, clampf((_tilt.x if _grounded else 0.0) + _sway.x, -0.95, 0.95), k)
	roll = lerp_angle(roll, clampf((_tilt.y if _grounded else 0.0) + _sway.y, -0.95, 0.95), k)

func _land_hard(v: float) -> void:
	_sway.x -= clampf(v * 0.012, 0.0, 0.2)
	if v > 17.0: take_damage((v - 17.0) * 14.0, null, "")

# ------------------------------------------------------------------ flight

func _fly(delta: float) -> void:
	var pilot = _rider(0); var human: bool = pilot != null and pilot.person != 0
	var near := _probe(2.5)
	if near: altitude = global_position.y - _ground_y
	else:
		var hit := _cast(global_position + Vector3.UP, global_position + Vector3.DOWN * 250.0)
		altitude = global_position.y - hit.position.y if not hit.is_empty() else 250.0
	var throttle: float = clampf(cmd.throttle, -1.0, 1.0); var lift: float = clampf(cmd.lift, -1.0, 1.0)
	if landed:
		if pilot != null and (lift > 0.1 or throttle > 0.15): landed = false
		else:
			velocity = Vector3.ZERO; forward_speed = 0.0; yaw_rate = 0.0
			if near:
				global_position.y = lerpf(global_position.y, _ground_y, 1.0 - exp(-8.0 * delta))
				pitch = lerp_angle(pitch, _tilt.x, 1.0 - exp(-6.0 * delta)); roll = lerp_angle(roll, _tilt.y, 1.0 - exp(-6.0 * delta))
			if altitude > 0.8: landed = false
			return
	var f := forward(); var r := Vector3(cos(yaw), 0, -sin(yaw)); var flat := Vector3(velocity.x, 0, velocity.z)
	var fs := flat.dot(f); var ss := flat.dot(r); var top: float = def.speed * (1.35 if _boosting else 1.0) * (0.8 if hp < max_hp * 0.25 else 1.0)
	var want: float = throttle * top * (0.35 if throttle < 0.0 else 1.0); var old := fs
	fs = move_toward(fs, want, (25.0 if absf(want) > absf(fs) else 18.0) * delta); ss *= exp(-1.9 * delta)
	var steer: float = cmd.steer
	if human and absf(steer) < 0.05: steer = clampf(-wrapf(cmd.aim_yaw - yaw, -PI, PI) * 1.6, -1.0, 1.0)
	yaw_rate = lerpf(yaw_rate, -clampf(steer, -1.0, 1.0) * def.turn, 1.0 - exp(-4.0 * delta))
	yaw = wrapf(yaw + yaw_rate * delta, -PI, PI)
	var vy := lift * (15.0 if lift > 0.0 else 12.0)
	if pilot == null: vy = -5.0
	elif human and absf(lift) < 0.05 and fs > 4.0: vy = sin(clampf(cmd.aim_pitch, -0.7, 0.7)) * fs * 0.85
	# ground cushion: never fly into terrain unless told to descend
	if pilot != null and lift > -0.05 and fs > 6.0:
		if altitude < 5.0: vy = maxf(vy, (5.0 - altitude) * 3.0)
		var ahead := _cast(global_position + Vector3.UP, global_position + Vector3.UP + f * fs * 1.1)
		if not ahead.is_empty(): vy = maxf(vy, 13.0)
	if lift < 0.0 and altitude < 5.0: vy = maxf(vy, -1.5 - altitude * 1.6)
	var roof := _ceiling()
	if global_position.y > roof - 6.0: vy = minf(vy, (roof - global_position.y) * 1.5)
	velocity = f * fs + r * ss + Vector3.UP * move_toward(velocity.y, vy, 34.0 * delta)
	var before := velocity
	move_and_slide()
	_bump(before)
	forward_speed = Vector3(velocity.x, 0, velocity.z).dot(forward())
	if near and global_position.y < _ground_y: global_position.y = _ground_y; velocity.y = maxf(velocity.y, 0.0)
	if near and altitude < 0.2 and (pilot == null or lift < 0.0 or (absf(throttle) < 0.1 and lift < 0.05)) and absf(fs) < 6.0: landed = true
	var speed_k := clampf(absf(fs) / maxf(def.speed, 1.0), 0.0, 1.0); var near_ground := clampf(altitude / 3.0, 0.0, 1.0)
	var tp := clampf(-(fs - old) / delta * 0.007 + velocity.y * 0.02 * speed_k, -0.55, 0.55) * near_ground
	var tr := clampf(yaw_rate / maxf(def.turn, 0.1), -1.0, 1.0) * (0.18 + 0.62 * speed_k) * near_ground
	pitch = lerp_angle(pitch, tp, 1.0 - exp(-4.0 * delta)); roll = lerp_angle(roll, tr, 1.0 - exp(-4.5 * delta))

func _ceiling() -> float:
	var kit = match.get("kit") if match != null else null
	return minf(kit.bounds.end.y - 4.0, 95.0) if kit != null else 80.0

# ------------------------------------------------------------------ contacts

func _keep_inside() -> void:
	var kit = match.get("kit") if match != null else null
	if kit == null: return
	var b: AABB = kit.bounds; var p := global_position; var m := 2.5
	var c := Vector3(clampf(p.x, b.position.x + m, b.end.x - m), p.y, clampf(p.z, b.position.z + m, b.end.z - m))
	if c != p:
		if c.x != p.x: velocity.x = 0.0
		if c.z != p.z: velocity.z = 0.0
		global_position = c
	if p.y < kit.kill_y: take_damage(1.0e6, last_attacker if is_instance_valid(last_attacker) else null, "")

func _bump(before: Vector3) -> void:
	for i in get_slide_collision_count():
		var c := get_slide_collision(i); var n := c.get_normal(); var into := -before.dot(n); var o = c.get_collider()
		if o is CollisionObject3D and o.collision_layer & LAYER_VEHICLES and o.has_method("take_damage"):
			if into > 7.0 and o.get("alive") and o.get("team") != team and _t > float(_hull_hits.get(o.get_instance_id(), 0.0)):
				_hull_hits[o.get_instance_id()] = _t + 1.0
				var weight: float = max_hp / 900.0; o.take_damage((into - 4.0) * 9.0 * weight, _rider(0), "ram", c.get_position()); take_damage((into - 4.0) * 5.0, o.call("_rider", 0) if o.has_method("_rider") else null, "ram", c.get_position())
		elif into > 15.0 and _t > float(_hull_hits.get(0, 0.0)):
			_hull_hits[0] = _t + 0.8; take_damage((into - 12.0) * (11.0 if def.move == "flyer" else 5.0), null, "")
		if not alive: return

## Runs down enemy soldiers the hull overlaps.
func _ram() -> void:
	if match == null: return
	var size: Vector3 = def.size; var driver = _rider(0); var speed := velocity.length()
	var reach := size.length() * 0.5 + 1.0
	var c = match.get("combat"); var was: int = c.mode if c != null else 0
	if c != null and match.get("net") != null: c.mode = match.net.mode_for(self, driver)
	for u in match.units:
		if not is_instance_valid(u) or not u.alive or u.vehicle != null or u.team == team: continue
		if u.global_position.distance_squared_to(global_position) > reach * reach: continue
		var l := to_local(u.global_position)
		if absf(l.x) > size.x * 0.5 + 0.45 or absf(l.z) > size.z * 0.5 + 0.55 or l.y > size.y * 0.8 or l.y < -1.7: continue
		var to: Vector3 = u.global_position - global_position; to.y = 0.0
		if velocity.dot(to) <= 0.0: continue
		var id: int = u.get_instance_id()
		if _t < float(_rammed.get(id, 0.0)): continue
		_rammed[id] = _t + 0.7
		var fling := (velocity * 0.7 + to.normalized() * 4.0) * (0.35 if u.is_hero else 1.0)
		u.launch(Vector3(fling.x, 4.5 + speed * 0.12, fling.z))
		u.take_damage((speed - RAM_SPEED + 2.0) * (14.0 if def["class"] == "heavy" else 8.0), driver, "ram", u.global_position + Vector3.UP)
	if c != null: c.mode = was
	if _rammed.size() > 40: _rammed.clear()

# ------------------------------------------------------------------ guns

func _aim(delta: float) -> void:
	var inv := global_basis.orthonormalized().inverse()
	_aim_l = _slew(_aim_l, inv * _dir(cmd.aim_yaw, cmd.aim_pitch) if has_driver() else Vector3.FORWARD, DRIVER_ARC[def["class"]], delta)
	model.aim(_aim_l.x, _aim_l.y)
	var d := global_basis * _dir(_aim_l.x, _aim_l.y); aim_yaw = atan2(-d.x, -d.z); aim_pitch = asin(clampf(d.y, -1.0, 1.0))
	if def.gunner == "": return
	_gun_l = _slew(_gun_l, inv * _dir(cmd.gunner_yaw, cmd.gunner_pitch) if _rider(1) != null else Vector3.FORWARD, GUNNER_ARC, delta)
	model.aim_gunner(_gun_l.x, _gun_l.y)
	d = global_basis * _dir(_gun_l.x, _gun_l.y); gunner_yaw = atan2(-d.x, -d.z); gunner_pitch = asin(clampf(d.y, -1.0, 1.0))

func _slew(cur: Vector2, want: Vector3, arc: Array, delta: float) -> Vector2:
	var y := atan2(-want.x, -want.z); var p := clampf(asin(clampf(want.y, -1.0, 1.0)), arc[1], arc[2]); var step: float = arc[3] * delta
	if arc[0] < PI: cur.x = move_toward(cur.x, clampf(y, -arc[0], arc[0]), step)
	else: cur.x = wrapf(cur.x + clampf(wrapf(y - cur.x, -PI, PI), -step, step), -PI, PI)
	cur.y = move_toward(cur.y, p, step)
	return cur

func _shoot(slot: int, seat: int, weapon_id: String) -> void:
	if _cool[slot] > 0.0: return
	var w: Dictionary = Data.WEAPONS[weapon_id]; _cool[slot] = 60.0 / float(w.rpm)
	var from: Node3D; var pivot: Vector3
	if slot == 0: _barrel = (_barrel + 1) % model.muzzles.size(); from = model.muzzles[_barrel]; pivot = model.guns[_barrel % model.guns.size()].yaw.global_position
	elif slot == 1: from = model.alt_muzzle; pivot = center_pos()
	else: from = model.gunner_muzzles[0]; pivot = model.gunner_guns[0].yaw.global_position
	var dir := _dir(gunner_yaw, gunner_pitch) if slot == 2 else _dir(aim_yaw, aim_pitch)
	var origin := from.global_position; var wall := _cast(pivot, origin)     # a long barrel must not shoot through a wall
	if not wall.is_empty(): origin = wall.position - (origin - pivot).normalized() * 0.15
	model.kick(slot)
	if weapon_id == "v_cannon": _sway += Vector2(cos(_aim_l.x), sin(_aim_l.x)) * 0.05; velocity -= Vector3(dir.x, 0, dir.z) * 1.2
	var c = match.get("combat") if match != null else null
	if c != null and is_instance_valid(c): c.fire(self, weapon_id, origin, dir, team, {"attacker": _rider(seat)})

# ------------------------------------------------------------------ damage

func take_damage(amount: float, attacker, weapon_id: String, hit_pos := Vector3.ZERO, _headshot := false) -> void:
	if not alive or amount <= 0.0: return
	if attacker != null and not is_instance_valid(attacker): attacker = null
	if match != null and match.get("guest") == true: self.match.net.report_hit(self, amount, attacker, weapon_id, hit_pos, false); return      # the host decides
	hp -= amount; last_hit_time = _t
	if attacker != null: last_attacker = attacker
	if hit_pos != Vector3.ZERO and amount > 40.0:
		var l := to_local(hit_pos); _sway += Vector2(signf(l.z), -signf(l.x)) * clampf(amount * 0.0004, 0.0, 0.09)
	Bus.vehicle_damaged.emit(self, amount, attacker)
	if hp <= 0.0: _destroy(attacker, weapon_id)

func repair(amount: float) -> void:
	if alive and amount > 0.0 and not (match != null and match.get("guest") == true): hp = minf(max_hp, hp + amount)

func _update_smoke() -> void:
	var h := hp / max_hp
	_smoke.emitting = h < 0.5; _smoke.amount_ratio = 0.45 if h > 0.25 else 1.0; _fire.emitting = h < 0.25
	if _dust != null: _dust.emitting = _grounded and absf(forward_speed) > 3.0; _dust.amount_ratio = clampf(absf(forward_speed) / 16.0, 0.2, 1.0)

func _destroy(killer, weapon_id: String) -> void:
	alive = false; hp = 0.0
	if killer != null and not is_instance_valid(killer): killer = null
	remove_from_group("vehicles")
	var spot := _exit_spot()
	for i in seats.size():
		var u = seats[i]; seats[i] = null
		if u == null or not is_instance_valid(u): continue
		u.global_position = spot; u.vehicle = null; u.seat = -1
		if u.alive: u.die(killer, weapon_id)
		u.visible = true
		if u.get("model") != null and is_instance_valid(u.model): u.model.visible = false     # nobody sees riders die inside a hull
	_clear_drive(); cmd.gunner_fire = false
	Bus.vehicle_destroyed.emit(self, killer)
	_blast(killer)
	model.set_wreck(); _smoke.emitting = true; _smoke.amount_ratio = 1.0; _fire.emitting = true
	if _dust != null: _dust.emitting = false
	_wreck_spin = randf_range(-2.5, 2.5) if airborne() else 0.0
	_crashed = not airborne(); collision_mask = LAYER_WORLD

func _blast(killer) -> void:
	var c = match.get("combat") if match != null else null
	var r: float = clampf(float(def.size.z) * 0.95, 4.0, 6.5)
	if c != null and is_instance_valid(c): c.explode(center_pos(), r, 110.0, killer, killer.team if killer != null else -1, "frag", 0.5, self)
	else: Bus.explosion.emit(center_pos(), r, Color("ff9a5a"), killer)

func _wreck_tick(delta: float) -> void:
	_dead_for += delta
	if _dead_for < WRECK_TIME - 2.0:
		var hit := _cast(global_position + Vector3.UP * 0.8, global_position + Vector3.DOWN * 0.3)
		if hit.is_empty() or velocity.y > 0.5:
			velocity.y = maxf(velocity.y - GRAVITY * 0.8 * delta, -40.0); velocity.x *= exp(-0.5 * delta); velocity.z *= exp(-0.5 * delta)
			if not _crashed: yaw += _wreck_spin * delta; roll += _wreck_spin * 0.5 * delta; pitch = move_toward(pitch, -0.6, delta * 0.7); basis = Basis.from_euler(Vector3(pitch, yaw, roll))
			move_and_slide()
		else:
			global_position.y = hit.position.y - 0.12; velocity = velocity.move_toward(Vector3.ZERO, 26.0 * delta); velocity.y = 0.0
			if velocity.length_squared() > 0.1: move_and_slide()
		if not _crashed and (not hit.is_empty() or get_slide_collision_count() > 0):
			_crashed = true; velocity *= 0.3; _dead_for = minf(_dead_for, 2.0); roll = clampf(wrapf(roll, -PI, PI), -0.5, 0.5); pitch = clampf(pitch, -0.3, 0.3); basis = Basis.from_euler(Vector3(pitch, yaw, roll)); _blast(last_attacker if is_instance_valid(last_attacker) else null)
	else:
		collision_layer = 0; _fire.emitting = false; _smoke.emitting = false; position.y -= delta * 1.6
	if _dead_for > WRECK_TIME: queue_free()
