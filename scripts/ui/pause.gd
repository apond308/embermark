extends "res://scripts/ui/screen.gd"
## Pause sheet, opened by main.gd with setup(cfg). Emits navigate "resume", "restart", "title" or "campaign".
const Settings := preload("res://scripts/ui/settings.gd")
var _body: Control
func _init() -> void: super(); process_mode = PROCESS_MODE_ALWAYS
func build() -> void:
	back_to = ""; var dim := ColorRect.new(); dim.color = Color(0.02, 0.03, 0.035, 0.74); Kit.full(dim); add_child(dim); _main()
func _swap(c: Control) -> void:
	if _body: _body.queue_free()
	_body = CenterContainer.new(); Kit.full(_body); add_child(_body); _body.add_child(c)
func _main() -> void:
	var p := PanelContainer.new(); p.custom_minimum_size.x = 340; var v := Kit.vbox(9); p.add_child(v); v.add_child(Kit.label("Paused" if not Net.online else "Menu", 34, Kit.CHALK, "title")); var b := Kit.button("Resume", func(): go("resume"), true); v.add_child(b)
	v.add_child(Kit.button("Settings", _settings)); v.add_child(Kit.button("Controls", _controls))
	if Net.online: v.add_child(Kit.para("The battle goes on while this is open", 15))
	elif not payload.is_empty(): v.add_child(Kit.button("Restart battle", func(): go("restart")))
	if Net.online:
		if Net.is_host: v.add_child(Kit.button("End the battle for everyone", func(): Net.call_off(); go("room")))
		v.add_child(Kit.button("Close the game room" if Net.is_host else "Leave the game", func(): Net.close(); go("online")))
	else: v.add_child(Kit.button("Leave battle", func(): go("campaign" if payload.get("campaign", false) else "title")))
	_swap(p); b.grab_focus.call_deferred()
func _settings() -> void:
	var v := Kit.vbox(10); v.add_child(Settings.controls_panel(true)); v.add_child(Kit.button("Done", _main)); _swap(v)
func _controls() -> void:
	var p := PanelContainer.new(); var v := Kit.vbox(6); p.add_child(v); v.add_child(Kit.label("Controls", 26, Kit.CHALK, "title"))
	for c in Settings.CONTROLS: var h := Kit.hbox(12); var l := Kit.label(c[0], 16, Kit.HOT, "bold"); l.custom_minimum_size.x = 170; h.add_child(l); h.add_child(Kit.label(c[1], 16)); v.add_child(h)
	v.add_child(Kit.button("Done", _main)); _swap(p)
func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel") or (InputMap.has_action("pause") and e.is_action_pressed("pause")): get_viewport().set_input_as_handled(); go("resume")
