extends "res://scripts/units/soldier_parts.gd"
## Bodies for the races that share one body plan: a frame per race, a head per race, and kit per role.
## b bulk, m skin material, d digitigrade hoof/claw feet, all other keys are rig proportions or colours.
const FRAMES := {
	"mycel": {"b": 0.94, "m": BARK, "skin": Color("cdbf9a"), "cloth": Color("6b5236"), "plate": Color("7a5a38"), "glow": Color("d6ff7a"), "foot": "root"},
	"kiln": {"b": 1.3, "m": PAINT, "skin": Color("c8733f"), "cloth": Color("5a3a2c"), "plate": Color("e0cda4"), "glow": Color("ff8a2a"), "foot": "block", "sh": Vector3(0.29, 0.33, 0), "neck": Vector3(0, 0.38, 0)},
	"aumer": {"b": 0.74, "m": CLOTH, "skin": Color("2f93a6"), "cloth": Color("f0e2c0"), "plate": Color("c9502f"), "glow": Color("ffcf4a"), "foot": "claw", "hip": 1.0, "thigh": 0.45, "shin": 0.47, "sh": Vector3(0.18, 0.31, 0), "neck": Vector3(0, 0.45, -0.02), "lean": 0.06},
	"tarrow": {"b": 1.2, "m": CLOTH, "skin": Color("8a4f2e"), "cloth": Color("3f6f78"), "plate": Color("c79a4a"), "glow": Color("ffd26a"), "foot": "hoof", "sh": Vector3(0.27, 0.34, 0), "neck": Vector3(0, 0.4, -0.06), "lean": 0.08},
	"nhar": {"b": 0.82, "m": GLOSS, "skin": Color("a99cc8"), "cloth": Color("35285e"), "plate": Color("57508a"), "glow": Color("5af5e6"), "foot": "boot", "sh": Vector3(0.2, 0.32, 0), "ua": 0.3, "fa": 0.31},
	"curate": {"b": 0.86, "m": METAL, "skin": Color("b08a45"), "cloth": Color("5e3524"), "plate": Color("3f5a48"), "glow": Color("8affb0"), "foot": "block", "sh": Vector3(0.23, 0.34, 0), "neck": Vector3(0, 0.44, 0)},
	"thulen": {"b": 1.36, "m": CLOTH, "skin": Color("e8eef2"), "cloth": Color("35506e"), "plate": Color("6fb4e0"), "glow": Color("a8e4ff"), "foot": "claw", "sh": Vector3(0.31, 0.32, 0), "neck": Vector3(0, 0.33, -0.08), "ua": 0.32, "fa": 0.31, "lean": 0.1},
	"vask": {"b": 0.95, "m": BARK, "skin": Color("3a2c30"), "cloth": Color("7a2a22"), "plate": Color("55464a"), "glow": Color("ff6a20"), "foot": "claw", "sh": Vector3(0.23, 0.33, 0), "neck": Vector3(0, 0.41, -0.05), "lean": 0.12},
	"tidebound": {"b": 0.84, "m": CLOTH, "skin": Color("54506a"), "cloth": Color("d9b98a"), "plate": Color("b8893a"), "glow": Color("ffe08a"), "foot": "boot", "hip": 0.99, "thigh": 0.46, "shin": 0.44, "sh": Vector3(0.2, 0.34, 0), "neck": Vector3(0, 0.44, 0)},
}
var f := {}; var fac := ""; var role := ""; var B := 1.0

func _shape(id: String, def: Dictionary) -> void:
	fac = def.faction; f = FRAMES[fac]; role = def.role; B = f.b
	for k in ["hip", "thigh", "shin", "sh", "neck", "lean", "ua", "fa"]: if f.has(k): rig[k] = f[k]
	if role == "breacher" or def.ability == "shield_wall": B *= 1.12
	elif role == "marksman": B *= 0.93
	if def.hero: B *= 1.14; rig.k = 1.08; rig.sh = (rig.sh as Vector3) * 1.1
	g.tint = Color.WHITE
	_limbs(); _torso(); call("_head_" + fac, def); _kit(def)
	if def.hero: _regalia(id, def)
	if fac in ["mycel", "kiln", "aumer", "tarrow", "nhar", "curate", "thulen", "vask"]: _wash()

## Weapons are washed in the race's metal colour, so shared parts still look like their own make.
func _wash() -> void: g.tint = Color.WHITE.lerp((f.plate as Color).lightened(0.2), 0.45) * 1.25
func _vary(c: Color, i: int) -> Color: return c.darkened(0.12 * (i % 3))

func _limbs() -> void:
	var ua: float = rig.ua; var fa: float = rig.fa; var th: float = rig.thigh; var sh: float = rig.shin; var skin: Color = f.skin; var cl: Color = f.cloth; var pl: Color = f.plate; var m: int = f.m
	for s: int in [-1, 1]:
		var o := _v(s, 0, 0)
		g.on(_ua(s), CLOTH if fac != "curate" else METAL); g.cyl(_v(0, 0.05, 0), _v(0, -ua, 0), 0.082 * B, 0.06 * B, cl if fac != "thulen" else skin, 8)
		g.on(_ua(s), PAINT, 0, 0.55 if s > 0 else 0.0); g.blob(_v(0.015 * s, 0.015, 0), _v(0.105, 0.095, 0.112) * B, pl, 9, 4, false, Vector3.ZERO, 0, 0.6)
		g.on(_fa(s), m); g.cyl(_v(0, 0.03, 0), _v(0, -fa * 0.5, 0), 0.06 * B, 0.066 * B, skin, 8); g.cyl(_v(0, -fa * 0.5, 0), _v(0, -fa + 0.02, 0), 0.066 * B, 0.046 * B, skin, 8)
		g.on(_fa(s), PAINT); g.box(_v(0.035 * s * B, -fa * 0.45, -0.02), _v(0.06 * B, fa * 0.55, 0.11 * B), pl)
		g.on(_fa(s), m); g.blob(_v(0, -fa, 0), _v(0.046, 0.055, 0.05) * B, skin.darkened(0.15), 7, 4)
		for k in 3: g.cyl(_v((k - 1) * 0.026 * B, -fa - 0.03, -0.015), _v((k - 1) * 0.03 * B, -fa - 0.085 * B, -0.045), 0.014 * B, 0.009 * B, skin.darkened(0.2), 5)
		g.on(_th(s), CLOTH); g.cyl(_v(0, 0.06, 0), _v(0, -th, 0), 0.112 * B, 0.074 * B, cl.darkened(0.15), 8)
		g.on(_th(s), PAINT); g.box(_v(0.06 * s * B, -th * 0.42, -0.02), _v(0.07 * B, th * 0.5, 0.15 * B), pl.darkened(0.1), _v(0, 0, 0.06 * s))
		g.on(_sh(s), m); g.cyl(_v(0, 0.02, 0), _v(0, -sh, 0), 0.074 * B, 0.044 * B if f.foot != "block" else 0.08 * B, skin, 8); g.on(_sh(s), PAINT); g.blob(_v(0, -0.01, -0.035 * B), _v(0.07, 0.085, 0.06) * B, pl, 8, 4)
		match f.foot:
			"claw":
				for k in 3: g.on(_ft(s), m); g.cyl(_v(0, -0.02, 0.01), _v((k - 1) * 0.07, -0.085, -0.14 - 0.03 * (1 - absi(k - 1))), 0.04 * B, 0.022, skin.darkened(0.1), 6); g.on(_ft(s), BARK); g.cyl(_v((k - 1) * 0.07, -0.08, -0.14 - 0.03 * (1 - absi(k - 1))), _v((k - 1) * 0.08, -0.098, -0.2 - 0.03 * (1 - absi(k - 1))), 0.02, 0.003, Color("2a2622"), 5)
				g.on(_ft(s), m); g.cyl(_v(0, -0.03, 0.02), _v(0, -0.09, 0.1), 0.03, 0.016, skin.darkened(0.15), 5)
			"hoof":
				g.on(_ft(s), CLOTH); g.cyl(_v(0, 0.06, 0), _v(0, -0.04, -0.02), 0.06 * B, 0.09 * B, skin.lightened(0.12), 8)
				for k: int in [-1, 1]: g.on(_ft(s), BARK); g.box(_v(0.035 * k, -0.065, -0.05), _v(0.062, 0.075, 0.18), Color("2c241e"), Vector3.ZERO, Vector2(0.85, 0.7))
			"root":
				for k in 5: var a := PI + (k - 2) * 0.75; g.on(_ft(s), BARK); g.cyl(_v(0, 0.0, 0), _v(sin(a) * 0.11, -0.09, cos(a) * 0.16), 0.045, 0.014, _vary(skin.darkened(0.25), k), 5)
			"block": g.on(_ft(s), m); g.box(_v(0, -0.05, -0.05), _v(0.17 * B, 0.1, 0.27 * B), skin.darkened(0.1), Vector3.ZERO, Vector2(0.8, 0.75)); g.on(_ft(s), METAL); g.box(_v(0, -0.088, -0.05), _v(0.18 * B, 0.025, 0.28 * B), SOOT)
			_: g.on(_ft(s), CLOTH); g.box(_v(0, -0.045, -0.055), _v(0.105, 0.1, 0.26), cl.darkened(0.45), Vector3.ZERO, Vector2(0.85, 0.7)); g.box(_v(0, -0.09, -0.055), _v(0.12, 0.022, 0.28), SOOT)
		# race detail on the limbs
		match fac:
			"thulen", "tarrow":
				for k in 5: g.on(_fa(s), LEAF); var a := TAU * k / 5.0; g.leaf(_v(cos(a) * 0.05, -0.02, sin(a) * 0.05) * B, _v(cos(a) * 0.1, -0.2, sin(a) * 0.1) * B, 0.07, _vary(skin, k), _v(cos(a), 0, sin(a)))
				for k in 5: g.on(_sh(s), LEAF); var a := TAU * k / 5.0; g.leaf(_v(cos(a) * 0.05, -sh * 0.45, sin(a) * 0.05) * B, _v(cos(a) * 0.1 * B, -sh * 0.98, sin(a) * 0.1 * B), 0.08, _vary(skin, k), _v(cos(a), 0, sin(a)))
			"aumer":
				for k in 5: g.on(_fa(s), LEAF); g.leaf(_v(0.03 * s, -0.02 - k * 0.05, 0.03), _v(0.1 * s, -0.16 - k * 0.05, 0.2 - k * 0.015), 0.065, [skin, Color("ffcf4a"), Color("c9502f")][k % 3], _v(s, 0, 0))
			"nhar":
				for k in 4: g.on(_fa(s), GLOSS, 2.0); g.blob(_v(0.052 * s, -0.05 - k * 0.055, -0.02), Vector3.ONE * 0.011, f.glow, 6, 3)
			"vask":
				for k in 3: g.on(_fa(s), BARK); g.cyl(_v(0, -0.03 - k * 0.075, 0.04), _v(0, 0.0 - k * 0.07, 0.13), 0.022, 0.003, skin.lightened(0.15), 4, true)
				g.on(_ua(s), GLOSS, 2.4); g.box(_v(0.06 * s * B, -ua * 0.62, -0.03), _v(0.008, 0.1, 0.014), f.glow, _v(0.4, 0, 0.2 * s))
			"kiln": g.on(_fa(s), GLOSS, 1.8); g.ring(_v(0, -fa * 0.1, 0), Vector3.UP, 0.062 * B, 0.008, f.glow, 10, 3)
			"curate": g.on(_ua(s), METAL); g.blob(_v(0, -ua, 0), Vector3.ONE * 0.058, BRASS, 8, 5)
			"mycel":
				for k in 3: g.on(_ua(s), LEAF); g.blob(_v(0.075 * s, -0.06 - 0.05 * k, 0.02 * (k - 1)), _v(0.045, 0.014, 0.045), Color("b86a3a").lightened(0.1 * k), 7, 3)

func _torso() -> void:
	var skin: Color = f.skin; var cl: Color = f.cloth; var pl: Color = f.plate; var m: int = f.m
	g.on(HIPS, CLOTH); g.cyl(_v(0, -0.12, 0), _v(0, 0.17, 0), 0.155 * B, 0.142 * B, cl.darkened(0.2), 9, false, 0.82); g.ring(_v(0, 0.08, 0), Vector3.UP, 0.15 * B, 0.024, SOOT, 12, 4)
	g.on(CHEST, m); g.cyl(_v(0, -0.02, 0), _v(0, 0.26, 0), 0.14 * B, 0.185 * B, skin, 10, false, 0.78); g.cyl(_v(0, 0.26, 0), _v(0, 0.41, 0), 0.185 * B, 0.075 * B, skin, 10, false, 0.78)
	g.on(CHEST, PAINT); g.box(_v(0, 0.2, -0.125 * B), _v(0.27 * B, 0.27, 0.07), pl, _v(-0.08, 0, 0), Vector2(1.12, 0.8)); g.box(_v(0, 0.2, 0.12 * B), _v(0.28 * B, 0.3, 0.06), pl.darkened(0.15))
	g.on(CHEST, PAINT, 0, 1.0); g.box(_v(0.075 * B, 0.27, -0.168 * B), _v(0.07, 0.05, 0.012), pl, _v(-0.08, 0, 0))      # team mark
	for s: int in [-1, 1]: g.on(CHEST, CLOTH); g.box(_v(0.1 * s * B, 0.37, 0), _v(0.05, 0.035, 0.26 * B), cl.darkened(0.3))
	match fac:
		"kiln": # furnace door in the belly
			g.on(CHEST, METAL); g.ring(_v(0, 0.08, -0.15 * B), Vector3.BACK, 0.072, 0.017, SOOT, 12, 4); g.on(CHEST, GLOSS, 3.0); g.cyl(_v(0, 0.08, -0.12 * B), _v(0, 0.08, -0.152 * B), 0.062, 0.062, f.glow, 10)
			for k in 3: g.on(CHEST, METAL); g.box(_v((k - 1) * 0.035, 0.08, -0.158 * B), _v(0.01, 0.12, 0.01), SOOT)
		"curate": # card drawers
			for i in 6: g.on(CHEST, BARK); var p := _v((i % 2 - 0.5) * 0.115, 0.1 + (i / 2) * 0.085, -0.166 * B); g.box(p, _v(0.1, 0.07, 0.02), f.cloth.lightened(0.1)); g.on(CHEST, METAL); g.blob(p + _v(0, 0, -0.016), Vector3.ONE * 0.011, BRASS, 6, 3)
		"thulen", "tarrow":
			for k in 11: g.on(CHEST, LEAF); var a := TAU * k / 11.0; g.leaf(_v(sin(a) * 0.1, 0.41, cos(a) * 0.08) * B, _v(sin(a) * 0.25 * B, 0.2 + 0.03 * (k % 2), cos(a) * 0.21 * B), 0.13, _vary(skin.lightened(0.06), k), _v(sin(a), 0.4, cos(a)))
		"vask":
			for k in 5: g.on(CHEST, BARK); g.cyl(_v(0, 0.38 - k * 0.085, 0.12), _v(0, 0.43 - k * 0.085, 0.25 - 0.02 * k), 0.035, 0.003, skin.lightened(0.18), 4, true)
			for s: int in [-1, 1]: g.on(CHEST, GLOSS, 2.6); g.box(_v(0.14 * s * B, 0.1, -0.09 * B), _v(0.012, 0.14, 0.012), f.glow, _v(0.2, 0, 0.35 * s))
			rig.aux[A2] = {"parent": HIPS, "at": _v(0, 0.02, 0.1), "anim": "tail"}
			g.on(A2, BARK); g.tube([_v(0, 0, 0), _v(0, -0.12, 0.17), _v(0, -0.32, 0.32), _v(0, -0.48, 0.52), _v(0, -0.5, 0.78)], 0.08, 0.012, skin, 7)
			for k in 4: g.on(A2, GLOSS, 2.2); g.blob(_v(0, -0.06 - 0.1 * k, 0.16 + 0.12 * k), Vector3.ONE * (0.022 - 0.003 * k), f.glow, 6, 3)
		"aumer":
			for k in 9: g.on(HIPS, LEAF); g.leaf(_v((k - 4) * 0.022, 0.05, 0.1), _v((k - 4) * 0.06, -0.36 - 0.05 * (4 - absi(k - 4)), 0.32), 0.075, [skin, Color("c9502f"), Color("ffcf4a")][k % 3], Vector3.UP)
			for k in 9: g.on(CHEST, LEAF); var a := TAU * k / 9.0; g.leaf(_v(sin(a) * 0.06, 0.45, cos(a) * 0.05), _v(sin(a) * 0.17, 0.27, cos(a) * 0.15), 0.085, _vary(Color("f0e2c0"), k), _v(sin(a), 0.4, cos(a)))
		"mycel":
			for k in 8: g.on(HIPS, LEAF); var a := TAU * k / 8.0; g.leaf(_v(sin(a) * 0.14, 0.08, cos(a) * 0.12), _v(sin(a) * 0.21, -0.27 - 0.04 * (k % 2), cos(a) * 0.19), 0.12, [Color("5f8f3a"), Color("7aa84a"), Color("4a6f30")][k % 3], _v(sin(a), 0, cos(a)))
		"nhar":
			for k in 5: g.on(CHEST, GLOSS, 2.0); g.blob(_v(0, 0.02 + k * 0.03, -0.128 * B), Vector3.ONE * 0.01, f.glow, 6, 3)
			g.on(HIPS, CLOTH); g.drape([[0.1, 0.1, -0.13], [-0.25, 0.12, -0.17], [-0.5, 0.1, -0.18]], cl.lightened(0.1), cl.darkened(0.3), -0.15)
		"tidebound": # patched travelling cloak
			rig.aux[A2] = {"parent": CHEST, "at": _v(0, 0.38, 0.1), "anim": "cape"}
			g.on(A2, CLOTH); g.drape([[0, 0.17, 0], [-0.3, 0.23, 0.05], [-0.6, 0.27, 0.09], [-0.95, 0.3, 0.12]], Color("8a3f4a"), Color("4a2436"))
			for k in 5: g.on(A2, LEAF); var y := -0.16 - 0.15 * k; g.leaf(_v(0.16 * (1 if k % 2 else -1), y, 0.07 + 0.02 * k), _v(0.13 * (1 if k % 2 else -1), y - 0.17, 0.09 + 0.02 * k), 0.14, [Color("3f7f8a"), Color("d99a3a"), Color("d9b98a")][k % 3], Vector3.BACK, 0.5, 0.02)

func _eyes(xs: Array, y: float, z: float, r: float, col: Color, em := 1.6) -> void:
	for x: float in xs: g.on(HEAD, GLOSS, em); g.blob(_v(x, y, z), _v(r, r, r * 0.7), col, 7, 4)

func _head_mycel(d: Dictionary) -> void:
	var i := ["assault", "breacher", "marksman", "support", "special", "hero"].find(role); var r: float = [0.25, 0.31, 0.19, 0.27, 0.22, 0.36][i]; var h: float = [0.15, 0.1, 0.27, 0.13, 0.2, 0.2][i]
	var cap: Color = [Color("b0482c"), Color("7a4a34"), Color("5a6a44"), Color("d8a040"), Color("8a5aa0"), Color("c85a30")][i]
	g.on(HEAD, BARK); g.cyl(_v(0, -0.04, 0), _v(0, 0.17, 0), 0.085, 0.1, f.skin, 9); _eyes([-0.042, 0.042], 0.085, -0.09, 0.02, Color("14180e"), 0.0); _eyes([-0.042, 0.042], 0.09, -0.104, 0.007, f.glow, 2.4)
	g.on(HEAD, GLOSS, 1.1); g.cyl(_v(0, 0.13, 0), _v(0, 0.19, 0), 0.08, r * 0.94, f.glow.darkened(0.35), 14, false, 1.0, false)
	g.on(HEAD, LEAF); g.blob(_v(0, 0.185, 0), _v(r, h, r), cap, 14, 5, false, Vector3.ZERO, 0, 0.55)
	for k in 7: var a := k * 2.4; var q := 0.25 + 0.09 * k; g.on(HEAD, LEAF); g.blob(_v(sin(a) * r * q, 0.185 + h * sqrt(1.0 - q * q) * 0.97, cos(a) * r * q), _v(0.03, 0.013, 0.03), Color("efe2b8"), 7, 3)
	if d.hero: for k in 5: g.on(HEAD, LEAF); var a := TAU * k / 5.0; g.blob(_v(sin(a) * 0.2, 0.31, cos(a) * 0.2), _v(0.075, 0.05, 0.075), cap.lightened(0.15), 8, 4, false, Vector3.ZERO, 0, 0.55)

func _head_kiln(_d: Dictionary) -> void:
	var tall := 0.05 if role in ["marksman", "hero"] else 0.0
	g.on(HEAD, PAINT); g.cyl(_v(0, -0.05, 0), _v(0, 0.1, 0), 0.1, 0.165, f.skin, 12); g.cyl(_v(0, 0.1, 0), _v(0, 0.21 + tall, 0), 0.165, 0.105, f.skin.lightened(0.05), 12); g.ring(_v(0, 0.215 + tall, 0), Vector3.UP, 0.105, 0.02, f.plate, 12, 4)
	g.on(HEAD, PAINT); g.ring(_v(0, 0.1, 0), Vector3.UP, 0.163, 0.013, f.plate, 14, 4); g.on(HEAD, GLOSS, 3.0); g.box(_v(0, 0.045, -0.128), _v(0.15, 0.024, 0.03), f.glow); g.on(HEAD, GLOSS, 2.2); g.cyl(_v(0, 0.19 + tall, 0), _v(0, 0.2 + tall, 0), 0.095, 0.095, f.glow, 12)
	for k in 8: var a := TAU * k / 8.0; g.on(HEAD, PAINT); g.box(_v(sin(a) * 0.145, 0.15, cos(a) * 0.145), _v(0.035, 0.035, 0.012), Color("2f6f9c"), _v(0, a, PI / 4))
	for s: int in [-1, 1]: g.on(HEAD, PAINT); g.ring(_v(0.17 * s, 0.09, 0), Vector3.BACK, 0.045, 0.014, f.skin.darkened(0.15), 9, 4)

func _head_aumer(d: Dictionary) -> void:
	g.on(HEAD, CLOTH); g.cyl(_v(0, -0.06, 0.01), _v(0, 0.08, 0), 0.05, 0.07, f.skin, 8); g.blob(_v(0, 0.13, 0), _v(0.095, 0.1, 0.11), f.skin, 10, 6); g.blob(_v(0, 0.11, -0.045), _v(0.078, 0.07, 0.07), Color("f0e2c0"), 9, 5)
	g.on(HEAD, BARK); g.cyl(_v(0, 0.125, -0.09), _v(0, 0.095, -0.25), 0.038, 0.004, Color("e8a02c"), 6, true); g.cyl(_v(0, 0.095, -0.09), _v(0, 0.083, -0.19), 0.025, 0.004, Color("b87a20"), 5, true)
	_eyes([-0.066, 0.066], 0.155, -0.07, 0.028, Color("ffcf4a"), 0.5); _eyes([-0.074, 0.074], 0.157, -0.088, 0.013, Color("10100c"), 0.0)
	var n := 5 if not d.hero else 9
	for k in n: g.on(HEAD, LEAF); var t := (k - (n - 1) / 2.0) / n; g.leaf(_v(t * 0.12, 0.19, 0.02), _v(t * 0.42, 0.42 - absf(t) * 0.25 + (0.06 if d.hero else 0.0), 0.16), 0.06, [Color("c9502f"), Color("ffcf4a"), f.skin][k % 3], Vector3.BACK, 0.5, 0.05)
	if role == "marksman": g.on(HEAD, METAL); g.cyl(_v(0.07, 0.155, -0.07), _v(0.075, 0.155, -0.15), 0.03, 0.036, BRASS, 9)
	elif role in ["breacher", "special"]: g.on(HEAD, CLOTH); g.ring(_v(0, 0.19, -0.01), _v(0, 1, 0.2), 0.093, 0.016, SOOT, 12, 4)

func _head_tarrow(d: Dictionary) -> void:
	var big := 1.35 if d.hero else (1.15 if role in ["breacher", "special"] else 0.9)
	g.on(HEAD, CLOTH); g.blob(_v(0, 0.12, 0.01), _v(0.115, 0.12, 0.13), f.skin, 10, 6); g.cyl(_v(0, 0.1, -0.06), _v(0, 0.045, -0.235), 0.088, 0.062, f.skin.lightened(0.08), 9); g.blob(_v(0, 0.045, -0.235), _v(0.064, 0.055, 0.04), Color("4a2e22"), 8, 5)
	_eyes([-0.088, 0.088], 0.14, -0.085, 0.018, Color("ffd26a"), 0.9)
	for s: int in [-1, 1]:
		g.on(HEAD, BARK); g.tube([_v(0.08 * s, 0.2, 0.0), _v(0.2 * s, 0.23, 0.02) * big, _v(0.27 * s, 0.17, -0.06) * big, _v(0.27 * s, 0.2, -0.2) * big, _v(0.23 * s, 0.29, -0.27) * big], 0.042, 0.006, Color("d9c8a0"), 7)
		g.on(HEAD, METAL); g.ring(_v(0.2 * s, 0.23, 0.02) * big, _v(s, -0.3, -0.4), 0.036, 0.01, BRASS, 9, 3)
		g.on(HEAD, LEAF); g.leaf(_v(0.1 * s, 0.14, 0.02), _v(0.23 * s, 0.07, 0.05), 0.07, f.skin.darkened(0.1), Vector3.BACK)
	for k in 11: g.on(HEAD, LEAF); g.leaf(_v((k % 3 - 1) * 0.05, 0.23 - 0.018 * k, -0.03 + 0.017 * k), _v((k % 3 - 1) * 0.11, 0.13 - 0.03 * k, 0.17 + 0.006 * k), 0.09, _vary(Color("5a2f1c"), k), _v(0, 0.5, 1))

func _head_nhar(d: Dictionary) -> void:
	var ear := 1.3 if role in ["marksman", "hero"] else 1.0
	g.on(HEAD, GLOSS); g.blob(_v(0, 0.13, 0), _v(0.1, 0.135, 0.125), f.skin, 12, 8); g.cyl(_v(0, 0.09, -0.09), _v(0, 0.05, -0.15), 0.05, 0.03, f.skin.lightened(0.06), 8)
	for s: int in [-1, 1]:
		g.on(HEAD, LEAF); g.leaf(_v(0.085 * s, 0.1, 0.02), _v(0.3 * s * ear, 0.33 * ear, 0.09), 0.2 * ear, f.skin.darkened(0.08), _v(0.2 * s, 0, -1), 0.45, 0.3); g.on(HEAD, LEAF, 0.7); g.leaf(_v(0.1 * s, 0.12, 0.005), _v(0.26 * s * ear, 0.29 * ear, 0.07), 0.11 * ear, Color("c86aa8"), _v(0.2 * s, 0, -1), 0.45, 0.3)
		for k in 4: g.on(HEAD, GLOSS, 2.4); g.blob(_v((0.022 + 0.017 * k) * s, 0.2 - 0.022 * k, -0.112 + 0.007 * k * k), Vector3.ONE * (0.013 - 0.0015 * k), f.glow, 6, 3)
	if role == "breacher" or d.hero: g.on(HEAD, METAL); g.ring(_v(0, 0.19, 0.0), _v(0, 1, 0.15), 0.115, 0.017, BRASS, 14, 4)
	if role == "support": g.on(HEAD, METAL); g.tube([_v(0, 0.26, 0.03), _v(0, 0.4, -0.02), _v(0, 0.4, -0.15)], 0.01, 0.008, BRASS, 5); g.on(HEAD, GLOSS, 2.8); g.blob(_v(0, 0.36, -0.16), Vector3.ONE * 0.034, f.glow, 8, 5)

func _head_curate(d: Dictionary) -> void:
	g.on(HEAD, METAL); g.cyl(_v(0, -0.07, 0), _v(0, 0.02, 0), 0.03, 0.03, SOOT, 8); g.on(HEAD, BARK); g.box(_v(0, 0.13, 0), _v(0.24, 0.21, 0.2), f.cloth.lightened(0.08)); g.on(HEAD, METAL)
	for y: float in [0.02, 0.24]: g.box(_v(0, y, 0), _v(0.265, 0.025, 0.225), BRASS)
	var lens: Array = {"assault": [[0, 0.14, 0.06]], "breacher": [[-0.06, 0.14, 0.04], [0.06, 0.14, 0.04]], "marksman": [[-0.04, 0.14, 0.066], [0.075, 0.19, 0.024]], "support": [[0, 0.17, 0.038], [-0.065, 0.09, 0.024], [0.065, 0.09, 0.024]], "special": [[0, 0.13, 0.075]], "hero": [[0, 0.14, 0.07], [-0.09, 0.2, 0.02], [0.09, 0.2, 0.02]]}[role]
	for l: Array in lens: g.on(HEAD, METAL); g.ring(_v(l[0], l[1], -0.105), Vector3.BACK, l[2], l[2] * 0.25, BRASS, 12, 4); g.on(HEAD, GLOSS, 2.0); g.cyl(_v(l[0], l[1], -0.09), _v(l[0], l[1], -0.112), l[2] * 0.9, l[2] * 0.7, f.glow, 12)
	for k in 3 if not d.hero else 6: g.on(HEAD, CLOTH); g.box(_v(-0.075 + 0.05 * (k % 4), 0.285 + 0.035 * (k / 4), 0.01), _v(0.036, 0.075, 0.13), [Color("8a2f2a"), Color("2f5f7a"), Color("3f7a4a")][k % 3], _v(0, 0, 0.05 * (k % 2)))
	for s: int in [-1, 1]: g.on(HEAD, METAL); g.cyl(_v(0.12 * s, 0.13, 0), _v(0.155 * s, 0.13, 0), 0.04, 0.03, BRASS, 8)

func _head_thulen(d: Dictionary) -> void:
	g.on(HEAD, CLOTH); g.blob(_v(0, 0.12, 0), _v(0.145, 0.14, 0.135), f.skin, 11, 7); g.on(HEAD, GLOSS); g.blob(_v(0, 0.1, -0.07), _v(0.1, 0.095, 0.075), Color("6f93b0"), 9, 6)
	_eyes([-0.035, 0.035], 0.135, -0.137, 0.014, Color("ffe08a"), 1.8); _eyes([-0.072, 0.072], 0.165, -0.118, 0.01, Color("ffe08a"), 1.8)
	for s: int in [-1, 1]: g.on(HEAD, BARK); g.tube([_v(0.055 * s, 0.045, -0.12), _v(0.085 * s, 0.0, -0.19), _v(0.09 * s, 0.06, -0.24), _v(0.075 * s, 0.13 + (0.06 if d.hero else 0.0), -0.24)], 0.024, 0.004, Color("efe6d0"), 6)
	for k in 13: g.on(HEAD, LEAF); var a := TAU * k / 13.0; g.leaf(_v(sin(a) * 0.1, 0.21, cos(a) * 0.09), _v(sin(a) * 0.22, 0.02 if cos(a) > -0.6 else 0.17, cos(a) * 0.19 + 0.02), 0.09, _vary(f.skin, k), _v(sin(a), 0.4, cos(a)))
	if role in ["assault", "breacher"] or d.hero: g.on(HEAD, METAL); g.ring(_v(0, 0.215, 0), _v(0, 1, 0.1), 0.13, 0.024, f.plate, 12, 4)

func _head_vask(d: Dictionary) -> void:
	g.on(HEAD, BARK); g.blob(_v(0, 0.12, 0.02), _v(0.09, 0.09, 0.13), f.skin, 9, 6); g.box(_v(0, 0.115, -0.15), _v(0.115, 0.06, 0.22), f.skin.lightened(0.08), _v(0.1, 0, 0), Vector2(0.75, 0.9)); g.box(_v(0, 0.055, -0.13), _v(0.1, 0.035, 0.2), f.skin.darkened(0.1), _v(-0.06, 0, 0))
	g.on(HEAD, GLOSS, 2.6); g.box(_v(0, 0.08, -0.15), _v(0.104, 0.012, 0.19), f.glow); _eyes([-0.066, 0.066], 0.16, -0.075, 0.018, Color("ffd040"), 2.4)
	var n := 5 if not d.hero else 9; var c: Color = f.cloth.lightened(0.1) if role != "marksman" else f.skin
	for k in n: g.on(HEAD, BARK); var t := (k - (n - 1) / 2.0) / n; g.cyl(_v(t * 0.16, 0.17, 0.06), _v(t * 0.42, 0.33 - absf(t) * 0.2 + (0.07 if d.hero else 0.0), 0.2), 0.026, 0.003, c, 4, true)
	for s: int in [-1, 1]: g.on(HEAD, BARK); g.box(_v(0.065 * s, 0.187, -0.07), _v(0.045, 0.02, 0.1), f.skin.lightened(0.2), _v(0.25, 0, -0.25 * s))

func _head_tidebound(d: Dictionary) -> void:
	g.on(HEAD, CLOTH); g.blob(_v(0, 0.14, 0.01), _v(0.115, 0.165, 0.125), f.cloth, 11, 7); g.cyl(_v(0, -0.05, 0), _v(0, 0.1, 0), 0.15, 0.115, f.cloth.darkened(0.15), 10, false, 0.9); g.blob(_v(0, 0.12, -0.05), _v(0.085, 0.115, 0.082), f.skin.darkened(0.4), 9, 6)
	g.on(HEAD, METAL); g.box(_v(0, 0.125, -0.122), _v(0.135, 0.075, 0.02), BRASS, Vector3.ZERO, Vector2(0.9, 1)); g.on(HEAD, GLOSS, 1.8); g.box(_v(0, 0.128, -0.135), _v(0.11, 0.018 if role != "marksman" else 0.034, 0.012), f.glow)
	for k in 5: g.on(HEAD, CLOTH); g.box(_v(0, 0.065 - 0.022 * k, -0.115 + 0.006 * k), _v(0.125 + 0.01 * k, 0.016, 0.02), [Color("8a3f4a"), f.cloth][k % 2])
	# the lost sun: a disc and nine rays behind the head
	var R := 0.17 if not d.hero else 0.24; g.on(HEAD, METAL); g.ring(_v(0, 0.17, 0.13), Vector3.BACK, R, 0.014, f.plate, 18, 4)
	for k in 9: var a := TAU * k / 9.0; g.on(HEAD, METAL); g.box(_v(sin(a) * (R + 0.045), 0.17 + cos(a) * (R + 0.045), 0.13), _v(0.02, 0.085, 0.012), f.plate, _v(0, 0, -a), Vector2(0.3, 1))

func _kit(d: Dictionary) -> void:
	var cl: Color = f.cloth; var pl: Color = f.plate
	for s: int in [-1, 1]: g.on(HIPS, CLOTH); g.box(_v(0.15 * s * B, 0.02, -0.04), _v(0.075, 0.1, 0.11), cl.darkened(0.4))
	if d.hero: return
	match role:
		"assault":
			for k in 3: g.on(CHEST, CLOTH); g.box(_v((k - 1) * 0.085, 0.045, -0.155 * B), _v(0.068, 0.1, 0.05), cl.darkened(0.35))
			g.on(CHEST, CLOTH); g.cyl(_v(-0.17, 0.34, 0.2 * B), _v(0.17, 0.34, 0.2 * B), 0.06, 0.06, cl.darkened(0.2), 8); g.box(_v(0, 0.16, 0.2 * B), _v(0.26, 0.26, 0.12), cl.darkened(0.3))
		"breacher":
			for k in 3: g.on(CHEST, PAINT, 0, 0.8 if k == 1 else 0.0); g.cyl(_v((k - 1) * 0.15, 0.04, 0.24 * B), _v((k - 1) * 0.15, 0.42, 0.24 * B), 0.066, 0.066, pl, 9); g.on(CHEST, METAL); g.cyl(_v((k - 1) * 0.15, 0.42, 0.24 * B), _v((k - 1) * 0.15, 0.5, 0.24 * B), 0.066, 0.0, SOOT, 9)
			for s: int in [-1, 1]: g.on(_ua(s), METAL); g.box(_v(0.06 * s, 0.03, 0), _v(0.13, 0.16, 0.22) * B, pl.darkened(0.1), _v(0, 0, -0.25 * s), Vector2(0.8, 0.85))
		"marksman":
			if fac != "tidebound" and fac != "vask":
				rig.aux[A2] = {"parent": CHEST, "at": _v(0, 0.38, 0.1), "anim": "cape"}; g.on(A2, CLOTH); g.drape([[0, 0.14, 0], [-0.3, 0.2, 0.05], [-0.62, 0.22, 0.09]], cl, cl.darkened(0.5))
				for k in 7: g.on(A2, LEAF); g.leaf(_v((k - 3) * 0.055, -0.45, 0.08), _v((k - 3) * 0.065, -0.78 - 0.05 * (k % 3), 0.12), 0.08, _vary(cl, k), Vector3.BACK)
			g.on(HIPS, CLOTH); g.box(_v(0.1, 0.03, 0.15 * B), _v(0.16, 0.13, 0.07), cl.darkened(0.45))
		"support":
			g.on(CHEST, METAL); g.box(_v(0, 0.2, 0.25 * B), _v(0.34, 0.38, 0.19), pl.darkened(0.2)); g.ring(_v(0, 0.24, 0.355 * B), Vector3.BACK, 0.085, 0.017, BRASS, 12, 4)
			g.on(CHEST, METAL); g.cyl(_v(0.14, 0.38, 0.25 * B), _v(0.14, 0.62, 0.25 * B), 0.012, 0.008, SOOT, 5); g.on(CHEST, GLOSS, 2.4); g.blob(_v(0.14, 0.64, 0.25 * B), Vector3.ONE * 0.026, f.glow, 7, 5)
			g.on(CHEST, PAINT, 0, 1.0); g.box(_v(-0.11, 0.33, 0.355 * B), _v(0.06, 0.06, 0.012), pl)
		"special":
			if d.ability == "shield_wall":
				for s: int in [-1, 1]: g.on(_ua(s), PAINT, 0, 0.4); g.box(_v(0.1 * s, -0.06, 0), _v(0.06, 0.34, 0.34), pl, _v(0, 0, 0.12 * s), Vector2(1, 0.8)); g.on(_ua(s), METAL); g.box(_v(0.135 * s, -0.06, 0), _v(0.012, 0.28, 0.05), SOOT, _v(0, 0, 0.12 * s))
			elif d.ability == "hover":
				for s: int in [-1, 1]: g.on(CHEST, LEAF); for k in 6: g.leaf(_v(0.07 * s, 0.34 - k * 0.03, 0.16), _v((0.62 - k * 0.07) * s, 0.42 - k * 0.12, 0.3), 0.12, [f.skin, Color("ffcf4a"), Color("c9502f")][k % 3], Vector3.BACK, 0.5, 0.06)
			else:
				for s: int in [-1, 1]: g.on(CHEST, METAL); g.cyl(_v(0.1 * s, 0.05, 0.19 * B), _v(0.1 * s, 0.36, 0.19 * B), 0.062, 0.05, SOOT.lightened(0.12), 9); g.on(CHEST, GLOSS, 2.2); g.ring(_v(0.1 * s, 0.22, 0.19 * B), Vector3.UP, 0.06, 0.01, f.glow, 10, 3)

func _regalia(id: String, d: Dictionary) -> void:
	var pl: Color = f.plate
	if not rig.aux.has(A2):
		rig.aux[A2] = {"parent": CHEST, "at": _v(0, 0.4, 0.13), "anim": "cape"}; g.on(A2, CLOTH); g.drape([[0, 0.2, 0], [-0.35, 0.28, 0.06], [-0.7, 0.32, 0.11], [-1.02, 0.34, 0.14]], (f.cloth as Color).lightened(0.05), (f.cloth as Color).darkened(0.5))
	for s: int in [-1, 1]:
		g.on(_ua(s), METAL); g.blob(_v(0.03 * s, 0.03, 0), _v(0.15, 0.13, 0.16) * minf(B, 1.25), pl.lightened(0.1), 10, 4, false, Vector3.ZERO, 0, 0.6); g.ring(_v(0.03 * s, 0.0, 0), Vector3.UP, 0.145 * minf(B, 1.25), 0.014, BRASS, 12, 4)
	g.on(CHEST, GLOSS, 2.4); g.blob(_v(0, 0.33, -0.15 * B), Vector3.ONE * 0.033, f.glow, 8, 5); g.on(CHEST, METAL); g.ring(_v(0, 0.33, -0.152 * B), Vector3.BACK, 0.044, 0.011, BRASS, 12, 4)
	if String(Data.WEAPONS[d.weapons[0]].get("model", d.weapons[0])) == "anchor_chain": # a weight on a one metre chain, stretched to fit
		rig.style = "chain"; rig.aux[A0] = {"parent": W0, "at": Vector3.ZERO, "anim": "anchor"}; rig.aux[A1] = {"parent": W0, "at": Vector3.ZERO, "anim": "chain"}
		g.on(A0, METAL); g.ring(_v(0, 0, 0.03), Vector3.UP, 0.05, 0.016, STL, 9, 4)
		match fac:
			"aumer":
				g.cyl(_v(0, 0, 0), _v(0, 0, -0.6), 0.02, 0.02, BRASS, 6); g.box(_v(0, 0, -0.62), _v(0.3, 0.02, 0.2), pl, Vector3.ZERO, Vector2(0.2, 1)); g.box(_v(0, 0, -0.3), _v(0.5, 0.02, 0.03), BRASS); g.box(_v(0, 0, -0.3), _v(0.02, 0.5, 0.03), BRASS)
			"nhar": g.cyl(_v(0, 0, -0.05), _v(0, 0, -0.42), 0.09, 0.24, BRASS, 14); g.ring(_v(0, 0, -0.42), Vector3.BACK, 0.24, 0.025, BRASS.darkened(0.2), 16, 4); g.on(A0, GLOSS, 2.0); g.blob(_v(0, 0, -0.42), Vector3.ONE * 0.08, f.glow, 8, 5)
			_: # captured meteor
				g.on(A0, BARK); g.blob(_v(0, 0, -0.32), _v(0.23, 0.2, 0.25), Color("4a3c38"), 7, 5, true, _v(0.3, 0.5, 0)); g.on(A0, GLOSS, 2.6)
				for k in 5: var a := TAU * k / 5.0; g.box(_v(cos(a) * 0.19, sin(a) * 0.17, -0.34), _v(0.05, 0.05, 0.16), Color("ff8a3a"), _v(0.3, 0, a))
		for k in 14: g.on(A1, METAL); g.ring(_v(0, 0, -(k + 0.5) / 14.0), Vector3.UP if k % 2 else Vector3.RIGHT, 0.034, 0.011, STL.darkened(0.15), 6, 3)
	if id == "hero_lampwright": g.on(CHEST, GLOSS, 3.0); g.blob(_v(0, 0.3, 0.24), Vector3.ONE * 0.1, Color("ffe28a"), 10, 6); g.on(CHEST, METAL); for k in 3: g.ring(_v(0, 0.3, 0.24), [Vector3.UP, Vector3.RIGHT, Vector3.BACK][k], 0.125, 0.01, BRASS, 14, 4)
