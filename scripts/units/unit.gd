extends CharacterBody3D
## One soldier or hero. Players and bots drive it only through `cmd`, `yaw` and `pitch`.
##
## Time base: every timestamp here (next_time, reloading_until, ability_ready_at, spawned_at, last_hit_time, buff "until")
## is compared with now(), which is match.elapsed when a match exists.
##
## buffs: name -> {"until": time, "value": float}. Use add_buff / has_buff / buff_value / clear_buff. Names movement understands:
##   "speed" value = multiplier        "slow" value = multiplier (<1)     "hover" value = lift speed; jump held rises, otherwise glides
##   "dash" keeps launch velocity, no gravity     "shield" value = damage multiplier taken from the front (0..1)
##   "resist" value = damage multiplier           "stun" value unused, no input is obeyed       "cloak" clears `cloaked` when it runs out

const LAYER_UNIT := 2
const MASK := 1 | 4 | 8
const GRAVITY := 19.0
const JUMP_SPEED := 7.0
const STEP_HEIGHT := 0.55
const SPRINT_MULT := 1.45
const CROUCH_MULT := 0.5
const AIM_MULT := 0.62
const ROLL_TIME := 0.62
const ROLL_COST := 24.0
const SPRINT_DRAIN := 13.0
const ENERGY_REGEN := 24.0
const CORPSE_TIME := 7.0
const ENTER_RANGE := 2.6
const SAFE_FALL := 17.0
const FALL_DAMAGE := 9.0
const PITCH_LIMIT := 1.45

var match: Node                  # the match node; inside this file use _m, because `match` is also a keyword
var _m: Node
var class_id := ""
var def := {}
var faction := ""
var team := 0
var is_player := false           # the person at this computer
var person := 0                  # which person plays this soldier, 0 for a bot. See match.people
var nid := 0                     # number shared by all computers in an online battle
var remote := false              # moved by another computer; `track` holds what it reports
var track: RefCounted = null
var is_hero := false
var unit_name := ""
var hp := 100.0
var max_hp := 100.0
var alive := true
var yaw := 0.0
var pitch := 0.0
var crouching := false
var sprinting := false
var aiming := false
var grounded := true
var rolling := false
var energy := 100.0
var weapons: Array = []
var weapon_index := 0
var grenades := 0
var max_grenades := 0
var ability_ready_at := 0.0
var vehicle: Node3D = null: set = _set_vehicle
var seat := -1
var cmd := {"move": Vector2.ZERO, "jump": false, "crouch": false, "sprint": false, "fire": false, "aim": false, "reload": false,
	"grenade": false, "ability": false, "use": false, "weapon": -1}
var brain = null
var model: Node3D
var spawned_at := 0.0
var last_attacker = null
var last_hit_time := -100.0
var cloaked := false: set = _set_cloaked
var buffs := {}
var squad := -1

var _shape: CapsuleShape3D
var _col: CollisionShape3D
var _stand_h := 1.8
var _crouch_h := 1.25
var _hvel := Vector3.ZERO        # horizontal velocity we want to keep through wall slides
var _vy := 0.0
var _prev := {"jump": false, "crouch": false, "grenade": false, "ability": false, "use": false, "reload": false, "fire": false}
var _roll_until := -1.0
var _roll_dir := Vector3.FORWARD
var _launch_until := -1.0
var _coyote := 0.0
var _regen_delay := 0.0
var _exhausted := false
var _step_vis := 0.0             # visual offset that hides step-up pops
var _step_dist := 0.0
var _swap_until := -1.0
var _throw_until := -1.0
var mods := {}                   # race trait, see races.gd
var _melee := {}                 # pending melee hit {"at","weapon"}
var _dead_for := 0.0
var _sep := Vector3.ZERO
var _tick := 0
var _clock := 0.0
var _in_air_time := 0.0
var _floor_n := Vector3.UP

func setup(match_: Node, class_id_: String, team_: int, is_player_: bool) -> void:
	self.match = match_; _m = match_; class_id = class_id_; team = team_; is_player = is_player_
	def = Data.unit_def(class_id)
	faction = def.faction; is_hero = def.hero
	max_hp = float(def.hp); hp = max_hp; mods = Data.FACTIONS[faction].get("mods", {})
	grenades = int(def.grenades); max_grenades = grenades
	if unit_name == "": unit_name = def.name
	weapons.clear()
	for id: String in def.weapons:
		var wd: Dictionary = Data.WEAPONS[id]
		weapons.append({"id": id, "def": wd, "mag": int(wd.mag), "reserve": int(wd.reserve * float(mods.get("reserve", 1.0))), "heat": 0.0, "next_time": 0.0, "reloading_until": 0.0})

func _ready() -> void:
	track = preload("res://scripts/net/track.gd").new()
	collision_layer = LAYER_UNIT; collision_mask = MASK
	floor_max_angle = deg_to_rad(50.0); floor_snap_length = 0.45; floor_block_on_wall = true; floor_constant_speed = true
	max_slides = 4; safe_margin = 0.02
	add_to_group("units")
	_stand_h = float(def.get("height", 1.8)); _crouch_h = _stand_h * 0.69
	_shape = CapsuleShape3D.new(); _shape.radius = float(def.get("radius", 0.4)); _shape.height = _stand_h
	_col = CollisionShape3D.new(); _col.shape = _shape; _col.position.y = _stand_h * 0.5
	add_child(_col)
	var script = load("res://scripts/units/soldier_model.gd")
	if script:
		model = script.new(); add_child(model)
		var tc := Color(1, 1, 1)
		if _m and _m.has_method("team_color"): tc = _m.team_color(team)
		else: tc = Data.FACTIONS[faction].color
		model.build(class_id, tc)
	spawned_at = now()
	_tick = get_instance_id() % 7
	_apply_yaw()

func now() -> float:
	if _m and "elapsed" in _m: return float(_m.elapsed)
	return _clock

# ------------------------------------------------------------------ queries

func height_now() -> float: return _crouch_h if (crouching or rolling) else _stand_h
func eye_pos() -> Vector3:
	return global_position + Vector3(0, height_now() * 0.91 + _step_vis, 0)
func head_pos() -> Vector3: return global_position + Vector3(0, height_now() - 0.2, 0)
func center_pos() -> Vector3: return global_position + Vector3(0, height_now() * 0.55, 0)
## World height above which a hit counts as a headshot.
func head_line() -> float: return global_position.y + height_now() * 0.82
func aim_dir() -> Vector3:
	var c := cos(pitch)
	return Vector3(-sin(yaw) * c, sin(pitch), -cos(yaw) * c)
func forward() -> Vector3: return Vector3(-sin(yaw), 0, -cos(yaw))
func muzzle_pos() -> Vector3:
	if model and is_instance_valid(model) and model.get("muzzle") and model.muzzle.is_inside_tree(): return model.muzzle.global_position
	return eye_pos() + aim_dir() * 0.7 + Vector3(0, -0.15, 0)
func current_weapon() -> Dictionary: return weapons[weapon_index] if weapon_index < weapons.size() else {}
func is_reloading() -> bool:
	var w := current_weapon()
	return not w.is_empty() and float(w.reloading_until) > 0.0
## 0..1 progress of the current reload, 1 when not reloading.
func reload_progress() -> float:
	var w := current_weapon()
	if w.is_empty() or float(w.reloading_until) <= 0.0: return 1.0
	return clampf(1.0 - (float(w.reloading_until) - now()) / maxf(float(w.def.reload) * float(mods.get("reload", 1.0)), 0.01), 0.0, 1.0)
func ability_progress() -> float:
	return clampf(1.0 - (ability_ready_at - now()) / maxf(float(def.cooldown) * float(mods.get("cooldown", 1.0)), 0.01), 0.0, 1.0)
## Multiplier on weapon spread from stance, movement and sustained fire.
func spread_mult() -> float:
	var w := current_weapon()
	var m := 1.0 + float(w.get("heat", 0.0)) * 1.1
	if aiming: m *= 0.55
	if crouching: m *= 0.75
	if not grounded: m *= 1.7
	else: m *= 1.0 + clampf(_hvel.length() / 12.0, 0.0, 0.5)
	return m

# ------------------------------------------------------------------ buffs

func add_buff(name_: String, seconds: float, value := 1.0) -> void:
	buffs[name_] = {"until": now() + seconds, "value": value}
	var net = _net()
	if net != null: net.buffed(self, name_, seconds, value)
func clear_buff(name_: String) -> void: buffs.erase(name_)
func has_buff(name_: String) -> bool:
	if not buffs.has(name_): return false
	return _buff_until(buffs[name_]) > now()
func buff_value(name_: String, fallback := 1.0) -> float:
	if not has_buff(name_): return fallback
	var b = buffs[name_]
	return float(b.get("value", fallback)) if b is Dictionary else fallback
func _buff_until(b) -> float:
	if b is Dictionary: return float(b.get("until", 0.0))
	if b is bool: return INF if b else 0.0
	return float(b)
func _expire_buffs(t: float) -> void:
	if buffs.is_empty(): return
	for k in buffs.keys():
		if _buff_until(buffs[k]) <= t:
			buffs.erase(k)
			if k == "cloak": cloaked = false

func _set_cloaked(v: bool) -> void:
	if cloaked == v: return
	cloaked = v
	if not v: buffs.erase("cloak")
	if model and is_instance_valid(model): model.set_cloak(v)

# ------------------------------------------------------------------ main loop

func _physics_process(delta: float) -> void:
	_clock += delta; _tick += 1
	if not alive:
		_corpse(delta); return
	var t := now()
	_expire_buffs(t)
	if remote: _follow(delta, t); return
	if vehicle != null:
		if is_instance_valid(vehicle): _ride(); return
		vehicle = null
	_apply_yaw()
	_move(delta, t)
	_fight(delta, t)
	_remember()

func _process(delta: float) -> void:
	if model == null or not is_instance_valid(model): return
	if vehicle != null: return
	_step_vis = lerpf(_step_vis, 0.0, 1.0 - exp(-delta * 14.0))
	model.position.y = _step_vis
	model.animate(delta, self)

## The online battle this soldier is part of, or null.
func _net(): return _m.get("net") if _m != null else null
func _guest() -> bool: return _m != null and _m.get("guest") == true

## Takes position and stance from the reports of the computer that controls this soldier, and makes the matching sounds and motions.
func _follow(delta: float, t: float) -> void:
	if mods.has("regen") and hp < max_hp and t - last_hit_time > 5.0 and not _guest(): hp = minf(max_hp, hp + float(mods.regen) * delta)
	if vehicle != null:
		if is_instance_valid(vehicle): global_position = vehicle.global_position
		else: vehicle = null
		return
	if not track.at(_net().time_for(self)): _apply_yaw(); return
	var f: int = track.flags; var was_air := not grounded; var was_rolling := rolling
	global_position = track.pos; yaw = track.yaw; pitch = track.pitch; velocity = track.vel; _hvel = Vector3(velocity.x, 0, velocity.z); _apply_yaw()
	sprinting = f & 2 != 0; aiming = f & 4 != 0; grounded = f & 8 != 0; rolling = f & 16 != 0
	_set_low(f & 17 != 0, f & 1 != 0)
	if cloaked != (f & 32 != 0): cloaked = f & 32 != 0
	var wi := (f >> 8) & 3
	if wi != weapon_index and wi < weapons.size():
		current_weapon().reloading_until = 0.0; weapon_index = wi
		if model: model.play("swap")
	var w := current_weapon()
	if f & 64 != 0 and w.reloading_until <= 0.0:
		w.reloading_until = t + float(w.def.reload) * float(mods.get("reload", 1.0)); Bus.reload_started.emit(self, w.id)
		if model: model.play("reload")
	elif f & 64 == 0 and w.reloading_until > 0.0: w.reloading_until = 0.0
	if rolling and not was_rolling and model: model.play("roll")
	if not grounded:
		if not was_air and velocity.y > 2.0:
			Bus.jumped.emit(self)
			if model: model.play("jump")
		_vy = velocity.y
	elif was_air:
		if _vy < -2.5:
			Bus.landed.emit(self, -_vy)
			if model: model.play("land")
		_vy = 0.0
	_steps(delta)

func _apply_yaw() -> void:
	pitch = clampf(pitch, -PITCH_LIMIT, PITCH_LIMIT)
	rotation = Vector3(0, yaw, 0)

func _remember() -> void:
	for k in _prev: _prev[k] = bool(cmd.get(k, false))
func _pressed(k: String) -> bool: return bool(cmd.get(k, false)) and not _prev[k]

func _move(delta: float, t: float) -> void:
	var stunned := has_buff("stun")
	var mv: Vector2 = Vector2.ZERO if stunned else cmd.get("move", Vector2.ZERO)
	if mv.length_squared() > 1.0: mv = mv.normalized()
	var fwd := forward(); var right := Vector3(-fwd.z, 0, fwd.x)
	var wish := right * mv.x + fwd * mv.y
	var w := current_weapon()
	var busy: bool = bool(cmd.get("fire", false)) or t < _throw_until
	rolling = t < _roll_until
	aiming = bool(cmd.get("aim", false)) and not rolling and not stunned
	if mods.has("regen") and hp < max_hp and t - last_hit_time > 5.0 and not _guest(): hp = minf(max_hp, hp + float(mods.regen) * delta)
	# sprint and stamina
	var want_sprint: bool = bool(cmd.get("sprint", false)) and mv.y > 0.35 and not aiming and not busy and not stunned
	if _exhausted and energy > 25.0: _exhausted = false
	sprinting = want_sprint and not _exhausted and not rolling and energy > 0.0 and (grounded or sprinting)
	if sprinting and _hvel.length_squared() > 4.0:
		energy = maxf(0.0, energy - SPRINT_DRAIN * delta); _regen_delay = 0.5
		if energy <= 0.0: _exhausted = true; sprinting = false
	elif _regen_delay > 0.0: _regen_delay -= delta
	else: energy = minf(100.0, energy + ENERGY_REGEN * delta)
	# crouch and roll
	if _pressed("crouch") and sprinting and grounded and not rolling and energy >= ROLL_COST * 0.5:
		energy = maxf(0.0, energy - ROLL_COST); _regen_delay = 0.7
		_roll_until = t + ROLL_TIME; rolling = true; sprinting = false
		_roll_dir = wish.normalized() if wish.length_squared() > 0.01 else fwd
		if model: model.play("roll")
	var want_crouch: bool = bool(cmd.get("crouch", false)) and grounded and not sprinting and not stunned
	if want_crouch or rolling: _set_low(true, want_crouch and not rolling)
	elif crouching or _shape.height < _stand_h - 0.01:
		if _can_stand(): _set_low(false, false)
		else: crouching = true
	# target speed
	var speed := float(def.speed) * buff_value("speed") * buff_value("slow")
	if sprinting: speed *= SPRINT_MULT * float(mods.get("sprint", 1.0))
	elif crouching: speed *= CROUCH_MULT
	elif aiming: speed *= AIM_MULT
	if mv.y < -0.1 and not sprinting: speed *= 0.82
	if not w.is_empty() and w.def.get("base", w.id) == "rotary_drill" and bool(cmd.get("fire", false)): speed *= 0.65
	var hovering := has_buff("hover"); var dashing := has_buff("dash")
	var accel := 60.0 if grounded else (22.0 if hovering else 11.0)
	if t < _launch_until: accel = 3.0
	if rolling:
		_hvel = _roll_dir * maxf(float(def.speed) * 1.75 * (1.0 - 0.35 * (1.0 - (_roll_until - t) / ROLL_TIME)), 4.0)
	elif not dashing:
		var target := wish * speed
		# in the air keep momentum unless the player steers
		if grounded or mv != Vector2.ZERO: _hvel = _hvel.move_toward(target, accel * delta)
	# vertical
	if grounded: _coyote = 0.1
	else: _coyote -= delta
	if _pressed("jump") and _coyote > 0.0 and not rolling and not stunned and _vy <= 0.5:
		if not crouching or _can_stand():
			if crouching: _set_low(false, false)
			_vy = JUMP_SPEED * float(mods.get("jump", 1.0)); grounded = false; _coyote = 0.0
			energy = maxf(0.0, energy - 6.0); _regen_delay = maxf(_regen_delay, 0.3)
			Bus.jumped.emit(self)
			if model: model.play("jump")
	if dashing: _vy = maxf(_vy, 0.0) * 0.9
	elif hovering:
		var lift := buff_value("hover", 6.0)
		if lift < 2.0: lift = 6.0
		var tv := lift if bool(cmd.get("jump", false)) else -1.6
		_vy = move_toward(_vy, tv, (30.0 if _vy < tv else 14.0) * delta)
	elif not grounded: _vy = maxf(_vy - GRAVITY * delta, -45.0)
	elif _vy < 0.0: _vy = 0.0
	# soft push away from other soldiers, checked every few ticks
	if (_tick % 5) == 0: _separate()
	var was_grounded := grounded
	velocity = _hvel + _sep + Vector3(0, _vy, 0)
	if grounded and _vy <= 0.0: velocity.y = -1.0
	floor_snap_length = 0.45 if _vy <= 0.0 else 0.0
	var fall_speed := -_vy
	var before := global_position
	move_and_slide()
	grounded = is_on_floor()
	if was_grounded or grounded: _try_step(before, delta)
	if grounded:
		_floor_n = get_floor_normal() if is_on_floor() else Vector3.UP
		if not was_grounded:
			_vy = 0.0
			if fall_speed > 2.5:
				Bus.landed.emit(self, fall_speed)
				if model: model.play("land")
				if fall_speed > SAFE_FALL and not hovering: take_damage((fall_speed - SAFE_FALL) * FALL_DAMAGE, null, "fall")
				if not alive: return
			_launch_until = -1.0
		elif _vy < 0.0: _vy = 0.0
		_in_air_time = 0.0
	else:
		_in_air_time += delta
		if is_on_ceiling() and _vy > 0.0: _vy = 0.0
		if was_grounded and _vy <= 0.0: _vy = 0.0
	# lose speed into walls so we do not stick or keep pushing
	if is_on_wall() and not rolling:
		var n := get_wall_normal(); n.y = 0.0
		if n.length_squared() > 0.01:
			n = n.normalized(); var into := _hvel.dot(n)
			if into < 0.0: _hvel -= n * into * 0.8
	_steps(delta)

## Footsteps by distance travelled.
func _steps(delta: float) -> void:
	if grounded and not rolling:
		var sp := Vector2(_hvel.x, _hvel.z).length()
		if sp > 1.0:
			_step_dist += sp * delta
			if _step_dist > (2.5 if sprinting else (1.4 if crouching else 1.95)):
				_step_dist = 0.0
				if not crouching: Bus.footstep.emit(self)

func _set_low(low: bool, crouch_state: bool) -> void:
	crouching = crouch_state
	var h := _crouch_h if low else _stand_h
	if absf(_shape.height - h) > 0.001:
		_shape.height = h; _col.position.y = h * 0.5

func _can_stand() -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var s := SphereShape3D.new(); s.radius = _shape.radius * 0.85; q.shape = s
	q.transform = Transform3D(Basis.IDENTITY, global_position + Vector3(0, _stand_h - s.radius, 0)); q.collision_mask = 1 | 8
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()

## Climb ledges up to STEP_HEIGHT that a capsule cannot slide over.
func _try_step(before: Vector3, delta: float) -> void:
	if not is_on_wall() or _vy > 0.5: return
	var n := get_wall_normal()
	var want := Vector3(_hvel.x, 0, _hvel.z)
	if want.length_squared() < 0.6 or want.normalized().dot(n) > -0.25: return
	var dir := want.normalized()
	var hit := KinematicCollision3D.new()
	var up := Vector3(0, STEP_HEIGHT, 0); var base := Transform3D(global_basis, global_position)
	if test_move(base, up, hit): up = hit.get_travel()
	if up.y < 0.05: return
	base.origin += up
	# reach further onto the tread until the capsule rests on something walkable instead of the step's edge
	var landing := Vector3.INF
	for reach: float in [maxf(want.length() * delta, 0.12), 0.24, 0.36]:
		var from := base; var fwd := dir * reach
		if test_move(from, fwd): return
		from.origin += fwd
		if test_move(from, Vector3(0, -up.y - 0.05, 0), hit) and hit.get_normal().y > 0.66:
			landing = from.origin + hit.get_travel(); break
	if landing == Vector3.INF: return
	var rise := landing.y - global_position.y
	if rise < 0.03 or rise > STEP_HEIGHT + 0.02: return
	_step_vis = clampf(_step_vis - (landing.y - before.y), -0.7, 0.7)
	global_position = landing
	grounded = true; _vy = 0.0

func _separate() -> void:
	_sep = Vector3.ZERO
	if _m == null: return
	var list = _m.get("units")
	if not (list is Array): return
	var p := global_position; var r := _shape.radius
	for u in list:
		if u == self or not is_instance_valid(u) or not u.alive or u.vehicle != null: continue
		var d: Vector3 = p - u.global_position
		if absf(d.y) > 1.6: continue
		d.y = 0.0
		var want: float = r + float(u.def.radius) - 0.05
		var l2 := d.length_squared()
		if l2 >= want * want: continue
		if l2 < 0.0004: d = Vector3(randf() - 0.5, 0, randf() - 0.5); l2 = maxf(d.length_squared(), 0.001)
		var l := sqrt(l2)
		_sep += d / l * minf((want - l) * 7.0, 3.0)
	_sep = _sep.limit_length(3.0)

## Throw this unit (explosions, dash, hover kick, hooks).
func launch(vel: Vector3) -> void:
	if not alive or vehicle != null: return
	var net = _net()
	if net != null and net.divert_launch(self, vel): return
	_hvel = Vector3(vel.x, 0, vel.z); _vy = vel.y; velocity = vel
	if vel.y > 0.5: grounded = false; _coyote = 0.0
	_launch_until = now() + 0.45; _roll_until = -1.0

# ------------------------------------------------------------------ fighting

func _combat() -> Node:
	if _m == null: return null
	var c = _m.get("combat")
	return c if c != null and is_instance_valid(c) else null

func _fight(delta: float, t: float) -> void:
	var stunned := has_buff("stun")
	for w: Dictionary in weapons:
		if w.heat > 0.0: w.heat = maxf(0.0, w.heat - delta * (1.6 if t > w.next_time else 0.5))
	if stunned: return
	if _pressed("use"): _use()
	if vehicle != null: return
	var wi := int(cmd.get("weapon", -1))
	if wi >= 0: switch_weapon(wi)
	var w := current_weapon()
	if w.is_empty(): return
	# finish reload
	if w.reloading_until > 0.0 and t >= w.reloading_until:
		w.reloading_until = 0.0
		var need: int = int(w.def.mag) - int(w.mag); var take := mini(need, int(w.reserve))
		w.mag += take; w.reserve -= take
	if _pressed("reload"): start_reload()
	# delayed melee contact so the hit lands with the swing
	if not _melee.is_empty() and t >= float(_melee.at):
		var mw: Dictionary = _melee.weapon; _melee = {}
		_emit_shot(mw)
	if _pressed("grenade") and grenades > 0 and t >= _throw_until and not rolling: _throw_grenade(t)
	if _pressed("ability") and t >= ability_ready_at and not rolling: _use_ability(t)
	if rolling or t < _swap_until or t < _throw_until or not bool(cmd.get("fire", false)): return
	if w.reloading_until > 0.0 or t < w.next_time: return
	var auto: bool = w.def.auto or w.def.kind == "beam" or w.def.kind == "melee"
	if not auto and _prev.fire: return
	if int(w.def.mag) > 0 and int(w.mag) <= 0:
		if int(w.reserve) > 0: start_reload()
		elif not _prev.fire:
			if is_player: Bus.ui_sound.emit("deny")
			if weapon_index == 0 and weapons.size() > 1: switch_weapon(1)
		return
	_shoot(w, t)

func _shoot(w: Dictionary, t: float) -> void:
	var gap := 60.0 / maxf(float(w.def.rpm), 1.0)
	# carry the remainder so fast weapons keep their true rate at 60 ticks
	w.next_time = (w.next_time if t - w.next_time < 0.02 else t) + gap
	if int(w.def.mag) > 0: w.mag -= 1
	sprinting = false
	if cloaked: cloaked = false
	if w.def.kind == "melee":
		if model: model.play("melee")
		_melee = {"at": t + minf(0.24, gap * 0.4), "weapon": w}
	else:
		w.heat = minf(1.0, w.heat + clampf(gap * 0.9, 0.04, 0.4))
		_emit_shot(w)
		if model: model.play("fire")
	if int(w.def.mag) > 0 and int(w.mag) <= 0 and int(w.reserve) > 0: start_reload()

func _emit_shot(w: Dictionary) -> void:
	var c := _combat()
	if c == null: return
	var origin := eye_pos(); var dir := aim_dir()
	var extra := {"attacker": self, "spread_mult": spread_mult()}
	if w.def.kind != "melee":
		# Aim is measured from the eye; shots leave the muzzle and converge on the same point.
		var space := get_world_3d().direct_space_state
		var muzzle := muzzle_pos()
		var far := origin + dir * minf(float(w.def.range), 200.0)
		var q := PhysicsRayQueryParameters3D.create(origin, far, 1 | 2 | 4 | 8, [get_rid()])
		var hit := space.intersect_ray(q)
		if not hit.is_empty(): far = hit.position
		if origin.distance_squared_to(far) > 4.0:
			q = PhysicsRayQueryParameters3D.create(origin, muzzle, 1 | 8)
			if space.intersect_ray(q).is_empty():
				dir = (far - muzzle).normalized(); origin = muzzle
		extra["muzzle"] = muzzle
	c.fire(self, w.id, origin, dir, team, extra)

func start_reload() -> void:
	var w := current_weapon()
	if w.is_empty() or w.reloading_until > 0.0 or int(w.def.mag) <= 0 or int(w.mag) >= int(w.def.mag) or int(w.reserve) <= 0: return
	w.reloading_until = now() + float(w.def.reload) * float(mods.get("reload", 1.0))
	if model: model.play("reload")
	Bus.reload_started.emit(self, w.id)

func switch_weapon(i: int) -> void:
	if i == weapon_index or i < 0 or i >= weapons.size(): return
	current_weapon().reloading_until = 0.0
	weapon_index = i; _swap_until = now() + 0.35
	if model: model.play("swap")

func _throw_grenade(t: float) -> void:
	var c := _combat()
	if c == null: return
	_throw_until = t + 0.55
	current_weapon().reloading_until = 0.0
	if cloaked: cloaked = false
	var had := grenades
	if model: model.play("throw")
	c.throw_grenade(self)
	if grenades == had: grenades -= 1     # combat may count it itself

func _use_ability(t: float) -> void:
	var c := _combat()
	if c == null: return
	var before := ability_ready_at
	var r = c.use_ability(self)
	if r is bool and not r: return         # combat refused: no cooldown
	if model: model.play("ability")
	if ability_ready_at == before: ability_ready_at = t + float(def.cooldown) * float(mods.get("cooldown", 1.0))
	if _net() != null: _net().ability_done(self)

## Refill from a crate: one spare magazine for each weapon and a grenade. Returns true if anything was gained.
func add_ammo() -> bool:
	var gained := false
	if remote and person != 0 and not _guest(): _net().tell(["ammo"], 0, person); return true      # only their own computer counts their rounds
	for w: Dictionary in weapons:
		var full := int(w.def.reserve * float(mods.get("reserve", 1.0)))
		if int(w.def.mag) > 0 and int(w.reserve) < full:
			w.reserve = mini(full, int(w.reserve) + maxi(int(w.def.mag), ceili(full * 0.2))); gained = true
	if grenades < max_grenades: grenades += 1; gained = true
	return gained

func heal(amount: float, healer = null) -> void:
	if not alive or amount <= 0.0 or hp >= max_hp or _guest(): return
	var got := minf(amount, max_hp - hp)
	hp += got
	Bus.unit_healed.emit(self, got, healer)

func take_damage(amount: float, attacker, weapon_id: String, hit_pos := Vector3.ZERO, headshot := false) -> void:
	if not alive or amount <= 0.0: return
	if attacker != null and not is_instance_valid(attacker): attacker = null
	if _guest(): _net().report_hit(self, amount, attacker, weapon_id, hit_pos, headshot); return      # the host decides
	amount *= buff_value("resist") * _trait_guard(attacker, weapon_id, headshot)
	if has_buff("shield"):
		var src := hit_pos
		if attacker != null and attacker is Node3D: src = attacker.global_position
		var to := src - global_position; to.y = 0.0
		if src != Vector3.ZERO and to.normalized().dot(forward()) > 0.35: amount *= clampf(buff_value("shield", 0.25), 0.0, 1.0)
	if person != 0 and attacker != null and attacker != self and attacker.get("person") in [0, null] and _m != null and is_instance_valid(_m.get("ai")) and _m.ai.has_method("human_guard"): amount *= _m.ai.human_guard(self)
	if amount <= 0.0: return
	hp -= amount
	last_hit_time = now()
	if attacker != null: last_attacker = attacker
	if cloaked and amount > 4.0: cloaked = false
	if model: model.play("hit")
	if model and hit_pos != Vector3.ZERO: model.hit_from(to_local(hit_pos))
	Bus.unit_damaged.emit(self, amount, attacker, weapon_id, hit_pos)
	if hp <= 0.0:
		_death_push(attacker, hit_pos, headshot)
		die(attacker, weapon_id)

## Online guest: the host says we were hurt.
func feel(amount: float, attacker, weapon_id: String, hit_pos: Vector3) -> void:
	hp = maxf(0.1, hp - amount); last_hit_time = now()
	if attacker != null: last_attacker = attacker
	if cloaked and amount > 4.0: cloaked = false
	if model:
		model.play("hit")
		if hit_pos != Vector3.ZERO: model.hit_from(to_local(hit_pos))
	Bus.unit_damaged.emit(self, amount, attacker, weapon_id, hit_pos)

## Damage multiplier from the race traits of both sides.
func _trait_guard(attacker, weapon_id: String, headshot: bool) -> float:
	var k := 1.0; var wd: Dictionary = Data.WEAPONS.get(weapon_id, {})
	if not wd.is_empty():
		if float(wd.splash) > 0.0: k *= float(mods.get("blast", 1.0))
		elif wd.kind != "melee": k *= float(mods.get("hide", 1.0))
	if headshot: k *= float(mods.get("head", 1.0))
	if crouching: k *= float(mods.get("crouch", 1.0))
	if attacker != null and attacker != self and "mods" in attacker and attacker.hp < attacker.max_hp * 0.5: k *= float(attacker.mods.get("rage", 1.0))
	return k

func _death_push(attacker, hit_pos: Vector3, headshot: bool) -> void:
	var src = null
	if attacker != null and attacker is Node3D: src = attacker.global_position
	elif hit_pos != Vector3.ZERO: src = hit_pos
	if src == null or model == null: return
	var d: Vector3 = to_local(global_position * 2.0 - src); d.y = 0.0
	model.death_dir = d.normalized() if d.length_squared() > 0.001 else Vector3(0, 0, 1)
	model.death_head = headshot

func die(killer, weapon_id: String) -> void:
	if not alive: return
	if killer != null and not is_instance_valid(killer): killer = null
	alive = false; hp = 0.0
	sprinting = false; aiming = false; rolling = false
	if vehicle != null:
		var v := vehicle
		if is_instance_valid(v) and v.get("alive") and v.has_method("exit"): v.exit(self)
		vehicle = null
		if model: model.visible = false     # nobody sees riders die inside a hull
	cloaked = false; buffs.clear()
	collision_layer = 0; collision_mask = 1
	remove_from_group("units")
	if model: model.set_first_person(false); model.play("die")
	Bus.unit_killed.emit(self, killer, weapon_id)

func _corpse(delta: float) -> void:
	_dead_for += delta
	if _dead_for < CORPSE_TIME - 1.5:
		if not is_on_floor() or _dead_for < 0.5:
			_vy = maxf(_vy - GRAVITY * delta, -45.0)
			_hvel = _hvel.move_toward(Vector3.ZERO, 9.0 * delta)
			velocity = _hvel + Vector3(0, _vy, 0)
			move_and_slide()
			if is_on_floor(): _vy = 0.0
	else: position.y -= delta * 0.5
	if _dead_for > CORPSE_TIME:
		if _m and _m.get("units") is Array: _m.units.erase(self)
		queue_free()

# ------------------------------------------------------------------ vehicles

func _use() -> void:
	if _m == null: return
	var v := nearest_vehicle()
	if v and _guest(): _net().ask(["use", v.nid])
	elif v and v.has_method("enter"): v.enter(self)

## Closest vehicle this unit could climb into right now, or null. The HUD can use it for a prompt.
func nearest_vehicle() -> Node3D:
	if _m == null or not (_m.get("vehicles") is Array): return null
	var best: Node3D = null; var bd := INF
	for v in _m.vehicles:
		if not is_instance_valid(v) or not v.alive: continue
		var size: Vector3 = v.def.size
		var l: Vector3 = v.to_local(global_position)
		var dx := maxf(absf(l.x) - size.x * 0.5, 0.0); var dz := maxf(absf(l.z) - size.z * 0.5, 0.0)
		var d := sqrt(dx * dx + dz * dz)
		if d > ENTER_RANGE or absf(l.y) > size.y + 1.5 or d >= bd: continue
		if v.has_method("can_enter") and not v.can_enter(self): continue
		best = v; bd = d
	return best

func _set_vehicle(v: Node3D) -> void:
	if v == vehicle: return
	vehicle = v
	if _shape == null: return
	var riding := v != null
	crouching = false; sprinting = false; aiming = false; rolling = false
	_roll_until = -1.0; _melee = {}
	_hvel = Vector3.ZERO; _vy = 0.0; _sep = Vector3.ZERO; velocity = Vector3.ZERO
	_col.set_deferred("disabled", riding)
	if alive: collision_layer = 0 if riding else LAYER_UNIT; collision_mask = 0 if riding else MASK
	if riding:
		if cloaked: cloaked = false
		if model: model.visible = false
	else:
		seat = -1; grounded = false; _launch_until = -1.0
		_set_low(false, false)
		if model and alive: model.visible = true
	_remember()

func _ride() -> void:
	global_position = vehicle.global_position
	if _pressed("use") and vehicle.has_method("exit"):
		var v := vehicle
		if _guest(): _net().ask(["exit"])
		else: v.exit(self)
	_remember()
