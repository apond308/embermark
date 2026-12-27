extends Node3D
## Pictures of command posts in every state. Run: tools/run.sh 60 --resolution 1280x720 res://tools/test_post_look.tscn
func _ready() -> void:
	var n := 0
	for f: Array in [["concord", "syndicate"], ["choir", "tidebound"]]:
		var m = load("res://scripts/core/match.gd").new()
		m.setup({"map": "proving_ground", "bots_per_team": 0, "player_team": -1, "factions": f}); add_child(m)
		await m.ready_to_start
		if m.ai != null: m.ai.enabled = false
		m.controller.set_process(false)
		var cam: Camera3D = m.controller.camera; cam.fov = 60
		# line the three posts up: A, B and one being taken by B
		var i := 0
		for p in m.posts:
			p.global_position = Vector3(-11 + i * 11, 0.3, 16); p.set_physics_process(false); i += 1
		m.posts[2].capturing_team = 1; m.posts[2].progress = 0.55
		m.posts[0].team = 0; m.posts[1].team = 1
		cam.global_position = Vector3(0, 4.2, 33); cam.look_at(Vector3(0, 4.0, 16))
		for k in 150: await get_tree().process_frame
		RenderingServer.force_draw(false)
		get_viewport().get_texture().get_image().save_png("res://shots/core_posts_%d.png" % n); n += 1
		remove_child(m); m.free()
	get_tree().quit()
