extends Control
## Held on Tab during a match.
const Kit := preload("res://scripts/ui/ui_kit.gd")
const Results := preload("res://scripts/ui/results.gd")
var m: Node
var _r: Array = []
func _ready() -> void:
	Kit.full(self); mouse_filter = MOUSE_FILTER_IGNORE
	for t in 2:
		var x := Results.Roster.new(); x.team = t; x.faction = m.cfg.factions[t]; x.mouse_filter = MOUSE_FILTER_IGNORE; add_child(x); _r.append(x)
		x.anchor_left = 0.5 * t; x.anchor_right = 0.5 + 0.5 * t; x.anchor_bottom = 1.0; x.offset_top = 104; x.offset_bottom = -132; x.offset_left = 60 if t == 0 else 8; x.offset_right = -8 if t == 0 else -60
func _process(_d: float) -> void:
	if not visible or not is_instance_valid(m): return
	for t in 2: _r[t].stats = m.stats; _r[t].tickets = int(m.tickets[t]); _r[t].queue_redraw()
