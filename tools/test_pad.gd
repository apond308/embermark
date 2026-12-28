extends Node
## Plays a real battle with simulated controller input and reports what aim assist did.
## Run: tools/run.sh 50 res://tools/test_pad.tscn -- --auto=proving_ground --class=con_warden --bots=10 --quit=22
var main: Node
var t := 0.0
var n := {"ticks": 0, "pad": 0, "held": 0, "enemy": 0, "sprint": 0}
var clicked := false
var last_kills := 0
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS; main = load("res://main.tscn").instantiate(); add_child(main); tree_exiting.connect(func(): print("PAD ", n); print("HITS damage per second of firing %.1f  (%.0f in %.1f s)" % [dealt * 60.0 / maxf(held_fire, 1), dealt, held_fire / 60.0]))
	Bus.unit_damaged.connect(func(_u, amount, who, _w, _p): if who != null and is_instance_valid(who) and who.get("is_player") == true: dealt += float(amount))
## --sloppy: never aims down the sights and tracks with a slow, wandering hand, like a person. HITS counts damage and trigger time.
var dealt := 0.0
var held_fire := 0
func _sloppy(m, delta: float) -> void:
	var c = m.controller; var u = m.player; var best = null; var bd := 45.0
	u.hp = u.max_hp
	for e in m.units:
		if is_instance_valid(e) and e.alive and e.team != u.team and e.vehicle == null:
			var d: float = e.global_position.distance_to(u.global_position)
			if d < bd and m.combat.line_of_sight(u.eye_pos(), e.eye_pos()): bd = d; best = e
	if best == null:
		axis(JOY_AXIS_TRIGGER_RIGHT, 0.0); axis(JOY_AXIS_RIGHT_X, 0.0); axis(JOY_AXIS_RIGHT_Y, 0.0); axis(JOY_AXIS_LEFT_X, 0.0); axis(JOY_AXIS_LEFT_Y, 0.0)
		var far = null; var fd := INF
		for e in m.units: if is_instance_valid(e) and e.alive and e.team != u.team and e.global_position.distance_to(u.global_position) < fd: fd = e.global_position.distance_to(u.global_position); far = e
		if far != null: u.global_position = far.global_position + Vector3(20, 1.5, 0)
		return
	var to: Vector3 = best.global_position + Vector3.UP * 1.2 - c.camera.global_position
	var ex := wrapf(atan2(-to.x, -to.z) - c.view_yaw, -PI, PI) + sin(t * 2.3) * 0.07 + sin(t * 5.1) * 0.03; var ep: float = asin(clampf(to.normalized().y, -1, 1)) - c.view_pitch + sin(t * 3.1) * 0.05
	axis(JOY_AXIS_RIGHT_X, clampf(-ex * 2.2, -1, 1)); axis(JOY_AXIS_RIGHT_Y, clampf(-ep * 2.2, -1, 1)); axis(JOY_AXIS_LEFT_X, sin(t) * 0.6)
	var go := absf(ex) < 0.25; axis(JOY_AXIS_TRIGGER_RIGHT, 1.0 if go else 0.0); held_fire += 1 if go else 0
func axis(a: int, v: float) -> void:
	var e := InputEventJoypadMotion.new(); e.axis = a; e.axis_value = v; e.device = 0; Input.parse_input_event(e)
func button(b: int, down: bool) -> void:
	var e := InputEventJoypadButton.new(); e.button_index = b; e.pressed = down; e.device = 0; Input.parse_input_event(e)
func _physics_process(delta: float) -> void:
	var m = main.match_node
	if m == null or m.controller == null or not m.is_player_alive(): return
	t += delta; n.ticks += 1; var c = m.controller; var u = m.player
	if "--no-assist" in OS.get_cmdline_user_args(): c.assist.strength = 0.0
	if c.using_pad: n.pad += 1
	if c.assist.target != null: n.held += 1
	if c._is_enemy(c.aim_target): n.enemy += 1
	if u.sprinting: n.sprint += 1
	if "--sloppy" in OS.get_cmdline_user_args(): _sloppy(m, delta); return
	if t < 2.0:
		axis(JOY_AXIS_LEFT_Y, -1.0)
		if t > 0.5 and not clicked: clicked = true; button(JOY_BUTTON_LEFT_STICK, true)
		elif t > 0.65: button(JOY_BUTTON_LEFT_STICK, false)
		return
	var best = null; var bd := INF
	for e in m.units:
		if is_instance_valid(e) and e.alive and e.team != u.team:
			var d: float = e.global_position.distance_to(u.global_position)
			if d < bd: bd = d; best = e
	if best == null: return
	var to: Vector3 = best.global_position + Vector3.UP * 1.2 - c.camera.global_position
	var e := wrapf(atan2(-to.x, -to.z) - c.view_yaw, -PI, PI); var p: float = asin(clampf(to.normalized().y, -1, 1)) - c.view_pitch
	axis(JOY_AXIS_RIGHT_X, clampf(-e * 3.0, -1, 1)); axis(JOY_AXIS_RIGHT_Y, clampf(-p * 3.0, -1, 1))
	axis(JOY_AXIS_TRIGGER_LEFT, 1.0 if bd < 60.0 and fmod(t, 3.0) > 1.0 else 0.0); axis(JOY_AXIS_TRIGGER_RIGHT, 1.0 if c.assist.target != null else 0.0)
	axis(JOY_AXIS_LEFT_Y, -1.0 if bd > 25.0 else 0.0); axis(JOY_AXIS_LEFT_X, sin(t) * 0.8)
