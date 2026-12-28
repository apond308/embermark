extends Node3D
## Bakes navigation for every map file present (or --map=id) and reports bake time, query cost and unreachable posts or pads.
class FakeMatch extends Node:
	var kit
func _ready() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args(): if a.begins_with("--map="): only = a.trim_prefix("--map=")
	var ids := ["proving_ground"]
	for d in Data.MAPS: ids.append(d.id)
	for id: String in ids:
		if only != "" and id != only: continue
		var path := "res://scripts/maps/%s.gd" % id
		if not ResourceLoader.exists(path): continue
		var scr: GDScript = load(path)
		if scr == null or not scr.can_instantiate(): print("SKIP %s (does not parse)" % id); continue
		var fm := FakeMatch.new(); add_child(fm)
		var holder := Node3D.new(); fm.add_child(holder)
		fm.kit = load("res://scripts/world/map_kit.gd").new(holder, 7)
		scr.new().build(fm.kit); fm.kit.finish()
		await get_tree().physics_frame
		var nav = load("res://scripts/ai/nav.gd").new(); nav.setup(fm); fm.add_child(nav)
		var t0 := Time.get_ticks_msec()
		while (not nav.is_ready() or (nav._want_hull and not nav.hull_ready())) and Time.get_ticks_msec() - t0 < 40000: await get_tree().physics_frame
		print("%s: foot=%s hull=%s in %d ms  %s" % [id, nav.is_ready(), nav.hull_ready(), Time.get_ticks_msec() - t0, nav.stats])
		var n := 0; var us := 0; var cl := 0
		for p in fm.kit.posts:
			for q in fm.kit.posts:
				if p == q: continue
				var t := Time.get_ticks_usec()
				var r: PackedVector3Array = nav.path(p.pos, q.pos); us += Time.get_ticks_usec() - t; n += 1
				t = Time.get_ticks_usec(); nav.closest(p.pos.lerp(q.pos, 0.4)); cl += Time.get_ticks_usec() - t
				var e := r[r.size() - 1]
				if r.size() < 2 or e.distance_to(q.pos) > 3.0: print("   FOOT cannot reach %s from %s: ends %.1f m short at %s" % [q.id, p.id, e.distance_to(q.pos), e.round()])
				elif r.size() == 2 and r[1] == q.pos: print("   FOOT straight fallback %s -> %s" % [p.id, q.id])
		var base := [null, null]       # walking distance to every post from each side's first post: shows lopsided maps
		for p in fm.kit.posts:
			if p.team in [0, 1] and base[p.team] == null: base[p.team] = p.pos
		if base[0] != null and base[1] != null:
			var near := [0, 0]; var line := "   walk A/B"
			for q in fm.kit.posts:
				var w := [0.0, 0.0]
				for t in 2:
					if q.pos == base[t]: continue
					var r: PackedVector3Array = nav.path(base[t], q.pos)
					for i in range(1, r.size()): w[t] += r[i].distance_to(r[i - 1]) + maxf(0.0, r[i].y - r[i - 1].y)
				near[0 if w[0] < w[1] else 1] += 1; line += "  %s %d/%d" % [q.id, w[0], w[1]]
			print(line, "   nearer to A:", near[0], " B:", near[1])
		print("   path avg %.0f us, closest avg %.0f us" % [float(us) / maxi(n, 1), float(cl) / maxi(n, 1)])
		if nav.hull_ready():
			for v in fm.kit.vehicle_pads:
				if v["class"] == "flyer": continue
				var bad := []
				for q in fm.kit.posts:
					var r: PackedVector3Array = nav.path(v.pos, q.pos, 1)
					if r[r.size() - 1].distance_to(q.pos) > 14.0: bad.append("%s(%.0fm)" % [q.id, r[r.size() - 1].distance_to(q.pos)])
				print("   HULL pad %s %s: %s" % [v["class"], v.pos.round(), "reaches all posts" if bad.is_empty() else "short of " + ", ".join(bad)])
		fm.queue_free(); await get_tree().process_frame
	get_tree().quit()
