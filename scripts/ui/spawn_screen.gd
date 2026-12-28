extends Control
## Deploy screen in two steps: pick a command post on the map, then pick a unit, which deploys you.
## It reads the pad, keys and mouse itself and uses no focus, so every device can always reach everything.
const Kit := preload("res://scripts/ui/ui_kit.gd")
const View := preload("res://scripts/ui/model_view.gd")
const POSTS := 0
const UNITS := 1
var hud: Control
var m: Node
var step := POSTS
var class_id := ""
var post: Object = null
var ids: Array = []            ## units on offer: five classes, then any hero that is ready
var pad := false
var _map: Control
var _page: Control
var _cards: Control
var _view: View
var _name: Label
var _info: Label
var _guns: Label
var _abil: Label
var _top: Control
var _watch: Button
var _shown := ""
var _show_t := 0.0
var _asked := false
var _asked_t := 0.0
var _warn := ""
var _warn_until := 0
var _opened := 0
var _stick := Vector2.ZERO
var _stick_t := 0.0
var _stick_on := false

func _ready() -> void:
	theme = Kit.theme(); Kit.full(self); mouse_filter = MOUSE_FILTER_STOP
	var bg := ColorRect.new(); bg.color = Color(0.035, 0.045, 0.053, 0.86); Kit.full(bg); bg.mouse_filter = MOUSE_FILTER_IGNORE; add_child(bg)
	_map = MapArea.new(); _map.s = self; Kit.full(_map); add_child(_map)
	_page = Control.new(); Kit.full(_page); _page.mouse_filter = MOUSE_FILTER_IGNORE; add_child(_page)
	_view = View.new(); _page.add_child(_view); _view.set_anchors_preset(PRESET_FULL_RECT); _view.anchor_right = 0.54; _view.offset_left = 40; _view.offset_top = 96; _view.offset_bottom = -210; _view.offset_right = 0
	var v := Kit.vbox(10); _page.add_child(v); v.anchor_left = 0.56; v.anchor_right = 1.0; v.anchor_bottom = 1.0; v.offset_top = 150; v.offset_right = -60; v.offset_bottom = -214; v.mouse_filter = MOUSE_FILTER_IGNORE
	_name = Kit.label("", 38, Kit.CHALK, "title"); v.add_child(_name); _info = Kit.para("", 18, Kit.MUTED); v.add_child(_info); v.add_child(Kit.spacer(6))
	_guns = Kit.para("", 18, Kit.CHALK); v.add_child(_guns); _abil = Kit.para("", 18, Kit.CHALK); v.add_child(_abil)
	_cards = Cards.new(); _cards.s = self; _page.add_child(_cards); _cards.set_anchors_preset(PRESET_BOTTOM_WIDE); _cards.offset_left = 40; _cards.offset_right = -40; _cards.offset_top = -196; _cards.offset_bottom = -70
	_top = Top.new(); _top.s = self; Kit.full(_top); _top.mouse_filter = MOUSE_FILTER_IGNORE; add_child(_top)
	_watch = Kit.button("Watch the battle", func(): m.player_switch_to_spectate()); _watch.focus_mode = FOCUS_NONE; add_child(_watch); _watch.set_anchors_and_offsets_preset(PRESET_BOTTOM_LEFT); _watch.offset_left = 40; _watch.offset_top = -56; _watch.offset_bottom = -16; _watch.offset_right = 210
	set_process(false)

func open() -> void:
	set_process(true); Input.mouse_mode = Input.MOUSE_MODE_VISIBLE; get_viewport().gui_release_focus()
	_asked = false; _opened = Time.get_ticks_msec(); _stick = Vector2.ZERO; _stick_on = true; _warn_until = 0
	var c: Object = hud._controller(); if c != null and "using_pad" in c: pad = c.using_pad
	_offer(); if not class_id in ids or Data.HEROES.has(class_id): class_id = ids[0]
	_auto_post(); _go_to(POSTS); pick_unit(class_id)

func _go_to(n: int) -> void:
	step = n; _map.visible = n == POSTS; _page.visible = n == UNITS; _asked = false

func _offer() -> void:
	var h: Array = m.hero_available(hud.team) if m.has_method("hero_available") else []
	ids = (Data.FACTIONS[m.cfg.factions[hud.team]].classes as Array) + h

# ---- choosing ----
func ours() -> Array: return m.open_posts(hud.team) if m.has_method("open_posts") else m.posts.filter(func(p): return int(p.team) == hud.team)
func front(p: Object) -> float: # metres to the nearest post we do not hold
	var d := INF
	for q in m.posts: if int(q.team) != hud.team: d = minf(d, p.global_position.distance_to(q.global_position))
	return d
func _auto_post() -> void: # the owned post closest to the fighting
	if post != null and is_instance_valid(post) and post in ours(): return
	post = null
	for p in ours(): if post == null or front(p) < front(post): post = p

func warn(t: String) -> void: _warn = t; _warn_until = Time.get_ticks_msec() + 3000; Bus.ui_sound.emit("deny")
func warning() -> String: return _warn if Time.get_ticks_msec() < _warn_until else ""

func hover_post(p: Object) -> void:
	if p != post and p in ours(): post = p; Bus.ui_sound.emit("hover")
func choose_post(p: Object) -> void:
	if p == null: warn("Your side holds no command posts"); return
	if int(p.team) != hud.team: warn("Your side does not hold %s" % p.post_name); return
	if not p in ours(): warn("%s is under attack" % p.post_name); return
	post = p; Bus.ui_sound.emit("click"); _go_to(UNITS)

func pick_unit(id: String) -> void:
	if id != class_id and _asked: _cancel()
	class_id = id; var d: Dictionary = Data.unit_def(id); _name.text = d.name; _info.text = "%s. %s" % [Kit.ROLES[d.role], d.blurb]; var g := []
	for w in d.weapons: g.append(Data.WEAPONS[w].name)
	_guns.text = "Carries %s" % " and ".join(g); _abil.text = "%s: %s" % [Kit.ABILITY[d.ability][0], Kit.ABILITY[d.ability][1]]; _show_t = 0.09
func hover_unit(id: String) -> void: if id != class_id: pick_unit(id); Bus.ui_sound.emit("hover")

func deploy() -> void:
	if _asked: return
	if post == null or not is_instance_valid(post) or not post in ours(): _lost(); return
	if m.request_player_spawn(class_id, post): _asked = true; _asked_t = 0.0; Bus.ui_sound.emit("deploy")
func _cancel() -> void: _asked = false; if m.has_method("cancel_player_spawn"): m.cancel_player_spawn()
func _lost() -> void:
	var n: String = post.post_name if post != null and is_instance_valid(post) else "That post"; _cancel(); post = null; _auto_post(); _go_to(POSTS); warn("%s can't be used now. Pick another" % n)
func wait_left() -> float: return m.player_respawn_in() if m.has_method("player_respawn_in") else 0.0

# ---- input ----
func confirm() -> void:
	if step == POSTS: choose_post(post)
	else: deploy()
func back() -> bool:
	if step == POSTS: return false
	if _asked: _cancel()
	else: _go_to(POSTS)
	Bus.ui_sound.emit("back"); return true
func cycle(n: int) -> void:
	if step == UNITS: hover_unit(ids[posmod(ids.find(class_id) + n, ids.size())]); return
	var o := ours(); if not o.is_empty(): hover_post(o[posmod(o.find(post) + n, o.size())])
## Moves the choice. On the map: the nearest usable post that way, or simply the next one when nothing lies that way.
func nav(dir: Vector2) -> void:
	var n := 1 if dir.x + dir.y > 0.0 else -1
	if step == UNITS:
		if absf(dir.x) >= absf(dir.y): cycle(n)
		return
	if post == null: _auto_post(); return
	var r: Rect2 = _map.rect(); var a: Vector2 = hud.map_point(post.global_position, r); var best: Object = null; var bs := INF
	for p in ours():
		if p == post: continue
		var to: Vector2 = hud.map_point(p.global_position, r) - a; var along := to.dot(dir)
		if along > 4.0 and along > to.length() * 0.4: var sc := to.length() * (2.0 - along / to.length()); if sc < bs: bs = sc; best = p
	if best != null: hover_post(best)
	else: cycle(n)

func _device(is_pad: bool) -> void: # we swallow the event, so tell the controller node ourselves
	pad = is_pad; var c: Object = hud._controller(); if c != null and "using_pad" in c: c.using_pad = is_pad

func _input(e: InputEvent) -> void:
	if not is_visible_in_tree() or bool(m.over): return
	if e is InputEventJoypadMotion:
		if e.axis == JOY_AXIS_LEFT_X: _stick.x = e.axis_value
		elif e.axis == JOY_AXIS_LEFT_Y: _stick.y = e.axis_value
		if absf(e.axis_value) > 0.4: _device(true)
		return
	if e is InputEventMouseButton or (e is InputEventMouseMotion and e.screen_relative.length() > 2.0): _device(false); return
	if not e.is_pressed(): return
	var fresh := Time.get_ticks_msec() - _opened < 250; var used := true # a button still being mashed from the fight must not deploy you
	if e is InputEventJoypadButton:
		_device(true)
		match e.button_index:
			JOY_BUTTON_A: if not fresh: confirm()
			JOY_BUTTON_B: back()
			JOY_BUTTON_DPAD_LEFT: nav(Vector2.LEFT)
			JOY_BUTTON_DPAD_RIGHT: nav(Vector2.RIGHT)
			JOY_BUTTON_DPAD_UP: nav(Vector2.UP)
			JOY_BUTTON_DPAD_DOWN: nav(Vector2.DOWN)
			JOY_BUTTON_LEFT_SHOULDER: cycle(-1)
			JOY_BUTTON_RIGHT_SHOULDER: cycle(1)
			JOY_BUTTON_Y: if not fresh: m.player_switch_to_spectate()
			_: used = false
	elif e is InputEventKey:
		_device(false); var k: int = e.physical_keycode
		match k:
			KEY_LEFT, KEY_A: nav(Vector2.LEFT)
			KEY_RIGHT, KEY_D: nav(Vector2.RIGHT)
			KEY_UP, KEY_W: nav(Vector2.UP)
			KEY_DOWN, KEY_S: nav(Vector2.DOWN)
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE: if not e.is_echo() and not fresh: confirm()
			KEY_ESCAPE, KEY_BACKSPACE: used = back()
			_:
				used = step == UNITS and k >= KEY_1 and k < KEY_1 + ids.size()
				if used and not e.is_echo(): pick_unit(ids[k - KEY_1]); deploy()
	else: used = false
	if used and is_inside_tree(): get_viewport().set_input_as_handled()

func _process(d: float) -> void:
	if not visible: set_process(false); return
	if _stick.length() < 0.35: _stick_on = false; _stick_t = 0.0
	elif _stick.length() > 0.55 or _stick_on:
		_stick_t -= d
		if not _stick_on: _stick_on = true; _stick_t = 0.38; nav(_stick.normalized())
		elif _stick_t <= 0.0: _stick_t = 0.2; nav(_stick.normalized())
	_offer(); if not class_id in ids: pick_unit(ids[0])
	if step == POSTS: _auto_post()
	elif post == null or not is_instance_valid(post) or not post in ours(): _lost()
	if _asked:
		_asked_t += d
		if wait_left() <= 0.0 and _asked_t > 1.5: _asked = false # the match could not place us
	if step == UNITS and _shown != class_id:
		_show_t -= d
		if _show_t <= 0.0 or _shown == "": _shown = class_id; _view.show_unit(class_id)
	_watch.text = "Watch the battle"; _map.queue_redraw(); _cards.queue_redraw(); _top.queue_redraw()

## Heading, warnings and the button prompts for the device in use.
class Top extends Control:
	const K := preload("res://scripts/ui/ui_kit.gd")
	var s: Control
	func _draw() -> void:
		var units: bool = s.step == 1; var cx := size.x / 2
		K.text(self, Vector2(cx, 46), "Choose your unit" if units else "Choose a command post", 32, K.CHALK, "title", 1)
		var sub: String = s.warning(); var col := K.EMBER
		if sub == "":
			col = K.MUTED
			if units: sub = "Deploying at %s" % (s.post.post_name if s.post != null and is_instance_valid(s.post) else "")
			else: sub = "Reinforcements: %d ours, %d theirs" % [int(s.m.tickets[s.hud.team]), int(s.m.tickets[1 - s.hud.team])]
			if s._asked and s.wait_left() > 0.05: sub = "Deploying in %d" % ceili(s.wait_left()); col = K.HOT
		K.text(self, Vector2(cx, 74), sub, 18, col, "bold", 1)
		var p := []
		if units: p = [["A" if s.pad else "Enter", "Deploy"], ["B" if s.pad else "Esc", "Cancel" if s._asked else "Back to map"]]
		else: p = [["A" if s.pad else "Enter", "Select"]]
		if s.pad: p.append(["Y", "Watch"])
		var x := size.x - 44; var f := K.font("bold")
		for i in range(p.size() - 1, -1, -1):
			var w := f.get_string_size(p[i][1], 0, -1, 18).x; x -= w; K.text(self, Vector2(x, size.y - 30), p[i][1], 18, K.CHALK, "bold")
			var kw := maxf(30.0, f.get_string_size(p[i][0], 0, -1, 16).x + 18); x -= kw + 9; var r := Rect2(x, size.y - 51, kw, 30)
			if s.pad: draw_circle(r.get_center(), 15, K.TILE_HI); draw_arc(r.get_center(), 15, 0, TAU, 28, K.HOT, 2, true)
			else: draw_colored_polygon(K.cut_rect(r, 5), K.TILE_HI); K.outline(self, K.cut_rect(r, 5), K.BRASS)
			K.text(self, Vector2(r.get_center().x, size.y - 30), p[i][0], 16, K.CHALK, "bold", 1); x -= 26

## One row of units. Pointing at one shows it; clicking it deploys.
class Cards extends Control:
	const K := preload("res://scripts/ui/ui_kit.gd")
	var s: Control
	func _box(i: int) -> Rect2:
		var n: int = s.ids.size(); var w := minf(214.0, (size.x - 10.0 * (n - 1)) / n); var x0 := (size.x - w * n - 10.0 * (n - 1)) / 2; return Rect2(x0 + i * (w + 10.0), 6, w, size.y - 8)
	func _at(p: Vector2) -> int:
		for i in s.ids.size(): if _box(i).has_point(p): return i
		return -1
	func _gui_input(e: InputEvent) -> void:
		if not e is InputEventMouse: return
		var i := _at(e.position)
		if e is InputEventMouseMotion:
			mouse_default_cursor_shape = CURSOR_POINTING_HAND if i >= 0 else CURSOR_ARROW
			if i >= 0 and e.relative != Vector2.ZERO: s.hover_unit(s.ids[i])
		elif e.pressed and e.button_index == MOUSE_BUTTON_LEFT and i >= 0: s.pick_unit(s.ids[i]); s.deploy()
	func _draw() -> void:
		for i in s.ids.size():
			var d: Dictionary = Data.unit_def(s.ids[i]); var on: bool = s.ids[i] == s.class_id; var r := _box(i); if on: r = r.grow(4)
			var poly := K.cut_rect(r, 9); draw_colored_polygon(poly, Color("5c2a17") if on else Color(K.TILE, 0.94)); K.outline(self, poly, K.HOT if on else (K.EMBER if d.hero else K.EDGE), 3.0 if on else 1.5)
			var c := r.get_center().x; K.role_icon(self, d.role, Vector2(c, r.position.y + 34), 16, K.HOT if on else (K.EMBER if d.hero else K.BRASS))
			var fs := 20; while fs > 12 and K.font("bold").get_string_size(d.name, 0, -1, fs).x > r.size.x - 16: fs -= 1
			K.text(self, Vector2(c, r.position.y + 78), d.name, fs, Color.WHITE if on else K.CHALK, "bold", 1); K.text(self, Vector2(c, r.position.y + 101), K.ROLES[d.role], 15, K.HOT if on else K.MUTED, "body", 1)
			if not s.pad: K.text(self, r.position + Vector2(12, 22), str(i + 1), 15, K.FAINT, "num")

class MapArea extends Control:
	const K := preload("res://scripts/ui/ui_kit.gd")
	var s: Control
	func rect() -> Rect2: var q := minf(size.x - 640, size.y - 178); return Rect2(Vector2((size.x - q) / 2, 100), Vector2(q, q))
	func _near(p: Vector2) -> Object:
		var best: Object = null; var bd := 38.0
		for q in s.m.posts: var d: float = s.hud.map_point(q.global_position, rect()).distance_to(p); if d < bd: bd = d; best = q
		return best
	func _gui_input(e: InputEvent) -> void:
		if not e is InputEventMouse: return
		var h := _near(e.position)
		if e is InputEventMouseMotion:
			mouse_default_cursor_shape = CURSOR_POINTING_HAND if h != null and int(h.team) == s.hud.team else CURSOR_ARROW
			if h != null and e.relative != Vector2.ZERO: s.hover_post(h)
		elif e.pressed and e.button_index == MOUSE_BUTTON_LEFT and h != null: s.choose_post(h)
	func _draw() -> void:
		var hud: Control = s.hud; var m: Node = s.m; var r := rect(); var t := Time.get_ticks_msec() / 1000.0; var md: Dictionary = Data.map_def(m.cfg.map); var fs: Array = m.cfg.factions
		K.text(self, Vector2(44, 150), md.get("name", K.pretty(m.cfg.map)), 27, K.CHALK, "title"); K.text(self, Vector2(44, 190), "You fight for", 15, K.MUTED); K.text(self, Vector2(44, 214), Data.FACTIONS[fs[hud.team]].name, 19, hud._bright(hud.team), "bold"); K.text(self, Vector2(44, 250), "Against", 15, K.MUTED); K.text(self, Vector2(44, 274), Data.FACTIONS[fs[1 - hud.team]].name, 19, hud._bright(1 - hud.team), "bold")
		if s.post != null and is_instance_valid(s.post):
			var x := r.end.x + 44; var f: float = s.front(s.post); K.text(self, Vector2(x, 150), "Command post", 15, K.MUTED); var ns := 27; while ns > 15 and K.font("title").get_string_size(s.post.post_name, 0, -1, ns).x > size.x - x - 24: ns -= 1
			K.text(self, Vector2(x, 180), s.post.post_name, ns, K.HOT, "title"); if f < INF: K.text(self, Vector2(x, 208), "%d m from the front" % roundi(f), 16, K.CHALK)
		hud.draw_map(self, r); var open: Array = s.ours()
		for p in m.posts:
			var c: Vector2 = hud.map_point(p.global_position, r); var mine: bool = int(p.team) == hud.team; var sel: bool = p == s.post; var usable: bool = p in open; var col: Color = hud._col(int(p.team)); var rr := 21.0 if sel else (18.0 if usable else 14.0)
			if sel: draw_circle(c, 36 + sin(t * 5) * 3, Color(K.EMBER, 0.32)); draw_arc(c, 31, 0, TAU, 40, K.HOT, 4, true)
			draw_circle(c + Vector2(2, 4), rr, Color(0, 0, 0, 0.5)); draw_colored_polygon(K.ngon(c, rr, 10, 0.2), col.darkened(0.45) if int(p.team) >= 0 else Color("4a5258")); K.outline(self, K.ngon(c, rr - 2.5, 10, 0.2), col, 2.0); K.text(self, c + Vector2(0, 7), char(65 + m.posts.find(p)), 19 if usable else 16, K.CHALK, "bold", 1, 3)
			if float(p.progress) > 0.01 and int(p.capturing_team) >= 0: draw_arc(c, rr + 3, -PI / 2, -PI / 2 + TAU * float(p.progress), 30, hud._bright(int(p.capturing_team)), 4, true)
			K.text(self, c + Vector2(0, rr + (28 if sel else 18)), p.post_name if usable or not mine else p.post_name + " (under attack)", 17 if sel else 14, K.HOT if sel else (K.CHALK if usable else K.MUTED), "bold", 1, 4)
