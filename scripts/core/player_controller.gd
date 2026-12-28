extends Node3D
## Turns input into unit.cmd / vehicle.cmd and owns the game camera.
## Camera modes: soldier (third or first person), vehicle, death, overview (waiting to deploy) and spectate (cinematic or free).
## The camera looks along view_yaw / view_pitch. The soldier's own yaw and pitch are solved so that a shot from the eye
## meets whatever the camera's centre ray hits.

const PITCH_MAX := 1.35
const MOUSE_SCALE := 0.0022
const PAD_YAW_SPEED := 3.4
const PAD_PITCH_SPEED := 2.3
const SHOULDER := Vector3(0.62, 0.12, 2.9)     # right, up, back
const SHOULDER_AIM := Vector3(0.58, 0.08, 1.55)
const CAM_RADIUS := 0.22
const AIM_RANGE := 400.0
const SCOPE_ZOOM := 3.0
const HURTS_HULLS := 0.5        # aim assist helps onto vehicles only with weapons that keep at least this share of their damage
const TAP_TIME := 0.22
const SHOT_TIME := 9.0                         # seconds per cinematic shot
const SETTINGS := "res://scripts/ui/settings.gd"
const AimAssist := preload("res://scripts/core/aim_assist.gd")
const ASSIST_RANGE := 160.0

var match_node: Node
var camera: Camera3D
var mode := "overview"
var view_yaw := 0.0
var view_pitch := -0.1
var first_person := false
var scoped := false                 ## looking through a marksman scope; the HUD draws the lens
var spectating := false
var free_camera := false            ## while spectating: true once the viewer takes control
var ui_blocked := false             ## set true by any screen that needs the mouse and keyboard
var aim_point := Vector3.ZERO       ## what the camera centre is pointing at
var aim_target = null               ## the Unit or Vehicle under the crosshair, or null

var _settings: GDScript
var _settings_version := -999
var _sens := 1.0
var _invert := false
var _fov := 75.0
var _shake_scale := 1.0

var _boom := 1.0
var _aim_blend := 0.0
var _eye_h := 1.6
var _shake := 0.0
var _kick := Vector2.ZERO
var _bob := 0.0
var _weapon_req := -1
var _crouch_toggle := false
var _crouch_down := -1.0
var _death_pos := Vector3.ZERO
var _death_t := 0.0
var _last_vehicle = null
var _last_unit = null
var _model_fp := false
var _shape := SphereShape3D.new()
var _stale := {}                    # actions held down since before the last spawn
var using_pad := false              ## true while a controller is the device in use
var assist := AimAssist.new()
var _pad_id := 0
var _pad_sens := 1.0
var _rumble := true
var _sprint_on := false
var _sprint_was := false
var _cine_t := 0.0
var _cine_kind := 0
var _cine_unit = null
var _cine_seed := 0.0
var _speed := 16.0
var _overview_t := 0.0

func setup(m: Node) -> void:
	match_node = m

func _ready() -> void:
	process_physics_priority = -10       # after the rules, before the units
	process_priority = 10                # camera after every model has moved
	_shape.radius = CAM_RADIUS
	camera = Camera3D.new(); camera.name = "Camera"; camera.near = 0.06; camera.far = 1500.0
	add_child(camera); camera.make_current()
	if ResourceLoader.exists(SETTINGS): _settings = load(SETTINGS)
	_read_settings()
	Bus.unit_spawned.connect(_on_spawned)
	Bus.unit_killed.connect(_on_killed)
	Bus.unit_damaged.connect(_on_damaged)
	Bus.shot_fired.connect(_on_shot)
	Bus.explosion.connect(_on_explosion)
	Bus.landed.connect(_on_landed)
	_overview_t = randf() * TAU
	if int(match_node.cfg.player_team) < 0: set_spectate(true)
	_update_camera(0.016)

func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func set_spectate(on: bool) -> void:
	spectating = on; free_camera = false; scoped = false
	_cine_t = 0.0

func has_player() -> bool:
	return match_node.is_player_alive()

func camera_forward() -> Vector3:
	return -camera.global_basis.z

# --- settings -------------------------------------------------------------------------------------------------------

func _read_settings() -> void:
	if _settings == null: return
	var v = _settings.get("version")
	if v == _settings_version: return
	_settings_version = v if v != null else 0
	_sens = float(_settings.value("sensitivity")); _invert = bool(_settings.value("invert_y"))
	_fov = float(_settings.value("fov")); _shake_scale = float(_settings.value("screen_shake"))
	_pad_sens = float(_settings.value("pad_sensitivity")); _rumble = bool(_settings.value("rumble")); assist.strength = float(_settings.value("aim_assist"))

# --- input ----------------------------------------------------------------------------------------------------------

func _wants_mouse() -> bool:
	if ui_blocked or match_node.over or get_tree().paused: return false
	return has_player() or (spectating and free_camera)

func _update_mouse_capture() -> void:
	if DisplayServer.get_name() == "headless": return
	var want := Input.MOUSE_MODE_CAPTURED if _wants_mouse() else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != want: Input.mouse_mode = want

## Which device is in use, seen before menus can swallow the event.
func _input(e: InputEvent) -> void:
	if e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.4): using_pad = true; _pad_id = e.device
	elif e is InputEventKey or e is InputEventMouseButton or (e is InputEventMouseMotion and e.screen_relative.length() > 2.0): using_pad = false

func _buzz(weak: float, strong: float, seconds: float) -> void:
	if using_pad and _rumble: Input.start_joy_vibration(_pad_id, clampf(weak, 0, 1), clampf(strong, 0, 1), seconds)

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			var s := MOUSE_SCALE * _sens * _look_scale()
			_look(-e.screen_relative.x * s, -e.screen_relative.y * s * (-1.0 if _invert else 1.0))
		return
	if ui_blocked: return
	if e.is_action_pressed("toggle_view"): first_person = not first_person
	elif e.is_action_pressed("weapon_1"): _weapon_req = 0
	elif e.is_action_pressed("weapon_2"): _weapon_req = 1
	elif e.is_action_pressed("weapon_next"): _cycle(1)
	elif e.is_action_pressed("weapon_prev"): _cycle(-1)
	elif spectating:
		if e.is_action_pressed("use"): set_spectate(true)
		elif e.is_action_pressed("fire") and not free_camera: _cine_t = 0.0

func _cycle(d: int) -> void:
	if spectating:
		_speed = clampf(_speed * (1.25 if d < 0 else 0.8), 3.0, 90.0); return
	if has_player(): _weapon_req = posmod(match_node.player.weapon_index + d, match_node.player.weapons.size())

func _look_scale() -> float:
	return clampf(camera.fov / maxf(_fov, 1.0), 0.12, 1.0)

func _look(dyaw: float, dpitch: float) -> void:
	view_yaw = wrapf(view_yaw + dyaw, -PI, PI)
	view_pitch = clampf(view_pitch + dpitch, -PITCH_MAX, PITCH_MAX)

func _pad_look(delta: float) -> void:
	var v := Input.get_vector("look_left", "look_right", "look_down", "look_up")
	var help := _assist(v, delta)
	if v == Vector2.ZERO and help.is_empty(): return
	var k := v.length()                  # soft centre, quick edge
	var s := k * _pad_sens * _look_scale() * float(help.get("slow", 1.0)) * delta
	if not help.is_empty(): _look(help.yaw, help.pitch)
	_look(-v.x * s * PAD_YAW_SPEED, v.y * s * PAD_PITCH_SPEED * (-1.0 if _invert else 1.0))

## Aim assist for this tick, or {} when it does not apply (mouse, spectating, switched off).
func _assist(stick: Vector2, delta: float) -> Dictionary:
	if not using_pad or not has_player() or assist.strength <= 0.0: assist.reset(); return {}
	var u = match_node.player; var list := []
	var from := camera.global_position; var fwd := camera_forward()
	var w: Dictionary = u.current_weapon() if u.vehicle == null else {}      # vehicle guns all hurt vehicles
	for e in match_node.units:
		if not is_instance_valid(e) or not e.alive or e.cloaked or e.vehicle != null or not _is_enemy(e): continue
		var p: Vector3 = e.eye_pos() - Vector3.UP * 0.4; var to := p - from
		if to.length_squared() < ASSIST_RANGE * ASSIST_RANGE and to.normalized().dot(fwd) > 0.95: list.append([e, p, float(e.def.radius)])
	for v in match_node.vehicles:
		if not w.is_empty() and float(w.def.vs_vehicle) < HURTS_HULLS: break      # no help onto what this weapon barely scratches
		if not is_instance_valid(v) or not v.alive or not _is_enemy(v) or v.seats.all(func(s): return s == null): continue
		var p: Vector3 = v.global_position + Vector3.UP * float(v.def.size.y) * 0.5; var to := p - from
		if to.length_squared() < ASSIST_RANGE * ASSIST_RANGE and to.normalized().dot(fwd) > 0.93: list.append([v, p, float(v.def.size.x) * 0.4])
	var eye: Vector3 = u.eye_pos()
	return assist.step(from, view_yaw, view_pitch, list, func(p): return match_node.combat.line_of_sight(eye, p),
		stick != Vector2.ZERO or _move_vec().length() > 0.2, _held("aim"), _look_scale(), delta, _held("fire"), Vector2(-stick.x, stick.y * (-1.0 if _invert else 1.0)),
		_held("aim") and not w.is_empty() and float(w.def.zoom) >= SCOPE_ZOOM)

## Shift is held; a stick click starts a sprint that lasts until you stop, aim or fire.
func _sprint_held() -> bool:
	var down := _held("sprint")
	if not using_pad: _sprint_on = false; _sprint_was = down; return down
	if down and not _sprint_was: _sprint_on = not _sprint_on
	_sprint_was = down
	if _move_vec().y < 0.35 or _held("aim") or _held("fire"): _sprint_on = false
	return _sprint_on

func _is_enemy(n) -> bool:
	return n != null and is_instance_valid(n) and n.get("team") != null and n.team != int(match_node.cfg.player_team)

func _held(action: String) -> bool:
	if _stale.has(action): # still down from picking a unit: wait for it to be let go
		if Input.is_action_pressed(action): return false
		_stale.erase(action)
	return not ui_blocked and Input.is_action_pressed(action)

func _move_vec() -> Vector2:
	return Vector2.ZERO if ui_blocked else Input.get_vector("move_left", "move_right", "move_back", "move_forward")

## Hold to crouch, or tap to stay down. A tap during a sprint is a roll and never sticks.
func _crouch_held(u) -> bool:
	var down := _held("crouch")
	var t := Time.get_ticks_msec() / 1000.0
	if down and _crouch_down < 0.0: _crouch_down = t if not u.sprinting else t - 10.0
	elif not down and _crouch_down >= 0.0:
		if t - _crouch_down < TAP_TIME: _crouch_toggle = not _crouch_toggle
		_crouch_down = -1.0
	if _held("jump") or _held("sprint"): _crouch_toggle = false
	return down or _crouch_toggle

# --- control --------------------------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_read_settings()
	if not has_player(): return
	var u = match_node.player
	if not ui_blocked: _pad_look(delta)
	_trace_aim(u)
	if u.vehicle != null and is_instance_valid(u.vehicle): _drive(u)
	else: _walk(u)

func _trace_aim(u) -> void:
	var from := camera.global_position; var dir := camera_forward()
	var skip: Array[RID] = [u.get_rid()]
	var ahead := 0.0
	if u.vehicle != null and is_instance_valid(u.vehicle):
		skip.append(u.vehicle.get_rid())
	else:
		# ignore whatever stands between the camera and the soldier
		ahead = maxf(0.0, (u.eye_pos() - from).dot(dir))
	var q := PhysicsRayQueryParameters3D.create(from + dir * ahead, from + dir * AIM_RANGE, 1 | 2 | 4 | 8, skip)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	aim_target = null
	if hit.is_empty(): aim_point = from + dir * AIM_RANGE
	else:
		aim_point = hit.position
		if hit.collider != null and hit.collider.get("team") != null: aim_target = hit.collider
	_forgive(u)

## On a controller, a shot that would just miss the held target goes to it instead, and slow shots lead a runner.
func _forgive(u) -> void:
	var t = assist.target
	if not using_pad or assist.strength <= 0.0 or t == null or not is_instance_valid(t) or not assist.near_miss: return
	if _is_enemy(aim_target) and aim_target != t: return
	if aim_target != t: aim_point = assist.point; aim_target = t
	if u.vehicle != null: return
	var w: Dictionary = u.current_weapon()
	if w.is_empty() or w.def.kind != "projectile" or float(w.def.speed) <= 0.0: return
	var v = t.get("velocity")
	if v is Vector3: aim_point += Vector3(v.x, 0, v.z) * minf(aim_point.distance_to(u.eye_pos()) / float(w.def.speed), 0.6) * assist.strength

func _walk(u) -> void:
	var to: Vector3 = aim_point - u.eye_pos()
	var yaw := view_yaw; var pitch := view_pitch
	var view := _dir(view_yaw, view_pitch)
	# very close surfaces would twist the soldier sideways, so fall back to the plain view direction there
	if to.length() > 1.6 and to.normalized().dot(view) > 0.8:
		yaw = atan2(-to.x, -to.z); pitch = asin(clampf(to.normalized().y, -1.0, 1.0))
	u.yaw = yaw; u.pitch = pitch
	var c: Dictionary = u.cmd
	c.move = _move_vec().rotated(yaw - view_yaw) if absf(yaw - view_yaw) < 1.0 else _move_vec()
	c.jump = _held("jump"); c.sprint = _sprint_held(); c.crouch = _crouch_held(u)
	c.fire = _held("fire"); c.aim = _held("aim"); c.reload = _held("reload"); c.grenade = _held("grenade")
	c.ability = _held("ability"); c.use = _held("use")
	c.weapon = _weapon_req; _weapon_req = -1

func _drive(u) -> void:
	var v = u.vehicle
	u.cmd.use = _held("use"); u.cmd.move = Vector2.ZERO; u.cmd.fire = false
	u.cmd.jump = false; u.cmd.grenade = false; u.cmd.ability = false
	_weapon_req = -1
	var seat: int = v.seat_of(u)
	var c: Dictionary = v.cmd
	var origin: Vector3 = v.global_position + Vector3.UP * float(v.def.size.y) * 0.7
	var to := aim_point - origin
	var yaw := view_yaw; var pitch := view_pitch
	if to.length() > float(v.def.size.z) and to.normalized().dot(_dir(yaw, pitch)) > 0.7:
		yaw = atan2(-to.x, -to.z); pitch = asin(clampf(to.normalized().y, -1.0, 1.0))
	if seat != 0:
		c.gunner_fire = _held("fire"); c.gunner_yaw = yaw; c.gunner_pitch = pitch
		return
	var mv := _move_vec()
	c.throttle = mv.y; c.steer = mv.x
	c.lift = (1.0 if _held("jump") else 0.0) - (1.0 if _held("crouch") else 0.0)
	c.fire = _held("fire"); c.alt_fire = _held("aim"); c.boost = _held("sprint")
	c.aim_yaw = yaw; c.aim_pitch = pitch

static func _dir(yaw: float, pitch: float) -> Vector3:
	return Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))

# --- events ---------------------------------------------------------------------------------------------------------

func _on_spawned(u) -> void:
	if not u.is_player: return
	spectating = false; free_camera = false; scoped = false
	view_yaw = u.yaw; view_pitch = -0.05
	_boom = 0.3; _crouch_toggle = false; _weapon_req = -1; _model_fp = false; _last_unit = u; _last_vehicle = null
	_eye_h = float(u.def.height) * 0.91
	assist.reset(); _sprint_on = false; _stale.clear()
	for a in ["jump", "fire", "crouch", "ability", "grenade"]: if Input.is_action_pressed(a): _stale[a] = true

func _on_killed(u, _killer, _weapon) -> void:
	if not u.is_player: return
	_death_pos = u.global_position; _death_t = 0.0
	_shake = maxf(_shake, 0.5); scoped = false

func _on_damaged(u, amount, _attacker, _weapon, _pos) -> void:
	if u == match_node.player:
		_shake = minf(1.0, _shake + clampf(float(amount) / 90.0, 0.05, 0.4)); _buzz(0.3, clampf(float(amount) / 60.0, 0.2, 0.9), 0.16)

func _on_shot(shooter, weapon_id, _pos, _dir_v) -> void:
	var u = match_node.player
	if u == null or not is_instance_valid(u): return
	if shooter != u and (u.vehicle == null or shooter != u.vehicle): return
	var w: Dictionary = Data.WEAPONS.get(weapon_id, {})
	if w.is_empty() or w.kind == "melee" or w.kind == "beam": return
	var heavy := clampf(float(w.damage) * float(w.pellets) / 90.0, 0.08, 1.0)
	_kick += Vector2(randf_range(-0.35, 0.35), 1.0) * heavy * 0.022
	_shake = minf(1.0, _shake + heavy * 0.16); _buzz(0.12 + heavy * 0.4, heavy * 0.8, 0.07 + heavy * 0.12)

func _on_explosion(pos, radius, _color, _attacker) -> void:
	var d: float = camera.global_position.distance_to(pos)
	var near := clampf(1.0 - d / (float(radius) * 5.0), 0.0, 1.0)
	_shake = minf(1.0, _shake + near * 0.7)
	if near > 0.05: _buzz(near * 0.5, near, 0.3)

func _on_landed(u, speed) -> void:
	if u == match_node.player: _kick.y -= clampf(float(speed) / 200.0, 0.0, 0.09)

# --- camera ---------------------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	_update_mouse_capture()
	_update_camera(delta)

func _update_camera(delta: float) -> void:
	_shake = maxf(0.0, _shake - delta * 1.9)
	_kick = _kick.lerp(Vector2.ZERO, 1.0 - exp(-delta * 9.0))
	var fov := _fov
	if has_player():
		var u = match_node.player
		if u.vehicle != null and is_instance_valid(u.vehicle):
			mode = "vehicle"; fov = _vehicle_camera(u, delta)
		else:
			mode = "soldier"; fov = _soldier_camera(u, delta)
	else:
		_set_model_fp(null, false); scoped = false
		if spectating:
			mode = "spectate"; fov = _spectate_camera(delta)
		elif _last_unit != null and _death_t < 4.5:
			mode = "death"; _death_camera(delta)
		else:
			mode = "overview"; fov = 60.0; _overview_camera(delta)
	camera.fov = lerpf(camera.fov, clampf(fov, 4.0, 110.0), 1.0 - exp(-delta * 16.0))
	if _shake > 0.001 and _shake_scale > 0.0:
		var a := _shake * _shake * 0.03 * _shake_scale * (camera.fov / 75.0)
		var t := Time.get_ticks_msec() * 0.001
		camera.rotate_object_local(Vector3.RIGHT, a * sin(t * 71.0))
		camera.rotate_object_local(Vector3.UP, a * sin(t * 59.0 + 1.3))
		camera.rotate_object_local(Vector3.BACK, a * 0.8 * sin(t * 47.0 + 2.1))

func _aim_basis() -> Basis:
	return Basis.from_euler(Vector3(clampf(view_pitch + _kick.y, -1.5, 1.5), view_yaw + _kick.x, 0))

func _soldier_camera(u, delta: float) -> float:
	var w: Dictionary = u.current_weapon()
	var zoom := float(w.def.zoom) if not w.is_empty() else 1.3
	var aiming: bool = u.aiming
	scoped = aiming and zoom >= SCOPE_ZOOM and not u.is_reloading()
	_aim_blend = move_toward(_aim_blend, 1.0 if aiming else 0.0, delta * 7.0)
	var blend := smoothstep(0.0, 1.0, _aim_blend)
	_eye_h = lerpf(_eye_h, u.eye_pos().y - u.global_position.y, 1.0 - exp(-delta * 14.0))
	var pivot: Vector3 = u.global_position + Vector3.UP * _eye_h
	var b := _aim_basis()
	if first_person or scoped:
		_set_model_fp(u, true)
		var ground_speed: float = Vector2(u.velocity.x, u.velocity.z).length()
		if u.grounded: _bob += ground_speed * delta * 1.55
		var amp := clampf(ground_speed / 9.0, 0.0, 1.0) * (0.25 if aiming else 1.0)
		camera.global_transform = Transform3D(b, pivot + b.x * sin(_bob) * 0.028 * amp + Vector3.UP * (absf(cos(_bob)) - 0.5) * 0.045 * amp)
		_boom = 0.0
	else:
		var size := float(u.def.height) / 1.8
		var off := SHOULDER.lerp(SHOULDER_AIM, blend) * Vector3(size, size, size)
		off.z += 0.35 if u.sprinting else 0.0
		var side := pivot + b.x * off.x + Vector3.UP * off.y
		side = pivot + (side - pivot) * _clear(pivot, side - pivot, u)
		var back := b.z * off.z
		var open := _clear(side, back, u)
		# pull in at once, ease back out
		_boom = open if open < _boom else lerpf(_boom, open, 1.0 - exp(-delta * 7.0))
		camera.global_transform = Transform3D(b, side + back * _boom)
		_set_model_fp(u, camera.global_position.distance_to(pivot) < 0.75)
	_hide_gun(u, _model_fp and aiming and not u.is_reloading())
	if scoped: return _fov / zoom
	return _fov / lerpf(1.0, minf(zoom, 1.6), blend) + (6.0 if u.sprinting else 0.0)

## Fraction of `motion` a camera-sized sphere can travel from `from`.
func _clear(from: Vector3, motion: Vector3, _u) -> float:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _shape; q.transform = Transform3D(Basis.IDENTITY, from); q.motion = motion; q.collision_mask = 1
	var r := get_world_3d().direct_space_state.cast_motion(q)
	return r[0] if r.size() > 0 else 1.0

func _set_model_fp(u, on: bool) -> void:
	if on == _model_fp: return
	_model_fp = on
	if u == null: u = _last_unit
	if u != null and is_instance_valid(u) and u.model != null and is_instance_valid(u.model): u.model.set_first_person(on)

## Nothing may sit between the player and the reticle while zoomed.
func _hide_gun(u, on: bool) -> void:
	if u.model != null and is_instance_valid(u.model) and u.model.gun_hidden != on: u.model.hide_gun(on)

func _vehicle_camera(u, delta: float) -> float:
	var v = u.vehicle
	scoped = false
	if v != _last_vehicle:
		_last_vehicle = v; view_yaw = v.yaw; view_pitch = -0.12; _boom = 0.3; _set_model_fp(u, false)
	var seat: int = v.seat_of(u)
	var b := _aim_basis()
	var size: Vector3 = v.def.size
	if first_person:
		camera.global_transform = Transform3D(b, (v.camera_anchor(seat) as Transform3D).origin)
	else:
		var flyer: bool = v.def.move == "flyer"
		var pivot: Vector3 = v.global_position + Vector3.UP * (size.y + (0.7 if not flyer else 1.2))
		var back := b.z * (maxf(size.x, size.z) * (1.25 if flyer else 1.05) + 2.6)
		var open := _clear(pivot, back, u)
		_boom = open if open < _boom else lerpf(_boom, open, 1.0 - exp(-delta * 5.0))
		camera.global_transform = Transform3D(b, pivot + back * _boom)
	var pace := clampf(float(v.speed_now()) / maxf(float(v.def.speed), 1.0), 0.0, 1.3)
	var aiming: bool = _held("aim") and v.def.move != "flyer"
	return _fov / (1.7 if aiming else 1.0) + pace * 7.0

func _death_camera(delta: float) -> void:
	_death_t += delta
	view_yaw = wrapf(view_yaw + delta * 0.22, -PI, PI)
	var pivot := _death_pos + Vector3.UP * 1.1
	var b := Basis.from_euler(Vector3(-0.42, view_yaw, 0))
	var back := b.z * lerpf(3.2, 8.0, smoothstep(0.0, 4.0, _death_t))
	camera.global_transform = Transform3D(b, pivot + back * _clear(pivot, back, null))

## Slow high circle over the battlefield while the player picks where to deploy.
func _overview_camera(delta: float) -> void:
	_overview_t += delta * 0.045
	var mid := _battle_centre()
	var r := clampf(float(match_node.kit.bounds.size.x) * 0.3, 26.0, 70.0)
	var pos := mid + Vector3(sin(_overview_t) * r, r * 0.55, cos(_overview_t) * r)
	camera.global_position = _above_ground(pos, 4.0)
	camera.look_at(mid + Vector3.UP * 2.0)

func _battle_centre() -> Vector3:
	if match_node.posts.is_empty(): return Vector3.ZERO
	var c := Vector3.ZERO
	for p in match_node.posts: c += p.global_position
	return c / match_node.posts.size()

func _above_ground(p: Vector3, lift: float) -> Vector3:
	var h: float = match_node.kit.height(p.x, p.z) + lift
	return Vector3(p.x, maxf(p.y, h), p.z)

# --- spectating -----------------------------------------------------------------------------------------------------

func _spectate_camera(delta: float) -> float:
	var mv := _move_vec()
	if mv.length() > 0.2 and not free_camera:
		free_camera = true
		var e := camera.global_basis.get_euler()
		view_yaw = e.y; view_pitch = clampf(e.x, -PITCH_MAX, PITCH_MAX)
	if free_camera:
		_pad_look(delta)
		var b := Basis.from_euler(Vector3(view_pitch, view_yaw, 0))
		var up := (1.0 if _held("jump") else 0.0) - (1.0 if _held("crouch") else 0.0)
		var step := (b.x * mv.x - b.z * mv.y + Vector3.UP * up) * _speed * (3.0 if _held("sprint") else 1.0) * delta
		camera.global_transform = Transform3D(b, camera.global_position + step)
		return _fov
	_cine_t -= delta
	var lost: bool = _cine_kind != 2 and (_cine_unit == null or not is_instance_valid(_cine_unit) or not _cine_unit.alive)
	if _cine_t <= 0.0 or (lost and _cine_t < SHOT_TIME - 2.0): _next_shot()
	var t := SHOT_TIME - _cine_t
	if _cine_kind == 2 or _cine_unit == null or not is_instance_valid(_cine_unit):
		_overview_camera(delta); return 58.0
	var pos: Vector3 = _cine_unit.global_position
	if _cine_kind == 0:                      # over the shoulder of a soldier in the fight
		var fwd := _dir(_cine_unit.yaw, 0.0)
		var side := fwd.cross(Vector3.UP) * (1.1 if _cine_seed > 0.5 else -1.1)
		_glide(pos + Vector3.UP * 2.3 - fwd * 4.2 + side, pos + Vector3.UP * 1.4 + fwd * 9.0, delta)
		return 66.0
	var a := _cine_seed * TAU + t * 0.14       # slow arc around the subject
	_glide(pos + Vector3(sin(a) * 8.0, 3.6, cos(a) * 8.0), pos + Vector3.UP * 1.2, delta)
	return 58.0

func _glide(want: Vector3, look: Vector3, delta: float) -> void:
	var anchor: Vector3 = _cine_unit.global_position + Vector3.UP * 1.7
	want = anchor + (want - anchor) * _clear(anchor, want - anchor, null)
	var cut := camera.global_position.distance_to(want) > 14.0
	var k := 1.0 if cut else 1.0 - exp(-delta * 4.5)
	camera.global_position = camera.global_position.lerp(want, k)
	if camera.global_position.distance_to(look) < 0.3: return
	var target := camera.global_transform.looking_at(look)
	camera.global_basis = camera.global_basis.orthonormalized().slerp(target.basis, 1.0 if cut else 1.0 - exp(-delta * 5.0))

## Pick the soldier with the most enemies close by, with some luck so the view keeps moving around.
func _next_shot() -> void:
	_cine_t = SHOT_TIME; _cine_seed = randf()
	var r := randf()
	_cine_kind = 0 if r < 0.5 else (1 if r < 0.88 else 2)
	var best = null; var bs := -INF
	for u in match_node.units:
		if not is_instance_valid(u) or not u.alive: continue
		var s := randf() * 2.5
		for o in match_node.units:
			if is_instance_valid(o) and o.team != u.team and o.global_position.distance_squared_to(u.global_position) < 900.0: s += 1.0
		if u.is_hero: s += 2.0
		if s > bs: bs = s; best = u
	_cine_unit = best
	if best == null: _cine_kind = 2; _cine_t = 1.5
