extends CharacterBody3D
## Bare stand-in with the contract's vehicle API, used by tools/test_drive.gd to check the controller on its own.
var vid := ""; var def := {}; var team := 0; var hp := 100.0; var max_hp := 100.0; var alive := true; var seats: Array = [null, null]
var yaw := 0.0; var pitch := 0.0; var roll := 0.0; var aim_yaw := 0.0; var aim_pitch := 0.0; var pad = null
var cmd := {"throttle": 0.0, "steer": 0.0, "lift": 0.0, "fire": false, "alt_fire": false, "aim_yaw": 0.0, "aim_pitch": 0.0, "gunner_fire": false, "gunner_yaw": 0.0, "gunner_pitch": 0.0, "boost": false}
func setup(_m: Node, id: String, t: int, pos: Vector3, y: float) -> void:
	vid = id; def = Data.VEHICLES[id]; team = t; position = pos; yaw = y; rotation.y = y
	collision_layer = 4; collision_mask = 1; var c := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = def.size; c.shape = b; c.position.y = def.size.y / 2; add_child(c)
	var mi := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = def.size; mi.mesh = bm; mi.position.y = def.size.y / 2; add_child(mi)
func can_enter(_u) -> bool: return seats.has(null)
func enter(u) -> bool:
	var i := seats.find(null)
	if i < 0: return false
	seats[i] = u; u.vehicle = self; u.seat = i; Bus.vehicle_entered.emit(self, u); return true
func exit(u) -> void:
	seats[seats.find(u)] = null; u.vehicle = null; u.global_position = global_position + global_basis.x * (def.size.x / 2 + 1.0) + Vector3.UP * 0.3; Bus.vehicle_exited.emit(self, u)
func seat_of(u) -> int: return seats.find(u)
func camera_anchor(_s: int) -> Transform3D: return Transform3D(Basis(Vector3.UP, yaw), global_position + Vector3.UP * def.size.y)
func speed_now() -> float: return velocity.length()
func take_damage(_a, _b, _c, _d := Vector3.ZERO, _e := false) -> void: pass
func _physics_process(dt: float) -> void:
	yaw -= float(cmd.steer) * float(def.turn) * dt; rotation.y = yaw
	velocity = -global_basis.z * float(cmd.throttle) * float(def.speed) + Vector3.DOWN * 4.0; move_and_slide()
