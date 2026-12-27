extends Node
## Generative score. play(mood) with "menu", "battle", "tense", "victory", "defeat". Each army has its own scale, metre, tempo and
## instruments; the menu uses a neutral set. Phrases of eight bars are composed from a seed and mixed on a worker thread, then
## chained with overlapping tails, so the music keeps changing without stalling a frame.
## During a match the mood shifts between battle and tense by itself (few tickets left, or posts lost).
const Score := preload("res://scripts/audio/score.gd")
const KEEP := 4 ## phrases kept per mood before they are reused in a shuffled order

var mood := ""
var faction := ""
var auto_shift := true
var _cache := {}          # key -> Array[{stream, length}]
var _task := -1
var _task_key := ""
var _out := {}
var _a: Array[AudioStreamPlayer] = []
var _cur := 0
var _next_in := 0.0
var _fade := [0.0, 0.0]
var _playing_key := ""
var _last_pick := -1
var _match: Node = null
var _check := 0.0
var _seed := 1

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS; load("res://scripts/ui/settings.gd").ensure_buses(); _seed = randi() % 100000
	for i in 3: var p := AudioStreamPlayer.new(); p.bus = "Music"; p.volume_db = -5.0; add_child(p); _a.append(p)
	Bus.match_started.connect(_on_match); Bus.match_ended.connect(func(_r): _match = null)

func _exit_tree() -> void:
	if _task >= 0: WorkerThreadPool.wait_for_task_completion(_task); _task = -1

func play(mood_: String, faction_ := "?") -> void:
	if faction_ != "?": faction = faction_
	elif mood_ == "menu": faction = ""
	if mood_ == mood and _playing_key == _key(): return
	mood = mood_; _next_in = 0.0
func stop() -> void: mood = ""

func _on_match(m) -> void:
	_match = m; faction = str(m.cfg.factions[maxi(0, int(m.cfg.player_team))]); _next_in = minf(_next_in, 0.0)
func _key() -> String: return mood + ":" + faction
func _once() -> bool: return mood in ["victory", "defeat"]

func _process(d: float) -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task); _task = -1
		if not _cache.has(_task_key): _cache[_task_key] = []
		_cache[_task_key].append(_out)
		_out = {}
	_shift(d); _next_in -= d
	var k := _key()
	if mood == "" or k != _playing_key: # let the old phrase sink while the new one is made
		for p in _a:
			if p.playing and not p.get_meta("k", "") == k: p.volume_db -= d * 22.0; if p.volume_db < -50.0: p.stop()
	if mood == "": _playing_key = ""; return
	var have: Array = _cache.get(k, [])
	if _task < 0 and have.size() < (1 if _once() else KEEP) and (have.is_empty() or _next_in < 9.0): _compose(k, have.size())
	if have.is_empty(): return
	if k != _playing_key or (_next_in <= 0.0 and not _once()):
		var i := have.size() - 1 if have.size() < KEEP and have.size() - 1 != _last_pick else randi() % have.size()
		if have.size() > 1 and i == _last_pick and k == _playing_key: i = (i + 1) % have.size()
		_last_pick = i; _cur = (_cur + 1) % _a.size(); var p := _a[_cur]; p.stream = have[i].stream; p.volume_db = -5.0; p.set_meta("k", k); p.play(); _playing_key = k; _next_in = have[i].length

## Battle turns tense when our side is running out of soldiers or ground.
func _shift(d: float) -> void:
	_check -= d
	if _check > 0.0 or not auto_shift or _match == null or not is_instance_valid(_match) or not mood in ["battle", "tense"]: return
	_check = 2.0; var t := maxi(0, int(_match.cfg.player_team)); var ours := 0; var theirs := 0
	for p in _match.posts:
		if int(p.team) == t: ours += 1
		elif int(p.team) >= 0: theirs += 1
	var bad: bool = int(_match.tickets[t]) < 40 or int(_match.tickets[1 - t]) < 25 or (ours <= 1 and theirs >= 3)
	if bad and mood == "battle": play("tense")
	elif not bad and mood == "tense": play("battle")

func _compose(key: String, n: int) -> void:
	_task_key = key; var md := mood; var fa := faction; var sd := hash(key) % 5000 + n * 37 + _seed; _out = {"stream": null, "length": 1.0}; var o := _out
	_task = WorkerThreadPool.add_task(func(): Score.render(md, fa, sd, n, o), false, "embermark music")
