extends Node
## UI test bench. Args after --: --check | --shots=title,instant,... | --hud=<case,...>   Saves shots/ui_<name>.png
const FILES := ["ui_kit", "table_bg", "screen", "settings", "previews", "worlds", "title", "campaign_state", "instant", "campaign", "preview_unit", "model_view", "codex", "loading", "results", "pause", "scoreboard", "spawn_screen", "hud"]
var cur: Node
class FakePost extends Node3D:
	var id := ""; var post_name := ""; var team := -1; var radius := 7.0; var progress := 0.0; var capturing_team := -1; var contested := false; var occupants := [[], []]
class FakeUnit extends "res://scripts/ui/preview_unit.gd":
	var near = null
	func nearest_vehicle(): return near
	func spread_mult() -> float: return 1.2
class FakeVehicle extends CharacterBody3D:
	var vid := "con_tortoise"; var def := {}; var team := 0; var hp := 900.0; var max_hp := 1400.0; var alive := true; var seats := [null, null]; var yaw := 0.0
	func seat_of(u) -> int: return seats.find(u)
	func speed_now() -> float: return 6.4
class FakeControl extends Node:
	var ui_blocked := false; var scoped := false; var spectating := false; var free_camera := false; var aim_target = null
class FakeMatch extends Node3D:
	var cfg := {}; var kit; var units := []; var vehicles := []; var posts := []; var tickets := [150, 150]; var player = null; var controller; var elapsed := 60.0; var over := false; var started := true; var stats := {}; var player_oob_left := -1.0; var wipe_left := [-1.0, -1.0]; var heroes: Array[String] = []
	func hero_available(_t) -> Array[String]: return heroes
	func player_respawn_in() -> float: return 0.0
	func request_player_spawn(c, p): print("DEPLOY ", c, " ", p.post_name); return true
	func player_switch_to_spectate(): controller.spectating = true
	func _process(d): elapsed += d

func arg(k: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + k): return a.trim_prefix("--" + k).trim_prefix("=")
	return ""
func _ready() -> void:
	load("res://scripts/core/input_setup.gd").ensure(); var bad := 0
	for f in FILES:
		var s = load("res://scripts/ui/%s.gd" % f)
		if s == null or not s.can_instantiate(): print("BAD ", f); bad += 1
	print("checked ", FILES.size(), " bad ", bad)
	load("res://scripts/ui/settings.gd").apply(get_tree())
	if DisplayServer.get_name() != "headless": DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED); Engine.max_fps = 60
	for s in arg("shots").split(",", false): await shot_screen(s)
	if arg("flow") != "": await flow_test()
	if arg("hud") != "": await huds(arg("hud").split(",", false))
	get_tree().quit()
func snap(n: String, wait := 0.8) -> void:
	await get_tree().create_timer(wait).timeout; await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://shots/ui_%s.png" % n); print("shot ", n)
func fake_stats() -> Dictionary:
	var st := {}; var nm := ["Bram Pith", "Sorrel Mossend", "Oleander Barkley", "Fenn Rootwell", "Hazel Graftson", "Quill Sapwood", "Gus Bolt", "Marta Grindle", "Dov Ironside", "Ilse Weldon", "Petra Ratchet", "Osk Tonnage"]
	seed(5)
	for i in 32: st[i + 100] = {"name": "You" if i == 3 else nm[(i * 5 + i / 12) % 12], "team": 0 if i < 16 else 1, "kills": randi() % 22, "deaths": randi() % 14, "captures": randi() % 5, "score": randi() % 400, "is_player": i == 3}
	return st
func shot_screen(n: String) -> void:
	var p := n.split(":"); var id := p[0]; var name_ := n.replace(":", "_"); var pl := {}; var C = load("res://scripts/ui/campaign_state.gd")
	var cfg := {"map": "windmill_steppe", "factions": ["concord", "syndicate"], "player_team": 0, "bots_per_team": 16, "tickets": 150, "difficulty": 0.5, "heroes": true}
	if id == "loading" or id == "pause": pl = cfg
	if id == "results": pl = {"winner": 0 if p.size() < 2 else 1, "tickets": [64, 0] if p.size() < 2 else [0, 31], "map": "windmill_steppe", "factions": ["concord", "syndicate"], "player_team": 0, "stats": fake_stats(), "cfg": cfg}; load("res://scripts/ui/ui_kit.gd").last_match = {"cfg": cfg, "kills": 14, "deaths": 6, "captures": 3, "score": 240}
	if id == "codex" and p.size() > 1: pl = {"id": p[1]}
	var keep := ""
	if id == "campaign":
		if FileAccess.file_exists(C.PATH): keep = FileAccess.get_file_as_string(C.PATH)
		C.erase()
		if p.size() > 1:
			seed(9); var s = C.fresh("tidebound", "choir", 0.5)
			s.target = "tidal_foundry"; s = C.resolve(s, true)
			if p[1] == "attack":
				while s.phase == "defend": s = C.resolve(s, true)
				s.target = C.reachable(s, s.us)[0]
			elif p[1] == "defend":
				var g := 0
				while s.phase != "defend" and g < 30: s.target = C.reachable(s, s.us)[0]; s = C.resolve(s, true); g += 1
			elif p[1] == "won":
				for k in s.owners: s.owners[k] = s.us
				s.over = "won"
			C.write(s)
	if cur: cur.queue_free()
	cur = load("res://scripts/ui/%s.gd" % id).new()
	if cur.has_method("setup"): cur.setup(pl)
	cur.navigate.connect(func(a, b): print("NAV ", a, " ", b))
	add_child(cur); await snap(name_, 1.0); C.erase()
	if keep != "": var f := FileAccess.open(C.PATH, FileAccess.WRITE); f.store_string(keep)
func huds(cases: PackedStringArray) -> void:
	if cur: cur.queue_free()
	var m := FakeMatch.new(); m.cfg = {"map": "proving_ground", "factions": ["concord", "syndicate"], "player_team": 0, "tickets": 150, "bots_per_team": 16}; add_child(m)
	var w := Node3D.new(); m.add_child(w); m.kit = load("res://scripts/world/map_kit.gd").new(w, 7); load("res://scripts/maps/proving_ground.gd").new().build(m.kit); m.kit.finish()
	for d in m.kit.posts: var p := FakePost.new(); p.id = d.id; p.post_name = d.name; p.team = d.team; p.position = d.pos; m.add_child(p); m.posts.append(p)
	m.controller = FakeControl.new(); m.add_child(m.controller); m.stats = fake_stats()
	var ids: Array = Data.FACTIONS.concord.classes + Data.FACTIONS.syndicate.classes; seed(3)
	for i in 24:
		var u := FakeUnit.new(); u.fill(Data.unit_def(ids[(i % 5) + (5 if i >= 12 else 0)]), Data.WEAPONS); u.team = 0 if i < 12 else 1; u.unit_name = "Soldier %d" % i
		u.position = m.kit.on_ground(randf_range(-40, 40), randf_range(0, 45) * (1 if i < 12 else -1)); m.add_child(u); m.units.append(u)
	var me: FakeUnit = m.units[0]; me.is_player = true; me.unit_name = "You"; m.player = me; me.position = m.kit.on_ground(4, 30); var cam := Camera3D.new(); cam.fov = 75; add_child(cam); cam.position = me.position + Vector3(0.6, 2.0, 3.4); cam.rotation = Vector3(-0.06, 0.12, 0); cam.make_current()
	var v := FakeVehicle.new(); v.def = Data.VEHICLES.con_tortoise; v.position = m.kit.on_ground(12, 20); m.add_child(v); m.vehicles.append(v)
	var hud = load("res://scripts/ui/hud.gd").new(); hud.setup(m); add_child(hud); Bus.match_started.emit(m); await get_tree().create_timer(1.0).timeout; var foe = m.units[14]; foe.unit_name = "Gus Bolt"
	for c in cases:
		me.vehicle = null; me.weapon_index = 0; me.aiming = false; me.hp = 120; me.position = m.kit.on_ground(4, 30); m.controller.scoped = false; m.controller.aim_target = null; m.player = me; me.alive = true; m.player_oob_left = -1; me.near = null
		match c:
			"play":
				me.hp = 86; me.energy = 60; me.weapons[0].mag = 17; m.tickets = [112, 74]; Bus.tickets_changed.emit(1, 74); m.posts[2].progress = 0.4; m.posts[2].capturing_team = 1; Bus.unit_killed.emit(m.units[3], foe, "rivet_gun"); Bus.unit_killed.emit(m.units[15], m.units[5], "longbough"); Bus.unit_killed.emit(m.units[16], me, "amber_repeater"); Bus.announce.emit("Ferrum Syndicate holds The Block", -1); m.controller.aim_target = foe; foe.buffs = {"revealed": true}; me.near = v
			"hurt": me.hp = 21; me.ability_ready_at = m.elapsed + 9; me.weapons[0].reloading_until = m.elapsed + 1.8; me.position = m.kit.on_ground(20, 2); cam.position = me.position + Vector3(0.6, 2, 3.4); m.posts[2].progress = 0.62; m.posts[2].capturing_team = 0; m.tickets = [18, 74]
			"oob": m.player_oob_left = 5.4
			"scope": me.fill(Data.unit_def("con_longbough"), Data.WEAPONS); me.weapons = me.weapons.slice(2); me.aiming = true; m.controller.scoped = true
			"vehicle": me.vehicle = v; v.seats = [me, m.units[2]]
			"spawn": m.player = null; me.alive = false; m.heroes = ["hero_marrow", "hero_tansy"] as Array[String]
			"board": Input.action_press("scoreboard")
			"map": hud._map_open = true; m.tickets = [96, 74]
			"end": m.over = true; Bus.match_ended.emit({"winner": 0, "tickets": [40, 0], "stats": m.stats, "map": "proving_ground", "factions": m.cfg.factions})
		await get_tree().create_timer(0.35 if c != "spawn" else 1.6).timeout
		if c in ["play", "hurt"]: Bus.unit_damaged.emit(me, 24, foe, "rivet_gun", Vector3.ZERO); Bus.unit_damaged.emit(foe, 20, me, "amber_repeater", Vector3.ZERO)
		await snap("hud_" + c, 0.08 if c != "end" else 1.0); Input.action_release("scoreboard"); hud._map_open = false
	print("fps ", Engine.get_frames_per_second(), " hud_draw_ms ", hud.draw_ms)

## Plays whole campaigns through the results page with random outcomes and checks the rules hold.
func flow_test() -> void:
	var C = load("res://scripts/ui/campaign_state.gd"); var keep := FileAccess.get_file_as_string(C.PATH) if FileAccess.file_exists(C.PATH) else ""; var ends := {"won": 0, "lost": 0, "open": 0}
	for run in 12:
		seed(run); var s: Dictionary = C.fresh("concord", "syndicate", 0.5); C.write(s); var n := 0; var odds := 0.8 if run % 2 == 0 else 0.25
		while s.over == "" and n < 120:
			n += 1
			if s.phase == "attack": s.target = C.reachable(s, "concord")[0]
			C.buy(s, ["levies", "sappers", "veterans"][n % 3]); s.live = true; C.write(s); var cfg: Dictionary = C.battle_cfg(s); assert(cfg.tickets_by_team[0] > 0 and cfg.tickets_by_team[1] > 0)
			var r = load("res://scripts/ui/results.gd").new(); r.setup({"winner": 0 if randf() < odds else 1, "tickets": [1, 0], "map": s.target, "factions": cfg.factions, "player_team": 0, "stats": {}, "cfg": cfg}); add_child(r); assert(r._campaign); r.queue_free(); s = C.read(); assert(not s.live and s.supply >= 0)
			if n % 40 == 0: await get_tree().process_frame
		ends[s.over if s.over != "" else "open"] += 1
	print("campaign runs ", ends); C.erase()
	if keep != "": var f := FileAccess.open(C.PATH, FileAccess.WRITE); f.store_string(keep)
