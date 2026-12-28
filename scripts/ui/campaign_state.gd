extends RefCounted
## Rules and save file of the campaign. Twelve races each start on their home world. Each turn you strike one bordering world, then the
## others invade each other, you, and your allies. Pacts: up to two allies who never attack you and send soldiers to your battles.
## The other races form leagues of their own. The first side whose worlds number GOAL wins.
static var path := "user://campaign.json"        # tests point this at a file of their own so a real campaign is never touched
const Worlds := preload("res://scripts/ui/worlds.gd")
const GOAL := 8
const MAX_PACTS := 2
const PACT_COST := 2
## Bought with supply, spent on the next battle.
const ASSETS := {
	"levies": {"name": "Fresh Levies", "cost": 2, "text": "+40 reinforcements for your side"},
	"sappers": {"name": "Night Sappers", "cost": 2, "text": "Enemy starts with 40 fewer reinforcements"},
	"veterans": {"name": "Old Campaigners", "cost": 3, "text": "Enemy commanders fight worse"}}

static func _data() -> Node: return Engine.get_main_loop().root.get_node("Data")
static func race(f: String) -> String: return _data().FACTIONS[f].name

## phase: attack (your move) | defend (your world is invaded) | aid (an ally's world is invaded)
static func fresh(us: String, difficulty: float) -> Dictionary:
	var o := {}
	for id in Worlds.POS: o[id] = _data().native_of(id)
	var others: Array = _data().FACTIONS.keys().filter(func(f): return f != us); others.shuffle(); var leagues := []
	for i in 3: leagues.append([others[i * 2], others[i * 2 + 1]])
	var s := {"v": 2, "us": us, "difficulty": difficulty, "owners": o, "pacts": [], "refused": {}, "leagues": leagues, "turn": 1, "supply": 3, "phase": "attack", "target": "", "foe": "", "queue": [], "asset": "", "live": false, "log": [], "won": 0, "lost": 0, "over": ""}
	for l in leagues: _log(s, "%s and %s have joined forces." % [race(l[0]), race(l[1])])
	_log(s, "Twelve races, twelve worlds. Choose where to strike, or who to trust."); return s
static func read() -> Dictionary:
	if not FileAccess.file_exists(path): return {}
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not d is Dictionary or int(d.get("v", 0)) != 2 or not d.get("owners") is Dictionary: return {}
	for id in Worlds.POS:
		if not d.owners.has(id): return {}
	return d
static func write(s: Dictionary) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(s, "\t"))
static func erase() -> void:
	if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
## Marks whether the battle now running belongs to the campaign.
static func set_live(on: bool) -> void:
	var s := read()
	if not s.is_empty() and bool(s.live) != on: s.live = on; write(s)

static func held(s: Dictionary, f: String) -> Array: return s.owners.keys().filter(func(k): return s.owners[k] == f)
## Everyone on the same side as a race, itself included.
static func side(s: Dictionary, f: String) -> Array:
	if f == s.us or f in s.pacts: return [s.us] + s.pacts
	for l in s.leagues: if f in l: return l
	return [f]
static func side_worlds(s: Dictionary, f: String) -> int:
	var n := 0
	for r in side(s, f): n += held(s, r).size()
	return n
## Worlds a race can invade: next to one held by its side, and not held by its side.
static func reachable(s: Dictionary, f: String) -> Array:
	var r := []; var ours := side(s, f)
	if held(s, f).is_empty(): return r
	for id in s.owners:
		if s.owners[id] in ours: continue
		for n in Worlds.neighbours(id):
			if s.owners[n] == f or (f == s.us and s.owners[n] in ours): r.append(id); break
	return r
static func buy(s: Dictionary, asset: String) -> bool:
	if s.asset == asset: s.supply += ASSETS[asset].cost; s.asset = ""; write(s); return true
	var refund: int = ASSETS[s.asset].cost if s.asset != "" else 0
	if s.supply + refund < ASSETS[asset].cost: return false
	s.supply += refund - ASSETS[asset].cost; s.asset = asset; write(s); return true

# ---- pacts ----
## "" when a pact can be offered, otherwise the reason it cannot.
static func pact_block(s: Dictionary, f: String) -> String:
	if f == s.us or f in s.pacts: return "Already on your side."
	if held(s, f).is_empty(): return "They have no world left."
	if s.pacts.size() >= MAX_PACTS: return "You already have %d allies." % MAX_PACTS
	if int(s.refused.get(f, -9)) >= int(s.turn): return "They turned you down this turn."
	if s.supply < PACT_COST: return "Needs %d supply." % PACT_COST
	return ""
static func pact_odds(s: Dictionary, f: String) -> float:
	var o := 0.55 - 0.08 * (held(s, f).size() - 1) - (0.3 if side(s, f).size() > 1 else 0.0)
	for id in held(s, f): # a hostile neighbour makes a friend welcome
		for n in Worlds.neighbours(id): if not s.owners[n] in side(s, f) and s.owners[n] != s.us: o += 0.05
	return clampf(o, 0.1, 0.9)
static func offer(s: Dictionary, f: String) -> bool:
	if pact_block(s, f) != "": return false
	s.supply -= PACT_COST; var yes := randf() < pact_odds(s, f)
	if yes:
		s.leagues = s.leagues.filter(func(l): return not f in l); s.pacts.append(f); _log(s, "Turn %d: %s signed a pact with us." % [s.turn, race(f)])
	else: s.refused[f] = s.turn; _log(s, "Turn %d: %s refused our pact." % [s.turn, race(f)])
	if s.target != "" and s.owners[s.target] in side(s, s.us): s.target = ""
	_check(s); write(s); return yes
static func break_pact(s: Dictionary, f: String) -> void:
	s.pacts.erase(f); s.refused[f] = int(s.turn) + 3; _log(s, "Turn %d: we broke our pact with %s." % [s.turn, race(f)]); write(s)
static func _partner(s: Dictionary, f: String) -> String:
	for r in side(s, f): if r != f and not held(s, r).is_empty(): return r
	return ""

## Who we fight in the pending battle.
static func foe(s: Dictionary) -> String: return s.owners[s.target] if s.phase == "attack" else s.foe
static func battle_cfg(s: Dictionary) -> Dictionary:
	var them := foe(s); var ours := 150; var theirs := 150; var d: float = clampf(s.difficulty + 0.02 * (side_worlds(s, s.us) - 3), 0.05, 1.0); var D := _data()
	if s.phase != "attack": ours += 20
	if D.native_of(s.target) == s.us: ours += 20      # home soil
	elif D.native_of(s.target) == them: theirs += 20
	match s.asset:
		"levies": ours += 40
		"sappers": theirs -= 40
		"veterans": d *= 0.6
	var pal: String = s.owners[s.target] if s.phase == "aid" else _partner(s, s.us)
	return {"map": s.target, "factions": [s.us, them], "allies": [pal, _partner(s, them)], "player_team": 0, "bots_per_team": 16, "tickets": mini(ours, theirs), "tickets_by_team": [ours, theirs], "difficulty": d, "heroes": true, "mode": "conquest", "campaign": true}

## Applies a finished battle. Returns the state after it.
static func resolve(s: Dictionary, we_won: bool, fought := true) -> Dictionary:
	var nm := pretty_world(s.target); var them := foe(s); s.live = false; s.asset = ""
	if fought: s["won" if we_won else "lost"] += 1
	if s.phase == "attack":
		if we_won: s.owners[s.target] = s.us; _log(s, "Turn %d: we took %s from %s." % [s.turn, nm, race(them)])
		else: _log(s, "Turn %d: %s threw back our strike on %s." % [s.turn, race(them), nm])
		_check(s)
		if s.over == "": _others_move(s); _advance(s)
	else:
		if we_won: _log(s, "Turn %d: %s held against %s." % [s.turn, nm, race(them)])
		else: s.owners[s.target] = them; _log(s, "Turn %d: %s took %s." % [s.turn, race(them), nm])
		_check(s)
		if s.over == "": _advance(s)
	_check(s); write(s); return s
## Skips your strike this turn.
static func hold(s: Dictionary) -> void:
	s.target = ""; s.supply += 1; _log(s, "Turn %d: we held our ground and gathered supply." % s.turn); _others_move(s); _advance(s); _check(s); write(s)

static func pretty_world(id: String) -> String: return _data().map_def(id).get("name", id)
static func _log(s: Dictionary, t: String) -> void:
	s.log.push_front(t)
	while s.log.size() > 14: s.log.pop_back()
static func _check(s: Dictionary) -> void:
	for f in s.pacts.duplicate(): if held(s, f).is_empty(): s.pacts.erase(f); _log(s, "%s have lost their last world. Our pact ends." % race(f))
	for l in s.leagues: if held(s, l[0]).is_empty() or held(s, l[1]).is_empty(): s.leagues = s.leagues.filter(func(q): return q != l)
	if held(s, s.us).is_empty(): s.over = "lost"; return
	if side_worlds(s, s.us) >= GOAL: s.over = "won"; return
	for f in _data().FACTIONS: if not f in side(s, s.us) and side_worlds(s, f) >= GOAL: s.over = "lost"; return

## The other races invade. Their own wars are settled at once; attacks on you or an ally wait for your answer.
static func _others_move(s: Dictionary) -> void:
	s.queue = []; var order: Array = _data().FACTIONS.keys().filter(func(f): return f != s.us and not held(s, f).is_empty()); order.shuffle(); var on_us := 0; var on_ally := 0; var moves := 0
	for f in order:
		if moves >= 4 or held(s, f).is_empty() or randf() > 0.5: continue
		var opts := reachable(s, f)
		if opts.is_empty(): continue
		var best := ""; var top := -INF
		for id in opts:
			var sc := randf() * 2.0 + (0.4 if s.owners[id] == s.us else 0.0) - (0.8 if _data().native_of(id) == s.owners[id] else 0.0)
			for n in Worlds.neighbours(id): sc += 0.5 if s.owners[n] in side(s, f) else 0.0
			if sc > top: top = sc; best = id
		var who: String = s.owners[best]; moves += 1
		if who == s.us:
			if on_us == 0 and not f in s.pacts: s.queue.append({"kind": "defend", "target": best, "foe": f}); on_us += 1
		elif who in s.pacts:
			if on_ally == 0: s.queue.append({"kind": "aid", "target": best, "foe": f}); on_ally += 1
		elif randf() < odds(s, f, best): s.owners[best] = f; _log(s, "Turn %d: %s took %s from %s." % [s.turn, race(f), pretty_world(best), race(who)]); _check(s)
		else: _log(s, "Turn %d: %s threw %s back from %s." % [s.turn, race(who), race(f), pretty_world(best)])
		if s.over != "": return
## Chance that an invasion succeeds when nobody plays it.
static func odds(s: Dictionary, f: String, id: String) -> float:
	var o := 0.45 - (0.08 if _data().native_of(id) == s.owners[id] else 0.0)
	for n in Worlds.neighbours(id): o += 0.06 if s.owners[n] in side(s, f) else (-0.05 if s.owners[n] in side(s, s.owners[id]) else 0.0)
	return clampf(o, 0.15, 0.8)
static func _advance(s: Dictionary) -> void:
	while not s.queue.is_empty():
		var q: Dictionary = s.queue.pop_front(); var who: String = s.owners[q.target]
		if held(s, q.foe).is_empty() or not (who == s.us if q.kind == "defend" else who in s.pacts): continue
		s.phase = q.kind; s.target = q.target; s.foe = q.foe; _log(s, "Turn %d: %s are invading %s." % [s.turn, race(q.foe), pretty_world(q.target)]); return
	s.turn += 1; s.phase = "attack"; s.target = ""; s.foe = ""; var gain := 1 + side_worlds(s, s.us) / 3; s.supply += gain; _log(s, "Turn %d: %d supply arrived." % [s.turn, gain])
## Chance that the garrison holds without the player.
static func garrison_odds(s: Dictionary) -> float:
	return clampf(1.0 - odds(s, s.foe, s.target) - 0.15 * float(s.difficulty) + (0.15 if s.asset != "" else 0.0), 0.1, 0.85)
