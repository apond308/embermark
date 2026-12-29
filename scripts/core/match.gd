extends Node3D
## One battle: loads the map, owns posts, units, vehicles and tickets, applies the rules and reports the result.
## Usage: var m = load("res://scripts/core/match.gd").new(); m.setup(cfg); add_child(m); await m.ready_to_start; m.start()

signal ready_to_start

const FALLBACK_MAP := "proving_ground"
const DRAIN_INTERVAL := 4.0           # seconds per enemy ticket while holding most of the posts
const DRAIN_BEHIND := 2.0             # the same for a side that trails by DRAIN_GAP of the starting tickets: a counter-attack pays off
const DRAIN_AHEAD := 6.0              # and for a side that leads by as much
const DRAIN_GAP := 0.08
const WIPE_TIME := 15.0
const VEHICLE_RESPAWN := 30.0
const VEHICLE_ABANDON := 60.0
const OOB_TIME := 8.0
const PLAYER_RESPAWN_DELAY := 3.0
const HERO_FIRST := 220
const HERO_STEP := 320
const NAV_WAIT := 20.0
const LOW_TICKETS := [50, 20, 10, 5]
const SCORE := {"kill": 10, "hero_kill": 40, "capture": 25, "neutralise": 15, "vehicle": 20, "heal_per_hp": 0.08}

var cfg := {}
var kit
var units: Array = []
var vehicles: Array = []
var posts: Array = []
var tickets: Array = [150, 150]        # everyone each army has left, on the field or waiting to deploy. Never less than alive_count()
var start_tickets := [150, 150]        # what each side began with
var player = null
var controller: Node
var combat: Node
var ai: Node
var nav
var hud = null
var menu_open := false                 ## online the battle goes on behind the pause menu
var elapsed := 0.0
var over := false
var started := false
var stats := {}                       ## unit instance id -> {name, team, kills, deaths, captures, score, class_id, is_player}
var result := {}

var team_score: Array = [0.0, 0.0]
var kills: Array = [0, 0]
var hero_unlocked_at: Array = [-1.0, -1.0]   ## match time of the pending hero unlock, -1 when none
var wipe_left: Array = [-1.0, -1.0]          ## seconds until a team with no posts and no soldiers loses, -1 when safe
var player_oob_left := -1.0                  ## seconds left to return to the battle, -1 when inside
## Everyone who plays rather than watches the computer play: id -> {name, team, unit, died_at, pending, watching, stat}. On one computer that
## is just person 1. `player` is always the soldier of the person sitting here, whose id is `me`.
var people := {}
var me := 1
var net: Node = null                         ## scripts/net/battle.gd during an online battle
var guest := false                           ## online, and somebody else's computer runs this battle

var world: Node3D
var units_node: Node3D
var vehicles_node: Node3D
var projectiles_node: Node3D
var fx_node: Node3D

var _rng := RandomNumberGenerator.new()
var _drain: Array = [0.0, 0.0]
var _bled: Array = [false, false]
var _pool: Array = [[], []]                  # stats ids of dead bots, waiting to be handed to the next recruit
var _hero_goal: Array = [HERO_FIRST, HERO_FIRST]
var _hero_next: Array = [0, 0]
var _oob := {}                               # unit instance id -> seconds outside
var _pads: Array = []
var _slow_t := 0.0
var _low_said: Array = [0, 0]
var _nav_wait := 0.0
var _map_info := {}
var _names := {}                            # soldier names already given out

func setup(config: Dictionary) -> void:
	cfg = {"map": FALLBACK_MAP, "factions": ["concord", "syndicate"], "player_team": 0, "bots_per_team": 16, "tickets": 150,
		"difficulty": 0.5, "heroes": true, "mode": "conquest"}
	cfg.merge(config, true)
	var uneven: Array = cfg.get("tickets_by_team", [cfg.tickets, cfg.tickets])      # campaign battles may start unequal
	tickets = [int(uneven[0]), int(uneven[1])]; start_tickets = tickets.duplicate()
	name = "Match"
	if cfg.get("online", false):
		net = Net.battle; guest = not Net.is_host; me = Net.me
	for id: int in cfg.get("people", {}): add_person(id, cfg.people[id].name, cfg.people[id].team)
	if people.is_empty(): add_person(1, str(cfg.get("player_name", "You")), int(cfg.player_team))
	if net != null: net.begin(self)

func add_person(id: int, called: String, team: int) -> void:
	people[id] = {"name": called, "team": team, "unit": null, "died_at": -100.0, "pending": {}, "watching": team < 0, "stat": 0}

## Somebody left an online battle.
func remove_person(id: int) -> void:
	if not people.has(id): return
	_withdraw(id); people.erase(id)

func _ready() -> void:
	_rng.randomize()
	process_physics_priority = -30        # rules first, then navigation, controller and AI, then units
	for n: String in ["World", "Units", "Vehicles", "Projectiles", "Fx"]:
		var node := Node3D.new(); node.name = n; add_child(node)
	world = $World; units_node = $Units; vehicles_node = $Vehicles; projectiles_node = $Projectiles; fx_node = $Fx
	Bus.unit_killed.connect(_on_unit_killed)
	Bus.unit_healed.connect(_on_unit_healed)
	Bus.vehicle_destroyed.connect(_on_vehicle_destroyed)
	Bus.post_captured.connect(_on_post_captured)
	Bus.post_neutralized.connect(_on_post_neutralized)
	_load_map(str(cfg.map))
	# colliders need a physics tick before anything can be placed on them
	await get_tree().physics_frame
	await get_tree().physics_frame
	_make_posts()
	_make_pads()
	if not guest: nav = _make_system("res://scripts/ai/nav.gd", "Nav")
	combat = _make_system("res://scripts/combat/combat.gd", "Combat")
	if not guest: ai = _make_system("res://scripts/ai/ai_director.gd", "Ai")
	controller = _make_system("res://scripts/core/player_controller.gd", "Controller")
	await _warm_up()
	while nav != null and nav.has_method("is_ready") and not nav.is_ready() and _nav_wait < NAV_WAIT:
		_nav_wait += get_physics_process_delta_time()
		await get_tree().physics_frame
	if _nav_wait >= NAV_WAIT: push_warning("match: navigation was not ready after %ds, starting anyway" % int(NAV_WAIT))
	ready_to_start.emit()

## Builds every soldier and vehicle this battle can use and shows each for a moment behind the loading page, so meshes and
## shaders are ready before the first spawn instead of stalling the game.
func _warm_up() -> void:
	var cam := get_viewport().get_camera_3d()
	var stage := Node3D.new(); stage.name = "WarmUp"; add_child(stage)
	if cam != null: stage.global_transform = cam.global_transform.translated_local(Vector3(0, -1.0, -9.0))
	var soldier := load("res://scripts/units/soldier_model.gd") as GDScript
	var hull := load("res://scripts/vehicles/vehicle_model.gd") as GDScript
	var kinds := {}
	for d: Dictionary in _pads: kinds[d["class"]] = true
	for team in 2:
		var f: Dictionary = Data.FACTIONS[faction_of(team)]
		for id: String in f.classes + (f.heroes if cfg.heroes else []):
			if soldier == null or not soldier.can_instantiate(): break
			var s: Node3D = soldier.new(); stage.add_child(s); s.build(id, team_color(team)); s.position.x = randf_range(-3.0, 3.0)
			await get_tree().process_frame
		for k: String in kinds:
			if hull == null or not hull.can_instantiate(): break
			var v: Node3D = hull.new(); stage.add_child(v); v.build(f.vehicles[k], team_color(team))
			await get_tree().process_frame
	await get_tree().process_frame
	stage.queue_free()

func start() -> void:
	if started: return
	started = true
	for pad in _pads: pad.wait = 0.0
	Bus.match_started.emit(self)
	for t in 2: Bus.tickets_changed.emit(t, tickets[t])

func _make_system(path: String, node_name: String) -> Node:
	if not ResourceLoader.exists(path):
		push_warning("match: %s is missing" % path); return null
	var script: GDScript = load(path)
	if script == null or not script.can_instantiate():
		push_warning("match: %s does not compile" % path); return null
	var n: Node = script.new()
	n.name = node_name
	if n.has_method("setup"): n.setup(self)
	add_child(n)
	return n

func _load_map(id: String) -> void:
	kit = load("res://scripts/world/map_kit.gd").new(world, hash(id) & 0xffff)
	var path := "res://scripts/maps/%s.gd" % id
	var script: GDScript = load(path) if ResourceLoader.exists(path) else null
	if script == null or not script.can_instantiate():
		push_warning("match: map '%s' is not available, using %s" % [id, FALLBACK_MAP])
		script = load("res://scripts/maps/%s.gd" % FALLBACK_MAP)
	script.new().build(kit)
	kit.finish()
	_map_info = Data.map_def(id)

func _make_posts() -> void:
	var script: GDScript = load("res://scripts/core/command_post.gd")
	for d: Dictionary in kit.posts:
		var p: Node3D = script.new()
		p.setup(self, d)
		add_child(p)
		posts.append(p)
		# the brazier is part of the world, so navigation and bullets treat it like any other obstacle
		var c := CollisionShape3D.new(); var cyl := CylinderShape3D.new()
		cyl.radius = p.COLLIDER_RADIUS; cyl.height = 3.0
		c.shape = cyl; c.position = d.pos + Vector3.UP * 1.2
		kit.body.add_child(c)

# --- queries --------------------------------------------------------------------------------------------------------

func faction_of(team: int) -> String:
	return str(cfg.factions[clampi(team, 0, 1)])

func team_color(team: int) -> Color:
	if team < 0: return Color("aeb4b8")
	return Data.FACTIONS[faction_of(team)].color

## Bright identifying colour for posts, map pins and other markers. The base colours are all muted slates.
func marker_color(team: int) -> Color:
	if team < 0: return Color("aeb4b8")
	return Data.FACTIONS[faction_of(team)].accent

func posts_of(team: int) -> Array:
	var out := []
	for p in posts:
		if p.team == team: out.append(p)
	return out

## Posts where `team` can deploy: its own, except those under attack. When all are under attack, any of its own will do.
func open_posts(team: int) -> Array:
	var own := posts_of(team)
	var out := own.filter(func(p): return not p.under_attack())
	return own if out.is_empty() else out

func post_by_id(id: String) -> Node3D:
	for p in posts:
		if p.id == id: return p
	return null

func nearest_post(pos: Vector3) -> Node3D:
	var best: Node3D = null; var bd := INF
	for p in posts:
		var d: float = p.global_position.distance_squared_to(pos)
		if d < bd: bd = d; best = p
	return best

func alive_count(team: int) -> int:
	var n := 0
	for u in units:
		if is_instance_valid(u) and u.alive and u.team == team: n += 1
	return n

func enemies_near(pos: Vector3, team: int, radius: float) -> Array:
	var out := []
	var r2 := radius * radius
	for u in units:
		if is_instance_valid(u) and u.alive and u.team != team and u.global_position.distance_squared_to(pos) <= r2: out.append(u)
	return out

## True while `team` holds more than half of the posts and so drains the other side.
func is_dominating(team: int) -> bool:
	return posts_of(team).size() * 2 > posts.size()

## A random clear, standable point in the ring of a post, preferring spots away from enemies.
func spawn_point(post: Node3D) -> Vector3:
	var space := get_world_3d().direct_space_state
	var c: Vector3 = post.global_position
	var foes := enemies_near(c, post.team if post.team >= 0 else 0, 30.0)
	var shape := CapsuleShape3D.new(); shape.radius = 0.5; shape.height = 1.7
	var sq := PhysicsShapeQueryParameters3D.new(); sq.shape = shape; sq.collision_mask = 1 | 2 | 4 | 8
	var best := Vector3.INF; var best_score := -INF; var found := 0
	for i in 28:
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(2.2, maxf(3.0, post.radius - 0.8))
		var from := c + Vector3(sin(a) * r, 1.6, cos(a) * r)
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(c + Vector3.UP * 1.6, from, 1)).is_empty(): continue
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 4.0, 1))
		if hit.is_empty() or (hit.normal as Vector3).y < 0.75: continue
		var p: Vector3 = hit.position + Vector3.UP * 0.05
		sq.transform = Transform3D(Basis.IDENTITY, p + Vector3.UP * 1.0)
		if not space.intersect_shape(sq, 1).is_empty(): continue
		var near := 30.0
		for f in foes: near = minf(near, f.global_position.distance_to(p))
		if near > best_score: best_score = near; best = p
		found += 1
		if found >= 4: break
	return best if found > 0 else c + Vector3(1.8, 0.4, 0).rotated(Vector3.UP, _rng.randf() * TAU)

## Facing for a fresh spawn: toward the closest post that is not ours, else the middle of the map.
func spawn_yaw(pos: Vector3, team: int) -> float:
	var target := Vector3.ZERO; var bd := INF
	for p in posts:
		if p.team == team: continue
		var d: float = p.global_position.distance_squared_to(pos)
		if d < bd: bd = d; target = p.global_position
	var v := target - pos
	return atan2(-v.x, -v.z) if Vector2(v.x, v.z).length() > 0.5 else 0.0

# --- spawning -------------------------------------------------------------------------------------------------------

## Soldiers of `team` who are not on the field yet and may still be sent in. Everyone who waits to deploy has a place kept for them.
func waiting(team: int) -> int:
	var kept := 0
	for id in people: if people[id].team == team and not people[id].watching and not is_alive(id): kept += 1
	return maxi(0, tickets[team] - alive_count(team) - kept)

func is_alive(id: int) -> bool:
	var u = people[id].unit if people.has(id) else null
	return u != null and is_instance_valid(u) and u.alive

## How many people fight on a side.
func people_on(team: int) -> int:
	var n := 0
	for id in people: if people[id].team == team: n += 1
	return n

## False once everyone the player's army has left is already on the field.
func player_may_deploy() -> bool:
	var team := int(cfg.player_team)
	return team >= 0 and not over and tickets[team] > alive_count(team)

## `person` is who will play this soldier, 0 for a bot.
func spawn_unit(class_id: String, team: int, pos: Vector3, yaw: float, person := 0):
	if over: return null
	if (tickets[team] - alive_count(team) if person != 0 else waiting(team)) <= 0: return null
	var def: Dictionary = Data.unit_def(class_id)
	if def.hero:
		if not hero_available(team).has(class_id): return null
		hero_unlocked_at[team] = -1.0
	var script: GDScript = load("res://scripts/units/unit.gd")
	if script == null or not script.can_instantiate(): return null
	var u = script.new()
	u.setup(self, class_id, team, person == me)
	u.person = person; u.remote = net != null and not net.runs(u)
	u.position = pos; u.yaw = yaw; u.rotation.y = yaw
	_enlist(u, person)
	units.append(u)
	units_node.add_child(u)
	if person != 0: people[person].unit = u
	if person == me: player = u
	if net != null: net.adopt(u)
	Bus.unit_spawned.emit(u)
	return u

## Scoreboard rows belong to people, not bodies: a recruit takes over the row of a fallen comrade.
func _enlist(u, person: int) -> void:
	var rec := {}
	if person != 0:
		var p: Dictionary = people[person]
		if stats.has(p.stat): rec = stats[p.stat]; stats.erase(p.stat)
		if rec.is_empty() or rec.team != u.team: rec = _new_record(p.name, u.team, person)
		p.stat = u.get_instance_id()
	else:
		while not _pool[u.team].is_empty() and rec.is_empty():
			var old: int = _pool[u.team].pop_front()
			if stats.has(old): rec = stats[old]; stats.erase(old)
		if rec.is_empty(): rec = _new_record(_make_name(faction_of(u.team)), u.team, 0)
	rec.class_id = u.class_id
	u.unit_name = rec.name if not u.is_hero or (person != 0 and net != null) else u.def.name
	stats[u.get_instance_id()] = rec

func _new_record(n: String, team: int, person: int) -> Dictionary:
	return {"name": n, "team": team, "kills": 0, "deaths": 0, "captures": 0, "score": 0, "class_id": "", "is_player": person == me, "person": person}

const NAMES := {
	"concord": [["Bram", "Sorrel", "Oleander", "Fenn", "Hazel", "Quill", "Tamsin", "Alder", "Rue", "Corin", "Maple", "Yarrow"], ["Rootwell", "Barkley", "Underbough", "Pith", "Graftson", "Mossend", "Applegarth", "Sapwood", "Thistledown", "Windfall"]],
	"syndicate": [["Gus", "Marta", "Dov", "Ilse", "Rook", "Petra", "Hob", "Greta", "Anselm", "Vik", "Tilda", "Osk"], ["Slagworth", "Coalbrook", "Ironside", "Ratchet", "Bolt", "Shaftoe", "Grindle", "Pickard", "Tonnage", "Weldon"]],
	"choir": [["Third", "Low", "Bright", "Falling", "Suspended", "Minor", "Open", "Grave", "Rising", "Hollow", "Second", "Still"], ["Cadence", "Interval", "Overtone", "Refrain", "Tremor", "Fifth", "Ostinato", "Drone", "Resonance", "Rest"]],
	"tidebound": [["Ixo", "Tamru", "Nerai", "Cato", "Vashti", "Oruun", "Zell", "Wick", "Senna", "Dhal", "Kerra", "Umi"], ["Farlight", "of the Third Sun", "Ashborn", "Longroad", "Starless", "Sevenmoons", "of the Red Sun", "Waykeeper", "Emberless", "of the Last Sun"]],
}

func _make_name(faction: String) -> String:
	var parts: Array = NAMES[faction] if NAMES.has(faction) else Data.Races.RACES[faction].names
	for i in 20:
		var n := "%s %s" % [parts[0][_rng.randi() % parts[0].size()], parts[1][_rng.randi() % parts[1].size()]]
		if not _names.has(n): _names[n] = true; return n
	return "%s %s" % [parts[0][_rng.randi() % parts[0].size()], parts[1][_rng.randi() % parts[1].size()]]

## Deploy the player. `post` is a post node or its id. Returns false when the request cannot be honoured.
## Requests made during the short respawn delay are held and carried out as soon as it ends.
func request_player_spawn(class_id: String, post) -> bool:
	var team := int(cfg.player_team)
	if over or team < 0 or is_player_alive() or not player_may_deploy(): return false
	if post is String: post = post_by_id(post)
	if post == null or post.team != team:
		Bus.ui_sound.emit("deny"); return false
	if not (Data.FACTIONS[faction_of(team)].classes as Array).has(class_id) and not hero_available(team).has(class_id):
		Bus.ui_sound.emit("deny"); return false
	if guest: net.ask(["spawn", class_id, post.id]); return true
	return request_spawn(me, class_id, post.id)

## The same for anybody. False when the request makes no sense.
func request_spawn(id: int, class_id: String, post_id: String) -> bool:
	if not people.has(id) or over or people[id].team < 0 or is_alive(id): return false
	var team: int = people[id].team; var post := post_by_id(post_id)
	if post == null or post.team != team or tickets[team] <= alive_count(team): return false
	if not (Data.FACTIONS[faction_of(team)].classes as Array).has(class_id) and not hero_available(team).has(class_id): return false
	people[id].watching = false
	people[id].pending = {"class": class_id, "post": post}
	_try_spawn(id)
	return true

## Takes back a deploy request that is still waiting for the respawn delay.
func cancel_player_spawn() -> void:
	if guest: net.ask(["cancel"])
	else: cancel_spawn(me)
func cancel_spawn(id: int) -> void: if people.has(id): people[id].pending = {}

func player_respawn_in() -> float: return respawn_in(me)
func respawn_in(id: int) -> float:
	return maxf(0.0, people[id].died_at + PLAYER_RESPAWN_DELAY - elapsed) if people.has(id) else 0.0

func is_player_alive() -> bool:
	return player != null and is_instance_valid(player) and player.alive

func _try_spawn(id: int) -> void:
	var p: Dictionary = people[id]
	if p.pending.is_empty() or respawn_in(id) > 0.0 or not started: return
	var post: Node3D = p.pending.post
	var class_id: String = p.pending["class"]
	p.pending = {}
	var team: int = p.team
	var ours := open_posts(team)
	if ours.is_empty(): return
	if not ours.has(post): post = ours[0]
	if Data.HEROES.has(class_id) and not hero_available(team).has(class_id):
		class_id = Data.FACTIONS[faction_of(team)].classes[0]
	var pos := spawn_point(post)
	spawn_unit(class_id, team, pos, spawn_yaw(pos, team), id)

## The player leaves the body without a death on the record and watches with the free camera.
func player_switch_to_spectate() -> void:
	if guest: net.ask(["watch"]); people[me].watching = true
	else: watch(me)
	player = null
	if controller != null: controller.set_spectate(true)

## Somebody watches from now on, and no place is kept for them.
func watch(id: int) -> void:
	if not people.has(id): return
	_withdraw(id); people[id].watching = true

## Takes a person's soldier off the field without a death on the record.
func _withdraw(id: int) -> void:
	people[id].pending = {}
	if not is_alive(id): return
	var u = people[id].unit
	if u.vehicle != null and is_instance_valid(u.vehicle):
		var v = u.vehicle; v.exit(u)
		if u.vehicle != null: v.seats[u.seat] = null; u.vehicle = null; v._hand_over()      # too high to climb out
	units.erase(u); people[id].unit = null
	u.alive = false
	if net != null: net.removed(u)
	u.queue_free()

# --- heroes ---------------------------------------------------------------------------------------------------------

func hero_available(team: int) -> Array[String]:
	var out: Array[String] = []
	if not cfg.heroes or over or team < 0 or hero_unlocked_at[team] < 0.0: return out
	for u in units:
		if is_instance_valid(u) and u.alive and u.team == team and u.is_hero: return out
	for h: String in Data.FACTIONS[faction_of(team)].heroes: out.append(h)
	return out

func add_score(unit, amount: float) -> void:
	if unit == null or not is_instance_valid(unit) or over: return
	var rec: Dictionary = stats.get(unit.get_instance_id(), {})
	if not rec.is_empty(): rec.score += roundi(amount)
	_team_scored(unit.team, amount)

func _team_scored(team: int, amount: float) -> void:
	team_score[team] += amount
	if team_score[team] < _hero_goal[team]: return
	_hero_goal[team] += HERO_STEP
	if not cfg.heroes or hero_unlocked_at[team] >= 0.0: return
	hero_unlocked_at[team] = elapsed
	var heroes: Array = Data.FACTIONS[faction_of(team)].heroes
	var id: String = heroes[_hero_next[team] % heroes.size()]
	_hero_next[team] += 1
	Bus.hero_ready.emit(team, id)
	Bus.announce.emit("A hero stands ready", team)

# --- events ---------------------------------------------------------------------------------------------------------

func _attacker_unit(a):
	if a == null or not is_instance_valid(a): return null
	if a.get("class_id") != null: return a
	var seats = a.get("seats")      # a vehicle: credit its driver
	return seats[0] if seats is Array and not seats.is_empty() and seats[0] != null and is_instance_valid(seats[0]) else null

func _on_unit_killed(unit, killer, _weapon_id) -> void:
	var id: int = unit.get_instance_id()
	_oob.erase(id)
	if unit.person != 0 and people.has(unit.person): people[unit.person].died_at = elapsed
	if unit.is_player: player_oob_left = -1.0
	if guest: return
	if stats.has(id):
		stats[id].deaths += 1
		if unit.person == 0: _pool[unit.team].append(id)
	var k = _attacker_unit(killer)
	if k != null and k.team != unit.team:
		kills[k.team] += 1
		var kid: int = k.get_instance_id()
		if stats.has(kid): stats[kid].kills += 1
		add_score(k, SCORE.hero_kill if unit.is_hero else SCORE.kill)
	_spend_ticket(unit.team)      # last, so the result of a final kill includes that kill

func _on_unit_healed(unit, amount, healer) -> void:
	if guest: return
	var h = _attacker_unit(healer)
	if h != null and h != unit: add_score(h, float(amount) * SCORE.heal_per_hp)

func _on_post_captured(post, team) -> void:
	if guest: return
	for u in post.occupants[team]:
		if not is_instance_valid(u): continue
		if stats.has(u.get_instance_id()): stats[u.get_instance_id()].captures += 1
		add_score(u, SCORE.capture)
	if started: Bus.announce.emit("%s holds %s" % [Data.FACTIONS[faction_of(team)].name, post.post_name], -1)

func _on_post_neutralized(post, prev_team) -> void:
	if guest: return
	for u in post.occupants[1 - prev_team]: add_score(u, SCORE.neutralise)
	Bus.announce.emit("We have lost %s" % post.post_name, prev_team)

func _spend_ticket(team: int) -> void:
	if over: return
	tickets[team] = maxi(0, tickets[team] - 1)
	Bus.tickets_changed.emit(team, tickets[team])
	while _low_said[team] < LOW_TICKETS.size() and tickets[team] <= LOW_TICKETS[_low_said[team]]:
		if tickets[team] == LOW_TICKETS[_low_said[team]]:
			Bus.announce.emit("Only %d reinforcements left" % tickets[team], team)
			if tickets[team] <= 10 and people_on(1 - team) > 0: Bus.announce.emit("Only %d enemies left" % tickets[team], 1 - team)
		_low_said[team] += 1
	if tickets[team] <= 0: end_match(1 - team, "tickets")

# --- rules ----------------------------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not started: return
	elapsed += delta
	_prune()
	if over: return
	if guest: _guest_rules(delta); return
	for id in people: _try_spawn(id)
	_check_last_stand()
	for t in 2: _tick_drain(t, delta)
	_slow_t += delta
	if _slow_t >= 0.25:
		_check_bounds(_slow_t)
		if not over: _check_wipe(_slow_t)
		if not over: _tick_pads(_slow_t)
		_slow_t = 0.0

func _check_last_stand() -> void:
	if int(cfg.player_team) >= 0 and not is_player_alive() and player_respawn_in() <= 0.0 and not player_may_deploy() and controller != null and not controller.spectating:
		player_switch_to_spectate()
		_whisper("No reinforcements left. Your last soldiers fight on")

## An announcement for the person at this computer only.
func _whisper(text: String) -> void:
	if net != null: net.hush = true
	Bus.announce.emit(text, int(cfg.player_team))
	if net != null: net.hush = false

## An online guest keeps only its own warnings; the host runs the rules.
func _guest_rules(delta: float) -> void:
	_check_last_stand()
	_slow_t += delta
	if _slow_t < 0.25: return
	if is_player_alive():
		var b: AABB = kit.bounds; var p: Vector3 = player.global_position
		if p.x >= b.position.x and p.x <= b.end.x and p.z >= b.position.z and p.z <= b.end.z and p.y <= b.end.y: player_oob_left = -1.0
		elif player_oob_left < 0.0: player_oob_left = OOB_TIME; _whisper("Return to the battle")
		else: player_oob_left = maxf(0.0, player_oob_left - _slow_t)
	_slow_t = 0.0

## Online guest: the host says it is over.
func hear_end(r: Dictionary) -> void:
	if over: return
	over = true; tickets = r.tickets; kills = r.kills
	result = r.merged({"stats": stats.duplicate(true), "map": cfg.map, "factions": cfg.factions, "player_team": cfg.player_team, "cfg": cfg})
	Bus.match_ended.emit(result)

func _prune() -> void:
	# in place: other systems keep a reference to these arrays
	for i in range(units.size() - 1, -1, -1):
		if not is_instance_valid(units[i]) or not units[i].alive: units.remove_at(i)
	for i in range(vehicles.size() - 1, -1, -1):
		if not is_instance_valid(vehicles[i]) or not vehicles[i].alive: vehicles.remove_at(i)
	if player != null and (not is_instance_valid(player) or not player.alive): player = null

func _tick_drain(team: int, delta: float) -> void:
	var foe := 1 - team
	if posts.is_empty() or not is_dominating(team):
		_drain[team] = 0.0; _bled[team] = false; return
	if waiting(foe) <= 0: _drain[team] = 0.0; return      # only soldiers still waiting can slip away; the rest have to be beaten
	if not _bled[team]:
		_bled[team] = true
		Bus.announce.emit("The line is breaking: we are losing reinforcements", foe)
	_drain[team] += delta
	var gap := float(tickets[foe]) / maxf(1.0, float(start_tickets[foe])) - float(tickets[team]) / maxf(1.0, float(start_tickets[team]))
	var every := DRAIN_BEHIND if gap >= DRAIN_GAP else (DRAIN_AHEAD if gap <= -DRAIN_GAP else DRAIN_INTERVAL)
	if _drain[team] >= every:
		_drain[team] = 0.0
		_spend_ticket(foe)

func _check_wipe(dt: float) -> void:
	for t in 2:
		if posts_of(t).is_empty() and alive_count(t) == 0:
			wipe_left[t] = (WIPE_TIME if wipe_left[t] < 0.0 else wipe_left[t]) - dt
			if wipe_left[t] <= 0.0:
				wipe_left[t] = 0.0
				end_match(1 - t, "wipe"); return
		else: wipe_left[t] = -1.0

func _check_bounds(dt: float) -> void:
	var b: AABB = kit.bounds
	for u in units.duplicate():
		if not is_instance_valid(u) or not u.alive: continue
		var p: Vector3 = u.global_position
		if p.y < kit.kill_y:
			if u.vehicle != null and is_instance_valid(u.vehicle): u.vehicle.take_damage(1.0e6, null, "")
			if u.alive: u.die(null, "")
			continue
		var id: int = u.get_instance_id()
		var inside: bool = p.x >= b.position.x and p.x <= b.end.x and p.z >= b.position.z and p.z <= b.end.z and p.y <= b.end.y
		if inside:
			if _oob.has(id):
				_oob.erase(id)
				if u.is_player: player_oob_left = -1.0
			continue
		if not _oob.has(id) and u.is_player: _whisper("Return to the battle")
		_oob[id] = float(_oob.get(id, 0.0)) + dt
		if u.is_player: player_oob_left = maxf(0.0, OOB_TIME - _oob[id])
		if _oob[id] >= OOB_TIME: u.die(null, "")
	for v in vehicles.duplicate():
		if is_instance_valid(v) and v.alive and v.global_position.y < kit.kill_y: v.take_damage(1.0e6, null, "")

func end_match(winner: int, reason := "") -> void:
	if over: return
	over = true
	result = {"winner": winner, "reason": reason, "tickets": tickets.duplicate(), "stats": stats.duplicate(true), "map": cfg.map,
		"factions": cfg.factions, "player_team": cfg.player_team, "elapsed": elapsed, "kills": kills.duplicate(), "cfg": cfg}
	Bus.match_ended.emit(result)

# --- vehicles -------------------------------------------------------------------------------------------------------

func _make_pads() -> void:
	if not _map_info.is_empty() and not _map_info.vehicles: return
	for d: Dictionary in kit.vehicle_pads:
		if d["class"] == "flyer" and not _map_info.is_empty() and not _map_info.flyers: continue
		_pads.append({"class": d["class"], "pos": d.pos, "yaw": d.get("yaw", 0.0), "team": int(d.get("team", -1)), "wait": 0.0,
			"vehicle": null, "used": false, "idle": 0.0, "owner": -1, "index": _pads.size()})
		_draw_pad(d)

func _pad_team(pad: Dictionary) -> int:
	if pad.team >= 0: return pad.team
	var p := nearest_post(pad.pos)
	return p.team if p != null else -1

func _tick_pads(dt: float) -> void:
	for pad: Dictionary in _pads:
		var v = pad.vehicle
		if v != null and is_instance_valid(v) and v.alive:
			_watch_parked(pad, v, dt)
			continue
		if v != null:
			pad.vehicle = null; pad.wait = VEHICLE_RESPAWN
		pad.wait -= dt
		if pad.wait > 0.0: continue
		var team := _pad_team(pad)
		if team < 0 or _pad_blocked(pad): continue
		_spawn_vehicle(pad, team)

## Swap a parked, never-used vehicle when its pad changes hands, and recall one abandoned far from home.
func _watch_parked(pad: Dictionary, v, dt: float) -> void:
	var ridden := false
	for s in v.seats:
		if s != null and is_instance_valid(s): ridden = true
	if ridden:
		pad.used = true; pad.idle = 0.0; return
	pad.idle += dt
	var away: bool = v.global_position.distance_to(pad.pos) > 8.0
	var owner_now := _pad_team(pad)
	var stale: bool = not pad.used and owner_now >= 0 and owner_now != pad.owner
	if stale or (away and pad.idle > VEHICLE_ABANDON and enemies_near(v.global_position, -1, 25.0).is_empty()):
		vehicles.erase(v)
		if net != null: net.removed(v)
		v.queue_free()
		pad.vehicle = null; pad.wait = 3.0 if stale else 8.0

func _pad_blocked(pad: Dictionary) -> bool:
	for v in vehicles:
		if is_instance_valid(v) and v.global_position.distance_to(pad.pos) < 6.0: return true
	for u in units:
		if is_instance_valid(u) and u.alive and u.global_position.distance_to(pad.pos) < 3.5: return true
	return false

func _spawn_vehicle(pad: Dictionary, team: int) -> void:
	var path := "res://scripts/vehicles/vehicle.gd"
	if not ResourceLoader.exists(path): return
	var script: GDScript = load(path)
	if script == null or not script.can_instantiate(): return
	var v = script.new()
	v.setup(self, Data.FACTIONS[faction_of(team)].vehicles[pad["class"]], team, pad.pos, pad.yaw)
	v.set("pad", pad)
	pad.vehicle = v; pad.used = false; pad.idle = 0.0; pad.owner = team
	vehicles.append(v)
	vehicles_node.add_child(v)
	if net != null: net.car_added(v)

func _on_vehicle_destroyed(vehicle, killer) -> void:
	for pad: Dictionary in _pads:
		if is_same(pad.vehicle, vehicle):
			pad.vehicle = null; pad.wait = VEHICLE_RESPAWN
	var k = _attacker_unit(killer)
	if k != null and k.team != vehicle.team: add_score(k, SCORE.vehicle)

## Painted chevrons that mark a vehicle pad on the ground.
func _draw_pad(d: Dictionary) -> void:
	var size: float = {"scout": 2.6, "heavy": 4.4, "flyer": 5.0}.get(d["class"], 3.0)
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for corner in 4:
		var b := Basis(Vector3.UP, corner * PI / 2.0)
		for bar: Array in [[Vector3(size, 0, size), Vector3(size - 1.4, 0, size), Vector3(size - 1.4, 0, size - 0.28), Vector3(size - 0.28, 0, size - 0.28)],
				[Vector3(size, 0, size), Vector3(size - 0.28, 0, size - 0.28), Vector3(size - 0.28, 0, size - 1.4), Vector3(size, 0, size - 1.4)]]:
			for i: int in [0, 1, 2, 0, 2, 3]: st.add_vertex(b * bar[i])
	var mi := MeshInstance3D.new(); mi.mesh = st.commit()
	var m := StandardMaterial3D.new(); m.albedo_color = Color("9aa3a9"); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pos: Vector3 = d.pos; var up := Vector3.UP
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 2.0, pos + Vector3.DOWN * 4.0, 1))
	if not hit.is_empty(): pos = hit.position; up = hit.normal
	var fwd := Vector3(-sin(float(d.get("yaw", 0.0))), 0, -cos(float(d.get("yaw", 0.0))))
	var right := fwd.cross(up).normalized()
	mi.transform = Transform3D(Basis(right, up, up.cross(right) * -1.0), pos + up * 0.06)
	world.add_child(mi)

# --- diagnostics ----------------------------------------------------------------------------------------------------

func stats_line() -> String:
	var owners := []
	for p in posts:
		owners.append("%s=%s%s" % [p.id, ["-", "A", "B"][p.team + 1], "" if p.progress <= 0.0 else "(%s %d%%)" % [["-", "A", "B"][p.capturing_team + 1], int(p.progress * 100)]])
	return "t=%.0f fps=%d tickets=%d/%d alive=%d/%d kills=%d/%d vehicles=%d posts[%s]%s" % [elapsed, Engine.get_frames_per_second(), tickets[0], tickets[1],
		alive_count(0), alive_count(1), kills[0], kills[1], vehicles.size(), " ".join(owners), " OVER" if over else ""]
