extends "res://scripts/ui/screen.gd"
## Turn-based conquest of the twelve worlds.
const State := preload("res://scripts/ui/campaign_state.gd")
const Worlds := preload("res://scripts/ui/worlds.gd")
const Instant := preload("res://scripts/ui/instant.gd")
var s := {}
var _side: VBoxContainer
var _worlds: Worlds
var _pick_us := "concord"
var _pick_diff := 1

func build() -> void:
	s = State.read(); _layout()

func _layout() -> void:
	for c in get_children(): c.queue_free()
	add_child(TableBg.new(Vector4(-0.05, 0.10, 0.725, 1.06), 0.95, 1.0, Vector2(0.4, 0.5)))
	if s.is_empty(): _new_game(); return
	var us: Dictionary = Data.FACTIONS[s.us]; var them: Dictionary = Data.FACTIONS[s.them]
	var v := page("Campaign", "Turn %d.  %s against %s" % [int(s.turn), us.name, them.name])
	var h := Kit.hbox(20); h.size_flags_vertical = SIZE_EXPAND_FILL; v.add_child(h)
	_worlds = Worlds.new(); _worlds.size_flags_horizontal = SIZE_EXPAND_FILL; _worlds.size_flags_vertical = SIZE_EXPAND_FILL; _worlds.owners = s.owners; h.add_child(_worlds); _worlds.picked.connect(_on_pick)
	if s.phase == "defend": _worlds.threatened = s.target; _worlds.selected = s.target
	elif s.over == "": _worlds.targets = State.reachable(s, s.us); _worlds.selected = s.target
	var p := PanelContainer.new(); p.custom_minimum_size.x = 356; h.add_child(p); _side = Kit.vbox(8); p.add_child(_side); _fill()

func _new_game() -> void:
	var v := page("Campaign", "Twelve worlds, one war"); var p := PanelContainer.new(); p.size_flags_horizontal = SIZE_SHRINK_CENTER; p.size_flags_vertical = SIZE_SHRINK_CENTER | SIZE_EXPAND; v.add_child(p)
	var o := Kit.vbox(12); p.add_child(o); o.add_child(Kit.label("Who will you lead?", 26, Kit.CHALK, "title"))
	var g := Kit.hbox(10); o.add_child(g); var grp := ButtonGroup.new()
	for f in Data.FACTIONS:
		var b := Instant.ArmyTile.new(); b.faction = f; b.mine = f == _pick_us; b.other = ""; b.toggle_mode = true; b.button_group = grp; b.button_pressed = f == _pick_us; b.custom_minimum_size = Vector2(190, 122); Kit.wire(b)
		b.pressed.connect(func(): _pick_us = f; _layout()); g.add_child(b)
	var fd: Dictionary = Data.FACTIONS[_pick_us]; o.add_child(Kit.para("%s You will face the %s." % [fd.blurb, Data.FACTIONS[_foe(_pick_us)].name], 16, Kit.CHALK))
	o.add_child(Kit.label("Enemy skill", 17, Kit.BRASS, "bold")); o.add_child(Kit.segmented(Instant.DIFF.map(func(d): return d[0]), _pick_diff, func(i): _pick_diff = i))
	o.add_child(Kit.para("Strike one bordering world each turn. The enemy then strikes back. Worlds you hold send supply, which buys help for the next battle. Take every enemy world to win.", 15))
	var b2 := Kit.button("Begin the campaign", func(): s = State.fresh(_pick_us, _foe(_pick_us), Instant.DIFF[_pick_diff][1]); State.write(s); _layout(), true); o.add_child(b2); b2.grab_focus.call_deferred()

func _foe(f: String) -> String:
	for e in Data.ERAS.values():
		if f in e.factions: return e.factions[1 - e.factions.find(f)]
	return "syndicate"

func _on_pick(id: String) -> void:
	if s.over != "" or s.phase == "defend": _worlds.selected = s.target; return
	s.target = id if id in _worlds.targets else ""; _worlds.selected = id; _fill(id)

func _fill(look := "") -> void:
	for c in _side.get_children(): c.queue_free()
	var bar := Balance.new(); bar.s = s; bar.custom_minimum_size.y = 48; _side.add_child(bar)
	if s.over != "":
		_side.add_child(Kit.label("The war is won" if s.over == "won" else "The fire goes out", 27, Kit.HOT if s.over == "won" else Kit.COAL.lightened(0.3), "title"))
		_side.add_child(Kit.para("Battles won: %d. Battles lost: %d. Turns: %d." % [int(s.won), int(s.lost), int(s.turn)], 16, Kit.CHALK)); _logs(); _side.add_child(Kit.spacer())
		_side.add_child(Kit.button("Start a new campaign", _restart, true)); return
	if look == "": look = s.target
	if look == "":
		_side.add_child(Kit.label("Your move", 25, Kit.CHALK, "title")); _side.add_child(Kit.para("Pick a ringed world to strike.", 16, Kit.CHALK)); _logs(); _side.add_child(Kit.spacer())
		var again := Kit.button("Abandon campaign", func(): pass); again.pressed.connect(func(): if again.text == "Abandon campaign": again.text = "Press again to abandon" 
		else: _restart()); _side.add_child(again); return
	var m := Data.map_def(look); var defend: bool = s.phase == "defend"; var own: String = s.owners[look]
	_side.add_child(Kit.label(("Defend " if defend else "") + m.name, 24, Kit.HOT if defend else Kit.CHALK, "title"))
	_side.add_child(Kit.label("%s.  Held by %s" % [m.planet, "no one" if own == "" else Data.FACTIONS[own].name], 14, Kit.MUTED))
	var pic := Instant.MapPicture.new(); pic.custom_minimum_size.y = 128; pic.set_map(look); _side.add_child(pic); _side.add_child(Kit.para(m.blurb, 15, Kit.CHALK))
	if look != s.target: _side.add_child(Kit.para("This world is yours." if own == s.us else "Out of reach. Take a world next to it first.", 15, Kit.EMBER)); _side.add_child(Kit.spacer()); return
	_side.add_child(Kit.label("Spend supply (%d left)" % int(s.supply), 17, Kit.BRASS, "bold"))
	for a in State.ASSETS:
		var d: Dictionary = State.ASSETS[a]; var b := Kit.button("%d   %s" % [d.cost, d.text], func(): if State.buy(s, a): _fill(look)
		else: Bus.ui_sound.emit("deny")); b.toggle_mode = true; b.button_pressed = s.asset == a; b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.tooltip_text = d.name; b.add_theme_font_size_override("font_size", 14)
		b.disabled = s.asset != a and s.supply + (State.ASSETS[s.asset].cost if s.asset != "" else 0) < d.cost; _side.add_child(b)
	_side.add_child(Kit.spacer())
	if defend:
		var sit := Kit.button("Leave it to the garrison (%d%% to hold)" % roundi(State.garrison_odds(s) * 100), func(): s = State.resolve(s, randf() < State.garrison_odds(s), false); _layout()); _side.add_child(sit)
	var f := Kit.button("Defend" if defend else "Strike", _fight, true); _side.add_child(f); f.grab_focus.call_deferred()

func _fight() -> void:
	s.live = true; State.write(s); Bus.ui_sound.emit("deploy"); go("match", State.battle_cfg(s))
func _restart() -> void: State.erase(); s = {}; _layout()
func _logs() -> void:
	_side.add_child(Kit.label("Dispatches", 17, Kit.BRASS, "bold"))
	for i in mini(6, s.log.size()): _side.add_child(Kit.para(s.log[i], 14, Kit.CHALK if i == 0 else Kit.MUTED))

class Balance extends Control:
	const K := preload("res://scripts/ui/ui_kit.gd")
	var s := {}
	func _draw() -> void:
		var n := {s.us: 0, s.them: 0, "": 0}
		for id in s.owners: n[s.owners[id]] += 1
		var x := 0.0; var w := size.x / 12.0
		for f in [s.us, "", s.them]:
			for i in n[f]:
				var col: Color = K.NEUTRAL.darkened(0.45) if f == "" else K.mark(f).darkened(0.1)
				draw_colored_polygon(K.cut_rect(Rect2(x + 1.5, 24, w - 3, 16), 4), col.darkened(0.5)); draw_colored_polygon(K.cut_rect(Rect2(x + 1.5, 22, w - 3, 16), 4), col); x += w
		K.text(self, Vector2(0, 15), "%d held" % n[s.us], 15, K.mark(s.us), "bold"); var t := "%d enemy" % n[s.them]; K.text(self, Vector2(size.x - K.font("bold").get_string_size(t, 0, -1, 15).x, 15), t, 15, K.mark(s.them), "bold")
