extends RefCounted
## Map pictures for menus and the in-match overhead map. Pictures are rendered by the game itself:
##   res://previews/<id>.png  made by tools/make_previews.sh   |  user://previews/<id>.png  made the first time a map is played
static var _tex := {}

static func view(id: String) -> Texture2D:
	if _tex.has(id): return _tex[id]
	for p in ["res://previews/%s.png" % id, "user://previews/%s.png" % id]:
		var gp := ProjectSettings.globalize_path(p)
		if FileAccess.file_exists(p):
			var im := Image.load_from_file(gp)
			if im and not im.is_empty(): _tex[id] = ImageTexture.create_from_image(im); return _tex[id]
	return null

static func _plain_env(kit) -> Environment:
	var e := Environment.new(); var o: Dictionary = kit.env_opts
	e.background_mode = Environment.BG_COLOR; e.background_color = Color("0f1418")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = o.get("ambient", o.get("sky_horizon", Color("b8c2c8"))).lerp(Color("dfe8ee"), 0.5)
	e.ambient_light_energy = 1.1 if o.get("indoor", false) else 0.7
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	return e

## Half-width in metres of the square the overhead picture covers, and its centre.
static func frame(kit) -> Dictionary:
	var lo := Vector2(INF, INF); var hi := -lo
	for p in kit.posts:
		lo = lo.min(Vector2(p.pos.x, p.pos.z) - Vector2(26, 26)); hi = hi.max(Vector2(p.pos.x, p.pos.z) + Vector2(26, 26))
	for p in kit.vehicle_pads: lo = lo.min(Vector2(p.pos.x, p.pos.z) - Vector2(12, 12)); hi = hi.max(Vector2(p.pos.x, p.pos.z) + Vector2(12, 12))
	if kit.posts.is_empty(): lo = Vector2(kit.bounds.position.x, kit.bounds.position.z); hi = Vector2(kit.bounds.end.x, kit.bounds.end.z)
	var half := maxf(hi.x - lo.x, hi.y - lo.y) * 0.5
	return {"center": (lo + hi) * 0.5, "half": minf(half, maxf(kit.bounds.size.x, kit.bounds.size.z) * 0.5)}

static func _viewport(host: Node, sz: Vector2i, world: World3D) -> SubViewport:
	var vp := SubViewport.new(); vp.size = sz; vp.world_3d = world; vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS; vp.positional_shadow_atlas_size = 0; host.add_child(vp)
	return vp

## Renders the overhead picture once. Awaitable; returns {tex, center:Vector2, half:float}. `host` must share the 3D world.
static func overhead(host: Node, kit, world: World3D, px := 768) -> Dictionary:
	var fr := frame(kit); var top := -INF; var low := INF
	for p in kit.posts: top = maxf(top, p.pos.y); low = minf(low, p.pos.y)
	if kit.posts.is_empty(): top = 0.0; low = 0.0
	var roofed: bool = kit.env_opts.get("indoor", false) or kit.ambience in ["cave", "station"]
	var vp := _viewport(host, Vector2i(px, px), world)
	var cam := Camera3D.new(); cam.projection = Camera3D.PROJECTION_ORTHOGONAL; cam.size = fr.half * 2.0; cam.environment = _plain_env(kit)
	cam.near = 0.1; cam.far = 700.0; cam.rotation = Vector3(-PI / 2, 0, 0)
	cam.position = Vector3(fr.center.x, top + (4.2 if roofed else 260.0), fr.center.y); vp.add_child(cam); cam.current = true
	var im := await _grab(host, vp)
	return {"tex": ImageTexture.create_from_image(im) if im else null, "center": fr.center, "half": fr.half}

## A landscape picture of the map for menus, saved to disk.
static func save_view(host: Node, kit, world: World3D, id: String, path: String) -> void:
	var vp := _viewport(host, Vector2i(960, 540), world); var cam := Camera3D.new(); cam.fov = 62; cam.far = 1400
	var fr := frame(kit); var c := Vector3(fr.center.x, 0, fr.center.y); var roofed: bool = kit.env_opts.get("indoor", false) or kit.ambience in ["cave", "station"]
	var ys := 0.0
	for p in kit.posts: ys += p.pos.y / kit.posts.size()
	vp.add_child(cam); cam.current = true
	var space := world.direct_space_state; var best := -INF; var bx := Transform3D()
	# try a ring of viewpoints around each post and keep the one that sees furthest without staring into a wall
	for p in kit.posts:
		for i in 12:
			var a := TAU * i / 12.0; var lift := 4.0 if roofed else 9.0
			var from: Vector3 = p.pos + Vector3(cos(a), 0, sin(a)) * (9.0 if roofed else 22.0) + Vector3.UP * lift
			var up := PhysicsRayQueryParameters3D.create(p.pos + Vector3.UP * 2.5, from, 1)
			if not space.intersect_ray(up).is_empty(): continue
			var score := 0.0; var look := Vector3(c.x, ys, c.z).lerp(p.pos, 0.55) + Vector3.UP
			if from.distance_to(look) < 4.0: continue
			var b := Transform3D(Basis(), from).looking_at(look, Vector3.UP)
			for k in 15:
				var dir := (b.basis * Vector3((k % 5 - 2) * 0.32, (k / 5 - 1) * 0.2, -1)).normalized()
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + dir * 140.0, 1))
				var d: float = 45.0 if hit.is_empty() else from.distance_to(hit.position)
				score += minf(d, 60.0) - (90.0 if d < 5.0 else 0.0)
			if score > best: best = score; bx = b
	if best == -INF: bx = Transform3D(Basis(), c + Vector3(fr.half, ys + fr.half * 0.6, fr.half)).looking_at(c, Vector3.UP)
	cam.transform = bx
	var im := await _grab(host, vp)
	if im:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir())); im.save_png(path); _tex.erase(id)

static func _grab(host: Node, vp: SubViewport) -> Image:
	var tree := host.get_tree()
	for i in 3: await tree.process_frame
	if DisplayServer.get_name() == "headless": vp.queue_free(); return null
	await RenderingServer.frame_post_draw
	if not is_instance_valid(vp): return null
	var im := vp.get_texture().get_image(); vp.queue_free(); return im
