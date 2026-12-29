extends Node
## Meets other players through the shared lobby, then links their games directly with WebRTC. Works for any game: set `game`, add this
## node to the tree and call host() or join(). It sets `multiplayer.multiplayer_peer` itself, so rpc works once `ready_to_play` fires.
## Needs the webrtc-native add-on on desktop and mobile. The host is always peer 1.
signal rooms_listed(rooms: Array)          ## [{code, name, players, max, meta}, ...]
signal hosted(code: String)                ## others can join with this code from now on
signal ready_to_play                       ## at once for a host, once linked to the host for a guest
signal knocking(id: int, player: String)   ## host only: somebody is being connected
signal failed(reason: String)              ## see REASONS
signal lobby_lost                          ## host only: nobody new can join, but everyone already playing stays connected
const REASONS := {"no_such_room": "No game with that code", "different_version": "That game runs a different version", "room_closed": "That game is not taking players",
	"room_full": "That game is full", "lobby_full": "The lobby is full", "host_left": "The host left", "removed": "The host removed you", "no_lobby": "Can't reach the lobby",
	"no_path": "Could not connect to the host", "slow_down": "Too many tries. Wait a minute", "too_many": "Too many games open from your connection"}
const LINK_TIME := 25.0                    # seconds to find a way to each other
const PING := 30.0

var url := "wss://multiplayer.a-pond.com"
var game := ""
var version := "1"
var key := ""                              ## the game's key. Keep it out of public repositories: ship it inside the exported game only
var relay_only := false                    ## always play through the relay, so the other side never learns this computer's address
var peer: WebRTCMultiplayerPeer
var code := ""
var is_host := false
var _ws: WebSocketPeer
var _http: HTTPRequest
var _links := {}                           # peer id -> {conn, left: seconds}
var _ice: Array = []
var _ping := 0.0
var _met := false                          # the lobby has answered
var _wait := 0.0
var _clock := 0.0                          # seconds the lobby's clock is ahead of ours
var _synced := false
var _path := ""                            # waiting for the clock before dialling
var _listing := ""

func list_rooms() -> void:
	if _http == null: _http = HTTPRequest.new(); _http.timeout = 8.0; add_child(_http); _http.request_completed.connect(_on_list)
	if _http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED: return
	_listing = "/v1/%s/rooms?version=%s" % [game, version.uri_encode()]
	_http.request(url.replace("ws", "http") + _listing, _signed(_listing))

## Proves the request comes from the game without sending the key.
func _signed(path: String) -> PackedStringArray:
	var time := str(int(Time.get_unix_time_from_system() + _clock))
	return ["X-Time: " + time, "X-Sign: " + Crypto.new().hmac_digest(HashingContext.HASH_SHA256, key.to_utf8_buffer(), (time + "\n" + path).to_utf8_buffer()).hex_encode()]

func host(room_name: String, max_players := 8, listed := true, meta := {}) -> void:
	leave(); is_host = true
	_dial("host?version=%s&name=%s&max=%d&public=%d&meta=%s" % [version.uri_encode(), room_name.uri_encode(), max_players, int(listed), JSON.stringify(meta).uri_encode()])

func join(room_code: String, player_name: String) -> void:
	leave(); code = room_code.strip_edges().to_upper()
	if code.length() != 5: failed.emit.call_deferred("no_such_room"); return
	_dial("join/%s?version=%s&player=%s" % [code.uri_encode(), version.uri_encode(), player_name.uri_encode()])

## Host: what the list shows. Any of name, players, max, open, public, meta.
func update(changes: Dictionary) -> void:
	if is_host and _met: _send(changes.merged({"t": "update"}))

func leave() -> void:
	if _ws != null: _ws.close()
	_ws = null; _links.clear(); _met = false; is_host = false; code = ""; _path = ""
	if peer != null:
		peer.close()
		if multiplayer.multiplayer_peer == peer: multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	peer = null

# ---- lobby ----
func _dial(path: String) -> void:
	if not _synced: _path = path; list_rooms(); return      # learn the lobby's clock first, in case this computer's is off
	var full := "/v1/%s/%s" % [game, path]
	_ws = WebSocketPeer.new(); _wait = 0.0; _ping = 0.0; _ws.handshake_headers = _signed(full)
	if _ws.connect_to_url(url + full) != OK: _fail("no_lobby")

func _send(m: Dictionary) -> void:
	if _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN: _ws.send_text(JSON.stringify(m))

func _fail(reason: String) -> void:
	leave(); failed.emit(reason)

func _process(delta: float) -> void:
	for id: int in _links.keys():
		var l: Dictionary = _links[id]
		if peer.has_peer(id) and peer.get_peer(id).connected:
			_links.erase(id)
			if not is_host: _ws.close(); _ws = null; ready_to_play.emit(); return   # the lobby has done its job
			continue
		l.left -= delta
		if l.left > 0.0: continue
		_links.erase(id)
		if not is_host: _fail("no_path"); return
		if peer.has_peer(id): peer.remove_peer(id)
		_send({"t": "kick", "to": id})
	if _ws == null: return
	_ws.poll()
	while _ws != null and _ws.get_available_packet_count() > 0:
		var text := _ws.get_packet().get_string_from_utf8()
		if text != "pong":
			var m = JSON.parse_string(text)
			if m is Dictionary: _on_message(m)
	if _ws == null: return
	if _ws.get_ready_state() == WebSocketPeer.STATE_CLOSED:
		var why := _ws.get_close_reason(); _ws = null
		if is_host and _met: lobby_lost.emit()
		elif is_host or not _met or not _links.is_empty(): _fail(why if REASONS.has(why) else "no_lobby")
		return
	_wait += delta
	if not _met and _wait > 12.0: _fail("no_lobby"); return
	_ping += delta
	if _ping >= PING: _ping = 0.0; if _ws.get_ready_state() == WebSocketPeer.STATE_OPEN: _ws.send_text("ping")

func _on_message(m: Dictionary) -> void:
	match m.get("t"):
		"hosted":
			_met = true; code = str(m.code); _ice = m.ice; peer = WebRTCMultiplayerPeer.new(); peer.create_server(); multiplayer.multiplayer_peer = peer; hosted.emit(code); ready_to_play.emit()
		"joined":
			_met = true; _ice = m.ice; peer = WebRTCMultiplayerPeer.new(); peer.create_client(int(m.id)); multiplayer.multiplayer_peer = peer; _link(1)
		"joining": knocking.emit(int(m.id), str(m.player)); if _link(int(m.id)): _links[int(m.id)].conn.create_offer()
		"signal": _on_signal(int(m.from), m.get("data"))
		"left": if _links.has(int(m.id)): _links[int(m.id)].left = minf(_links[int(m.id)].left, 5.0)
		"refused", "closed": _fail(str(m.get("reason")))

func _on_list(result: int, status: int, headers: PackedStringArray, body: PackedByteArray) -> void:
	if result == HTTPRequest.RESULT_SUCCESS and not _synced:
		_synced = true
		for h in headers: if h.to_lower().begins_with("date:"): _clock = _parse_date(h.substr(5)) - Time.get_unix_time_from_system()
		if absf(_clock) < 60.0: _clock = 0.0
		elif status == 403: list_rooms.call_deferred(); return
	if _path != "": var path := _path; _path = ""; if result == HTTPRequest.RESULT_SUCCESS: _dial(path); return
	var data = JSON.parse_string(body.get_string_from_utf8()) if result == HTTPRequest.RESULT_SUCCESS and status == 200 else null
	if data is Dictionary and data.get("rooms") is Array: rooms_listed.emit(data.rooms)
	else: failed.emit("slow_down" if status == 429 else "no_lobby")

## "Mon, 28 Dec 2026 18:00:00 GMT" to unix seconds.
static func _parse_date(text: String) -> float:
	var p := text.strip_edges().split(" ", false); if p.size() < 5: return Time.get_unix_time_from_system()
	return Time.get_unix_time_from_datetime_string("%s-%02d-%sT%s" % [p[3], ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"].find(p[2]) + 1, p[1], p[4]])

# ---- linking two games ----
## The add-on speaks UDP to relays, so leave out the addresses it cannot use.
func _servers() -> Array:
	var out := []
	for s: Dictionary in _ice:
		var urls: Array = (s.urls if s.urls is Array else [s.urls]).filter(func(u): return not "transport=tcp" in u and not u.begins_with("turns:") and not ":53" in u.trim_suffix("49"))
		if not urls.is_empty(): var e := s.duplicate(); e.urls = urls; out.append(e)
	return out

func _link(id: int) -> bool:
	var conn := WebRTCPeerConnection.new()
	if conn.initialize({"iceServers": _servers()}) != OK: push_warning("lobby: could not start WebRTC"); if not is_host: _fail("no_path")
	if peer == null: return false
	conn.session_description_created.connect(func(type: String, sdp: String): conn.set_local_description(type, sdp); _send({"t": "signal", "to": id, "data": {"type": type, "sdp": sdp}}))
	conn.ice_candidate_created.connect(func(media: String, index: int, line: String): if not relay_only or " typ relay" in line: _send({"t": "signal", "to": id, "data": {"media": media, "index": index, "line": line}}))
	if peer.add_peer(conn, id) != OK: return false
	_links[id] = {"conn": conn, "left": LINK_TIME}; return true

func _on_signal(from: int, d: Variant) -> void:
	if not d is Dictionary or not _links.has(from): return
	var conn: WebRTCPeerConnection = _links[from].conn
	if d.get("sdp") is String and d.get("type") in ["offer", "answer"]: conn.set_remote_description(d.type, d.sdp)
	elif d.get("line") is String: conn.add_ice_candidate(str(d.get("media", "")), int(d.get("index", 0)), d.line)
