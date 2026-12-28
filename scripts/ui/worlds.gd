extends Control
## The twelve worlds laid out on the table: pins, thread routes and faction tokens. Used by the title and the campaign.
signal picked(id: String)
const Kit := preload("res://scripts/ui/ui_kit.gd")
const POS := {
	"sunken_orchard": Vector2(0.11, 0.24), "windmill_steppe": Vector2(0.15, 0.55), "kiteharbour": Vector2(0.27, 0.80), "choral_canyon": Vector2(0.33, 0.17),
	"tidal_foundry": Vector2(0.35, 0.49), "lantern_deep": Vector2(0.49, 0.72), "archive_ring": Vector2(0.52, 0.34), "mirror_flats": Vector2(0.63, 0.14),
	"fungal_reach": Vector2(0.68, 0.84), "frostworks": Vector2(0.83, 0.25), "slag_terraces": Vector2(0.72, 0.52), "emberfall": Vector2(0.89, 0.65)}
const LINKS := [["sunken_orchard", "windmill_steppe"], ["sunken_orchard", "choral_canyon"], ["windmill_steppe", "kiteharbour"], ["windmill_steppe", "tidal_foundry"], ["choral_canyon", "tidal_foundry"],
	["choral_canyon", "mirror_flats"], ["tidal_foundry", "archive_ring"], ["tidal_foundry", "lantern_deep"], ["kiteharbour", "lantern_deep"], ["lantern_deep", "fungal_reach"], ["archive_ring", "mirror_flats"],
	["archive_ring", "slag_terraces"], ["lantern_deep", "slag_terraces"], ["mirror_flats", "frostworks"], ["frostworks", "slag_terraces"], ["slag_terraces", "emberfall"], ["fungal_reach", "emberfall"], ["frostworks", "emberfall"]]
var owners := {}       # map id -> faction id or ""
var targets: Array = []  # ids that can be picked
var threatened := ""   # id under attack
var friends: Array = []  # races on the player's side
var selected := ""
var interactive := true
var show_names := true
var _hover := ""
var _t := 0.0

static func neighbours(id: String) -> Array:
	var r := []
	for l in LINKS:
		if l[0] == id: r.append(l[1])
		elif l[1] == id: r.append(l[0])
	return r

func _process(d: float) -> void: _t += d; queue_redraw()
func at(id: String) -> Vector2: return POS[id] * size
func _col(id: String) -> Color:
	var f: String = owners.get(id, ""); return Kit.NEUTRAL if f == "" else Kit.mark(f)

func _gui_input(e: InputEvent) -> void:
	if not interactive: return
	if e is InputEventMouse:
		var h := ""
		for id in POS:
			if at(id).distance_to(e.position) < 34.0: h = id
		if h != _hover: _hover = h; mouse_default_cursor_shape = CURSOR_POINTING_HAND if h != "" else CURSOR_ARROW; if h != "": Bus.ui_sound.emit("hover")
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and _hover != "": selected = _hover; Bus.ui_sound.emit("click"); picked.emit(_hover)

func _draw() -> void:
	for l in LINKS:
		var a := at(l[0]); var b := at(l[1]); var ca := _col(l[0]); var cb := _col(l[1])
		var front: bool = owners.get(l[0], "") != owners.get(l[1], "") and owners.get(l[0], "") != "" and owners.get(l[1], "") != ""
		var pts := PackedVector2Array()
		for i in 13: var t := i / 12.0; pts.append(a.lerp(b, t) + Vector2(0, sin(t * PI) * 7.0))
		var sh := pts.duplicate()
		for i in sh.size(): sh[i] += Vector2(2, 4)
		draw_polyline(sh, Color(0, 0, 0, 0.35), 2.5, true)
		draw_polyline(pts, Color("8d99a1") if not front else Kit.EMBER.lerp(Kit.COAL, 0.5 + 0.5 * sin(_t * 3.0)), 2.2 if not front else 3.0, true)
	for id in POS:
		var c := at(id); var col := _col(id); var live: bool = id in targets; var r := 19.0 + (3.0 if id == _hover and interactive else 0.0)
		if id == threatened: draw_arc(c, 31 + sin(_t * 5) * 3, 0, TAU, 40, Kit.COAL.lerp(Kit.HOT, 0.5 + 0.5 * sin(_t * 5)), 4, true)
		elif live and interactive: draw_arc(c, 29, _t * 0.6, _t * 0.6 + TAU * 0.8, 40, Color(Kit.CHALK, 0.9), 2.5, true)
		if owners.get(id, "") in friends: draw_arc(c, 25, 0, TAU, 40, Color(Kit.CHALK, 0.55), 1.5, true)
		if id == selected: draw_arc(c, 35, 0, TAU, 48, Kit.CHALK, 2, true)
		draw_circle(c + Vector2(3, 6), r, Color(0, 0, 0, 0.45))
		draw_colored_polygon(Kit.ngon(c + Vector2(0, 3), r, 10, 0.2), col.darkened(0.75)); draw_colored_polygon(Kit.ngon(c, r, 10, 0.2), col.darkened(0.55))
		Kit.outline(self, Kit.ngon(c, r - 3.5, 10, 0.2), col, 2.0)
		var f: String = owners.get(id, "")
		if f != "": Kit.emblem(self, f, c, 10, col.lightened(0.15), col.darkened(0.65))
		else: draw_circle(c, 4, col)
		if show_names: _tag(id, c + Vector2(0, r + 21))

func _tag(id: String, p: Vector2) -> void:
	var nm: String = Data.map_def(id).name; var w := Kit.font("bold").get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	draw_colored_polygon(Kit.cut_rect(Rect2(p + Vector2(-w / 2 - 8, -13), Vector2(w + 16, 20)), 4), Color(Kit.TABLE, 0.82)); Kit.text(self, p + Vector2(0, 2), nm, 14, Kit.CHALK, "bold", 1)
