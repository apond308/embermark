extends Node
## Plays a battle to the end and checks on every tick that the reinforcement counter is the truth: never fewer than are on the
## field, nobody new once all are out, and nobody left at zero. Same arguments as main.tscn. Example:
## tools/run.sh 58 --headless --fixed-fps 60 res://tools/test_reserves.tscn -- --auto=proving_ground --f=concord,syndicate --bots=12 --tickets=50 --spectate --speed=8
var bad := 0
var few := [-1.0, -1.0]
var out := [-1.0, -1.0]
var bodies := [0, 0]
var losses := [0, 0]
var m = null
func _ready() -> void:
	Bus.unit_spawned.connect(func(u):
		bodies[u.team] += 1
		if out[u.team] >= 0.0: bad += 1; print("BAD late spawn"))
	Bus.unit_killed.connect(func(u, _k, _w): losses[u.team] += 1)
	var main = load("res://main.tscn").instantiate(); add_child(main)
	while m == null or not m.started: await get_tree().physics_frame; m = main.match_node
	while not m.over:
		await get_tree().physics_frame
		for t in 2:
			var n: int = m.alive_count(t)
			if n > m.tickets[t]: bad += 1; print("BAD team %d: counter %d, on the field %d" % [t, m.tickets[t], n])
			if few[t] < 0.0 and m.tickets[t] <= 5: few[t] = m.elapsed; print("  team %d has 5 left, %d on the field" % [t, n])
			if out[t] < 0.0 and m.tickets[t] <= n: out[t] = m.elapsed
	var loser: int = 1 - int(m.result.winner)
	if m.result.reason == "tickets" and m.alive_count(loser) != 0: bad += 1; print("BAD %d still on the field at zero" % m.alive_count(loser))
	print("RESERVES %s %s by %s t=%.0f counter=%s start=%s fell=%s last5_lasted=%.0f all_out_lasted=%.0f" % ["OK" if bad == 0 else "BROKEN", m.cfg.map, m.result.reason, m.elapsed, m.tickets, m.start_tickets, losses,
		m.elapsed - few[loser] if few[loser] >= 0.0 else -1.0, m.elapsed - out[loser] if out[loser] >= 0.0 else -1.0])
	get_tree().quit(0 if bad == 0 else 1)
