extends Node
## Loads every script with the autoloads in place and reports the ones that do not compile. Run: tools/run.sh 60 --headless res://tools/compile_all.tscn
func _ready() -> void:
	var bad := 0; var n := 0
	for root in ["res://scripts", "res://tools"]:
		for p in _find(root):
			n += 1; var s = load(p)
			if not (s is GDScript and s.can_instantiate()): bad += 1; print("BROKEN ", p)
	print("COMPILED %d scripts, %d broken" % [n, bad]); get_tree().quit(1 if bad else 0)
func _find(dir: String) -> Array:
	var out := []
	for f in DirAccess.get_files_at(dir): if f.ends_with(".gd"): out.append(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir): out.append_array(_find(dir + "/" + d))
	return out
