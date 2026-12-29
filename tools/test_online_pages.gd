extends Node
## Uses the Online pages the way people do, through the live lobby. Start two copies: --role=host --file=<path> (controller only) and --role=guest --file=<path> (keyboard only).
var main: Node
var a := {}
var bad := 0
func ok(c: bool, t: String) -> void: print("%s  %s" % ["ok   " if c else "WRONG", t]); bad += int(not c)
func secs(s: float) -> void: await get_tree().create_timer(s).timeout
func pad(b: int) -> void:
	for down in [true, false]: var e := InputEventJoypadButton.new(); e.button_index = b; e.pressed = down; Input.parse_input_event(e); await secs(0.09)
func key(k: int, ch := "") -> void:
	for down in [true, false]: var e := InputEventKey.new(); e.keycode = k; e.physical_keycode = k; e.pressed = down; e.unicode = ch.unicode_at(0) if ch != "" and down else 0; Input.parse_input_event(e); await secs(0.06)
func focus() -> String:
	var f := get_viewport().gui_get_focus_owner(); return "none" if f == null else (str(f.get("text")) if f.get("text") != null and str(f.get("text")) != "" else str(f.get("title")) if f.get("title") != null else f.get_class())
func until(f: Callable, most := 15.0) -> bool:
	while most > 0.0 and not f.call(): most -= 0.1; await secs(0.1)
	return f.call()

func _ready() -> void:
	for s in OS.get_cmdline_user_args(): a[s.trim_prefix("--").get_slice("=", 0)] = s.get_slice("=", 1)
	main = load("res://main.tscn").instantiate(); add_child(main); Net.listed = true; await secs(1.2)
	if a.role == "host": await _host()
	else: await _guest()
	print("PAGES %s %s" % [a.role, "OK" if bad == 0 else "%d WRONG" % bad]); Net.close(); await secs(0.4); main.quit_game()

func _host() -> void:
	await pad(JOY_BUTTON_DPAD_DOWN); await pad(JOY_BUTTON_DPAD_DOWN); await pad(JOY_BUTTON_A); await secs(1.0)
	ok(main.current == "online", "controller opens Online"); ok(focus() == "Host a game", "Host is picked first (%s)" % focus())
	await pad(JOY_BUTTON_DPAD_DOWN); await pad(JOY_BUTTON_DPAD_UP); await pad(JOY_BUTTON_DPAD_UP); await pad(JOY_BUTTON_DPAD_RIGHT); await pad(JOY_BUTTON_DPAD_UP)
	ok(main.screen._code.text.length() == 2, "a code can be picked with the controller (%s)" % main.screen._code.text) if main.screen._code.has_focus() else print("note: focus is on ", focus())
	main.screen._host.grab_focus(); await pad(JOY_BUTTON_A); ok(await until(func(): return main.current == "room"), "a game opens"); await secs(0.8)
	FileAccess.open(a.file, FileAccess.WRITE).store_string(Net.code); ok(focus() == "Start battle", "Start is picked first (%s)" % focus())
	var seen := {}
	for b in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP]: await pad(b); seen[get_viewport().gui_get_focus_owner()] = true
	ok(seen.size() >= 4 and not seen.has(null), "controller moves around the room (%d places)" % seen.size())
	ok(await until(func(): return Net.people.size() == 2, 35.0), "a friend arrives"); await secs(3.0)
	main.screen._start.grab_focus(); await pad(JOY_BUTTON_A); ok(await until(func(): return main.current == "match" and main.match_node != null and main.match_node.started, 25.0), "the battle starts"); await secs(5.0)

func _guest() -> void:
	await key(KEY_DOWN); await key(KEY_DOWN); await key(KEY_ENTER); await secs(1.0); ok(main.current == "online", "keyboard opens Online")
	main.screen._code.grab_focus()
	for c in "zz9zz": await key(OS.find_keycode_from_string(c.to_upper()), c)
	ok(main.screen._code.text == "ZZ9ZZ", "typing fills the code (%s)" % main.screen._code.text); await key(KEY_ENTER)
	ok(await until(func(): return not main.screen._busy, 12.0), "a wrong code is answered"); print("note: it says \"%s\"" % main.screen._status.text); ok(main.screen._status.text.length() > 8 and not main.screen._status.text.begins_with("Joining"), "and explained")
	ok(await until(func(): return FileAccess.file_exists(a.file), 25.0), "the host is up"); await secs(0.5); var code := FileAccess.get_file_as_string(a.file)
	ok(await until(func(): return main.screen._list.get_children().any(func(x): return x.get("title") != null), 14.0), "their game is in the list")
	main.screen._code.grab_focus(); for i in 6: await key(KEY_BACKSPACE)
	ok(main.screen._code.text == "", "backspace empties it"); main.screen._code.at = 0
	for c in code.to_lower(): await key(OS.find_keycode_from_string(c.to_upper()), c)
	ok(main.screen._code.text == code, "the friend's code is typed"); await key(KEY_ENTER)
	ok(await until(func(): return main.current == "room", 20.0), "in the room"); await secs(0.6); var t: int = Net.people[Net.me].team
	ok(focus() == "Change side", "Change side is picked first (%s)" % focus()); await key(KEY_ENTER); ok(await until(func(): return Net.people[Net.me].team != t, 3.0), "changes side")
	ok(await until(func(): return main.current == "match" and main.match_node != null and main.match_node.started, 35.0), "the battle starts here too"); await secs(2.0)
	ok(await until(func(): return main.current == "online", 25.0), "back on the Online page after the host left"); print("note: it says \"%s\"" % main.screen._status.text)
