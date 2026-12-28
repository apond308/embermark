extends RefCounted
## Shared look of the Embermark interface: a steel field table in a cold bunker. Gunmetal plates, slate survey sheets, steel pins,
## off-white lettering, and one hot colour (ember) reserved for whatever is live, selected or urgent.
## Faction base colours are all muted slates, so the UI identifies armies by their `accent` (same as match.marker_color).

const TABLE := Color("0e1215")
const PLANK := Color("1a2025")
const TILE := Color("232a30")
const TILE_HI := Color("303a42")
const EDGE := Color("46525b")
const CHALK := Color("e6eaec")
const MUTED := Color("9aa6ae")
const FAINT := Color("5f6b73")
const BRASS := Color("8b9ba6")
const EMBER := Color("e8692e")
const HOT := Color("ffc9a0")
const COAL := Color("a8361c")
const NEUTRAL := Color("aeb4b8")

## Set by hud.gd when a match starts so results.gd knows which side was ours. {cfg, player_name, kills, deaths, captures, score}
static var last_match := {}
static var _fonts := {}
static var _theme: Theme

static func font(kind := "body") -> Font:
	if _fonts.has(kind): return _fonts[kind]
	var f := SystemFont.new()
	match kind:
		"title": f.font_names = PackedStringArray(["Rockwell", "Roboto Slab", "Clarendon", "Georgia", "serif"]); f.font_weight = 700
		"num": f.font_names = PackedStringArray(["Avenir Next Condensed", "Roboto Condensed", "Arial Narrow", "sans-serif"]); f.font_weight = 700
		"bold": f.font_names = PackedStringArray(["Avenir Next", "Segoe UI", "Noto Sans", "sans-serif"]); f.font_weight = 700
		_: f.font_names = PackedStringArray(["Avenir Next", "Segoe UI", "Noto Sans", "sans-serif"]); f.font_weight = 500
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	f.generate_mipmaps = true
	_fonts[kind] = f
	return f

## Hand-cut wooden tile: chamfered corners and a thick lower lip.
static func tile(bg: Color, edge := EDGE, lip := 3, pad := 12, cut := 7) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg; s.border_color = edge
	s.set_border_width_all(1); s.border_width_bottom = lip
	s.set_corner_radius_all(cut); s.corner_detail = 1
	s.content_margin_left = pad; s.content_margin_right = pad
	s.content_margin_top = pad * 0.6; s.content_margin_bottom = pad * 0.6 + lip * 0.5
	return s

static func theme() -> Theme:
	if _theme: return _theme
	var t := Theme.new(); _theme = t
	t.default_font = font(); t.default_font_size = 16
	t.set_color("font_color", "Label", CHALK)
	for c in ["Button", "OptionButton"]:
		t.set_stylebox("normal", c, tile(TILE)); t.set_stylebox("hover", c, tile(TILE_HI, BRASS))
		t.set_stylebox("pressed", c, tile(Color("33312f"), EMBER, 1)); t.set_stylebox("hover_pressed", c, tile(Color("3d3a37"), EMBER, 1))
		t.set_stylebox("disabled", c, tile(Color("171c20"), Color("2a3238")))
		var fo := tile(Color.TRANSPARENT, HOT, 2); fo.draw_center = false; fo.set_border_width_all(2); t.set_stylebox("focus", c, fo)
		t.set_color("font_color", c, CHALK); t.set_color("font_hover_color", c, Color.WHITE); t.set_color("font_pressed_color", c, Color.WHITE)
		t.set_color("font_hover_pressed_color", c, Color.WHITE); t.set_color("font_focus_color", c, CHALK); t.set_color("font_disabled_color", c, FAINT)
		t.set_font("font", c, font("bold")); t.set_font_size("font_size", c, 16)
	var pn := tile(Color(TABLE, 0.93), EDGE, 3, 18, 10); pn.content_margin_top = 15; t.set_stylebox("panel", "PanelContainer", pn)
	t.set_stylebox("panel", "PopupMenu", tile(PLANK, BRASS, 2, 8)); t.set_color("font_color", "PopupMenu", CHALK); t.set_color("font_hover_color", "PopupMenu", HOT)
	t.set_stylebox("hover", "PopupMenu", tile(TILE_HI, TILE_HI, 0, 4, 3))
	var gr := StyleBoxFlat.new(); gr.bg_color = Color("0a0d0f"); gr.border_color = EDGE; gr.set_border_width_all(1); gr.content_margin_top = 4; gr.content_margin_bottom = 4; gr.set_corner_radius_all(3); gr.corner_detail = 1
	var ga := gr.duplicate(); ga.bg_color = EMBER; ga.border_color = COAL
	t.set_stylebox("slider", "HSlider", gr); t.set_stylebox("grabber_area", "HSlider", ga); t.set_stylebox("grabber_area_highlight", "HSlider", ga)
	var pin := pin_texture(BRASS, 22); var pin_h := pin_texture(HOT, 24)
	t.set_icon("grabber", "HSlider", pin); t.set_icon("grabber_highlight", "HSlider", pin_h); t.set_icon("grabber_disabled", "HSlider", pin)
	for c in ["VScrollBar", "HScrollBar"]:
		var tr := StyleBoxFlat.new(); tr.bg_color = Color(0, 0, 0, 0.35); tr.content_margin_left = 4; tr.content_margin_right = 4; tr.content_margin_top = 4; tr.content_margin_bottom = 4
		var g := StyleBoxFlat.new(); g.bg_color = EDGE; g.set_corner_radius_all(3)
		var gh := g.duplicate(); gh.bg_color = BRASS
		t.set_stylebox("scroll", c, tr); t.set_stylebox("grabber", c, g); t.set_stylebox("grabber_highlight", c, gh); t.set_stylebox("grabber_pressed", c, gh)
	return t

static func pin_texture(col: Color, px: int) -> ImageTexture:
	var im := Image.create(px, px, false, Image.FORMAT_RGBA8); var c := Vector2(px, px) * 0.5
	for y in px:
		for x in px:
			var p := Vector2(x + 0.5, y + 0.5); var d := p.distance_to(c) / (px * 0.5)
			var hl := clampf(1.0 - p.distance_to(c * 0.72) / (px * 0.42), 0, 1)
			im.set_pixel(x, y, Color(col.darkened(0.5).lerp(col.lightened(0.35), 0.35 + hl * 0.65), clampf((1.0 - d) * px * 0.5, 0, 1)))
	return ImageTexture.create_from_image(im)

# ---- control factories ----
static func label(text: String, size := 16, col := CHALK, kind := "body") -> Label:
	var l := Label.new(); l.text = text
	l.add_theme_font_override("font", font(kind)); l.add_theme_font_size_override("font_size", size); l.add_theme_color_override("font_color", col)
	return l

static func para(text: String, size := 15, col := MUTED) -> Label:
	var l := label(text, size, col); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; return l

static func button(text: String, cb: Callable, big := false) -> Button:
	var b := Button.new(); b.text = text; b.focus_mode = Control.FOCUS_ALL
	if big:
		b.add_theme_font_override("font", font("title")); b.add_theme_font_size_override("font_size", 22)
		b.add_theme_stylebox_override("normal", tile(Color("8a3517"), Color("c4592a"), 4, 20, 9)); b.add_theme_stylebox_override("hover", tile(Color("a5431d"), HOT, 4, 20, 9))
		b.add_theme_stylebox_override("pressed", tile(Color("6b2a13"), EMBER, 1, 20, 9)); b.add_theme_color_override("font_pressed_color", HOT)
		b.add_theme_stylebox_override("disabled", tile(Color("1b2024"), Color("333c43"), 4, 20, 9))
		for st in ["normal", "hover", "pressed", "disabled"]: b.get_theme_stylebox(st).content_margin_top += 7
	wire(b); b.pressed.connect(cb)
	return b

## Adds hover/click sounds to any button.
static func wire(b: BaseButton, click := "click") -> void:
	b.mouse_entered.connect(func(): if not b.disabled: _ui(b, "hover"))
	b.focus_entered.connect(func(): if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT): _ui(b, "hover"))
	b.pressed.connect(func(): _ui(b, click))

static func _ui(n: Node, id: String) -> void:
	if n.is_inside_tree():
		var bus := n.get_tree().root.get_node_or_null("Bus")
		if bus: bus.ui_sound.emit(id)

static func vbox(sep := 8) -> VBoxContainer:
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", sep); return v
static func hbox(sep := 8) -> HBoxContainer:
	var v := HBoxContainer.new(); v.add_theme_constant_override("separation", sep); return v
static func spacer(h := 0.0) -> Control:
	var c := Control.new(); c.custom_minimum_size = Vector2(h, h); c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if h == 0.0: c.size_flags_horizontal = Control.SIZE_EXPAND_FILL; c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return c

## A row of mutually exclusive tiles. cb(index)
static func segmented(names: Array, selected: int, cb: Callable) -> HBoxContainer:
	var h := hbox(4); var grp := ButtonGroup.new()
	for i in names.size():
		var b := Button.new(); b.text = names[i]; b.toggle_mode = true; b.button_group = grp; b.button_pressed = i == selected
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL; wire(b); b.pressed.connect(cb.bind(i)); h.add_child(b)
	return h

static func slider(lo: float, hi: float, step: float, value: float, cb: Callable) -> HSlider:
	var s := HSlider.new(); s.min_value = lo; s.max_value = hi; s.step = step; s.value = value
	s.custom_minimum_size = Vector2(180, 26); s.size_flags_horizontal = Control.SIZE_EXPAND_FILL; s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.value_changed.connect(cb)
	return s

static func full(c: Control) -> Control:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); return c

# ---- data helpers ----
static func mark(faction: String) -> Color:
	var f: Dictionary = Engine.get_main_loop().root.get_node("Data").FACTIONS.get(faction, {}); return f.get("accent", NEUTRAL)
static func data(n: Node) -> Node: return n.get_node("/root/Data")

## Reads a property from any object or dictionary without failing when it is missing.
static func g(o: Variant, k: String, d: Variant = null) -> Variant:
	if o == null: return d
	if o is Dictionary: return o.get(k, d)
	if not is_instance_valid(o): return d
	var v: Variant = o.get(k)
	return d if v == null else v

static func pretty(id: String) -> String: return id.replace("_", " ").capitalize()

const ABILITY := {
	"medkit": ["Field Kit", "Drops a kit that heals nearby allies."], "ammo_crate": ["Ammo Crate", "Drops a crate that refills nearby allies."],
	"repair_turret": ["Sentry", "Places a small gun that watches for you."], "shield_wall": ["Bulwark", "Raises a wall that stops fire."],
	"cloak": ["Veil", "Fades you from sight until you fire."], "dash": ["Dash", "A burst of speed in any direction."],
	"hover": ["Lift", "Carries you over walls and lines."], "shockwave": ["Shockwave", "Throws back everyone close by."],
	"mine": ["Mine", "Waits for a hull or a careless foot."], "scan": ["Survey", "Marks enemies around you for your side."],
	"heal_pulse": ["Mending Pulse", "Heals every ally near you at once."], "drag_hook": ["Drag Hook", "Hauls a distant enemy to your feet."]}
const ROLES := {"assault": "Assault", "breacher": "Breacher", "marksman": "Marksman", "support": "Support", "special": "Specialist", "hero": "Hero"}
const ROLE_HINT := {"assault": "All-round rifle work", "breacher": "Breaks vehicles", "marksman": "Long sight lines", "support": "Repairs and sentries", "special": "Faction speciality", "hero": "One life. Make it count"}

# ---- drawing helpers, usable on any CanvasItem inside _draw ----
static func text(ci: CanvasItem, pos: Vector2, s: String, size: int, col: Color, kind := "body", align := 0, outline := 0) -> float:
	var f := font(kind); var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var p := pos - Vector2(w * 0.5 * align, 0)
	if outline > 0: ci.draw_string_outline(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline, Color(0.02, 0.03, 0.04, 0.8 * col.a))
	ci.draw_string(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
	return w

static func ngon(c: Vector2, r: float, n: int, rot := 0.0, squash := 1.0) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in n: var a := rot + TAU * i / n; p.append(c + Vector2(cos(a), sin(a) * squash) * r)
	return p

## Rectangle with chamfered corners.
static func cut_rect(r: Rect2, cut: float) -> PackedVector2Array:
	var a := r.position; var b := r.end
	return PackedVector2Array([Vector2(a.x + cut, a.y), Vector2(b.x - cut, a.y), Vector2(b.x, a.y + cut), Vector2(b.x, b.y - cut), Vector2(b.x - cut, b.y), Vector2(a.x + cut, b.y), Vector2(a.x, b.y - cut), Vector2(a.x, a.y + cut)])

static func outline(ci: CanvasItem, pts: PackedVector2Array, col: Color, w := 1.5) -> void:
	var q := pts.duplicate(); q.append(pts[0]); ci.draw_polyline(q, col, w, true)

static func plate(ci: CanvasItem, r: Rect2, bg := Color(TABLE, 0.72), edge := Color(EDGE, 0.8), cut := 7.0) -> void:
	if r.size.x <= cut * 2.0 or r.size.y <= cut * 2.0: return # not laid out yet
	var p := cut_rect(r, cut); ci.draw_colored_polygon(p, bg); outline(ci, p, edge, 1.0)
	ci.draw_line(Vector2(r.position.x + cut, r.end.y - 1), Vector2(r.end.x - cut, r.end.y - 1), edge, 2.0)

## Faction marks.
static func emblem(ci: CanvasItem, faction: String, c: Vector2, r: float, col: Color, hole := TABLE) -> void:
	match faction:
		"concord":
			var p := PackedVector2Array()
			for i in 15: var t := i / 14.0; p.append(c + Vector2(sin(t * PI) * 0.62, -1.0 + 2.0 * t) * r)
			for i in range(1, 14): var t := i / 14.0; p.append(c + Vector2(-sin(t * PI) * 0.62, 1.0 - 2.0 * t) * r)
			ci.draw_colored_polygon(p, col)
			ci.draw_line(c + Vector2(0, -0.7) * r, c + Vector2(0, 1.0) * r, hole, maxf(1.0, r * 0.13), true)
			for s: float in [-1.0, 1.0]:
				for y: float in [-0.2, 0.25]: ci.draw_line(c + Vector2(0, y + 0.2) * r, c + Vector2(s * 0.38, y - 0.1) * r, hole, maxf(1.0, r * 0.1), true)
		"syndicate":
			var o := cut_rect(Rect2(c - Vector2(r, r) * 0.86, Vector2(r, r) * 1.72), r * 0.45); ci.draw_colored_polygon(o, col)
			for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]: ci.draw_circle(c + s * r * 0.47, r * 0.15, hole)
			ci.draw_line(c + Vector2(-0.12, -0.5) * r, c + Vector2(-0.12, 0.5) * r, hole, r * 0.2); ci.draw_line(c + Vector2(-0.12, -0.05) * r, c + Vector2(0.5, -0.05) * r, hole, r * 0.2)
		"choir":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-0.08, -1.05) * r, c + Vector2(-0.08, 0.95) * r, c + Vector2(-0.72, 0.1) * r]), col)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0.1, -0.7) * r, c + Vector2(0.72, -0.05) * r, c + Vector2(0.1, 1.05) * r]), col.lightened(0.25))
		"tidebound": # a sun with nine rays
			ci.draw_circle(c, r * 0.5, col); ci.draw_circle(c, r * 0.26, hole)
			for i in 9: var a := TAU * i / 9 - PI / 2; ci.draw_line(c + Vector2.from_angle(a) * r * 0.62, c + Vector2.from_angle(a) * r, col, maxf(1.2, r * 0.15), true)
		"mycel": # cap and stem
			var p := PackedVector2Array()
			for i in 13: var a := PI + PI * i / 12; p.append(c + Vector2(cos(a), sin(a) * 0.95 + 0.1) * r)
			ci.draw_colored_polygon(p, col); ci.draw_line(c + Vector2(0, 0.1) * r, c + Vector2(0, 0.95) * r, col, r * 0.42)
			for q: Vector2 in [Vector2(-0.45, -0.25), Vector2(0.05, -0.5), Vector2(0.5, -0.2)]: ci.draw_circle(c + q * r, r * 0.13, hole)
		"kiln": # flame in a pot
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-0.8, 0.05) * r, c + Vector2(0.8, 0.05) * r, c + Vector2(0.5, 0.95) * r, c + Vector2(-0.5, 0.95) * r]), col)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0.05, -1.0) * r, c + Vector2(0.42, -0.35) * r, c + Vector2(0.25, -0.08) * r, c + Vector2(-0.3, -0.08) * r, c + Vector2(-0.4, -0.4) * r]), col.lightened(0.2)); ci.draw_line(c + Vector2(-0.35, 0.45) * r, c + Vector2(0.35, 0.45) * r, hole, r * 0.16)
		"aumer": # kite with a tail
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0.15, -1.0) * r, c + Vector2(0.75, -0.35) * r, c + Vector2(0.0, 0.5) * r, c + Vector2(-0.5, -0.4) * r]), col); ci.draw_line(c + Vector2(0.15, -0.95) * r, c + Vector2(0, 0.45) * r, hole, maxf(1.0, r * 0.1), true); ci.draw_line(c + Vector2(-0.45, -0.4) * r, c + Vector2(0.7, -0.35) * r, hole, maxf(1.0, r * 0.1), true)
			ci.draw_polyline(PackedVector2Array([c + Vector2(0, 0.5) * r, c + Vector2(-0.25, 0.68) * r, c + Vector2(0.0, 0.82) * r, c + Vector2(-0.3, 1.0) * r]), col, maxf(1.2, r * 0.12), true)
		"tarrow": # horns
			for s: float in [-1.0, 1.0]: ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0.1 * s, 0.35) * r, c + Vector2(0.62 * s, 0.1) * r, c + Vector2(0.7 * s, -0.95) * r, c + Vector2(1.0 * s, -0.1) * r, c + Vector2(0.72 * s, 0.5) * r, c + Vector2(0.1 * s, 0.75) * r]), col)
			ci.draw_circle(c + Vector2(0, 0.55) * r, r * 0.34, col)
		"nhar": # an ear and its echoes
			ci.draw_circle(c + Vector2(-0.6, 0.55) * r, r * 0.26, col)
			for i in 3: ci.draw_arc(c + Vector2(-0.6, 0.55) * r, r * (0.6 + 0.42 * i), -PI / 2, 0.0, 16, col, maxf(1.4, r * 0.17), true)
		"curate": # an open book
			for s: float in [-1.0, 1.0]:
				ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0.06 * s, -0.45) * r, c + Vector2(0.95 * s, -0.7) * r, c + Vector2(0.95 * s, 0.5) * r, c + Vector2(0.06 * s, 0.8) * r]), col)
				for y: float in [-0.25, 0.08]: ci.draw_line(c + Vector2(0.25 * s, y) * r, c + Vector2(0.78 * s, y - 0.15) * r, hole, maxf(1.0, r * 0.1), true)
		"thulen": # an ice crystal
			for i in 3: var d := Vector2.from_angle(PI * i / 3 + PI / 2); ci.draw_line(c - d * r, c + d * r, col, maxf(1.4, r * 0.18), true)
			for i in 6:
				var d := Vector2.from_angle(TAU * i / 6 + PI / 2)
				for s: float in [-1.0, 1.0]: ci.draw_line(c + d * r * 0.55, c + d * r * 0.55 + d.rotated(s * 0.8) * r * 0.36, col, maxf(1.2, r * 0.13), true)
		"vask": # a slit eye
			var p := PackedVector2Array()
			for i in 13: var t := i / 12.0; p.append(c + Vector2(-1.0 + 2.0 * t, -sin(t * PI) * 0.68) * r)
			for i in range(1, 12): var t := i / 12.0; p.append(c + Vector2(1.0 - 2.0 * t, sin(t * PI) * 0.68) * r)
			ci.draw_colored_polygon(p, col); ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -0.62) * r, c + Vector2(0.2, 0) * r, c + Vector2(0, 0.62) * r, c + Vector2(-0.2, 0) * r]), hole)
		_:
			outline(ci, ngon(c, r * 0.8, 6), col, maxf(1.2, r * 0.18))

static func role_icon(ci: CanvasItem, role: String, c: Vector2, r: float, col: Color) -> void:
	var w := maxf(1.5, r * 0.2)
	match role:
		"assault": # three advancing chevrons
			for i in 3: var x := (-0.65 + i * 0.5) * r; ci.draw_polyline(PackedVector2Array([c + Vector2(x, -r * 0.65), c + Vector2(x + r * 0.42, 0), c + Vector2(x, r * 0.65)]), col, w, true)
		"breacher": # cracked block
			outline(ci, cut_rect(Rect2(c - Vector2(r, r) * 0.7, Vector2(r, r) * 1.4), r * 0.2), col, w)
			ci.draw_polyline(PackedVector2Array([c + Vector2(0.1, -0.7) * r, c + Vector2(-0.2, -0.15) * r, c + Vector2(0.2, 0.1) * r, c + Vector2(-0.1, 0.7) * r]), col, w, true)
		"marksman": # sighting pin
			ci.draw_line(c + Vector2(0, -0.95) * r, c + Vector2(0, -0.2) * r, col, w, true); ci.draw_line(c + Vector2(-0.85, 0.75) * r, c + Vector2(-0.12, 0.05) * r, col, w, true); ci.draw_line(c + Vector2(0.85, 0.75) * r, c + Vector2(0.12, 0.05) * r, col, w, true); ci.draw_circle(c, r * 0.18, col)
		"support": # wrench-knot
			ci.draw_arc(c + Vector2(-0.35, -0.35) * r, r * 0.4, -0.2, PI * 1.7, 14, col, w, true); ci.draw_line(c + Vector2(-0.05, -0.05) * r, c + Vector2(0.75, 0.75) * r, col, w * 1.4, true)
		"special": # four-point spark
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -1) * r, c + Vector2(0.2, -0.2) * r, c + Vector2(1, 0) * r, c + Vector2(0.2, 0.2) * r, c + Vector2(0, 1) * r, c + Vector2(-0.2, 0.2) * r, c + Vector2(-1, 0) * r, c + Vector2(-0.2, -0.2) * r]), col)
		"hero": # flame
			var p := PackedVector2Array([Vector2(0.05, -1.0), Vector2(0.35, -0.45), Vector2(0.62, 0.0), Vector2(0.6, 0.5), Vector2(0.3, 0.88), Vector2(0, 0.95), Vector2(-0.35, 0.86), Vector2(-0.62, 0.48), Vector2(-0.58, 0.05), Vector2(-0.32, -0.2), Vector2(-0.22, 0.1), Vector2(-0.12, -0.5)])
			for i in p.size(): p[i] = c + p[i] * r
			ci.draw_colored_polygon(p, col)
		"scout": ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -0.9) * r, c + Vector2(0.55, 0.7) * r, c + Vector2(0, 0.35) * r, c + Vector2(-0.55, 0.7) * r]), col)
		"heavy": ci.draw_colored_polygon(cut_rect(Rect2(c + Vector2(-0.8, -0.35) * r, Vector2(1.6, 1.05) * r), r * 0.25), col); ci.draw_line(c + Vector2(0, -0.3) * r, c + Vector2(0, -1.0) * r, col, w * 1.3)
		"flyer": ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -0.8) * r, c + Vector2(1, 0.35) * r, c + Vector2(0.22, 0.25) * r, c + Vector2(0, 0.8) * r, c + Vector2(-0.22, 0.25) * r, c + Vector2(-1, 0.35) * r]), col)

static func ability_icon(ci: CanvasItem, id: String, c: Vector2, r: float, col: Color) -> void:
	var w := maxf(1.5, r * 0.18)
	match id:
		"medkit", "heal_pulse":
			ci.draw_line(c + Vector2(0, -0.6) * r, c + Vector2(0, 0.6) * r, col, w * 1.6); ci.draw_line(c + Vector2(-0.6, 0) * r, c + Vector2(0.6, 0) * r, col, w * 1.6)
			if id == "heal_pulse": ci.draw_arc(c, r * 0.9, 0, TAU, 24, col, w * 0.7, true)
		"ammo_crate":
			for i in 3: ci.draw_line(c + Vector2(-0.5 + i * 0.5, 0.6) * r, c + Vector2(-0.5 + i * 0.5, -0.55) * r, col, w * 1.4)
			ci.draw_line(c + Vector2(-0.8, 0.75) * r, c + Vector2(0.8, 0.75) * r, col, w)
		"repair_turret":
			ci.draw_line(c + Vector2(-0.2, -0.3) * r, c + Vector2(0.9, -0.5) * r, col, w * 1.3); ci.draw_circle(c + Vector2(-0.2, -0.25) * r, r * 0.35, col)
			for x: float in [-0.7, 0.3]: ci.draw_line(c + Vector2(-0.2, 0) * r, c + Vector2(x, 0.85) * r, col, w)
		"shield_wall": outline(ci, cut_rect(Rect2(c + Vector2(-0.75, -0.65) * r, Vector2(1.5, 1.3) * r), r * 0.3), col, w); ci.draw_line(c + Vector2(0, -0.6) * r, c + Vector2(0, 0.6) * r, col, w)
		"cloak":
			for i in 5: var a := TAU * i / 5.0; ci.draw_arc(c, r * 0.75, a, a + 0.75, 6, Color(col, 0.35 + 0.15 * i), w, true)
			ci.draw_circle(c, r * 0.2, col)
		"dash":
			for i in 3: ci.draw_line(c + Vector2(-0.8 + i * 0.15, -0.45 + i * 0.45) * r, c + Vector2(0.4 + i * 0.2, -0.45 + i * 0.45) * r, col, w)
		"hover":
			for s: float in [-1.0, 1.0]: ci.draw_polyline(PackedVector2Array([c + Vector2(0, 0.6) * r, c + Vector2(s * 0.8, 0.0) * r, c + Vector2(s * 0.45, -0.7) * r]), col, w, true)
			ci.draw_line(c + Vector2(0, 0.6) * r, c + Vector2(0, -0.4) * r, col, w)
		"shockwave":
			for i in 3: ci.draw_arc(c + Vector2(0, 0.55) * r, r * (0.35 + 0.33 * i), -PI * 0.85, -PI * 0.15, 12, col, w, true)
		"mine":
			ci.draw_circle(c, r * 0.42, col)
			for i in 6: var a := TAU * i / 6; ci.draw_line(c + Vector2.from_angle(a) * r * 0.4, c + Vector2.from_angle(a) * r * 0.85, col, w)
		"scan":
			ci.draw_arc(c, r * 0.8, 0, TAU, 24, col, w * 0.7, true); ci.draw_arc(c, r * 0.45, 0, TAU, 18, col, w * 0.7, true); ci.draw_line(c, c + Vector2(0.55, -0.55) * r, col, w)
		"drag_hook":
			ci.draw_line(c + Vector2(0, -0.9) * r, c + Vector2(0, 0.35) * r, col, w); ci.draw_arc(c + Vector2(-0.3, 0.35) * r, r * 0.3, 0, PI, 10, col, w, true); ci.draw_arc(c + Vector2(0.3, 0.35) * r, r * 0.3, 0, PI, 10, col, w, true)
		_: ci.draw_circle(c, r * 0.5, col)
