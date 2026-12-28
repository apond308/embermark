extends RefCounted
## Controller aim assist, the same from the hip and through the sights. Pure maths: it suggests how the view should turn, and
## says when the crosshair is close enough that the shot itself should go to the target (near_miss; the controller does that).
##   pull   : the view keeps easing towards an enemy near the crosshair, firmly while firing or aiming; pushing away stops it
##   slow   : look speed multiplier that drops as the crosshair nears an enemy
##   follow : while a stick is in use, the view keeps part of a target's motion across the screen
##   snap   : pulling either trigger near an enemy moves the view onto it quickly, once per pull
## Through a marksman scope only a light slowdown is left: the shot is the player's own.
const CONE := 0.13             # radians around a target's outline where slowdown and follow work (at normal zoom)
const SNAP_CONE := 0.16
const SNAP_TIME := 0.22
const SLOWEST := 0.36          # look speed left when dead on target at full strength
const SCOPE_SLOWEST := 0.8      # the same through a scope
const FOLLOW := 0.75           # share of the target's motion that is matched at full strength
const FOLLOW_MAX := 1.8        # radians per second
const SEE_EVERY := 0.12
const PULL := {"idle": 1.2, "fire": 5.0, "aim": 4.5}  # how fast the gap closes, per second
const PULL_MAX := 1.4          # radians per second
const FIRE_REST := 0.45        # seconds between snaps from the fire trigger, so tapping cannot chain them
const NEAR_MISS := 0.05        # radians outside the outline where a shot still goes to the target, at full strength

var strength := 0.8
var target = null              ## what the assist currently holds, or null
var _last := Vector2.ZERO
var _snap := 0.0
var _was_aiming := false
var _was_firing := false
var _rest := 0.0
var point := Vector3.ZERO       ## where on the target to hit
var near_miss := false
var _seen := {}                # instance id -> [expiry, visible]
var _t := 0.0

func reset() -> void:
	target = null; near_miss = false; _snap = 0.0; _rest = 0.0; _was_aiming = false; _was_firing = false; _seen.clear()

## targets: [[node, point: Vector3, radius: float], ...]; see: func(point) -> bool; active: a stick is being moved;
## zoom: current fov / normal fov; firing: fire is held; turn: where the look stick turns the view (yaw, pitch), length 0 to 1. Returns {slow, yaw, pitch}, with yaw and pitch in radians to add this tick.
func step(from: Vector3, yaw: float, pitch: float, targets: Array, see: Callable, active: bool, aiming: bool, zoom: float, delta: float, firing := false, turn := Vector2.ZERO, scope := false) -> Dictionary:
	_t += delta
	var out := {"slow": 1.0, "yaw": 0.0, "pitch": 0.0}
	_rest = maxf(0.0, _rest - delta); near_miss = false
	if aiming and not _was_aiming: _snap = SNAP_TIME
	elif firing and not _was_firing and _rest <= 0.0: _snap = SNAP_TIME; _rest = FIRE_REST
	elif not aiming and not firing: _snap = 0.0
	_was_aiming = aiming; _was_firing = firing
	if scope: _snap = 0.0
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
		best = score; pick = c[0]; point = c[1]; ang = a; err = e; gap = g; width = w
	if pick == null: target = null; _snap = maxf(0.0, _snap - delta); return out
	var near := 1.0 - gap / cone
	out.slow = lerpf(1.0, SCOPE_SLOWEST if scope else SLOWEST, smoothstep(0.0, 1.0, near) * strength)
	if scope: target = pick; _last = ang; return out
	near_miss = gap <= NEAR_MISS * strength * clampf(zoom, 0.25, 1.0)
	var busy := aiming or firing; var away := maxf(0.0, -turn.dot(err.normalized())); var yield_ := clampf(1.0 - away * 1.6, 0.0, 1.0) # the player always wins
	if pick == target and (active or busy):
		var most := FOLLOW_MAX * delta; var k := FOLLOW * near * strength
		out.yaw += clampf(wrapf(ang.x - _last.x, -PI, PI), -most, most) * k
		out.pitch += clampf(ang.y - _last.y, -most, most) * k
	if _snap <= 0.0 and (active or busy) and err.length() > width * 0.6:
		var rate: float = PULL.fire if firing else (PULL.aim if aiming else PULL.idle)
		var move := (err - err.normalized() * width * 0.5) * (1.0 - exp(-delta * rate)) * (0.45 + 0.55 * near) * strength * yield_
		move = move.limit_length(PULL_MAX * delta); out.yaw += move.x / maxf(cos(pitch), 0.2); out.pitch += move.y
	if _snap > 0.0:
		_snap = maxf(0.0, _snap - delta)
		if err.length() > width * 0.35:
			var k := (1.0 - exp(-delta * 15.0)) * strength * yield_
			out.yaw += err.x / maxf(cos(pitch), 0.2) * k; out.pitch += err.y * k
	target = pick; _last = ang
	return out

func _visible(node, point: Vector3, see: Callable) -> bool:
	var id: int = node.get_instance_id()
	if _seen.has(id) and _seen[id][0] > _t: return _seen[id][1]
	if _seen.size() > 128: _seen.clear()
	var v: bool = see.call(point); _seen[id] = [_t + SEE_EVERY, v]
	return v
