extends Node3D
## Renders every soldier and hero. Args after --: --only=<faction>  --pose=<name>  --close=<class>
const Model := "res://scripts/units/soldier_model.gd"
var models := []
var cam: Camera3D
func _arg(n: String, d := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % n): return a.trim_prefix("--%s=" % n)
	return d
func _ready() -> void:
	var e := Environment.new(); e.background_mode = Environment.BG_SKY; var sky := Sky.new(); var sm := ProceduralSkyMaterial.new(); sm.sky_top_color = Color("4d5a68"); sm.sky_horizon_color = Color("98a5ae"); sm.ground_horizon_color = Color("7c868c"); sm.ground_bottom_color = Color("40464a"); sky.sky_material = sm; e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color("98a5ae"); e.ambient_light_energy = 0.5; e.tonemap_mode = Environment.TONE_MAPPER_FILMIC; e.glow_enabled = true; e.glow_intensity = 0.5; e.glow_hdr_threshold = 1.1
	var we := WorldEnvironment.new(); we.environment = e; add_child(we)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-42, 28, 0); sun.light_color = Color("d5e2f0"); sun.light_energy = 1.2; sun.shadow_enabled = true; add_child(sun)
	var fl := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(80, 80); fl.mesh = pm; var fm := StandardMaterial3D.new(); fm.albedo_color = Color("8d959b"); fm.roughness = 1; fl.material_override = fm; add_child(fl)
	cam = Camera3D.new(); cam.fov = 32; add_child(cam)
	var t0 := Time.get_ticks_msec()
	var close := _arg("close")
	if _arg("fp") != "":
		for id in _arg("fp").split(","): await _first(id)
		get_tree().quit(); return
	if close != "":
		for set_ in close.split("/"): await _close(set_.split(","))
	else:
		for f: String in Data.FACTIONS:
			if _arg("only", f) != f: continue
			await _row(f)
	print("done ms=", Time.get_ticks_msec() - t0); get_tree().quit()
func _spawn(id: String, pos: Vector3, yaw: float) -> Node3D:
	var m: Node3D = load(Model).new(); add_child(m); m.position = pos; m.rotation.y = yaw; m.build(id, Data.FACTIONS[Data.unit_def(id).faction].color); models.append(m)
	return m
func _clear() -> void:
	for m in models: m.queue_free()
	models.clear()
func _state() -> Dictionary:
	match _arg("pose"):
		"run": return {"vel": Vector3(0, 0, -6.2)}
		"sprint": return {"vel": Vector3(0, 0, -9), "sprint": true}
		"strafe": return {"vel": Vector3(5.5, 0, 0)}
		"back": return {"vel": Vector3(0, 0, 4.5)}
		"crouch": return {"crouch": true, "aim": true}
		"air": return {"air": true, "vel": Vector3(0, 2, -4)}
		"hover": return {"air": true, "hover": true, "vel": Vector3(0, 0, -5)}
		"up": return {"pitch": 0.7, "aim": true}
		"down": return {"pitch": -0.6, "aim": true}
		"pistol": return {"weapon": 1, "aim": true}
		"aim": return {"aim": true}
	return {}
func _row(f: String) -> void:
	var ids: Array = Data.FACTIONS[f].classes + Data.FACTIONS[f].heroes
	var x := -5.2
	var back := _arg("back") != ""
	for id: String in ids: _spawn(id, Vector3(x, 0, 0), (0.0 if back else PI) + 0.45); x += 1.72 if x < 2.5 else 2.0
	cam.position = Vector3(0.2, 1.9, 10.8); cam.look_at(Vector3(0.2, 1.05, 0))
	var pose := _arg("pose"); var act := _arg("act"); var at := float(_arg("at", "0.3"))
	for i in 50:
		await get_tree().process_frame
		for m in models: m.animate(0.02, _state())
	if _arg("cloak") != "":
		for m in models: m.set_cloak(true)
	if act != "":
		for m in models: m.play(act)
		for i in int(at / 0.02):
			await get_tree().process_frame
			var s := _state()
			for m in models: m.animate(0.02, s if act != "reload" else {"reload": minf(i * 0.02 / 2.0, 1.0)})
	await _snap("unit_%s%s%s%s" % [f, "_" + pose if pose != "" else "", "_%s%d" % [act, int(at * 100)] if act != "" else "", "_back" if back else ""])
	for m in models: print(m.class_id, " tris=", load("res://scripts/units/soldier_parts.gd").get_build(m.class_id).tris)
	_clear()
func _close(ids: PackedStringArray) -> void:
	var x := -(ids.size() - 1) * 0.72; var back := _arg("back") != ""
	for id in ids: _spawn(id, Vector3(x, 0, 0), (0.0 if back else PI) + 0.4); x += 1.44
	cam.position = Vector3(0, 1.5, 4.6); cam.look_at(Vector3(0, 1.08, 0))
	for i in 50:
		await get_tree().process_frame
		for m in models: m.animate(0.02, _state())
	await _snap("unit_close_%s%s" % [ids[0], "_back" if back else ""]); _clear()
func _first(id: String) -> void:
	var m := _spawn(id, Vector3.ZERO, 0.0); m.set_first_person(true)
	cam.fov = 70; cam.near = 0.05; cam.position = Vector3(0, float(Data.unit_def(id).height) * 0.91, 0); cam.rotation = Vector3.ZERO
	for i in 40: await get_tree().process_frame; m.animate(0.02, _state())
	await _snap("unit_fp_%s" % id); _clear()
func _snap(n: String) -> void:
	for i in 2: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://shots/%s.png" % n)
