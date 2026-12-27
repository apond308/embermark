extends "res://scripts/ui/screen.gd"
## Title: the war table. Menu tiles on the steel side, the smouldering map on the other.
const Worlds := preload("res://scripts/ui/worlds.gd")

func build() -> void:
	back_to = ""
	add_child(TableBg.new(Vector4(0.37, 0.07, 1.06, 0.95)))
	var w := Worlds.new(); w.interactive = false; w.show_names = false; w.mouse_filter = MOUSE_FILTER_IGNORE; add_child(w)
	w.anchor_left = 0.42; w.anchor_right = 1.0; w.anchor_top = 0.10; w.anchor_bottom = 0.92; w.modulate.a = 0.95
	var f := ["concord", "concord", "syndicate", "choir", "", "tidebound"]; var i := 0
	for id in Worlds.POS: w.owners[id] = f[(i * 5 + 1) % 6]; i += 1
	var v := Kit.vbox(9); add_child(v); v.anchor_top = 0.0; v.anchor_bottom = 1.0; v.offset_left = 62; v.offset_right = 420; v.offset_top = 78; v.offset_bottom = -36
	var logo := Mark.new(); logo.custom_minimum_size = Vector2(400, 150); v.add_child(logo)
	v.add_child(Kit.label("Four peoples. Twelve worlds. One last fire.", 17, Kit.MUTED)); v.add_child(Kit.spacer(18))
	var first := _item(v, "Instant Action", "One battle, your rules", func(): go("instant")); _item(v, "Campaign", "Take the twelve worlds, turn by turn", func(): go("campaign"))
	_item(v, "Codex", "Every soldier, hero and vehicle", func(): go("codex")); _item(v, "Settings", "Sound, aim, picture", func(): go("settings")); _item(v, "Quit", "", func(): go("quit"))
	first.grab_focus.call_deferred()

func _item(v: Control, t: String, sub: String, cb: Callable) -> Button:
	var b := MenuTile.new(); b.title = t; b.sub = sub; b.custom_minimum_size = Vector2(340, 62 if sub != "" else 46); Kit.wire(b); b.pressed.connect(cb); v.add_child(b); return b

class MenuTile extends Button:
	const K := preload("res://scripts/ui/ui_kit.gd")
	var title := ""; var sub := ""; var _h := 0.0; var _t := 0.0
	func _init() -> void:
		for s in ["normal", "hover", "pressed", "focus", "disabled"]: add_theme_stylebox_override(s, StyleBoxEmpty.new())
	func _process(d: float) -> void:
		var on := is_hovered() or has_focus(); _h = move_toward(_h, 1.0 if on else 0.0, d * 7.0); _t += d
		if _h > 0.0 or on: queue_redraw()
	func _draw() -> void:
		var r := Rect2(Vector2(_h * 12.0, 0), size - Vector2(14, 5)); var p := K.cut_rect(r, 9)
		draw_colored_polygon(K.cut_rect(Rect2(r.position + Vector2(3, 5), r.size), 9), Color(0, 0, 0, 0.45))
		draw_colored_polygon(p, K.TILE.lerp(Color("2f3436"), _h)); K.outline(self, p, K.EDGE.lerp(K.EMBER, _h), 1.5)
		# the fuse: burns along the lower lip when the tile is live
		var y := r.end.y - 2.0; draw_line(Vector2(r.position.x + 9, y), Vector2(r.end.x - 9, y), K.EDGE, 3.0)
		if _h > 0.01:
			var x := lerpf(r.position.x + 9, r.end.x - 9, _h); draw_line(Vector2(r.position.x + 9, y), Vector2(x, y), K.EMBER, 3.0); draw_circle(Vector2(x, y), 4.0 + sin(_t * 14.0), K.HOT)
		if sub != "": K.text(self, r.position + Vector2(20, 28), title, 22, K.CHALK, "title"); K.text(self, r.position + Vector2(20, 47), sub, 14, K.MUTED.lerp(K.CHALK, _h))
		else: K.text(self, r.position + Vector2(20, 27), title, 20, K.CHALK, "title")

class Mark extends Control:
	const K := preload("res://scripts/ui/ui_kit.gd")
	var _t := 0.0
	func _process(d: float) -> void: _t += d; queue_redraw()
	func _draw() -> void:
		# a branding-iron ring: a struck arc with one live coal
		var c := Vector2(40, 38); draw_arc(c, 34, PI * 0.72, PI * 2.28, 40, K.BRASS, 7, true); draw_arc(c, 23, PI * 0.95, PI * 2.05, 30, K.COAL, 4, true)
		var fl := 0.8 + 0.2 * sin(_t * 3.3) * sin(_t * 5.1 + 2.0)
		draw_circle(c + Vector2(0, 27), 15, Color(K.EMBER, 0.22 * fl)); draw_colored_polygon(K.ngon(c + Vector2(0, 27), 9.0, 5, -PI / 2 + 0.2), K.EMBER.lerp(K.HOT, fl)) 
		var f: Font = K.font("title")
		draw_string(f, Vector2(0, 139), "Embermark", HORIZONTAL_ALIGNMENT_LEFT, -1, 62, Color(0, 0, 0, 0.6)); draw_string(f, Vector2(-1, 136), "Embermark", HORIZONTAL_ALIGNMENT_LEFT, -1, 62, K.CHALK)
