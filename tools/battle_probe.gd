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

func setup(m: Node) -> void:
	match_node = m
	Bus.post_captured.connect(func(_p, _t2): captures += 1)
	Bus.post_neutralized.connect(func(_p, _t2): neutralised += 1)
	Bus.vehicle_destroyed.connect(func(_v, _k): wrecks += 1)
	Bus.vehicle_entered.connect(func(_v, _u): boards += 1)
	Bus.unit_killed.connect(_killed)

func _killed(u, _k, w) -> void:
	by_weapon[w] = by_weapon.get(w, 0) + 1
	if w == "": out_deaths += 1; print("  LEFT MAP %s at %s" % [u.class_id, Vector3i(u.global_position)])
	elif w == "fall": fall_deaths += 1

func _process(delta: float) -> void:
	if match_node == null or not match_node.started: return
	var real := delta / maxf(Engine.time_scale, 0.01)
	_t += real
	if skip > 0: skip -= 1; return
	if _t > 2.0: slow_ms = maxf(slow_ms, real * 1000.0)
	if real > 0.045: hitches += 1; print("  HITCH %.0f ms at t=%.1f" % [real * 1000.0, match_node.elapsed])
	_slow_t += real
	if _slow_t < 1.0: return
	_slow_t = 0.0
	if _t > 2.5:
		var f := Engine.get_frames_per_second()
		fps_sum += f; fps_n += 1; fps_min = minf(fps_min, f)
		draw_max = maxi(draw_max, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	_find_stuck()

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
	return "map=%s fps_avg=%.0f fps_min=%.0f worst_ms=%.0f hitches=%d draws=%d captures=%d neutral=%d kills=%d+%d boards=%d wrecks=%d out=%d falls=%d stuck=%d over=%s\n  weapons %s\n  stuck %s" % [
		match_node.cfg.map, fps_sum / maxi(fps_n, 1), fps_min, slow_ms, hitches, draw_max, captures, neutralised, match_node.kills[0], match_node.kills[1], boards, wrecks,
		out_deaths, fall_deaths, stuck_seen.size(), match_node.over, " ".join(top), " | ".join(stuck_seen.values().slice(0, 6))]
