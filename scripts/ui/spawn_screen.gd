extends Control
## Deploy screen: overhead map with posts to pick, the five classes (and a hero when one is ready), a turntable and Deploy.
const Kit := preload("res://scripts/ui/ui_kit.gd")
const View := preload("res://scripts/ui/model_view.gd")
var hud: Control
var m: Node
var class_id := ""
var post: Object = null
var _map: Control
var _cards: VBoxContainer
var _view: View
var _name: Label
var _info: Label
var _abil: Label
var _guns: Label
var _go: Button
var _hint: Label
var _heroes := []
var _shown := ""
var _hover: Object = null
var _asked := false
var _warn := ""
var _warn_until := 0

func _ready() -> void:
	theme = Kit.theme(); Kit.full(self); mouse_filter = MOUSE_FILTER_STOP
	var bg := ColorRect.new(); bg.color = Color(0.035, 0.045, 0.053, 0.86); Kit.full(bg); bg.mouse_filter = MOUSE_FILTER_IGNORE; add_child(bg)
	var mc := MarginContainer.new(); Kit.full(mc); add_child(mc); for k in ["left", "right", "top", "bottom"]: mc.add_theme_constant_override("margin_" + k, 30 if k in ["left", "right"] else 20)
	var root := Kit.hbox(20); mc.add_child(root); var left := Kit.vbox(5); left.custom_minimum_size.x = 268; root.add_child(left); left.add_child(Kit.label("Choose your soldier", 23, Kit.CHALK, "title")); _cards = Kit.vbox(6); left.add_child(_cards); left.add_child(Kit.spacer()); var watch := Kit.button("Watch the battle", func(): m.player_switch_to_spectate()); left.add_child(watch)
	_map = MapArea.new(); _map.owner_screen = self; _map.size_flags_horizontal = SIZE_EXPAND_FILL; _map.size_flags_vertical = SIZE_EXPAND_FILL; root.add_child(_map)
	var right := PanelContainer.new(); right.custom_minimum_size.x = 306; root.add_child(right); var v := Kit.vbox(5); right.add_child(v)
	_view = View.new(); _view.size_flags_vertical = SIZE_EXPAND_FILL; v.add_child(_view); _name = Kit.label("", 25, Kit.CHALK, "title"); v.add_child(_name); _info = Kit.para("", 15, Kit.MUTED); v.add_child(_info); _guns = Kit.para("", 15, Kit.CHALK); v.add_child(_guns); _abil = Kit.para("", 15, Kit.CHALK); v.add_child(_abil)
	_hint = Kit.label("", 14, Kit.EMBER, "bold"); v.add_child(_hint); _go = Kit.button("Deploy", _deploy, true); _go.custom_minimum_size.y = 54; v.add_child(_go); set_process(false)

func open() -> void:
	set_process(true); _asked = false; Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if class_id == "": class_id = Data.FACTIONS[m.cfg.factions[hud.team]].classes[0]
	if Data.HEROES.has(class_id): class_id = Data.FACTIONS[m.cfg.factions[hud.team]].classes[0]
	_heroes = []; _build_cards(); _auto_post(); _pick(class_id); _go.grab_focus.call_deferred()

func _build_cards() -> void:
	for c in _cards.get_children(): _cards.remove_child(c); c.queue_free()
	var grp := ButtonGroup.new(); var n := 1
	for id in (Data.FACTIONS[m.cfg.factions[hud.team]].classes as Array) + _heroes:
		var b := Card.new(); b.def = Data.unit_def(id); b.num = n; b.toggle_mode = true; b.button_group = grp; b.button_pressed = id == class_id; b.custom_minimum_size = Vector2(268, 64); Kit.wire(b); b.pressed.connect(_pick.bind(id)); b.gui_input.connect(func(e): if e is InputEventMouseButton and e.double_click: _deploy()); _cards.add_child(b); n += 1

func _pick(id: String) -> void:
	class_id = id; var d: Dictionary = Data.unit_def(id); _name.text = d.name; _info.text = "%s. %s" % [Kit.ROLES[d.role], d.blurb]; var g := []
	for w in d.weapons: g.append(Data.WEAPONS[w].name)
	_guns.text = "Carries %s" % " and ".join(g); _abil.text = "%s: %s" % [Kit.ABILITY[d.ability][0], Kit.ABILITY[d.ability][1]]
	if _shown != id: _shown = id; _view.show_unit(id)
	for i in _cards.get_child_count(): _cards.get_child(i).set_pressed_no_signal(_cards.get_child(i).def.id == id)

func _ours() -> Array: return m.open_posts(hud.team) if m.has_method("open_posts") else m.posts.filter(func(p): return int(p.team) == hud.team)
func _auto_post() -> void: # the owned post closest to the fighting
	if post != null and is_instance_valid(post) and post in _ours(): return
	post = null; var bd := INF
	for p in _ours():
		var d := INF
		for q in m.posts: if int(q.team) != hud.team: d = minf(d, p.global_position.distance_to(q.global_position))
		if d < bd or post == null: bd = d; post = p

func pick_post(p: Object) -> void:
	if int(p.team) != hud.team: Bus.ui_sound.emit("deny"); return
	if not p in _ours(): _warn = "%s is under attack" % p.post_name; _warn_until = Time.get_ticks_msec() + 2500; Bus.ui_sound.emit("deny"); return
	post = p; Bus.ui_sound.emit("click"); _map.queue_redraw()

func _deploy() -> void:
	if post == null or not is_instance_valid(post): Bus.ui_sound.emit("deny"); return
	Bus.ui_sound.emit("deploy"); _asked = true; m.request_player_spawn(class_id, post)

func _process(_d: float) -> void:
	if not visible: set_process(false); return
	var h: Array = m.hero_available(hud.team) if m.has_method("hero_available") else []
	if h != _heroes:
		if h.is_empty() and class_id in _heroes: class_id = Data.FACTIONS[m.cfg.factions[hud.team]].classes[0]; _pick(class_id)
		_heroes = h.duplicate(); _build_cards()
	_auto_post(); var wait: float = m.player_respawn_in() if m.has_method("player_respawn_in") else 0.0; _go.disabled = post == null; _go.text = "Deploy" if wait <= 0.05 else "Deploy in %d" % ceili(wait) if _asked else "Deploy"
	_hint.text = "Your side holds no posts" if post == null else (_warn if Time.get_ticks_msec() < _warn_until else "Starting at %s" % post.post_name); _map.queue_redraw()

func _unhandled_key_input(e: InputEvent) -> void:
	if not visible or not e.is_pressed() or e.is_echo(): return
	var k: int = e.physical_keycode - KEY_1
	if k >= 0 and k < _cards.get_child_count(): _pick(_cards.get_child(k).def.id); Bus.ui_sound.emit("click"); get_viewport().set_input_as_handled()
	elif e.physical_keycode == KEY_SPACE: _deploy(); get_viewport().set_input_as_handled()

class Card extends Button:
	const K := preload("res://scripts/ui/ui_kit.gd")
	var def := {}; var num := 1
	func _draw() -> void:
		var hero: bool = def.hero; var col := Color.WHITE if button_pressed else K.CHALK; K.role_icon(self, def.role, Vector2(30, 30), 13, K.EMBER if hero or button_pressed else K.BRASS); K.text(self, Vector2(58, 27), def.name, 18, col, "bold"); K.text(self, Vector2(58, 46), K.ROLE_HINT[def.role], 13, K.MUTED); K.text(self, Vector2(size.x - 18, 47), str(num), 15, K.FAINT, "num", 1)

class MapArea extends Control:
	const K := preload("res://scripts/ui/ui_kit.gd")
	var owner_screen: Control
	func _rect() -> Rect2: var s := minf(size.x - 26, size.y - 64); return Rect2(Vector2((size.x - s) / 2, 44 + (size.y - 44 - s) / 2), Vector2(s, s))
	func _near(p: Vector2) -> Object:
		var best: Object = null; var bd := 34.0
		for q in owner_screen.m.posts: var d: float = owner_screen.hud.map_point(q.global_position, _rect()).distance_to(p); if d < bd: bd = d; best = q
		return best
	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseMotion:
			var h := _near(e.position); if h != owner_screen._hover: owner_screen._hover = h; mouse_default_cursor_shape = CURSOR_POINTING_HAND if h != null and int(h.team) == owner_screen.hud.team else CURSOR_ARROW; if h: Bus.ui_sound.emit("hover")
		elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT: var h := _near(e.position); if h: owner_screen.pick_post(h); if h and e.double_click: owner_screen._deploy()
	func _draw() -> void:
		var hud: Control = owner_screen.hud; var m: Node = owner_screen.m; var r := _rect(); var t := Time.get_ticks_msec() / 1000.0; var md: Dictionary = K.data(self).map_def(m.cfg.map)
		K.text(self, Vector2(size.x / 2, 22), md.get("name", K.pretty(m.cfg.map)), 23, K.CHALK, "title", 1); var tk := "Tickets: %d ours, %d theirs" % [int(m.tickets[hud.team]), int(m.tickets[1 - hud.team])]; K.text(self, Vector2(size.x / 2, r.end.y + 24 if r.end.y + 26 < size.y else r.position.y - 14), tk, 15, K.MUTED, "body", 1); hud.draw_map(self, r)
		for p in m.posts:
			var c: Vector2 = hud.map_point(p.global_position, r); var mine: bool = int(p.team) == hud.team; var sel: bool = p == owner_screen.post; var col: Color = hud._col(int(p.team)); var rr := 17.0 + (3.0 if p == owner_screen._hover and mine else 0.0)
			if sel: draw_circle(c, 30 + sin(t * 4) * 2, Color(K.EMBER, 0.28)); draw_arc(c, 27, 0, TAU, 40, K.HOT, 3, true)
			draw_circle(c + Vector2(2, 4), rr, Color(0, 0, 0, 0.5)); draw_colored_polygon(K.ngon(c, rr, 10, 0.2), col.darkened(0.45) if int(p.team) >= 0 else Color("4a5258")); K.outline(self, K.ngon(c, rr - 2.5, 10, 0.2), col, 2.0); K.text(self, c + Vector2(0, 7), char(65 + m.posts.find(p)), 19, K.CHALK, "bold", 1, 3)
			if float(p.progress) > 0.01 and int(p.capturing_team) >= 0: draw_arc(c, rr + 3, -PI / 2, -PI / 2 + TAU * float(p.progress), 30, hud._bright(int(p.capturing_team)), 4, true)
			K.text(self, c + Vector2(0, rr + 18), p.post_name, 14, K.CHALK if mine else K.MUTED, "bold", 1, 4)
