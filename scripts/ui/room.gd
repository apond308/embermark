extends "res://scripts/ui/screen.gd"
## The room before and between online battles. The host sets the terms; everyone picks a side. Leaving this page leaves the room.
const Instant := preload("res://scripts/ui/instant.gd")
const Picker := preload("res://scripts/ui/race_picker.gd")
var _pic: Instant.MapPicture
var _name: Label
var _facts: Label
var _tiles := {}
var _forces: Array = []
var _picker: Picker
var _edit := 0
var _skill: HBoxContainer
var _heroes: HBoxContainer
var _bars := {}
var _sides: Array = []
var _start: Button
var _status: Label
var _code: Label
var _listing: Button
var _swap: Button
var _quiet := false            # controls are being set to match the room, not by a hand

func build() -> void:
	add_child(TableBg.new(Vector4(0.33, -0.06, 1.06, 1.06), 0.6, 5.0))
	var v := page("Game room", ""); var h := Kit.hbox(20); h.size_flags_vertical = SIZE_EXPAND_FILL; v.add_child(h); var host: bool = Net.is_host
	var list := Kit.vbox(5); list.custom_minimum_size.x = 280; h.add_child(list)
	for m in Data.MAPS:
		var b := Instant.MapTile.new(); b.def = m; b.custom_minimum_size = Vector2(280, 43); b.toggle_mode = true; b.disabled = not host; Kit.wire(b); b.pressed.connect(_pick.bind(m.id)); list.add_child(b); _tiles[m.id] = b
	var mid := Kit.vbox(12); mid.size_flags_horizontal = SIZE_EXPAND_FILL; h.add_child(mid)
	var cp := PanelContainer.new(); mid.add_child(cp); var ch := Kit.hbox(16); cp.add_child(ch)
	var cv := Kit.vbox(0); cv.size_flags_horizontal = SIZE_EXPAND_FILL; ch.add_child(cv); cv.add_child(Kit.label("Game code", 15, Kit.MUTED)); _code = Kit.label("", 44, Kit.HOT, "num"); cv.add_child(_code)
	var cb := Kit.vbox(6); cb.alignment = BoxContainer.ALIGNMENT_CENTER; ch.add_child(cb); cb.add_child(Kit.button("Copy code", func(): DisplayServer.clipboard_set(Net.code)))
	_listing = Kit.button("", func(): Net.set_listed(not Net.listed)); _listing.visible = host; cb.add_child(_listing)
	_pic = Instant.MapPicture.new(); _pic.size_flags_vertical = SIZE_EXPAND_FILL; _pic.custom_minimum_size = Vector2(380, 110); mid.add_child(_pic)
	_name = Kit.label("", 23, Kit.CHALK, "title"); mid.add_child(_name); _facts = Kit.label("", 14, Kit.MUTED); _facts.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; mid.add_child(_facts)
	var pp := PanelContainer.new(); mid.add_child(pp); var pv := Kit.vbox(8); pp.add_child(pv); var both := Kit.hbox(14); pv.add_child(both)
	for t in 2: var s := Side.new(); s.team = t; s.custom_minimum_size.y = 148; s.size_flags_horizontal = SIZE_EXPAND_FILL; both.add_child(s); _sides.append(s)
	_swap = Kit.button("Change side", func(): Net.set_team(1 - int(Net.people[Net.me].team))); pv.add_child(_swap)
	var right := PanelContainer.new(); right.custom_minimum_size.x = 360; h.add_child(right); var o := Kit.vbox(8); right.add_child(o)
	o.add_child(_cap("Armies")); var fr := Kit.hbox(8); o.add_child(fr)
	for side in 2:
		var b := Instant.ArmyTile.new(); b.custom_minimum_size = Vector2(0, 112); b.size_flags_horizontal = SIZE_EXPAND_FILL; b.toggle_mode = true; b.disabled = not host; Kit.wire(b); b.pressed.connect(func(): _edit = side; _refresh()); fr.add_child(b); _forces.append(b)
	_picker = Picker.new(); _picker.fill(6, Net.terms.f0, 46); o.add_child(_picker); _picker.picked.connect(_choose); _picker.visible = host
	o.add_child(_cap("Bot skill")); _skill = Kit.segmented(Instant.DIFF.map(func(d): return d[0]), int(Net.terms.difficulty), func(i): _term("difficulty", i)); o.add_child(_skill)
	_bar(o, "Bots per side", "bots", 0, 20, 1); _bar(o, "Reinforcements", "tickets", 50, 400, 25)
	var hr := Kit.hbox(8); o.add_child(hr); var hl := Kit.label("Heroes", 16); hl.size_flags_horizontal = SIZE_EXPAND_FILL; hr.add_child(hl)
	_heroes = Kit.segmented(["Off", "On"], 1 if Net.terms.heroes else 0, func(i): _term("heroes", i == 1)); _heroes.custom_minimum_size.x = 150; hr.add_child(_heroes)
	for seg in [_skill, _heroes]: for b in seg.get_children(): b.disabled = not host
	o.add_child(Kit.spacer()); _status = Kit.para("", 15, Kit.MUTED); o.add_child(_status)
	_start = Kit.button("Start battle", func(): Bus.ui_sound.emit("deploy"); Net.begin(), true); _start.custom_minimum_size.y = 56; _start.visible = host; o.add_child(_start)
	Net.changed.connect(_refresh); _refresh()
	var first := _start if host else _swap
	(func(): if first.is_inside_tree(): first.grab_focus()).call_deferred()

func _cap(t: String) -> Label: return Kit.label(t, 17, Kit.BRASS, "bold")
func _bar(o: Control, nm: String, key: String, lo: float, hi: float, st: float) -> void:
	var h := Kit.hbox(10); o.add_child(h); var l := Kit.label(nm, 16); l.custom_minimum_size.x = 134; h.add_child(l); var out := Kit.label("", 18, Kit.CHALK, "num"); out.custom_minimum_size.x = 34; out.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var s := Kit.slider(lo, hi, st, Net.terms[key], func(x): _term(key, int(x))); s.custom_minimum_size.x = 120; s.editable = Net.is_host; h.add_child(s); h.add_child(out); _bars[key] = [s, out]

func _term(key: String, x: Variant) -> void: if not _quiet: Net.set_terms({key: x})

func _pick(id: String) -> void:
	var t := {"map": id}; var native: String = Data.native_of(id)
	if native != "" and Net.terms.f0 != native: t.f0 = native; if Net.terms.f1 == native: t.f1 = Net.terms.f0       # the natives defend their world
	Net.set_terms(t)

func _choose(f: String) -> void:
	var key := "f%d" % _edit; var other := "f%d" % (1 - _edit); var t := {key: f}
	if Net.terms[other] == f: t[other] = Net.terms[key]
	Net.set_terms(t)

func _refresh() -> void:
	if not Net.online: return
	_quiet = true; var t: Dictionary = Net.terms; var md := Data.map_def(t.map)
	_code.text = Net.code; _listing.text = "Shown in the list" if Net.listed else "Hidden, code only"
	for k in _tiles: _tiles[k].set_pressed_no_signal(k == t.map)
	if _pic.id != t.map: _pic.set_map(t.map)
	_name.text = md.get("name", t.map); _facts.text = str(md.get("blurb", ""))
	var mine: int = Net.people[Net.me].team if Net.people.has(Net.me) else 0
	for i in 2:
		_forces[i].faction = t["f%d" % i]; _forces[i].mine = i == mine; _forces[i].other = "Bots" if Net.count(i) == 0 else "Other side"; _forces[i].set_pressed_no_signal(i == _edit and Net.is_host); _forces[i].queue_redraw()
		_sides[i].queue_redraw()
	_picker.set_current(t["f%d" % _edit])
	for i in _skill.get_child_count(): _skill.get_child(i).set_pressed_no_signal(i == int(t.difficulty))
	for i in 2: _heroes.get_child(i).set_pressed_no_signal((i == 1) == bool(t.heroes))
	for k in _bars: _bars[k][0].set_value_no_signal(t[k]); _bars[k][1].text = str(int(t[k]))
	_start.disabled = Net.playing; _swap.disabled = Net.playing
	if Net.is_host: _status.text = Net.note if Net.note != "" else ("Friends can join with the code, now or during the battle" if Net.people.size() == 1 else "%d people are here" % Net.people.size())
	else: _status.text = "The battle is under way" if Net.playing else "Waiting for the host to start"
	_quiet = false

class Side extends Control:
	const K := preload("res://scripts/ui/ui_kit.gd")
	var team := 0
	func _draw() -> void:
		if not Net.online: return
		var f: Dictionary = Data.FACTIONS[Net.terms["f%d" % team]]; K.text(self, Vector2(2, 17), f.name, 18, f.accent, "title"); draw_line(Vector2(0, 26), Vector2(size.x, 26), K.EDGE, 1.5); var y := 47.0
		for id in Net.people:
			if Net.people[id].team != team: continue
			var me: bool = id == Net.me; K.text(self, Vector2(4, y), Net.people[id].name + (" (host)" if id == 1 else ""), 16, K.HOT if me else K.CHALK, "bold" if me else "body"); y += 22
		if y < 50.0: K.text(self, Vector2(4, y), "Bots only", 15, K.FAINT)
