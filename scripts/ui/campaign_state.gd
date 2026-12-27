extends RefCounted
## Rules and save file of the campaign. Two sides of one era contest twelve worlds. Each turn: you strike one bordering world, then
## the enemy strikes one of yours, which you may defend yourself or leave to the garrison.
const PATH := "user://campaign.json"
const Worlds := preload("res://scripts/ui/worlds.gd")
const WEST := ["sunken_orchard", "windmill_steppe", "choral_canyon", "kiteharbour"]
const EAST := ["emberfall", "frostworks", "slag_terraces", "fungal_reach"]
## Bought with supply, spent on the next battle.
const ASSETS := {
	"levies": {"name": "Fresh Levies", "cost": 2, "text": "+40 tickets for your side"},
	"sappers": {"name": "Night Sappers", "cost": 2, "text": "Enemy starts with 40 fewer tickets"},
	"veterans": {"name": "Old Campaigners", "cost": 3, "text": "Enemy commanders fight worse"}}

static func fresh(us: String, them: String, difficulty: float) -> Dictionary:
	var o := {}
	for id in Worlds.POS: o[id] = us if id in WEST else (them if id in EAST else "")
	return {"v": 1, "us": us, "them": them, "difficulty": difficulty, "owners": o, "turn": 1, "supply": 3, "phase": "attack", "target": "", "asset": "", "live": false, "log": ["The table is set. Choose where to strike."], "won": 0, "lost": 0, "over": ""}
static func read() -> Dictionary:
	if not FileAccess.file_exists(PATH): return {}
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not d is Dictionary or int(d.get("v", 0)) != 1 or not d.get("owners") is Dictionary: return {}
	for id in Worlds.POS:
		if not d.owners.has(id): return {}
	return d
static func write(s: Dictionary) -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(s, "\t"))
static func erase() -> void:
	if FileAccess.file_exists(PATH): DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
## Marks whether the battle now running belongs to the campaign.
static func set_live(on: bool) -> void:
	var s := read()
	if not s.is_empty() and bool(s.live) != on: s.live = on; write(s)

static func held(s: Dictionary, f: String) -> Array: return s.owners.keys().filter(func(k): return s.owners[k] == f)
static func reachable(s: Dictionary, f: String) -> Array:
	var r := []
	for id in s.owners:
		if s.owners[id] == f: continue
		for n in Worlds.neighbours(id):
			if s.owners[n] == f: r.append(id); break
	return r
static func buy(s: Dictionary, asset: String) -> bool:
	if s.asset == asset: s.supply += ASSETS[asset].cost; s.asset = ""; write(s); return true
	var refund: int = ASSETS[s.asset].cost if s.asset != "" else 0
	if s.supply + refund < ASSETS[asset].cost: return false
	s.supply += refund - ASSETS[asset].cost; s.asset = asset; write(s); return true

static func battle_cfg(s: Dictionary) -> Dictionary:
	var ours := 150; var theirs := 150; var d: float = clampf(s.difficulty + 0.02 * (held(s, s.us).size() - 4), 0.05, 1.0)
	if s.phase == "defend": ours += 20
	if s.owners[s.target] == "": theirs -= 30
	match s.asset:
		"levies": ours += 40
		"sappers": theirs -= 40
		"veterans": d *= 0.6
	return {"map": s.target, "factions": [s.us, s.them], "player_team": 0, "bots_per_team": 16, "tickets": mini(ours, theirs), "tickets_by_team": [ours, theirs], "difficulty": d, "heroes": true, "mode": "conquest", "campaign": true}

## Applies a finished battle. Returns the state after it.
static func resolve(s: Dictionary, we_won: bool, fought := true) -> Dictionary:
	var nm := pretty_world(s.target); s.live = false; s.asset = ""
	if fought: s["won" if we_won else "lost"] += 1
	if s.phase == "attack":
		if we_won: s.owners[s.target] = s.us; _log(s, "Turn %d: we took %s." % [s.turn, nm])
		else: _log(s, "Turn %d: our strike on %s was thrown back." % [s.turn, nm])
		_enemy_move(s)
	else:
		if we_won: _log(s, "Turn %d: %s held." % [s.turn, nm])
		else: s.owners[s.target] = s.them; _log(s, "Turn %d: %s was lost." % [s.turn, nm])
		_next_turn(s)
	_check(s); write(s); return s

static func pretty_world(id: String) -> String:
	for m in Engine.get_main_loop().root.get_node("Data").MAPS:
		if m.id == id: return m.name
	return id
static func _log(s: Dictionary, t: String) -> void:
	s.log.push_front(t)
	while s.log.size() > 8: s.log.pop_back()
static func _check(s: Dictionary) -> void:
	if held(s, s.them).is_empty(): s.over = "won"
	elif held(s, s.us).is_empty(): s.over = "lost"
static func _next_turn(s: Dictionary) -> void:
	s.turn += 1; s.phase = "attack"; s.target = ""; var gain := 1 + held(s, s.us).size() / 4; s.supply += gain; _log(s, "Turn %d: %d supply arrived." % [s.turn, gain])
static func _enemy_move(s: Dictionary) -> void:
	var opts := reachable(s, s.them)
	if opts.is_empty() or held(s, s.them).is_empty(): _next_turn(s); return
	var best := ""; var top := -INF
	for id in opts: # prefers our worlds, and ones it already surrounds
		var sc := randf() * 2.5 + (1.4 if s.owners[id] == s.us else 0.6)
		for n in Worlds.neighbours(id): sc += 0.7 if s.owners[n] == s.them else (-0.35 if s.owners[n] == s.us else 0.0)
		if sc > top: top = sc; best = id
	if s.owners[best] == "": s.owners[best] = s.them; _log(s, "Turn %d: the enemy settled %s." % [s.turn, pretty_world(best)]); _next_turn(s)
	else: s.phase = "defend"; s.target = best; _log(s, "Turn %d: the enemy marches on %s." % [s.turn, pretty_world(best)])
## Chance that the garrison holds without the player.
static func garrison_odds(s: Dictionary) -> float:
	var o: float = 0.4 - 0.2 * float(s.difficulty)
	for n in Worlds.neighbours(s.target): o += 0.08 if s.owners[n] == s.us else -0.04
	return clampf(o + (0.15 if s.asset != "" else 0.0), 0.1, 0.8)
