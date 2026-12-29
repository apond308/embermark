extends Node
## Runs both armies: recruits bots in waves, keeps class balance, forms squads, hands out objectives, vehicles and heroes,
## and spreads all thinking over frames. Also offers shared senses and tactical queries to the brains.
const BRAIN := preload("res://scripts/ai/bot_brain.gd")
const WAVE := 9.0
const WAVE_SWING := 2.5          # the side holding fewer posts reinforces this many seconds sooner, the other as much later
const LAST_FEW := 6              # an army this small is hunted down instead of waited for
const FOCUS_TIME := 40.0         # how long an army keeps massing on one post before it picks another
const SQUAD_SIZE := 4
const MAX_THINKS := 5            # brains allowed to think per physics tick
const HERO_PLAYER_GRACE := 25.0  # the player gets first pick of a hero for this long
const MIX := {"assault": 0.38, "breacher": 0.16, "marksman": 0.13, "support": 0.15, "special": 0.18}

var match_node: Node
var nav: Node
var now := 0.0
var difficulty := 0.5
var brains: Array = []
var squads: Array = [[], []]     # team -> [{id, team, members, kind, post, side, since, flank}]
var enabled := true              # tests can switch the whole AI off
var stats := {"spawned": 0, "rescues": 0, "boards": 0, "heroes": 0, "think_us": 0, "drive_us": 0}

var _targets: Array = [[], []]   # team -> things that team wants to shoot
var _alive: Array = [[], []]     # team -> living soldiers on foot or riding
var _cache_at := -1.0
var _wave_at: Array = [0.0, 3.0]
var _dead_count: Array = [0, 0]
var _arriving: Array = [0, 0]    # soldiers of the current wave still to come in
var _opened: Array = [false, false]
var _cursor := 0
var _plan_at: Array = [0.5, 1.7]
var _focus: Array = [null, null] # post each army is massing on
var _focus_until: Array = [0.0, 0.0]
var _veh_at := 2.0
var _loud := {}                  # shooter instance id -> time of last shot
var _abandoned := {}             # vehicle instance id -> time until which nobody boards it
var _spots := {}                 # post -> {"cover": [], "watch": [[score, pos]], "tries": int}
var _spot_i := 0
var _hero_seen: Array = [-1.0, -1.0]
var _query := PhysicsRayQueryParameters3D.new()
var _noise_at := 0.0

func setup(m: Node) -> void:
	match_node = m
	nav = m.nav
	difficulty = clampf(float(m.cfg.get("difficulty", 0.5)), 0.0, 1.0)
	process_physics_priority = -10
	for t in 2:
		var n := maxi(1, ceili(float(_wanted(t)) / SQUAD_SIZE))
		for i in n:
			squads[t].append({"id": i, "team": t, "members": [], "kind": "attack", "post": null, "side": 0, "since": -100.0, "flank": null})

# ================================================================= people among the bots

## The game is balanced bot against bot. A person outplays a bot, so three things change when one is present:
##   team_skill : bots facing more people get a little sharper and bots beside them a little duller, so the battle stays a contest
##   human_*    : bots notice, react to, hit and hurt a person less, fully on the easiest setting and not at all on the hardest
##   mercy      : on top of that, a person who keeps dying gets some slack until it goes better. It never makes things harder
const TEAM_STEP := 0.05          # skill per person of difference between the sides
const CROWD := 2.1               # aim error of attackers beyond the first few on one person: they pin rather than kill
var _form := {}                  # person -> [recent kills, recent deaths, mercy]
var _attackers := {}             # person's instance id -> {brain id: time until}

func humans(t: int) -> int:
	var h: Array = match_node.cfg.get("humans", [])
	return int(h[t]) if h.size() == 2 else match_node.people_on(t)

func team_skill(t: int) -> float:
	return clampf(difficulty + clampf(TEAM_STEP * (humans(1 - t) - humans(t)), -0.25, 0.25), 0.02, 1.0)

func is_human(e) -> bool:
	if e == null or not is_instance_valid(e): return false
	return _who(e) != 0

## The person who plays this soldier or rides this vehicle, 0 when nobody does.
func _who(e) -> int:
	if e == null or not is_instance_valid(e): return 0
	var id = e.get("person")
	if id != null: return id
	var seats = e.get("seats")
	if seats is Array: for s in seats: if s != null and is_instance_valid(s) and s.person != 0: return s.person
	return 0

func _mercy(e) -> float: return _form[_who(e)][2] if _form.has(_who(e)) else 0.0

func human_notice(e) -> float: return lerpf(0.5, 1.0, difficulty) * (1.0 - 0.25 * _mercy(e))
## Share of a bot's damage that a person takes.
func human_guard(e) -> float: return lerpf(0.5, 1.0, difficulty) * (1.0 - 0.15 * _mercy(e))
func human_delay(e) -> float: return 0.5 * (1.0 - difficulty) + 0.25 * _mercy(e)

func human_amp(b) -> float:
	if b.target == null or not b.target_visible or not is_human(b.target): return 1.0
	var k := lerpf(3.0, 1.0, difficulty) + 0.7 * _mercy(b.target)
	if difficulty >= 0.95: return k
	var key: int = b.target.get_instance_id(); var on: Dictionary = _attackers.get_or_add(key, {})
	for i in on.keys(): if on[i] < now: on.erase(i)
	if on.has(b.id) or on.size() < 1 + roundi(difficulty * 2.4): on[b.id] = now + 1.0; return k
	return k * CROWD

func _score_person(u, killer) -> void:
	if difficulty >= 0.95: return
	var lost := _who(u); var won := _who(killer)
	if lost != 0 and won != 0: return      # what people do to each other says nothing about the bots
	if lost != 0: var f: Array = _form.get_or_add(lost, [0.0, 0.0, 0.0]); f[1] = f[1] * 0.85 + 1.0; f[0] *= 0.85; _attackers.erase(u.get_instance_id())
	elif won != 0: _form.get_or_add(won, [0.0, 0.0, 0.0])[0] += 1.0
	else: return
	var g: Array = _form[lost if lost != 0 else won]; g[2] = clampf((g[1] * 1.5 - g[0]) / 6.0, 0.0, 1.0)

func _ready() -> void:
	Bus.unit_damaged.connect(_on_damaged)
	Bus.unit_killed.connect(_on_killed)
	Bus.shot_fired.connect(_on_shot)
	Bus.explosion.connect(_on_explosion)
	Bus.post_captured.connect(func(_p, _t): _plan_soon())
	Bus.post_neutralized.connect(func(_p, _t): _plan_soon())

## Bots a side should have. Online, the side with fewer people gets bots to make up for it, so both armies are the same size.
func _wanted(t: int) -> int:
	var n := int(match_node.cfg.get("bots_per_team", 16))
	return n + maxi(0, humans(1 - t) - humans(t)) if match_node.get("net") != null else n

func _physics_process(dt: float) -> void:
	if match_node == null or not enabled or match_node.get("over") == true: return
	if match_node.get("started") == false: return
	now = float(match_node.elapsed)
	if nav == null: nav = match_node.nav
	if now - _cache_at > 0.2: _refresh()
	for t in 2:
		_recruit(t)
		_bring_in(t)
		if now > _plan_at[t]:
			_plan_at[t] = now + 3.5
			_plan(t)
	if now > _veh_at:
		_veh_at = now + 1.5
		_assign_vehicles()
	_scout_spots()
	_run_brains(dt)

# ================================================================= brains

func _run_brains(dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	for i in range(brains.size() - 1, -1, -1):
		if not brains[i].valid(): _discharge(brains[i]); brains.remove_at(i)
	var n := brains.size()
	if n == 0: return
	var cam := get_viewport().get_camera_3d()
	var eye := cam.global_position if cam != null else Vector3.ZERO
	var done := 0
	for k in n:
		_cursor = (_cursor + 1) % n
		var b = brains[_cursor]
		if now < b.next_think: continue
		var far: float = eye.distance_to(b.position())
		var gap := 0.18 if far < 45.0 else (0.26 if far < 110.0 else 0.36)
		var since: float = clampf(now - b.last_think, 0.0, 1.0)
		b.next_think = now + gap * randf_range(0.85, 1.15)
		b.think(since)
		done += 1
		if done >= MAX_THINKS: break
	var t1 := Time.get_ticks_usec()
	for b in brains:
		if b.valid(): b.drive(dt)
	stats.think_us = lerpf(stats.think_us, t1 - t0, 0.05)
	stats.drive_us = lerpf(stats.drive_us, Time.get_ticks_usec() - t1, 0.05)

func _discharge(b) -> void:
	nav.cancel(b.id)
	if not b.squad.is_empty(): b.squad.members.erase(b)

func _refresh() -> void:
	_cache_at = now
	for t in 2: _targets[t].clear(); _alive[t].clear()
	for u in match_node.units:
		if not is_instance_valid(u) or not u.alive: continue
		_alive[u.team].append(u)
		if u.vehicle == null: _targets[1 - u.team].append(u)
	for v in match_node.vehicles:
		if not is_instance_valid(v) or not v.alive or v.team < 0: continue
		for s in v.seats:
			if s != null and is_instance_valid(s):
				_targets[1 - s.team].append(v)
				break
	for d in _deployables():
		# Only things that shoot back are worth a bullet.
		if is_instance_valid(d) and d.alive and int(d.team) >= 0 and d.kind in ["turret", "emplacement"]:
			_targets[1 - int(d.team)].append(d)

func _deployables() -> Array:
	var c = match_node.combat
	if c == null or not is_instance_valid(c): return []
	var l = c.get("deployables")
	return l if l is Array else []

# ================================================================= recruiting

func _recruit(t: int) -> void:
	if now < _wave_at[t]: return
	_wave_at[t] = now + WAVE + signf(match_node.posts_of(t).size() - match_node.posts_of(1 - t).size()) * WAVE_SWING
	if int(match_node.tickets[t]) <= 0: return
	var mine := 0
	for b in brains:
		if b.team == t and b.valid(): mine += 1
	var need := _wanted(t) - mine
	if need <= 0: return
	var own: Array = match_node.open_posts(t)
	if own.is_empty(): return
	if not _opened[t]: _opened[t] = true
	else: need = mini(need, maxi(4, int(_wanted(t) * 0.6)))
	_consider_hero(t)
	_arriving[t] = need

## The wave comes in one soldier per side and tick, so a full wave never stalls a frame.
func _bring_in(t: int) -> void:
	if _arriving[t] <= 0: return
	_arriving[t] -= 1
	if int(match_node.tickets[t]) <= 0 or match_node.over: _arriving[t] = 0; return
	var own: Array = match_node.open_posts(t)
	if own.is_empty(): _arriving[t] = 0; return
	var post = _spawn_post(t, own)
	if post == null: return
	var pos: Vector3 = match_node.spawn_point(post)
	var u = match_node.spawn_unit(_pick_class(t), t, pos, _spawn_yaw(pos, t))
	if u != null: _adopt(u)

func _consider_hero(t: int) -> void:
	if not match_node.has_method("hero_available"): return
	var h: Array = match_node.hero_available(t)
	if h.is_empty(): _hero_seen[t] = -1.0; return
	if _hero_seen[t] < 0.0: _hero_seen[t] = now
	if humans(t) > 0 and now - _hero_seen[t] < HERO_PLAYER_GRACE: return
	var own: Array = match_node.open_posts(t)
	var post = _spawn_post(t, own)
	if post == null: return
	var pos: Vector3 = match_node.spawn_point(post)
	var u = match_node.spawn_unit(h[randi() % h.size()], t, pos, _spawn_yaw(pos, t))
	if u != null:
		stats.heroes += 1
		_hero_seen[t] = -1.0
		_adopt(u)

func _adopt(u: Node3D) -> void:
	var b = BRAIN.new()
	b.setup(u, self)
	brains.append(b)
	stats.spawned += 1
	# Join a squad that is short of people and working close to where this one came in.
	var best = null; var bs := INF
	for s in squads[u.team]:
		if s.members.size() >= SQUAD_SIZE + 2: continue
		var far := 40.0
		if s.post != null and is_instance_valid(s.post): far = u.global_position.distance_to(s.post.global_position)
		var cost: float = far + s.members.size() * 22.0
		if cost < bs: bs = cost; best = s
	if best == null: best = squads[u.team][0]
	best.members.append(b); b.squad = best
	u.set("squad", best.id)
	b.next_think = now + randf() * 0.4
	if best.post == null or not is_instance_valid(best.post): _plan(u.team)
	else: _brief(best, b)

func _spawn_yaw(pos: Vector3, t: int) -> float:
	if match_node.has_method("spawn_yaw"): return match_node.spawn_yaw(pos, t)
	return atan2(pos.x, pos.z)

## Reinforce close to the fighting, but not on top of an enemy squad.
func _spawn_post(t: int, own: Array):
	var best = null; var bs := INF
	for p in own:
		var front := INF
		for q in match_node.posts:
			if q.team != t: front = minf(front, p.global_position.distance_to(q.global_position))
		if front == INF: front = 0.0
		var s := front * randf_range(0.6, 1.4) + randf() * 25.0
		s += count_hostile(p.global_position, t, 14.0) * 25.0
		if p.contested: s += 15.0
		if s < bs: bs = s; best = p
	return best

func _pick_class(t: int) -> String:
	var pal: String = match_node.cfg.get("allies", ["", ""])[t] if "cfg" in match_node else ""      # campaign pacts: a third of the line is the ally's
	var list: Array = Data.FACTIONS[pal if pal != "" and randf() < 0.34 else match_node.faction_of(t)].classes
	var have := {}
	var total := 1.0
	for u in _alive[t]:
		if not is_instance_valid(u): continue
		var r: String = u.def.get("role", "")
		have[r] = have.get(r, 0) + 1; total += 1.0
	# Units created in this same wave are not in the cache yet.
	for b in brains:
		if b.valid() and b.team == t and not _alive[t].has(b.unit): have[b.role] = have.get(b.role, 0) + 1; total += 1.0
	var hulls := 0
	for v in _targets[t]:
		if is_instance_valid(v) and v.has_method("can_enter"): hulls += 1
	var best: String = list[0]; var bs := -INF
	for id: String in list:
		var role: String = Data.CLASSES[id].role
		var want: float = MIX.get(role, 0.1)
		if role == "breacher": want += 0.05 * mini(hulls, 3)
		var s: float = want - have.get(role, 0) / total + randf() * 0.09
		if s > bs: bs = s; best = id
	return best

# ================================================================= strategy

func _plan_soon() -> void:
	for t in 2: _plan_at[t] = minf(_plan_at[t], now + randf_range(0.3, 1.0))

func _centre(s: Dictionary) -> Vector3:
	var c := Vector3.ZERO; var n := 0
	for b in s.members:
		if b.valid(): c += b.position(); n += 1
	return c / n if n > 0 else Vector3.INF

## The post an army masses on. Weakly held and close to our own ground scores best, so a side that is behind strikes where the
## leader is thin instead of feeding squads one at a time into the strongest post.
func _pick_focus(t: int) -> void:
	var cur = _focus[t]
	if cur != null and is_instance_valid(cur) and cur.team != t and now < _focus_until[t]: return
	var best = null; var bs := -INF
	var own: Array = match_node.posts_of(t)
	for p in match_node.posts:
		if p.team == t: continue
		var near := 200.0
		for q in own: near = minf(near, p.global_position.distance_to(q.global_position))
		var s: float = -near / 40.0 - count_hostile(p.global_position, t, p.radius + 18.0) * 0.28 + randf() * 0.9
		if p == cur: s -= 1.2                       # that attack failed; try elsewhere
		if p.team == -1: s += 0.4
		if s > bs: bs = s; best = p
	_focus[t] = best
	_focus_until[t] = now + FOCUS_TIME * randf_range(0.8, 1.25)

## Scores every post for every squad; crowded objectives lose value so squads spread out and hit from several sides.
func _plan(t: int) -> void:
	var own := 0; var hostile := 0
	for p in match_node.posts:
		if p.team == t: own += 1
		else: hostile += 1
	var assigned := {}
	var guards := 0
	var order: Array = squads[t].duplicate()
	order.shuffle()
	var total := 0
	for s in order: if not s.members.is_empty(): total += 1
	var behind: bool = own < match_node.posts_of(1 - t).size()
	var max_guards := total if hostile == 0 else (maxi(0 if behind else 1, int(total * (0.25 if behind else 0.34))) if own > 0 else 0)
	# The opening is a race for empty posts; massing starts once the front has settled.
	var mass := 0
	if now > 30.0 and hostile > 0:
		_pick_focus(t); mass = maxi(2, ceili(total * (0.7 if behind else 0.5)))
	var prey := _last_few(1 - t); var hunting := 0
	for s: Dictionary in order:
		if s.members.is_empty(): continue
		var c := _centre(s)
		if c == Vector3.INF: continue
		if not prey.is_empty() and (hostile == 0 or hunting * 2 < total):
			hunting += 1
			s.kind = "sweep"; s.post = null; s.flank = null; s.side = 0; s.since = now
			for b in s.members:
				if b.valid(): _brief(s, b)
			continue
		var best = null; var bs := -INF; var kind := "attack"
		for p in match_node.posts:
			var d: float = c.distance_to(p.global_position)
			var crowd: int = assigned.get(p, 0)
			var v := 0.0; var k := "attack"
			if p.team == t:
				k = "defend"
				if hostile > 0 and guards >= max_guards: continue
				var threat := count_hostile(p.global_position, t, p.radius + 22.0)
				var friends := friends_within(p.global_position, t, p.radius + 12.0)
				var falling: bool = p.capturing_team == 1 - t and p.progress > 0.0
				v = 0.15 - d / 90.0 - crowd * 0.9
				if threat > friends: v += 0.9
				if falling: v += 1.2
				# A little standing guard on posts close to the enemy.
				if threat == 0 and not falling: v += 0.35 if _front_distance(p, t) < 55.0 else -0.4
			else:
				v = 1.0 - d / 75.0 - crowd * 0.45
				if p.team == -1: v += 0.35
				if p == _focus[t] and crowd < mass: v += 0.9 + crowd * 0.55
				if p.capturing_team == t and p.progress > 0.0: v += 0.4
				if own == 0: v += 0.5
			if s.post == p and s.kind == k and now - s.since < 70.0: v += 0.45
			v += randf() * 0.25
			if v > bs: bs = v; best = p; kind = k
		if best == null: continue
		assigned[best] = assigned.get(best, 0) + 1
		if kind == "defend": guards += 1
		if s.post == best and s.kind == kind and now - s.since < 70.0: continue
		s.post = best; s.kind = kind; s.since = now
		s.side = [-1, 0, 1][randi() % 3] if kind == "attack" else 0
		s.flank = _flank_point(c, best.global_position, s.side) if s.side != 0 else null
		for b in s.members:
			if b.valid(): _brief(s, b)

## The living soldiers of an army that has nearly run out of them, else nothing.
func _last_few(t: int) -> Array:
	return _alive[t].filter(func(u): return is_instance_valid(u) and u.alive) if int(match_node.tickets[t]) <= LAST_FEW else []

func _front_distance(p: Node3D, t: int) -> float:
	var d := INF
	for q in match_node.posts:
		if q.team == 1 - t: d = minf(d, p.global_position.distance_to(q.global_position))
	return d

## A swing point well off the direct line, on walkable ground.
func _flank_point(from: Vector3, to: Vector3, side: int):
	var line := to - from; line.y = 0
	var l := line.length()
	if l < 40.0: return null
	var perp := line.cross(Vector3.UP).normalized() * side
	for k: float in [0.42, 0.28]:
		var p := from + line * 0.6 + perp * l * k
		p.y = lerpf(from.y, to.y, 0.6)
		var c: Vector3 = nav.closest(p)
		if _flat(c, p) < 9.0 and _flat(c, to) > 14.0: return c
	return null

func _brief(s: Dictionary, b) -> void:
	var g := {"kind": s.kind, "post": s.post, "flank": null}
	if s.kind == "sweep":
		var near = null; var nd := INF
		for u in _last_few(1 - b.team):
			var d: float = b.position().distance_squared_to(u.global_position)
			if d < nd: nd = d; near = u
		var at: Vector3 = near.global_position if near != null else b.position()
		if b.unit.vehicle != null: g.kind = "attack"; g.post = match_node.nearest_post(at); g.pos = post_spot(g.post, true)
		else: g.pos = nav.random_near(at, 10.0)      # word of roughly where they are, not a fix on them
		b.set_goal(g); return
	if b.role == "marksman" and (_spots.get(s.post, {}).get("watch", []) as Array).size() > 0:
		g.kind = "overwatch"
		g.pos = overwatch_spot(s.post, b.team, b.position())
	else:
		g.pos = post_spot(s.post, s.kind == "attack")
		if s.flank != null and b.position().distance_to(s.post.global_position) > 38.0:
			g.flank = nav.random_near(s.flank, 4.0)
	b.set_goal(g)

# ================================================================= vehicles

func note_abandoned(v: Node3D) -> void:
	if is_instance_valid(v): _abandoned[v.get_instance_id()] = now + 25.0

func _assign_vehicles() -> void:
	for v in match_node.vehicles:
		if not is_instance_valid(v) or not v.alive: continue
		if _abandoned.get(v.get_instance_id(), 0.0) > now or v.hp < v.max_hp * 0.25: continue
		var free := 0
		var riders := 0
		var crew_team := -1
		for i in v.seats.size():
			var s = v.seats[i]
			if s != null and is_instance_valid(s): riders += 1; crew_team = s.team
			elif i == 0 or v.def.gunner != "": free += 1
		for b in brains:
			if b.board == v and b.state == "board" and b.valid(): free -= 1
		if free <= 0: continue
		var reach := 45.0 if riders == 0 else 22.0
		if riders > 0 and v.speed_now() > 3.0: continue
		var best = null; var bd := INF
		for b in brains:
			if not b.valid() or b.unit.vehicle != null or b.state == "board" or b.role == "hero": continue
			if crew_team >= 0 and b.team != crew_team: continue
			if crew_team < 0 and v.team >= 0 and b.team != v.team and randf() < 0.5: continue
			if b.target != null and b.target_visible: continue
			if b.goal.get("kind", "") == "defend" and v.def["class"] != "heavy": continue
			var d: float = b.position().distance_to(v.global_position)
			if d > reach: continue
			# Launcher and rifle specialists are worth more on foot; mechanics like to drive.
			d += {"marksman": 25.0, "breacher": 14.0, "support": -8.0}.get(b.role, 0.0)
			if d < bd and v.can_enter(b.unit): bd = d; best = b
		if best != null:
			best.go_board(v)
			stats.boards += 1

## Steering bias (radians) that keeps hulls from ramming friendly hulls ahead.
func hull_avoid(v: Node3D) -> float:
	var f := Vector3(-sin(v.yaw), 0, -cos(v.yaw))
	for o in match_node.vehicles:
		if o == v or not is_instance_valid(o) or not o.alive: continue
		var to: Vector3 = o.global_position - v.global_position
		if absf(to.y) > 4.0: continue
		to.y = 0
		var d := to.length()
		var room: float = 5.0 + float(v.def.size.z) * 0.5 + float(o.def.size.z) * 0.5
		if d > room or d < 0.1: continue
		to /= d
		if f.dot(to) < 0.5: continue
		return (0.7 if f.cross(to).y < 0.0 else -0.7) * (1.2 - d / room)
	return 0.0

# ================================================================= shared senses

func hostiles(t: int) -> Array:
	return _targets[t]

## True when nothing solid stands between two points. `aimed` may itself be what the ray hits.
func clear(from: Vector3, to: Vector3, aimed: Node3D, ignore: Node3D = null) -> bool:
	_query.from = from; _query.to = to; _query.collision_mask = 1 | 4 | 8
	_query.exclude = [ignore.get_rid()] if ignore != null and ignore is CollisionObject3D else []
	var hit: Dictionary = match_node.get_world_3d().direct_space_state.intersect_ray(_query)
	return hit.is_empty() or (aimed != null and hit.collider == aimed)

func ground_below(p: Vector3, ignore: Node3D = null) -> float:
	_query.from = p; _query.to = p + Vector3.DOWN * 140.0; _query.collision_mask = 1
	_query.exclude = [ignore.get_rid()] if ignore != null and ignore is CollisionObject3D else []
	var hit: Dictionary = match_node.get_world_3d().direct_space_state.intersect_ray(_query)
	return hit.position.y if not hit.is_empty() else maxf(p.y - 60.0, 0.0)

func count_hostile(pos: Vector3, t: int, r: float) -> int:
	var n := 0; var r2 := r * r
	for e in _targets[t]:
		if is_instance_valid(e) and e.alive and pos.distance_squared_to(e.global_position) < r2: n += 1
	return n

func hostile_within(pos: Vector3, t: int, r: float) -> bool:
	var r2 := r * r
	for e in _targets[t]:
		if is_instance_valid(e) and e.alive and pos.distance_squared_to(e.global_position) < r2: return true
	return false

func friends_within(pos: Vector3, t: int, r: float) -> int:
	var n := 0; var r2 := r * r
	for u in _alive[t]:
		if is_instance_valid(u) and u.alive and pos.distance_squared_to(u.global_position) < r2: n += 1
	return n

func friends_near(b, r: float, limit: int) -> Array:
	var out: Array = []
	var pos: Vector3 = b.position(); var r2 := r * r
	for u in _alive[b.team]:
		if is_instance_valid(u) and u != b.unit and u.vehicle == null and pos.distance_squared_to(u.global_position) < r2:
			out.append(u)
			if out.size() >= limit: break
	return out

func wounded_near(pos: Vector3, t: int, r: float) -> int:
	var n := 0; var r2 := r * r
	for u in _alive[t]:
		if is_instance_valid(u) and u.vehicle == null and u.hp < u.max_hp * 0.65 and pos.distance_squared_to(u.global_position) < r2: n += 1
	return n

func dry_near(pos: Vector3, t: int, r: float) -> int:
	var n := 0; var r2 := r * r
	for u in _alive[t]:
		if not is_instance_valid(u) or u.weapons.is_empty() or pos.distance_squared_to(u.global_position) > r2: continue
		var w: Dictionary = u.weapons[0]
		if w.def.mag > 0 and w.reserve < w.def.reserve * 0.35: n += 1
	return n

func is_loud(e: Node3D, t: float) -> bool:
	return t - _loud.get(e.get_instance_id(), -100.0) < 0.6 and e.get("cloaked") != true

func _on_shot(shooter, _wid, pos: Vector3, _dir) -> void:
	if shooter == null or not is_instance_valid(shooter): return
	_loud[shooter.get_instance_id()] = now
	if now < _noise_at: return
	_noise_at = now + 0.12
	var t = shooter.get("team")
	if t == null: return
	for b in brains:
		if b.team != t and b.target == null and b.valid() and b.position().distance_squared_to(pos) < 1600.0: b.on_noise(pos)

func _on_explosion(pos: Vector3, _r, _c, _a) -> void:
	if now < _noise_at: return
	for b in brains:
		if b.target == null and b.valid() and b.position().distance_squared_to(pos) < 900.0: b.on_noise(pos)

func _on_damaged(u, amount, attacker, _wid, hit_pos) -> void:
	if u != null and is_instance_valid(u) and u.brain != null and u.alive: u.brain.on_hurt(amount, attacker, hit_pos)

func _on_killed(u, _killer, _wid) -> void:
	_score_person(u, _killer)
	_loud.erase(u.get_instance_id())
	_dead_count[u.team] += 1

## Squadmates who can hear a shout turn toward a contact that one of them has actually seen.
func report_contact(t: int, e: Node3D) -> void:
	var pos := e.global_position
	for b in brains:
		if b.team == t and b.target == null and b.valid() and b.unit.vehicle == null and b.position().distance_squared_to(pos) < 2500.0 and randf() < 0.5:
			b.on_noise(pos)

## Default direction to watch while holding: toward the nearest known trouble or hostile post.
func watch_yaw(b) -> float:
	var pos: Vector3 = b.position()
	var c := Vector3.ZERO; var bd := INF
	if b.goal.get("kind") == "overwatch" and b.goal.get("post") != null and is_instance_valid(b.goal.post): c = b.goal.post.global_position; bd = 0.0
	else:
		for p in match_node.posts:
			if p.team == b.team or p == b.goal.get("post"): continue
			var d: float = pos.distance_to(p.global_position)
			if d < bd: bd = d; c = p.global_position
	if bd == INF or _flat(c, pos) < 1.0: return b.unit.yaw
	return atan2(-(c.x - pos.x), -(c.z - pos.z))

# ================================================================= tactical places

## A place to stand at a post: inside the ring when it must be taken, spread around it when holding.
func post_spot(post, inside: bool) -> Vector3:
	if post == null or not is_instance_valid(post): return Vector3.ZERO
	var c: Vector3 = post.global_position
	if inside or post.team == -1: return nav.random_near(c, post.radius * 0.75, 2.2)
	var list: Array = _spots.get(post, {}).get("cover", [])
	if not list.is_empty() and randf() < 0.7: return list[randi() % list.size()]
	return nav.random_near(c, post.radius + 7.0, 3.0)

func overwatch_spot(post, _t: int, from: Vector3) -> Vector3:
	var list: Array = _spots.get(post, {}).get("watch", [])
	if list.is_empty(): return post_spot(post, false)
	var best: Vector3 = list[0][1]; var bs := -INF
	for i in 4:
		var e: Array = list[randi() % list.size()]
		var s: float = e[0] - from.distance_to(e[1]) * 0.02
		if s > bs: bs = s; best = e[1]
	return best

## Builds lists of defensive and sniping spots for every post, two rays per tick.
func _scout_spots() -> void:
	if nav == null or not nav.is_ready() or match_node.posts.is_empty(): return
	var posts: Array = match_node.posts
	if _spots.size() < posts.size():
		for p in posts:
			if not _spots.has(p): _spots[p] = {"cover": [], "watch": [], "tries": 0}
	_spot_i = (_spot_i + 1) % posts.size()
	var post = posts[_spot_i]
	var s: Dictionary = _spots[post]
	if s.tries >= 70: return
	s.tries += 1
	var c: Vector3 = post.global_position
	# overwatch: far enough to matter, high if possible, clear view of the ring
	var a := randf() * TAU
	var r := randf_range(32.0, 95.0)
	var probe := c + Vector3(cos(a) * r, randf_range(0.0, 14.0), sin(a) * r)
	var p: Vector3 = nav.closest(probe)
	if _flat(p, probe) < 5.0 and _flat(p, c) > 28.0 and clear(p + Vector3(0, 1.4, 0), c + Vector3(randf_range(-3, 3), 1.3, randf_range(-3, 3)), null):
		s.watch.append([clampf(p.y - c.y, -4.0, 14.0) * 0.12 + randf() * 0.3, p])
		if s.watch.size() > 8:
			s.watch.sort_custom(func(x, y): return x[0] > y[0])
			s.watch.resize(8)
	# cover: close by, with something solid on the outward side
	if s.cover.size() < 10:
		var q: Vector3 = nav.random_near(c, post.radius + 9.0, 3.0)
		var out := (q - c); out.y = 0
		if out.length() > 1.0 and not clear(q + Vector3(0, 0.7, 0), q + Vector3(0, 0.7, 0) + out.normalized() * 2.4, null): s.cover.append(q)

## Nearest walkable spot hidden from `threat` (eye position). INF when nothing suitable is close.
func find_cover(pos: Vector3, threat: Vector3) -> Vector3:
	var best := Vector3.INF; var bs := INF
	var away := pos - threat; away.y = 0; away = away.normalized()
	var base := atan2(away.z, away.x)
	for i in 7:
		var a := base + randf_range(-1.9, 1.9)
		var r := randf_range(2.5, 10.0)
		var p := pos + Vector3(cos(a) * r, 0.3, sin(a) * r)
		var c: Vector3 = nav.closest(p)
		if _flat(c, p) > 1.5 or absf(c.y - pos.y) > 3.0: continue
		var s := pos.distance_to(c)
		if s > bs: continue
		if clear(threat, c + Vector3(0, 1.0, 0), null): continue
		bs = s; best = c
	return best

## Where a wounded soldier should go: a medkit, a healer, or a quiet friendly post. INF when there is nothing.
func find_heal(b) -> Vector3:
	var pos: Vector3 = b.position()
	var best := Vector3.INF; var bd := 55.0
	for d in _deployables():
		if not is_instance_valid(d) or not d.alive or not d.kind in ["medkit", "ammo_crate"] or int(d.team) != b.team: continue
		var l: float = pos.distance_to(d.global_position)
		if l < bd: bd = l; best = nav.closest(d.global_position)
	if best != Vector3.INF: return best
	for u in _alive[b.team]:
		if not is_instance_valid(u) or u == b.unit or u.vehicle != null: continue
		var mender: bool = u.weapons.size() > 0 and b.MENDERS.get(u.weapons[0].id, false)
		if not mender and (not (u.def.ability in ["medkit", "heal_pulse", "ammo_crate"]) or u.ability_ready_at > now + 3.0): continue
		var l: float = pos.distance_to(u.global_position)
		if l < minf(bd, 35.0): bd = l; best = u.global_position
	return best

## Closest hurt friend (or damaged hull / turret) in reach and in view.
func find_patient(b, soldiers: bool, r: float) -> Node3D:
	var pos: Vector3 = b.position(); var eye: Vector3 = b.unit.eye_pos()
	var best: Node3D = null; var bd := r
	if soldiers:
		for u in _alive[b.team]:
			if not is_instance_valid(u) or u == b.unit or u.vehicle != null or u.hp > u.max_hp * 0.85: continue
			var d: float = pos.distance_to(u.global_position)
			if d < bd: bd = d; best = u
	if best == null:
		for v in match_node.vehicles:
			if not is_instance_valid(v) or not v.alive or v.team != b.team or v.hp > v.max_hp * 0.9: continue
			var d: float = pos.distance_to(v.global_position)
			if d < bd: bd = d; best = v
	if best == null: return null
	var h: float = float(best.def.size.y) * 0.5 if best.has_method("can_enter") else 1.0
	return best if clear(eye, best.global_position + Vector3(0, h, 0), best) else null

## Last resort for a bot wedged in scenery: move it to clean ground, never where the player would notice.
func rescue(b) -> void:
	var cam := get_viewport().get_camera_3d()
	var pos: Vector3 = b.position()
	var p: Vector3 = nav.random_near(pos, 12.0, 3.0)
	if cam != null and cam.global_position.distance_to(pos) < 45.0:
		var to := pos + Vector3.UP - cam.global_position
		if -cam.global_basis.z.dot(to.normalized()) > 0.4 and clear(cam.global_position, pos + Vector3.UP, b.unit): return
	b.unit.global_position = p + Vector3(0, 0.15, 0)
	b.has_dest = false; b.state = "goto"
	stats.rescues += 1

static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func debug_line() -> String:
	var st := {}
	for b in brains:
		if b.valid(): st[b.state] = st.get(b.state, 0) + 1
	return "ai bots=%d think=%dus drive=%dus queue=%d states=%s spawned=%d rescues=%d boards=%d heroes=%d" % [brains.size(), stats.think_us, stats.drive_us,
		nav.queue_size() if nav != null else 0, st, stats.spawned, stats.rescues, stats.boards, stats.heroes]
