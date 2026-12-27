extends Node
## Sound bench: times synthesis, checks every sound is present and non-silent, plays through the Bus, records music levels.
func _ready() -> void:
	var sfx = load("res://scripts/audio/sfx.gd").new(); add_child(sfx); var worst := 0.0; var last := Time.get_ticks_usec()
	while sfx.ready_ms < 0: await get_tree().process_frame; worst = maxf(worst, (Time.get_ticks_usec() - last) / 1000.0); last = Time.get_ticks_usec()
	print("sfx ready_ms=", sfx.ready_ms, " worst_frame_ms=", worst); var bytes := 0; var bad := []
	for id in Data.WEAPONS: if not sfx.bank.has(Data.WEAPONS[id].sound): bad.append("missing " + Data.WEAPONS[id].sound)
	for n in sfx.bank:
		for s in sfx.bank[n]:
			if s == null: bad.append(n + " null"); continue
			bytes += s.data.size(); var e := level(s); if e.x < 0.3 or e.y < 0.004 or is_nan(e.y): bad.append("%s peak %.2f rms %.3f" % [n, e.x, e.y])
			if "--list" in OS.get_cmdline_user_args(): print("%-14s %.2fs peak %.2f rms %.3f" % [n, s.data.size() / 2.0 / s.mix_rate, e.x, e.y])
	print("sfx streams ok, KB=", bytes / 1024, " bad=", bad)
	var M = load("res://scripts/audio/music.gd"); var Sc = load("res://scripts/audio/score.gd")
	for f in Sc.FAMILY:
		for md in (["menu"] if f == "" else ["battle", "tense", "victory", "defeat"]):
			var o := {}; var t := Time.get_ticks_msec(); Sc.render(md, f, 77, 1, o); var ms := Time.get_ticks_msec() - t; var e := level(o.stream); print("music %-10s %-8s %.1fs loop, rendered in %d ms, peak %.2f rms %.3f" % [f, md, o.length, ms, e.x, e.y])
	var cam := Camera3D.new(); add_child(cam); cam.make_current()
	for id in Data.WEAPONS: Bus.shot_fired.emit(null, id, Vector3(2, 0, -5), Vector3.FORWARD); await get_tree().create_timer(0.03).timeout
	for i in ["hover", "click", "back", "deny", "deploy", "hit", "kill"]: Bus.ui_sound.emit(i)
	Bus.explosion.emit(Vector3(0, 0, -9), 7.0, Color.RED, null); Bus.impact.emit(Vector3(1, 0, -4), Vector3.UP, "rivet_gun", null); Bus.hero_ready.emit(0, "hero_marrow"); Bus.announce.emit("x", -1)
	var m = M.new(); add_child(m); m.play("menu"); var t := 0.0; var started := -1.0
	while t < 5.0:
		await get_tree().process_frame; t += get_process_delta_time()
		if started < 0 and m._playing_key != "": started = t
	print("music started after ", started); m.play("battle", "choir"); await get_tree().create_timer(4.0).timeout; print("now ", m._playing_key, " peak db ", AudioServer.get_bus_peak_volume_left_db(AudioServer.get_bus_index("Music"), 0))
	get_tree().quit()
func level(s: AudioStreamWAV) -> Vector2:
	var pk := 0.0; var sum := 0.0; var dat := s.data; var n := dat.size() / 2; var c := 0
	for i in range(0, n, 3): var v := dat.decode_s16(i * 2) / 32768.0; pk = maxf(pk, absf(v)); sum += v * v; c += 1
	return Vector2(pk, sqrt(sum / c))
