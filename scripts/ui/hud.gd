extends Control
## In-match interface. main.gd calls setup(match) then adds it. Owns the deploy screen, scoreboard and big map.
## Reads match/unit/vehicle fields from the contract only; anything missing is skipped quietly.
signal navigate(screen: String, payload: Dictionary)
const Kit := preload("res://scripts/ui/ui_kit.gd")
const Previews := preload("res://scripts/ui/previews.gd")
const Spawn := preload("res://scripts/ui/spawn_screen.gd")
const Board := preload("res://scripts/ui/scoreboard.gd")
const Settings := preload("res://scripts/ui/settings.gd")
const State := preload("res://scripts/ui/campaign_state.gd")
const MINI_R := 82.0
const MINI_RANGE := 62.0
const FEED_TIME := 6.0

var m: Node
var team := 0
var overhead := {}             ## {tex, center, half}, shared with the deploy screen
var spawn: Control
var _board: Control
var _overlay: ColorRect
var _omat: ShaderMaterial
var _start_tickets := [150, 150]
const OTHER_CAUSES := {"ram": "Rammed", "mine": "Mine", "shockwave": "Shockwave", "dash": "Dash", "drag_hook": "Drag Hook", "fall": "Fall"}
var _feed: Array = []          # {a,b,ca,cb,w,t,mine}
var _hits: Array = []          # damage directions {from:Vector3, t, amount}
var _marks := {}               # enemy id -> time last revealed
var _hit_t := 10.0
var _hit_kill := false
var _hit_head := false
var _msgs: Array = []          # {text,t,col}
var _call := {}                # personal message under the crosshair {text,t}
var _hurt := 0.0
var _spread := 10.0
var _t := 0.0
var _shown_tickets := [150.0, 150.0]
var _ticket_flash := [0.0, 0.0]
var _my_kills := 0
var _my_deaths := 0
var _my_caps := 0
var _prompt_vehicle = null
var _prompt_t := 0.0
var _dead_wait := 0.0
var _killer_text := ""
var _hp_lag := 1.0
var _map_open := false
var _result := {}
var _ended_t := 0.0
var _cull := 0.0
var _sq := {}

func setup(match_node: Node) -> void:
	m = match_node; team = int(m.cfg.player_team)
	_start_tickets = [maxi(1, int(m.start_tickets[0])), maxi(1, int(m.start_tickets[1]))]; _shown_tickets = [float(m.tickets[0]), float(m.tickets[1])]

func _ready() -> void:
	theme = Kit.theme(); set_anchors_and_offsets_preset(PRESET_FULL_RECT); mouse_filter = MOUSE_FILTER_IGNORE; process_mode = PROCESS_MODE_PAUSABLE
	_overlay = ColorRect.new(); Kit.full(_overlay); _overlay.mouse_filter = MOUSE_FILTER_IGNORE; _overlay.show_behind_parent = true; _omat = ShaderMaterial.new(); var sh := Shader.new(); sh.code = OVERLAY; _omat.shader = sh; _overlay.material = _omat; add_child(_overlay)
	_board = Board.new(); _board.m = m; _board.visible = false; add_child(_board)
	spawn = Spawn.new(); spawn.hud = self; spawn.m = m; spawn.visible = false; add_child(spawn)
	Kit.last_match = {"cfg": m.cfg, "kills": 0, "deaths": 0, "captures": 0, "score": 0}
	Bus.unit_killed.connect(_on_killed); Bus.unit_damaged.connect(_on_damaged); Bus.vehicle_damaged.connect(_on_vehicle_damaged); Bus.vehicle_destroyed.connect(_on_vehicle_destroyed)
	Bus.shot_fired.connect(_on_shot); Bus.announce.connect(_on_announce); Bus.tickets_changed.connect(_on_tickets); Bus.post_captured.connect(_on_captured); Bus.match_ended.connect(_on_ended); Bus.unit_spawned.connect(_on_spawned)
	_take_pictures()

var pictures_done := false       # main.gd keeps the loading page up until the overhead map has been drawn
func _take_pictures() -> void:
	if m.get("kit") == null: pictures_done = true; return
	var w: World3D = m.get_world_3d(); overhead = await Previews.overhead(self, m.kit, w)
	if not is_inside_tree(): return
	var id: String = m.cfg.map
	if DisplayServer.get_name() != "headless" and Previews.view(id) == null and not Data.map_def(id).is_empty(): await Previews.save_view(self, m.kit, w, id, "user://previews/%s.png" % id)
	pictures_done = true

# ---- state ----
func me() -> Object:
	var p: Variant = m.get("player") if is_instance_valid(m) else null
	return p if p != null and is_instance_valid(p) and p.alive else null
func _col(t: int) -> Color: return Kit.NEUTRAL if t < 0 else Kit.mark(m.cfg.factions[t])
func _bright(t: int) -> Color: return _col(t).lerp(Color.WHITE, 0.15)
func _cam() -> Camera3D: return get_viewport().get_camera_3d()
func _controller() -> Object:
	var c: Variant = m.get("controller"); return c if c != null and is_instance_valid(c) else null

func _process(d: float) -> void:
	if not is_instance_valid(m): return
	_t += d; _hit_t += d; _hurt = maxf(0.0, _hurt - d * 0.9)
	for i in 2: _shown_tickets[i] = lerpf(_shown_tickets[i], float(m.tickets[i]), 1.0 - exp(-5.0 * d)); _ticket_flash[i] = maxf(0.0, _ticket_flash[i] - d * 1.6)
	for a in [_feed, _msgs, _hits]:
		for i in range(a.size() - 1, -1, -1):
			a[i].t += d
			if a[i].t > (FEED_TIME if a != _hits else 1.6): a.remove_at(i)
	if not _call.is_empty():
		_call.t += d
		if _call.t > 1.8: _call = {}
	var u := me()
	if bool(m.over): _ended_t += d
	if u: _dead_wait = 0.0; _hp_lag = maxf(float(u.hp) / u.max_hp, move_toward(_hp_lag, float(u.hp) / u.max_hp, d * 0.45))
	else: _dead_wait += d
	_prompt_t -= d
	if _prompt_t <= 0.0:
		_prompt_t = 0.15; _prompt_vehicle = u.nearest_vehicle() if u and u.vehicle == null and u.has_method("nearest_vehicle") else null
	var c := _controller(); var spectating: bool = team < 0 or (c != null and bool(Kit.g(c, "spectating", false)))
	var want: bool = u == null and not bool(m.over) and not spectating and (not m.has_method("player_may_deploy") or m.player_may_deploy()) and bool(Kit.g(m, "started", true)) and (_dead_wait > 2.2 or _my_deaths == 0 or _map_open)
	if want != spawn.visible:
		spawn.visible = want
		if want: spawn.open()
	var hold := InputMap.has_action("scoreboard") and Input.is_action_pressed("scoreboard"); _board.visible = hold and not spawn.visible
	if c and "ui_blocked" in c: c.ui_blocked = spawn.visible or bool(Kit.g(m, "menu_open", false)) or (_map_open and u != null and false)
	_overlay_update(u, c); queue_redraw()

func _unhandled_input(e: InputEvent) -> void:
	if InputMap.has_action("map") and e.is_action_pressed("map") and not spawn.visible: _map_open = not _map_open; Bus.ui_sound.emit("click"); get_viewport().set_input_as_handled()

func _overlay_update(u: Object, c: Object) -> void:
	var low := 0.0
	if u: low = clampf(1.0 - (float(u.hp) / u.max_hp) / 0.35, 0.0, 1.0)
	_omat.set_shader_parameter("asp", size.x / maxf(size.y, 1.0)); _omat.set_shader_parameter("low", low); _omat.set_shader_parameter("hurt", _hurt); _omat.set_shader_parameter("scope", 1.0 if u and _scoped(u, c) else 0.0); _omat.set_shader_parameter("veil", 1.0 if u and bool(Kit.g(u, "cloaked", false)) else 0.0)
	_overlay.visible = u != null

func _scoped(u: Object, c: Object) -> bool:
	if c and "scoped" in c: return c.scoped
	var w: Dictionary = u.current_weapon(); return bool(u.aiming) and not w.is_empty() and float(w.def.zoom) >= 3.0

# ---- events ----
func _is_me(o: Variant) -> bool:
	if o == null or not is_instance_valid(o): return false
	var u := me()
	if u and (o == u or (u.vehicle != null and o == u.vehicle)): return true
	return bool(Kit.g(o, "is_player", false))
func _name(o: Variant) -> String:
	if o == null or not is_instance_valid(o): return ""
	if _is_me(o) and "class_id" in o: return "You"
	var n: String = Kit.g(o, "unit_name", ""); return n if n != "" else str(Kit.g(o, "def", {}).get("name", ""))
func _on_killed(u, killer, weapon_id) -> void:
	var k: Variant = killer if killer != null and is_instance_valid(killer) else null; var mine := _is_me(k); var is_us: bool = bool(u.is_player)
	var wn: String = Data.WEAPONS[weapon_id].name if Data.WEAPONS.has(weapon_id) else str(OTHER_CAUSES.get(weapon_id, ""))
	_push_feed(_name(k) if k != null and k != u else "", _name(u), int(k.team) if k != null else -1, int(u.team), wn, mine or is_us)
	if is_us:
		_my_deaths += 1; _dead_wait = 0.0; _map_open = false; _killer_text = "Lost to the field" if k == null or k == u else "Brought down by %s%s" % [_name(k), "" if wn == "" else ", " + wn]
	elif mine and u.team != team: _my_kills += 1; _hit_t = 0.0; _hit_kill = true; _call = {"text": "%s down" % _name(u), "t": 0.0}; Bus.ui_sound.emit("kill")
	_tally()
func _push_feed(a: String, b: String, ta: int, tb: int, w: String, mine: bool) -> void:
	_feed.append({"a": a, "b": b, "ca": _bright(ta), "cb": _bright(tb), "w": w, "t": 0.0, "mine": mine})
	if _feed.size() > 6: _feed.pop_front()
func _on_damaged(u, amount, attacker, _w, _pos) -> void:
	if bool(u.is_player):
		_hurt = minf(1.0, _hurt + 0.25 + float(amount) / 120.0)
		if attacker != null and is_instance_valid(attacker) and attacker != u: _hits.append({"from": attacker.global_position, "t": 0.0, "amount": float(amount)}); if _hits.size() > 6: _hits.pop_front()
	elif _is_me(attacker) and u.team != team: _marks[u.get_instance_id()] = _t; if u.alive: _hit_t = 0.0; _hit_kill = false; Bus.ui_sound.emit("hit")
func _on_vehicle_damaged(v, _a, attacker) -> void:
	if _is_me(attacker) and v.team != team: _hit_t = 0.0; _hit_kill = false; Bus.ui_sound.emit("hit")
	var u := me()
	if u and u.vehicle == v: _hurt = minf(0.6, _hurt + 0.15)
func _on_vehicle_destroyed(v, killer) -> void:
	_push_feed(_name(killer), str(v.def.name), int(Kit.g(killer, "team", -1)) if killer != null else -1, int(v.team), "wrecked", _is_me(killer))
	if _is_me(killer) and v.team != team: _hit_t = 0.0; _hit_kill = true; _call = {"text": "%s destroyed" % v.def.name, "t": 0.0}; Bus.ui_sound.emit("kill")
func _on_shot(shooter, _w, _p, _d) -> void:
	if shooter != null and is_instance_valid(shooter) and int(Kit.g(shooter, "team", -1)) != team: _marks[shooter.get_instance_id()] = _t
func _on_announce(text, t) -> void:
	if t != -1 and team >= 0 and t != team: return
	if _msgs.size() > 0 and _msgs[-1].text == text: _msgs[-1].t = minf(_msgs[-1].t, 0.4); return
	_msgs.append({"text": text, "t": 0.0, "col": Kit.CHALK}); if _msgs.size() > 3: _msgs.pop_front()
func _on_tickets(t, _n) -> void: _ticket_flash[t] = 1.0
func _on_captured(post, t) -> void:
	var u := me()
	if u and t == team and u.global_position.distance_to(post.global_position) <= post.radius + 0.5: _my_caps += 1; _call = {"text": "Post taken", "t": 0.0}; _tally()
func _on_spawned(u) -> void: if bool(u.is_player): _hp_lag = 1.0; _hits.clear(); _hurt = 0.0; _map_open = false
func _tally() -> void: Kit.last_match.merge({"kills": _my_kills, "deaths": _my_deaths, "captures": _my_caps}, true)
func _on_ended(r) -> void: _result = r; _tally(); _map_open = false

# ---- drawing ----
var draw_ms := 0.0  ## last HUD draw cost, for tests
func _draw() -> void:
	if not is_instance_valid(m) or spawn.visible: return
	var t0 := Time.get_ticks_usec(); _paint(); draw_ms = (Time.get_ticks_usec() - t0) / 1000.0
func _paint() -> void:
	var u := me(); var c := _controller(); var scoped: bool = u != null and _scoped(u, c)
	if u or team < 0: _world_marks(u, scoped)
	if not scoped and not _map_open: _friends(u)
	_tickets()
	if _result.is_empty():
		if u:
			_minimap(u)
			if u.vehicle != null and is_instance_valid(u.vehicle): _vehicle_panel(u, u.vehicle)
			else: _soldier_panel(u); _weapon_panel(u)
			if not scoped: _crosshair(u)
			_target_name(c); _hit_marker(); _damage_arcs(u); _capture_bar(u); _prompts(u)
		elif team >= 0 and not (c != null and bool(Kit.g(c, "spectating", false))): _death_note()
		else: _watch_note(c)
	_feed_draw(); _messages(); _warnings(u, c)
	if _map_open: _big_map()
	if not _result.is_empty(): _end_banner()

## Names over the people on our side of an online battle.
func _friends(u: Object) -> void:
	var cam := _cam(); if cam == null or m.get("net") == null: return
	for o in m.units:
		if not is_instance_valid(o) or not o.alive or o == u or o.person == 0 or (int(o.team) != team and team >= 0): continue
		var p: Vector3 = o.global_position + Vector3.UP * (float(o.def.height) + 0.45 if o.vehicle == null else float(o.vehicle.def.size.y) + 0.9)
		if cam.is_position_behind(p): continue
		var s := cam.unproject_position(p); if not Rect2(Vector2.ZERO, size).has_point(s): continue
		var d := cam.global_position.distance_to(p); Kit.text(self, s, o.unit_name if d < 60.0 else "%s  %d m" % [o.unit_name, roundi(d)], 15, Color(Kit.HOT, 0.95), "bold", 1, 4)

func _tickets() -> void:
	var cx := size.x / 2; var w := minf(330.0, size.x * 0.27); var y := 34.0
	Kit.plate(self, Rect2(cx - w - 62, 10, w * 2 + 124, 78), Color(Kit.TABLE, 0.66), Color(Kit.EDGE, 0.7), 12)
	for t in 2:
		var s := -1.0 if t == 0 else 1.0; var col := _col(t); var frac := clampf(_shown_tickets[t] / _start_tickets[t], 0, 1); var x0 := cx + s * (w + 4); var x1 := cx + s * 20.0
		Kit.emblem(self, m.cfg.factions[t], Vector2(cx + s * (w + 34), y), 14, col.lerp(Color.WHITE, _ticket_flash[t] * 0.7), Color(Kit.TABLE))
		# each side is a fuse that burns inward from the middle toward its own emblem
		draw_line(Vector2(x0, y + 9), Vector2(x1, y + 9), Color(Kit.EDGE, 0.7), 2.0); var xe := lerpf(x0, x1, frac)
		draw_line(Vector2(x0, y + 9), Vector2(xe, y + 9), col, 6.0); draw_line(Vector2(x0, y + 7.5), Vector2(xe, y + 7.5), col.lightened(0.4), 1.5)
		if frac < 0.995: var f := 0.8 + 0.2 * sin(_t * 17.0 + t); draw_circle(Vector2(xe, y + 9), 9.0 * f + _ticket_flash[t] * 5.0, Color(Kit.EMBER, 0.35)); draw_circle(Vector2(xe, y + 9), 4.0 * f + _ticket_flash[t] * 2.0, Kit.HOT)
		var urgent: bool = int(m.tickets[t]) <= 25; var tc: Color = Kit.CHALK if not urgent else Kit.CHALK.lerp(Kit.EMBER, 0.5 + 0.5 * sin(_t * 6)); var str_ := str(maxi(0, int(m.tickets[t])))
		var tw := Kit.font("num").get_string_size(str_, 0, -1, 27).x; Kit.text(self, Vector2(x0 if t == 0 else x0 - tw, y + 2), str_, 27, tc, "num", 0, 4)
		if t == team: Kit.text(self, Vector2(x0 + s * -tw + s * -12 - (0.0 if t == 0 else 22.0), y + 0), "You", 13, Kit.MUTED)
	var n: int = m.posts.size(); var gap := minf(38.0, (w * 2) / maxf(n, 1)); var sorted: Array = m.posts
	for i in n: _post_token(sorted[i], Vector2(cx + (i - (n - 1) / 2.0) * gap, 67), 10.5)

## Round brass-rimmed token with the post letter; a rim fills as it is captured.
func _post_token(p: Object, c: Vector2, r: float, alpha := 1.0) -> void:
	var col := _col(int(p.team)); draw_circle(c, r + 2.0, Color(0, 0, 0, 0.55 * alpha)); draw_circle(c, r, Color(col.darkened(0.5) if int(p.team) >= 0 else Color("4a5258"), alpha))
	draw_arc(c, r, 0, TAU, 28, Color(col, alpha), 1.8, true)
	var letter := char(65 + maxi(0, m.posts.find(p))); Kit.text(self, c + Vector2(0, r * 0.46), letter, int(r * 1.35), Color(Kit.CHALK, alpha), "bold", 1, 3)
	if float(p.progress) > 0.01 and int(p.capturing_team) >= 0:
		var pc := _bright(int(p.capturing_team)); var taking: bool = int(p.team) < 0; draw_arc(c, r + 2.5, -PI / 2, -PI / 2 + TAU * (float(p.progress) if taking else 1.0 - float(p.progress)), 28, Color(pc if taking else col, alpha), 3.0, true)
	if bool(p.contested) and fmod(_t, 0.6) < 0.35: draw_arc(c, r + 3.5, 0, TAU, 28, Color(Kit.HOT, alpha), 2.5, true)

func _soldier_panel(u: Object) -> void:
	var o := Vector2(26, size.y - 116); Kit.plate(self, Rect2(o, Vector2(304, 92)), Color(Kit.TABLE, 0.68)); var fc := _col(int(u.team))
	draw_circle(o + Vector2(40, 46), 27, Data.FACTIONS[u.faction].dark); draw_arc(o + Vector2(40, 46), 27, 0, TAU, 36, fc, 2, true); Kit.role_icon(self, u.def.role, o + Vector2(40, 46), 14, Kit.CHALK)
	var f := clampf(float(u.hp) / u.max_hp, 0, 1); var hc := Kit.CHALK if f > 0.35 else Kit.EMBER.lerp(Kit.HOT, 0.5 + 0.5 * sin(_t * 8)); Kit.text(self, o + Vector2(80, 30), u.def.name, 15, Kit.MUTED, "bold")
	var hp := str(ceili(maxf(u.hp, 0))); Kit.text(self, o + Vector2(292 - Kit.font("num").get_string_size(hp, 0, -1, 30).x, 33), hp, 30, hc, "num"); _notched(Rect2(o + Vector2(80, 41), Vector2(212, 13)), f, _hp_lag, hc, 8)
	var e := clampf(float(u.energy) / 100.0, 0, 1); draw_line(o + Vector2(80, 64), o + Vector2(292, 64), Color(Kit.EDGE, 0.8), 3); draw_line(o + Vector2(80, 64), o + Vector2(80 + 212 * e, 64), Kit.BRASS if e > 0.25 else Kit.COAL, 3)
	if bool(u.is_hero): Kit.text(self, o + Vector2(80, 82), "Hero", 13, Kit.EMBER, "bold")
	elif u.crouching: Kit.text(self, o + Vector2(80, 82), "Crouched", 13, Kit.MUTED)
	if bool(u.cloaked): Kit.text(self, o + Vector2(160, 82), "Veiled", 13, Color("d9a8ff"), "bold")
	# ability dial and charges sit to the right
	var a := o + Vector2(344, 58); var cd: float = maxf(float(u.def.cooldown), 0.01); var left := maxf(0.0, float(u.ability_ready_at) - float(m.elapsed)); var ready := left <= 0.0
	draw_circle(a, 31, Color(Kit.TABLE, 0.75)); draw_arc(a, 28, 0, TAU, 40, Color(Kit.EDGE, 0.9), 4, true); draw_arc(a, 28, -PI / 2, -PI / 2 + TAU * clampf(1.0 - left / cd, 0, 1), 40, Kit.EMBER if ready else Kit.BRASS.darkened(0.2), 4, true)
	Kit.ability_icon(self, u.def.ability, a, 13, Kit.HOT if ready else Color(Kit.MUTED, 0.55))
	if not ready: Kit.text(self, a + Vector2(0, 7), str(ceili(left)), 20, Kit.CHALK, "num", 1, 5)
	_key(a + Vector2(0, 38), "F")
	if int(u.def.grenades) > 0:
		var g := a + Vector2(72, 0); draw_circle(g, 31, Color(Kit.TABLE, 0.75)); draw_arc(g, 28, 0, TAU, 40, Color(Kit.EDGE, 0.9), 2, true); var has := int(u.grenades) > 0; draw_circle(g + Vector2(-5, 2), 9, Kit.BRASS if has else Kit.FAINT); draw_line(g + Vector2(-1, -7), g + Vector2(5, -13), Kit.HOT if has else Kit.FAINT, 3); Kit.text(self, g + Vector2(14, 9), str(int(u.grenades)), 22, Kit.CHALK if has else Kit.FAINT, "num", 1, 4); _key(g + Vector2(0, 38), "G")

func _key(c: Vector2, k: String) -> void:
	k = _pad_name(k)
	var w := maxf(18.0, Kit.font("bold").get_string_size(k, 0, -1, 12).x + 10); draw_colored_polygon(Kit.cut_rect(Rect2(c - Vector2(w / 2, 9), Vector2(w, 17)), 4), Color(Kit.PLANK, 0.95)); Kit.outline(self, Kit.cut_rect(Rect2(c - Vector2(w / 2, 9), Vector2(w, 17)), 4), Kit.EDGE, 1); Kit.text(self, c + Vector2(0, 4), k, 12, Kit.CHALK, "bold", 1)

## Bar cut from segments, with a lagging strip showing what was just lost.
func _notched(r: Rect2, f: float, lag: float, col: Color, n: int) -> void:
	lag = clampf(lag, 0.0, 1.0); draw_rect(r, Color("090c0e")); if lag > f: draw_rect(Rect2(r.position, Vector2(r.size.x * lag, r.size.y)), Color(Kit.COAL, 0.85))
	draw_rect(Rect2(r.position, Vector2(r.size.x * f, r.size.y)), col.darkened(0.1)); draw_rect(Rect2(r.position, Vector2(r.size.x * f, 3)), col.lightened(0.3))
	for i in range(1, n): var x := r.position.x + r.size.x * i / n; draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), Color("090c0e"), 2)
	draw_rect(r.grow(1), Color(Kit.EDGE, 0.9), false, 1)

func _weapon_panel(u: Object) -> void:
	var w: Dictionary = u.current_weapon(); if w.is_empty(): return
	var o := Vector2(size.x - 296, size.y - 116); Kit.plate(self, Rect2(o, Vector2(270, 92)), Color(Kit.TABLE, 0.68)); var d: Dictionary = w.def; var rx := o.x + 256; var unlimited: bool = int(d.mag) == 0
	Kit.text(self, o + Vector2(14, 25), d.name, 16, Kit.CHALK, "bold")
	var rel := 1.0; if float(w.reloading_until) > float(m.elapsed): rel = clampf(1.0 - (float(w.reloading_until) - float(m.elapsed)) / maxf(float(d.reload), 0.01), 0, 1)
	if unlimited: Kit.text(self, o + Vector2(14, 58), "No reload needed", 14, Kit.MUTED)
	else:
		var res := "/ %d" % int(w.reserve); var rw := Kit.font("num").get_string_size(res, 0, -1, 22).x; Kit.text(self, Vector2(rx - rw, o.y + 58), res, 22, Kit.MUTED if int(w.reserve) > 0 else Kit.COAL.lightened(0.2), "num"); var mag := str(int(w.mag)); var low: bool = int(w.mag) <= ceili(int(d.mag) * 0.25)
		Kit.text(self, Vector2(rx - rw - 10 - Kit.font("num").get_string_size(mag, 0, -1, 46).x, o.y + 60), mag, 46, Kit.EMBER if low else Kit.CHALK, "num")
		var bx := o.x + 14; var bw := 242.0; var n := int(d.mag)
		if rel < 1.0: draw_line(Vector2(bx, o.y + 73), Vector2(bx + bw, o.y + 73), Color(Kit.EDGE, 0.7), 5); draw_line(Vector2(bx, o.y + 73), Vector2(bx + bw * rel, o.y + 73), Kit.HOT, 5); Kit.text(self, o + Vector2(14, 56), "Reloading", 14, Kit.HOT, "bold")
		elif n <= 30:
			for i in n: draw_line(Vector2(bx + bw * i / n + 1, o.y + 73), Vector2(bx + bw * (i + 1) / n - 1.5, o.y + 73), d.color if i < int(w.mag) else Color(Kit.EDGE, 0.5), 5)
		else: draw_line(Vector2(bx, o.y + 73), Vector2(bx + bw, o.y + 73), Color(Kit.EDGE, 0.6), 5); draw_line(Vector2(bx, o.y + 73), Vector2(bx + bw * int(w.mag) / n, o.y + 73), d.color, 5)
	if u.weapons.size() > 1:
		var other: Dictionary = u.weapons[(int(u.weapon_index) + 1) % u.weapons.size()]; var s := "%s  %d" % [other.def.name, int(other.mag)]; Kit.text(self, Vector2(size.x - 26 - Kit.font().get_string_size(s, 0, -1, 14).x, o.y - 10), s, 14, Kit.CHALK, "body", 0, 2)

func _vehicle_panel(u: Object, v: Object) -> void:
	var o := Vector2(26, size.y - 116); Kit.plate(self, Rect2(o, Vector2(380, 92)), Color(Kit.TABLE, 0.7)); var f := clampf(float(v.hp) / v.max_hp, 0, 1); var hc := Kit.CHALK if f > 0.3 else Kit.EMBER.lerp(Kit.HOT, 0.5 + 0.5 * sin(_t * 8)); var seat: int = v.seat_of(u) if v.has_method("seat_of") else int(u.seat)
	draw_circle(o + Vector2(40, 46), 27, Data.FACTIONS[v.def.faction].dark); draw_arc(o + Vector2(40, 46), 27, 0, TAU, 36, _col(int(v.team)), 2, true); Kit.role_icon(self, v.def["class"], o + Vector2(40, 48), 15, Kit.CHALK)
	Kit.text(self, o + Vector2(80, 30), v.def.name, 16, Kit.CHALK, "bold"); var hp := str(ceili(maxf(v.hp, 0))); Kit.text(self, o + Vector2(366 - Kit.font("num").get_string_size(hp, 0, -1, 30).x, 33), hp, 30, hc, "num"); _notched(Rect2(o + Vector2(80, 41), Vector2(286, 13)), f, f, hc, 12)
	for i in v.seats.size():
		var c := o + Vector2(90 + i * 24, 72); var s: Variant = v.seats[i]; var there: bool = s != null and is_instance_valid(s); draw_circle(c, 8, Color("090c0e")); if there: draw_circle(c, 6, Kit.EMBER if s == u else _bright(int(v.team)))
		draw_arc(c, 8, 0, TAU, 20, Kit.EDGE, 1.5, true)
	Kit.text(self, o + Vector2(80 + v.seats.size() * 24 + 14, 77), "Driving" if seat == 0 else "Gunner", 14, Kit.MUTED)
	if v.has_method("speed_now"): var sp := "%d m/s" % roundi(absf(v.speed_now())); Kit.text(self, o + Vector2(366 - Kit.font("num").get_string_size(sp, 0, -1, 18).x, 78), sp, 18, Kit.BRASS, "num")
	var ox := size.x - 296; Kit.plate(self, Rect2(ox, size.y - 116, 270, 92), Color(Kit.TABLE, 0.68)); var guns: Array = v.def.guns if seat == 0 else [v.def.gunner]; var y := size.y - 90.0; var keys := ["Left mouse", "Right mouse"]
	for i in guns.size():
		if str(guns[i]) != "": Kit.text(self, Vector2(ox + 14, y), Data.WEAPONS[guns[i]].name, 16, Kit.CHALK, "bold"); Kit.text(self, Vector2(ox + 256 - Kit.font().get_string_size(keys[i], 0, -1, 13).x, y), keys[i], 13, Kit.MUTED); y += 22
	var tip := "E to leave" if v.def.move != "flyer" else "Space up, C down, E to leave when landed"; Kit.text(self, Vector2(ox + 14, size.y - 34), tip, 13, Kit.MUTED); var cc := size / 2; draw_arc(cc, 17, 0, TAU, 40, Color(Kit.CHALK, 0.85), 1.6, true); draw_circle(cc, 2, Kit.HOT)
	for i in 4: var dv := Vector2.from_angle(PI / 2 * i); draw_line(cc + dv * 17, cc + dv * 25, Color(Kit.CHALK, 0.85), 1.6)

func _crosshair(u: Object) -> void:
	var w: Dictionary = u.current_weapon(); if w.is_empty(): return
	var cam := _cam(); var fov := cam.fov if cam else 75.0; var sm: float = u.spread_mult() if u.has_method("spread_mult") else 1.0
	var want := clampf(tan(deg_to_rad(float(w.def.spread) * sm)) / tan(deg_to_rad(fov * 0.5)) * size.y * 0.5, 3.0, 90.0); _spread = lerpf(_spread, want, 0.3); var c := size / 2; var col := Kit.CHALK; var ct := _controller(); var tgt: Variant = Kit.g(ct, "aim_target") if ct else null
	if tgt != null and is_instance_valid(tgt) and int(Kit.g(tgt, "team", -1)) >= 0: col = Kit.EMBER if int(tgt.team) != team else _bright(team)
	if u.sprinting: col.a = 0.35
	var shadow := Color(0, 0, 0, 0.5 * col.a); var r := _spread + 3.0
	if w.def.kind == "melee":
		for s: float in [-1.0, 1.0]: draw_arc(c, 20, PI / 2 + s * 0.5 + (0.0 if s > 0 else PI), PI / 2 + s * 0.5 + (0.0 if s > 0 else PI) + 1.1, 12, col, 2.5, true)
		draw_circle(c, 2, col); return
	if int(w.def.pellets) > 4 or w.def.kind == "beam": # wide cone: bracketed ring
		for i in 4: var a := PI / 4 + i * PI / 2; draw_arc(c, r + 1, a - 0.45, a + 0.45, 12, shadow, 4, true); draw_arc(c, r + 1, a - 0.45, a + 0.45, 12, col, 2, true)
		draw_circle(c, 1.8, col); return
	# three struts and a dot: reads apart from a plain cross at any background
	for a: float in [PI / 2, PI * 7 / 6, -PI / 6]:
		var dv := Vector2(cos(a), sin(a)); draw_line(c + dv * r, c + dv * (r + 10), shadow, 4.5); draw_line(c + dv * r, c + dv * (r + 9), col, 2.2)
	draw_circle(c, 2.6, shadow); draw_circle(c, 1.6, col)
	if float(w.def.gravity) > 0.0: # drop ladder for lobbed shots
		for i in range(1, 4): var yy := c.y + 26.0 * i + 8; draw_line(Vector2(c.x - 9 + i * 2, yy), Vector2(c.x + 9 - i * 2, yy), Color(col, col.a * 0.7), 1.6)

func _target_name(c: Object) -> void:
	if c == null: return
	var t: Variant = Kit.g(c, "aim_target"); if t == null or not is_instance_valid(t) or t == me() or bool(Kit.g(t, "cloaked", false)) or not bool(Kit.g(t, "alive", false)): return
	var tm := int(Kit.g(t, "team", -1)); var col := _bright(tm) if tm >= 0 else Kit.NEUTRAL; var p := size / 2 + Vector2(0, 68); Kit.text(self, p, _name(t), 15, col, "bold", 1, 4); var f := clampf(float(t.hp) / maxf(float(t.max_hp), 1), 0, 1); draw_line(p + Vector2(-36, 9), p + Vector2(36, 9), Color(0, 0, 0, 0.6), 5); draw_line(p + Vector2(-35, 9), p + Vector2(-35 + 70 * f, 9), col, 3)

func _hit_marker() -> void:
	if _hit_t < 0.28:
		var a := 1.0 - _hit_t / 0.28; var c := size / 2; var col := Color(Kit.HOT if _hit_kill else Kit.CHALK, a); var r := (13.0 if _hit_kill else 9.0) + 5.0 * (1.0 - a)
		for i in 4: var dv := Vector2.from_angle(PI / 4 + PI / 2 * i); draw_line(c + dv * r, c + dv * (r + (11 if _hit_kill else 7)), col, 3.5 if _hit_kill else 2.2, true)
	if not _call.is_empty(): var a := clampf((1.8 - _call.t) * 2.0, 0, 1); Kit.text(self, size / 2 + Vector2(0, 116), _call.text, 18, Color(Kit.HOT, a), "bold", 1, 4)

func _damage_arcs(u: Object) -> void:
	var cam := _cam(); if cam == null: return
	var f := -cam.global_basis.z; var cy := atan2(f.x, -f.z)
	for h in _hits: var d: Vector3 = h.from - u.global_position; var a := atan2(d.x, -d.z) - cy - PI / 2; var al := clampf(1.6 - h.t, 0, 1); var w := clampf(0.22 + h.amount / 200.0, 0.22, 0.6); var c := size / 2; draw_arc(c, 118, a - w, a + w, 16, Color(Kit.COAL.lightened(0.12), al * 0.95), 8, true); draw_arc(c, 124, a - w * 0.6, a + w * 0.6, 12, Color(Kit.HOT, al), 2.5, true)

func _capture_bar(u: Object) -> void:
	if u.vehicle != null: return
	for p in m.posts:
		var d: Vector3 = p.global_position - u.global_position
		if absf(d.y) > 5.0 or Vector2(d.x, d.z).length() > float(p.radius): continue
		var ours: bool = int(p.team) == team; var pr := float(p.progress); if ours and pr < 0.01 and not bool(p.contested): return
		var c := Vector2(size.x / 2, size.y - 172); Kit.plate(self, Rect2(c - Vector2(170, 32), Vector2(340, 58)), Color(Kit.TABLE, 0.78)); var txt: String
		if bool(p.contested): txt = "%s is contested" % p.post_name
		elif ours: txt = "Holding %s" % p.post_name
		elif int(p.team) >= 0: txt = "Clearing %s" % p.post_name
		else: txt = "Taking %s" % p.post_name if int(p.capturing_team) == team else "Losing %s" % p.post_name
		_post_token(p, c + Vector2(-142, -3), 14); Kit.text(self, c + Vector2(-112, -8), txt, 16, Kit.HOT if bool(p.contested) else Kit.CHALK, "bold"); var base := _col(int(p.team)); var top := _bright(int(p.capturing_team)) if int(p.capturing_team) >= 0 else base; var x := c.x - 112; var y := c.y + 9; draw_line(Vector2(x, y), Vector2(x + 268, y), Color("090c0e"), 9)
		var taking: bool = int(p.team) < 0; var fill := pr if taking else 1.0 - pr; var tip := Vector2(x + 268 * fill, y)
		draw_line(Vector2(x, y), tip, top if taking else base, 7); draw_line(Vector2(x, y - 2.5), tip - Vector2(0, 2.5), (top if taking else base).lightened(0.4), 1.5)
		if pr > 0.0: draw_circle(tip, 9, Color(Kit.EMBER, 0.35)); draw_circle(tip, 5, Kit.HOT)
		return

func _prompts(u: Object) -> void:
	if _prompt_vehicle != null and is_instance_valid(_prompt_vehicle) and u.vehicle == null:
		var s := "Climb into %s" % _prompt_vehicle.def.name; var w := Kit.font("bold").get_string_size(s, 0, -1, 17).x; var c := Vector2(size.x / 2 - w / 2, size.y * 0.71); _key(c - Vector2(18, 5), "E"); Kit.text(self, c, s, 17, Kit.CHALK, "bold", 0, 4)

func _world_marks(u: Object, scoped: bool) -> void:
	var cam := _cam(); if cam == null: return
	var from := cam.global_position; var sz := size
	if bool(Settings.value("enemy_marks")) and not _map_open:
		var placed: Array = [] # nearest first; a farther post hidden behind a nearer one is dropped
		var order: Array = m.posts.duplicate(); order.sort_custom(func(a, b): return from.distance_squared_to(a.global_position) < from.distance_squared_to(b.global_position))
		for p in order:
			var w: Vector3 = p.global_position + Vector3.UP * 7.6; if cam.is_position_behind(w): continue
			var s := cam.unproject_position(w); if s.x < 20 or s.x > sz.x - 20: continue
			var dist := from.distance_to(p.global_position); if dist < 16.0: continue
			s.y = clampf(s.y, 158, sz.y - 210); var clash := false
			for q: Vector2 in placed: if absf(q.x - s.x) < 34.0 and absf(q.y - s.y) < 40.0: clash = true
			if clash: continue
			placed.append(s); var centre := clampf((s.distance_to(sz / 2) - 60) / 120.0, 0.25, 1.0); _post_token(p, s, 11, 0.92 * centre); Kit.text(self, s + Vector2(0, 28), "%d m" % roundi(dist), 13, Color(Kit.CHALK, centre), "num", 1, 2)
	for o in m.units:
		if not is_instance_valid(o) or not o.alive or o == u or o.vehicle != null: continue
		var d2: float = from.distance_squared_to(o.global_position); var friend: bool = int(o.team) == team; var revealed := _revealed(o)
		if (friend or team < 0) and d2 > 3600.0 or (not friend and team >= 0 and not revealed): continue
		var hp: Vector3 = o.global_position + Vector3.UP * (float(o.def.height) + 0.45); if cam.is_position_behind(hp): continue
		var s := cam.unproject_position(hp); if not Rect2(Vector2.ZERO, sz).has_point(s): continue
		var near := clampf(1.0 - d2 / 3600.0, 0.25, 0.9); var k := 5.0 if not o.is_hero else 8.0; var col := Color(_bright(int(o.team)), near)
		if friend or team < 0: draw_colored_polygon(PackedVector2Array([s + Vector2(-k, -k), s + Vector2(k, -k), s]), col); if o.is_hero: Kit.role_icon(self, "hero", s + Vector2(0, -17), 7, Color(Kit.HOT, near))
		elif scoped or revealed: draw_arc(s + Vector2(0, -5), 6, 0, TAU, 14, Color(Kit.EMBER, 0.95), 2, true)

## Survey-marked enemies: the combat side may set any of these buffs on a unit.
## Nhar trait: enemies close by are heard through walls.
func _hears(o: Object) -> bool:
	var me = m.player if m and "player" in m else null
	return me != null and is_instance_valid(me) and me.alive and me.mods.has("sense") and int(o.get("team")) != int(me.team) and me.global_position.distance_to(o.global_position) < float(me.mods.sense)
func _revealed(o: Object) -> bool:
	if _hears(o): return true
	var b: Dictionary = Kit.g(o, "buffs", {}); if b.is_empty(): return false
	for k in ["revealed", "marked", "scanned"]:
		if b.has(k): return not o.has_method("has_buff") or o.has_buff(k)
	return false
func enemy_visible(o: Object) -> bool:
	if bool(Kit.g(o, "cloaked", false)): return false
	return _revealed(o) or _t - float(_marks.get(o.get_instance_id(), -99.0)) < 1.6

## What the maps show: anyone in sight, and the last few of an army so that nobody has to search for them.
func _on_map(o: Object) -> bool:
	return enemy_visible(o) or (int(o.team) >= 0 and int(m.tickets[int(o.team)]) <= 5)

func _minimap(u: Object) -> void:
	var c := Vector2(MINI_R + 28, MINI_R + 28); var cam := _cam(); var f := -cam.global_basis.z if cam else Vector3.FORWARD; var rot := atan2(f.x, -f.z); var pos: Vector3 = u.global_position
	draw_circle(c, MINI_R + 8, Color(0, 0, 0, 0.5)); draw_circle(c, MINI_R + 5, Kit.PLANK); draw_circle(c, MINI_R, Color("161b1f"))
	if overhead.get("tex") != null:
		var pts := PackedVector2Array(); var uv := PackedVector2Array(); var h: float = overhead.half * 2.0; var oc: Vector2 = overhead.center
		for i in 40: var a := TAU * i / 40.0; var v := Vector2(cos(a), sin(a)); pts.append(c + v * MINI_R); var w := v.rotated(rot) * MINI_RANGE + Vector2(pos.x, pos.z); uv.append((w - oc) / h + Vector2(0.5, 0.5))
		draw_colored_polygon(pts, Color(0.78, 0.81, 0.84), uv, overhead.tex)
	var to := func(w: Vector3) -> Vector2: return (Vector2(w.x - pos.x, w.z - pos.z) / MINI_RANGE * MINI_R).rotated(-rot)
	for v in m.vehicles:
		if not is_instance_valid(v) or not v.alive: continue
		var q: Vector2 = to.call(v.global_position); if q.length() > MINI_R - 6: continue
		var manned := false
		for s in v.seats: if s != null and is_instance_valid(s): manned = true
		if manned and int(v.team) != team and not _on_map(v): continue
		draw_circle(c + q, 7, Color(0, 0, 0, 0.55)); Kit.role_icon(self, v.def["class"], c + q, 6, _bright(int(v.team)) if manned else Kit.NEUTRAL)
	for o in m.units:
		if not is_instance_valid(o) or not o.alive or o == u or o.vehicle != null: continue
		var friend: bool = int(o.team) == team; if not friend and not _on_map(o): continue
		var q: Vector2 = to.call(o.global_position); if q.length() > MINI_R - 4: continue
		draw_circle(c + q, 4.2, Color(0, 0, 0, 0.6)); draw_circle(c + q, 3.0 if not o.is_hero else 4.5, _bright(int(o.team)))
	for p in m.posts:
		var q: Vector2 = to.call(p.global_position); var far := q.length() > MINI_R - 10; if far: q = q.normalized() * (MINI_R - 4)
		_post_token(p, c + q, 7.0 if far else 9.0)
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -9), c + Vector2(6, 7), c + Vector2(0, 3), c + Vector2(-6, 7)]), Kit.HOT); draw_arc(c, MINI_R + 3, 0, TAU, 64, Kit.BRASS.darkened(0.25), 5, true); draw_arc(c, MINI_R, 0, TAU, 64, Color(0, 0, 0, 0.6), 1.5, true)
	for i in 8: var a := -PI / 2 - rot + i * PI / 4; draw_circle(c + Vector2.from_angle(a) * (MINI_R + 3), 1.8, Kit.TABLE)
	var na := -PI / 2 - rot; var np := c + Vector2.from_angle(na) * (MINI_R + 3); draw_circle(np, 8, Kit.TABLE); Kit.text(self, np + Vector2(0, 4.5), "N", 12, Kit.HOT, "bold", 1)

## Square overhead map. Used by M and by the deploy screen (which passes its own rect and canvas).
func map_point(w: Vector3, r: Rect2) -> Vector2:
	if overhead.is_empty(): return r.get_center()
	return r.position + ((Vector2(w.x, w.z) - overhead.center) / (overhead.half * 2.0) + Vector2(0.5, 0.5)) * r.size
func draw_map(ci: CanvasItem, r: Rect2) -> void:
	ci.draw_rect(r.grow(12), Color(0, 0, 0, 0.45)); ci.draw_rect(r.grow(9), Kit.PLANK); ci.draw_rect(r, Color("161b1f"))
	if overhead.get("tex") != null: ci.draw_texture_rect(overhead.tex, r, false, Color(0.86, 0.89, 0.92))
	for i in range(1, 6): var k := i / 6.0; ci.draw_line(r.position + Vector2(r.size.x * k, 0), r.position + Vector2(r.size.x * k, r.size.y), Color(0.75, 0.82, 0.86, 0.10), 1); ci.draw_line(r.position + Vector2(0, r.size.y * k), r.position + Vector2(r.size.x, r.size.y * k), Color(0.75, 0.82, 0.86, 0.10), 1)
	for v in m.vehicles:
		if is_instance_valid(v) and v.alive: var q := map_point(v.global_position, r); if r.has_point(q) and (int(v.team) == team or _on_map(v) or team < 0): ci.draw_circle(q, 9, Color(0, 0, 0, 0.55)); Kit.role_icon(ci, v.def["class"], q, 7, _bright(int(v.team)))
	for o in m.units:
		if not is_instance_valid(o) or not o.alive or o.vehicle != null: continue
		if int(o.team) != team and team >= 0 and not _on_map(o): continue
		var q := map_point(o.global_position, r); if r.has_point(q): ci.draw_circle(q, 5, Color(0, 0, 0, 0.6)); ci.draw_circle(q, 3.6, Kit.HOT if o.is_player else (Color.WHITE if o.person != 0 else _bright(int(o.team))))
	ci.draw_rect(r.grow(5), Kit.BRASS.darkened(0.25), false, 2)
	for p: Vector2 in [r.position + Vector2(-5, -5), Vector2(r.end.x + 5, r.position.y - 5), r.end + Vector2(5, 5), Vector2(r.position.x - 5, r.end.y + 5)]: ci.draw_circle(p, 6, Kit.BRASS); ci.draw_circle(p - Vector2(1.5, 1.5), 2, Kit.HOT)
func _big_map() -> void:
	var s := minf(size.y - 190, 520); var r := Rect2(Vector2((size.x - s) / 2, 112), Vector2(s, s)); draw_map(self, r)
	for p in m.posts: var q := map_point(p.global_position, r); _post_token(p, q, 14); Kit.text(self, q + Vector2(0, 32), p.post_name, 14, Kit.CHALK, "bold", 1, 4)
	var u := me(); if u: var q := map_point(u.global_position, r); var dv := Vector2(-sin(u.yaw), -cos(u.yaw)); draw_colored_polygon(PackedVector2Array([q + dv * 13, q + dv.rotated(2.5) * 9, q + dv.rotated(-2.5) * 9]), Kit.HOT)

func _feed_draw() -> void:
	var y := 118.0; var f := Kit.font("bold")
	for e in _feed:
		var al := clampf((FEED_TIME - e.t) * 1.5, 0, 1) * clampf(e.t * 8.0, 0, 1); var wa := f.get_string_size(e.a, 0, -1, 14).x; var wb := f.get_string_size(e.b, 0, -1, 14).x; var mid: String = e.w if e.a != "" else "fell"; var ww := Kit.font().get_string_size(mid, 0, -1, 12).x; var tot := wa + wb + ww + (34 if e.a != "" else 24); var x := size.x - 26 - tot
		draw_colored_polygon(Kit.cut_rect(Rect2(x, y - 15, tot, 21), 5), Color(Kit.TABLE.lerp(Kit.COAL, 0.35) if e.mine else Kit.TABLE, 0.72 * al)); x += 9
		if e.a != "": Kit.text(self, Vector2(x, y), e.a, 14, Color(e.ca, al), "bold"); x += wa + 8
		if e.a != "": Kit.text(self, Vector2(x, y - 1), mid, 12, Color(Kit.MUTED, al)); x += ww + 8; Kit.text(self, Vector2(x, y), e.b, 14, Color(e.cb, al), "bold")
		else: Kit.text(self, Vector2(x, y), e.b, 14, Color(e.cb, al), "bold"); Kit.text(self, Vector2(x + wb + 6, y - 1), mid, 12, Color(Kit.MUTED, al))
		y += 25

func _messages() -> void:
	var y := 120.0
	for i in range(_msgs.size() - 1, -1, -1):
		var e: Dictionary = _msgs[i]; var al := clampf((4.0 - e.t) * 1.6, 0, 1); if al <= 0: continue
		var first := i == _msgs.size() - 1; var fs := 21 if first else 15; var w := Kit.font("title").get_string_size(e.text, 0, -1, fs).x; var grow := clampf(e.t * 5.0, 0, 1)
		if first: draw_line(Vector2(size.x / 2 - w / 2 * grow, y + 9), Vector2(size.x / 2 + w / 2 * grow, y + 9), Color(Kit.EMBER, al), 2); draw_circle(Vector2(size.x / 2 + w / 2 * grow, y + 9), 3.5, Color(Kit.HOT, al))
		Kit.text(self, Vector2(size.x / 2, y), e.text, fs, Color(Kit.CHALK if first else Kit.MUTED, al), "title", 1, 5); y += 32 if first else 23

func _warnings(u: Object, c: Object) -> void:
	if not _result.is_empty(): return
	var left := float(Kit.g(m, "player_oob_left", -1.0))
	if u and left >= 0.0:
		var p := size / 2 + Vector2(0, -96); draw_rect(Rect2(0, p.y - 50, size.x, 88), Color(Color("2a0d08"), 0.72)); Kit.text(self, p, "Turn back to the battle", 32, Kit.HOT, "title", 1, 5); Kit.text(self, p + Vector2(0, 28), "%d seconds left" % ceili(left), 19, Kit.CHALK, "bold", 1, 4)
	if team >= 0:
		var wipe: Array = Kit.g(m, "wipe_left", [-1.0, -1.0]); if float(wipe[team]) >= 0.0: Kit.text(self, Vector2(size.x / 2, size.y * 0.3), "No posts left. Take one within %d seconds" % ceili(wipe[team]), 22, Kit.EMBER, "title", 1, 5)

func _death_note() -> void:
	Kit.text(self, Vector2(size.x / 2, size.y * 0.62), _killer_text, 24, Kit.CHALK, "title", 1, 5)
func _watch_note(c: Object) -> void:
	var s := "Watching. Move to fly the camera" if c == null or not bool(Kit.g(c, "free_camera", false)) else "Free camera. Shift is faster, E returns to the battle view"; Kit.text(self, Vector2(size.x / 2, size.y - 34), s, 15, Kit.MUTED, "body", 1, 4)

func _end_banner() -> void:
	var a := clampf(_ended_t * 1.4, 0, 1); var w := int(_result.get("winner", -1)); var won := w == team; var t := "Victory" if won else "Defeat"; if team < 0: t = "%s prevail" % Data.FACTIONS[m.cfg.factions[w]].name if w >= 0 else "It is over"
	draw_rect(Rect2(0, size.y * 0.36, size.x, 150), Color(Kit.TABLE, 0.82 * a)); var x := size.x * a; draw_line(Vector2(0, size.y * 0.36 + 150), Vector2(x, size.y * 0.36 + 150), Kit.EMBER, 3); draw_circle(Vector2(x, size.y * 0.36 + 150), 7, Kit.HOT)
	Kit.text(self, Vector2(size.x / 2, size.y * 0.36 + 80), t, 64, Color(Kit.CHALK if won or team < 0 else Kit.MUTED, a), "title", 1, 6); Kit.text(self, Vector2(size.x / 2, size.y * 0.36 + 116), "Soldiers left: %d" % (0 if w < 0 else int(m.tickets[w])), 17, Color(Kit.MUTED, a), "body", 1)

const OVERLAY := "
shader_type canvas_item;
uniform float asp = 1.777; uniform float low = 0.0; uniform float hurt = 0.0; uniform float scope = 0.0; uniform float veil = 0.0;
float h(vec2 p){ p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float n(vec2 p){ vec2 i = floor(p), f = fract(p); f = f*f*(3.0-2.0*f); return mix(mix(h(i), h(i+vec2(1,0)), f.x), mix(h(i+vec2(0,1)), h(i+vec2(1,1)), f.x), f.y); }
void fragment(){
	vec2 p = (UV - 0.5) * vec2(asp, 1.0); vec4 c = vec4(0.0);
	float e = max(abs(UV.x - 0.5), abs(UV.y - 0.5)) * 2.0; float nn = n(p * 9.0 + vec2(0.0, TIME * 0.4)) * 0.6 + n(p * 23.0 - vec2(0.0, TIME * 0.9)) * 0.4;
	// the view chars and smoulders from the rim inward as you weaken
	float k = max(low * (0.85 + 0.15 * sin(TIME * 5.0)), hurt * 0.75); float edge = 1.22 - k * 0.42 + (nn - 0.5) * 0.34;
	float ch = smoothstep(edge, edge + 0.16, e); float rim = exp(-abs(e - edge) * 26.0) * step(0.02, k);
	c = vec4(vec3(0.03, 0.025, 0.025) * ch, ch * 0.72 * step(0.01, k)); c.rgb = mix(c.rgb, vec3(0.86, 0.27, 0.08), rim * 0.8); c.a = max(c.a, rim * 0.75 * k);
	if(veil > 0.5){ float v = smoothstep(0.6, 1.1, e); c = mix(c, vec4(0.5, 0.56, 0.68, 1.0), v * 0.28); }
	if(scope > 0.5){ float r = length(p); float m = smoothstep(0.455, 0.462, r); vec4 s = vec4(0.015, 0.02, 0.024, m);
		float ring = smoothstep(0.004, 0.0, abs(r - 0.462)); s.rgb = mix(s.rgb, vec3(0.40, 0.46, 0.50), ring);
		float gx = step(abs(p.x), 0.0009) * step(0.035, abs(p.y)) + step(abs(p.y), 0.0009) * step(0.035, abs(p.x)); float bx = step(abs(p.y), 0.0025) * step(0.2, abs(p.x)) + step(abs(p.x), 0.0025) * step(0.2, p.y);
		float tick = step(abs(p.x), 0.016 - p.y * 0.03) * step(abs(mod(p.y + 0.0225, 0.045) - 0.0225), 0.0010) * step(0.03, p.y) * step(p.y, 0.2);
		float ln = clamp(gx + bx + tick, 0.0, 1.0) * step(r, 0.455); s = mix(s, vec4(0.07, 0.03, 0.01, 0.92), ln); float dotm = smoothstep(0.0034, 0.0022, r); s = mix(s, vec4(1.0, 0.45, 0.1, 1.0), dotm);
		s.a = max(s.a, smoothstep(0.34, 0.455, r) * 0.45); c = mix(c, s, s.a); c.a = max(c.a, s.a); }
	COLOR = c;
}"

## Button prompts follow the device in use.
const PAD_NAMES := {"F": "LB", "G": "RB", "E": "Y", "R": "X", "V": "RS", "M": "Up", "Tab": "Back", "Esc": "Start"}
func _pad_name(k: String) -> String:
	var c := _controller()
	return PAD_NAMES.get(k, k) if c != null and bool(Kit.g(c, "using_pad", false)) else k
