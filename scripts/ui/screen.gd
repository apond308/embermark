extends Control
## Base of every menu screen. Emits navigate(screen, payload); main.gd switches. Call setup(payload) before add_child if there is one.
signal navigate(screen: String, payload: Dictionary)
const Kit := preload("res://scripts/ui/ui_kit.gd")
const TableBg := preload("res://scripts/ui/table_bg.gd")
var payload := {}
var back_to := "title"

func setup(p: Dictionary) -> void: payload = p

func _init() -> void:
	theme = Kit.theme(); set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	build()

func build() -> void: pass

func go(screen: String, p := {}) -> void: navigate.emit(screen, p)

func _unhandled_input(e: InputEvent) -> void:
	if back_to != "" and e.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled(); Bus.ui_sound.emit("back"); go(back_to)

## Standard page: margin, header (title + note + back) and a body container which is returned.
func page(title: String, note := "") -> VBoxContainer:
	var m := MarginContainer.new(); Kit.full(m)
	for s in ["left", "right"]: m.add_theme_constant_override("margin_" + s, 44)
	m.add_theme_constant_override("margin_top", 26); m.add_theme_constant_override("margin_bottom", 26)
	add_child(m)
	var v := Kit.vbox(16); m.add_child(v)
	var h := Kit.hbox(18); v.add_child(h)
	if back_to != "":
		var b := Kit.button("Back", func(): Bus.ui_sound.emit("back"); go(back_to)); b.size_flags_vertical = Control.SIZE_SHRINK_CENTER; h.add_child(b)
	h.add_child(Kit.label(title, 38, Kit.CHALK, "title"))
	if note != "":
		var n := Kit.label(note, 16, Kit.MUTED); n.size_flags_vertical = Control.SIZE_SHRINK_END; n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; h.add_child(n)
	return v
