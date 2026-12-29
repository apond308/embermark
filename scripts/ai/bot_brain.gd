extends RefCounted
## One bot. think() runs a few times a second and decides; drive() runs every physics tick and steers.
## Writes only unit.cmd / yaw / pitch on foot, and vehicle.cmd while riding.
const EYE := 1.6
const SIGHT := {"assault": 85.0, "breacher": 95.0, "marksman": 190.0, "support": 75.0, "special": 85.0, "hero": 100.0}
## On the way to an objective only enemies this close are worth stopping for, unless somebody is already hitting us.
const ENGAGE := {"assault": 40.0, "breacher": 48.0, "marksman": 190.0, "support": 28.0, "special": 36.0, "hero": 45.0}
## [too close, ideal, too far] in metres
const RANGES := {"assault": [7.0, 24.0, 55.0], "breacher": [12.0, 30.0, 70.0], "marksman": [28.0, 80.0, 190.0],
	"support": [3.0, 11.0, 26.0], "special": [5.0, 16.0, 40.0], "hero": [6.0, 22.0, 60.0]}

var unit: Node3D
var director: Node
var mt: Node
var nav: Node
var id := 0
var team := 0
var role := "assault"
var skill := 0.5                 # 0..1, varies per bot around the match difficulty
var bold := 0.5                  # personality: pushes or hangs back
var next_think := 0.0
var last_think := 0.0
var squad: Dictionary = {}

# goal handed down by the director
var goal := {}                   # {kind: attack|defend|overwatch, post, pos, flank(Vector3 or null)}
var state := "goto"              # goto hold fight cover heal hunt board
var state_until := 0.0

# senses
var target: Node3D = null
var target_visible := false
var target_seen_at := -100.0
var target_since := 0.0
var react_at := 0.0
var last_known := Vector3.ZERO
var last_vel := Vector3.ZERO
var look_hint := Vector3.ZERO
var look_until := -1.0
var notice := {}                 # enemy instance id -> 0..1.4, how sure we are that somebody is there; 1 means seen
var human_amp := 1.0             # extra aim error against a person, from the director
var hurt_at := -100.0
var hurt_recent := 0.0
var near_friends: Array = []

# movement
var path := PackedVector3Array()
var path_i := 0
var dest := Vector3.ZERO
var has_dest := false
var path_pending := false
var path_at := -100.0
var via_flank := false
var strafe := 0.0
var strafe_until := 0.0
var pressing := false            # keep following the path while shooting
var wish := Vector3.ZERO
var stuck_pos := Vector3.ZERO
var stuck_check := 0.0
var stuck_n := 0
var dodge_dir := Vector3.ZERO
var dodge_until := 0.0
var jump_until := 0.0
var roll_until := 0.0
var bad_goal := 0

# aiming
var noise_t := 0.0
var noise_seed := 0.0
var est_for := 0                 # whose movement est_pos follows
var est_pos := Vector3.ZERO      # where we believe the target is: our eyes run a little behind
var est_vel := Vector3.ZERO
var yaw_v := 0.0                 # the view swings like a hand on a mouse, with weight and a little overshoot
var pitch_v := 0.0
var aim_ready := false
var burst_until := 0.0
var burst_rest := 0.0
var trigger_tick := 0
var fire_plan := false
var weapon_want := 0
var crouch_want := false
var scan_yaw := 0.0
var scan_at := 0.0

# one-shot button presses: name -> release time
var pulses := {}
var nade_at := 0.0
var nade_yaw := 0.0
var nade_pitch := 0.0
var nade_until := -1.0
var next_nade := 0.0
var next_ability := 0.0

# vehicles
var board: Node3D = null
var board_until := 0.0
var ride_since := 0.0
var v_mode := "go"               # go, siege, reverse; flyers: climb, run, break
var v_until := 0.0
var v_point := Vector3.ZERO
var v_stuck := 0.0
var v_last := Vector3.ZERO
var v_reverse := 0.0
var v_yaw_rate := 0.0
var v_ground := 0.0
var v_ahead := 0.0
var v_pass := 0.0
var v_dismount_at := INF

func setup(u: Node3D, d: Node) -> void:
	unit = u; director = d; mt = d.match_node; nav = d.nav
	id = u.get_instance_id(); team = u.team
	role = str(u.def.get("role", "assault"))
	var diff: float = d.team_skill(team)
	skill = clampf(diff + randf_range(-0.18, 0.18), 0.02, 1.0)
	bold = clampf(randf_range(0.15, 0.95) + (0.2 if role in ["special", "hero"] else 0.0) - (0.25 if role == "marksman" else 0.0), 0.0, 1.0)
	noise_seed = randf() * 100.0
	next_nade = d.now + randf_range(4.0, 14.0)
	next_ability = d.now + randf_range(2.0, 8.0)
	stuck_pos = u.global_position
	u.brain = self
	_clear_cmd()

func valid() -> bool:
	return is_instance_valid(unit) and unit.alive

func set_goal(g: Dictionary) -> void:
	var same: bool = not goal.is_empty() and goal.get("post") == g.get("post") and goal.get("kind") == g.get("kind")
	goal = g; bad_goal = 0
	if same: return
	via_flank = g.get("flank") != null
	if state in ["goto", "hold", "hunt"] or (state == "fight" and not pressing): _enter("goto")

func position() -> Vector3:
	return unit.global_position

# ================================================================= thinking

func think(_dt: float) -> void:
	last_think = director.now
	hurt_recent = maxf(0.0, hurt_recent - _dt * 14.0)
	human_amp = director.human_amp(self)
	if unit.vehicle != null:
		if is_instance_valid(unit.vehicle): _think_vehicle()
		return
	var now: float = director.now
	near_friends = director.friends_near(self, 2.6, 3)
	_perceive(now, _dt)
	_choose_weapon()
	_look_for_mending()
	if state == "board": _think_board(now)
	if state != "board": _decide(now)
	_consider_ability(now)
	_consider_grenade(now)

## How fast we become aware of somebody in view, per second. Near, central, moving or shooting: at once. Far, still, crouched or
## at the edge of the eye: slowly, or never if they get out of sight first.
func _notice_rate(e: Node3D, d: float, facing: float, is_vehicle: bool, now: float) -> float:
	var eff := d * (0.42 if role == "marksman" else 1.0)
	var r := 1.0 / (0.2 + pow(eff / 31.0, 1.7))
	r *= lerpf(0.3, 1.0, smoothstep(0.25, 0.85, facing)) * lerpf(0.65, 1.35, skill)
	if is_vehicle: r *= 2.5
	else:
		var sp := _vel(e).length()
		if sp > 5.0: r *= 1.4
		elif sp < 0.5: r *= 0.75
		if e.get("crouching") == true: r *= 0.55
	if director.is_loud(e, now): r *= 2.5
	if e == unit.last_attacker and now - hurt_at < 3.0: r *= 3.0
	if director.is_human(e): r *= director.human_notice(e)
	return r

func _perceive(now: float, dt: float) -> void:
	for k in notice.keys():
		notice[k] -= 0.12 * dt
		if notice[k] <= 0.0: notice.erase(k)
	var eye: Vector3 = unit.eye_pos()
	var sight: float = SIGHT.get(role, 85.0)
	if goal.get("kind") == "attack" and now - hurt_at > 1.6 and is_instance_valid(goal.get("post")) and _flat(position(), goal.post.global_position) > 32.0: sight = ENGAGE.get(role, 40.0)
	if is_instance_valid(target) and target.alive and _still_hostile(target):
		if _can_see(target, eye, sight * 1.15):
			target_visible = true; target_seen_at = now
			last_known = target.global_position; last_vel = _vel(target)
		else:
			target_visible = false
			if now - target_seen_at > 5.0 + 3.0 * bold: target = null
	else:
		target = null; target_visible = false
	# Look for something better a few candidates at a time; every check is a real ray, so walls hide people.
	var best: Node3D = null
	var fwd: Vector3 = unit.aim_dir()
	var cands: Array = []
	for e in director.hostiles(team):
		if not is_instance_valid(e) or not e.alive or e == target: continue
		var to: Vector3 = e.global_position - eye
		var d := to.length()
		var is_vehicle: bool = e.has_method("can_enter")
		var reach: float = sight * (1.6 if is_vehicle else 1.0)
		if d > reach: continue
		if e.get("cloaked") == true and d > 6.0: continue
		var facing := fwd.dot(to / maxf(d, 0.01))
		if facing < 0.25 and d > 7.0 and not director.is_loud(e, now) and e != unit.last_attacker: continue
		cands.append([_desire(e, d, facing, is_vehicle), e, _notice_rate(e, d, facing, is_vehicle, now)])
	if not cands.is_empty():
		cands.sort_custom(func(a, b): return a[0] < b[0])
		var cur := INF
		if target != null and target_visible:
			cur = _desire(target, eye.distance_to(target.global_position), 1.0, target.has_method("can_enter")) - 14.0
		for i in mini(cands.size(), 3):
			if cands[i][0] > cur: break
			var e: Node3D = cands[i][1]
			if not _can_see(e, eye, 400.0): continue
			var id_e := e.get_instance_id(); var sure: float = minf(1.4, notice.get(id_e, 0.0) + cands[i][2] * dt); notice[id_e] = sure
			if sure >= 1.0:
				if best == null: best = e
			elif sure > 0.35 and target == null and now >= look_until: # "is somebody there?"
				var off := eye.distance_to(e.global_position) * 0.06
				look_hint = e.global_position + Vector3(randf_range(-off, off), 0, randf_range(-off, off)); look_until = now + randf_range(0.5, 1.0)
	if best != null:
		var fresh := target == null or not target_visible
		target = best; target_visible = true; target_seen_at = now; target_since = now
		last_known = best.global_position; last_vel = _vel(best)
		react_at = now + lerpf(0.6, 0.16, skill) * randf_range(0.7, 1.6) * (1.0 if fresh else 0.6)
		if director.is_human(best): react_at += director.human_delay(best) * randf_range(0.6, 1.4)
		director.report_contact(team, best)

func _desire(e: Node3D, d: float, facing: float, is_vehicle: bool) -> float:
	var s := d - facing * 8.0
	if e == unit.last_attacker and director.now - hurt_at < 4.0: s -= 22.0
	if is_vehicle:
		if role == "breacher": s -= 70.0 if _has_launcher_ammo() else -30.0
		elif role == "hero": s -= 5.0
		else: s += 60.0 if e.def["class"] == "heavy" else 25.0
	else:
		if role == "breacher" and d < 12.0: s -= 15.0
		if e.get("is_hero"): s -= 6.0
		if role == "marksman":
			s = absf(d - 80.0) * 0.5 - facing * 10.0
			if _role_of(e) in ["marksman", "breacher"]: s -= 12.0
			if d < 18.0: s -= 45.0
	return s

## Turrets and other placed things have no def.
static func _role_of(e: Node3D) -> String:
	var d = e.get("def")
	return str(d.get("role", "")) if d is Dictionary else ""

func _still_hostile(e: Node3D) -> bool:
	if e.has_method("can_enter"):
		return e.team != team and e.seats.any(func(s): return s != null and is_instance_valid(s))
	return e.team != team and e.get("vehicle") == null

func _vel(e: Node3D) -> Vector3:
	return e.velocity if e is CharacterBody3D else Vector3.ZERO

func _aim_height(e: Node3D) -> float:
	if e.has_method("can_enter"): return float(e.def.size.y) * 0.5
	if e.has_method("height_now"): return e.height_now() * 0.62
	return 0.8

func _can_see(e: Node3D, eye: Vector3, sight: float) -> bool:
	var p := e.global_position
	if e.get("cloaked") == true and eye.distance_to(p) > 6.0: return false
	if eye.distance_squared_to(p) > sight * sight: return false
	if director.clear(eye, p + Vector3(0, _aim_height(e), 0), e): return true
	var top: float = float(e.def.size.y) * 0.9 if e.has_method("can_enter") else (e.height_now() * 0.92 if e.has_method("height_now") else 1.2)
	return director.clear(eye, p + Vector3(0, top, 0), e)

func on_hurt(amount: float, attacker, hit_pos: Vector3) -> void:
	hurt_at = director.now
	hurt_recent += amount
	if attacker != null and is_instance_valid(attacker) and attacker is Node3D and attacker != unit:
		# Only the direction is known until the attacker is actually seen.
		var dir: Vector3 = (attacker.global_position - unit.global_position)
		if hit_pos != Vector3.ZERO and dir.length() < 1.0: dir = hit_pos - unit.global_position
		look_hint = unit.global_position + dir.normalized() * minf(dir.length(), 25.0) + Vector3(randf_range(-2, 2), 0, randf_range(-2, 2))
		look_until = director.now + 1.4
		next_think = minf(next_think, director.now + 0.05)
	if unit.get("vehicle") != null: return
	# Under accurate fire: juke, and sometimes roll away.
	if randf() < 0.25 + skill * 0.4:
		strafe = -signf(strafe) if strafe != 0.0 else (1.0 if randf() < 0.5 else -1.0)
		strafe_until = director.now + randf_range(0.5, 1.1)
	if amount > 30.0 and randf() < skill * 0.7 and unit.energy > 35.0 and unit.grounded: _roll()

func on_noise(pos: Vector3) -> void:
	if target != null or director.now < look_until: return
	look_hint = pos + Vector3(randf_range(-3, 3), 0, randf_range(-3, 3))
	look_until = director.now + randf_range(0.8, 1.8)

## True when a dash or roll that way stays on walkable ground.
func _safe(dir: Vector3, dist: float) -> bool:
	dir.y = 0
	if dir.length_squared() < 0.01: return true
	dir = dir.normalized()
	var p := position()
	if not nav.on_mesh(p + dir * dist, 0.35): return false
	return dist < 3.0 or nav.on_mesh(p + dir * dist * 0.5, 0.35)

## Any movement that is not simply following the path may point off a ledge. Probe ahead every few ticks and turn back inward.
func _guard_edge(pos: Vector3, travel: Vector3) -> void:
	if (Engine.get_physics_frames() + id) % 4 == 0:
		var dir := wish.normalized()
		if travel != Vector3.ZERO and dir.dot(travel) > 0.97: edge = Vector3.ZERO
		else:
			var ahead := pos + dir * 1.1
			var c: Vector3 = nav.closest(ahead)
			if _flat(c, ahead) > 0.4 or absf(c.y - pos.y) > 2.0:
				# The nearest walkable point ahead of us gives a safe direction; fall back to the path, then to standing still.
				var back := c - pos; back.y = 0
				edge = back.normalized() if back.length() > 0.5 else (travel if travel != Vector3.ZERO else dir * 0.001)
			else: edge = Vector3.ZERO
	if edge != Vector3.ZERO: wish = edge

var edge := Vector3.ZERO

func _roll() -> void:
	if not _safe(wish if wish != Vector3.ZERO else unit.forward(), 4.5): return
	roll_until = director.now + 0.22

func _role_ranges() -> Array:
	if role == "hero":
		var k: String = unit.current_weapon().get("def", {}).get("kind", "")
		if k == "melee": return [0.0, 1.8, 5.0]
	return RANGES.get(role, RANGES.assault)

func _has_launcher_ammo() -> bool:
	if role != "breacher" or unit.weapons.is_empty(): return false
	return unit.weapons[0].mag > 0 or unit.weapons[0].reserve > 0

## Support weapons heal friends and hulls: use them whenever nobody is shooting at us.
func _look_for_mending() -> void:
	mend = null
	if role != "support" or (target != null and target_visible) or unit.weapons.is_empty(): return
	var w: Dictionary = unit.weapons[0]
	if w.mag <= 0 or not MENDERS.has(Data.base_id(w.id)): return
	mend = director.find_patient(self, MENDERS[Data.base_id(w.id)], float(w.def.range) * 0.85)

const MENDERS := {"tuning_fork": true, "brine_sprayer": true, "sporecaster": true, "scrap_blunderbuss": false}   # value: also heals soldiers
var mend: Node3D = null

func _choose_weapon() -> void:
	weapon_want = 0
	if unit.weapons.size() < 2: return
	var w0: Dictionary = unit.weapons[0]
	var empty0: bool = w0.def.mag > 0 and w0.mag <= 0
	var dry0: bool = empty0 and w0.reserve <= 0
	var sec_ok: bool = unit.weapons[1].mag > 0 or unit.weapons[1].reserve > 0
	if not sec_ok: return
	if dry0: weapon_want = 1; return
	if target == null: return
	var d := position().distance_to(target.global_position)
	var is_vehicle := target.has_method("can_enter")
	if role == "breacher":
		if is_vehicle: weapon_want = 0
		elif d < 11.0 or empty0: weapon_want = 1
		else: weapon_want = 0 if (int(w0.reserve) > 3 and absf(d - 28.0) < 18.0) else 1
	elif role == "marksman":
		weapon_want = 1 if d < 14.0 else 0
	elif empty0 and d < 14.0 and target_visible:
		weapon_want = 1
	elif role == "support" and d > float(w0.def.range) * 1.4 and d < 50.0:
		weapon_want = 1

func _decide(now: float) -> void:
	var hp_frac: float = unit.hp / maxf(unit.max_hp, 1.0)
	var threatened := target != null and target_visible
	# --- wounded: look for healing before dying for nothing
	if state != "heal" and hp_frac < 0.38 and role != "hero" and not _own_heal_ready() and now > next_heal_try:
		next_heal_try = now + 5.0
		if randf() < 0.85 - bold * 0.4:
			var h: Vector3 = director.find_heal(self)
			if h != Vector3.INF:
				_go_to(h, true); _enter("heal", 12.0)
				return
			if threatened and _seek_cover(): return
	match state:
		"heal":
			if hp_frac > 0.8 or now > state_until: _enter("goto")
			elif has_dest and _flat(position(), dest) < 1.6:
				crouch_want = true
				if hp_frac < 0.8 and now > state_until - 5.0: _enter("goto")
			return
		"cover":
			if not has_dest or _flat(position(), dest) < 1.0:
				crouch_want = true
				_reload_if_safe(0.99)
			if now > state_until: crouch_want = false; _enter("fight" if target != null else "goto")
			return
		"hunt":
			if threatened: _enter("fight")
			elif target == null or now > state_until or _flat(position(), last_known) < 2.5:
				target = null; _enter("goto")
			return
	if threatened:
		if state != "fight": _begin_fight(now)
		_think_fight(now, hp_frac)
		return
	if state == "fight":
		# Lost sight: keep the pressure on for a moment, then chase or carry on with the objective.
		if now - target_seen_at < 1.0: return
		if target != null and randf() < 0.3 + bold * 0.5 and role != "marksman" and goal.get("kind") != "defend" and _flat(position(), last_known) < 40.0:
			_go_to(last_known, true); _enter("hunt", 7.0)
		else:
			target = null; _enter("goto")
		return
	crouch_want = false
	_reload_if_safe(0.6)
	_objective(now)

var next_heal_try := 0.0

func _begin_fight(now: float) -> void:
	_enter("fight")
	crouch_want = false
	strafe = 1.0 if randf() < 0.5 else -1.0
	strafe_until = now + randf_range(0.4, 1.4)
	var g: String = goal.get("kind", "attack")
	pressing = has_dest and g == "attack" and randf() < 0.5 + bold * 0.45 and role != "marksman"
	press_at = now + randf_range(1.2, 3.0)

func _think_fight(now: float, hp_frac: float) -> void:
	var w: Dictionary = unit.current_weapon()
	var r := _role_ranges()
	var d := position().distance_to(target.global_position)
	var is_vehicle := target.has_method("can_enter")
	# Infantry without a launcher should not trade with a heavy hull.
	if is_vehicle and not _has_launcher_ammo() and role != "hero" and d < 60.0 and hurt_recent > 20.0:
		if _seek_cover(): return
	var dry: bool = not w.is_empty() and w.def.mag > 0 and w.mag <= 0
	if (dry and d > 8.0 and randf() < 0.5 + skill * 0.3) or (hurt_recent > unit.max_hp * 0.35 and hp_frac < 0.6 and randf() < 0.6 - bold * 0.35):
		if role != "hero" and _seek_cover(): return
	var g: String = goal.get("kind", "")
	if role == "hero" and str(w.get("def", {}).get("kind", "")) == "melee" or (d > r[2] and g != "attack"):
		if not has_dest or dest.distance_to(target.global_position) > 2.5: _go_to(target.global_position, false)
		pressing = true
	elif g == "attack" and role != "marksman" and is_instance_valid(goal.get("post")):
		# Fight on the way to the objective instead of stopping for every duel; once inside the ring, hold it.
		if _flat(position(), goal.post.global_position) < goal.post.radius * 0.85: pressing = false
		elif now > press_at:
			press_at = now + randf_range(1.2, 3.0)
			# At the edge of the ring everybody goes in: a post is not taken from outside it.
			pressing = d > r[1] * 1.5 or randf() < 0.5 + bold * 0.45 or (_flat(position(), goal.post.global_position) < goal.post.radius * 2.5 and hp_frac > 0.35)
		if pressing:
			if d < r[0] + 1.0: pressing = false
			elif not has_dest or dest.distance_to(goal.pos) > 4.5: _go_to(goal.pos, false)
	elif g == "defend" and goal.has("pos"):
		pressing = _flat(position(), goal.pos) > 13.0
		if pressing and (not has_dest or dest.distance_to(goal.pos) > 4.5): _go_to(goal.pos, false)
	else: pressing = false
	# Short weapons have to close the distance or they are wasted.
	if role == "support" and g != "defend" and d > float(unit.weapons[0].def.range) * 0.8 and d < 40.0 and hp_frac > 0.5:
		pressing = true
		if not has_dest or dest.distance_to(target.global_position) > 6.0: _go_to(target.global_position, false)
	if role == "marksman" or (not pressing and d > 28.0): crouch_want = randf() < 0.75 if now > strafe_until else crouch_want
	else: crouch_want = false
	if now > strafe_until:
		var roll := randf()
		var still := 0.65 if role == "marksman" else (0.25 if d > 30.0 else 0.08)
		strafe = 0.0 if roll < still else (1.0 if randf() < 0.5 else -1.0)
		strafe_until = now + randf_range(0.5, 1.7)

## Objective movement: travel, arrive, hold ground, shuffle between posts of vantage.
func _objective(now: float) -> void:
	if goal.is_empty(): return
	var post = goal.get("post")
	if state == "goto":
		var want: Vector3 = goal.flank if via_flank and goal.get("flank") != null else goal.pos
		if via_flank and _flat(position(), want) < 6.0:
			via_flank = false; want = goal.pos
		if not has_dest or dest.distance_to(want) > 1.5: _go_to(want, false)
		elif _flat(position(), dest) < (1.4 if role != "marksman" else 1.0):
			if via_flank: via_flank = false
			else: _enter("hold", randf_range(3.0, 7.0) * (2.2 if goal.kind == "overwatch" else 1.0))
	elif state == "hold":
		if goal.kind == "overwatch":
			crouch_want = true
			if now > state_until:
				goal.pos = director.overwatch_spot(post, team, position())
				_enter("goto")
			return
		crouch_want = fmod(noise_seed + now * 0.1, 1.0) < 0.4 and goal.kind == "defend"
		if now > state_until:
			if post != null: goal.pos = director.post_spot(post, goal.kind == "attack")
			_enter("goto")

func _seek_cover() -> bool:
	var from: Vector3 = last_known + Vector3(0, EYE, 0)
	if target != null: from = target.global_position + Vector3(0, EYE, 0)
	var c: Vector3 = director.find_cover(position(), from)
	if c == Vector3.INF: return false
	_go_to(c, true); _enter("cover", randf_range(1.8, 3.6)); pressing = true
	return true

func _own_heal_ready() -> bool:
	return unit.def.ability in ["medkit", "heal_pulse", "ammo_crate"] and unit.ability_ready_at <= director.now

func _reload_if_safe(frac: float) -> void:
	if unit.weapons.is_empty(): return
	var w: Dictionary = unit.current_weapon()
	if w.def.mag > 1 and float(w.mag) < float(w.def.mag) * frac and w.reserve > 0 and w.reloading_until <= 0.0: _pulse("reload")

func _enter(s: String, secs := 0.0) -> void:
	state = s
	state_until = director.now + secs if secs > 0.0 else INF
	if s in ["goto"]: has_dest = false

# ---------------------------------------------------------------- abilities and grenades

func _consider_ability(now: float) -> void:
	if now < next_ability or unit.ability_ready_at > now or nade_until > now: return
	next_ability = now + randf_range(0.4, 0.9)
	var a: String = unit.def.ability
	var d := position().distance_to(target.global_position) if target != null else INF
	var seen := target != null and target_visible
	var hp_frac: float = unit.hp / unit.max_hp
	var pos := position()
	var go := false
	match a:
		"medkit", "heal_pulse":
			go = hp_frac < 0.55 or director.wounded_near(pos, team, 9.0) >= (1 if a == "medkit" else 2)
		"ammo_crate":
			var w: Dictionary = unit.weapons[0]
			go = hp_frac < 0.55 or director.wounded_near(pos, team, 9.0) >= 1 or ((w.reserve < w.def.reserve * 0.4 or director.dry_near(pos, team, 9.0) >= 2) and (not seen or d > 20.0))
		"repair_turret":
			go = (state == "hold" and goal.get("post") != null and _flat(pos, goal.post.global_position) < 16.0) or (seen and goal.get("kind") == "defend" and d > 12.0 and d < 45.0 and unit.grounded) or (seen and d > 15.0 and d < 40.0 and randf() < 0.05)
		"mine":
			go = (state == "hold" and goal.get("kind") != "overwatch" and randf() < 0.25) or (seen and target.has_method("can_enter") and d < 22.0)
		"scan":
			go = (not seen and goal.get("post") != null and _flat(pos, goal.post.global_position) < 60.0 and goal.post.team != team) or (target != null and not target_visible)
		"cloak":
			go = (now - hurt_at < 1.0 and hp_frac < 0.8) or (state == "goto" and not seen and randf() < 0.25 and director.hostile_within(pos, team, 70.0)) or (role == "hero" and seen and d > 12.0 and randf() < 0.3)
		"shield_wall":
			go = seen and d < 45.0 and (now - hurt_at < 1.5 or hp_frac < 0.7)
		"shockwave":
			go = director.count_hostile(pos, team, 6.5) >= (1 if role == "hero" and d < 4.5 else 2) or (seen and d < 4.5)
		"dash":
			if seen and d > 6.0 and d < 26.0 and aim_ready: go = randf() < 0.3 + bold * 0.5
			elif now - hurt_at < 0.6: go = randf() < 0.6
			elif state == "goto" and has_dest and _path_left() > 25.0: go = randf() < 0.12
		"hover":
			go = (seen and d < 40.0 and (now - hurt_at < 1.2 or randf() < 0.2)) or (state == "goto" and stuck_n >= 2) or (state == "goto" and _path_left() > 20.0 and randf() < 0.08)
			if go: jump_until = now + randf_range(0.5, 1.1)
		"drag_hook":
			go = seen and d > 6.0 and d < 22.0 and aim_ready and not target.has_method("can_enter")
		_:
			go = seen and randf() < 0.3
	if go and a == "dash": # it goes the way we are moving, not the way we face
		var way: Vector3 = wish if wish.length() > 0.22 else unit.forward()
		go = _safe(way, 4.0) and _safe(way, 7.5) and _safe(way, 11.0)
	if go:
		_pulse("ability")
		next_ability = now + 1.5

func _consider_grenade(now: float) -> void:
	if unit.grenades <= 0 or now < next_nade or target == null or not unit.grounded: return
	var p: Vector3 = last_known
	var pos := position()
	var d := _flat(pos, p)
	if d < 9.0 or d > 25.0 or p.y - pos.y > 5.0: return
	var crowd: int = director.count_hostile(p, team, 6.0)
	var hiding := not target_visible and now - target_seen_at < 3.0
	var want := crowd >= 2 or hiding or (target_visible and target.has_method("can_enter"))
	next_nade = now + randf_range(1.0, 2.5)
	if not want or randf() > 0.35 + skill * 0.4: return
	var f: Dictionary = Data.WEAPONS.frag
	var pitch := _arc(d, p.y - pos.y - EYE, f.speed, f.gravity)
	if is_nan(pitch): return
	# The throw has to clear whatever is right in front of the bot.
	var dir := Vector3(p.x - pos.x, 0, p.z - pos.z).normalized()
	var eye: Vector3 = unit.eye_pos()
	if not director.clear(eye, eye + (dir * cos(pitch) + Vector3.UP * sin(pitch)) * minf(d * 0.4, 7.0), null): return
	var lead: Vector3 = last_vel * (d / (f.speed * maxf(cos(pitch), 0.2))) * 0.6 if target_visible else Vector3.ZERO
	var aim_at: Vector3 = p + lead + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * lerpf(3.0, 0.8, skill)
	nade_yaw = atan2(-(aim_at.x - pos.x), -(aim_at.z - pos.z)); nade_pitch = pitch
	nade_at = now + 0.28; nade_until = now + 0.45
	next_nade = now + randf_range(9.0, 20.0)

## Low launch angle that lands `dist` away and `dy` up. NAN when out of range.
func _arc(dist: float, dy: float, speed: float, g: float) -> float:
	if g <= 0.01: return atan2(dy, dist)
	var v2 := speed * speed
	var disc := v2 * v2 - g * (g * dist * dist + 2.0 * dy * v2)
	if disc < 0.0: return NAN
	return atan2(v2 - sqrt(disc), g * dist)

# ---------------------------------------------------------------- paths

func _go_to(p: Vector3, urgent: bool) -> void:
	dest = p; has_dest = true
	_request_path(urgent)

func _request_path(_urgent := false) -> void:
	path_pending = true; path_at = director.now
	nav.request(id, position(), dest, _on_path)

func _on_path(p: PackedVector3Array) -> void:
	path_pending = false
	if not valid(): return
	path = p; path_i = 1 if p.size() > 1 else 0
	# The end of the path can fall short when the spot is off the mesh.
	if p.size() > 0 and state == "goto" and _flat(p[p.size() - 1], dest) > 4.0:
		bad_goal += 1
		if bad_goal >= 2 and goal.get("post") != null:
			goal.pos = director.post_spot(goal.post, goal.kind == "attack"); via_flank = false
	if p.size() > 0: dest = p[p.size() - 1] if _flat(p[p.size() - 1], dest) < 4.0 else dest

func _path_left() -> float:
	if path_i >= path.size(): return 0.0
	return position().distance_to(path[path.size() - 1])

## Direction along the path in the horizontal plane, or zero when finished.
func _follow() -> Vector3:
	var pos := position()
	while path_i < path.size():
		var p := path[path_i]
		var to := Vector3(p.x - pos.x, 0, p.z - pos.z)
		var last := path_i == path.size() - 1
		var near := 0.5 if last else 0.75
		if to.length() < near and absf(p.y - pos.y) < 2.5: path_i += 1; continue
		if not last and path_i > 0:
			# Already past the corner: carry on to the next leg.
			var leg := path[path_i] - path[path_i - 1]; leg.y = 0
			if leg.dot(to) < 0.0 and to.length() < 2.0: path_i += 1; continue
		return to.normalized()
	return Vector3.ZERO

static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

# ================================================================= every physics tick

func drive(dt: float) -> void:
	noise_t += dt
	if unit.vehicle != null:
		if is_instance_valid(unit.vehicle): _drive_vehicle(dt)
		return
	var now: float = director.now
	var c: Dictionary = unit.cmd
	var pos := position()
	_unstick(now, pos)
	wish = Vector3.ZERO
	var fighting := target != null and target_visible and state in ["fight", "cover", "heal"]
	var travel := Vector3.ZERO
	if has_dest and not path_pending or path.size() > 0: travel = _follow()
	if has_dest and travel == Vector3.ZERO and not path_pending and _flat(pos, dest) > 2.0 and now - path_at > 1.2: _request_path()
	elif has_dest and now - path_at > 9.0 and not path_pending and _path_left() > 6.0: _request_path()
	if state == "fight" and not pressing: wish = _fight_move(now, pos)
	elif state == "hold": wish = Vector3.ZERO
	else: wish = travel
	if state == "fight" and pressing and strafe != 0.0 and wish != Vector3.ZERO:
		wish = (wish + wish.cross(Vector3.UP) * strafe * 0.45).normalized()
	if now < dodge_until and _safe(dodge_dir, 1.6): wish = dodge_dir
	# Keep a little room between squadmates.
	if wish != Vector3.ZERO or state == "hold":
		var push := Vector3.ZERO
		for f in near_friends:
			if not is_instance_valid(f): continue
			var off: Vector3 = pos - f.global_position; off.y = 0
			var l := off.length()
			if l > 0.05 and l < 1.8: push += off / l * (1.8 - l) * 0.55
		if push != Vector3.ZERO and (wish != Vector3.ZERO or _safe(push, 1.2)): wish += push
		if state == "hold" and wish.length() < 0.35: wish = Vector3.ZERO
	if wish != Vector3.ZERO: _guard_edge(pos, travel)
	_track(dt)
	_aim(dt, now, fighting)
	# world -> local
	var yaw: float = unit.yaw
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw)); var right := Vector3(cos(yaw), 0, -sin(yaw))
	var mv := Vector2(wish.dot(right), wish.dot(fwd))
	if mv.length() > 1.0: mv = mv.normalized()
	c.move = mv
	var rolling := now < roll_until
	var hurry := not fighting and state in ["goto", "heal", "hunt", "cover", "board"] and _path_left() > 6.0
	c.sprint = rolling or (hurry and mv.y > 0.6 and (c.sprint or unit.energy > 45.0) and unit.energy > 4.0)
	c.crouch = (rolling and now > roll_until - 0.1) or (crouch_want and not c.sprint and now >= roll_until + 0.6 and (wish == Vector3.ZERO or state == "fight"))
	c.jump = now < jump_until
	c.weapon = weapon_want if weapon_want != unit.weapon_index else -1
	_trigger(now, c, fighting)
	c.reload = _pulsing("reload", now)
	c.ability = _pulsing("ability", now)
	c.use = _pulsing("use", now)
	c.grenade = nade_until > now and now >= nade_at

func _fight_move(now: float, pos: Vector3) -> Vector3:
	if target == null: return Vector3.ZERO
	var to: Vector3 = target.global_position - pos; to.y = 0
	var d := to.length()
	if d < 0.1: return Vector3.ZERO
	to /= d
	var r := _role_ranges()
	var side := to.cross(Vector3.UP) * strafe
	var m := side
	if d < r[0]: m = side * 0.6 - to
	elif d > r[1] * 1.4 and role != "marksman": m = side * 0.5 + to * 0.8
	elif d < r[1] * 0.6 and role in ["marksman", "breacher"]: m = side * 0.6 - to * 0.7
	# Hold the ground that matters: drift back into the ring rather than chasing out of it.
	var post = goal.get("post")
	if goal.get("kind") == "attack" and post != null and is_instance_valid(post):
		var home: Vector3 = post.global_position - pos; home.y = 0
		var hl := home.length()
		if hl < post.radius * 2.0 and hl > post.radius * 0.75: m += home / hl * 1.4
	if m == Vector3.ZERO: return m
	m = m.normalized()
	# Never strafe off a ledge or into a wall: the next step must still be on the mesh.
	if (Engine.get_physics_frames() + id) % 6 == 0:
		if not nav.on_mesh(pos + m * 1.6, 0.4):
			strafe = -strafe if strafe != 0.0 else 0.0
			strafe_until = now + 0.7
			step_ok = nav.on_mesh(pos - m * 1.6, 0.4)
		else: step_ok = true
	return m if step_ok else Vector3.ZERO

var step_ok := true
var press_at := 0.0

## Follows the target the way eyes do: a change of direction is only picked up after a moment, so jinking works.
func _track(dt: float) -> void:
	if target == null or not target_visible or not is_instance_valid(target): return
	var v := _vel(target)
	if est_for != target.get_instance_id(): est_for = target.get_instance_id(); est_pos = target.global_position; est_vel = v * 0.3
	est_vel = est_vel.lerp(v, 1.0 - exp(-dt / lerpf(0.34, 0.13, skill)))
	est_pos = (est_pos + est_vel * dt).lerp(target.global_position, 1.0 - exp(-dt * lerpf(3.0, 8.0, skill)))

func _aim(dt: float, now: float, fighting: bool) -> void:
	var want_yaw: float = unit.yaw; var want_pitch := 0.0
	var speed := lerpf(5.0, 11.0, skill)
	aim_ready = false
	if nade_until > now:
		want_yaw = nade_yaw; want_pitch = nade_pitch; speed = 16.0
	elif target != null and (target_visible or now - target_seen_at < 1.2):
		var a := _aim_angles(now)
		want_yaw = a.x; want_pitch = a.y
		if role == "marksman": speed *= 0.8
	elif mend != null and is_instance_valid(mend):
		var to: Vector3 = mend.global_position + Vector3(0, _aim_height(mend), 0) - unit.eye_pos()
		want_yaw = atan2(-to.x, -to.z); want_pitch = atan2(to.y, maxf(Vector2(to.x, to.z).length(), 0.1)); speed = 8.0
	elif now < look_until:
		var to := look_hint - position()
		want_yaw = atan2(-to.x, -to.z)
	elif state in ["hunt"] and _flat(position(), last_known) < 25.0:
		var to := last_known - position()
		want_yaw = atan2(-to.x, -to.z)
	elif wish.length_squared() > 0.04 and state != "hold":
		want_yaw = atan2(-wish.x, -wish.z)
		if path_i < path.size(): want_pitch = clampf((path[path_i].y - position().y) * 0.06, -0.4, 0.4)
		speed = 7.0
	else:
		if now > scan_at:
			scan_at = now + randf_range(1.2, 3.5)
			scan_yaw = director.watch_yaw(self) + randf_range(-0.9, 0.9)
		want_yaw = scan_yaw; speed = 2.4
	var dy := wrapf(want_yaw - unit.yaw, -PI, PI); var dp: float = clampf(want_pitch, -1.35, 1.35) - unit.pitch
	var w := speed * 1.4; var cap: float = 5.0 + skill * 4.0 if nade_until <= now else 14.0
	yaw_v = clampf(yaw_v + (dy * w * w - 1.55 * w * yaw_v) * dt, -cap, cap); pitch_v = clampf(pitch_v + (dp * w * w - 1.55 * w * pitch_v) * dt, -cap, cap)
	unit.yaw = wrapf(unit.yaw + yaw_v * dt, -PI, PI); unit.pitch = clampf(unit.pitch + pitch_v * dt, -1.35, 1.35)
	if fighting or (target != null and target_visible):
		var d := maxf(1.0, position().distance_to(target.global_position))
		var body := 1.6 if target.has_method("can_enter") else 0.55
		aim_ready = absf(wrapf(want_yaw - unit.yaw, -PI, PI)) < maxf(0.035, body / d) and absf(want_pitch - unit.pitch) < maxf(0.05, 0.9 / d)

## Yaw and pitch toward the target with lead, drop and human error.
func _aim_angles(now: float) -> Vector2:
	var eye: Vector3 = unit.eye_pos()
	var tp: Vector3 = est_pos if target_visible and est_for == target.get_instance_id() else last_known
	var h := _aim_height(target)
	var w: Dictionary = unit.current_weapon()
	var def: Dictionary = w.get("def", {})
	if float(def.get("splash", 0.0)) > 0.0 and not target.has_method("can_enter") and target.get("grounded") != false: h = 0.25
	elif role == "marksman" and skill > 0.55 and human_amp < 1.3 and target.has_method("height_now"): h = target.height_now() * 0.86
	tp.y += h
	var d := eye.distance_to(tp)
	var g := 0.0
	if def.get("kind") == "projectile":
		var t := d / maxf(float(def.speed), 1.0)
		if target_visible: tp += est_vel * t * lerpf(0.55, 1.0, skill)
		g = float(def.gravity)
	var to := tp - eye
	var flat := maxf(Vector2(to.x, to.z).length(), 0.01)
	var pitch := atan2(to.y, flat)
	if g > 0.0:
		var arc := _arc(flat, to.y, float(def.speed), g)
		if not is_nan(arc): pitch = arc
	# Error: wide on first contact, settling while tracking; worse against movers and when hurt.
	var settle := clampf((now - target_since) / lerpf(3.0, 1.2, skill), 0.0, 1.0)
	var amp := lerpf(0.05, 0.009, skill) * lerpf(3.0, 1.0, settle) * human_amp
	amp *= 1.0 + clampf(_vel(target).length() / 9.0, 0.0, 1.2) * (1.0 - skill * 0.5)
	if now - hurt_at < 0.6: amp *= 1.5
	if role == "marksman": amp *= 0.4
	if def.get("kind") in ["melee", "beam"]: amp *= 0.6
	var nx := sin(noise_t * 1.7 + noise_seed) * 0.6 + sin(noise_t * 4.1 + noise_seed * 2.3) * 0.4
	var ny := sin(noise_t * 2.1 + noise_seed * 1.7) * 0.6 + sin(noise_t * 3.6 + noise_seed * 0.7) * 0.4
	return Vector2(atan2(-to.x, -to.z) + nx * amp, pitch + ny * amp * 0.6)

func _trigger(now: float, c: Dictionary, _fighting: bool) -> void:
	c.fire = false; c.aim = false
	if nade_until > now: return
	var w: Dictionary = unit.current_weapon()
	if w.is_empty(): return
	if target == null or not target_visible:
		if mend != null and is_instance_valid(mend) and unit.weapon_index == 0:
			var to: Vector3 = mend.global_position + Vector3(0, _aim_height(mend), 0) - unit.eye_pos()
			if unit.aim_dir().angle_to(to) < 0.12:
				trigger_tick += 1
				c.fire = w.def.kind == "beam" or trigger_tick % 4 < 2
			return
	if target == null: return
	var def: Dictionary = w.def
	var d := position().distance_to(target.global_position)
	var kind: String = def.kind
	if role == "marksman" and unit.weapon_index == 0 and state in ["fight", "hold"]: c.aim = target_visible
	elif d > 22.0 and state == "fight" and not pressing and kind != "melee": c.aim = target_visible and skill > 0.3
	if not target_visible and now - target_seen_at > 0.45: return
	if now < react_at or not aim_ready or unit.weapon_index != weapon_want: return
	var reach: float = def.range * (1.0 if kind in ["hitscan", "beam", "melee"] else 1.3)
	if target.has_method("can_enter"): reach += float(target.def.size.z) * 0.4
	if d > reach + (0.6 if kind == "melee" else 0.0): return
	if float(def.splash) > 0.0 and kind == "projectile" and d < float(def.splash) + 1.5: return
	# Rifles cannot scratch a hull enough to be worth giving away a position, unless there is nothing better.
	if target.has_method("can_enter") and float(def.vs_vehicle) < 0.4 and d > 45.0: return
	if kind == "melee" or kind == "beam":
		c.fire = true
	elif not def.auto:
		# Release between shots; marksmen take a breath before each one.
		if now < burst_rest: return
		trigger_tick += 1
		c.fire = trigger_tick % 4 < 2
		if trigger_tick % 4 == 1 and w.next_time <= now:
			burst_rest = now + (randf_range(0.25, 1.1) * lerpf(1.5, 0.6, skill) if role == "marksman" and unit.weapon_index == 0 else randf_range(0.03, 0.2) * lerpf(2.0, 0.7, skill))
	else:
		if now > burst_until:
			if now < burst_rest: return
			var close := clampf(1.0 - d / 45.0, 0.0, 1.0)
			burst_until = now + lerpf(0.28, 1.5, close) * randf_range(0.7, 1.3)
			burst_rest = burst_until + lerpf(0.55, 0.12, close) * randf_range(0.7, 1.4) * lerpf(1.5, 0.8, skill)
		c.fire = true

func _pulse(k: String) -> void:
	pulses[k] = director.now + 0.1

func _pulsing(k: String, now: float) -> bool:
	return pulses.get(k, -1.0) > now

## Watches real displacement against intent and escalates: jump, sidestep, repath, detour, last-resort hop.
func _unstick(now: float, pos: Vector3) -> void:
	if now < stuck_check: return
	stuck_check = now + 0.5
	var moved := pos.distance_to(stuck_pos)
	stuck_pos = pos
	var trying: bool = wish.length() > 0.5 and unit.grounded and not unit.has_buff("stun")
	if not trying or moved > 0.7:
		stuck_n = maxi(0, stuck_n - 1) if moved > 0.7 or stuck_n < 3 else stuck_n
		return
	stuck_n += 1
	var side := wish.cross(Vector3.UP).normalized() * (1.0 if randf() < 0.5 else -1.0)
	match stuck_n:
		1: jump_until = now + 0.15
		2, 3:
			dodge_dir = (side + wish * 0.3).normalized(); dodge_until = now + 0.45
			jump_until = now + 0.15
		4: if has_dest: _request_path()
		5, 6:
			dodge_dir = (side - wish).normalized(); dodge_until = now + 0.6
		7, 8, 9:
			via_flank = false
			_go_to(nav.random_near(pos, 9.0, 4.0), true); state = "goto"; bad_goal = 0
			if goal.get("post") != null: goal.pos = director.post_spot(goal.post, goal.kind == "attack")
		_:
			if stuck_n >= 14:
				director.rescue(self); stuck_n = 0

func _clear_cmd() -> void:
	var c: Dictionary = unit.cmd
	c.move = Vector2.ZERO
	for k in ["jump", "crouch", "sprint", "fire", "aim", "reload", "grenade", "ability", "use"]: c[k] = false
	c.weapon = -1

# ================================================================= vehicles

func go_board(v: Node3D) -> void:
	if state == "board" and board == v: return
	board = v; board_until = director.now + 22.0
	_go_to(v.global_position, true); _enter("board", 22.0)

func _think_board(now: float) -> void:
	if not is_instance_valid(board) or not board.alive or now > board_until or not board.can_enter(unit) or (target != null and target_visible and _flat(position(), target.global_position) < 14.0):
		board = null; _enter("goto"); return
	if dest.distance_to(board.global_position) > 3.0: _go_to(board.global_position, true)
	var size: Vector3 = board.def.size
	if _flat(position(), board.global_position) < maxf(size.x, size.z) * 0.5 + 2.3: _pulse("use")

## Runs when the unit is found sitting in a vehicle.
func _begin_ride(now: float) -> void:
	board = null; ride_since = now; v_mode = "climb" if _is_flyer() else "go"
	v_until = 0.0; v_stuck = 0.0; v_last = unit.vehicle.global_position; v_dismount_at = INF
	path = PackedVector3Array(); path_i = 0; has_dest = false; state = "ride"; target = null
	_clear_cmd()

func _is_flyer() -> bool:
	return unit.vehicle.def.move == "flyer"

func _think_vehicle() -> void:
	var now: float = director.now
	var v: Node3D = unit.vehicle
	if state != "ride": _begin_ride(now)
	var driving: bool = v.seat_of(unit) == 0
	_vehicle_target(v, now, driving)
	if not driving:
		# A gunner with no driver takes the wheel by hopping out and back in; otherwise stay and shoot.
		if (v.seats[0] == null or not is_instance_valid(v.seats[0])) and now - ride_since > 2.0: _dismount(now, true)
		return
	if _is_flyer(): _think_flyer(v, now)
	else: _think_ground(v, now)

func _dismount(now: float, reboard: bool) -> void:
	var v: Node3D = unit.vehicle
	_pulse("use")
	state = "goto"; has_dest = false
	if reboard: board = v; board_until = now + 6.0; dest = v.global_position; has_dest = true; state = "board"
	else: director.note_abandoned(v)

func _vehicle_target(v: Node3D, now: float, driving: bool) -> void:
	var eye: Vector3 = v.global_position + Vector3(0, float(v.def.size.y) * 0.85, 0)
	var heavy: bool = v.def["class"] == "heavy"
	var fly: bool = v.def["class"] == "flyer"
	if target != null and (not is_instance_valid(target) or not target.alive or not _still_hostile(target)): target = null
	target_visible = false
	if target != null and director.clear(eye, target.global_position + Vector3(0, _aim_height(target), 0), target, v):
		target_visible = true; target_seen_at = now
	elif now - target_seen_at > 3.0: target = null
	var cands: Array = []
	for e in director.hostiles(team):
		if not is_instance_valid(e) or not e.alive or e == target or e.get("cloaked") == true: continue
		var to: Vector3 = e.global_position - eye
		var d := to.length()
		if d > (230.0 if fly else 130.0): continue
		var s := d
		if e.has_method("can_enter"): s -= (60.0 if heavy or fly else 10.0) if driving else -20.0
		elif _role_of(e) == "breacher": s -= 25.0
		if fly:
			var f := Vector3(-sin(v.yaw), 0, -cos(v.yaw))
			s += (1.0 - f.dot(Vector3(to.x, 0, to.z).normalized())) * 60.0
		cands.append([s, e])
	if cands.is_empty(): return
	cands.sort_custom(func(a, b): return a[0] < b[0])
	var cur := INF
	if target != null and target_visible:
		cur = position().distance_to(target.global_position) - 30.0
	for i in mini(3, cands.size()):
		if cands[i][0] > cur: return
		var e: Node3D = cands[i][1]
		if director.clear(eye, e.global_position + Vector3(0, _aim_height(e), 0), e, v):
			target = e; target_visible = true; target_seen_at = now; target_since = now
			react_at = now + lerpf(1.1, 0.35, skill) * randf_range(0.8, 1.3) + position().distance_to(e.global_position) * 0.01 + (director.human_delay(e) if director.is_human(e) else 0.0)
			return

func _think_ground(v: Node3D, now: float) -> void:
	var pos: Vector3 = v.global_position
	var heavy: bool = v.def["class"] == "heavy"
	var post = goal.get("post")
	if post == null or not is_instance_valid(post):
		return
	var to_post := _flat(pos, post.global_position)
	var arrive: float = (34.0 if now > v_pass else post.radius + 4.0) if heavy else post.radius + 3.0
	# Heavies stop at gun range and shell; scouts race in, drop the driver to capture, or harass and circle.
	if heavy:
		# The turret works on the move, so a halt is brief and always followed by a push.
		if v_mode == "go" and now > v_roll_until and target != null and target_visible and _flat(pos, target.global_position) < 60.0 and randf() < 0.15:
			v_mode = "siege"; v_until = now + randf_range(3.0, 6.0)
		elif to_post < arrive and v_mode == "go": v_mode = "siege"; v_until = now + randf_range(5.0, 9.0)
		elif v_mode == "siege" and now > v_until:
			v_mode = "go"; has_dest = false
			v_roll_until = now + randf_range(6.0, 10.0)
			if v_pass < now: v_pass = now + randf_range(7.0, 12.0)
	else:
		if v_mode == "siege" and now > v_until: v_mode = "go"; has_dest = false
	var want: Vector3 = post.global_position
	if not heavy and to_post < 30.0:
		if post.team != team and target == null and not director.hostile_within(post.global_position, team, 25.0):
			if to_post < post.radius + 4.0 and v_dismount_at == INF: v_dismount_at = now + 0.8
		elif not has_dest or _flat(pos, dest) < 7.0:
			# Orbit the fight instead of parking in it.
			var a := atan2(pos.z - want.z, pos.x - want.x) + (0.9 if noise_seed > 50.0 else -0.9)
			v_point = nav.closest(want + Vector3(cos(a), 0, sin(a)) * 24.0, 1)
			_go_vehicle(v_point)
		_maybe_dismount(v, now)
		return
	if to_post > arrive * 0.6 or post.team != team:
		if not has_dest or dest.distance_to(want) > 14.0 or now - path_at > 12.0: _go_vehicle(want)
	_maybe_dismount(v, now)

func _maybe_dismount(v: Node3D, now: float) -> void:
	if now > v_dismount_at and v.speed_now() < 5.0:
		v_dismount_at = INF
		_dismount(now, false)
	elif v.hp < v.max_hp * 0.16 and randf() < 0.12 * skill and now - ride_since > 5.0: _dismount(now, false)

func _go_vehicle(p: Vector3) -> void:
	dest = p; has_dest = true; path_pending = true; path_at = director.now
	nav.request(id, unit.vehicle.global_position, p, _on_path, 1)

func _drive_vehicle(dt: float) -> void:
	var now: float = director.now
	var v: Node3D = unit.vehicle
	unit.cmd.use = _pulsing("use", now)
	if state != "ride": return
	var c: Dictionary = v.cmd
	if v.seat_of(unit) != 0:
		_gun(v, c, now, dt, "gunner_yaw", "gunner_pitch", "gunner_fire", v.def.gunner)
		return
	c.alt_fire = false; c.boost = false; c.lift = 0.0
	if _is_flyer(): _drive_flyer(v, c, now, dt)
	else:
		_drive_ground(v, c, now, dt)
		_gun(v, c, now, dt, "aim_yaw", "aim_pitch", "fire", v.def.guns[0])

## Turret control shared by drivers and gunners.
func _gun(v: Node3D, c: Dictionary, now: float, dt: float, ky: String, kp: String, kf: String, wid: String) -> void:
	c[kf] = false
	var yaw: float = c.get(ky, v.yaw); var pitch: float = c.get(kp, 0.0)
	var wy: float = v.yaw; var wp := 0.0
	var ready := false
	var d := 0.0
	if target != null and is_instance_valid(target) and wid != "" and (target_visible or now - target_seen_at < 1.0):
		var a := _gun_angles(v, wid, now)
		wy = a.x; wp = a.y; ready = true
		d = v.global_position.distance_to(target.global_position)
	var k := 1.0 - exp(-lerpf(3.0, 7.0, skill) * dt)
	yaw = wrapf(yaw + wrapf(wy - yaw, -PI, PI) * k, -PI, PI)
	pitch = lerpf(pitch, wp, k)
	c[ky] = yaw; c[kp] = pitch
	if not ready or not target_visible or now < react_at: return
	var cur_yaw: float = v.get("aim_yaw") if kf == "fire" and v.get("aim_yaw") != null else yaw
	var tol := maxf(0.05, 1.2 / maxf(d, 1.0))
	if absf(wrapf(wy - cur_yaw, -PI, PI)) > tol or absf(wrapf(wy - yaw, -PI, PI)) > tol: return
	var def: Dictionary = Data.WEAPONS[wid]
	if d > float(def.range) or (float(def.splash) > 0.0 and d < 9.0): return
	if def.auto:
		if now > burst_until:
			if now < burst_rest: return
			burst_until = now + randf_range(0.6, 1.8); burst_rest = burst_until + randf_range(0.25, 0.7)
		c[kf] = true
	else:
		trigger_tick += 1
		c[kf] = trigger_tick % 4 < 2

func _gun_angles(v: Node3D, wid: String, now: float) -> Vector2:
	var def: Dictionary = Data.WEAPONS[wid]
	var eye: Vector3 = v.global_position + Vector3(0, float(v.def.size.y) * 0.8, 0)
	var tp := target.global_position
	tp.y += _aim_height(target) if float(def.splash) <= 0.0 or target.has_method("can_enter") else 0.3
	var d := eye.distance_to(tp)
	tp += _vel(target) * (d / float(def.speed)) * lerpf(0.6, 1.0, skill)
	var to := tp - eye
	var flat := maxf(Vector2(to.x, to.z).length(), 0.1)
	var pitch := atan2(to.y, flat)
	if float(def.gravity) > 0.0:
		var arc := _arc(flat, to.y, float(def.speed), float(def.gravity))
		if not is_nan(arc): pitch = arc
	var settle := clampf((now - target_since) / 2.0, 0.0, 1.0)
	var amp := lerpf(0.035, 0.008, skill) * lerpf(2.0, 1.0, settle) * human_amp
	return Vector2(atan2(-to.x, -to.z) + sin(noise_t * 1.9 + noise_seed) * amp, pitch + sin(noise_t * 2.7 + noise_seed) * amp * 0.5)

func _drive_ground(v: Node3D, c: Dictionary, now: float, dt: float) -> void:
	c.throttle = 0.0; c.steer = 0.0
	var pos: Vector3 = v.global_position
	var move: String = v.def.move
	if now > v_dismount_at: return            # brake to let the driver out
	if v_mode == "siege":
		# Turn the thick front toward the threat; back off from anything that gets close.
		if target != null and is_instance_valid(target):
			var t: Vector3 = target.global_position - pos
			c.steer = clampf(-wrapf(atan2(-t.x, -t.z) - v.yaw, -PI, PI) * 1.2, -0.7, 0.7)
			if Vector2(t.x, t.z).length() < 14.0 and _role_of(target) == "breacher": c.throttle = -0.6
		return
	var look: float = clampf(v.speed_now() * 0.45, 3.5, 11.0)
	while path_i < path.size() and _flat(pos, path[path_i]) < look and path_i < path.size() - 1: path_i += 1
	if path_i >= path.size() or path.is_empty(): return
	var p := path[path_i]
	var last := path_i == path.size() - 1
	var dist := _flat(pos, p)
	if last and dist < 3.5: return
	var diff := wrapf(atan2(-(p.x - pos.x), -(p.z - pos.z)) - v.yaw, -PI, PI)
	# Do not drive into other hulls.
	if (Engine.get_physics_frames() + id) % 12 == 0: v_yaw_rate = director.hull_avoid(v)
	diff += v_yaw_rate
	if now < v_reverse:
		c.throttle = -0.8; c.steer = clampf(diff * 1.5, -1.0, 1.0)
		return
	c.steer = clampf(-diff * (2.2 if move == "hover" else 1.8), -1.0, 1.0)
	var a := absf(diff)
	if a < 0.45: c.throttle = 1.0
	elif a < 1.1: c.throttle = 0.55
	else: c.throttle = 0.0 if move in ["tracked", "walker"] else 0.2
	if last and dist < 9.0: c.throttle = minf(c.throttle, 0.5)
	c.boost = a < 0.2 and dist > 25.0
	# Stuck detection
	v_stuck += dt
	if v_stuck > 1.6:
		var turned := absf(wrapf(v.yaw - v_last_yaw, -PI, PI))
		if pos.distance_to(v_last) < 1.2 and turned < 0.35 and c.throttle != 0.0:
			v_reverse = now + randf_range(1.0, 1.9); v_jams += 1
			if v_jams % 2 == 0: _go_vehicle(nav.random_near(pos, 22.0, 9.0, 1))
			if v_jams >= 6: v_jams = 0; _dismount(now, false)
		elif pos.distance_to(v_last) > 5.0: v_jams = 0
		v_last = pos; v_last_yaw = v.yaw; v_stuck = 0.0

var v_last_yaw := 0.0
var v_roll_until := 0.0
var v_jams := 0

# ---------------------------------------------------------------- flyers

func _think_flyer(v: Node3D, now: float) -> void:
	var pos: Vector3 = v.global_position
	var f := Vector3(-sin(v.yaw), 0, -cos(v.yaw))
	v_ground = director.ground_below(pos, v)
	# Look along the flight path for cliffs and towers.
	v_ahead = maxf(director.ground_below(pos + f * 28.0 + Vector3(0, 25, 0), v), director.ground_below(pos + f * 60.0 + Vector3(0, 35, 0), v))
	if not director.clear(pos, pos + f * 45.0, null, v): v_ahead = maxf(v_ahead, pos.y + 6.0)
	var b: AABB = mt.kit.bounds
	match v_mode:
		"climb":
			if pos.y - v_ground > 17.0: _next_run(now)
		"run":
			if target == null or now > v_until: _next_run(now)
			elif _flat(pos, target.global_position) < 26.0:
				v_mode = "break"; v_until = now + randf_range(3.0, 4.5)
				var side := f.cross(Vector3.UP) * (1.0 if randf() < 0.5 else -1.0)
				v_point = pos + f * 60.0 + side * randf_range(30.0, 70.0)
		"break":
			if now > v_until: _next_run(now)
		"patrol":
			if target != null and target_visible: _next_run(now)
			elif now > v_until or _flat(pos, v_point) < 18.0: _next_run(now)
	# Keep every waypoint well inside the arena.
	var m := minf(28.0, b.size.x * 0.18)
	v_point.x = clampf(v_point.x, b.position.x + m, b.end.x - m)
	v_point.z = clampf(v_point.z, b.position.z + m, b.end.z - m)
	if v.hp < v.max_hp * 0.2 and now - ride_since > 12.0: v_mode = "patrol"

func _next_run(now: float) -> void:
	if target != null and is_instance_valid(target) and target.alive and v_mode != "run":
		v_mode = "run"; v_until = now + 9.0; v_pass = now
	else:
		v_mode = "patrol"; v_until = now + randf_range(5.0, 9.0)
		var c: Vector3 = goal.post.global_position if goal.get("post") != null and is_instance_valid(goal.post) else Vector3.ZERO
		var a := randf() * TAU
		v_point = c + Vector3(cos(a), 0, sin(a)) * randf_range(10.0, 45.0)

func _drive_flyer(v: Node3D, c: Dictionary, now: float, dt: float) -> void:
	var pos: Vector3 = v.global_position
	var aimed := v_mode == "run" and target != null and is_instance_valid(target)
	var goal_p: Vector3 = target.global_position if aimed else v_point
	var to := goal_p - pos
	var flat := maxf(Vector2(to.x, to.z).length(), 0.1)
	var b: AABB = mt.kit.bounds
	var alt := maxf(v_ground, v_ahead) + (20.0 if aimed else 27.0)
	alt = minf(alt, b.end.y - 12.0)
	c.throttle = 0.75
	if v_mode == "climb":
		c.throttle = 0.35 if pos.y - v_ground > 7.0 else 0.0
		c.lift = 1.0
	else:
		c.lift = clampf((alt - pos.y) * 0.18, -1.0, 1.0)
	# Edge of the arena overrides everything: turn for home early.
	var m := minf(22.0, b.size.x * 0.14)
	var out: bool = pos.x < b.position.x + m or pos.x > b.end.x - m or pos.z < b.position.z + m or pos.z > b.end.z - m
	if out:
		to = -pos; to.y = 0; aimed = false; c.throttle = 0.5
	var want := atan2(-to.x, -to.z)
	var diff := wrapf(want - v.yaw, -PI, PI)
	c.steer = clampf(-diff * 1.8, -1.0, 1.0)
	if absf(diff) > 1.0: c.throttle = 0.45
	elif aimed and flat < 60.0: c.throttle = 0.4
	c.boost = v_mode == "break" and not out
	var wy: float = v.yaw; var wp := 0.0
	c.fire = false
	if aimed:
		var a := _gun_angles(v, v.def.guns[0], now)
		wy = a.x; wp = a.y
	var k := 1.0 - exp(-6.0 * dt)
	c.aim_yaw = wrapf(c.get("aim_yaw", v.yaw) + wrapf(wy - c.get("aim_yaw", v.yaw), -PI, PI) * k, -PI, PI)
	c.aim_pitch = lerpf(c.get("aim_pitch", 0.0), wp, k)
	if aimed and target_visible and absf(diff) < 0.3 and flat < 170.0 and now > react_at:
		if now > burst_until:
			if now >= burst_rest:
				burst_until = now + randf_range(0.8, 1.6); burst_rest = burst_until + randf_range(0.3, 0.6)
		else: c.fire = true
		if v.def.guns.size() > 1 and flat < 85.0 and flat > 22.0 and now > v_pass:
			c.alt_fire = true
			if v.def.guns.size() > 1: v_pass = now + 0.5 if c.alt_fire and trigger_tick % 3 == 0 else v_pass
			trigger_tick += 1
