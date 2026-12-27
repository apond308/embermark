extends Node3D
## Map checker: infantry and vehicle navigation reachability plus extra camera shots.
## args: --map=<id> [--nonav] [--cam=x,y,z,tx,ty,tz ...] [--probe=x,y,z ...]
func _ready() -> void:
	var id := ""; var cams := []; var probes := []; var nav := true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--map="): id = a.trim_prefix("--map=")
		elif a.begins_with("--cam="): cams.append(a.trim_prefix("--cam=").split_floats(","))
		elif a.begins_with("--probe="): probes.append(a.trim_prefix("--probe=").split_floats(","))
		elif a == "--nonav": nav = false
	var holder := Node3D.new(); add_child(holder)
	var kit = load("res://scripts/world/map_kit.gd").new(holder, 7); var t0 := Time.get_ticks_msec()
	load("res://scripts/maps/%s.gd" % id).new().build(kit); kit.finish()
	print("MAP %s ms=%d shapes=%d posts=%d pads=%d lights=%d amb=%s kill=%.0f" % [id, Time.get_ticks_msec() - t0, kit.body.get_child_count(), kit.posts.size(), kit.vehicle_pads.size(), holder.find_children("*", "OmniLight3D", true, false).size(), kit.ambience, kit.kill_y])
	for i in 3: await get_tree().physics_frame
	var i0 := 0
	var cam := Camera3D.new(); cam.far = 1200; cam.fov = 70; add_child(cam)
	for c in cams:
		cam.position = Vector3(c[0], c[1], c[2]); cam.look_at(Vector3(c[3], c[4], c[5]))
		for i in 6: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://shots/mapsb_%s_%d.png" % [id, i0])
		print("cam %d draws=%d tris=%d" % [i0, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)]); i0 += 1
	if nav:
		var sp := get_world_3d().direct_space_state
		for p in kit.posts: # clearance: nothing solid within 3 m at chest height, ground near level at 4 m
			var bad := 0; var dh := 0.0
			for j in 12:
				var d := Vector3(cos(TAU * j / 12), 0, sin(TAU * j / 12))
				var r := sp.intersect_ray(PhysicsRayQueryParameters3D.create(p.pos + Vector3.UP * 1.2, p.pos + Vector3.UP * 1.2 + d * 3.5))
				if not r.is_empty(): bad += 1
				var q := sp.intersect_ray(PhysicsRayQueryParameters3D.create(p.pos + d * 4 + Vector3.UP * 2, p.pos + d * 4 + Vector3.DOWN * 8))
				dh = maxf(dh, 99.0 if q.is_empty() else absf(q.position.y - p.pos.y))
			if bad > 0 or dh > 1.2: print("  post %s blocked_rays=%d max_dh=%.1f" % [p.id, bad, dh])
		await _nav(kit, 0.5, 0.5, 48.0, 0.25, kit.posts, probes, "inf")
		if kit.vehicle_pads.size() > 0:
			var g := []
			for p in kit.vehicle_pads: g.append({"id": "pad_" + p["class"], "pos": p.pos})
			await _nav(kit, 2.6, 0.5, 32.0, 0.4, g, [[0.0, kit.height(0, 0), 0.0]] + probes, "veh")
	get_tree().quit()
func _nav(kit, radius: float, climb: float, slope: float, cell: float, pts: Array, probes: Array, tag: String) -> void:
	var nm := NavigationMesh.new(); nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS; nm.cell_size = cell; nm.cell_height = 0.2
	nm.agent_radius = ceilf(radius / cell) * cell; nm.agent_max_climb = 0.4; nm.agent_max_slope = slope; nm.agent_height = 1.8 if tag == "inf" else 3.6
	var src := NavigationMeshSourceGeometryData3D.new(); NavigationServer3D.parse_source_geometry_data(nm, src, kit.body)
	NavigationServer3D.bake_from_source_geometry_data(nm, src)
	var m := NavigationServer3D.map_create(); NavigationServer3D.map_set_cell_size(m, cell); NavigationServer3D.map_set_cell_height(m, 0.2); NavigationServer3D.map_set_active(m, true)
	var r := NavigationServer3D.region_create(); NavigationServer3D.region_set_map(r, m); NavigationServer3D.region_set_navigation_mesh(r, nm)
	for i in 400:
		await get_tree().physics_frame
		if i > 5 and not NavigationServer3D.map_get_path(m, pts[0].pos, pts[-1].pos, true).is_empty(): break
	var all := []
	for p in pts: all.append([p.id, p.pos])
	for p in probes: all.append(["probe%s" % [p], Vector3(p[0], p[1], p[2])])
	var line := "NAV %s polys=%d:" % [tag, nm.get_polygon_count()]
	for i in range(1, all.size()):
		var path := NavigationServer3D.map_get_path(m, all[0][1], all[i][1], true); var L := 0.0
		for j in range(1, path.size()): L += path[j].distance_to(path[j - 1])
		var e: float = 999.0 if path.is_empty() else path[-1].distance_to(all[i][1])
		line += " %s=%s(%.0fm)" % [all[i][0], "OK" if e < 1.6 else ("FAIL %.1f stops at %s" % [e, path[-1] if not path.is_empty() else "none"]), L]
	print(line)
	NavigationServer3D.free_rid(r); NavigationServer3D.free_rid(m)
