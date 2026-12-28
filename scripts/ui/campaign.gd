extends "res://scripts/ui/screen.gd"
## Turn-based war of twelve races over twelve worlds.
const State := preload("res://scripts/ui/campaign_state.gd")
const Worlds := preload("res://scripts/ui/worlds.gd")
const Instant := preload("res://scripts/ui/instant.gd")
const Picker := preload("res://scripts/ui/race_picker.gd")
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
	var us: Dictionary = Data.FACTIONS[s.us]
	var v := page("Campaign", "Turn %d.  %s%s" % [int(s.turn), us.name, "" if s.pacts.is_empty() else ", allied with " + " and ".join(s.pacts.map(func(f): return Data.FACTIONS[f].name))])
	var h := Kit.hbox(20); h.size_flags_vertical = SIZE_EXPAND_FILL; v.add_child(h)
	_worlds = Worlds.new(); _worlds.size_flags_horizontal = SIZE_EXPAND_FILL; _worlds.size_flags_vertical = SIZE_EXPAND_FILL; _worlds.owners = s.owners; _worlds.friends = [s.us] + s.pacts; h.add_child(_worlds); _worlds.picked.connect(_on_pick)
	if s.phase != "attack" and s.over == "": _worlds.threatened = s.target; _worlds.selected = s.target
	elif s.over == "": _worlds.targets = State.reachable(s, s.us); _worlds.selected = s.target
	var p := PanelContainer.new(); p.custom_minimum_size.x = 356; h.add_child(p); _side = Kit.vbox(8); p.add_child(_side); _fill()

func _new_game() -> void:
	var v := page("Campaign", "Twelve worlds, one war"); var p := PanelContainer.new(); p.size_flags_horizontal = SIZE_SHRINK_CENTER; p.size_flags_vertical = SIZE_SHRINK_CENTER | SIZE_EXPAND; v.add_child(p)
	var o := Kit.vbox(12); p.add_child(o); o.add_child(Kit.label("Who will you lead?", 26, Kit.CHALK, "title"))
	p.custom_minimum_size.x = 760; var pk := Picker.new(); pk.fill(6, _pick_us, 74); o.add_child(pk)
	var txt := Kit.vbox(4); txt.custom_minimum_size.y = 124; o.add_child(txt); _tell(txt)
	pk.picked.connect(func(f): _pick_us = f; _tell(txt))
	o.add_child(Kit.label("Enemy skill", 17, Kit.BRASS, "bold")); o.add_child(Kit.segmented(Instant.DIFF.map(func(d): return d[0]), _pick_diff, func(i): _pick_diff = i))
	o.add_child(Kit.para("Every race starts on its home world. Strike a bordering world each turn, then the others invade each other, and you. Sign pacts with up to two races, and their soldiers will fight beside yours. Hold %d of the 12 worlds with your allies to win. Rival leagues are trying to do the same." % State.GOAL, 15))
	var b2 := Kit.button("Begin the campaign", func(): s = State.fresh(_pick_us, Instant.DIFF[_pick_diff][1]); State.write(s); _layout(), true); o.add_child(b2); b2.grab_focus.call_deferred()

func _tell(o: Control) -> void:
	for c in o.get_children(): c.queue_free()
	var f: Dictionary = Data.FACTIONS[_pick_us]
	o.add_child(Kit.label("%s, of %s" % [f.name, Data.map_def(f.world).name], 20, f.accent, "bold")); o.add_child(Kit.para(f.blurb, 16, Kit.CHALK)); o.add_child(Kit.para("%s: %s" % [f.trait, f.trait_text], 15, Kit.EMBER))

func _on_pick(id: String) -> void:
	if s.over != "" or s.phase != "attack": _worlds.selected = s.target; return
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
		_side.add_child(Kit.label("Your move", 25, Kit.CHALK, "title")); _side.add_child(Kit.para("Pick a ringed world to strike, or any world to offer its race a pact.", 16, Kit.CHALK)); _logs(); _side.add_child(Kit.spacer())
		_side.add_child(Kit.button("Hold this turn (+1 supply)", func(): State.hold(s); _layout()))
		var again := Kit.button("Abandon campaign", func(): pass); again.pressed.connect(func(): if again.text == "Abandon campaign": again.text = "Press again to abandon" 
		else: _restart()); _side.add_child(again); return
	var m := Data.map_def(look); var defend: bool = s.phase != "attack"; var aid: bool = s.phase == "aid"; var own: String = s.owners[look]; var lead: Dictionary = Data.FACTIONS[own]
	_side.add_child(Kit.label(("Help hold " if aid else ("Defend " if defend else "")) + m.name, 24, Kit.HOT if defend else Kit.CHALK, "title"))
	_side.add_child(Kit.label("%s.  Held by %s" % [m.planet, "you" if own == s.us else lead.name], 14, Kit.MUTED))
	if defend: _side.add_child(Kit.para("%s are invading." % Data.FACTIONS[s.foe].name, 16, Kit.EMBER))
	elif own != s.us: _side.add_child(Kit.para("%s: %s" % [lead.trait, lead.trait_text], 14, Kit.CHALK))
	var pic := Instant.MapPicture.new(); pic.custom_minimum_size.y = 112; pic.set_map(look); _side.add_child(pic); _side.add_child(Kit.para(m.blurb, 15, Kit.CHALK))
	if not defend and own != s.us: _diplomacy(own, look)
	if look != s.target: _side.add_child(Kit.para("This world is yours." if own == s.us else ("Your ally holds this world." if own in s.pacts else "Out of reach. Take a world next to it first."), 15, Kit.EMBER)); _side.add_child(Kit.spacer()); return
	_side.add_child(Kit.label("Spend supply (%d left)" % int(s.supply), 17, Kit.BRASS, "bold"))
	for a in State.ASSETS:
		var d: Dictionary = State.ASSETS[a]; var b := Kit.button("%d   %s" % [d.cost, d.text], func(): if State.buy(s, a): _fill(look)
		else: Bus.ui_sound.emit("deny")); b.toggle_mode = true; b.button_pressed = s.asset == a; b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.tooltip_text = d.name; b.add_theme_font_size_override("font_size", 14)
		b.disabled = s.asset != a and s.supply + (State.ASSETS[s.asset].cost if s.asset != "" else 0) < d.cost; _side.add_child(b)
	_side.add_child(Kit.spacer())
	if defend:
		var sit := Kit.button("Leave it to them (%d%% to hold)" % roundi(State.garrison_odds(s) * 100), func(): s = State.resolve(s, randf() < State.garrison_odds(s), false); _layout()); _side.add_child(sit)
	var f := Kit.button("Defend" if defend else "Strike", _fight, true); _side.add_child(f); f.grab_focus.call_deferred()

func _diplomacy(f: String, look: String) -> void:
	if f in s.pacts:
		var b := Kit.button("Break the pact", func(): State.break_pact(s, f); _layout()); _side.add_child(b); return
	var pals: Array = State.side(s, f).filter(func(r): return r != f)
	if not pals.is_empty(): _side.add_child(Kit.para("In league with %s." % Data.FACTIONS[pals[0]].name, 14, Kit.MUTED))
	var why := State.pact_block(s, f); var b := Kit.button("Offer a pact (%d supply, %d%% likely)" % [State.PACT_COST, roundi(State.pact_odds(s, f) * 100)] if why == "" else "No pact: " + why, func():
		var ok := State.offer(s, f); Bus.ui_sound.emit("deploy" if ok else "deny"); _layout(); _worlds.selected = look; _on_pick(look))
	b.disabled = why != ""; b.add_theme_font_size_override("font_size", 14); _side.add_child(b)

func _fight() -> void:
	s.live = true; State.write(s); Bus.ui_sound.emit("deploy"); go("match", State.battle_cfg(s))
func _restart() -> void: State.erase(); s = {}; _layout()
func _logs() -> void:
	_side.add_child(Kit.label("Dispatches", 17, Kit.BRASS, "bold"))
	for i in mini(6, s.log.size()): _side.add_child(Kit.para(s.log[i], 14, Kit.CHALK if i == 0 else Kit.MUTED))

class Balance extends Control:
	const K := preload("res://scripts/ui/ui_kit.gd")
	const St := preload("res://scripts/ui/campaign_state.gd")
	var s := {}
	func _draw() -> void:
		var ours: Array = St.side(s, s.us); var ids: Array = s.owners.keys(); var rank := func(f): return 0 if f == s.us else (1 if f in ours else 2)
		ids.sort_custom(func(a, b): var x: int = rank.call(s.owners[a]); var y: int = rank.call(s.owners[b]); return x < y if x != y else s.owners[a] < s.owners[b])
		var x := 0.0; var w := size.x / 12.0
		for id in ids:
			var col: Color = K.mark(s.owners[id]).darkened(0.1 if s.owners[id] in ours else 0.4)
			draw_colored_polygon(K.cut_rect(Rect2(x + 1.5, 24, w - 3, 16), 4), col.darkened(0.5)); draw_colored_polygon(K.cut_rect(Rect2(x + 1.5, 22, w - 3, 16), 4), col); x += w
		draw_line(Vector2(w * St.GOAL, 18), Vector2(w * St.GOAL, 44), K.CHALK, 2.0)
		K.text(self, Vector2(0, 15), "Your side: %d of %d worlds" % [St.side_worlds(s, s.us), St.GOAL], 15, K.mark(s.us), "bold")
