extends Node3D
## Map QA. tools/run.sh 90 res://tools/test_maps_a.tscn -- --map=<id> [--nav] [--sheet=<name>] [--cam=x,y,z,tx,ty,tz ...]
## Prints prop counts, spawn clearance and navmesh reachability; writes shots/maps_<id>_<sheet>.png (2x2 contact sheets).
func _ready() -> void:
	var id := "proving_ground"; var nav := false; var sheet := ""; var cams := []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--map="): id = a.trim_prefix("--map=")
		elif a == "--nav": nav = true
		elif a.begins_with("--sheet="): sheet = a.trim_prefix("--sheet=")
		elif a.begins_with("--cam="):
			var f := a.trim_prefix("--cam=").split_floats(","); cams.append([Vector3(f[0], f[1], f[2]), Vector3(f[3], f[4], f[5])])
	var holder := Node3D.new(); add_child(holder)
	var t0 := Time.get_ticks_msec()
	var kit = load("res://scripts/world/map_kit.gd").new(holder, 7)
	var script = load("res://scripts/maps/%s.gd" % id)
	if script == null or not script.can_instantiate(): print("SCRIPT FAILED"); get_tree().quit(1); return
	script.new().build(kit); kit.finish()
	print("MAP %s built_ms=%d posts=%d pads=%d shapes=%d bounds=%s" % [id, Time.get_ticks_msec() - t0, kit.posts.size(), kit.vehicle_pads.size(), kit.body.get_child_count(), kit.bounds])
	for i in 4: await get_tree().physics_frame
	var space := get_world_3d().direct_space_state
	for list in [kit.posts, kit.vehicle_pads]:
		for p in list:
			var bad := 0; var worst := 0.0; var r: float = 4.0
			for i in 17:
				var q: Vector3 = p.pos + (Vector3.ZERO if i == 0 else Vector3(cos(TAU * i / 8.0), 0, sin(TAU * i / 8.0)) * (r if i < 9 else r * 0.5)) + Vector3(0.013, 0, 0.021)
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(q + Vector3.UP * 2.2, q + Vector3.DOWN * 6))
				if hit.is_empty(): bad += 1; print('    no ground at ', q); continue
				worst = maxf(worst, absf(hit.position.y - p.pos.y))
				var sq := PhysicsShapeQueryParameters3D.new(); var sp := SphereShape3D.new(); sp.radius = 0.45; sq.shape = sp
				sq.transform.origin = hit.position + Vector3.UP * 1.1
				if not space.intersect_shape(sq, 1).is_empty(): bad += 1; print('    blocked at ', hit.position)
			print("  %s: blocked=%d/17 uneven=%.2f%s" % [p.get("id", p.get("class")), bad, worst, "  <-- CHECK" if bad > 0 or worst > 0.8 else ""])
	if nav:
		await _nav(kit, "infantry", 0.5, 0.5, 45.0, 0.25, kit.posts)
		if not kit.vehicle_pads.is_empty(): await _nav(kit, "vehicle", 2.4, 0.5, 38.0, 0.6, kit.vehicle_pads)
	if sheet != "":
		var cam := Camera3D.new(); cam.far = 1500; cam.fov = 70; add_child(cam); cam.make_current()
		var out := Image.create(1600, 900, false, Image.FORMAT_RGB8); var worst_d := 0
		for i in mini(4, cams.size()):
			cam.position = cams[i][0]; cam.look_at(cams[i][1])
			for k in 5: await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var im := get_viewport().get_texture().get_image(); im.convert(Image.FORMAT_RGB8); im.resize(800, 450, Image.INTERPOLATE_BILINEAR)
			out.blit_rect(im, Rect2i(0, 0, 800, 450), Vector2i((i % 2) * 800, (i / 2) * 450))
			worst_d = maxi(worst_d, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		out.save_png("res://shots/maps_%s_%s.png" % [id, sheet])
		print("draws_max=%d tris=%d" % [worst_d, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	get_tree().quit()

func _nav(kit, label: String, radius: float, climb: float, slope: float, cell: float, targets: Array) -> void:
	var t0 := Time.get_ticks_msec()
	var nm := NavigationMesh.new(); nm.agent_radius = radius; nm.agent_max_climb = climb; nm.agent_max_slope = slope; nm.agent_height = 1.75 if label == "infantry" else 3.5
	nm.cell_size = cell; nm.cell_height = 0.25; nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS; nm.geometry_collision_mask = 1
	var src := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nm, src, kit.root); NavigationServer3D.bake_from_source_geometry_data(nm, src)
	var map := NavigationServer3D.map_create(); NavigationServer3D.map_set_cell_size(map, cell); NavigationServer3D.map_set_cell_height(map, 0.25); NavigationServer3D.map_set_use_async_iterations(map, false); NavigationServer3D.map_set_active(map, true)
	var reg := NavigationServer3D.region_create(); NavigationServer3D.region_set_map(reg, map); NavigationServer3D.region_set_navigation_mesh(reg, nm)
	NavigationServer3D.region_set_use_async_iterations(reg, false)
	for i in 40:
		await get_tree().physics_frame
		if NavigationServer3D.map_get_iteration_id(map) > 0 and i > 3: break
	var pts := []; var names := []
	for t in targets: pts.append(t.pos); names.append(t.get("id", t.get("class")))
	if label == "vehicle":
		for p in kit.posts: pts.append(p.pos); names.append("post:" + p.id)
	var fails := []; var lens := []
	for i in range(1, pts.size()):
		var path := NavigationServer3D.map_get_path(map, pts[0], pts[i], true)
		var d := 999.0; var l := 0.0
		if path.size() > 0: d = path[path.size() - 1].distance_to(pts[i])
		for k in range(1, path.size()): l += path[k].distance_to(path[k - 1])
		lens.append("%s:%d" % [names[i], l])
		if d > 2.5: fails.append("%s(%.1f)" % [names[i], d])
	print("  nav %s bake_ms=%d polys=%d from %s -> %s | UNREACHED: %s" % [label, Time.get_ticks_msec() - t0, nm.get_polygon_count(), names[0], " ".join(lens), fails])
	# probe points: raised places every map wants reachable
	if label == "infantry":
		for m in kit.get_meta("probe") if kit.has_meta("probe") else []:
			var path := NavigationServer3D.map_get_path(map, pts[0], m, true)
			var d: float = path[path.size() - 1].distance_to(m) if path.size() > 0 else 999.0
			if d > 1.5: print("  PROBE unreachable %s (%.1f off)" % [m, d])
	NavigationServer3D.free_rid(reg); NavigationServer3D.free_rid(map)
