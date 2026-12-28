extends "res://scripts/ui/screen.gd"
## Shown while a match is built. setup(cfg); optional progress(0..1, text).
const Previews := preload("res://scripts/ui/previews.gd")
const TIPS := ["Holding more than half the posts drains enemy reinforcements.", "Crouch while sprinting to roll out of a sight line.", "Breachers hurt vehicles most. Everyone else should find cover.", "Support soldiers repair hulls as well as people.", "Two soldiers take a post faster than one, up to four times as fast.", "An enemy standing in the ring freezes a capture. Clear them first.", "Aim still and crouched for the tightest shots.", "Empty vehicles belong to whoever climbs in."]
var _bar: Fuse
var _what: Label
func build() -> void:
	back_to = ""; add_child(TableBg.new(Vector4(-0.1, 0.16, 1.1, 0.80), 0.8, 3.0)); var id: String = payload.get("map", ""); var m := Data.map_def(id)
	var pic := Previews.view(id)
	if pic: var t := TextureRect.new(); t.texture = pic; t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED; Kit.full(t); t.modulate = Color(0.6, 0.62, 0.64); add_child(t)
	var p := PanelContainer.new(); add_child(p); p.anchor_top = 1.0; p.anchor_bottom = 1.0; p.anchor_right = 1.0; p.offset_left = 44; p.offset_right = -44; p.offset_top = -224; p.offset_bottom = -36; p.grow_vertical = GROW_DIRECTION_BEGIN; var v := Kit.vbox(6); p.add_child(v)
	v.add_child(Kit.label(m.get("name", Kit.pretty(id)), 36, Kit.CHALK, "title")); v.add_child(Kit.para(m.get("blurb", ""), 17, Kit.CHALK)); var f: Array = payload.get("factions", [])
	if f.size() == 2: v.add_child(Kit.label("%s against %s" % [Data.FACTIONS[f[0]].name, Data.FACTIONS[f[1]].name], 16, Kit.BRASS, "bold"))
	_bar = Fuse.new(); _bar.custom_minimum_size.y = 16; v.add_child(_bar); _what = Kit.label(TIPS.pick_random(), 15, Kit.MUTED); v.add_child(_what)
func progress(x: float, _text := "") -> void: _bar.v = x; _bar.queue_redraw()
class Fuse extends Control:
	const K := preload("res://scripts/ui/ui_kit.gd")
	var v := 0.0; var _s := 0.0
	func _process(d: float) -> void: v = maxf(v, minf(v + d * 0.12, 0.9)); _s = lerpf(_s, v, 1.0 - exp(-6.0 * d)); queue_redraw()
	func _draw() -> void: var y := size.y / 2; draw_line(Vector2(0, y), Vector2(size.x, y), K.EDGE, 3); draw_line(Vector2(0, y), Vector2(size.x * _s, y), K.COAL, 3); draw_circle(Vector2(size.x * _s, y), 9, Color(K.EMBER, 0.3)); draw_circle(Vector2(size.x * _s, y), 5, K.HOT)
