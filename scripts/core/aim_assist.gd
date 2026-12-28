extends RefCounted
## Controller aim assist. Pure steering maths: it only suggests how the view should turn, and never bends shots.
##   slow   : look speed multiplier that drops as the crosshair nears an enemy
##   follow : while a stick is in use, the view keeps part of a target's motion across the screen
##   snap   : pulling the aim trigger near an enemy eases the view onto it, once per pull
const CONE := 0.075            # radians around a target's outline where slowdown and follow work (at normal zoom)
const SNAP_CONE := 0.16
const SNAP_TIME := 0.22
const SLOWEST := 0.42          # look speed left when dead on target at full strength
const FOLLOW := 0.62           # share of the target's motion that is matched at full strength
const FOLLOW_MAX := 1.8        # radians per second
const SEE_EVERY := 0.12

var strength := 0.8
var target = null              ## what the assist currently holds, or null
var _last := Vector2.ZERO
var _snap := 0.0
var _was_aiming := false
var _seen := {}                # instance id -> [expiry, visible]
var _t := 0.0

func reset() -> void:
	target = null; _snap = 0.0; _was_aiming = false; _seen.clear()

## targets: [[node, point: Vector3, radius: float], ...]; see: func(point) -> bool; active: a stick is being moved;
## zoom: current fov / normal fov. Returns {slow, yaw, pitch}, with yaw and pitch in radians to add this tick.
func step(from: Vector3, yaw: float, pitch: float, targets: Array, see: Callable, active: bool, aiming: bool, zoom: float, delta: float) -> Dictionary:
	_t += delta
	var out := {"slow": 1.0, "yaw": 0.0, "pitch": 0.0}
	if aiming and not _was_aiming: _snap = SNAP_TIME
	elif not aiming: _snap = 0.0
	_was_aiming = aiming
	if strength <= 0.0: target = null; return out
	var cone := (SNAP_CONE if _snap > 0.0 else CONE) * clampf(zoom, 0.25, 1.0)
	var best := INF; var pick = null; var ang := Vector2.ZERO; var err := Vector2.ZERO; var gap := 0.0; var width := 0.0
	for c: Array in targets:
		var to: Vector3 = c[1] - from; var dist := to.length()
		if dist < 1.0: continue
		var a := Vector2(atan2(-to.x, -to.z), asin(clampf(to.y / dist, -1.0, 1.0)))
		var e := Vector2(wrapf(a.x - yaw, -PI, PI) * cos(pitch), a.y - pitch)
		var w := atan(float(c[2]) / dist); var g := maxf(e.length() - w, 0.0)
		if g > cone: continue
		var score := g + dist * 0.0003 - (0.012 if c[0] == target else 0.0)
		if score >= best or not _visible(c[0], c[1], see): continue
		best = score; pick = c[0]; ang = a; err = e; gap = g; width = w
	if pick == null: target = null; _snap = maxf(0.0, _snap - delta); return out
	var near := 1.0 - gap / cone
	out.slow = lerpf(1.0, SLOWEST, smoothstep(0.0, 1.0, near) * strength)
	if pick == target and active:
		var most := FOLLOW_MAX * delta; var k := FOLLOW * near * strength
		out.yaw += clampf(wrapf(ang.x - _last.x, -PI, PI), -most, most) * k
		out.pitch += clampf(ang.y - _last.y, -most, most) * k
	if _snap > 0.0:
		_snap = maxf(0.0, _snap - delta)
		if err.length() > width * 0.35:
			var k := (1.0 - exp(-delta * 15.0)) * strength
			out.yaw += err.x / maxf(cos(pitch), 0.2) * k; out.pitch += err.y * k
	target = pick; _last = ang
	return out

func _visible(node, point: Vector3, see: Callable) -> bool:
	var id: int = node.get_instance_id()
	if _seen.has(id) and _seen[id][0] > _t: return _seen[id][1]
	if _seen.size() > 128: _seen.clear()
	var v: bool = see.call(point); _seen[id] = [_t + SEE_EVERY, v]
	return v
