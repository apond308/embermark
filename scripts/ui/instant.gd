extends "res://scripts/ui/screen.gd"
## Instant action: pick a world, two armies, a side and the terms of the fight.
const Previews := preload("res://scripts/ui/previews.gd")
const Campaign := preload("res://scripts/ui/campaign_state.gd")
static var last := {"map": "windmill_steppe", "era": 0, "f0": "tarrow", "f1": "vask", "own_pick": false, "team": 0, "bots": 16, "tickets": 150, "difficulty": 1, "heroes": true}
const Picker := preload("res://scripts/ui/race_picker.gd")
const DIFF := [["Kindling", 0.2], ["Burning", 0.5], ["Furnace", 0.8], ["White heat", 1.0]]
var _pic: MapPicture
var _name: Label
var _blurb: Label
var _facts: Label
var _tiles := {}
var _forces: HBoxContainer
var _picker: Picker
var _trait: Label
var _edit := 0          # army the badges change

func build() -> void:
	add_child(TableBg.new(Vector4(0.33, -0.06, 1.06, 1.06), 0.6, 5.0))
	var v := page("Instant Action", "Choose the ground, then the terms")
	var h := Kit.hbox(20); h.size_flags_vertical = SIZE_EXPAND_FILL; v.add_child(h)
	var list := Kit.vbox(5); list.custom_minimum_size.x = 292; h.add_child(list)
	for m in Data.MAPS:
		var b := MapTile.new(); b.def = m; b.custom_minimum_size = Vector2(292, 43); b.toggle_mode = true; Kit.wire(b); b.pressed.connect(_pick.bind(m.id)); list.add_child(b); _tiles[m.id] = b
	var mid := Kit.vbox(12); mid.size_flags_horizontal = SIZE_EXPAND_FILL; h.add_child(mid)
	_pic = MapPicture.new(); _pic.size_flags_vertical = SIZE_EXPAND_FILL; _pic.custom_minimum_size = Vector2(400, 200); mid.add_child(_pic)
	var info := PanelContainer.new(); mid.add_child(info); var iv := Kit.vbox(3); info.add_child(iv)
	_name = Kit.label("", 25, Kit.CHALK, "title"); iv.add_child(_name); _blurb = Kit.para("", 16, Kit.CHALK); _blurb.custom_minimum_size.y = 46; iv.add_child(_blurb); _facts = Kit.label("", 14, Kit.MUTED); iv.add_child(_facts)
	var right := PanelContainer.new(); right.custom_minimum_size.x = 372; h.add_child(right); var o := Kit.vbox(8); right.add_child(o)
	o.add_child(_cap("Armies")); _forces = Kit.hbox(8); o.add_child(_forces)
	_picker = Picker.new(); _picker.fill(6, last["f%d" % _edit], 46); o.add_child(_picker); _picker.picked.connect(_choose); _trait = Kit.para("", 14, Kit.CHALK); _trait.custom_minimum_size.y = 40; o.add_child(_trait); _draw_forces()
	o.add_child(_cap("Your side")); o.add_child(Kit.segmented(["Left army", "Right army", "Watch"], [0, 1, -1].find(last.team), func(i): last.team = [0, 1, -1][i]; _draw_forces()))
	o.add_child(_cap("Enemy skill")); o.add_child(Kit.segmented(DIFF.map(func(d): return d[0]), last.difficulty, func(i): last.difficulty = i))
	_step(o, "Soldiers per side", "bots", 4, 24, 2); _step(o, "Tickets per side", "tickets", 50, 400, 25)
	var hr := Kit.hbox(8); o.add_child(hr); var hl := Kit.label("Heroes", 16); hl.size_flags_horizontal = SIZE_EXPAND_FILL; hr.add_child(hl); var hs := Kit.segmented(["Off", "On"], 1 if last.heroes else 0, func(i): last.heroes = i == 1); hs.custom_minimum_size.x = 150; hs.size_flags_horizontal = SIZE_SHRINK_END; hr.add_child(hs)
	o.add_child(Kit.spacer()); var b := Kit.button("Start battle", _start, true); b.custom_minimum_size.y = 56; o.add_child(b); b.grab_focus.call_deferred()
	_pick(last.map)

func _cap(t: String) -> Label: return Kit.label(t, 17, Kit.BRASS, "bold")
func _step(o: Control, nm: String, key: String, lo: float, hi: float, st: float) -> void:
	var h := Kit.hbox(10); o.add_child(h); var l := Kit.label(nm, 16); l.custom_minimum_size.x = 134; h.add_child(l)
	var out := Kit.label(str(int(last[key])), 18, Kit.CHALK, "num"); out.custom_minimum_size.x = 34; out.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var s := Kit.slider(lo, hi, st, last[key], func(x): last[key] = int(x); out.text = str(int(x))); s.custom_minimum_size.x = 120; h.add_child(s); h.add_child(out)

func _draw_forces() -> void:
	for c in _forces.get_children(): c.queue_free()
	for side in 2:
		var key := "f%d" % side; var b := ArmyTile.new(); b.faction = last[key]; b.mine = last.team == side; b.custom_minimum_size = Vector2(0, 112); b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.toggle_mode = true; b.button_pressed = side == _edit; b.tooltip_text = "Click, then choose a race below"; Kit.wire(b); b.pressed.connect(func(): _edit = side; _draw_forces()); _forces.add_child(b)
	var f: Dictionary = Data.FACTIONS[last["f%d" % _edit]]; _picker.set_current(last["f%d" % _edit]); _trait.text = "%s: %s" % [f.trait, f.trait_text]
func _choose(f: String) -> void:
	var key := "f%d" % _edit; var other := "f%d" % (1 - _edit)
	if last[other] == f: last[other] = last[key]
	last[key] = f; last.own_pick = true; _draw_forces()

func _pick(id: String) -> void:
	var native: String = Data.native_of(id)
	if native != "" and not last.own_pick and last.f0 != native: # you play the natives until you choose otherwise
		if last.f1 == native: last.f1 = last.f0
		last.f0 = native; _draw_forces()
	last.map = id; var m := Data.map_def(id)
	for k in _tiles: _tiles[k].button_pressed = k == id
	_name.text = m.name; _blurb.text = m.blurb; _pic.set_map(id)
	_facts.text = "Planet %s.  Home of %s.  %s" % [m.planet, Data.FACTIONS[native].name if native != "" else "no one", "Ground vehicles and flyers" if m.flyers else ("Ground vehicles, no flyers" if m.vehicles else "On foot only")]

func _start() -> void:
	Campaign.set_live(false); Bus.ui_sound.emit("deploy")
	go("match", {"map": last.map, "factions": [last.f0, last.f1], "player_team": last.team, "bots_per_team": last.bots, "tickets": last.tickets, "difficulty": DIFF[last.difficulty][1], "heroes": last.heroes, "mode": "conquest"})

class MapTile extends Button:
	const K := preload("res://scripts/ui/ui_kit.gd")
	var def := {}
	func _draw() -> void:
		var x := 14.0; var col := Color.WHITE if button_pressed else K.CHALK
		K.text(self, Vector2(x, 19), def.name, 16, col, "bold"); K.text(self, Vector2(x, 34), def.planet, 12, K.MUTED)
		x = size.x - 20
		if def.flyers: K.role_icon(self, "flyer", Vector2(x, 21), 8, K.MUTED); x -= 24
		if def.vehicles: K.role_icon(self, "heavy", Vector2(x, 21), 8, K.MUTED)

class ArmyTile extends Button:
	const K := preload("res://scripts/ui/ui_kit.gd")
	var faction := ""; var mine := false; var other := "Computer"
	func _draw() -> void:
		var f: Dictionary = K.data(self).FACTIONS[faction]; var c := Vector2(size.x / 2, 42)
		draw_circle(c, 29, f.dark); draw_arc(c, 29, 0, TAU, 40, f.accent.darkened(0.15), 2.5, true); K.emblem(self, faction, c, 19, f.accent, f.dark)
		K.text(self, Vector2(size.x / 2, 90), f.name, 15, K.CHALK, "bold", 1); K.text(self, Vector2(size.x / 2, 107), "Yours" if mine else other, 13, K.EMBER if mine else K.MUTED, "body", 1)

## Shows the rendered picture of a map in a hand-made frame, or an inked sketch until there is one.
class MapPicture extends Control:
	const K := preload("res://scripts/ui/ui_kit.gd")
	const P := preload("res://scripts/ui/previews.gd")
	var id := ""; var tex: Texture2D
	func _init() -> void: clip_contents = true
	func set_map(i: String) -> void: id = i; tex = P.view(i); queue_redraw()
	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size); draw_rect(r, Color("0a0d0f")); var inner := r.grow(-7)
		if tex:
			var ts := tex.get_size(); var s := maxf(inner.size.x / ts.x, inner.size.y / ts.y); var want := inner.size / s
			draw_texture_rect_region(tex, inner, Rect2((ts - want) / 2, want))
		else: _sketch(inner)
		draw_rect(r.grow(-3), K.PLANK, false, 8); draw_rect(r.grow(-7), K.BRASS.darkened(0.2), false, 1.5)
		for p: Vector2 in [Vector2(9, 9), Vector2(size.x - 9, 9), Vector2(9, size.y - 9), size - Vector2(9, 9)]: draw_circle(p + Vector2(1, 2), 5, Color(0, 0, 0, 0.5)); draw_circle(p, 4.5, K.BRASS); draw_circle(p - Vector2(1.2, 1.2), 1.6, K.HOT)
	func _sketch(r: Rect2) -> void:
		draw_rect(r, Color("59646c")); var n := FastNoiseLite.new(); n.seed = hash(id); n.frequency = 0.006
		for k in 9:
			var pts := PackedVector2Array(); var base := r.position.y + r.size.y * (0.28 + k * 0.085)
			for i in 41: var x := r.position.x + r.size.x * i / 40.0; pts.append(Vector2(x, base + n.get_noise_2d(x * (1.0 + k * 0.1), k * 90.0) * 90.0 * (1.0 - k * 0.07)))
			var fill := pts.duplicate(); fill.append(r.end); fill.append(Vector2(r.position.x, r.end.y))
			for i in fill.size(): fill[i].y = minf(fill[i].y, r.end.y)
			if Geometry2D.triangulate_polygon(fill).size() > 0: draw_colored_polygon(fill, Color("59646c").lerp(Color("14191d"), (k + 1) / 9.0))
			draw_polyline(pts, Color("0d1114"), 1.5, true)
		if r.size.x > 390: K.text(self, Vector2(r.get_center().x, r.end.y - 16), "Sketch only. A true picture appears once you have fought here.", 14, K.MUTED, "body", 1)
