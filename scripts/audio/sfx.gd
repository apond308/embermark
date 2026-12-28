extends Node
## All sound effects. Streams are synthesised at start on worker threads (nothing blocks; a sound is silent until it is ready),
## then played from Bus signals through a fixed pool of 3D players.
const S := preload("res://scripts/audio/synth.gd")
const POOL := 36
const MAX_DIST := 170.0
const LOOPS := ["eng_hover", "eng_tracked", "eng_walker", "eng_flyer", "amb_wind", "amb_sea", "amb_cave", "amb_machine", "amb_night", "amb_station"]
## name -> number of variations
const LIST := {"seed": 3, "rivet": 3, "rifle": 3, "pistol": 2, "sniper": 2, "shotgun": 2, "launcher": 2, "cannon": 2, "chime": 3, "bell": 2, "harpoon": 3, "zap": 3, "beam": 2, "slam": 2, "throw": 1,
	"boom_small": 2, "boom_big": 2, "hit_world": 3, "hit_metal": 3, "hit_body": 3, "step": 4, "step_metal": 3, "step_glass": 3, "jump": 1, "land": 2, "roll": 1, "reload": 1, "reload_done": 1, "heal": 1,
	"die_concord": 2, "die_syndicate": 2, "die_choir": 2, "die_tidebound": 2, "die_mycel": 2, "die_kiln": 2, "die_aumer": 2, "die_tarrow": 2, "die_nhar": 2, "die_curate": 2, "die_thulen": 2, "die_vask": 2, "ab_place": 1, "ab_wall": 1, "ab_cloak": 1, "ab_dash": 1, "ab_lift": 1, "ab_shock": 1, "ab_scan": 1, "ab_pulse": 1, "ab_hook": 1,
	"door": 1, "wreck": 1, "ui_hover": 1, "ui_click": 1, "ui_back": 1, "ui_deny": 1, "ui_deploy": 1, "ui_hit": 1, "ui_kill": 1, "won_post": 1, "lost_post": 1, "horn_hero": 1, "notice": 1, "low": 1, "heart": 1,
	"eng_hover": 1, "eng_tracked": 1, "eng_walker": 1, "eng_flyer": 1, "amb_wind": 1, "amb_sea": 1, "amb_cave": 1, "amb_machine": 1, "amb_night": 1, "amb_station": 1}
## dB offset of 3D sounds
const LEVEL := {"seed": -3.0, "rivet": -3.0, "rifle": -2.0, "pistol": -5.0, "sniper": 3.0, "shotgun": 1.0, "launcher": 1.0, "cannon": 6.0, "chime": -4.0, "bell": 0.0, "harpoon": -3.0, "zap": -4.0, "beam": -9.0, "slam": 2.0, "throw": -9.0,
	"boom_small": 5.0, "boom_big": 9.0, "hit_world": -11.0, "hit_metal": -8.0, "hit_body": -8.0, "step": -17.0, "step_metal": -17.0, "step_glass": -19.0, "jump": -14.0, "land": -11.0, "roll": -10.0, "reload": -11.0, "reload_done": -11.0, "heal": -14.0, "wreck": 8.0}
const ABILITY := {"medkit": "ab_place", "ammo_crate": "ab_place", "repair_turret": "ab_place", "mine": "ab_place", "shield_wall": "ab_wall", "cloak": "ab_cloak", "dash": "ab_dash", "hover": "ab_lift", "shockwave": "ab_shock", "scan": "ab_scan", "heal_pulse": "ab_pulse", "drag_hook": "ab_hook"}

var bank := {}            ## name -> Array[AudioStreamWAV]
var ready_ms := -1        ## milliseconds until every sound was ready
var _jobs: Array = []
var _done: Array = []
var _group := -1
var _t0 := 0
var _players: Array[AudioStreamPlayer3D] = []
var _prio: PackedFloat32Array
var _ui: Array[AudioStreamPlayer] = []
var _ui_i := 0
var _amb: AudioStreamPlayer
var _amb_want := ""
var _match: Node = null
var _engines := {}        # vehicle id -> {node, player}
var _scan := 0.0
var _last := {}           # throttle keys -> msec
var _heart := 0.0
var _heal_t := 0

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	load("res://scripts/ui/settings.gd").ensure_buses()
	for i in POOL:
		var p := AudioStreamPlayer3D.new(); p.bus = "Sfx"; p.max_distance = MAX_DIST; p.unit_size = 9.0; p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE; p.attenuation_filter_cutoff_hz = 9000.0; p.attenuation_filter_db = -9.0; p.max_db = 6.0; p.panning_strength = 1.1; add_child(p); _players.append(p)
	_prio.resize(POOL)
	for i in 8: var p := AudioStreamPlayer.new(); p.bus = "UI"; add_child(p); _ui.append(p)
	_amb = AudioStreamPlayer.new(); _amb.bus = "Sfx"; _amb.volume_db = -60; add_child(_amb)
	for n in LIST:
		var a := []; a.resize(LIST[n]); bank[n] = a
		for v in LIST[n]: _jobs.append([n, v])
	_done.resize(_jobs.size()); _t0 = Time.get_ticks_msec()
	if not _load_cache(): _group = WorkerThreadPool.add_group_task(_job, _jobs.size(), 5, false, "embermark sfx")
	Bus.shot_fired.connect(_on_shot); Bus.impact.connect(_on_impact); Bus.explosion.connect(_on_explosion); Bus.ability_used.connect(_on_ability); Bus.reload_started.connect(_on_reload); Bus.footstep.connect(_on_step); Bus.jumped.connect(_on_jump); Bus.landed.connect(_on_land)
	Bus.unit_killed.connect(_on_killed); Bus.unit_healed.connect(_on_healed); Bus.vehicle_entered.connect(_on_door); Bus.vehicle_exited.connect(_on_door); Bus.vehicle_destroyed.connect(_on_wreck); Bus.vehicle_damaged.connect(_on_vehicle_hit); Bus.post_captured.connect(_on_captured); Bus.post_neutralized.connect(_on_neutral)
	Bus.hero_ready.connect(_on_hero); Bus.match_started.connect(_on_match); Bus.match_ended.connect(_on_ended); Bus.ui_sound.connect(_on_ui); Bus.announce.connect(_on_announce)

func _exit_tree() -> void:
	if _group >= 0: WorkerThreadPool.wait_for_group_task_completion(_group); _group = -1

## Finished sounds are kept in user:// under a key made from the synth sources, so editing a recipe rebuilds them.
func _cache_path() -> String: return "user://sfx_%s.bin" % (FileAccess.get_md5("res://scripts/audio/sfx.gd") + FileAccess.get_md5("res://scripts/audio/synth.gd")).md5_text().left(12)
func _load_cache() -> bool:
	var f := FileAccess.open(_cache_path(), FileAccess.READ); if f == null: return false
	var d: Variant = f.get_var(); if not d is Array or d.size() != _jobs.size(): return false
	for i in _jobs.size():
		var w := AudioStreamWAV.new(); w.format = AudioStreamWAV.FORMAT_16_BITS; w.mix_rate = d[i][0]; w.data = d[i][2]
		if d[i][1] > 0: w.loop_mode = AudioStreamWAV.LOOP_FORWARD; w.loop_end = d[i][1]
		bank[_jobs[i][0]][_jobs[i][1]] = w
	ready_ms = Time.get_ticks_msec() - _t0; return true
func _save_cache() -> void:
	for old in DirAccess.get_files_at("user://"): if old.begins_with("sfx_") and old.ends_with(".bin"): DirAccess.remove_absolute(ProjectSettings.globalize_path("user://" + old))
	var out := []
	for j in _jobs: var w: AudioStreamWAV = bank[j[0]][j[1]]; out.append([w.mix_rate, w.loop_end if w.loop_mode != AudioStreamWAV.LOOP_DISABLED else 0, w.data])
	var f := FileAccess.open(_cache_path(), FileAccess.WRITE); if f: f.store_var(out)

func _job(i: int) -> void: _done[i] = make(_jobs[i][0], _jobs[i][1])

# ---- playback ----
func _process(d: float) -> void:
	if _group >= 0:
		for i in _jobs.size():
			if _done[i] != null and bank[_jobs[i][0]][_jobs[i][1]] == null: bank[_jobs[i][0]][_jobs[i][1]] = _done[i]
		if WorkerThreadPool.is_group_task_completed(_group):
			WorkerThreadPool.wait_for_group_task_completion(_group); _group = -1; ready_ms = Time.get_ticks_msec() - _t0
			for i in _jobs.size(): bank[_jobs[i][0]][_jobs[i][1]] = _done[i]
			_done.clear(); _save_cache()
	var live := _match != null and is_instance_valid(_match) and _match.is_inside_tree()
	if _match != null and not live: _match = null; _amb_want = ""; _drop_engines()
	_tend_ambience(d)
	if live: _tend_engines(d); _tend_heart(d)

func stream(n: String) -> AudioStreamWAV:
	var a: Array = bank.get(n, []); return null if a.is_empty() else a[randi() % a.size()]

## Plays a sound in the world. prio: higher steals from lower when the pool is full.
func at(n: String, pos: Vector3, prio := 1.0, vary := 0.06, extra_db := 0.0) -> void:
	var cam := get_viewport().get_camera_3d(); if cam == null: return
	var d := cam.global_position.distance_to(pos); var loud: float = LEVEL.get(n, -6.0) + extra_db; if d > MAX_DIST or (loud < -8.0 and d > 45.0): return
	var s := stream(n); if s == null: return
	var score := prio * 10.0 - d * 0.12; var best := -1; var low := score
	for i in POOL:
		if not _players[i].playing: best = i; break
		if _prio[i] < low: low = _prio[i]; best = i
	if best < 0: return
	var p := _players[best]; _prio[best] = score; p.stop(); p.stream = s; p.volume_db = loud; p.pitch_scale = randf_range(1.0 - vary, 1.0 + vary); p.global_position = pos; p.play()

func ui(n: String, db := -8.0, pitch := 1.0) -> void:
	var s := stream(n); if s == null: return
	var p := _ui[_ui_i]; _ui_i = (_ui_i + 1) % _ui.size(); p.stream = s; p.volume_db = db; p.pitch_scale = pitch; p.play()

func _every(key: Variant, ms: int) -> bool:
	var now := Time.get_ticks_msec(); if now - int(_last.get(key, -9999)) < ms: return false
	if _last.size() > 400: _last.clear()
	_last[key] = now; return true
func _ok(o: Variant) -> bool: return o != null and is_instance_valid(o)
func _mine(o: Variant) -> bool: return _ok(o) and _match != null and is_instance_valid(_match) and _ok(_match.get("player")) and (o == _match.player or o == _match.player.get("vehicle"))
func _my_team() -> int: return int(_match.cfg.player_team) if _match != null and is_instance_valid(_match) else -1

func _on_shot(shooter, weapon_id, pos, _dir) -> void:
	var w: Dictionary = Data.WEAPONS.get(weapon_id, {}); if w.is_empty(): return
	var mine := _mine(shooter); if w.kind == "beam" and not _every([shooter.get_instance_id() if _ok(shooter) else 0, "beam"], 95): return
	at(w.sound, pos, 3.0 if mine else 1.4, 0.05, -4.0 if mine else 0.0)
func _on_impact(pos, _n, weapon_id, node) -> void:
	if not _every([int(pos.x / 3.0), int(pos.z / 3.0), "imp"], 45): return
	var k := "hit_world"
	if _ok(node):
		if node.get("class_id") != null: k = "hit_body"
		elif node.get("vid") != null or node.get("hp") != null: k = "hit_metal"
	if float(Data.WEAPONS.get(weapon_id, {}).get("splash", 0.0)) <= 0.0: at(k, pos, 0.7, 0.12)
func _on_explosion(pos, radius, _c, _a) -> void: if _every([int(pos.x), int(pos.z), "boom"], 40): at("boom_big" if radius >= 6.5 else "boom_small", pos, 4.0, 0.08)
func _on_ability(u, id) -> void: if _ok(u): at(ABILITY.get(id, "ab_place"), u.global_position + Vector3.UP, 2.5, 0.03, 0.0)
func _on_reload(u, wid) -> void:
	if not _ok(u): return
	at("reload", u.global_position + Vector3.UP, 1.5 if _mine(u) else 0.4)
	if _mine(u):
		var t: float = Data.WEAPONS[wid].reload
		await get_tree().create_timer(maxf(t - 0.22, 0.1), false).timeout
		if _ok(u) and u.alive: at("reload_done", u.global_position + Vector3.UP, 1.5)
func _on_step(u) -> void:
	if not _ok(u): return
	var k := "step"; var f: String = str(u.get("faction"))
	if f == "syndicate" or f == "curate": k = "step_metal"
	elif f == "choir": k = "step_glass"
	at(k, u.global_position, 0.8 if _mine(u) else 0.3, 0.1, -3.0 if u.crouching else (5.0 if u.is_hero else 0.0))
func _on_jump(u) -> void: if _ok(u): at("jump", u.global_position, 0.6)
func _on_land(u, speed) -> void: if _ok(u) and speed > 3.0: at("land", u.global_position, 0.8, 0.08, clampf(speed - 9.0, -4.0, 6.0))
func _on_killed(u, _k, _w) -> void: if _ok(u): at("die_" + str(u.faction), u.global_position + Vector3.UP, 1.8, 0.1, 4.0 if u.is_hero else -2.0)
func _on_healed(u, _a, _h) -> void: if _mine(u) and Time.get_ticks_msec() - _heal_t > 900: _heal_t = Time.get_ticks_msec(); at("heal", u.global_position, 1.0)
func _on_door(v, _u) -> void: if _ok(v): at("door", v.global_position, 1.6)
func _on_wreck(v, _k) -> void: if _ok(v): at("wreck", v.global_position, 5.0, 0.05)
func _on_vehicle_hit(v, amount, _a) -> void: if _ok(v) and _every([v.get_instance_id(), "vh"], 90): at("hit_metal", v.global_position + Vector3.UP, 1.2, 0.15, clampf(amount * 0.08, 0.0, 9.0))
func _on_captured(_p, t) -> void: ui("won_post" if _my_team() < 0 or t == _my_team() else "lost_post", -7.0)
func _on_neutral(_p, prev) -> void: if prev == _my_team(): ui("lost_post", -10.0, 1.12)
func _on_hero(t, _h) -> void: if t == _my_team() or _my_team() < 0: ui("horn_hero", -5.0)
func _on_announce(_text, t) -> void: if (t == -1 or t == _my_team()) and _every("notice", 1500): ui("notice", -18.0)
func _on_ui(id) -> void:
	match id:
		"hover": if _every("hover", 40): ui("ui_hover", -20.0, randf_range(0.97, 1.03))
		"hit": if _every("hit", 35): ui("ui_hit", -13.0, randf_range(0.97, 1.05))
		"kill": ui("ui_kill", -8.0)
		_: ui("ui_" + id if bank.has("ui_" + id) else "ui_click", -10.0)
func _on_match(m) -> void:
	_match = m; _drop_engines(); _amb_want = "amb_" + (str(m.kit.ambience) if m.get("kit") != null else "wind")
	if not bank.has(_amb_want): _amb_want = "amb_wind"
func _on_ended(_r) -> void: _amb_want = ""

func _tend_ambience(d: float) -> void:
	var cur: String = _amb.get_meta("n", "")
	if cur != _amb_want and _amb.volume_db > -58.0: _amb.volume_db -= d * 40.0; return
	if cur != _amb_want:
		_amb.stop(); _amb.volume_db = -58.5
		if _amb_want == "": _amb.set_meta("n", ""); return
		var s := stream(_amb_want); if s == null: return
		_amb.stream = s; _amb.set_meta("n", _amb_want); _amb.play()
	if _amb_want != "": _amb.volume_db = minf(_amb.volume_db + d * 25.0, -19.0)

func _drop_engines() -> void:
	for k in _engines: _engines[k].player.queue_free()
	_engines.clear()
func _tend_engines(d: float) -> void:
	_scan -= d
	var quiet := get_tree().paused
	if _scan <= 0.0:
		_scan = 0.4; var cam := get_viewport().get_camera_3d()
		for v in _match.vehicles:
			if not _ok(v) or not v.alive or _engines.has(v.get_instance_id()) or _engines.size() >= 8: continue
			var manned := false
			for s in v.seats: if _ok(s): manned = true
			if not manned or cam == null or cam.global_position.distance_to(v.global_position) > 120.0: continue
			var s := stream("eng_" + str(v.def.move)); if s == null: continue
			var p := AudioStreamPlayer3D.new(); p.bus = "Sfx"; p.stream = s; p.unit_size = 11.0 if v.def["class"] == "heavy" else 8.0; p.max_distance = 140.0; p.volume_db = -40.0; add_child(p); p.global_position = v.global_position; p.play(randf() * 1.5); _engines[v.get_instance_id()] = {"node": v, "player": p}
	for k in _engines.keys():
		var e: Dictionary = _engines[k]; var on := false
		if _ok(e.node) and e.node.alive:
			for s in e.node.seats: if _ok(s): on = true
			var pace := clampf(absf(e.node.speed_now()) / maxf(e.node.def.speed, 1.0), 0.0, 1.3); e.player.global_position = e.node.global_position; e.player.pitch_scale = lerpf(e.player.pitch_scale, 0.78 + pace * 0.6, 1.0 - exp(-4.0 * d)); e.player.volume_db = move_toward(e.player.volume_db, (-60.0 if quiet else (-7.0 + pace * 5.0)) if on else -60.0, d * 45.0)
		else: e.player.volume_db -= d * 70.0
		if (not on and e.player.volume_db < -45.0): e.player.queue_free(); _engines.erase(k)
func _tend_heart(d: float) -> void:
	var u: Variant = _match.get("player"); if not _ok(u) or not u.alive or u.hp / u.max_hp > 0.3 or get_tree().paused: _heart = 0.3; return
	_heart -= d
	if _heart <= 0.0: _heart = 0.95; ui("heart", -9.0)

# ---- recipes ----
static func make(n: String, v: int) -> AudioStreamWAV:
	var r := 32000; var q := 22050; var sd := hash(n) % 9000 + v * 101; var j := 1.0 + (v - 1) * 0.045; var b: PackedFloat32Array
	match n:
		"seed": # dry timber crack with a hard snap
			b = S.buffer(0.26, r); S.noise(b, r, 0, 0.03, 2.2, 0.02, 5200, 3600, 0.6, 1, 0.0003, sd); S.noise(b, r, 0, 0.2, 1.5, 0.09, 2700 * j, 1100, 0.55, 1, 0.0005, sd + 1); S.noise(b, r, 0, 0.12, 1.2, 0.08, 420, 180, 0.6, 0, 0.0005, sd + 2); S.grains(b, r, 0.01, 0.1, 160, 0.5, 2200, 5200, 0.006, sd); return S.finish(b, r, 0.9, 2.2)
		"rivet": # pneumatic ram: slap, thud, bleed of air
			b = S.buffer(0.3, r); S.noise(b, r, 0, 0.03, 2.2, 0.02, 4600, 3000, 0.6, 1, 0.0003, sd); S.noise(b, r, 0, 0.16, 1.8, 0.08, 1900 * j, 700, 0.6, 1, 0.0005, sd + 1); S.noise(b, r, 0, 0.12, 1.6, 0.09, 360, 140, 0.6, 0, 0.0005, sd + 2); S.noise(b, r, 0.03, 0.26, 0.3, 0.2, 4800, 3000, 0.7, 2, 0.01, sd + 3); return S.finish(b, r, 0.9, 2.2)
		"rifle":
			b = S.buffer(0.32, r); S.noise(b, r, 0, 0.3, 1.6, 0.13, 3800, 600, 0.7, 1, 0.0004, sd); S.noise(b, r, 0, 0.3, 1.0, 0.24, 700, 260, 0.7, 0, 0.001, sd + 3); S.tone(b, r, 0, 0.1, 0.8, 0.07, 130 * j, 60, 0.008); return S.finish(b, r, 0.9, 2.4)
		"pistol": b = S.buffer(0.2, r); S.noise(b, r, 0, 0.18, 1.7, 0.08, 3200 * j, 1100, 0.6, 1, 0.0004, sd); S.noise(b, r, 0, 0.09, 1.1, 0.06, 420, 200, 0.6, 0, 0.0005, sd + 1); S.modal(b, r, 0.03, [[2900 * j, 0.02, 0.15]]); return S.finish(b, r, 0.9, 2.2)
		"sniper": # one hard crack that rolls away across open ground
			b = S.buffer(1.5, q); S.noise(b, q, 0, 0.12, 2.4, 0.06, 3400, 1500, 0.7, 1, 0.0003, sd); S.tone(b, q, 0, 0.3, 1.3, 0.2, 170 * j, 44, 0.03); S.noise(b, q, 0.01, 1.4, 0.8, 1.0, 1100, 180, 0.7, 0, 0.002, sd + 5); S.echo(b, q, 0.19, 0.34, 0.6); return S.finish(b, q, 0.95, 2.4)
		"shotgun": b = S.buffer(0.7, q); S.noise(b, q, 0, 0.65, 1.9, 0.32, 2300, 260, 0.6, 0, 0.0005, sd); S.noise(b, q, 0, 0.1, 1.2, 0.06, 3300, 2000, 0.8, 1, 0.0004, sd + 1); S.tone(b, q, 0, 0.3, 1.3, 0.18, 130 * j, 45, 0.03); return S.finish(b, q, 0.95, 2.4)
		"launcher": b = S.buffer(0.7, q); S.tone(b, q, 0, 0.2, 1.2, 0.14, 95 * j, 44, 0.012); S.noise(b, q, 0, 0.05, 1.8, 0.04, 2600, 1500, 0.6, 1, 0.0005, sd + 2); S.noise(b, q, 0, 0.6, 1.4, 0.4, 2400, 500, 0.5, 1, 0.002, sd); S.noise(b, q, 0, 0.3, 1.2, 0.2, 500, 180, 0.6, 0, 0.001, sd + 4); return S.finish(b, q, 0.92, 2.2)
		"cannon": b = S.buffer(1.7, q); S.tone(b, q, 0, 0.9, 1.8, 0.7, 120 * j, 30, 0.07); S.noise(b, q, 0, 1.6, 1.3, 1.1, 1500, 110, 0.6, 0, 0.001, sd); S.noise(b, q, 0, 0.08, 1.8, 0.05, 3000, 1500, 0.7, 1, 0.0004, sd + 1); S.modal(b, q, 0.05, [[210, 0.5, 0.14], [517, 0.35, 0.1]]); S.echo(b, q, 0.23, 0.3, 0.65); return S.finish(b, q, 0.96, 2.6)
		"chime": # splitting crystal: a hard dry crack over a low knock
			b = S.buffer(0.3, r); S.noise(b, r, 0, 0.02, 2.4, 0.015, 5000, 4400, 0.7, 2, 0.0003, sd); S.noise(b, r, 0, 0.2, 1.5, 0.1, 4300 * j, 2000, 0.7, 1, 0.0004, sd + 1); S.noise(b, r, 0, 0.12, 1.4, 0.08, 460, 200, 0.6, 0, 0.0005, sd + 2); return S.finish(b, r, 0.88, 2.0)
		"bell": # slab dropped on stone
			b = S.buffer(1.1, q); S.noise(b, q, 0, 0.06, 2.0, 0.04, 3200, 1800, 0.6, 1, 0.0004, sd); S.noise(b, q, 0, 0.9, 1.8, 0.5, 1700 * j, 200, 0.6, 0, 0.001, sd + 1); S.tone(b, q, 0, 0.3, 1.2, 0.22, 92 * j, 42, 0.02); S.grains(b, q, 0.05, 0.5, 80, 0.4, 1800, 3400, 0.01, sd); return S.finish(b, q, 0.92, 2.2)
		"harpoon": # bolt gun: steel slap, sharp crack, short tail
			b = S.buffer(0.3, r); S.noise(b, r, 0, 0.03, 2.0, 0.02, 5000, 4200, 0.6, 2, 0.0003, sd); S.noise(b, r, 0, 0.24, 1.6, 0.11, 3300 * j, 900, 0.6, 1, 0.0005, sd + 1); S.noise(b, r, 0, 0.12, 1.3, 0.08, 380, 160, 0.6, 0, 0.0005, sd + 2); S.modal(b, r, 0.002, [[2870 * j, 0.03, 0.2], [4630 * j, 0.02, 0.15]]); return S.finish(b, r, 0.9, 2.2)
		"zap": b = S.buffer(0.24, r); S.grains(b, r, 0, 0.17, 320, 0.9, 700, 5200, 0.012, sd); S.noise(b, r, 0, 0.16, 0.8, 0.09, 4200 * j, 1700, 1.6, 1, 0.0005, sd); S.tone(b, r, 0, 0.12, 0.4, 0.1, 118, 96, 0.05, 1); return S.finish(b, r, 0.85, 2.0)
		"beam": b = S.buffer(0.2, q); S.noise(b, q, 0, 0.2, 0.8, 0.8, 3400 * j, 3400, 0.5, 2, 0.02, sd); S.tone(b, q, 0, 0.2, 0.5, 0.8, 100 * j, 100, 0.05, 1, 0.02); S.grains(b, q, 0, 0.18, 140, 0.4, 2400, 6000, 0.006, sd); return S.finish(b, q, 0.7)
		"slam": b = S.buffer(0.95, q); S.noise(b, q, 0, 0.16, 0.5, 0.2, 500, 2100, 0.8, 1, 0.09, sd); S.tone(b, q, 0.13, 0.6, 1.9, 0.4, 105 * j, 33, 0.05); S.noise(b, q, 0.13, 0.7, 1.4, 0.4, 1400, 160, 0.6, 0, 0.001, sd + 1); S.grains(b, q, 0.17, 0.6, 60, 0.35, 300, 1700, 0.03, sd); return S.finish(b, q, 0.95, 2.2)
		"throw": b = S.buffer(0.32, q); S.noise(b, q, 0, 0.3, 1.0, 0.4, 400, 1500, 1.0, 1, 0.1, sd); return S.finish(b, q, 0.7)
		"boom_small", "boom_big":
			var big := n == "boom_big"; var L := 2.4 if big else 1.6; b = S.buffer(L, q); S.noise(b, q, 0, 0.06, 2.2, 0.05, 3400, 1600, 0.7, 1, 0.0003, sd); S.tone(b, q, 0, L * 0.7, 2.0, L * 0.42, (92 if big else 125) * j, 26 if big else 36, 0.09); S.noise(b, q, 0, L, 1.8, L * 0.62, 2100, 90, 0.6, 0, 0.001, sd + 1); S.grains(b, q, 0.12, L * 0.7, 70, 0.22, 250, 1900, 0.03, sd + 2); S.echo(b, q, 0.27, 0.26, 0.7); return S.finish(b, q, 0.97, 2.8)
		"wreck": b = S.buffer(2.6, q); S.tone(b, q, 0, 1.4, 1.9, 0.9, 100, 27, 0.09); S.noise(b, q, 0, 2.5, 1.7, 1.5, 2000, 90, 0.6, 0, 0.001, sd); S.modal(b, q, 0.06, [[181, 1.1, 0.3], [433, 0.8, 0.24], [777, 0.6, 0.18], [1290, 0.5, 0.12]]); S.modal(b, q, 0.55, [[260, 0.6, 0.16], [940, 0.4, 0.12]]); S.grains(b, q, 0.3, 1.8, 45, 0.3, 500, 3200, 0.05, sd); return S.finish(b, q, 0.97, 2.4)
		"hit_world": b = S.buffer(0.22, r); S.noise(b, r, 0, 0.14, 1.2, 0.06, 1900 * j, 500, 0.7, 1, 0.0004, sd); S.grains(b, r, 0.015, 0.19, 130, 0.4, 700, 3600, 0.009, sd); return S.finish(b, r, 0.8, 1.4)
		"hit_metal": # flat clank, no ring
			b = S.buffer(0.24, r); S.noise(b, r, 0, 0.04, 1.8, 0.025, 4600 * j, 2600, 0.6, 1, 0.0003, sd); S.noise(b, r, 0, 0.18, 1.4, 0.1, 1500 * j, 800, 0.7, 1, 0.0005, sd + 1); S.noise(b, r, 0, 0.1, 1.0, 0.07, 380, 180, 0.6, 0, 0.0005, sd + 2); return S.finish(b, r, 0.8, 1.8)
		"hit_body": b = S.buffer(0.2, q); S.noise(b, q, 0, 0.05, 1.5, 0.035, 2400 * j, 1200, 0.5, 1, 0.0005, sd); S.noise(b, q, 0, 0.14, 1.6, 0.09, 420 * j, 170, 0.6, 0, 0.001, sd + 1); return S.finish(b, q, 0.8, 1.7)
		"step": b = S.buffer(0.2, q); S.noise(b, q, 0, 0.1, 1.3, 0.06, 420 * j, 180, 0.5, 0, 0.003, sd); S.noise(b, q, 0.004, 0.12, 0.35, 0.09, 2800, 1700, 0.5, 1, 0.006, sd + 1); S.grains(b, q, 0.01, 0.13, 150, 0.3, 1800, 4600, 0.006, sd); return S.finish(b, q, 0.7)
		"step_metal": b = S.buffer(0.2, q); S.noise(b, q, 0, 0.11, 1.4, 0.07, 400 * j, 160, 0.5, 0, 0.002, sd); S.noise(b, q, 0.003, 0.06, 0.6, 0.04, 1900 * j, 1100, 0.6, 1, 0.002, sd + 1); S.noise(b, q, 0.03, 0.07, 0.3, 0.05, 3000, 2400, 0.6, 1, 0.004, sd + 2); return S.finish(b, q, 0.7)
		"step_glass": b = S.buffer(0.2, q); S.noise(b, q, 0, 0.1, 1.2, 0.06, 460 * j, 200, 0.5, 0, 0.002, sd); S.noise(b, q, 0.004, 0.1, 0.5, 0.07, 3400, 2400, 0.6, 2, 0.003, sd + 1); return S.finish(b, q, 0.6)
		"jump": b = S.buffer(0.2, q); S.noise(b, q, 0, 0.18, 1.0, 0.16, 350, 900, 0.8, 1, 0.02, sd); return S.finish(b, q, 0.6)
		"land": b = S.buffer(0.3, q); S.tone(b, q, 0, 0.2, 1.3, 0.13, 115 * j, 46, 0.03); S.noise(b, q, 0, 0.18, 0.9, 0.11, 800, 220, 0.6, 0, 0.001, sd); S.grains(b, q, 0.03, 0.2, 90, 0.25, 900, 3000, 0.01, sd); return S.finish(b, q, 0.8, 1.4)
		"roll": b = S.buffer(0.45, q); S.noise(b, q, 0, 0.42, 1.0, 0.5, 350, 700, 0.7, 1, 0.08, sd); return S.finish(b, q, 0.6)
		"reload": # catch, slide, seat
			b = S.buffer(0.34, r); S.noise(b, r, 0, 0.03, 1.2, 0.02, 3000, 2000, 0.6, 1, 0.0004, sd); S.noise(b, r, 0.06, 0.12, 0.4, 0.12, 2600, 3200, 0.6, 1, 0.03, sd + 1); S.noise(b, r, 0.2, 0.05, 1.5, 0.035, 2000, 1200, 0.6, 1, 0.0004, sd + 2); S.noise(b, r, 0.2, 0.07, 1.0, 0.05, 420, 200, 0.6, 0, 0.0006, sd + 3); return S.finish(b, r, 0.7, 1.4)
		"reload_done": b = S.buffer(0.2, r); S.noise(b, r, 0, 0.04, 1.4, 0.025, 2600, 1500, 0.6, 1, 0.0004, sd); S.noise(b, r, 0.07, 0.06, 1.7, 0.04, 1900, 1100, 0.6, 1, 0.0004, sd + 1); S.noise(b, r, 0.07, 0.08, 1.0, 0.05, 420, 200, 0.6, 0, 0.0006, sd + 2); return S.finish(b, r, 0.75, 1.4)
		"heal": # cloth wrap and a soft pressure hiss
			b = S.buffer(0.6, q); S.noise(b, q, 0, 0.16, 1.0, 0.14, 1800, 2600, 0.6, 1, 0.03, sd); S.noise(b, q, 0.16, 0.4, 0.7, 0.35, 3000, 2400, 0.6, 2, 0.04, sd + 1); return S.finish(b, q, 0.45)
		"die_concord": b = S.buffer(0.8, q); S.grains(b, q, 0, 0.35, 70, 0.8, 1200, 3800, 0.014, sd); S.noise(b, q, 0, 0.45, 0.9, 0.35, 1500 * j, 600, 0.6, 1, 0.02, sd + 1); S.noise(b, q, 0.28, 0.35, 1.8, 0.2, 420, 150, 0.6, 0, 0.003, sd + 2); return S.finish(b, q, 0.8, 1.6)
		"die_syndicate": b = S.buffer(1.0, q); S.noise(b, q, 0, 0.75, 0.9, 0.6, 3600, 1100, 0.9, 1, 0.004, sd); S.tone(b, q, 0, 0.4, 0.8, 0.3, 135 * j, 60, 0.12, 1, 0.01); S.modal(b, q, 0.42, [[390, 0.2, 0.5], [890, 0.14, 0.35], [1720, 0.1, 0.2]]); return S.finish(b, q, 0.8, 1.4)
		"die_choir": b = S.buffer(1.0, r); S.noise(b, r, 0, 0.1, 1.8, 0.06, 4500, 2600, 0.6, 1, 0.0005, sd); S.noise(b, r, 0.02, 0.6, 0.8, 0.4, 4800, 3600, 0.7, 2, 0.004, sd + 3); S.grains(b, r, 0, 0.6, 80, 0.7, 2800, 5000, 0.012, sd + 1); S.noise(b, r, 0.1, 0.3, 1.2, 0.2, 380, 160, 0.6, 0, 0.003, sd + 2); return S.finish(b, r, 0.8, 1.4)
		"die_tidebound": # suit seal bursts, cloth and buckles hit the ground
			b = S.buffer(0.9, q); S.noise(b, q, 0, 0.55, 1.1, 0.4, 5000, 2600, 0.5, 2, 0.003, sd); S.noise(b, q, 0.3, 0.35, 1.9, 0.2, 420, 150, 0.6, 0, 0.003, sd + 1); S.modal(b, q, 0.32, [[2310 * j, 0.07, 0.3], [3870 * j, 0.05, 0.2]]); return S.finish(b, q, 0.8, 1.5)
		"die_mycel": # dry cap splits, dust puffs out
			b = S.buffer(0.8, q); S.noise(b, q, 0, 0.06, 1.8, 0.04, 2600 * j, 1500, 0.5, 1, 0.0005, sd); S.noise(b, q, 0.04, 0.6, 0.9, 0.5, 3000, 1500, 0.5, 2, 0.05, sd + 1); S.noise(b, q, 0.25, 0.3, 1.5, 0.2, 420, 160, 0.6, 0, 0.003, sd + 2); return S.finish(b, q, 0.8, 1.4)
		"die_kiln": # a big pot breaks
			b = S.buffer(1.0, r); S.noise(b, r, 0, 0.08, 2.0, 0.05, 3400, 1800, 0.6, 1, 0.0004, sd); S.noise(b, r, 0, 0.3, 1.8, 0.2, 500, 160, 0.6, 0, 0.001, sd + 1); S.grains(b, r, 0.02, 0.7, 60, 0.9, 1800, 5200, 0.02, sd); S.modal(b, r, 0.01, [[2140 * j, 0.06, 0.25], [3380 * j, 0.05, 0.2]]); return S.finish(b, r, 0.85, 1.6)
		"die_aumer": # harsh short cry, then feathers
			b = S.buffer(0.8, r); S.tone(b, r, 0, 0.22, 0.5, 0.2, 2300 * j, 1700, 0.12, 1, 0.01, 0.13, 1.6); S.noise(b, r, 0, 0.24, 0.8, 0.2, 3600, 2400, 0.6, 1, 0.01, sd); S.noise(b, r, 0.2, 0.5, 0.6, 0.4, 4200, 3000, 0.5, 2, 0.05, sd + 1); S.noise(b, r, 0.3, 0.25, 1.2, 0.15, 420, 170, 0.6, 0, 0.003, sd + 2); return S.finish(b, r, 0.75, 1.4)
		"die_tarrow": # low bellow and a heavy fall
			b = S.buffer(1.1, q); S.tone(b, q, 0, 0.5, 0.9, 0.55, 118 * j, 84, 0.25, 2, 0.04, 0.27, 1.2); S.noise(b, q, 0, 0.5, 0.8, 0.5, 900, 500, 0.5, 1, 0.04, sd); S.noise(b, q, 0.48, 0.45, 2.4, 0.25, 360, 120, 0.6, 0, 0.002, sd + 1); return S.finish(b, q, 0.85, 1.6)
		"die_nhar": # a rattle of dry clicks and a breath
			b = S.buffer(0.8, r); for i in 7: S.noise(b, r, i * 0.034 * (1.0 + i * 0.12), 0.012, 1.8, 0.01, 4400 * j, 3200, 0.7, 1, 0.0003, sd + i)
			S.noise(b, r, 0.2, 0.4, 0.6, 0.35, 2800, 1800, 0.5, 2, 0.04, sd + 9); S.noise(b, r, 0.36, 0.25, 1.3, 0.16, 420, 170, 0.6, 0, 0.003, sd + 10); return S.finish(b, r, 0.75, 1.4)
		"die_curate": # casing drops, card drawers spill
			b = S.buffer(1.1, r); S.noise(b, r, 0, 0.05, 1.6, 0.03, 3600, 2000, 0.6, 1, 0.0003, sd); S.modal(b, r, 0, [[2210 * j, 0.14, 0.3], [3470 * j, 0.1, 0.25], [5230 * j, 0.06, 0.2]]); S.noise(b, r, 0.02, 0.3, 1.6, 0.18, 480, 170, 0.6, 0, 0.002, sd + 1); for i in 9: S.noise(b, r, 0.2 + i * 0.05, 0.04, 0.7, 0.03, 3800, 2600, 0.5, 2, 0.002, sd + 2 + i)
			return S.finish(b, r, 0.8, 1.4)
		"die_thulen": # deep growl into packed snow
			b = S.buffer(1.2, q); S.tone(b, q, 0, 0.55, 0.9, 0.6, 82 * j, 61, 0.3, 2, 0.05, 0.31, 1.8); S.noise(b, q, 0, 0.55, 0.9, 0.5, 700, 400, 0.5, 1, 0.05, sd); S.noise(b, q, 0.5, 0.45, 2.4, 0.25, 340, 110, 0.6, 0, 0.002, sd + 1); S.grains(b, q, 0.5, 0.35, 170, 0.5, 2000, 5000, 0.008, sd); return S.finish(b, q, 0.85, 1.6)
		"die_vask": # long hiss, cinders
			b = S.buffer(1.0, r); S.noise(b, r, 0, 0.8, 1.3, 0.7, 4600, 2600, 0.6, 2, 0.02, sd); S.grains(b, r, 0.1, 0.7, 60, 0.6, 2200, 5200, 0.008, sd); S.noise(b, r, 0.32, 0.3, 1.5, 0.18, 420, 160, 0.6, 0, 0.003, sd + 1); return S.finish(b, r, 0.8, 1.4)
		"ab_place": b = S.buffer(0.45, q); S.noise(b, q, 0, 0.14, 1.8, 0.09, 460, 170, 0.6, 0, 0.0006, sd); S.noise(b, q, 0, 0.05, 1.3, 0.03, 2200, 1300, 0.6, 1, 0.0005, sd + 1); S.noise(b, q, 0.17, 0.05, 1.2, 0.03, 2600, 1700, 0.6, 1, 0.0005, sd + 2); S.noise(b, q, 0.27, 0.07, 1.4, 0.04, 1800, 1100, 0.6, 1, 0.0005, sd + 3); return S.finish(b, q, 0.8, 1.5)
		"ab_wall": b = S.buffer(0.9, q); S.noise(b, q, 0, 0.5, 0.7, 0.6, 260, 900, 1.2, 1, 0.12, sd); S.tone(b, q, 0.3, 0.5, 1.3, 0.35, 95, 48, 0.05); S.modal(b, q, 0.3, [[283, 0.4, 0.5], [661, 0.3, 0.3], [1207, 0.2, 0.2]]); return S.finish(b, q, 0.9, 1.6)
		"ab_cloak": b = S.buffer(0.8, q); S.noise(b, q, 0, 0.75, 1.0, 0.8, 3400, 1200, 0.5, 1, 0.12, sd); S.noise(b, q, 0.1, 0.6, 0.6, 0.6, 3000, 3400, 0.5, 2, 0.1, sd + 1); return S.finish(b, q, 0.6)
		"ab_dash": b = S.buffer(0.45, q); S.noise(b, q, 0, 0.42, 1.2, 0.3, 2300, 380, 0.9, 1, 0.02, sd); S.tone(b, q, 0, 0.2, 0.8, 0.15, 150, 62, 0.05); return S.finish(b, q, 0.8, 1.4)
		"ab_lift": b = S.buffer(0.8, q); S.noise(b, q, 0, 0.78, 1.0, 0.8, 300, 1700, 0.8, 1, 0.1, sd); S.tone(b, q, 0, 0.6, 0.4, 0.6, 70, 128, 0.25, 2, 0.05); return S.finish(b, q, 0.8, 1.2)
		"ab_shock": b = S.buffer(1.1, q); S.tone(b, q, 0, 0.9, 1.9, 0.55, 88, 29, 0.09); S.noise(b, q, 0, 0.9, 1.0, 0.55, 300, 1800, 0.7, 1, 0.002, sd); S.grains(b, q, 0.1, 0.8, 70, 0.25, 300, 1700, 0.03, sd); return S.finish(b, q, 0.95, 2.0)
		"ab_scan": # electric sweep outwards
			b = S.buffer(0.9, q); S.tone(b, q, 0, 0.7, 0.6, 0.6, 70, 70, 0.05, 1, 0.02); S.noise(b, q, 0, 0.8, 1.0, 0.6, 3300, 900, 0.7, 1, 0.02, sd); return S.finish(b, q, 0.6, 1.3)
		"ab_pulse": # one broad warm rush of air
			b = S.buffer(1.0, q); S.noise(b, q, 0, 0.9, 1.3, 0.7, 500, 2400, 0.6, 1, 0.09, sd); S.noise(b, q, 0, 0.6, 1.2, 0.5, 300, 160, 0.6, 0, 0.04, sd + 1); return S.finish(b, q, 0.7, 1.3)
		"ab_hook": # launch, ratchet, bite
			b = S.buffer(0.8, r); S.noise(b, r, 0, 0.3, 1.0, 0.25, 1500, 3000, 0.7, 1, 0.005, sd)
			for i in 12: S.noise(b, r, i * 0.045, 0.014, 1.1, 0.01, 3200, 2200, 0.6, 1, 0.0004, sd + i)
			S.noise(b, r, 0.55, 0.18, 1.8, 0.12, 480, 180, 0.6, 0, 0.0006, sd + 20); return S.finish(b, r, 0.85, 1.5)
		"door": b = S.buffer(0.5, q); S.noise(b, q, 0, 0.25, 0.5, 0.3, 1200, 2200, 0.6, 1, 0.05, sd); S.noise(b, q, 0.24, 0.16, 1.9, 0.1, 420, 150, 0.6, 0, 0.0006, sd + 1); S.noise(b, q, 0.24, 0.06, 1.2, 0.04, 2000, 1200, 0.6, 1, 0.0005, sd + 2); return S.finish(b, q, 0.85, 1.5)
		"ui_hover": b = S.buffer(0.04, r); S.noise(b, r, 0, 0.03, 1.0, 0.012, 2600, 2000, 0.6, 1, 0.0005, sd); return S.finish(b, r, 0.5)
		"ui_click": b = S.buffer(0.1, r); S.noise(b, r, 0, 0.03, 1.3, 0.018, 2400, 1500, 0.6, 1, 0.0004, sd); S.noise(b, r, 0, 0.07, 1.2, 0.045, 480, 240, 0.6, 0, 0.0006, sd + 1); return S.finish(b, r, 0.75)
		"ui_back": b = S.buffer(0.14, r); S.noise(b, r, 0, 0.03, 1.0, 0.018, 1900, 1200, 0.6, 1, 0.0004, sd); S.noise(b, r, 0.05, 0.08, 1.4, 0.05, 400, 200, 0.6, 0, 0.0006, sd + 1); return S.finish(b, r, 0.7)
		"ui_deny": b = S.buffer(0.26, q); S.tone(b, q, 0, 0.09, 0.8, 0.09, 150, 140, 0.05, 1); S.tone(b, q, 0.12, 0.11, 0.8, 0.1, 128, 118, 0.05, 1); return S.finish(b, q, 0.6)
		"ui_deploy": b = S.buffer(0.9, q); S.tone(b, q, 0, 0.6, 1.3, 0.4, 96, 41, 0.06); S.modal(b, q, 0, [[196, 0.6, 0.4], [441, 0.4, 0.25], [893, 0.25, 0.15]]); S.noise(b, q, 0, 0.7, 0.5, 0.5, 400, 1500, 0.7, 1, 0.02, sd); return S.finish(b, q, 0.9, 1.5)
		"ui_hit": b = S.buffer(0.05, r); S.noise(b, r, 0, 0.04, 1.4, 0.022, 3600, 2600, 0.6, 1, 0.0003, sd); return S.finish(b, r, 0.8)
		"ui_kill": b = S.buffer(0.24, r); S.noise(b, r, 0, 0.05, 1.5, 0.03, 3200, 1800, 0.6, 1, 0.0003, sd); S.noise(b, r, 0.06, 0.16, 1.9, 0.1, 440, 160, 0.6, 0, 0.0006, sd + 1); S.noise(b, r, 0.06, 0.05, 1.2, 0.03, 2000, 1300, 0.6, 1, 0.0004, sd + 2); return S.finish(b, r, 0.85, 1.5)
		"won_post": # two low horn notes stepping up over a drum
			b = S.buffer(1.8, q); S.tone(b, q, 0, 0.5, 0.7, 0.9, 98, 98, 0.05, 2, 0.04); S.tone(b, q, 0.32, 1.3, 0.8, 1.5, 147, 147, 0.05, 2, 0.05); S.tone(b, q, 0.32, 1.3, 0.5, 1.5, 73.5, 73.5, 0.05, 2, 0.05)
			for t: float in [0.0, 0.32]: S.noise(b, q, t, 0.2, 1.6, 0.13, 380, 140, 0.6, 0, 0.001, sd)
			return S.finish(b, q, 0.85, 1.4)
		"lost_post": # the same horn stepping down
			b = S.buffer(1.8, q); S.tone(b, q, 0, 0.5, 0.7, 0.9, 131, 131, 0.05, 2, 0.04); S.tone(b, q, 0.32, 1.3, 0.8, 1.4, 92.5, 87, 0.5, 2, 0.05); S.noise(b, q, 0, 0.2, 1.6, 0.13, 380, 140, 0.6, 0, 0.001, sd); return S.finish(b, q, 0.85, 1.4)
		"horn_hero": # a cracked foghorn over a slow drum
			b = S.buffer(2.6, q); for p in [[98.0, 0.0], [99.1, 0.02], [147.0, 0.55]]: S.tone(b, q, p[1], 2.0, 0.5, 2.6, p[0] * 0.94, p[0], 0.12, 2, 0.14, 0.5, 0.5)
			S.tone(b, q, 0, 0.4, 1.2, 0.3, 85, 38, 0.05); S.tone(b, q, 0.55, 0.4, 1.2, 0.3, 85, 38, 0.05); S.noise(b, q, 0, 2.2, 0.16, 2.2, 500, 900, 0.8, 1, 0.3, sd); S.echo(b, q, 0.31, 0.3, 0.6); return S.finish(b, q, 0.9, 1.5)
		"notice": b = S.buffer(0.3, q); S.noise(b, q, 0, 0.05, 0.9, 0.03, 1900, 1200, 0.6, 1, 0.0006, sd); S.noise(b, q, 0, 0.2, 1.4, 0.13, 360, 170, 0.6, 0, 0.001, sd + 1); return S.finish(b, q, 0.6)
		"low": b = S.buffer(0.4, q); S.tone(b, q, 0, 0.35, 0.7, 0.4, 105, 98, 0.1, 1, 0.02); return S.finish(b, q, 0.6)
		"heart": b = S.buffer(0.5, q); S.tone(b, q, 0, 0.2, 1.0, 0.13, 72, 42, 0.03, 0, 0.004); S.tone(b, q, 0.2, 0.2, 0.7, 0.13, 62, 38, 0.03, 0, 0.004); return S.finish(b, q, 0.85)
		"eng_hover": b = S.buffer(2.25, q); _drone(b, q, [[62, 0.5, 1, 0.45], [93.5, 0.3, 2, 0.9]]); S.noise(b, q, 0, 2.25, 0.5, 60, 1500, 1500, 0.5, 1, 0.001, sd); return S.finish(b, q, 0.7, 1.2, true)
		"eng_tracked":
			b = S.buffer(2.25, q); _drone(b, q, [[41, 0.7, 1, 0.0], [82.5, 0.3, 2, 9.0]]); S.noise(b, q, 0, 2.25, 0.3, 60, 420, 420, 0.8, 0, 0.001, sd)
			for i in 27: S.noise(b, q, i / 12.0, 0.03, 0.5, 0.02, 1500 + (i % 4) * 150, 900, 0.6, 1, 0.001, sd + i)
			return S.finish(b, q, 0.75, 1.5, true)
		"eng_walker":
			b = S.buffer(2.25, q); _drone(b, q, [[36, 0.5, 2, 1.0], [54.5, 0.3, 1, 0.0]])
			for i in 3: S.tone(b, q, 0.1 + i, 0.4, 1.2, 0.3, 78, 34, 0.05); S.grains(b, q, 0.05 + i, 0.5, 60, 0.25, 180, 900, 0.05, sd + i)
			return S.finish(b, q, 0.8, 1.4, true)
		"eng_flyer": b = S.buffer(2.25, q); _drone(b, q, [[74, 0.4, 1, 14.0], [111.5, 0.25, 2, 14.0]]); S.noise(b, q, 0, 2.25, 0.7, 60, 1300, 1300, 0.7, 1, 0.001, sd); S.noise(b, q, 0, 2.25, 0.5, 60, 300, 300, 0.7, 0, 0.001, sd + 1); return S.finish(b, q, 0.75, 1.3, true)
		"amb_wind": b = S.buffer(9.0, 16000); _gusts(b, 16000, 480, 0.9, sd); _gusts(b, 16000, 1150, 0.3, sd + 9); return S.finish(b, 16000, 0.7, 1.0, true)
		"amb_sea": b = S.buffer(9.0, 16000); _gusts(b, 16000, 260, 1.0, sd); _gusts(b, 16000, 1700, 0.35, sd + 4); return S.finish(b, 16000, 0.7, 1.0, true)
		"amb_cave":
			b = S.buffer(9.0, 16000); _gusts(b, 16000, 150, 1.0, sd); _gusts(b, 16000, 420, 0.25, sd + 3) # no drips
			S.echo(b, 16000, 0.37, 0.4, 0.4); return S.finish(b, 16000, 0.7, 1.0, true)
		"amb_machine":
			b = S.buffer(8.0, 16000); _drone(b, 16000, [[50, 0.4, 1, 0.5], [75.5, 0.2, 2, 0.3]]); _gusts(b, 16000, 300, 0.5, sd); _gusts(b, 16000, 900, 0.12, sd + 5)
			S.echo(b, 16000, 0.41, 0.35, 0.5); return S.finish(b, 16000, 0.7, 1.0, true)
		"amb_night": b = S.buffer(9.0, 16000); _gusts(b, 16000, 330, 0.8, sd); _gusts(b, 16000, 90, 0.8, sd + 2); return S.finish(b, 16000, 0.65, 1.0, true)
		"amb_station": b = S.buffer(8.0, 16000); _drone(b, 16000, [[58, 0.35, 0, 0.4], [87.2, 0.2, 0, 0.7], [174.6, 0.06, 0, 1.1]]); _gusts(b, 16000, 620, 0.18, sd); return S.finish(b, 16000, 0.6, 1.0, true)
	return S.finish(S.buffer(0.05, q), q)

## Steady tones with slow tremolo. voices = [[hz, gain, shape, tremolo hz], ...]
static func _drone(b: PackedFloat32Array, sr: int, voices: Array) -> void:
	for v in voices:
		var w: float = TAU * v[0] / sr; var tw: float = TAU * v[3] / sr; var g: float = v[1]; var sh: int = v[2]
		for i in b.size():
			var p := i * w; var s := sin(p)
			if sh == 1: s = clampf(s * 2.5, -1, 1) * 0.7
			elif sh == 2: s = s * 0.6 + sin(p * 2.0) * 0.3 + sin(p * 3.01) * 0.2
			b[i] += s * g * (0.8 + 0.2 * sin(i * tw))
static func _gusts(b: PackedFloat32Array, sr: int, hz: float, gain: float, sd: int) -> void:
	var x := sd * 7919 + 1; var lo := 0.0; var bd := 0.0; var a := TAU / b.size(); var f := 0.1
	for i in b.size():
		if i & 63 == 0: f = 2.0 * sin(PI * hz * (1.0 + 0.35 * sin(i * a * 2.0 + sd) + 0.2 * sin(i * a * 5.0)) / sr)
		x = (x * 1103515245 + 12345) & 0x7fffffff; var s := float(x >> 8) * 2.384e-7 - 1.0; lo += f * bd; bd += f * (s - lo - 0.8 * bd)
		b[i] += bd * gain * (0.62 + 0.3 * sin(i * a * 3.0 + sd * 0.7) + 0.08 * sin(i * a * 11.0))
