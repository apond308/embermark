extends Node
## How tinkly each effect is: the share of its energy that is one clear pitch between 180 and 4500 Hz (drips, bubbles, plinks, clinks).
## tools/run.sh 60 --headless res://tools/test_bubbles.tscn [-- --src=res://path/to/other/sfx.gd]        Prints name=percent, highest first.
func _ready() -> void:
	var src := "res://scripts/audio/sfx.gd"
	for a in OS.get_cmdline_user_args(): if a.begins_with("--src="): src = a.trim_prefix("--src=")
	var X = load(src); var names: Array = X.LIST.keys().filter(func(n): return not n in X.LOOPS); var out := []; out.resize(names.size())
	var g := WorkerThreadPool.add_group_task(func(i): out[i] = [names[i], score(X.make(names[i], 0))], names.size(), 4)
	WorkerThreadPool.wait_for_group_task_completion(g); out.sort_custom(func(a, b): return a[1] > b[1])
	print("BUBBLE ", " ".join(out.map(func(o): return "%s=%d" % [o[0], roundi(o[1] * 100)]))); get_tree().quit()
static func score(w: AudioStreamWAV) -> float:
	var step := 2; var sr := w.mix_rate / float(step); var n := w.data.size() / 2 / step; var v := PackedFloat32Array(); v.resize(n); var hp := 0.0; var a := exp(-TAU * 150.0 / sr); var px := 0.0
	for i in n: var x := w.data.decode_s16(i * step * 2) / 32768.0; hp = a * (hp + x - px); px = x; v[i] = hp      # ignore sub bass thumps
	var L := int(sr * 0.022); var lo := int(sr / 4500.0); var hi := int(sr / 180.0); var tot := 0.0; var ton := 0.0; var f := 0
	while f + L + hi < n:
		var e := 0.00001
		for i in L: e += v[f + i] * v[f + i]
		var best := 0.0; var fell := false
		for k in range(1, hi):
			var c := 0.0; var e2 := 0.00001
			for i in range(0, L, 2): c += v[f + i] * v[f + i + k]; e2 += v[f + i + k] * v[f + i + k]
			c = c * 2.0 / sqrt(e * e2 * 2.0)
			if c < 0.2: fell = true
			if fell and k >= lo: best = maxf(best, c)
		tot += e; ton += e * clampf((best - 0.5) * 2.0, 0.0, 1.0); f += L
	return ton / maxf(tot, 0.0001)
