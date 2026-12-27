extends Node3D
## Renders any map from above and at post eye-level. Run via tools/map_shot.sh <map_id>
func _ready() -> void:
	var id := "proving_ground"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--map="): id = a.trim_prefix("--map=")
	var holder := Node3D.new(); add_child(holder)
	var t0 := Time.get_ticks_msec()
	var kit = load("res://scripts/world/map_kit.gd").new(holder, 7)
	load("res://scripts/maps/%s.gd" % id).new().build(kit); kit.finish()
	print("MAP %s built_ms=%d posts=%d pads=%d shapes=%d bounds=%s" % [id, Time.get_ticks_msec() - t0, kit.posts.size(), kit.vehicle_pads.size(), kit.body.get_child_count(), kit.bounds])
	var cam := Camera3D.new(); cam.far = 1200; cam.fov = 65; add_child(cam)
	for i in 4: await get_tree().physics_frame
	var space := get_world_3d().direct_space_state
	for p in kit.posts:
		var q := PhysicsRayQueryParameters3D.create(p.pos + Vector3.UP * 1.5, p.pos + Vector3.DOWN * 6)
		var r := space.intersect_ray(q)
		print("post %s team=%d ground_gap=%s" % [p.id, p.team, "NONE!" if r.is_empty() else "%.2f" % (p.pos.y - r.position.y)])
	var s: float = kit.bounds.size.x
	cam.position = Vector3(s * 0.45, s * 0.5, s * 0.6); cam.look_at(Vector3.ZERO)
	await _snap("res://shots/%s_over.png" % id)
	var n := 0
	for p in kit.posts:
		if n >= 3: break
		cam.position = p.pos + Vector3(0, 2.2, 0) + (p.pos * Vector3(1, 0, 1)).normalized() * 6.0
		cam.look_at(Vector3(0, p.pos.y + 1.0, 0) if p.pos.length() > 3 else Vector3(30, p.pos.y, 10))
		await _snap("res://shots/%s_p%d.png" % [id, n]); n += 1
	print("draws=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " tris=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	get_tree().quit()
func _snap(path: String) -> void:
	for i in 6: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
