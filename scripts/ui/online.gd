extends "res://scripts/ui/screen.gd"
## Online: your name, open a room, join one with a code or from the list. main.gd moves on to the room page once Net.entered fires.
const Settings := preload("res://scripts/ui/settings.gd")
const EVERY := 6.0              # seconds between looks at the list
var _name: LineEdit
var _code: CodeBox
var _host: Button
var _list: VBoxContainer
var _status: Label
var _cancel: Button
var _busy := false
var _look := 0.0
var _shown := ""

func build() -> void:
	add_child(TableBg.new(Vector4(0.45, -0.05, 1.05, 1.05), 0.65, 3.0))
	var v := page("Online", "Fight beside a friend, or against one")
	var h := Kit.hbox(20); h.size_flags_vertical = SIZE_EXPAND_FILL; v.add_child(h)
	var left := Kit.vbox(16); left.custom_minimum_size.x = 440; h.add_child(left)
	var who := _panel(left, "Your name"); _name = LineEdit.new(); _name.max_length = 16; _name.placeholder_text = "Soldier"; _name.text = str(Settings.value("online_name")); _dress(_name); who.add_child(_name)
	_name.text_changed.connect(func(t): Settings.put("online_name", t)); _name.text_submitted.connect(func(_t): _host.grab_focus())
	var mine := _panel(left, "Open a game"); mine.add_child(Kit.para("You choose the battle and your computer runs it. Others join with a code or from the list.", 15))
	_host = Kit.button("Host a game", func(): _start("Opening your game", Net.open_room), true); mine.add_child(_host)
	var join := _panel(left, "Join with a code"); _code = CodeBox.new(); _code.custom_minimum_size = Vector2(0, 66); _code.done.connect(_join_code); join.add_child(_code)
	join.add_child(Kit.button("Join", _join_code, true))
	var right := PanelContainer.new(); right.size_flags_horizontal = SIZE_EXPAND_FILL; h.add_child(right); var rv := Kit.vbox(10); right.add_child(rv)
	rv.add_child(Kit.label("Open games", 21, Kit.CHALK, "title"))
	var sc := ScrollContainer.new(); sc.size_flags_vertical = SIZE_EXPAND_FILL; sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; rv.add_child(sc)
	_list = Kit.vbox(7); _list.size_flags_horizontal = SIZE_EXPAND_FILL; sc.add_child(_list)
	var foot := Kit.hbox(12); v.add_child(foot); _status = Kit.label("", 18, Kit.HOT, "bold"); _status.size_flags_horizontal = SIZE_EXPAND_FILL; foot.add_child(_status)
	_cancel = Kit.button("Cancel", func(): Net.close(); _idle("")); _cancel.visible = false; foot.add_child(_cancel)
	Net.rooms_listed.connect(_show_rooms); Net.lost.connect(_idle)
	var why: String = Net.trouble()
	_say_empty("Looking for games" if why == "" else "")
	if why != "": _busy = true; _host.disabled = true; _status.text = why
	else: _status.text = str(payload.get("note", "")); Net.find_rooms()
	_host.grab_focus.call_deferred()

func _panel(into: Control, title: String) -> VBoxContainer:
	var p := PanelContainer.new(); into.add_child(p); var v := Kit.vbox(9); p.add_child(v); v.add_child(Kit.label(title, 21, Kit.CHALK, "title")); return v

func _dress(e: LineEdit) -> void:
	e.add_theme_stylebox_override("normal", Kit.tile(Color("0a0d0f"), Kit.EDGE, 1)); e.add_theme_stylebox_override("focus", Kit.tile(Color("0a0d0f"), Kit.HOT, 2))
	e.add_theme_font_size_override("font_size", 20); e.add_theme_color_override("font_color", Kit.CHALK); e.custom_minimum_size.y = 44

func _start(text: String, act: Callable) -> void:
	if _busy: return
	_busy = true; _status.text = text; _cancel.visible = true; act.call()
func _idle(text: String) -> void:
	_busy = false; _cancel.visible = false; _status.text = text
	if text != "": Bus.ui_sound.emit("deny")

func _join_code() -> void:
	if _code.text.length() < CodeBox.LONG: _status.text = "A game code has five characters"; Bus.ui_sound.emit("deny"); return
	_start("Joining %s" % _code.text, Net.join.bind(_code.text))

func _process(d: float) -> void:
	_look += d
	if _look >= EVERY and not _busy: _look = 0.0; Net.find_rooms()

func _say_empty(t: String) -> void:
	for c in _list.get_children(): c.queue_free()
	_list.add_child(Kit.para(t, 16))

func _show_rooms(rooms: Array) -> void:
	var now := JSON.stringify(rooms)
	if now == _shown: return
	_shown = now
	if rooms.is_empty(): _say_empty("Nobody has an open game right now. Host one, or join a friend with their code."); return
	for c in _list.get_children(): c.queue_free()
	for r in rooms:
		if not r is Dictionary: continue
		var b := RoomTile.new(); b.title = Net.clean_name(str(r.get("name", "")).left(16)) if str(r.get("name", "")).length() <= 16 else str(r.name).left(40).strip_escapes()
		var meta: Dictionary = r.meta if r.get("meta") is Dictionary else {}; var md := Data.map_def(str(meta.get("map", "")))
		b.sub = "%s%s" % [md.get("name", "Unknown ground"), ", battle under way" if meta.get("playing") == true else ""]; b.count = "%d of %d" % [int(r.get("players", 1)), int(r.get("max", 8))]
		b.custom_minimum_size.y = 62; Kit.wire(b); b.pressed.connect(func(): _start("Joining", Net.join.bind(str(r.get("code", ""))))); _list.add_child(b)

class RoomTile extends Button:
	const K := preload("res://scripts/ui/ui_kit.gd")
	var title := ""; var sub := ""; var count := ""
	func _draw() -> void:
		K.text(self, Vector2(18, 27), title, 19, K.CHALK, "bold"); K.text(self, Vector2(18, 48), sub, 14, K.MUTED); K.text(self, Vector2(size.x - 58, 38), count, 18, K.HOT, "num", 1)

## Five boxes for a code. Type it, paste it, or on a controller pick each character with up and down.
class CodeBox extends Control:
	const K := preload("res://scripts/ui/ui_kit.gd")
	const LETTERS := "ABCDEFGHJKMNPQRSTUVWXYZ23456789"
	const LONG := 5
	signal done
	var text := ""; var at := 0
	func _init() -> void: focus_mode = FOCUS_ALL; focus_entered.connect(queue_redraw); focus_exited.connect(queue_redraw)
	func _set_at(i: int, c: String) -> void: text = text.rpad(i, "A").left(i) + c + text.substr(i + 1); queue_redraw(); Bus.ui_sound.emit("hover")
	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed: grab_focus(); at = clampi(int(e.position.x / (size.x / LONG)), 0, mini(text.length(), LONG - 1)); queue_redraw(); accept_event(); return
		if e is InputEventKey and e.pressed:
			if e.is_command_or_control_pressed():
				if e.keycode == KEY_V: text = ""; for c in DisplayServer.clipboard_get().to_upper().left(40): if c in LETTERS and text.length() < LONG: text += c
				at = mini(text.length(), LONG - 1); queue_redraw(); accept_event(); return
			var c := char(e.unicode).to_upper() if e.unicode > 0 else ""
			if c != "" and c in LETTERS: _set_at(at, c); at = mini(at + 1, LONG - 1); accept_event(); return
			if e.keycode == KEY_BACKSPACE:
				if text.length() > at: text = text.left(at)
				elif at > 0: at -= 1; text = text.left(at)
				queue_redraw(); accept_event(); return
		if e.is_action_pressed("ui_accept"): done.emit(); accept_event()
		elif e.is_action_pressed("ui_left", true) and at > 0: at -= 1; queue_redraw(); accept_event()
		elif e.is_action_pressed("ui_right", true) and at < LONG - 1 and text.length() > at: at += 1; queue_redraw(); accept_event()
		elif e is InputEventJoypadButton or e is InputEventJoypadMotion:
			for s in [["ui_up", 1], ["ui_down", -1]]:
				if e.is_action_pressed(s[0]): var i := LETTERS.find(text[at]) if text.length() > at else (-1 if s[1] > 0 else 0); _set_at(at, LETTERS[posmod(i + s[1], LETTERS.length())]); accept_event()
	func _draw() -> void:
		var w := (size.x - 8.0 * (LONG - 1)) / LONG
		for i in LONG:
			var r := Rect2(i * (w + 8.0), 0, w, size.y); var on := has_focus() and i == at; var p := K.cut_rect(r, 7)
			draw_colored_polygon(p, Color("0a0d0f")); K.outline(self, p, K.HOT if on else K.EDGE, 2.5 if on else 1.5)
			if i < text.length(): K.text(self, Vector2(r.get_center().x, size.y * 0.5 + 14), text[i], 38, K.CHALK, "num", 1)
