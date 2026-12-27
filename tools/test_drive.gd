extends Node
## Checks vehicle control and aim convergence with a stand-in hull. Run: tools/run.sh 90 --resolution 1280x720 res://tools/test_drive.tscn
var m; var fails := 0
func ok(n: String, c: bool, info := "") -> void:
	if not c: fails += 1
	print("%s  %s %s" % ["PASS" if c else "FAIL", n, info])
func secs(t: float) -> void:
	var stop: float = m.elapsed + t
	while m.elapsed < stop: await get_tree().physics_frame
func shot(n: String) -> void:
	RenderingServer.force_draw(false); get_viewport().get_texture().get_image().save_png("res://shots/core_drive_%s.png" % n)
func _ready() -> void:
	load("res://scripts/core/input_setup.gd").ensure()
	m = load("res://scripts/core/match.gd").new(); m.setup({"map": "proving_ground", "bots_per_team": 0, "player_team": 0}); add_child(m)
	await m.ready_to_start
	if m.ai: m.ai.enabled = false
	m._pads.clear(); m.start()
	m.request_player_spawn("con_warden", "a"); await secs(0.5)
	var c = m.controller; var u = m.player
	# aim convergence: the shot line from the eye must pass through the point under the crosshair
	u.global_position = m.kit.on_ground(4, 22, 0.1); c.view_yaw = 0.12; c.view_pitch = -0.02; await secs(1.2)
	var to: Vector3 = (c.aim_point - u.eye_pos()).normalized(); ok("aim converges", to.dot(u.aim_dir()) > 0.9999, "aim point %s" % c.aim_point.snappedf(0.1)); shot("aim")
	Input.action_press("aim"); await secs(0.6); ok("aim zoom", c.camera.fov < 62.0, "fov %.0f" % c.camera.fov); Input.action_release("aim")
	# camera never ends up inside a wall
	u.global_position = m.kit.on_ground(7.0, 0, 0.1); c.view_yaw = -PI / 2; await secs(1.0); shot("wall")
	var q := PhysicsPointQueryParameters3D.new(); q.position = c.camera.global_position; q.collision_mask = 1; ok("camera clear of walls", m.get_world_3d().direct_space_state.intersect_point(q).is_empty())
	# driving
	var v = load("res://tools/stand_vehicle.gd").new(); v.setup(m, "con_tortoise", 0, m.kit.on_ground(-14, 34, 0.3), 0.0); m.vehicles.append(v); m.vehicles_node.add_child(v)
	u.global_position = v.global_position + Vector3(3.2, 0.2, 0); await secs(0.3); Input.action_press("use"); await secs(0.1); Input.action_release("use"); await secs(0.4)
	ok("enters", u.vehicle == v and c.mode == "vehicle"); var p0: Vector3 = v.global_position
	Input.action_press("move_forward"); Input.action_press("fire"); await secs(1.0); ok("drives", p0.distance_to(v.global_position) > 4.0 and v.cmd.fire and v.cmd.throttle > 0.9); shot("vehicle")
	Input.action_release("move_forward"); Input.action_release("fire"); await secs(0.2); ok("controls release", v.cmd.throttle == 0.0 and not v.cmd.fire)
	v.exit(u); v.seats[0] = u; v.seats.reverse(); u.vehicle = v; Input.action_press("fire"); await secs(0.2); ok("gunner seat", v.seat_of(u) == 1 and v.cmd.gunner_fire and not v.cmd.fire); Input.action_release("fire"); await secs(0.1)
	Input.action_press("use"); await secs(0.1); Input.action_release("use"); await secs(0.4); ok("leaves", u.vehicle == null and c.mode == "soldier")
	u.die(null, ""); await secs(1.5); ok("death camera", c.mode == "death"); await secs(4.0); ok("overview camera", c.mode == "overview"); shot("overview")
	print("DRIVE %s" % ("OK" if fails == 0 else "BROKEN")); get_tree().quit(fails)
