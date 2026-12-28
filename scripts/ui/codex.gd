extends "res://scripts/ui/screen.gd"
## Turntable catalogue of every soldier, hero and vehicle.
const Picker := preload("res://scripts/ui/race_picker.gd")
const View := preload("res://scripts/ui/model_view.gd")
var _fac := "concord"
var _id := "con_warden"
var _view: View
var _list: VBoxContainer
var _info: VBoxContainer
var _tale: Label

func build() -> void:
	add_child(TableBg.new(Vector4(0.27, 0.12, 0.70, 0.97), 0.55, 8.0, Vector2(0.48, 0.45)))
	if payload.has("id"): _id = payload.id; _fac = (Data.VEHICLES[_id] if Data.VEHICLES.has(_id) else Data.unit_def(_id)).faction
	var v := page("Codex", "Drag to turn")
	var pk := Picker.new(); pk.fill(12, _fac, 50); v.add_child(pk); pk.picked.connect(func(f): _fac = f; _id = Data.FACTIONS[f].classes[0]; _fill_list(); _show()); _tale = Kit.para("", 15, Kit.CHALK); _tale.custom_minimum_size.y = 42; v.add_child(_tale)
	var h := Kit.hbox(18); h.size_flags_vertical = SIZE_EXPAND_FILL; v.add_child(h)
	var sc := ScrollContainer.new(); sc.custom_minimum_size.x = 268; sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; h.add_child(sc); _list = Kit.vbox(4); _list.size_flags_horizontal = SIZE_EXPAND_FILL; sc.add_child(_list)
	var mid := Kit.vbox(8); mid.size_flags_horizontal = SIZE_EXPAND_FILL; h.add_child(mid)
	_view = View.new(); _view.size_flags_vertical = SIZE_EXPAND_FILL; mid.add_child(_view)
	var acts := Kit.hbox(6); acts.alignment = BoxContainer.ALIGNMENT_CENTER; mid.add_child(acts); acts.name = "Acts"
	for a in [["Walk", "walk"], ["Fire", "fire"], ["Reload", "reload"], ["Throw", "throw"], ["Ability", "ability"]]:
		var b := Kit.button(a[0], func(): pass)
		if a[1] == "walk": b.toggle_mode = true; b.toggled.connect(func(on): _view.set_walk(on))
		else: b.pressed.connect(func(): _view.act(a[1]))
		acts.add_child(b)
	var p := PanelContainer.new(); p.custom_minimum_size.x = 344; p.size_flags_vertical = SIZE_SHRINK_BEGIN; h.add_child(p); _info = Kit.vbox(7); p.add_child(_info)
	_fill_list(); _show()

func _fill_list() -> void:
	for c in _list.get_children(): c.queue_free()
	var f: Dictionary = Data.FACTIONS[_fac]; var grp := ButtonGroup.new()
	_tale.text = "%s, of %s.  %s  %s: %s" % [f.name, Data.map_def(f.world).name, f.blurb, f.trait, f.trait_text]
	for sec in [["Soldiers", f.classes], ["Heroes", f.heroes], ["Vehicles", f.vehicles.values()]]:
		_list.add_child(Kit.label(sec[0], 16, Kit.BRASS, "bold"))
		for id in sec[1]:
			var veh: bool = Data.VEHICLES.has(id); var d: Dictionary = Data.VEHICLES[id] if veh else Data.unit_def(id)
			var b := Row.new(); b.icon_id = d["class"] if veh else d.role; b.nm = d.name; b.toggle_mode = true; b.button_group = grp; b.button_pressed = id == _id; b.custom_minimum_size.y = 37; Kit.wire(b); b.pressed.connect(func(): _id = id; _show()); _list.add_child(b)

func _show() -> void:
	for c in _info.get_children(): c.queue_free()
	var veh: bool = Data.VEHICLES.has(_id); var acts: Node = _view.get_parent().get_node("Acts"); acts.modulate.a = 0.0 if veh else 1.0; acts.process_mode = PROCESS_MODE_DISABLED if veh else PROCESS_MODE_INHERIT
	if veh:
		var d: Dictionary = Data.VEHICLES[_id]; _view.show_vehicle(_id); _info.add_child(Kit.label(d.name, 27, Kit.CHALK, "title")); _info.add_child(Kit.label({"scout": "Fast scout", "heavy": "Heavy armour", "flyer": "Flyer"}[d["class"]], 16, Kit.EMBER, "bold"))
		_meter("Armour", d.hp, 1600); _meter("Top speed", d.speed, 48); _meter("Handling", d.turn, 2.8)
		_info.add_child(Kit.label("Crew", 16, Kit.BRASS, "bold")); _info.add_child(Kit.para("Driver" + (" and gunner" if d.seats > 1 else " only"), 15, Kit.CHALK)); _info.add_child(Kit.label("Guns", 16, Kit.BRASS, "bold"))
		for g in d.guns: _info.add_child(Kit.para(_gun(g), 15, Kit.CHALK))
		if d.gunner != "": _info.add_child(Kit.para("%s (gunner)" % _gun(d.gunner), 15, Kit.CHALK))
		return
	var u: Dictionary = Data.unit_def(_id); _view.show_unit(_id); var t := Kit.label(u.name, 27, Kit.CHALK, "title"); t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; _info.add_child(t)
	_info.add_child(Kit.label(Kit.ROLES[u.role], 16, Kit.EMBER, "bold")); _info.add_child(Kit.para(u.blurb, 16, Kit.CHALK)); _meter("Health", u.hp, 1050 if u.hero else 190); _meter("Speed", u.speed, 8)
	_info.add_child(Kit.label("Weapons", 16, Kit.BRASS, "bold"))
	for w in u.weapons: _info.add_child(Kit.para(_gun(w), 15, Kit.CHALK))
	_info.add_child(Kit.label(Kit.ABILITY[u.ability][0], 16, Kit.BRASS, "bold")); _info.add_child(Kit.para(Kit.ABILITY[u.ability][1] + " Ready every %d seconds." % int(u.cooldown), 15, Kit.CHALK))

func _gun(id: String) -> String:
	var w: Dictionary = Data.WEAPONS[id]; var dmg := int(maxf(w.damage * w.pellets, w.splash_damage)); return "%s: %d damage, %d m" % [w.name, dmg, int(w.range)]
func _meter(nm: String, val: float, top: float) -> void:
	var h := Kit.hbox(10); _info.add_child(h); var l := Kit.label(nm, 15, Kit.MUTED); l.custom_minimum_size.x = 82; h.add_child(l); var m := Meter.new(); m.v = clampf(val / top, 0, 1); m.size_flags_horizontal = SIZE_EXPAND_FILL; m.custom_minimum_size.y = 18; h.add_child(m)
	var n := Kit.label(str(snappedf(val, 0.1)).trim_suffix(".0"), 16, Kit.CHALK, "num"); n.custom_minimum_size.x = 42; n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; h.add_child(n)

class Meter extends Control:
	const K := preload("res://scripts/ui/ui_kit.gd")
	var v := 0.5
	func _draw() -> void:
		var y := size.y / 2; draw_line(Vector2(0, y), Vector2(size.x, y), K.EDGE.darkened(0.3), 4); draw_line(Vector2(0, y), Vector2(size.x * v, y), K.EMBER, 4); draw_circle(Vector2(size.x * v, y), 5, K.HOT)
class Row extends Button:
	const K := preload("res://scripts/ui/ui_kit.gd")
	var icon_id := ""; var nm := ""
	func _draw() -> void: var c := Color.WHITE if button_pressed else K.CHALK; K.role_icon(self, icon_id, Vector2(23, size.y / 2 - 1), 9, c); K.text(self, Vector2(44, size.y / 2 + 5), nm, 16, c, "bold")
