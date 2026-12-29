extends Node
## How long one picture takes to draw. tools/run.sh 40 --resolution 2560x1600 res://tools/test_speed.tscn -- --auto=<map> --bots=16 [--detail=0|1|2]
var t := 0.0
var gpu := []
var cpu := []
var frame := []
func _ready() -> void:
	var main = load("res://main.tscn").instantiate(); add_child(main)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
func _process(d: float) -> void:
	t += d; if t < 8.0: return
	for a in OS.get_cmdline_user_args(): if a.begins_with("--detail="): var s = load("res://scripts/ui/settings.gd"); s.all().detail = int(a.get_slice("=", 1)); s.fit(get_window())
	if t < 9.0: return
	var v := get_viewport().get_viewport_rid(); gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(v)); cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(v) + RenderingServer.get_frame_setup_time_cpu()); frame.append(d * 1000.0)
	if t > 20.0:
		for l in [gpu, cpu, frame]: l.sort()
		print("SPEED %s scale %.2f: graphics %.1f ms (worst 5%% %.1f), processor drawing %.1f ms, whole frame %.1f ms (worst 5%% %.1f)" % [DisplayServer.window_get_size(), get_viewport().scaling_3d_scale, gpu[gpu.size() / 2], gpu[int(gpu.size() * 0.95)], cpu[cpu.size() / 2], frame[frame.size() / 2], frame[int(frame.size() * 0.95)]]); get_tree().quit()
