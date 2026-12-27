extends Node
## Renders a landscape picture of every map into res://previews for the menus. Run: tools/make_previews.sh [map_id ...]
func _ready() -> void:
	var P = load("res://scripts/ui/previews.gd"); var ids := OS.get_cmdline_user_args(); var f := FileAccess.open("res://previews/.gdignore", FileAccess.WRITE) if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://previews")) == OK else null
	if f: f.close()
	for d in Data.MAPS:
		if ids.size() > 0 and not d.id in ids: continue
		var path := "res://scripts/maps/%s.gd" % d.id
		if not ResourceLoader.exists(path): print("skip ", d.id, " (no map yet)"); continue
		var s = load(path)
		if s == null or not s.can_instantiate(): print("skip ", d.id, " (does not compile)"); continue
		var w := Node3D.new(); add_child(w); var kit = load("res://scripts/world/map_kit.gd").new(w, hash(d.id) & 0xffff); s.new().build(kit); kit.finish()
		for i in 4: await get_tree().physics_frame
		await P.save_view(self, kit, w.get_world_3d(), d.id, "res://previews/%s.png" % d.id); print("saved ", d.id); w.queue_free(); await get_tree().process_frame
	get_tree().quit()
