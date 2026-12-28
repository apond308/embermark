extends Node3D
## The player's view of a map: eye level at six places, joined into shots/view_<id>.png. Run: tools/view_shot.sh <map_id>
func _ready() -> void:
	var id := "proving_ground"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--map="): id = a.trim_prefix("--map=")
	var holder := Node3D.new(); add_child(holder)
	var kit = load("res://scripts/world/map_kit.gd").new(holder, hash(id) & 0xffff)
	load("res://scripts/maps/%s.gd" % id).new().build(kit); kit.finish()
	var cam := Camera3D.new(); cam.far = 1600; cam.fov = 75; add_child(cam)
	for i in 4: await get_tree().physics_frame
	var sheet := Image.create(1920, 1080, false, Image.FORMAT_RGB8)
	var space := get_world_3d().direct_space_state
	for i in 6:
		var p: Dictionary = kit.posts[i % kit.posts.size()]; var q: Dictionary = kit.posts[(i + 2) % kit.posts.size()]
		var to: Vector3 = (q.pos - p.pos) * Vector3(1, 0, 1); to = to.normalized()
		var at: Vector3 = p.pos - to * 4.0 + to.cross(Vector3.UP) * 2.5 + Vector3.UP * 2.0
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p.pos + Vector3.UP * 2.0, at))
		if not hit.is_empty(): at = hit.position + (p.pos + Vector3.UP * 2.0 - hit.position).normalized() * 0.4
		cam.position = at; cam.look_at(at + to * 30.0 + Vector3.UP * clampf((q.pos.y - p.pos.y) * 0.2, -4, 4))
		for f in 8: await get_tree().process_frame
		RenderingServer.force_draw(false)
		var im := get_viewport().get_texture().get_image(); im.convert(Image.FORMAT_RGB8); im.resize(640, 360, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(im, Rect2i(0, 0, 640, 360), Vector2i((i % 3) * 640, (i / 3) * 360))
	sheet = sheet.get_region(Rect2i(0, 0, 1920, 720)); sheet.save_png("res://shots/view_%s.png" % id)
	print("VIEW ", id, " draws=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " tris=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	get_tree().quit()
