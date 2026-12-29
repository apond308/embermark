extends RefCounted
## The last few places something was reported at by the computer that moves it. Reading it a moment behind the newest report
## gives smooth movement even though reports arrive only 20 to 30 times a second and not evenly.
const KEEP := 14
const REACH := 0.15        # seconds it is carried on past the last report before it stops
const JUMP := 7.0          # metres between two reports that mean it was placed, not moved

var pos := Vector3.ZERO
var vel := Vector3.ZERO
var yaw := 0.0
var pitch := 0.0
var roll := 0.0
var flags := 0
var _list: Array = []      # [time, pos, yaw, pitch, roll, flags], oldest first

func clear() -> void: _list.clear()
func empty() -> bool: return _list.is_empty()
func newest() -> Array: return _list[-1]

func add(t: float, p: Vector3, y: float, pt: float, r: float, f: int) -> void:
	if not _list.is_empty() and t <= _list[-1][0]: return
	_list.append([t, p, y, pt, r, f])
	if _list.size() > KEEP: _list.pop_front()

## Fills in the variables above for time t. False when nothing has been reported yet.
func at(t: float) -> bool:
	var n := _list.size()
	if n == 0: return false
	var i := n - 1
	while i > 0 and _list[i][0] > t: i -= 1
	var a: Array = _list[i]
	if i == n - 1 or t < a[0]:
		_take(a)
		var b: Array = _list[maxi(0, i - 1)]; var gap: float = a[0] - b[0]
		vel = Vector3.ZERO
		if gap > 0.001 and a[1].distance_to(b[1]) < JUMP and t - a[0] < REACH: vel = (a[1] - b[1]) / gap
		pos += vel * clampf(t - a[0], 0.0, REACH)
		return true
	var c: Array = _list[i + 1]; var span: float = c[0] - a[0]; var k := clampf((t - a[0]) / span, 0.0, 1.0)
	_take(a)
	if a[1].distance_to(c[1]) >= JUMP: vel = Vector3.ZERO; return true
	vel = (c[1] - a[1]) / span
	pos = a[1].lerp(c[1], k); yaw = lerp_angle(a[2], c[2], k); pitch = lerp_angle(a[3], c[3], k); roll = lerp_angle(a[4], c[4], k)
	return true

func _take(a: Array) -> void: pos = a[1]; yaw = a[2]; pitch = a[3]; roll = a[4]; flags = a[5]
