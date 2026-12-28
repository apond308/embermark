extends SceneTree
## Checks aim assist maths. Run: tools/run.sh 30 --headless --script res://tools/test_aim_assist.gd
const A := preload("res://scripts/core/aim_assist.gd")
var bad := 0
func ok(n: String, c: bool, info := "") -> void:
	if not c: bad += 1
	print("%s  %s  %s" % ["pass" if c else "FAIL", n, info])
func aim(p: Vector3) -> Vector2: return Vector2(atan2(-p.x, -p.z), asin(p.normalized().y))
func _init() -> void:
	var n := RefCounted.new(); var dt := 1.0 / 60.0
	var see := func(_p): return true
	var blind := func(_p): return false
	var at := Vector3(0, 0, -20)
	var a = A.new(); var r: Dictionary = a.step(Vector3.ZERO, 0, 0, [[n, at, 0.4]], see, true, false, 1, dt)
	ok("slows on target", r.slow < 0.6, "slow=%.2f" % r.slow)
	a = A.new(); r = a.step(Vector3.ZERO, 0.05, 0, [[n, at, 0.4]], see, true, false, 1, dt)
	ok("slows less near target", r.slow > 0.6 and r.slow < 1.0, "slow=%.2f" % r.slow)
	a = A.new(); r = a.step(Vector3.ZERO, 0.4, 0, [[n, at, 0.4]], see, true, true, 1, dt)
	ok("ignores far off target", r.slow == 1.0 and r.yaw == 0.0)
	a = A.new(); r = a.step(Vector3.ZERO, 0, 0, [[n, at, 0.4]], blind, true, true, 1, dt)
	ok("nothing through walls", r.slow == 1.0 and r.yaw == 0.0 and a.target == null)
	a = A.new(); a.strength = 0.0; r = a.step(Vector3.ZERO, 0.05, 0, [[n, at, 0.4]], see, true, true, 1, dt)
	ok("off means off", r.slow == 1.0 and r.yaw == 0.0)
	for active in [true, false]:
		a = A.new(); var yaw := 0.0; var p := at
		for i in 60: p.x = i * 6.0 * dt; r = a.step(Vector3.ZERO, yaw, 0, [[n, p, 0.4]], see, active, false, 1, dt); yaw += r.yaw
		var share: float = yaw / aim(p).x
		ok("follows a runner with stick" if active else "still when sticks are idle", share > 0.15 and share < 0.8 if active else yaw == 0.0, "matched=%.0f%%" % (share * 100))
	a = A.new(); var y := 0.12; var pi := -0.03
	for i in 30: r = a.step(Vector3.ZERO, y, pi, [[n, at, 0.4]], see, false, true, 1, dt); y += r.yaw; pi += r.pitch
	ok("trigger snap lands near target", absf(y) < 0.03 and absf(pi) < 0.03, "yaw %.3f pitch %.3f" % [y, pi])
	var y2 := y + 0.1; r = a.step(Vector3.ZERO, y2, pi, [[n, at, 0.4]], see, false, true, 1, dt)
	ok("snaps once per pull", r.yaw == 0.0)
	print("RESULT ", "ok" if bad == 0 else "%d failed" % bad); quit(bad)
