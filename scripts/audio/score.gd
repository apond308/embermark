extends RefCounted
## Composes and mixes one phrase of music. Static and free of node access, so music.gd can run it on a worker thread.
const S := preload("res://scripts/audio/synth.gd")
const SR := 22050
## scale in semitones, beats per bar, bpm, root (midi)
const FAMILY := {
	"": {"scale": [0, 2, 3, 7, 8], "beats": 4, "bpm": 58, "root": 38, "lead": "bow", "pad": "bellows", "bass": "low", "drum": "skin"},
	"concord": {"scale": [0, 2, 3, 5, 7, 9, 10], "beats": 4, "bpm": 82, "root": 40, "lead": "horn", "pad": "reed", "bass": "low", "drum": "skin"},
	"syndicate": {"scale": [0, 1, 3, 5, 7, 8, 10], "beats": 4, "bpm": 96, "root": 36, "lead": "horn", "pad": "bellows", "bass": "grind", "drum": "anvil"},
	"choir": {"scale": [0, 2, 4, 6, 7, 9, 11], "beats": 5, "bpm": 76, "root": 41, "lead": "bow", "pad": "breath", "bass": "low", "drum": "stone"},
	"tidebound": {"scale": [0, 2, 3, 5, 7, 8, 10], "beats": 6, "bpm": 108, "root": 38, "lead": "bow", "pad": "reed", "bass": "low", "drum": "hull"},
	"mycel": {"scale": [0, 2, 4, 7, 9], "beats": 6, "bpm": 84, "root": 41, "lead": "bow", "pad": "breath", "bass": "low", "drum": "skin"},
	"kiln": {"scale": [0, 1, 4, 5, 7, 8, 11], "beats": 4, "bpm": 88, "root": 35, "lead": "drone", "pad": "bellows", "bass": "grind", "drum": "stone"},
	"aumer": {"scale": [0, 2, 4, 5, 7, 9, 10], "beats": 6, "bpm": 132, "root": 43, "lead": "bow", "pad": "reed", "bass": "low", "drum": "skin"},
	"tarrow": {"scale": [0, 3, 5, 7, 10], "beats": 4, "bpm": 116, "root": 38, "lead": "horn", "pad": "bellows", "bass": "low", "drum": "skin"},
	"nhar": {"scale": [0, 1, 3, 6, 7, 10], "beats": 5, "bpm": 70, "root": 37, "lead": "drone", "pad": "breath", "bass": "low", "drum": "stone"},
	"curate": {"scale": [0, 2, 4, 6, 8, 10], "beats": 4, "bpm": 120, "root": 40, "lead": "horn", "pad": "reed", "bass": "low", "drum": "hull"},
	"thulen": {"scale": [0, 2, 3, 5, 7, 8, 10], "beats": 4, "bpm": 72, "root": 33, "lead": "horn", "pad": "bellows", "bass": "low", "drum": "anvil"},
	"vask": {"scale": [0, 1, 4, 5, 7, 8, 10], "beats": 4, "bpm": 126, "root": 36, "lead": "horn", "pad": "breath", "bass": "grind", "drum": "anvil"}}
const BARS := 8
const TAIL := 2.5

# ---- composing (worker thread; local data only) ----
static func _hz(m: float) -> float: return 440.0 * pow(2.0, (m - 69.0) / 12.0)

## One instrument note, mono.
static func note(inst: String, midi: int, sec: float) -> PackedFloat32Array:
	var f := _hz(midi); var b: PackedFloat32Array; var sd := midi * 7
	match inst:
		"horn", "bow", "drone": return _lead(inst, f, sec)
		"reed", "bellows", "breath": return _pad(inst, f, sec, sd)
		"low": b = S.buffer(minf(sec, 1.6), SR); S.tone(b, SR, 0, sec, 0.8, sec * 1.2, f, f, 0.05, 2, 0.02); S.tone(b, SR, 0, sec, 0.5, sec, f * 0.5, f * 0.5, 0.05, 0, 0.02)
		"grind": b = S.buffer(minf(sec, 1.2), SR); S.tone(b, SR, 0, sec, 0.8, sec, f, f, 0.05, 1, 0.006, 1.005, 0.5); S.tone(b, SR, 0, sec, 0.35, sec * 0.6, f * 2, f * 2, 0.05, 2, 0.006)
		"skin": b = S.buffer(0.5, SR); S.tone(b, SR, 0, 0.45, 1.0, 0.36, 128, 56, 0.035); S.noise(b, SR, 0, 0.1, 0.35, 0.06, 900, 300, 0.7, 0, 0.001, sd)
		"anvil": b = S.buffer(0.6, SR); S.tone(b, SR, 0, 0.3, 1.0, 0.22, 110, 46, 0.03); S.noise(b, SR, 0, 0.12, 0.7, 0.07, 1700, 900, 0.6, 1, 0.0006, sd)
		"stone": b = S.buffer(0.45, SR); S.tone(b, SR, 0, 0.3, 0.9, 0.24, 98, 60, 0.03); S.noise(b, SR, 0, 0.1, 0.8, 0.06, 1200, 600, 0.6, 1, 0.0006, sd)
		"hull": b = S.buffer(0.9, SR); S.tone(b, SR, 0, 0.5, 1.0, 0.4, 92, 43, 0.05); S.noise(b, SR, 0, 0.2, 0.6, 0.12, 700, 250, 0.6, 0, 0.001, sd)
		"tick": b = S.buffer(0.12, SR); S.noise(b, SR, 0, 0.1, 0.5, 0.05, 3000, 2200, 1.0, 2, 0.001, sd)
	return b
## Sustained melody voices. Nothing in the score is plucked or struck at pitch: that reads as tinkling.
static func _lead(inst: String, f: float, sec: float) -> PackedFloat32Array:
	var n := int((sec + 0.35) * SR); var b := PackedFloat32Array(); b.resize(n); var a := 0.0; var c := 0.0; var lp := 0.0; var w := TAU * f / SR; var at := (0.07 if inst == "horn" else 0.16) * SR; var rel := 0.4 * SR
	var parts := 8 if inst == "horn" else (7 if inst == "bow" else 4)
	for i in n:
		var vib := 1.0 + (0.004 * sin(i * TAU * 5.1 / SR) * minf(1.0, i / (0.4 * SR)) if inst == "bow" else 0.0); a += w * vib; c += w * 1.003 * vib
		var s := 0.0; for k in range(1, parts + 1): s += (sin(a * k) + 0.6 * sin(c * k)) / k
		var e := minf(1.0, i / at) * minf(1.0, (n - i) / rel); lp += (s - lp) * (0.10 + 0.22 * e); b[i] = lp * e * 0.42
	return b
static func _pad(inst: String, f: float, sec: float, _sd: int) -> PackedFloat32Array:
	var n := int((sec + 0.9) * SR); var b := PackedFloat32Array(); b.resize(n); var w := TAU * f / SR; var at := 0.55 * SR; var rel := 0.9 * SR; var a := 0.0; var c := 0.0; var lp := 0.0
	var br := 0.35 if inst == "bellows" else (0.16 if inst == "reed" else 0.06)
	for i in n:
		a += w; c += w * 1.0045; var s := sin(a) + sin(c)
		if inst == "breath": s = s * 0.5 + sin(a * 2.0) * 0.12 * (1.0 + sin(i * 0.0011)) + sin(c * 3.0) * 0.05
		else: s = s * 0.4 + (sin(a * 2.0) + sin(c * 3.0) * 0.6 + sin(a * 4.0) * 0.35) * br * (1.0 + 0.4 * sin(i * 0.00035))
		lp += (s - lp) * 0.35; b[i] = lp * minf(1.0, i / at) * minf(1.0, (n - i) / rel) * 0.5
	return b

static func render(md: String, fa: String, sd: int, index: int, out: Dictionary) -> void:
	var F: Dictionary = FAMILY.get(fa, FAMILY[""]); var rng := RandomNumberGenerator.new(); rng.seed = sd; var once := md in ["victory", "defeat"]; var bars := 4 if once else BARS
	var bpm: float = F.bpm * {"menu": 1.0, "battle": 1.0, "tense": 1.12, "victory": 0.86, "defeat": 0.62}[md]; var beat := 60.0 / bpm; if F.beats == 6: beat *= 0.5
	var bar: float = beat * F.beats * (2.0 if F.beats == 6 and once else 1.0); var length := bar * bars; var total := int((length + TAIL) * SR); var L := PackedFloat32Array(); L.resize(total); var R := PackedFloat32Array(); R.resize(total); var notes := {}
	var sc: Array = F.scale; var ns := sc.size(); var root: int = F.root
	var deg := func(d: int) -> int: return root + sc[posmod(d, ns)] + 12 * floori(float(d) / ns)
	var ev := []; var put := func(inst: String, midi: int, t: float, sec: float, gain: float, pan: float) -> void: ev.append([inst, midi, t, sec, gain, pan])
	# harmony: a slow walk over scale steps that returns home at the end of the phrase
	var roots := [0]; var moves := [-2, 2, 3, -3, 4, 1]
	for i in range(1, bars / 2 if not once else bars): roots.append(clampi(roots[-1] + moves[rng.randi() % (6 if md == "tense" else 4)], -3, 4))
	if once: roots = [3, 1, 4, 0] if md == "victory" else [2, 1, -1, 0]
	else: roots[-1] = [0, 0, -3, 4][rng.randi() % 4]
	var per := bars / roots.size(); var hot := 0.0 if md == "menu" else (1.0 if md == "tense" else 0.72)
	for h in roots.size():
		var t: float = h * per * bar; var d: int = roots[h] ; var sec := per * bar
		put.call(F.pad, deg.call(d + ns), t, sec, 0.24, -0.35); put.call(F.pad, deg.call(d + ns + 2 * (1 if ns > 5 else 1)), t, sec, 0.17, 0.35)
		if md != "tense": put.call(F.pad, deg.call(d + ns + (4 if ns > 5 else 3)), t, sec, 0.14, 0.0)
		else: put.call(F.pad, deg.call(d + ns) + 1, t + sec * 0.5, sec * 0.5, 0.08, 0.2)
		if md == "menu" or once: put.call("low", deg.call(d), t, sec, 0.3, 0.0)
	# a motif: one rhythm and contour per phrase, answered and bent as it repeats
	var steps: int = F.beats * 2 if F.beats != 6 else 6; var st: float = bar / steps; var motif := []; var p := rng.randi_range(0, 4); var dens := {"menu": 0.3, "battle": 0.4, "tense": 0.5, "victory": 0.5, "defeat": 0.28}[md] as float
	for i in steps:
		if rng.randf() < dens + (0.3 if i == 0 else 0.0): p = clampi(p + rng.randi_range(-2, 2), -1, 8); motif.append([i, p])
	for b in bars:
		if md != "defeat" and not once and (b % 4 == 3 and rng.randf() < 0.5 or md != "menu" and index % 2 == 0 and b < 2): continue
		for q in motif:
			if b % 2 == 1 and rng.randf() < 0.3: continue
			var bend := (rng.randi_range(-1, 1) if b % 4 >= 2 else 0) + int(roots[mini(b / per, roots.size() - 1)]); put.call(F.lead, deg.call(q[1] + bend + ns), b * bar + q[0] * st + rng.randf_range(0, 0.008), clampf(st * 2.2, 0.5, 1.6), rng.randf_range(0.16, 0.25) * (1.25 if md == "menu" else 1.0), rng.randf_range(-0.5, 0.5))
	if hot > 0.0 and not once: # pulse: each metre has its own accents
		var acc: Array = {4: [0, 3, 6], 5: [0, 3, 6, 8], 6: [0, 3, 4]}[F.beats]; var fill := rng.randi_range(1, 3)
		for b in bars:
			for i in steps:
				var t: float = b * bar + i * st
				if i in acc: put.call(F.drum, 40, t, 0.5, (0.62 if i == 0 else 0.4) * hot, 0.0 if i == 0 else 0.15)
				if md == "tense" or (i + b) % 2 == 1: put.call("tick", 60, t, 0.1, 0.10 * hot * rng.randf_range(0.6, 1.0), -0.3)
				if i in acc or (md == "tense" and i % 2 == 0): put.call(F.bass, deg.call(roots[mini(b / per, roots.size() - 1)]), t, st * 1.7, 0.30 * hot, 0.0)
			if b % 4 == 3: for i in fill: put.call(F.drum, 40, (b + 1) * bar - (i + 1) * st * 0.5, 0.5, 0.3 * hot, 0.3 - i * 0.2)
	if once: for b in bars: put.call(F.drum, 40, b * bar, 0.5, 0.6, 0.0); if md == "victory": put.call(F.drum, 40, b * bar + bar * 0.5, 0.5, 0.35, 0.1)
	for e in ev: # mix; kept out of the lambda so the buffers are never copied
		var k := "%s%d_%d" % [e[0], e[1], int(e[3] * 10)]
		if not notes.has(k): notes[k] = note(e[0], e[1], e[3])
		var s: PackedFloat32Array = notes[k]; var i0 := maxi(0, int(e[2] * SR)); var gl: float = e[4] * (1.0 - maxf(e[5], 0.0)); var gr: float = e[4] * (1.0 + minf(e[5], 0.0)); var n := mini(s.size(), total - i0)
		for i in n: var v := s[i]; L[i0 + i] += v * gl; R[i0 + i] += v * gr
	# a plain stone-hall echo, crossed between the sides
	var e1 := int(0.29 * SR); var e2 := int(0.41 * SR); var l1 := 0.0; var l2 := 0.0
	for i in range(e2, total): l1 += (R[i - e1] - l1) * 0.4; l2 += (L[i - e2] - l2) * 0.4; L[i] += l1 * 0.3; R[i] += l2 * 0.3
	var pk := 0.05; for v in L: pk = maxf(pk, absf(v))
	for v in R: pk = maxf(pk, absf(v))
	var g := 0.8 / pk * 32767.0 * (0.8 if md == "menu" else 1.0); var by := PackedByteArray(); by.resize(total * 4); var fo := int(TAIL * SR * 0.8)
	for i in total: var fg := g * (1.0 if total - i > fo else float(total - i) / fo); by.encode_s16(i * 4, int(L[i] * fg)); by.encode_s16(i * 4 + 2, int(R[i] * fg))
	var ws := AudioStreamWAV.new(); ws.format = AudioStreamWAV.FORMAT_16_BITS; ws.stereo = true; ws.mix_rate = SR; ws.data = by; out.stream = ws; out.length = length
