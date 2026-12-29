extends Node
## Keeps one battle the same on every computer.
##
## The host runs everything: bots, rules, posts, health, deaths. Guests run the same map without bots or rules and show what they are told.
## Each person's own soldier (and the vehicle they drive) is moved by their own computer, so controls never wait for the network.
## An attack is worked out by the computer of whoever makes it, against what that person sees; a guest reports what it struck and the
## host checks the claim before anybody is hurt. Everyone else replays the shot for show, with the same random seed.
##
## Traffic: guest -> host: _state (own pose, unreliable) and _asked (requests, reliable).
##          host -> guest: _snap (all poses, unreliable), _shots (bullets for show, unreliable) and _events (everything else, reliable).
## Every soldier, vehicle and deployable has a number, `nid`, given by the host.
const Track := preload("res://scripts/net/track.gd")
const SNAP_GAP := 0.05
const STATE_GAP := 1.0 / 30.0
const SLOW_GAP := 0.25
const TABLE_GAP := 1.0
const BEHIND := 0.11           # guests show others this many seconds late, so reports can arrive unevenly without a stutter
const HOST_BEHIND := 0.06
const LOCAL := ["dash", "hover", "cloak"]      # abilities that act on the user alone and so start at once on their own computer
const REAL := 0                # the three values of combat.mode
const GHOST := 1
const MINE := 2
const LOAD_TIME := 45.0        # the host starts without a guest who takes longer
const LATE_HITS := 9.0         # seconds after death that shots already in the air still count
const F_CROUCH := 1
const F_SPRINT := 2
const F_AIM := 4
const F_GROUND := 8
const F_ROLL := 16
const F_CLOAK := 32
const F_RELOAD := 64

var net: Node                  # net.gd
var game: Node = null          # the match
var guest := false
var things := {}               # nid -> node
var mates := {}                # host: guest id -> what we know of them, once they have loaded the map
var lag := 0.0                 # tests: seconds added to everything sent
var loss := 0.0                # tests: share of unreliable messages thrown away
var sent := 0                  # tests: bytes of poses and shots sent
var refused := {}              # tests: reason -> how many requests the host turned down
var hush := false              # host: the next announcement is for this computer only
var _expected: Array = []      # host: guests still loading
var _next := 1
var _box: Array = []           # host: [event, except, only]
var _shot_box: Array = []      # host: [bytes, except]
var _asks: Array = []          # guest
var _go := false
var _no := 0
var _snap_t := 0.0
var _slow_t := 0.0
var _table_t := 0.0
var _state_t := 0.0
var _weapons: Array = []
var _late: Array = []          # messages held back by `lag`
var _t := 0.0
var _echo := false             # the host is repeating something its owner already did

func _ready() -> void:
	process_physics_priority = 100          # after everything has moved
	Bus.unit_spawned.connect(_on_spawned); Bus.unit_killed.connect(_on_killed); Bus.unit_damaged.connect(_on_damaged)
	Bus.vehicle_entered.connect(func(v, u): if _hosting(): tell(["sit", v.nid, u.nid, u.seat]))
	Bus.vehicle_exited.connect(func(v, u): if _hosting(): tell(["out", v.nid, u.nid, u.global_position, u.yaw]))
	Bus.vehicle_destroyed.connect(func(v, k): if _hosting(): tell(["wreck", v.nid, _nid(k)]); things.erase(v.nid))
	Bus.post_captured.connect(func(p, t): if _hosting() and game.started: tell(["taken", game.posts.find(p), t]))
	Bus.post_neutralized.connect(func(p, t): if _hosting(): tell(["cleared", game.posts.find(p), t]))
	Bus.hero_ready.connect(func(t, id): if _hosting(): _slow(); tell(["hero", t, id]))
	Bus.announce.connect(func(text, t): if _hosting() and not hush: tell(["say", text, t]))
	Bus.match_started.connect(func(m): if _hosting() and m == game: tell(["go"]))
	Bus.match_ended.connect(_on_ended)

func begin(m: Node) -> void:
	_clear(); game = m; guest = not net.is_host; _no = int(m.cfg.get("no", 0)); _weapons = Data.WEAPONS.keys()

func finish() -> void:
	_clear(); _expected.clear()

func _clear() -> void:
	game = null; things.clear(); mates.clear(); _box.clear(); _shot_box.clear(); _asks.clear(); _late.clear(); _go = false; _next = 1; _echo = false; hush = false

func _hosting() -> bool: return game != null and not guest
func _nid(n) -> int: return int(n.nid) if n != null and is_instance_valid(n) and n.get("nid") != null else 0
func thing(id: int):
	var n = things.get(id)
	return n if n != null and is_instance_valid(n) else null

# --- getting everyone to the start ------------------------------------------------------------------------------------

func expect(id: int) -> void: if not _expected.has(id): _expected.append(id)

## Holds the loading page until everyone has the map.
func all_ready(m: Node) -> void:
	if guest:
		_loaded.rpc_id(1, _no)
		while game == m and not _go: await get_tree().process_frame
		return
	var left := LOAD_TIME
	while game == m and left > 0.0 and not _expected.is_empty():
		left -= get_process_delta_time(); await get_tree().process_frame

@rpc("any_peer", "call_remote", "reliable")
func _loaded(no: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not _hosting() or no != _no or not net.people.has(id) or mates.has(id): return
	_expected.erase(id)
	if not game.people.has(id): game.add_person(id, net.people[id].name, net.people[id].team)
	mates[id] = {"clock": 0.0, "met": false, "credit": {}, "tokens": {}, "ram": 0.0}
	for u in game.units: if is_instance_valid(u) and u.alive: tell(_unit_event(u), 0, id)
	for v in game.vehicles:
		if not is_instance_valid(v) or not v.alive: continue
		tell(["car", v.nid, v.vid, v.team, v.global_position, v.yaw, v.hp], 0, id)
		for i in v.seats.size(): if v._rider(i) != null: tell(["sit", v.nid, v.seats[i].nid, i], 0, id)
	for d in game.combat.deployables: if is_instance_valid(d): tell(_put_event(d), 0, id)
	_slow(id); _table(id)
	if game.started: tell(["go"], 0, id)

## A guest is gone: their soldier leaves the field.
func drop(id: int, their_name: String) -> void:
	_expected.erase(id); mates.erase(id)
	if not _hosting(): return
	game.remove_person(id)
	if not game.over: Bus.announce.emit("%s left the battle" % their_name, -1)

# --- sending ----------------------------------------------------------------------------------------------------------

## Host: tell every guest, or all but one, or only one.
func tell(event: Array, except := 0, only := 0) -> void:
	if not mates.is_empty(): _box.append([event, except, only])

func _out(id: int, what: StringName, arg: Variant, keep := true) -> void:
	if arg is PackedByteArray: sent += arg.size()
	if lag <= 0.0 and loss <= 0.0: rpc_id(id, what, arg); return
	if not keep and randf() < loss: return
	_late.append([_t + lag * (1.0 if keep else randf_range(1.0, 1.4)), id, what, arg])

func _physics_process(delta: float) -> void:
	_t += delta
	if not _late.is_empty(): _send_late()
	if game == null or not is_instance_valid(game): return
	if guest: _guest_tick(delta)
	else: _host_tick(delta)

func _send_late() -> void:
	var wait := []; var held := {}
	for m in _late:
		if m[0] > _t: wait.append(m)
		elif multiplayer.multiplayer_peer != null and (guest or m[1] in multiplayer.get_peers()): rpc_id(m[1], m[2], m[3])
	_late = wait

func _host_tick(delta: float) -> void:
	for id in mates:
		var m: Dictionary = mates[id]; m.clock += delta
		for w in m.tokens: m.tokens[w] += delta * _rate(w)
	if mates.is_empty(): _box.clear(); _shot_box.clear(); return
	if game.started and not game.over:
		_snap_t += delta; _slow_t += delta; _table_t += delta
		if _snap_t >= SNAP_GAP: _snap_t = fmod(_snap_t, SNAP_GAP); var s := _snapshot(); for id in mates: _out(id, &"_snap", s, false)
		if _slow_t >= SLOW_GAP: _slow_t = 0.0; _slow()
		if _table_t >= TABLE_GAP: _table_t = 0.0; _table()
	if not _box.is_empty():
		for id in mates:
			var list := []
			for b in _box: if b[1] != id and (b[2] == 0 or b[2] == id): list.append(b[0])
			for i in range(0, list.size(), 24): _out(id, &"_events", list.slice(i, i + 24))
		_box.clear()
	if not _shot_box.is_empty():
		for id in mates:
			var all := PackedByteArray()
			for b in _shot_box:
				if b[1] == id: continue
				all.append_array(b[0])
				if all.size() > 1000: _out(id, &"_shots", all, false); all = PackedByteArray()
			if not all.is_empty(): _out(id, &"_shots", all, false)
		_shot_box.clear()

func _guest_tick(delta: float) -> void:
	_state_t += delta
	var u = game.player
	if _state_t >= STATE_GAP - 0.001 and u != null and is_instance_valid(u) and u.alive and game.started:
		_state_t = 0.0
		_out(1, &"_state", _my_state(u), false)
	if not _asks.is_empty():
		for i in range(0, _asks.size(), 40): _out(1, &"_asked", _asks.slice(i, i + 40))
		_asks.clear()

# --- packing ----------------------------------------------------------------------------------------------------------

static func _angle(a: float) -> int: return int(round(wrapf(a, 0.0, TAU) / TAU * 65535.0)) & 0xffff
static func _unangle(i: int) -> float: return wrapf(i / 65535.0 * TAU, -PI, PI)
static func _put_pos(b: StreamPeerBuffer, p: Vector3) -> void:
	for i in 3: b.put_16(clampi(roundi(p[i] * 100.0), -32767, 32767))
static func _get_pos(b: StreamPeerBuffer) -> Vector3:
	var p := Vector3.ZERO
	for i in 3: p[i] = b.get_16() / 100.0
	return p

func _flags(u) -> int:
	return (F_CROUCH if u.crouching else 0) | (F_SPRINT if u.sprinting else 0) | (F_AIM if u.aiming else 0) | (F_GROUND if u.grounded else 0) \
		| (F_ROLL if u.rolling else 0) | (F_CLOAK if u.cloaked else 0) | (F_RELOAD if u.is_reloading() else 0) | (u.weapon_index << 8)

func _put_car(b: StreamPeerBuffer, v) -> void:
	_put_pos(b, v.global_position)
	for a: float in [v.yaw, v.pitch, v.roll, v.aim_yaw, v.aim_pitch, v.gunner_yaw, v.gunner_pitch]: b.put_u16(_angle(a))
	b.put_u8((1 if v.landed else 0) | (2 if v._grounded else 0) | (4 if v._boosting else 0))

func _get_car(b: StreamPeerBuffer) -> Array:
	var out := [_get_pos(b)]
	for i in 7: out.append(_unangle(b.get_u16()))
	out.append(b.get_u8()); return out

func _snapshot() -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	b.put_float(game.elapsed); b.put_u16(game.tickets[0]); b.put_u16(game.tickets[1])
	var us: Array = game.units.filter(func(u): return is_instance_valid(u) and u.alive); b.put_u8(us.size())
	for u in us:
		b.put_u16(u.nid); _put_pos(b, u.global_position); b.put_u16(_angle(u.yaw)); b.put_u16(_angle(u.pitch)); b.put_u16(_flags(u)); b.put_u16(clampi(ceili(u.hp * 10.0), 0, 65535))
	var vs: Array = game.vehicles.filter(func(v): return is_instance_valid(v) and v.alive); b.put_u8(vs.size())
	for v in vs: b.put_u16(v.nid); _put_car(b, v); b.put_u16(clampi(ceili(v.hp * 10.0), 0, 65535))
	return b.data_array

func _my_state(u) -> PackedByteArray:
	var b := StreamPeerBuffer.new(); b.put_float(game.elapsed); b.put_u16(u.nid)
	var v = u.vehicle
	if v == null or not is_instance_valid(v): b.put_u8(0); _put_pos(b, u.global_position); b.put_u16(_angle(u.yaw)); b.put_u16(_angle(u.pitch)); b.put_u16(_flags(u))
	elif v.seat_of(u) == 0: b.put_u8(1); b.put_u16(v.nid); _put_car(b, v)
	else: b.put_u8(2); b.put_u16(v.nid); b.put_u16(_angle(v.gunner_yaw)); b.put_u16(_angle(v.gunner_pitch))
	return b.data_array

# --- poses arriving ---------------------------------------------------------------------------------------------------

## Which moment to show something at that another computer moves.
func time_for(n) -> float:
	if game == null: return INF              # it is over; stay put
	if guest: return game.elapsed - BEHIND
	var id: int = n.person if n.get("person") != null else (n._rider(0).person if n._rider(0) != null else 0)
	return mates[id].clock - HOST_BEHIND if mates.has(id) else game.elapsed

## Does this computer control what this soldier does?
func runs(u) -> bool:
	if u == null: return false
	return u.is_player if guest else not mates.has(u.person)

@rpc("authority", "call_remote", "unreliable_ordered")
func _snap(data: PackedByteArray) -> void:
	if not guest or game == null or not _go: return
	var b := StreamPeerBuffer.new(); b.data_array = data
	var t := b.get_float(); var off: float = t - game.elapsed
	game.elapsed = t if absf(off) > 0.5 else game.elapsed + off * 0.08
	for i in 2:
		var n := b.get_u16()
		if n != game.tickets[i]: game.tickets[i] = n; Bus.tickets_changed.emit(i, n)
	for i in b.get_u8():
		var u = thing(b.get_u16()); var p := _get_pos(b); var y := _unangle(b.get_u16()); var pt := _unangle(b.get_u16()); var f := b.get_u16(); var hp := b.get_u16() / 10.0
		if u == null or not u.alive: continue
		if hp > u.hp + 2.0: Bus.unit_healed.emit(u, hp - u.hp, null)
		elif hp < u.hp - 0.5 and u.remote and u.model: u.model.play("hit")
		u.hp = hp
		if u.remote and u.vehicle == null: u.track.add(t, p, y, pt, 0.0, f)
	for i in b.get_u8():
		var v = thing(b.get_u16()); var c := _get_car(b); var hp := b.get_u16() / 10.0
		if v == null or not v.alive: continue
		if hp < v.hp - 1.0: Bus.vehicle_damaged.emit(v, v.hp - hp, null)
		v.hp = hp
		if v.remote: v.track.add(t, c[0], c[1], c[2], c[3], c[8]); v.cmd.aim_yaw = c[4]; v.cmd.aim_pitch = c[5]
		if not runs(v._rider(1)): v.cmd.gunner_yaw = c[6]; v.cmd.gunner_pitch = c[7]

@rpc("any_peer", "call_remote", "unreliable_ordered")
func _state(data: PackedByteArray) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not _hosting() or not mates.has(id) or data.size() < 11 or data.size() > 40: return
	var u = _soldier(id); if u == null: return
	var b := StreamPeerBuffer.new(); b.data_array = data
	var t := b.get_float(); if not is_finite(t) or absf(t - game.elapsed) > 20.0 or b.get_u16() != u.nid: return
	var m: Dictionary = mates[id]; var off: float = t - m.clock
	m.clock = t if absf(off) > 0.4 else m.clock + off * 0.1
	var what := b.get_u8(); var v = u.vehicle
	if what == 0:
		if v != null or data.size() != 19: return
		var p := _get_pos(b); var y := _unangle(b.get_u16()); var pt := _unangle(b.get_u16()); var f := b.get_u16()
		if _leaps(u, t, p, 55.0): tell(["place", u.global_position], 0, id); return
		u.track.add(t, p, y, pt, 0.0, f); return
	if v == null or not is_instance_valid(v) or not v.alive or b.get_u16() != v.nid: return
	if what == 1 and data.size() == 30 and v.seat_of(u) == 0:
		var c := _get_car(b)
		if _leaps(v, t, c[0], 75.0): return
		v.track.add(t, c[0], c[1], c[2], c[3], c[8]); v.cmd.aim_yaw = c[4]; v.cmd.aim_pitch = c[5]
	elif what == 2 and data.size() == 13 and v.seat_of(u) == 1: v.cmd.gunner_yaw = _unangle(b.get_u16()); v.cmd.gunner_pitch = _unangle(b.get_u16())

## Did it move further than anything can since its last report?
func _leaps(n, t: float, p: Vector3, top: float) -> bool:
	var from: Vector3 = n.global_position; var dt := 0.5
	if not n.track.empty(): var l: Array = n.track.newest(); from = l[1]; dt = clampf(t - l[0], 0.0, 1.0)
	if from.distance_to(p) <= top * dt + 6.0: return false
	refused.leap = refused.get("leap", 0) + 1; return true

# --- shots ------------------------------------------------------------------------------------------------------------

## Who decides what an attack by this shooter does: us for real, us subject to the host's check, or somebody else.
func mode_for(shooter, attacker) -> int:
	var u = attacker if shooter != null and is_instance_valid(shooter) and shooter.get("seats") != null else shooter
	if guest: return MINE if u != null and is_instance_valid(u) and u.get("is_player") == true else GHOST
	return REAL if u == null or not is_instance_valid(u) or u.get("person") == null or not mates.has(u.person) else GHOST

## combat.fire tells us about every attack that starts on this computer.
func fired(shooter, weapon_id: String, origin: Vector3, dir: Vector3, spread: float, roll: int, attacker) -> void:
	if game == null: return
	if guest: _asks.append(["fire", _weapons.find(weapon_id), origin, dir, spread, roll]); return
	_relay(shooter, weapon_id, origin, dir, spread, roll, attacker, 0)

func _relay(shooter, weapon_id: String, origin: Vector3, dir: Vector3, spread: float, roll: int, attacker, except: int) -> void:
	if mates.is_empty() or _nid(shooter) == 0: return
	var b := StreamPeerBuffer.new()
	b.put_u16(_nid(shooter)); b.put_u8(_weapons.find(weapon_id)); _put_pos(b, origin); b.put_u16(_angle(atan2(-dir.x, -dir.z))); b.put_u16(_angle(asin(clampf(dir.y, -1.0, 1.0))))
	b.put_u16(clampi(int(spread * 20000.0), 0, 65535)); b.put_u16(roll & 0xffff); b.put_u16(_nid(attacker))
	var d: Dictionary = Data.WEAPONS[weapon_id]
	if d.kind == "thrown" or (d.kind == "projectile" and d.splash > 0.0): tell(["fire", b.data_array], except)
	else: _shot_box.append([b.data_array, except])

@rpc("authority", "call_remote", "unreliable")
func _shots(data: PackedByteArray) -> void:
	if not guest or game == null or not _go: return
	var b := StreamPeerBuffer.new(); b.data_array = data
	while b.get_available_bytes() >= 19: _replay(b)

func _replay(b: StreamPeerBuffer) -> void:
	var s = thing(b.get_u16()); var w := b.get_u8(); var o := _get_pos(b); var y := _unangle(b.get_u16()); var p := _unangle(b.get_u16()); var spread := b.get_u16() / 20000.0; var roll := b.get_u16(); var a = thing(b.get_u16())
	if s == null or not s.alive or w >= _weapons.size(): return
	_show_shot(s, _weapons[w], o, Vector3(-sin(y) * cos(p), sin(p), -cos(y) * cos(p)), spread, roll, a)

func _show_shot(s, weapon_id: String, origin: Vector3, dir: Vector3, spread: float, roll: int, attacker) -> void:
	if s.get("seats") != null: s.model.kick(2 if weapon_id == s.def.gunner else maxi(0, s.def.guns.find(weapon_id)))
	elif s.get("class_id") != null:
		if s.model: s.model.play({"melee": "melee", "thrown": "throw"}.get(Data.WEAPONS[weapon_id].kind, "fire"))
	elif s.has_method("face"): s.face(dir)
	game.combat.fire(s, weapon_id, origin, dir, s.team, {"attacker": attacker, "spread": spread, "seed": roll, "mode": GHOST})

# --- what guests ask of the host --------------------------------------------------------------------------------------

func ask(request: Array) -> void: if guest and game != null: _asks.append(request)

## Guest: something here struck this target. Only our own attacks and our own mishaps are ours to report.
func report_hit(target, amount: float, attacker, weapon_id: String, pos: Vector3, head: bool) -> void:
	var u = game.player if game != null else null; if u == null or not is_instance_valid(u): return
	if attacker == null:
		if target == u or (target.get("seats") != null and target._rider(0) == u): _asks.append(["hurt", target.nid, amount, weapon_id])
		return
	if attacker != u: return
	_asks.append(["hit", target.nid, amount, weapon_id, pos, head])
	if target == u: return
	if target.get("seats") != null: Bus.vehicle_damaged.emit(target, amount, u)       # show the hit at once; the health follows from the host
	elif target.get("class_id") != null:
		if target.model: target.model.play("hit"); target.model.hit_from(target.to_local(pos))
		Bus.unit_damaged.emit(target, amount, u, weapon_id, pos)

## Pushes belong to whoever moves the soldier. True when the push has been passed on or is none of our business.
func divert_launch(u, vel: Vector3) -> bool:
	if guest:
		if u.is_player: return false
		if game != null and game.combat.mode == MINE: _asks.append(["shove", u.nid, vel])
		return true
	if not mates.has(u.person): return false
	if not _echo: tell(["launch", vel], 0, u.person)
	return false

func buffed(u, buff: String, seconds: float, value: float) -> void:
	if not guest and mates.has(u.person) and not _echo: tell(["buff", buff, seconds, value], 0, u.person)

func _soldier(id: int):
	var u = game.people[id].unit if game.people.has(id) else null
	return u if u != null and is_instance_valid(u) and u.alive else null

func _no_to(why: String) -> void: refused[why] = refused.get(why, 0) + 1

static func _fits(a: Array, types: Array) -> bool:
	if a.size() != types.size(): return false
	for i in types.size():
		if typeof(a[i]) != types[i]: return false
		if a[i] is float and not is_finite(a[i]): return false
		if a[i] is Vector3 and not a[i].is_finite(): return false
	return true

@rpc("any_peer", "call_remote", "reliable")
func _asked(list: Array) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not _hosting() or not mates.has(id) or list.size() > 60 or game.over: return
	for a in list: if a is Array and not a.is_empty() and a[0] is String: _answer(id, a)

func _answer(id: int, a: Array) -> void:
	const S := TYPE_STRING; const I := TYPE_INT; const F := TYPE_FLOAT; const V := TYPE_VECTOR3; const B := TYPE_BOOL
	var m: Dictionary = mates[id]; var u = _soldier(id)
	match a[0]:
		"fire":
			if not _fits(a, [S, I, V, V, F, I]) or a[1] < 0 or a[1] >= _weapons.size() or a[3].length_squared() < 0.5: _no_to("fire form"); return
			if u == null: _no_to("fire dead"); return
			var w: String = _weapons[a[1]]; var v = u.vehicle; var shooter = u
			if v != null:
				var guns: Array = v.def.guns if v.seat_of(u) == 0 else [v.def.gunner]
				if not w in guns: _no_to("fire seat " + w); return
				shooter = v
			elif w == "frag":
				if int(u.def.grenades) <= 0: _no_to("fire frag"); return
			elif not w in u.def.weapons: _no_to("fire weapon " + w); return
			if a[2].distance_to(shooter.global_position) > 14.0: _no_to("fire far"); return
			m.tokens[w] = minf(float(m.tokens.get(w, 5.0)), 5.0 + _rate(w) * 0.3) - 1.0       # a late bunch is fine, a faster gun is not
			if m.tokens[w] < 0.0: m.tokens[w] = 0.0; _no_to("fire rate"); return
			var d: Dictionary = Data.WEAPONS[w]
			m.credit[w] = mini(int(m.credit.get(w, 0)) + (14 if d.splash > 0.0 or d.kind == "melee" else int(d.pellets)), 90)
			_show_shot(shooter, w, a[2], a[3].normalized(), clampf(a[4], 0.0, 1.0), a[5], u)
			_relay(shooter, w, a[2], a[3].normalized(), clampf(a[4], 0.0, 1.0), a[5], u, id)
		"hit": if _fits(a, [S, I, F, S, V, B]): _hit(id, m, a)
		"hurt":
			var n = thing(a[1]) if _fits(a, [S, I, F, S]) else null
			if n != null and u != null and a[2] > 0.0 and (n == u or (n == u.vehicle and n.seat_of(u) == 0)): n.take_damage(a[2], null, a[3])
		"mend":
			var n = thing(a[1]) if _fits(a, [S, I, S]) else null
			if n == null or u == null or not game.combat.MEND.has(Data.base_id(a[2])) or int(m.credit.get(a[2], 0)) <= 0 or n.team != u.team: _no_to("mend"); return
			if n.global_position.distance_to(u.global_position) > float(Data.WEAPONS[a[2]].range) * 1.3 + 8.0: _no_to("mend"); return
			m.credit[a[2]] -= 1; game.combat._mend(n, a[2], u)
		"shove":
			var n = thing(a[1]) if _fits(a, [S, I, V]) else null
			if n == null or not n.has_method("launch") or not n.alive or n.team == game.people[id].team: return
			var ramming: bool = u != null and u.vehicle != null and u.vehicle.global_position.distance_to(n.global_position) < 14.0
			if not ramming and m.get("shoves", 0) <= 0: _no_to("shove"); return
			if not ramming: m.shoves -= 1
			n.launch(a[2].limit_length(32.0))
		"spawn": if _fits(a, [S, S, S]): game.request_spawn(id, a[1], a[2])
		"cancel": game.cancel_spawn(id)
		"watch": game.watch(id)
		"use":
			var v = thing(a[1]) if _fits(a, [S, I]) else null
			if v == null or u == null or v.get("seats") == null or not v.can_enter(u) or v.global_position.distance_to(u.global_position) > v.def.size.length() + 6.0: return
			v.enter(u)
		"exit": if u != null and u.vehicle != null and is_instance_valid(u.vehicle): u.vehicle.exit(u)
		"ability":
			if u == null or u.vehicle != null or u.ability_ready_at > game.elapsed + 0.5: _no_to("ability"); return
			_echo = u.def.ability in LOCAL; u._use_ability(game.elapsed); _echo = false
		_: _no_to("unknown")

## A guest says a shot of theirs struck something. Would that weapon do that, there, to them?
func _hit(id: int, m: Dictionary, a: Array) -> void:
	var n = thing(a[1]); var p: Dictionary = game.people[id]; var w: String = a[3]; var u = p.unit if p.unit != null and is_instance_valid(p.unit) else null
	if n == null or not n.get("alive") or a[2] <= 0.0: return
	if u == null or (not u.alive and game.elapsed - p.died_at > LATE_HITS): _no_to("hit dead"); return
	if n.team == p.team and n != u: _no_to("hit friend"); return
	if n.global_position.distance_to(a[4]) > (9.0 if n.get("seats") == null else 9.0 + n.def.size.length()): _no_to("hit place"); return
	var cap := 0.0
	if w == "ram":
		if u.vehicle == null or u.vehicle.seat_of(u) != 0 or game.elapsed - m.ram < 0.05 or u.vehicle.global_position.distance_to(n.global_position) > 14.0: _no_to("hit ram"); return
		m.ram = game.elapsed; cap = 1200.0
	else:
		if int(m.credit.get(w, 0)) <= 0: _no_to("hit credit"); return
		m.credit[w] -= 1
		var d: Dictionary = Data.WEAPONS[w]; cap = (float(d.damage) * maxf(1.0, d.pellets) * maxf(1.0, d.headshot) + float(d.splash_damage)) * maxf(1.0, d.vs_vehicle)
		if float(d.gravity) <= 0.0 and u.alive and u.global_position.distance_to(n.global_position) > (float(d.range) + float(d.splash)) * 1.15 + 15.0: _no_to("hit range"); return
	m.shoves = 3
	n.take_damage(minf(a[2], cap * 1.02), u, w, a[4], a[5])

func _rate(w: String) -> float: return maxf(float(Data.WEAPONS[w].rpm), 90.0) / 60.0 * 1.2

# --- what the host tells ----------------------------------------------------------------------------------------------

## Host: give a new soldier, vehicle or deployable its number.
func adopt(n) -> void:
	if not _hosting(): return
	n.nid = _next; things[_next] = n; _next = _next % 65000 + 1
	while things.has(_next) and is_instance_valid(things[_next]): _next = _next % 65000 + 1

func _unit_event(u) -> Array: return ["unit", u.nid, u.class_id, u.team, u.global_position, u.yaw, u.unit_name, u.person, u.hp]
func _put_event(d) -> Array:
	return ["put", d.nid, d.kind, d.team if d.kind != "emplacement" else d._fixed_team, d.position, d.rotation.y, _nid(d.owner_unit), {"scale": d.scale_mul if d.kind != "emplacement" else 1.0, "hp": d.max_hp}, d.alive, game.elapsed - d._born]

func _on_spawned(u) -> void:
	if _hosting(): tell(_unit_event(u))

func _on_killed(u, killer, weapon_id) -> void:
	if not _hosting(): return
	tell(["died", u.nid, _nid(killer), weapon_id, u.model.death_dir if u.model else Vector3.BACK, u.model.death_head if u.model else false])
	things.erase(u.nid)

func _on_damaged(u, amount, attacker, weapon_id, pos) -> void:
	if _hosting() and mates.has(u.person): tell(["hurt", float(amount), _nid(attacker), weapon_id, pos], 0, u.person)

func car_added(v) -> void:
	if not _hosting(): return
	adopt(v); tell(["car", v.nid, v.vid, v.team, v.global_position, v.yaw, v.hp])

## Host: taken off the field without being destroyed.
func removed(n) -> void:
	if not _hosting(): return
	tell(["gone", n.nid]); things.erase(n.nid)

func placed(d) -> void: if _hosting(): adopt(d); tell(_put_event(d))
func deploy_off(d, how: String) -> void: if _hosting(): tell(["off", d.nid, how])

func ability_done(u) -> void: if _hosting(): tell(["ability", u.nid, u.def.ability, u.ability_ready_at - game.elapsed])

func _slow(only := 0) -> void:
	var ps := []
	for p in game.posts: ps.append([p.team, p.capturing_team, p.progress, p.contested])
	var ds := []
	for d in game.combat.deployables: if is_instance_valid(d) and d.alive and d.hp < d.max_hp: ds.append([d.nid, d.hp])
	tell(["slow", ps, game.hero_unlocked_at, game.wipe_left, game.kills, ds], 0, only)

func _rows() -> Array:
	var rows := []
	for k in game.stats: var s: Dictionary = game.stats[k]; rows.append([k, s.name, s.team, s.kills, s.deaths, s.captures, s.score, s.person])
	return rows
func _table(only := 0) -> void: tell(["table", _rows()], 0, only)

func _on_ended(r) -> void:
	if _hosting(): tell(["end", {"winner": r.winner, "reason": r.reason, "tickets": r.tickets, "elapsed": r.elapsed, "kills": r.kills}, _rows()]); net.finished()

# --- guests listening -------------------------------------------------------------------------------------------------

@rpc("authority", "call_remote", "reliable")
func _events(list: Array) -> void:
	if not guest: return
	for e: Array in list:
		if game == null or not is_instance_valid(game): return
		_hear(e)

func _hear(e: Array) -> void:
	var c: Node = game.combat; var me = game.player if game.is_player_alive() else null
	match e[0]:
		"go": _go = true
		"unit": _add_unit(e)
		"died":
			var u = thing(e[1]); if u == null: return
			if u.model: u.model.death_dir = e[4]; u.model.death_head = e[5]
			u.die(thing(e[2]), e[3]); things.erase(e[1])
		"gone":
			var n = thing(e[1]); things.erase(e[1]); if n == null: return
			game.units.erase(n); game.vehicles.erase(n); n.alive = false; n.queue_free()
		"hurt": if me != null: me.feel(e[1], thing(e[2]), e[3], e[4])
		"launch": if me != null: me.launch(e[1])
		"buff": if me != null: me.add_buff(e[1], e[2], e[3])
		"unveil": if me != null: me.cloaked = false
		"ammo": if me != null: me.add_ammo()
		"place": if me != null and me.vehicle == null: me.global_position = e[1]
		"car":
			var v = load("res://scripts/vehicles/vehicle.gd").new(); v.setup(game, e[2], e[3], e[4], e[5]); v.nid = e[1]; v.remote = true; things[e[1]] = v
			game.vehicles.append(v); game.vehicles_node.add_child(v); v.hp = e[6]
		"sit": var v = thing(e[1]); var u = thing(e[2]); if v != null and u != null and u.alive: v.put(u, e[3])
		"out":
			var v = thing(e[1]); var u = thing(e[2]); if v == null or u == null or u.vehicle != v: return
			v.exit(u); u.global_position = e[3]; u.track.clear(); if not u.is_player: u.yaw = e[4]
		"wreck":
			var v = thing(e[1]); things.erase(e[1])
			if v != null and v.alive:
				var k = thing(e[2])      # nobody, when it crashed on its own
				if k != null: v.last_attacker = k
				v._destroy(k, "")
		"put":
			var o: Dictionary = e[7]; o.nid = e[1]; o.age = e[9]; var d = c.place(e[2], e[3], e[4], e[5], thing(e[6]), o)
			if d != null and not e[8]: d._down(true)
		"off":
			var d = thing(e[1]); if d == null: return
			match e[2]:
				"expire": d._expire()
				"blow": d._detonate()
				"down": d._down()
				"up": d._rebuild()
		"fire": var b := StreamPeerBuffer.new(); b.data_array = e[1]; if b.get_size() >= 19: _replay(b)
		"ability":
			var u = thing(e[1]); if u == null: return
			if not (u.is_player and e[2] in LOCAL):
				if u.model: u.model.play("ability")
				c.abilities.use(u)
			if u.is_player: u.ability_ready_at = game.elapsed + e[3]
		"taken": game.posts[e[1]].take(e[2])
		"cleared": game.posts[e[1]].take(-1, e[2])
		"say": Bus.announce.emit(e[1], e[2])
		"hero": Bus.hero_ready.emit(e[1], e[2])
		"slow":
			for i in mini(e[1].size(), game.posts.size()): game.posts[i].hear(e[1][i])
			game.hero_unlocked_at = e[2]; game.wipe_left = e[3]; game.kills = e[4]
			for d in e[5]: var n = thing(d[0]); if n != null: n.hp = d[1]
		"table": game.stats = _stats(e[1])
		"end": game.stats = _stats(e[2]); net.finished(); game.hear_end(e[1])

func _stats(rows: Array) -> Dictionary:
	var out := {}
	for r in rows: out[r[0]] = {"name": r[1], "team": r[2], "kills": r[3], "deaths": r[4], "captures": r[5], "score": r[6], "person": r[7], "is_player": r[7] == game.me, "class_id": ""}
	return out

func _add_unit(e: Array) -> void:
	var u = load("res://scripts/units/unit.gd").new(); var mine: bool = e[7] == game.me
	u.setup(game, e[2], e[3], mine); u.person = e[7]; u.nid = e[1]; u.unit_name = e[6]; u.remote = not mine
	u.position = e[4]; u.yaw = e[5]; u.rotation.y = e[5]; things[e[1]] = u
	game.units.append(u); game.units_node.add_child(u); u.hp = e[8]
	if mine: game.player = u; game.people[game.me].unit = u; game.people[game.me].pending = {}
	Bus.unit_spawned.emit(u)
