extends Node
## Plays a real battle with simulated controller input and reports what aim assist did.
## Run: tools/run.sh 50 res://tools/test_pad.tscn -- --auto=proving_ground --class=con_warden --bots=10 --quit=22
var main: Node
var t := 0.0
var n := {"ticks": 0, "pad": 0, "held": 0, "enemy": 0, "sprint": 0}
var clicked := false
var last_kills := 0
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS; main = load("res://main.tscn").instantiate(); add_child(main); tree_exiting.connect(func(): print("PAD ", n))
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
