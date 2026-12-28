extends RefCounted
## Builds the InputMap in code (keyboard, mouse, gamepad). Call ensure() once at startup; safe to call again.

const DEADZONE := 0.18

## action -> list of bindings. k:<Key> physical key, m:<MouseButton>, j:<JoyButton>, a:[JoyAxis, sign]
static func _bindings() -> Dictionary:
	return {
		"move_forward": [["k", KEY_W], ["k", KEY_UP], ["a", JOY_AXIS_LEFT_Y, -1.0]],
		"move_back": [["k", KEY_S], ["k", KEY_DOWN], ["a", JOY_AXIS_LEFT_Y, 1.0]],
		"move_left": [["k", KEY_A], ["k", KEY_LEFT], ["a", JOY_AXIS_LEFT_X, -1.0]],
		"move_right": [["k", KEY_D], ["k", KEY_RIGHT], ["a", JOY_AXIS_LEFT_X, 1.0]],
		"look_up": [["a", JOY_AXIS_RIGHT_Y, -1.0]],
		"look_down": [["a", JOY_AXIS_RIGHT_Y, 1.0]],
		"look_left": [["a", JOY_AXIS_RIGHT_X, -1.0]],
		"look_right": [["a", JOY_AXIS_RIGHT_X, 1.0]],
		"jump": [["k", KEY_SPACE], ["j", JOY_BUTTON_A]],
		"crouch": [["k", KEY_C], ["k", KEY_CTRL], ["j", JOY_BUTTON_B]],
		"sprint": [["k", KEY_SHIFT], ["j", JOY_BUTTON_LEFT_STICK]],
		"fire": [["m", MOUSE_BUTTON_LEFT], ["a", JOY_AXIS_TRIGGER_RIGHT, 1.0]],
		"aim": [["m", MOUSE_BUTTON_RIGHT], ["a", JOY_AXIS_TRIGGER_LEFT, 1.0]],
		"reload": [["k", KEY_R], ["j", JOY_BUTTON_X]],
		"grenade": [["k", KEY_G], ["j", JOY_BUTTON_RIGHT_SHOULDER]],
		"ability": [["k", KEY_F], ["j", JOY_BUTTON_LEFT_SHOULDER]],
		"use": [["k", KEY_E], ["j", JOY_BUTTON_Y]],
		"weapon_1": [["k", KEY_1]],
		"weapon_2": [["k", KEY_2]],
		"weapon_next": [["m", MOUSE_BUTTON_WHEEL_DOWN], ["j", JOY_BUTTON_DPAD_RIGHT]],
		"weapon_prev": [["m", MOUSE_BUTTON_WHEEL_UP], ["j", JOY_BUTTON_DPAD_LEFT]],
		"toggle_view": [["k", KEY_V], ["j", JOY_BUTTON_RIGHT_STICK]],
		"scoreboard": [["k", KEY_TAB], ["j", JOY_BUTTON_BACK]],
		"map": [["k", KEY_M], ["j", JOY_BUTTON_DPAD_UP]],
		"pause": [["k", KEY_ESCAPE], ["j", JOY_BUTTON_START]],
	}

static func ensure() -> void:
	# the engine leaves the pad's face buttons out of its menu actions, so without this nothing can be pressed or closed
	for q in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:
		var je := _event(["j", q[1]])
		if not InputMap.action_has_event(q[0], je): InputMap.action_add_event(q[0], je)
	var b := _bindings()
	for action: String in b:
		if InputMap.has_action(action): continue
		InputMap.add_action(action, DEADZONE)
		for e: Array in b[action]:
			InputMap.action_add_event(action, _event(e))

static func _event(e: Array) -> InputEvent:
	var kind: String = e[0]
	if kind == "k":
		var k := InputEventKey.new(); k.physical_keycode = e[1]; return k
	if kind == "m":
		var m := InputEventMouseButton.new(); m.button_index = e[1]; return m
	if kind == "j":
		var j := InputEventJoypadButton.new(); j.button_index = e[1]; j.device = -1; return j
	var a := InputEventJoypadMotion.new(); a.axis = e[1]; a.axis_value = e[2]; a.device = -1
	return a
