extends Node
## Test-only observer, added to a match by main.gd when --stats is given. Never affects play.
## Prints one SUMMARY line at the end of a run; tools/smoke.sh reads it.

var match_node: Node
var fps_sum := 0.0
var fps_n := 0
var fps_min := 9999.0
var slow_ms := 0.0            # worst single frame after the first seconds
var captures := 0
var neutralised := 0
var out_deaths := 0           # fell out of the map or left it
var fall_deaths := 0
var wrecks := 0
var by_weapon := {}
var _t := 0.0
var _slow_t := 0.0
var _watch := {}              # unit id -> {pos, since}
var stuck_seen := {}          # unit id -> "class state (pos)"
var draw_max := 0
var hitches := 0
var skip := 0                 # frames to ignore, set by main.gd when it stops to save a picture
var boards := 0
var classes := {}             # class id -> [kills, deaths]
var cap_by: Array = [0, 0]    # captures by side
var lead_changes := 0         # times the majority of posts passed from one side to the other
var early := -1               # side holding more posts at 45 s
var half := -1                # side with more tickets when the first army is down to half
var late_caps := 0            # captures after 45 s
var siege: Array = [0, 0, 0, 0] # seconds after 45 s, summed over owned posts: watched, enemy in the ring, contested, enemy pushing
var _lead := -1
var _siege_t := 0.0

func setup(m: Node) -> void:
	match_node = m
	Bus.post_captured.connect(_captured)
	Bus.post_neutralized.connect(func(_p, _t2): neutralised += 1)
	Bus.vehicle_destroyed.connect(func(_v, _k): wrecks += 1)
	Bus.vehicle_entered.connect(func(_v, _u): boards += 1)
	Bus.unit_killed.connect(_killed)
	# what happened just before a slow frame; a * marks the first time in this battle
	Bus.shot_fired.connect(func(_u, w, _p, _d): _note(str(w))); Bus.explosion.connect(func(_p, r, _c, _a): _note("explosion%.0f" % r)); Bus.vehicle_destroyed.connect(func(v, _k): _note("wreck:" + str(v.def.get("name", "")) if v.get("def") is Dictionary else "wreck"))
	Bus.unit_spawned.connect(func(u): _note("spawn:" + str(u.class_id))); Bus.unit_killed.connect(func(u, _k, _w): _note("death:" + str(u.class_id))); Bus.ability_used.connect(func(_u, a): _note("ability:" + str(a))); Bus.announce.connect(func(_x, _t2): _note("banner"))

func _captured(_p, t: int) -> void:
	captures += 1; cap_by[t] += 1
	if match_node.elapsed > 45.0: late_caps += 1
	for side in 2:
		if match_node.is_dominating(side):
			if _lead >= 0 and _lead != side: lead_changes += 1
			_lead = side

var _recent: Array = []; var _seen := {}
func _note(e: String) -> void:
	if not _seen.has(e): _seen[e] = true; e += "*"
	_recent.append([_t, e])
	if _recent.size() > 60: _recent = _recent.slice(30)

func _killed(u, _k, w) -> void:
	_row(u.class_id)[1] += 1
	var a = match_node._attacker_unit(_k)
	if a != null and a.team != u.team: _row(a.class_id)[0] += 1
	if w == "":
		var b: AABB = match_node.kit.bounds; var p: Vector3 = u.global_position
		if p.y < match_node.kit.kill_y + 1.0 or not Rect2(b.position.x, b.position.z, b.size.x, b.size.z).has_point(Vector2(p.x, p.z)): out_deaths += 1; print("  LEFT MAP %s at %s" % [u.class_id, Vector3i(p)])
		else: w = "crash"; print("  CRASH %s at %s" % [u.class_id, Vector3i(p)])      # went down with a hull nobody shot
	elif w == "fall": fall_deaths += 1
	by_weapon[w] = by_weapon.get(w, 0) + 1

func _row(id: String) -> Array:
	if not classes.has(id): classes[id] = [0, 0]
	return classes[id]

func _process(delta: float) -> void:
	if match_node == null or not match_node.started: return
	if early == -1 and match_node.elapsed > 45.0:
		var d: int = match_node.posts_of(0).size() - match_node.posts_of(1).size()
		early = 2 if d == 0 else (0 if d > 0 else 1)
	if half == -1 and mini(match_node.tickets[0], match_node.tickets[1]) * 2 <= int(match_node.cfg.tickets):
		half = 2 if match_node.tickets[0] == match_node.tickets[1] else (0 if match_node.tickets[0] > match_node.tickets[1] else 1)
	var real := delta / maxf(Engine.time_scale, 0.01)
	_t += real
	if skip > 0: skip -= 1; return
	if _t > 2.0: slow_ms = maxf(slow_ms, real * 1000.0)
	if real > 0.045: hitches += 1; print("  HITCH %.0f ms at t=%.1f  last: %s" % [real * 1000.0, match_node.elapsed, " ".join(_recent.filter(func(e): return e[0] > _t - real - 0.12).map(func(e): return e[1]))])
	_siege_t += delta
	if _siege_t >= 1.0 and match_node.elapsed > 45.0 and not match_node.over: _siege_t = 0.0; _watch_sieges()
	_slow_t += real
	if _slow_t < 1.0: return
	_slow_t = 0.0
	if _t > 2.5:
		var f := Engine.get_frames_per_second()
		fps_sum += f; fps_n += 1; fps_min = minf(fps_min, f)
		draw_max = maxi(draw_max, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	if not match_node.over: _find_stuck()

var doing := {}               # what soldiers spend their time on after 45 s
func _watch_sieges() -> void:
	for b in match_node.ai.brains:
		if not b.valid() or b.goal.is_empty(): continue
		var dist: float = b.position().distance_to(b.goal.post.global_position)
		var k := "%s/%s%s %s" % [b.goal.kind, b.state, "+" if b.state == "fight" and b.pressing else "", "in" if dist < b.goal.post.radius else ("near" if dist < 25.0 else ("mid" if dist < 60.0 else "far"))]
		doing[k] = doing.get(k, 0) + 1
	for p in match_node.posts:
		if p.team < 0: continue
		siege[0] += 1
		var foe: int = p.occupants[1 - p.team].size()
		if foe == 0: continue
		siege[1] += 1
		if p.contested: siege[2] += 1
		elif foe > p.occupants[p.team].size(): siege[3] += 1

## A bot that wants to travel but has stayed within 1.5 m for 12 s of match time.
func _find_stuck() -> void:
	if match_node.ai == null: return
	var now: float = match_node.elapsed
	for b in match_node.ai.brains:
		if not b.valid() or b.unit.vehicle != null: continue
		var id: int = b.unit.get_instance_id()
		var p: Vector3 = b.unit.global_position
		var w: Dictionary = _watch.get(id, {})
		if w.is_empty() or p.distance_to(w.pos) > 1.5 or b.state != "goto" or b.target_visible:
			_watch[id] = {"pos": p, "since": now}
		elif now - float(w.since) > 12.0 and not stuck_seen.has(id):
			stuck_seen[id] = "%s %s" % [b.unit.class_id, Vector3i(p)]

func summary() -> String:
	var tops := by_weapon.keys()
	tops.sort_custom(func(a, b): return by_weapon[a] > by_weapon[b])
	var top := []
	for k in tops.slice(0, 6): top.append("%s:%d" % ["out" if k == "" else k, by_weapon[k]])
	print("BALANCE ", JSON.stringify({"map": match_node.cfg.map, "f": match_node.cfg.factions, "winner": match_node.result.get("winner", -1), "reason": match_node.result.get("reason", ""),
		"tickets": match_node.tickets, "time": snappedf(match_node.elapsed, 0.1), "caps": cap_by, "early": early, "half": half, "late": late_caps, "siege": siege, "neutral": neutralised, "doing": doing, "leads": lead_changes, "kills": match_node.kills,
		"stuck": stuck_seen.values(), "out": out_deaths, "falls": fall_deaths, "boards": boards, "wrecks": wrecks, "weapons": by_weapon, "classes": classes, "posts": match_node.posts.map(func(p): return [p.id, p.team])}))
	return "map=%s fps_avg=%.0f fps_min=%.0f worst_ms=%.0f hitches=%d draws=%d captures=%d neutral=%d kills=%d+%d boards=%d wrecks=%d out=%d falls=%d stuck=%d over=%s\n  weapons %s\n  stuck %s" % [
		match_node.cfg.map, fps_sum / maxi(fps_n, 1), fps_min, slow_ms, hitches, draw_max, captures, neutralised, match_node.kills[0], match_node.kills[1], boards, wrecks,
		out_deaths, fall_deaths, stuck_seen.size(), match_node.over, " ".join(top), " | ".join(stuck_seen.values().slice(0, 6))]
