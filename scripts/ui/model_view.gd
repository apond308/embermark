extends SubViewportContainer
## Turntable for one soldier, hero or vehicle. show_unit(class_id) / show_vehicle(vid). Drag to turn.
const Kit := preload("res://scripts/ui/ui_kit.gd")
const Dummy := preload("res://scripts/ui/preview_unit.gd")
var vp := SubViewport.new()
var _pivot := Node3D.new()
var _cam := Camera3D.new()
var _unit: Node3D
var _spin := 0.45
var _dist := 4.0
var _look := 0.95
var _drag := false
var _act_t := 2.5
var _t := 0.0
var _disc: MeshInstance3D
var idle_spin := true

func _init() -> void:
	stretch = true; vp.own_world_3d = true; vp.msaa_3d = Viewport.MSAA_4X; vp.transparent_bg = true; vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE; add_child(vp)
	var e := Environment.new(); e.background_mode = Environment.BG_COLOR; e.background_color = Color(0, 0, 0, 0); e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color("9fb0bc"); e.ambient_light_energy = 0.55; e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new(); we.environment = e; vp.add_child(we)
	for l in [[Vector3(-38, 40, 0), Color("dfe8ee"), 1.5, true], [Vector3(-12, -150, 0), Color("a9bccb"), 1.0, false], [Vector3(-25, -60, 0), Color("e8793f"), 0.45, false]]:
		var d := DirectionalLight3D.new(); d.rotation_degrees = l[0]; d.light_color = l[1]; d.light_energy = l[2]; d.shadow_enabled = l[3]; d.directional_shadow_max_distance = 30; vp.add_child(d)
	_cam.fov = 32; vp.add_child(_cam); vp.add_child(_pivot)
	_disc = MeshInstance3D.new(); var cm := CylinderMesh.new(); cm.top_radius = 1.0; cm.bottom_radius = 1.12; cm.height = 0.12; cm.radial_segments = 14; _disc.mesh = cm
	var m := StandardMaterial3D.new(); m.albedo_color = Color("2b3238"); m.metallic = 0.4; m.roughness = 0.6; _disc.material_override = m; _disc.position.y = -0.06; _pivot.add_child(_disc)

func _clear() -> void:
	if _unit and is_instance_valid(_unit): _unit.queue_free()
	_unit = null
func show_unit(class_id: String, color := Color.TRANSPARENT) -> void:
	_clear(); var d: Dictionary = Kit.data(self).unit_def(class_id); var u := Dummy.new(); u.fill(d, Kit.data(self).WEAPONS); _pivot.add_child(u); _unit = u
	var h: float = d.height; _disc.scale = Vector3(0.72, 1, 0.72) * (1.25 if d.hero else 1.0); _dist = h * 2.55; _look = h * 0.52; _spin = PI - 0.5
	if ResourceLoader.exists("res://scripts/units/soldier_model.gd"):
		var sc = load("res://scripts/units/soldier_model.gd")
		if sc and sc.can_instantiate(): u.model = sc.new(); u.add_child(u.model); u.model.build(class_id, color if color.a > 0 else Kit.data(self).FACTIONS[d.faction].color); return
	_stand_in(Vector3(0.7, h, 0.45), Kit.data(self).FACTIONS[d.faction].color)
func show_vehicle(vid: String) -> void:
	_clear(); var d: Dictionary = Kit.data(self).VEHICLES[vid]; var sz: Vector3 = d.size; _unit = Node3D.new(); _pivot.add_child(_unit); var col: Color = Kit.data(self).FACTIONS[d.faction].color
	var r := maxf(sz.x, sz.z); _disc.scale = Vector3(r * 0.62, 1, r * 0.62); _dist = r * 2.25 + sz.y; _look = sz.y * 0.45; _spin = PI - 0.7
	if ResourceLoader.exists("res://scripts/vehicles/vehicle_model.gd"):
		var sc = load("res://scripts/vehicles/vehicle_model.gd")
		if sc and sc.can_instantiate():
			var m = sc.new()
			if m is Node3D and m.has_method("build"): _unit.add_child(m); m.build(vid, col); return
			if m is Node: m.free()
	_stand_in(sz, col)
func _stand_in(sz: Vector3, col: Color) -> void:
	var mi := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = sz; mi.mesh = b; mi.position.y = sz.y / 2; var m := StandardMaterial3D.new(); m.albedo_color = col.darkened(0.3); mi.material_override = m; _unit.add_child(mi)

func act(name_: String) -> void:
	if _unit is Dummy and _unit.model and is_instance_valid(_unit.model): _unit.model.play(name_)
func set_walk(on: bool) -> void:
	if _unit is Dummy: _unit.velocity = Vector3(0, 0, -4.5) if on else Vector3.ZERO; _unit.cmd.move = Vector2(0, 1) if on else Vector2.ZERO
func _process(d: float) -> void:
	_t += d
	if idle_spin and not _drag: _spin += d * 0.28
	if _unit is Dummy and _unit.model and is_instance_valid(_unit.model): _unit.model.animate(d, _unit)
	_pivot.rotation.y = _spin; _cam.position = Vector3(0, _look + _dist * 0.16, _dist); _cam.look_at(Vector3(0, _look, 0))
func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT: _drag = e.pressed
	elif e is InputEventMouseMotion and _drag: _spin += e.relative.x * 0.01
