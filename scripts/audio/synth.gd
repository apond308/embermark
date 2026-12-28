extends RefCounted
## Small offline synthesiser. Every function adds one layer into a mono float buffer; finish() turns it into a stream.
## Pure static functions on local data, safe to call from worker threads.

static func buffer(sec: float, sr: int) -> PackedFloat32Array:
	var b := PackedFloat32Array(); b.resize(int(sec * sr)); return b

## Filtered noise. mode 0 low, 1 band, 2 high. Cutoff glides f0 -> f1 over the layer; level falls to -60 dB after `decay` seconds.
static func noise(b: PackedFloat32Array, sr: int, t0: float, dur: float, gain: float, decay: float, f0: float, f1: float, res := 0.7, mode := 1, attack := 0.001, seed_ := 1) -> void:
	var i0 := int(t0 * sr); var n := mini(int(dur * sr), b.size() - i0); var x := seed_ * 7919 + 13; var lo := 0.0; var bd := 0.0
	var k := exp(-6.9 / maxf(decay * sr, 1.0)); var env := gain; var at := maxf(attack * sr, 1.0); var f := 2.0 * sin(PI * minf(f0, sr * 0.16) / sr); var fe := 2.0 * sin(PI * minf(f1, sr * 0.16) / sr); var df := (fe - f) / maxf(n, 1.0); var fm := maxf(f, fe); var q := minf(1.0 / maxf(res, 0.3), (4.0 - fm * fm) / (2.0 * fm) * 0.9) # the limit keeps the filter stable
	for i in n:
		x = (x * 1103515245 + 12345) & 0x7fffffff
		var s := float(x >> 8) * 2.384e-7 - 1.0
		lo += f * bd; var hi := s - lo - q * bd; bd += f * hi; f += df
		var v := lo if mode == 0 else (bd if mode == 1 else hi)
		b[i0 + i] += v * env * (i / at if i < at else 1.0); env *= k

## Pitched layer. shape 0 sine, 1 rounded square, 2 soft saw. fm adds inharmonic bite.
static func tone(b: PackedFloat32Array, sr: int, t0: float, dur: float, gain: float, decay: float, f0: float, f1: float, glide := 0.05, shape := 0, attack := 0.001, fm_ratio := 0.0, fm := 0.0) -> void:
	var i0 := int(t0 * sr); var n := mini(int(dur * sr), b.size() - i0); var k := exp(-6.9 / maxf(decay * sr, 1.0)); var env := gain; var at := maxf(attack * sr, 1.0)
	var g := exp(-1.0 / maxf(glide * sr, 1.0)); var f := f0 - f1; var ph := 0.0; var w := TAU / sr; var mp := 0.0
	for i in n:
		f *= g; var hz := f1 + f; ph += hz * w; var p := ph
		if fm > 0.0: mp += hz * fm_ratio * w; p += sin(mp) * fm * env / gain
		var v := sin(p)
		if shape == 1: v = clampf(v * 3.0, -1.0, 1.0) * 0.7
		elif shape == 2: v = v * 0.6 + sin(p * 2.0) * 0.3 + sin(p * 3.0) * 0.18
		b[i0 + i] += v * env * (i / at if i < at else 1.0); env *= k

## Struck body: a bank of ringing resonators. parts = [[hz, decay seconds, gain], ...]
static func modal(b: PackedFloat32Array, sr: int, t0: float, parts: Array, gain := 1.0) -> void:
	var i0 := int(t0 * sr)
	for p in parts:
		if p[0] > sr * 0.45: continue
		var w: float = TAU * p[0] / sr; var r := exp(-6.9 / (p[1] * sr)); var a := 2.0 * cos(w) * r; var c := -r * r; var y1: float = sin(w) * p[2] * gain; var y2 := 0.0; var n := mini(int(p[1] * 1.1 * sr), b.size() - i0)
		for i in range(1, n):
			b[i0 + i] += y1; var y := a * y1 + c * y2; y2 = y1; y1 = y

## Random dry cracks, for crackle, gravel, debris. density per second falling to zero over dur. Bursts of noise, never pitched
## (pitched grains sound like bubbles); ping = true rings each grain, for glass only.
static func grains(b: PackedFloat32Array, sr: int, t0: float, dur: float, density: float, gain: float, f_lo: float, f_hi: float, dec: float, seed_ := 1, ping := false) -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = seed_; var t := 0.0
	while t < dur:
		var fade := 1.0 - t / dur; t += -log(maxf(rng.randf(), 0.001)) / maxf(density * (0.25 + fade * 0.75), 1.0)
		if t >= dur: break
		var hz := rng.randf_range(f_lo, f_hi); var len := dec * rng.randf_range(0.5, 1.4); var g := rng.randf_range(0.3, 1.0) * gain * (0.3 + 0.7 * fade)
		if ping: modal(b, sr, t0 + t, [[hz, len, 1.0]], g)
		else: noise(b, sr, t0 + t, len, g * 1.8, len, maxf(hz, 900.0) * 1.5, maxf(hz, 900.0), 0.5, 1, 0.0004, rng.randi() % 9000)

static func echo(b: PackedFloat32Array, sr: int, delay: float, fb: float, damp := 0.5) -> void:
	var d := int(delay * sr); var lp := 0.0
	for i in range(d, b.size()): lp += (b[i - d] - lp) * (1.0 - damp); b[i] += lp * fb

static func finish(b: PackedFloat32Array, sr: int, peak := 0.9, drive := 1.0, loop := false) -> AudioStreamWAV:
	var n := b.size(); var mx := 0.0001
	if drive != 1.0:
		for i in n: b[i] = tanh(b[i] * drive)
	for v in b: mx = maxf(mx, absf(v))
	var g := peak / mx * 32767.0; var fade := mini(int(0.012 * sr), n); var out := PackedByteArray(); out.resize(n * 2)
	if loop: # cross-fade the end into the start so the seam cannot click
		var x := mini(int(0.25 * sr), n / 3); n -= x; out.resize(n * 2)
		for i in x: var t := float(i) / x; b[i] = b[i] * sqrt(t) + b[n + i] * sqrt(1.0 - t)
	for i in n: out.encode_s16(i * 2, int(b[i] * g * (1.0 if loop or i < n - fade else float(n - i) / fade)))
	var w := AudioStreamWAV.new(); w.format = AudioStreamWAV.FORMAT_16_BITS; w.mix_rate = sr; w.data = out
	if loop: w.loop_mode = AudioStreamWAV.LOOP_FORWARD; w.loop_begin = 0; w.loop_end = n
	return w
