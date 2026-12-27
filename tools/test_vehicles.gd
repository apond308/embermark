extends Node3D
## Vehicle tests. `-- --mode=lineup [--only=<vid>]` renders shots/vehicles_*.png ; `-- --mode=drive` runs physics checks on proving_ground.
const MODEL := "res://scripts/vehicles/vehicle_model.gd"
var cam: Camera3D
var fails := 0
var shots := {}

func _ready() -> void:
	var mode := "lineup"; var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mode="): mode = a.trim_prefix("--mode=")
		if a.begins_with("--only="): only = a.trim_prefix("--only=")
	cam = Camera3D.new(); cam.far = 600; add_child(cam); cam.current = true
	if mode == "lineup": await _lineup(only)
	elif mode == "shots": await load("res://tools/test_vehicles_drive.gd").new().shots(self)
	else: await load("res://tools/test_vehicles_drive.gd").new().run(self)
	get_tree().quit(1 if fails > 0 else 0)

func snap(nm: String) -> void:
	for i in 2: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://shots/vehicles_%s.png" % nm); img.convert(Image.FORMAT_RGB8); shots[nm] = img

## Joins the front or back views into one contact sheet per half of the roster
func sheet(models: Array, suffix: String) -> void:
	for half in 2:
		var out := Image.create(1920, 1300, false, Image.FORMAT_RGB8); var n := 0
		for i in range(half * 6, mini(half * 6 + 6, models.size())):
			var im: Image = shots[models[i].vid + suffix].duplicate(); im.resize(960, 600); im = im.get_region(Rect2i(120, 0, 720, 600)); im.resize(640, 533)
			out.blit_rect(im, Rect2i(0, 0, 640, 533), Vector2i((n % 3) * 640, (n / 3) * 540)); n += 1
		out.crop(1920, 1080); out.save_png("res://shots/vehicles_sheet%s%d.png" % [suffix, half])

func _studio() -> void:
	var h := Node3D.new(); add_child(h); var kit = load("res://scripts/world/map_kit.gd").new(h, 3)
	kit.env({"sky_top": Color("5b7f97"), "sky_horizon": Color("cfcdbd"), "fog_density": 0.0005, "sun_dir": Vector3(-42, 40, 0), "ambient_energy": 0.55})
	kit.box(Vector3(0, -0.5, 0), Vector3(120, 1, 120), Color("8b8474")); kit.finish()

func _lineup(only: String) -> void:
	_studio()
	var ids: Array = Data.VEHICLES.keys(); var models := []
	var t0 := Time.get_ticks_msec()
	for i in ids.size():
		if only != "" and not only.split(",").has(ids[i]): continue
		var m = load(MODEL).new(); add_child(m); m.build(ids[i], Data.FACTIONS[Data.VEHICLES[ids[i]].faction].color)
		m.position = Vector3((i % 3 - 1) * 9.0, 0, (i / 3) * 10.0 - 15.0); models.append(m)
		var tris := 0; var draws := 0; var box := AABB()
		for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
			if mi.has_meta("fx"): continue
			box = box.merge(m.global_transform.affine_inverse() * mi.global_transform * mi.get_aabb())
			for s in mi.mesh.get_surface_count(): tris += mi.mesh.surface_get_array_len(s) / 3; draws += 1
		print("%s tris=%d draws=%d box=%s..%s want=%s" % [ids[i], tris, draws, box.position.snapped(Vector3.ONE * 0.1), box.end.snapped(Vector3.ONE * 0.1), Data.VEHICLES[ids[i]].size])
	print("build_ms=", Time.get_ticks_msec() - t0)
	for i in 30:
		for m in models: m.animate(0.016, null)
	if only == "":
		cam.fov = 40; cam.position = Vector3(-24, 26, -34); cam.look_at(Vector3(0, 0, 0)); await snap("lineup")
	for m in models:
		for n in models: n.visible = n == m
		var s: Vector3 = m.def.size; var d := maxf(s.x, s.z) * 1.0 + 1.6; cam.fov = 45
		cam.position = m.position + Vector3(-0.75, 0.5, -0.95) * d; cam.look_at(m.position + Vector3(0, s.y * 0.45, 0)); await snap(m.vid + "_f")
		cam.position = m.position + Vector3(0.8, 0.42, 0.9) * d; cam.look_at(m.position + Vector3(0, s.y * 0.45, 0)); await snap(m.vid + "_b")
	if models.size() == 12: sheet(models, "_f"); sheet(models, "_b")
