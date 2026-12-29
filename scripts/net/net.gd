extends Node
## Online play: finding each other, the room everyone waits in, and starting battles together. Autoload "Net".
## The computer that opened the room is the host (person 1): it runs the battle and has the last word. battle.gd keeps the battle itself in step.
const Lobby := preload("res://scripts/net/lobby_client.gd")
const Battle := preload("res://scripts/net/battle.gd")
const GAME := "embermark"
const VERSION := "1"                       ## raise this whenever two builds could no longer play together
const KEY_FILE := "res://lobby.key"        ## not in the public repository; packed into the built game
const MOST := 8
const TERMS := {"map": "windmill_steppe", "f0": "tarrow", "f1": "vask", "bots": 12, "tickets": 150, "difficulty": 1, "heroes": true}
const LIMITS := {"bots": [0, 20], "tickets": [50, 400], "difficulty": [0, 3]}
const DIFF := [0.2, 0.5, 0.8, 1.0]

signal rooms_listed(rooms: Array)
signal entered                             ## we are in a room now, as host or guest
signal changed                             ## people, sides or terms are different
signal starting(cfg: Dictionary)           ## load this battle
signal halted                              ## the host stopped the battle; everyone is back in the room
signal lost(text: String)                  ## the room is gone, or we never got in

var online := false
var is_host := false
var me := 1
var code := ""
var people := {}                           ## id -> {"name", "team"}
var terms := TERMS.duplicate()
var listed := true
var playing := false
var note := ""                             ## something the room page should mention
var lobby: Node
var battle: Node
var _key := ""
var _wait := -1.0                          # guest: seconds left for the host to let us in
var _cfg := {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	battle = Battle.new(); battle.name = "Battle"; battle.net = self; add_child(battle)
	if FileAccess.file_exists(KEY_FILE): _key = FileAccess.get_file_as_string(KEY_FILE).strip_edges()
	lobby = Lobby.new(); lobby.name = "Lobby"; lobby.game = GAME; lobby.version = VERSION; lobby.key = _key; add_child(lobby)
	lobby.rooms_listed.connect(func(r): rooms_listed.emit(r))
	lobby.hosted.connect(func(c): _opened(c))
	lobby.failed.connect(_on_failed)
	lobby.lobby_lost.connect(func(): note = "The lobby closed the listing. Nobody new can join this room"; changed.emit())
	multiplayer.peer_disconnected.connect(_on_left)
	multiplayer.connected_to_server.connect(func(): _hello.rpc_id(1, my_name(), VERSION); _wait = 10.0)
	multiplayer.server_disconnected.connect(func(): if online or _wait > 0.0: close(); lost.emit("The host left"))
	multiplayer.connection_failed.connect(func(): close(); lost.emit("Could not connect to the host"))

func _on_failed(why: String) -> void:
	if online and lobby.peer != null: return      # only a look at the list went wrong; the room is fine
	close(); lost.emit(Lobby.REASONS.get(why, "Can't reach the lobby"))

## Why online play cannot be used in this copy, or "".
func trouble() -> String:
	if _key == "": return "This copy has no key for the lobby. Use the packaged game to play online"
	if not ClassDB.class_exists("WebRTCLibPeerConnection"): return "The connection add-on is missing from this copy"
	return ""

func my_name() -> String:
	return clean_name(str(load("res://scripts/ui/settings.gd").value("online_name")))

static func clean_name(n: String) -> String:
	var out := ""
	for c in n.strip_edges(): if c.unicode_at(0) >= 32 and c.unicode_at(0) != 127 and not (c.unicode_at(0) >= 0x202a and c.unicode_at(0) <= 0x202e): out += c
	out = out.left(16).strip_edges()
	return out if out != "" else "Soldier"

func find_rooms() -> void: if trouble() == "": lobby.list_rooms()

func open_room() -> void:
	close(); lobby.host("%s's battle" % my_name(), MOST, listed, _meta())

func join(room_code: String) -> void:
	close(); lobby.join(room_code, my_name())

func _opened(c: String) -> void:
	online = true; is_host = true; me = 1; code = c; note = ""
	multiplayer.server_relay = false            # guests talk to the host only
	people = {1: {"name": my_name(), "team": 0}}
	entered.emit(); changed.emit()

func close() -> void:
	online = false; is_host = false; me = 1; code = ""; people = {}; playing = false; _wait = -1.0; note = ""
	battle.finish()
	lobby.leave()
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer: multiplayer.multiplayer_peer.close(); multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()

## A plain connection to an address, for tests and for two computers on one network.
func open_direct(port: int) -> bool:
	close(); var p := ENetMultiplayerPeer.new()
	if p.create_server(port, MOST - 1) != OK: return false
	multiplayer.multiplayer_peer = p; _opened("LOCAL"); return true
func join_direct(address: String, port: int) -> bool:
	close(); var p := ENetMultiplayerPeer.new()
	if p.create_client(address, port) != OK: return false
	multiplayer.multiplayer_peer = p; _wait = 10.0; return true

func _process(delta: float) -> void:
	if _wait > 0.0:
		_wait -= delta
		if _wait <= 0.0: close(); lost.emit("The host did not answer")

# --- the room ---------------------------------------------------------------------------------------------------------

func count(team: int) -> int:
	var n := 0
	for id in people: if people[id].team == team: n += 1
	return n

@rpc("any_peer", "call_remote", "reliable")
func _hello(their_name: String, version: String) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not is_host or people.has(id): return
	if version != VERSION or people.size() >= MOST: multiplayer.multiplayer_peer.disconnect_peer(id); return
	var n := clean_name(their_name); var base := n; var k := 2
	while people.values().any(func(p): return p.name == n): n = "%s %d" % [base.left(13), k]; k += 1
	people[id] = {"name": n, "team": 0 if count(0) <= count(1) else 1}
	_share()
	if playing:
		battle.expect(id); _begin.rpc_id(id, _cfg)

func _on_left(id: int) -> void:
	if not is_host or not people.has(id): return
	var n: String = people[id].name
	people.erase(id)
	battle.drop(id, n)
	_share()

func set_team(team: int) -> void:
	if is_host: _move(1, team)
	else: _ask_team.rpc_id(1, team)

@rpc("any_peer", "call_remote", "reliable")
func _ask_team(team: int) -> void: if is_host: _move(multiplayer.get_remote_sender_id(), team)

func _move(id: int, team: int) -> void:
	if playing or not people.has(id) or team < 0 or team > 1: return
	people[id].team = team; _share()

func set_terms(t: Dictionary) -> void:
	if not is_host: return
	for k in TERMS: if t.has(k): terms[k] = t[k]
	_share()

func set_listed(on: bool) -> void:
	listed = on; _share()

## Host: tell everyone, and the lobby, how things stand.
func _share() -> void:
	if not is_host: return
	_room.rpc(people, terms, playing, code)
	lobby.update({"players": people.size(), "max": MOST, "public": listed, "open": people.size() < MOST, "meta": _meta()})
	changed.emit()

func _meta() -> Dictionary: return {"map": terms.map, "playing": playing}

@rpc("authority", "call_remote", "reliable")
func _room(who: Dictionary, t: Dictionary, busy: bool, c: String) -> void:
	people = who; terms = t; playing = busy; code = c
	_wait = -1.0; me = multiplayer.get_unique_id()
	var fresh := not online
	online = true; is_host = false
	if fresh: entered.emit()
	changed.emit()

# --- battles ----------------------------------------------------------------------------------------------------------

func begin() -> void:
	if not is_host or playing: return
	playing = true
	_cfg = {"map": terms.map, "factions": [terms.f0, terms.f1], "bots_per_team": terms.bots, "tickets": terms.tickets, "difficulty": DIFF[clampi(terms.difficulty, 0, 3)],
		"heroes": terms.heroes, "mode": "conquest", "online": true}
	_share()
	for id in people: if id != 1: battle.expect(id); _begin.rpc_id(id, _cfg)
	_start(_cfg)

@rpc("authority", "call_remote", "reliable")
func _begin(cfg: Dictionary) -> void: _start(cfg)

func _start(cfg: Dictionary) -> void:
	var c := cfg.duplicate(true); c.people = people.duplicate(true); c.player_team = people[me].team if people.has(me) else 0
	playing = true
	starting.emit(c)

## Host: the battle is over or was called off.
func finished() -> void:
	if not playing: return
	playing = false
	if is_host: _share()

func call_off() -> void:
	if not is_host: return
	finished(); _halt.rpc()

@rpc("authority", "call_remote", "reliable")
func _halt() -> void: playing = false; halted.emit()
