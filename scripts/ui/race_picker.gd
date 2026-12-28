extends GridContainer
## Twelve race badges. picked(race) fires on a click.
signal picked(f: String)
const Kit := preload("res://scripts/ui/ui_kit.gd")
var current := ""
var _b := {}
func fill(cols: int, now: String, side := 52.0) -> void:
	columns = cols; add_theme_constant_override("h_separation", 5); add_theme_constant_override("v_separation", 5); current = now
	for f in Data.FACTIONS:
		var b := Badge.new(); b.faction = f; b.toggle_mode = true; b.button_pressed = f == now; b.custom_minimum_size = Vector2(side, side); b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.tooltip_text = "%s, of %s" % [Data.FACTIONS[f].name, Data.map_def(Data.FACTIONS[f].world).name]; Kit.wire(b); b.pressed.connect(func(): set_current(f); picked.emit(f)); add_child(b); _b[f] = b
func set_current(f: String) -> void:
	current = f
	for k in _b: _b[k].button_pressed = k == f
class Badge extends Button:
	const K := preload("res://scripts/ui/ui_kit.gd")
	var faction := ""
	func _draw() -> void:
		var f: Dictionary = K.data(self).FACTIONS[faction]; var c := size / 2 - Vector2(0, 1); var r := minf(size.x, size.y) * 0.36
		draw_circle(c, r, f.dark); draw_arc(c, r, 0, TAU, 36, f.accent if button_pressed else f.accent.darkened(0.35), 2.0, true); K.emblem(self, faction, c, r * 0.64, f.accent, f.dark)
