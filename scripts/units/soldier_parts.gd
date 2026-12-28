extends RefCounted
## Original designs for all 20 classes and 8 heroes, written as low-poly geometry through soldier_geo.gd.
## get_build(class_id) returns {body, view: ArrayMesh, rig: Dictionary, weapons: [info]} and caches it for every later soldier.
const Geo := preload("res://scripts/units/soldier_geo.gd")
enum { HIPS, CHEST, HEAD, UAL, FAL, UAR, FAR, THL, SHL, FTL, THR, SHR, FTR, W0, W1, A0, A1, A2, BONES }
const CLOTH := 0
const BARK := 1
const PAINT := 2
const METAL := 3
const CRYSTAL := 4
const LEAF := 5
const GLOSS := 6

# palettes: cold and worn. Anything bright is a lamp, a lens or a small painted mark.
const CHAR := Color("4b4d53"); const CHARL := Color("686c73"); const CHARD := Color("303237")          # charred ironwood
const OIL := Color("4a5557"); const OILD := Color("333b3e"); const WRAP := Color("7b8082"); const HIDE := Color("4a4138")
const BK := CHAR; const BKD := CHARD; const BKL := CHARL; const AMB := Color("ffb45a"); const SKIN := Color("a07c68")
const BONEMARK := Color("c9b27a")
const SUIT := Color("4c525a"); const SOOT := Color("2b2d32"); const ORG := Color("6c7178"); const HAZ := Color("817e72"); const STL := Color("8b9199"); const RUST := Color("5f4a40")
const RUSTMARK := Color("b8552b"); const SLAG := Color("ff7a24"); const LAMP := Color("ffe9c4")
const VIO := Color("5d5f80"); const PNK := Color("b48cff"); const IND := Color("2c2d42"); const LIL := Color("8d90ad"); const ICE := Color("9fb4d8")
const COP := Color("66756a"); const COPD := Color("465249"); const BRASS := Color("8d8a76"); const CANV := Color("454d50"); const CANVD := Color("2b3134"); const TEAL := Color("4b7f7c")
const CORAL := Color("8a6c62"); const GLOW_T := Color("8ff0e2"); const RUB := Color("262c30"); const KELP := Color("3b4a42"); const ROPE := Color("8d8a7c")
## Per faction: colour saturation, brightness, rime, head size (a helmeted head is about 1/7 of the height)
const TONE := {"concord": [0.7, 1.0, 0.6, 0.84], "syndicate": [0.75, 1.0, 0.0, 0.88], "choir": [0.55, 0.72, 0.0, 1.0], "tidebound": [0.62, 0.95, 0.0, 0.88]}

static var _cache := {}
var g = Geo.new()
var rig := {}

static func get_build(id: String) -> Dictionary:
	if not _cache.has(id): _cache[id] = new()._make(id)
	return _cache[id]

func _make(id: String) -> Dictionary:
	var def: Dictionary = Data.unit_def(id)
	rig = {"type": "biped", "hip": 0.92, "thigh": 0.43, "shin": 0.41, "ankle": 0.1, "hipw": 0.1, "chest": Vector3(0, 0.15, 0), "sh": Vector3(0.22, 0.34, 0.0),
		"neck": Vector3(0, 0.42, 0), "ua": 0.28, "fa": 0.27, "k": 1.0, "lean": 0.0, "aux": {}, "style": "", "height": def.height}
	for b in [UAL, FAL, UAR, FAR, W0, W1]:
		g.view_bones[b] = true
	var tone: Array = TONE[def.faction]
	g.sat = tone[0]; g.mul = tone[1]; g.frost = tone[2]; g.head_k = tone[3] if not id in ["hero_marrow", "hero_oldnine"] else 1.0
	call(id)
	g.frost = 0.0
	var infos := []; var i := 0
	for w: String in def.weapons:
		infos.append(_weapon(w, def.faction, W0 + i)); i += 1
	for a in rig.aux:
		if rig.aux[a].parent == W0: g.view_bones[a] = true
	return {"body": g.finish(0), "view": g.finish(1), "rig": rig, "weapons": infos, "tris": g.tris()}

func _v(x: float, y: float, z: float) -> Vector3: return Vector3(x, y, z)
func _ua(s: int) -> int: return UAL if s < 0 else UAR
func _fa(s: int) -> int: return FAL if s < 0 else FAR
func _th(s: int) -> int: return THL if s < 0 else THR
func _sh(s: int) -> int: return SHL if s < 0 else SHR
func _ft(s: int) -> int: return FTL if s < 0 else FTR

# ================================================================== CONCORD: charred ironwood splints, oilcloth, wool wraps, rime

func _con_limbs(b := 1.0, plate := CHAR, cloth := OIL) -> void:
	var ua: float = rig.ua; var fa: float = rig.fa; var th: float = rig.thigh; var sh: float = rig.shin
	for s: int in [-1, 1]:
		g.on(_ua(s), CLOTH); g.cyl(_v(0, 0.04, 0), _v(0, -ua * 0.45, 0), 0.07 * b, 0.075 * b, cloth, 9); g.cyl(_v(0, -ua * 0.45, 0), _v(0, -ua, 0), 0.075 * b, 0.055 * b, cloth, 9)
		g.on(_fa(s), CLOTH); g.cyl(_v(0, 0.03, 0), _v(0, -fa + 0.04, 0), 0.06 * b, 0.05 * b, cloth.darkened(0.12), 9)
		# two splints bound on with cord
		g.on(_fa(s), BARK); g.box(_v(0.035 * s, -fa * 0.45, -0.03 * b), _v(0.075 * b, fa * 0.72, 0.03), plate, _v(0.04, 0.75 * -s, 0), Vector2(1.12, 1)); g.box(_v(0.045 * s, -fa * 0.42, 0.03 * b), _v(0.065 * b, fa * 0.62, 0.026), plate.darkened(0.12), _v(-0.04, 0.75 * s, 0), Vector2(1.12, 1))
		g.on(_fa(s), CLOTH)
		for k in 2: g.ring(_v(0.006 * s, -fa * (0.28 + 0.38 * k), 0), Vector3.UP, 0.066 * b, 0.008, HIDE, 9, 3)
		g.box(_v(0, -fa - 0.005, -0.005), _v(0.066 * b, 0.1, 0.085 * b), CHARD, _v(0.1, 0, 0), Vector2(1.1, 1.05))
		g.on(_th(s), CLOTH); g.cyl(_v(0, 0.06, 0), _v(0, -th * 0.5, 0), 0.102 * b, 0.098 * b, cloth.darkened(0.18), 9); g.cyl(_v(0, -th * 0.5, 0), _v(0, -th, 0), 0.098 * b, 0.07 * b, cloth.darkened(0.18), 9)
		g.on(_th(s), BARK)
		for k in 3: g.box(_v((0.028 + 0.012 * k) * s, -0.09 - k * 0.095, -0.082 * b + 0.004 * k), _v(0.13 * b, 0.12, 0.03), plate.lightened(0.04 * (k % 2)), _v(-0.1, 0.35 * -s, 0), Vector2(0.96, 0.8))
		g.on(_sh(s), CLOTH); g.cyl(_v(0, 0.02, 0), _v(0, -sh * 0.5, 0), 0.068 * b, 0.074 * b, cloth.darkened(0.18), 9)
		g.on(_sh(s), BARK); g.box(_v(0, 0.0, -0.066 * b), _v(0.1 * b, 0.12, 0.045), plate.lightened(0.08), _v(-0.12, 0, 0), Vector2(0.75, 0.7)); g.box(_v(0, -sh * 0.5, -0.062 * b), _v(0.092 * b, sh * 0.6, 0.032), plate, _v(0.05, 0, 0), Vector2(1.15, 1))
		# wound puttees over a nailed boot
		g.on(_sh(s), CLOTH); g.cyl(_v(0, -sh * 0.42, 0.004), _v(0, -sh, 0.004), 0.079 * b, 0.062 * b, WRAP.darkened(0.25), 9)
		for k in 3: g.ring(_v(0, -sh * (0.52 + 0.15 * k), 0.004), _v(0.14 * s, 1, 0.1), (0.078 - 0.005 * k) * b, 0.009, WRAP.darkened(0.1), 9, 3)
		_boot(s, b, HIDE.darkened(0.25))

func _boot(s: int, b: float, col: Color) -> void:
	g.on(_ft(s), CLOTH); g.box(_v(0, -0.03, 0.012), _v(0.1 * b, 0.1, 0.13 * b), col, Vector3.ZERO, Vector2(0.86, 0.85)); g.box(_v(0, -0.048, -0.105 * b), _v(0.104 * b, 0.065, 0.15 * b), col, Vector3.ZERO, Vector2(0.82, 0.72))
	g.on(_ft(s), METAL); g.box(_v(0, -0.09, -0.045 * b), _v(0.112 * b, 0.026, 0.285 * b), SOOT)

func _con_torso(b := 1.0, plate := CHAR, cloth := OIL, tails := true) -> void:
	g.on(HIPS, CLOTH); g.cyl(_v(0, -0.12, 0), _v(0, 0.18, 0), 0.165 * b, 0.145 * b, cloth.darkened(0.12), 10, false, 0.78)
	g.on(CHEST, CLOTH); g.cyl(_v(0, -0.02, 0), _v(0, 0.24, 0), 0.142 * b, 0.178 * b, cloth, 10, false, 0.72); g.cyl(_v(0, 0.24, 0), _v(0, 0.4, 0), 0.178 * b, 0.1 * b, cloth, 10, false, 0.72)
	# cuirass of overlapping charred lames, each hung from the one above
	g.on(CHEST, BARK)
	for r in 4:
		var y := 0.03 + r * 0.075; var w := (0.158 + 0.012 * r) * b
		g.cyl(_v(0, y, -0.004), _v(0, y + 0.092, -0.004), w + 0.012, w, plate.lightened(0.05 * (r % 2)), 10, true, 0.76)
	g.box(_v(0, 0.33, -0.118 * b), _v(0.2 * b, 0.07, 0.035), plate.lightened(0.08), _v(-0.3, 0, 0), Vector2(0.7, 0.8))
	# greatcoat skirts
	g.on(HIPS, CLOTH)
	if tails:
		for s: int in [-1, 1]:
			g.leaf(_v(0.1 * s, 0.1, -0.11), _v(0.15 * s, -0.4, -0.17), 0.21 * b, cloth.darkened(0.05), _v(0.45 * s, 0, -1), 0.7, -0.12)
			g.leaf(_v(0.15 * s, 0.1, 0.0), _v(0.23 * s, -0.42, 0.02), 0.22 * b, cloth.darkened(0.15), _v(s, 0, 0.1), 0.7, -0.12)
			g.leaf(_v(0.08 * s, 0.1, 0.11), _v(0.12 * s, -0.46, 0.18), 0.23 * b, cloth.darkened(0.1), _v(0.3 * s, 0, 1), 0.7, -0.12)
	_webbing(b, HIDE)

## Belt, cross strap and pouches: what every foot soldier carries.
func _webbing(b: float, col: Color, strap := 1) -> void:
	g.on(HIPS, CLOTH); g.cyl(_v(0, 0.055, 0), _v(0, 0.11, 0), 0.166 * b, 0.163 * b, col, 12, false, 0.8)
	g.on(HIPS, METAL); g.box(_v(0, 0.082, -0.137 * b), _v(0.055, 0.05, 0.015), STL.darkened(0.2))
	g.on(HIPS, CLOTH)
	for x: float in [-0.105, 0.105]: g.box(_v(x * b, 0.06, -0.135 * b), _v(0.062, 0.085, 0.045), col.lightened(0.12), _v(0, x * 3.0, 0), Vector2(0.95, 1)); g.box(_v(x * b, 0.088, -0.142 * b), _v(0.066, 0.034, 0.05), col, _v(0, x * 3.0, 0))
	g.box(_v(0.16 * b, 0.03, 0.05), _v(0.06, 0.13, 0.11), col.lightened(0.08)); g.cyl(_v(-0.165 * b, 0.1, 0.06), _v(-0.17 * b, -0.04, 0.06), 0.045, 0.045, col.lightened(0.05), 8)
	if strap != 0:
		g.on(CHEST, CLOTH); g.box(_v(0, 0.2, -0.148 * b), _v(0.034, 0.44 * b, 0.014), col, _v(-0.12, 0, 0.62 * strap)); g.box(_v(0, 0.2, 0.145 * b), _v(0.034, 0.44 * b, 0.014), col, _v(0.12, 0, -0.62 * strap))

## Painted unit mark that keeps its exact colour.
func _mark(bone: int, c: Vector3, size: Vector3, col: Color, rot := Vector3.ZERO) -> void:
	g.on(bone, PAINT); g.keep = true; g.box(c, size, col, rot); g.keep = false

func con_warden() -> void:
	_con_limbs(1.02); _con_torso(1.04)
	for s: int in [-1, 1]:
		g.on(_ua(s), BARK)
		for k in 3: g.box(_v((0.05 + 0.012 * k) * s, 0.035 - k * 0.062, 0), _v(0.05, 0.09, 0.17 - 0.012 * k), CHAR.lightened(0.05 * k), _v(0, 0, (-0.5 + 0.22 * k) * -s), Vector2(0.8, 0.9))
	_mark(UAL, _v(-0.093, -0.052, 0), _v(0.012, 0.05, 0.075), BONEMARK, _v(0, 0, 0.2))
	# splint kettle helm over wound wool, one narrow lens
	g.on(HEAD, CLOTH); g.blob(_v(0, 0.1, 0), _v(0.106, 0.14, 0.116), WRAP.darkened(0.3), 10, 7); g.ring(_v(0, 0.0, 0), _v(0, 1, -0.12), 0.098, 0.042, WRAP.darkened(0.15), 11, 5); g.ring(_v(0, 0.045, -0.012), _v(0.12, 1, 0.1), 0.095, 0.03, WRAP.darkened(0.25), 11, 4)
	g.on(HEAD, METAL); g.box(_v(0, 0.118, -0.103), _v(0.15, 0.046, 0.03), SOOT); g.on(HEAD, GLOSS, 1.2); g.box(_v(0, 0.12, -0.119), _v(0.11, 0.014, 0.008), AMB)
	g.on(HEAD, BARK); g.cyl(_v(0, 0.13, 0), _v(0, 0.172, 0), 0.205, 0.145, CHARD.lightened(0.06), 10, true, 1.12); g.blob(_v(0, 0.165, 0), _v(0.146, 0.125, 0.164), CHAR, 10, 6, true, Vector3.ZERO, 0.0, 0.5); g.box(_v(0, 0.268, 0.01), _v(0.026, 0.045, 0.21), CHARL, Vector3.ZERO, Vector2(1, 0.6))
	# field pack, blanket roll and shovel
	g.on(CHEST, CLOTH); g.box(_v(0, 0.17, 0.2), _v(0.28, 0.27, 0.12), HIDE.lightened(0.05), Vector3.ZERO, Vector2(0.94, 0.85)); g.cyl(_v(-0.19, 0.345, 0.2), _v(0.19, 0.345, 0.2), 0.062, 0.062, WRAP.darkened(0.2), 9); g.box(_v(-0.07, 0.24, 0.255), _v(0.03, 0.24, 0.02), HIDE.darkened(0.3)); g.box(_v(0.07, 0.24, 0.255), _v(0.03, 0.24, 0.02), HIDE.darkened(0.3))
	g.on(CHEST, METAL); g.box(_v(0.17, 0.05, 0.22), _v(0.02, 0.2, 0.13), STL.darkened(0.4)); g.on(CHEST, BARK); g.cyl(_v(0.17, 0.14, 0.22), _v(0.17, 0.44, 0.23), 0.014, 0.014, CHARL, 6)

func con_thornlobber() -> void:
	rig.sh = _v(0.25, 0.34, 0)
	_con_limbs(1.18, CHARD, Color("26292c")); _con_torso(1.2, CHARD, Color("26292c"))
	# stave gorget up to the eyes, close iron skullcap, two lamp-lit lenses
	g.on(HEAD, CLOTH); g.blob(_v(0, 0.11, 0), _v(0.115, 0.14, 0.12), OILD, 10, 7)
	g.on(HEAD, METAL); g.blob(_v(0, 0.15, 0.0), _v(0.135, 0.13, 0.142), SOOT.lightened(0.14), 11, 6, false, Vector3.ZERO, 0.0, 0.5); g.ring(_v(0, 0.15, 0), Vector3.UP, 0.137, 0.012, STL.darkened(0.3), 12, 4)
	for s: int in [-1, 1]:
		g.on(HEAD, METAL); g.cyl(_v(0.05 * s, 0.122, -0.1), _v(0.053 * s, 0.122, -0.145), 0.036, 0.04, SOOT, 9); g.on(HEAD, GLOSS, 1.2); g.cyl(_v(0.053 * s, 0.122, -0.143), _v(0.053 * s, 0.122, -0.149), 0.026, 0.026, AMB, 9)
	g.on(CHEST, BARK)
	for i in 9:
		var a := TAU * i / 9.0
		g.box(_v(sin(a) * 0.19, 0.44, cos(a) * 0.165), _v(0.118, 0.17, 0.028), CHAR.darkened(0.08 * (i % 2)), _v(-0.12 if cos(a) < 0 else 0.0, a, 0), Vector2(1.1, 1))
	for s: int in [-1, 1]:
		g.on(_ua(s), BARK)
		for k in 4: g.box(_v((0.055 + 0.016 * k) * s, 0.06 - k * 0.07, 0), _v(0.06, 0.1, 0.23 - 0.016 * k), CHAR.darkened(0.06 * k), _v(0, 0, (-0.62 + 0.2 * k) * -s), Vector2(0.8, 0.9))
	_mark(UAL, _v(-0.122, -0.02, 0), _v(0.012, 0.055, 0.09), BONEMARK, _v(0, 0, 0.4))
	# rack of iron thorns
	g.on(CHEST, METAL); g.box(_v(0, 0.06, 0.24), _v(0.36, 0.05, 0.16), SOOT.lightened(0.1)); g.box(_v(0, 0.34, 0.21), _v(0.36, 0.035, 0.09), SOOT.lightened(0.1))
	for k in 4:
		var x := (k - 1.5) * 0.088
		g.on(CHEST, METAL); g.cyl(_v(x, 0.07, 0.24), _v(x, 0.42, 0.25), 0.037, 0.037, STL.darkened(0.45), 8); g.cyl(_v(x, 0.42, 0.25), _v(x, 0.64, 0.256), 0.041, 0.0, STL.darkened(0.25), 6, true)

func con_longbough() -> void:
	rig.merge({"hip": 0.98, "thigh": 0.46, "shin": 0.45, "sh": _v(0.19, 0.33, 0)}, true)
	_con_limbs(0.86, CHARL.darkened(0.12), OIL.lightened(0.06)); _con_torso(0.88, CHARL.darkened(0.12), OIL.lightened(0.06), false)
	# deep hood, blackened face, single long lens
	g.on(HEAD, CLOTH); g.blob(_v(0, 0.12, 0.012), _v(0.118, 0.158, 0.135), Color("a3abaf"), 10, 7); g.blob(_v(0, 0.1, -0.05), _v(0.084, 0.112, 0.08), Color("17191c"), 9, 6); g.ring(_v(0, 0.12, -0.075), _v(0, 0.16, -1), 0.098, 0.022, OIL.lightened(0.08), 12, 4)
	g.leaf(_v(0, 0.27, -0.04), _v(0, 0.1, 0.24), 0.15, Color("98a1a6"), _v(0, 1, 0.8), 0.35, -0.3)
	g.on(HEAD, METAL); g.cyl(_v(0.035, 0.135, -0.09), _v(0.035, 0.135, -0.165), 0.026, 0.032, SOOT, 9); g.on(HEAD, GLOSS, 1.3); g.cyl(_v(0.035, 0.135, -0.164), _v(0.035, 0.135, -0.17), 0.022, 0.022, AMB, 9)
	# strip mantle in winter greys with a few bare twigs worked in
	var strips := [Color("a7afb3"), Color("8f989d"), Color("bcc3c6"), Color("7d868b"), Color("c9ced0")]
	rig.aux[A2] = {"parent": CHEST, "at": _v(0, 0.38, 0.09), "anim": "cape"}
	g.on(A2, CLOTH); g.drape([[0.02, 0.13, 0.0], [-0.3, 0.2, 0.04], [-0.66, 0.22, 0.08], [-0.92, 0.2, 0.12]], Color("98a1a6"), Color("6f787d"))
	for r in 6:
		for c in 5:
			var x := (c - 2.0) * (0.055 + r * 0.008) + 0.02 * (r % 2); var y := 0.04 - r * 0.15
			g.leaf(_v(x, y, 0.03 + r * 0.02), _v(x * 1.2, y - 0.23 - 0.03 * ((c * 3 + r) % 3), 0.055 + r * 0.021), 0.058, strips[(r * 2 + c) % 5], Vector3.BACK, 0.5, 0.1)
	for s: int in [-1, 1]:
		g.on(_ua(s), CLOTH)
		for k in 6: g.leaf(_v(0.03 * s, 0.075, (k - 2.5) * 0.03), _v((0.09 + 0.01 * (k % 3)) * s, -0.2 - 0.03 * (k % 2), (k - 2.5) * 0.045), 0.055, strips[(k + 1) % 5], _v(s, 0.2, 0), 0.5, 0.1)
		g.on(CHEST, CLOTH)
		for k in 4: g.leaf(_v(0.05 * s + 0.035 * k * s, 0.4 - 0.02 * k, -0.07), _v(0.06 * s + 0.045 * k * s, 0.16 - 0.03 * (k % 2), -0.155), 0.055, strips[(k + 2) % 5], _v(0, 0.2, -1), 0.5, 0.1)
	g.on(CHEST, BARK)
	for i in 4: g.tube([_v(-0.1 + i * 0.035, 0.34, 0.12), _v(-0.15 + i * 0.05, 0.52, 0.15), _v(-0.21 + i * 0.09, 0.62 + 0.04 * (i % 2), 0.13)], 0.009, 0.003, CHARD, 4)

func con_grafter() -> void:
	_con_limbs(1.0, CHAR, Color("7c8078")); _con_torso(1.02, CHAR, Color("7c8078"))
	# field cap with ear flaps, round goggles, side-can respirator
	g.on(HEAD, CLOTH); g.blob(_v(0, 0.11, 0), _v(0.098, 0.135, 0.108), HIDE.lightened(0.1), 10, 7); g.cyl(_v(0, 0.165, 0.005), _v(0, 0.255, 0.01), 0.115, 0.105, OILD.lightened(0.08), 10, false, 1.1); g.box(_v(0, 0.175, -0.135), _v(0.17, 0.018, 0.09), OILD, _v(0.22, 0, 0), Vector2(0.8, 1))
	for s: int in [-1, 1]:
		g.on(HEAD, CLOTH); g.box(_v(0.1 * s, 0.1, 0.01), _v(0.026, 0.16, 0.11), OILD.lightened(0.08), _v(0, 0, 0.06 * s), Vector2(1, 1.2))
		g.on(HEAD, METAL); g.cyl(_v(0.044 * s, 0.13, -0.085), _v(0.046 * s, 0.13, -0.12), 0.034, 0.036, SOOT.lightened(0.1), 9); g.on(HEAD, GLOSS, 0.55); g.cyl(_v(0.046 * s, 0.13, -0.119), _v(0.046 * s, 0.13, -0.124), 0.027, 0.027, Color("8fa9b4"), 9)
	g.on(HEAD, CLOTH); g.blob(_v(0, 0.045, -0.085), _v(0.062, 0.058, 0.055), SOOT.lightened(0.05), 9, 5); g.on(HEAD, METAL); g.cyl(_v(0.045, 0.03, -0.1), _v(0.115, 0.012, -0.115), 0.042, 0.045, STL.darkened(0.35), 10)
	# sentry seedcase: framed crate, folded legs, coil and a small lamp
	g.on(CHEST, BARK); g.box(_v(0, 0.19, 0.245), _v(0.34, 0.38, 0.2), CHARD.lightened(0.05), Vector3.ZERO, Vector2(0.96, 0.92)); g.on(CHEST, METAL)
	for y: float in [0.04, 0.33]: g.box(_v(0, y, 0.245), _v(0.36, 0.03, 0.215), STL.darkened(0.35))
	for s: int in [-1, 1]: g.tube([_v(0.13 * s, 0.36, 0.3), _v(0.17 * s, 0.6, 0.3), _v(0.1 * s, 0.34, 0.37)], 0.013, 0.013, STL.darkened(0.25), 6)
	g.cyl(_v(0, 0.38, 0.25), _v(0, 0.46, 0.25), 0.075, 0.06, SOOT.lightened(0.1), 10); g.on(CHEST, CLOTH); g.ring(_v(0, 0.18, 0.352), Vector3.BACK, 0.085, 0.02, SOOT, 14, 5)
	g.on(CHEST, GLOSS, 1.4); g.blob(_v(0.14, 0.43, 0.22), _v(0.022, 0.03, 0.022), AMB, 8, 5)
	g.on(HIPS, CLOTH); g.drape([[0.1, 0.13, -0.14], [-0.12, 0.15, -0.17], [-0.34, 0.14, -0.19]], HIDE.lightened(0.08), HIDE.darkened(0.2), -0.15)
	for s: int in [-1, 1]: g.on(_ua(s), BARK); g.box(_v(0.055 * s, 0.02, 0), _v(0.05, 0.11, 0.16), CHARL, _v(0, 0, 0.45 * s), Vector2(0.8, 0.9))
	_mark(UAL, _v(-0.076, -0.12, 0), _v(0.012, 0.075, 0.075), Color("d8dcd6")); _mark(UAL, _v(-0.083, -0.105, 0), _v(0.006, 0.014, 0.052), RUSTMARK); _mark(UAL, _v(-0.083, -0.135, 0), _v(0.006, 0.014, 0.052), RUSTMARK)

func con_skyseed() -> void:
	rig.merge({"sh": _v(0.19, 0.33, 0), "lean": 0.05}, true)
	_con_limbs(0.88, CHAR, Color("6a4f38")); _con_torso(0.9, CHAR, Color("6a4f38"), false)
	# hide flying helmet, wide single-pane goggles, wool collar
	g.on(HEAD, CLOTH); g.blob(_v(0, 0.12, 0.005), _v(0.104, 0.142, 0.122), HIDE, 11, 8); g.box(_v(0, 0.262, 0.0), _v(0.022, 0.02, 0.17), HIDE.darkened(0.3)); g.ring(_v(0, -0.005, 0.0), Vector3.UP, 0.105, 0.045, WRAP, 12, 5); g.blob(_v(0, 0.055, -0.08), _v(0.06, 0.055, 0.05), HIDE.darkened(0.35), 9, 5)
	for s: int in [-1, 1]: g.cyl(_v(0.095 * s, 0.11, 0.01), _v(0.12 * s, 0.11, 0.01), 0.04, 0.034, HIDE.darkened(0.25), 9)
	g.on(HEAD, METAL); g.box(_v(0, 0.14, -0.1), _v(0.175, 0.068, 0.04), SOOT.lightened(0.08), _v(-0.1, 0, 0), Vector2(0.95, 0.9)); g.on(HEAD, GLOSS, 0.7); g.box(_v(0, 0.141, -0.119), _v(0.15, 0.044, 0.01), Color("c9a05c"), _v(-0.1, 0, 0))
	# folding samara wings: ironwood spar, ribs, oilcloth web
	g.on(CHEST, METAL); g.cyl(_v(0, 0.08, 0.17), _v(0, 0.38, 0.17), 0.075, 0.06, SOOT.lightened(0.14), 10); g.on(CHEST, GLOSS, 1.3); g.cyl(_v(0, 0.22, 0.24), _v(0, 0.22, 0.25), 0.026, 0.026, AMB, 9)
	for s: int in [-1, 1]:
		var a := A0 if s < 0 else A1
		rig.aux[a] = {"parent": CHEST, "at": _v(0.07 * s, 0.3, 0.2), "anim": "wing", "side": s}
		g.on(a, METAL); g.blob(_v(0.03 * s, 0, 0), _v(0.05, 0.05, 0.045), SOOT.lightened(0.1), 8, 4)
		g.on(a, BARK); g.tube([_v(0, 0.02, 0), _v(0.4 * s, 0.16, 0.02), _v(0.98 * s, 0.13, 0.05)], 0.022, 0.007, CHAR, 6)
		for k in 6:
			var x0 := 0.05 + k * 0.155; var yk: float = [0.05, 0.1, 0.145, 0.16, 0.15, 0.135][k]
			var tip := _v((x0 + 0.2) * s, yk - 0.33 + absf(k - 1.5) * 0.04, 0.03 + 0.012 * k)
			g.on(a, CLOTH); g.leaf(_v(x0 * s, yk, 0.01 * k), tip, 0.22, OIL.lightened(0.05 * (k % 2)), Vector3.BACK, 0.45, 0.08)
			g.on(a, BARK); g.cyl(_v(x0 * s, yk, 0.012 * k - 0.004), tip, 0.007, 0.003, CHARD, 4)
		_mark(a, _v(0.52 * s, 0.03, 0.028), _v(0.05, 0.11, 0.012), BONEMARK, _v(0, 0, 0.35 * s))
	g.on(CHEST, CLOTH); g.box(_v(0.1, 0.2, -0.13), _v(0.032, 0.42, 0.014), HIDE.darkened(0.35), _v(-0.1, 0, 0.1)); g.box(_v(-0.1, 0.2, -0.13), _v(0.032, 0.42, 0.014), HIDE.darkened(0.35), _v(-0.1, 0, -0.1))

func hero_marrow() -> void:
	# An old keeper seated in the hollow of a walking dead tree: root legs, bough arms, a broken black crown and three grave lamps.
	rig.merge({"hip": 1.0, "thigh": 0.46, "shin": 0.46, "hipw": 0.17, "chest": _v(0, 0.12, 0), "sh": _v(0.38, 0.62, 0), "neck": _v(0, 0.36, -0.2), "ua": 0.46, "fa": 0.44, "k": 1.45, "lean": 0.1}, true)
	for s: int in [-1, 1]:
		g.on(_ua(s), BARK); g.blob(Vector3.ZERO, _v(0.17, 0.17, 0.17), CHAR, 8, 6, true); g.tube([_v(0, 0, 0), _v(0.03 * s, -0.22, 0), _v(0, -0.46, 0)], 0.115, 0.085, CHAR, 8, true)
		g.tube([_v(0.08 * s, 0.05, 0), _v(0.26 * s, 0.22, 0.04), _v(0.3 * s, 0.48, 0.02), _v(0.38 * s, 0.62, 0.05)], 0.05, 0.008, CHARD, 6, true); g.tube([_v(0.27 * s, 0.26, 0.04), _v(0.44 * s, 0.34, 0.08), _v(0.5 * s, 0.46, 0.06)], 0.026, 0.005, CHARD, 5, true)
		g.on(_ua(s), METAL); g.ring(_v(0.01 * s, -0.2, 0), Vector3.UP, 0.118, 0.018, STL.darkened(0.4), 10, 4)
		g.on(_fa(s), BARK); g.cyl(_v(0, 0.06, 0), _v(0, -0.36, 0), 0.09, 0.125, CHAR.lightened(0.05), 8, true); g.blob(_v(0, 0, -0.03), _v(0.11, 0.1, 0.11), CHARD, 7, 4, true)
		for k in 4: g.tube([_v((k - 1.5) * 0.05, -0.34, -0.03), _v((k - 1.5) * 0.07, -0.44, -0.08), _v((k - 1.5) * 0.05, -0.5, -0.02)], 0.034, 0.012, CHARD, 5, true)
		g.on(_th(s), BARK); g.cyl(_v(0, 0.12, 0), _v(0, -0.46, 0), 0.17, 0.125, CHAR, 8, true); g.box(_v(0.03 * s, -0.2, -0.13), _v(0.2, 0.32, 0.05), CHARL, _v(-0.08, 0.2 * -s, 0), Vector2(0.85, 1))
		g.on(_sh(s), BARK); g.cyl(_v(0, 0.06, 0), _v(0, -0.46, 0), 0.13, 0.15, CHAR.darkened(0.1), 8, true); g.blob(_v(0, 0, -0.08), _v(0.1, 0.12, 0.08), CHARL, 7, 4, true); g.on(_sh(s), METAL); g.ring(_v(0, -0.3, 0), Vector3.UP, 0.148, 0.018, STL.darkened(0.4), 10, 4)
		g.on(_ft(s), BARK); g.blob(_v(0, -0.0, -0.02), _v(0.17, 0.11, 0.19), CHARD, 8, 4, true, Vector3.ZERO, 0, 0.62)
		for k in 5:
			var a := -PI / 2 + (k - 2) * 0.62
			g.tube([_v(cos(a) * 0.1, -0.02, sin(a) * 0.1), _v(cos(a) * 0.23, -0.08, sin(a) * 0.23), _v(cos(a) * 0.33, -0.1, sin(a) * 0.33)], 0.055, 0.012, CHARD, 5, true)
	g.on(HIPS, BARK); g.cyl(_v(0, -0.16, 0), _v(0, 0.16, 0), 0.24, 0.3, CHAR, 10, true, 0.8)
	g.on(CHEST, BARK)   # open trunk: back wall, side walls, lintel
	g.cyl(_v(0, -0.02, 0.06), _v(0, 0.2, 0.05), 0.31, 0.36, CHAR, 10, true, 0.85); g.cyl(_v(0, 0.15, 0.17), _v(0, 0.72, 0.13), 0.3, 0.31, CHARD, 9, true, 0.6)
	for s: int in [-1, 1]: g.cyl(_v(0.29 * s, 0.1, -0.04), _v(0.27 * s, 0.72, -0.02), 0.13, 0.12, CHAR, 8, true)
	g.cyl(_v(-0.36, 0.72, -0.02), _v(0.36, 0.76, -0.02), 0.13, 0.12, CHARL.darkened(0.1), 8, true); g.tube([_v(0, 0.7, 0.05), _v(0.02, 0.86, 0.04), _v(-0.06, 1.04, 0.02)], 0.16, 0.07, CHAR, 8, true)
	for i in 9:
		var a := i * 2.4; var h := 0.8 + 0.03 * i; var r := 0.34 + 0.05 * (i % 3)
		var m := _v(cos(a) * r * 0.55, h + 0.16, sin(a) * r * 0.5 + 0.05); var t := _v(cos(a) * r, h + 0.36 + 0.05 * (i % 2), sin(a) * r * 0.85 + 0.05)
		g.tube([_v(cos(a) * 0.08, h, sin(a) * 0.08 + 0.05), m, t], 0.05, 0.007, CHARD if i % 2 else CHAR, 5, true); g.cyl(m, m + _v(cos(a + 1.1) * 0.16, 0.16, sin(a + 1.1) * 0.14), 0.018, 0.004, CHARD, 4, true)
	for l: Array in [[-0.31, 0.62, -0.2], [0.33, 0.58, -0.18], [0.27, 0.5, 0.22]]:
		var c := _v(l[0], l[1], l[2])
		g.on(CHEST, METAL); g.cyl(c + _v(0, 0.06, 0), c + _v(0, 0.17, 0), 0.005, 0.005, STL, 4); g.cyl(c + _v(0, 0.045, 0), c + _v(0, 0.075, 0), 0.042, 0.015, SOOT, 7); g.cyl(c - _v(0, 0.065, 0), c - _v(0, 0.045, 0), 0.036, 0.036, SOOT, 7); g.on(CHEST, GLOSS, 1.8); g.cyl(c - _v(0, 0.045, 0), c + _v(0, 0.045, 0), 0.028, 0.028, AMB, 7)
	g.on(CHEST, CLOTH); g.drape([[0.16, 0.15, -0.33], [-0.05, 0.14, -0.36], [-0.3, 0.09, -0.33]], OIL, OILD, -0.1)
	# the keeper herself, wrapped to the chin
	g.on(HEAD, CLOTH); g.blob(_v(0, -0.08, 0.04), _v(0.15, 0.16, 0.12), OILD.lightened(0.1), 9, 6); g.blob(_v(0, 0.1, 0), _v(0.085, 0.1, 0.088), SKIN.darkened(0.1), 10, 7); g.blob(_v(0, 0.13, 0.03), _v(0.105, 0.112, 0.1), Color("8f9599"), 10, 6); g.ring(_v(0, 0.02, 0.0), Vector3.UP, 0.09, 0.035, WRAP, 11, 4)
	g.cyl(_v(0, 0.085, -0.08), _v(0, 0.07, -0.115), 0.02, 0.012, SKIN, 5)
	for s: int in [-1, 1]: g.on(HEAD, GLOSS, 1.0); g.blob(_v(0.035 * s, 0.11, -0.08), _v(0.018, 0.016, 0.012), AMB, 7, 4)

func hero_tansy() -> void:
	rig.merge({"hip": 0.98, "thigh": 0.46, "shin": 0.44, "sh": _v(0.175, 0.32, 0)}, true)
	var coat := Color("3f4a52"); var hair := Color("2a2522")
	_con_limbs(0.82, CHARL.darkened(0.2), coat.darkened(0.15))
	g.on(HIPS, CLOTH); g.cyl(_v(0, -0.1, 0), _v(0, 0.17, 0), 0.135, 0.108, coat.darkened(0.3), 10, false, 0.8); _webbing(0.78, HIDE, -1)
	g.on(CHEST, CLOTH); g.cyl(_v(0, 0.0, 0), _v(0, 0.26, 0), 0.108, 0.148, coat, 10, false, 0.72); g.cyl(_v(0, 0.26, 0), _v(0, 0.39, 0), 0.148, 0.085, coat, 10, false, 0.72)
	for s: int in [-1, 1]: g.box(_v(0.05 * s, 0.23, -0.102), _v(0.05, 0.25, 0.02), coat.lightened(0.12), _v(-0.1, 0.25 * s, 0.16 * s))
	g.on(CHEST, BARK)
	for k in 2: g.box(_v(0, 0.05 + 0.08 * k, -0.095 - 0.012 * k), _v(0.16 + 0.02 * k, 0.08, 0.025), CHARL.darkened(0.1 * k), _v(-0.14, 0, 0), Vector2(0.95, 1))
	g.on(HEAD, CLOTH); g.cyl(_v(0, -0.05, 0), _v(0, 0.06, 0), 0.05, 0.05, SKIN, 8); g.blob(_v(0, 0.12, 0), _v(0.086, 0.112, 0.096), SKIN, 11, 8); g.cyl(_v(0, 0.11, -0.088), _v(0, 0.088, -0.116), 0.013, 0.013, SKIN.lightened(0.06), 5)
	g.blob(_v(0, 0.13, 0.035), _v(0.1, 0.12, 0.09), hair, 10, 7); g.tube([_v(0.03, 0.1, 0.1), _v(0.08, -0.02, 0.13), _v(0.07, -0.2, 0.12)], 0.034, 0.012, hair, 7)
	g.on(HEAD, CLOTH); g.box(_v(0, 0.135, -0.084), _v(0.15, 0.022, 0.02), Color("1c1f22"))
	# wide storm hat, dented and rimed, with a frayed band
	g.on(HEAD, CLOTH); g.cyl(_v(0, 0.186, 0), _v(0, 0.206, 0), 0.265, 0.24, OILD.lightened(0.05), 14, false, 1.05); g.cyl(_v(0, 0.2, 0.01), _v(0.012, 0.33, 0.025), 0.125, 0.088, OILD.lightened(0.05), 11, false, 1.1); g.ring(_v(0, 0.222, 0.01), Vector3.UP, 0.124, 0.012, Color("7a4a34"), 12, 4)
	# ember scarf: the one spot of colour
	g.on(CHEST, CLOTH); g.keep = true; g.ring(_v(0, 0.4, 0), _v(0, 1, -0.2), 0.088, 0.04, Color("8e4630"), 12, 5); g.leaf(_v(0.05, 0.4, 0.09), _v(0.2, 0.12, 0.26), 0.1, Color("7c3c2a"), Vector3.BACK, 0.6); g.keep = false
	rig.aux[A2] = {"parent": CHEST, "at": _v(0, 0.38, 0.09), "anim": "cape"}
	g.on(A2, CLOTH); g.drape([[0, 0.14, 0], [-0.25, 0.2, 0.05], [-0.55, 0.23, 0.09], [-0.86, 0.23, 0.12]], coat.darkened(0.12), OILD)
	g.on(HIPS, CLOTH); g.cyl(_v(-0.14, 0.05, 0.09), _v(-0.2, -0.3, 0.16), 0.055, 0.045, HIDE, 8)
	for k in 5: g.on(HIPS, BARK); g.cyl(_v(-0.14 - 0.012 * k, 0.0, 0.08 + 0.012 * (k % 3)), _v(-0.12 - 0.016 * k, 0.15, 0.05 + 0.02 * (k % 3)), 0.006, 0.006, CHARL, 4)
	for s: int in [-1, 1]: g.on(_ua(s), CLOTH); g.cyl(_v(0, 0.045, 0), _v(0, -0.22, 0), 0.076, 0.064, coat, 9)

# ================================================================== SYNDICATE: riveted pressure suits, soot, hazard orange

func _fer_limbs(b := 1.0, suit := SUIT, plate := ORG) -> void:
	var ua: float = rig.ua; var fa: float = rig.fa; var th: float = rig.thigh; var sh: float = rig.shin
	for s: int in [-1, 1]:
		g.on(_ua(s), CLOTH); g.cyl(_v(0, 0.02, 0), _v(0, -ua, 0), 0.082 * b, 0.07 * b, suit, 8)
		g.on(_ua(s), METAL); g.ring(_v(0, -ua * 0.62, 0), Vector3.UP, 0.078 * b, 0.014, STL, 10, 4)
		g.on(_fa(s), METAL); g.cyl(_v(0, 0.04, 0), _v(0, -fa + 0.09, 0), 0.074 * b, 0.086 * b, SOOT.lightened(0.12), 8); g.ring(_v(0, -fa + 0.09, 0), Vector3.UP, 0.08 * b, 0.018, STL, 10, 4)
		g.on(_fa(s), CLOTH); g.box(_v(0, -fa, 0), _v(0.088, 0.12, 0.1) * b, SOOT, Vector3.ZERO, Vector2(1, 1))
		if s < 0: _mark(UAL, _v(-0.074 * b, -ua * 0.4, 0), _v(0.03, 0.05, 0.1 * b), RUSTMARK)
		g.on(_th(s), CLOTH); g.cyl(_v(0, 0.06, 0), _v(0, -th, 0), 0.118 * b, 0.09 * b, suit, 8)
		g.on(_th(s), PAINT); g.box(_v(0.03 * s, -th * 0.42, -0.082 * b), _v(0.13 * b, th * 0.5, 0.045), plate.darkened(0.25), _v(-0.04, 0.2 * -s, 0))
		g.on(_sh(s), CLOTH); g.cyl(_v(0, 0.02, 0), _v(0, -sh, 0), 0.09 * b, 0.092 * b, suit.darkened(0.15), 8)
		g.on(_sh(s), METAL); g.cyl(_v(0, 0.0, -0.05 * b), _v(0, 0.0, -0.105 * b), 0.07 * b, 0.05 * b, STL, 8); g.ring(_v(0, -sh * 0.7, 0), Vector3.UP, 0.096 * b, 0.018, SOOT, 10, 4)
		g.on(_ft(s), METAL); g.box(_v(0, -0.035, -0.045), _v(0.155 * b, 0.13, 0.33 * b), SOOT, Vector3.ZERO, Vector2(0.86, 0.72)); g.box(_v(0, -0.055, -0.175 * b), _v(0.15 * b, 0.075, 0.09), STL, Vector3.ZERO, Vector2(0.85, 0.7))

func _rivets(bone: int, pts: Array, r := 0.013) -> void:
	g.on(bone, METAL)
	for p: Vector3 in pts:
		g.box(p, Vector3.ONE * r * 1.6, STL.lightened(0.25), _v(0.6, 0.78, 0))

func _hazard(bone: int, c: Vector3, w: float, h: float, z: float, n := 5) -> void:
	g.on(bone, PAINT); g.box(c, _v(w, h, z), SOOT)
	for i in n:
		g.box(c + _v((i - (n - 1) / 2.0) * w / n, 0, 0), _v(w / n * 0.5, h * 0.98, z * 1.12), HAZ, _v(0, 0, 0))

func _fer_torso(b := 1.0, suit := SUIT, plate := ORG) -> void:
	g.on(HIPS, CLOTH); g.cyl(_v(0, -0.12, 0), _v(0, 0.17, 0), 0.19 * b, 0.175 * b, suit.darkened(0.15), 9, false, 0.82)
	g.on(HIPS, METAL); g.ring(_v(0, 0.08, 0), Vector3.UP, 0.182 * b, 0.028, SOOT, 12, 4); g.box(_v(0, 0.08, -0.165 * b), _v(0.1, 0.08, 0.05), BRASS)
	g.on(CHEST, CLOTH); g.cyl(_v(0, -0.02, 0), _v(0, 0.2, 0), 0.175 * b, 0.2 * b, suit, 9, false, 0.8)
	g.on(CHEST, PAINT); g.box(_v(0, 0.24, 0), _v(0.4 * b, 0.3, 0.3 * b), plate, Vector3.ZERO, Vector2(0.86, 0.82))
	_rivets(CHEST, [_v(-0.16 * b, 0.14, -0.15 * b), _v(0.16 * b, 0.14, -0.15 * b), _v(-0.15 * b, 0.33, -0.132 * b), _v(0.15 * b, 0.33, -0.132 * b), _v(0, 0.33, -0.132 * b)])
	g.on(CHEST, METAL); g.ring(_v(0, 0.4, 0), Vector3.UP, 0.13 * b, 0.034, STL, 12, 5)

func _tank(c: Vector3, r: float, h: float, col: Color) -> void:
	g.on(CHEST, PAINT); g.cyl(c - _v(0, h / 2, 0), c + _v(0, h / 2, 0), r, r, col, 9); g.blob(c + _v(0, h / 2, 0), _v(r, r * 0.6, r), col, 9, 4); g.on(CHEST, METAL); g.ring(c, Vector3.UP, r, 0.012, STL, 10, 4); g.cyl(c + _v(0, h / 2 + r * 0.4, 0), c + _v(0, h / 2 + r * 0.95, 0), 0.02, 0.02, BRASS, 6)

func fer_riveter() -> void:
	rig.merge({"sh": _v(0.25, 0.31, 0), "neck": _v(0, 0.4, 0)}, true)
	_fer_limbs(1.0); _fer_torso(1.0); _hazard(CHEST, _v(0, 0.2, -0.15), 0.27, 0.05, 0.035)
	# squat kettle helmet with a wide barred lamp-lit grille
	g.on(HEAD, PAINT); g.cyl(_v(0, -0.02, 0), _v(0, 0.2, 0), 0.15, 0.135, ORG, 8); g.blob(_v(0, 0.2, 0), _v(0.135, 0.075, 0.135), ORG.lightened(0.05), 8, 4)
	g.on(HEAD, METAL); g.box(_v(0, 0.1, -0.125), _v(0.2, 0.13, 0.06), SOOT)
	g.on(HEAD, GLOSS, 1.5); g.box(_v(0, 0.1, -0.15), _v(0.165, 0.085, 0.02), LAMP)
	g.on(HEAD, METAL)
	for i in 4:
		g.box(_v((i - 1.5) * 0.048, 0.1, -0.165), _v(0.014, 0.1, 0.014), SOOT)
	g.box(_v(0, 0.275, 0), _v(0.05, 0.03, 0.2), STL); g.cyl(_v(0.14, 0.1, 0), _v(0.18, 0.1, 0), 0.045, 0.04, STL, 8); g.cyl(_v(-0.14, 0.1, 0), _v(-0.18, 0.1, 0), 0.045, 0.04, STL, 8)
	_tank(_v(-0.09, 0.2, 0.2), 0.075, 0.26, HAZ); _tank(_v(0.09, 0.2, 0.2), 0.075, 0.26, SUIT.lightened(0.15))
	g.on(CHEST, CLOTH); g.tube([_v(-0.09, 0.42, 0.2), _v(-0.2, 0.46, 0.1), _v(-0.19, 0.4, -0.06), _v(-0.12, 0.33, -0.14)], 0.021, 0.021, SOOT, 6)
	for s: int in [-1, 1]:
		g.on(_ua(s), PAINT, 0.0, 0.9); g.blob(_v(0.02 * s, 0.01, 0), _v(0.125, 0.11, 0.125), ORG, 9, 4, false, Vector3.ZERO, 0, 0.6); _rivets(_ua(s), [_v(0.1 * s, 0.06, -0.05), _v(0.1 * s, 0.06, 0.05)])
	g.on(HIPS, CLOTH); g.box(_v(-0.19, -0.02, 0), _v(0.07, 0.13, 0.12), RUST); g.box(_v(0.06, -0.02, 0.17), _v(0.16, 0.1, 0.06), RUST)

func fer_slagger() -> void:
	rig.merge({"sh": _v(0.27, 0.32, 0), "neck": _v(0, 0.4, -0.02)}, true)
	_fer_limbs(1.12, Color("3a3436"), RUST); _fer_torso(1.12, Color("3a3436"), Color("55504e"))
	# foundry apron
	g.on(CHEST, CLOTH); g.box(_v(0, 0.2, -0.175), _v(0.29, 0.32, 0.03), Color("4c423b"), Vector3.ZERO, Vector2(0.75, 1))
	g.on(HIPS, CLOTH); g.drape([[0.12, 0.17, -0.17], [-0.12, 0.19, -0.2], [-0.42, 0.18, -0.22]], Color("4c423b"), Color("2c2826"), -0.15)
	# crucible helmet: heavy pot, thin slit, molten rim
	g.on(HEAD, METAL); g.cyl(_v(0, -0.04, 0), _v(0, 0.22, 0), 0.125, 0.17, SOOT.lightened(0.1), 10); g.ring(_v(0, 0.22, 0), Vector3.UP, 0.165, 0.025, STL.darkened(0.2), 12, 5)
	g.on(HEAD, METAL); g.cyl(_v(0, 0.2, 0), _v(0, 0.23, 0), 0.145, 0.145, SOOT, 10)
	g.on(HEAD, GLOSS, 1.4); g.box(_v(0, 0.09, -0.148), _v(0.15, 0.016, 0.03), SLAG)
	g.on(HEAD, METAL); g.cyl(_v(-0.1, 0.0, -0.11), _v(-0.14, -0.03, -0.17), 0.04, 0.045, STL, 8); g.box(_v(0.0, 0.21, -0.19), _v(0.1, 0.03, 0.07), SOOT, _v(0.3, 0, 0), Vector2(0.6, 1))
	# slag furnace pack with two stacks
	g.on(CHEST, METAL); g.box(_v(0, 0.2, 0.25), _v(0.36, 0.38, 0.2), SOOT.lightened(0.08), Vector3.ZERO, Vector2(0.9, 0.85))
	g.on(CHEST, GLOSS, 2.2)
	for k in 3:
		g.box(_v(0, 0.1 + k * 0.08, 0.352 - k * 0.008), _v(0.22, 0.03, 0.02), SLAG)
	g.on(CHEST, METAL)
	for s: int in [-1, 1]:
		g.tube([_v(0.12 * s, 0.36, 0.27), _v(0.13 * s, 0.6, 0.3), _v(0.17 * s, 0.68, 0.32)], 0.045, 0.05, STL.darkened(0.3), 8)
	for s: int in [-1, 1]:
		g.on(_ua(s), PAINT, 0.0, 0.9); g.box(_v(0.04 * s, 0.03, 0), _v(0.22, 0.15, 0.25), ORG, _v(0, 0, -0.25 * s), Vector2(0.75, 0.8)); _rivets(_ua(s), [_v(0.1 * s, 0.07, -0.11), _v(0.1 * s, 0.07, 0.11), _v(0.0, 0.1, -0.1)])
		g.on(_fa(s), CLOTH); g.cyl(_v(0, 0.02, 0), _v(0, -0.15, 0), 0.115, 0.1, Color("4c423b"), 8)

func fer_surveyor() -> void:
	rig.merge({"hip": 0.95, "thigh": 0.44, "shin": 0.43, "sh": _v(0.2, 0.32, 0)}, true)
	_fer_limbs(0.82, Color("4f5458"), HAZ); _fer_torso(0.8, Color("4f5458"), Color("6a665a"))
	# hi-vis poncho
	g.on(CHEST, CLOTH); g.cyl(_v(0, 0.1, 0), _v(0, 0.42, 0), 0.265, 0.11, ORG, 8, true, 0.85, false); g.on(CHEST, CLOTH, 0.45); g.cyl(_v(0, 0.17, 0), _v(0, 0.215, 0), 0.25, 0.235, HAZ, 8, true, 0.85, false)
	g.on(CHEST, CLOTH, 0, 0.9); g.cyl(_v(0, 0.06, 0), _v(0, 0.1, 0), 0.275, 0.266, ORG, 8, true, 0.85, false)
	# lens-turret head: canvas hood, three lenses, sun flap
	g.on(HEAD, CLOTH); g.blob(_v(0, 0.12, 0.02), _v(0.105, 0.135, 0.115), Color("5f6464"), 9, 6); g.leaf(_v(0, 0.23, 0.05), _v(0, -0.08, 0.2), 0.24, Color("5f6464"), Vector3.BACK)
	g.on(HEAD, METAL); g.cyl(_v(0, 0.12, -0.07), _v(0, 0.12, -0.115), 0.09, 0.085, SOOT, 10)
	for l: Array in [[_v(0.0, 0.158, -0.11), 0.036, 0.13], [_v(0.042, 0.088, -0.11), 0.026, 0.06], [_v(-0.042, 0.088, -0.11), 0.021, 0.04]]:
		g.on(HEAD, METAL); g.cyl(l[0], l[0] - _v(0, 0, l[2]), l[1], l[1] * 1.15, BRASS, 9); g.on(HEAD, GLOSS, 1.5); g.cyl(l[0] - _v(0, 0, l[2] - 0.004), l[0] - _v(0, 0, l[2] + 0.006), l[1] * 0.85, l[1] * 0.8, Color("a8f0d0"), 9)
	g.on(HEAD, PAINT); g.box(_v(0, 0.245, -0.06), _v(0.2, 0.018, 0.2), ORG, _v(0.12, 0, 0))
	# range mast with pennants, map tubes
	g.on(CHEST, METAL); g.cyl(_v(-0.12, 0.1, 0.16), _v(-0.14, 1.02, 0.2), 0.012, 0.006, STL, 5); g.ring(_v(-0.138, 0.9, 0.195), Vector3.UP, 0.05, 0.008, STL, 8, 3)
	g.on(CHEST, CLOTH, 0.25); g.leaf(_v(-0.135, 0.86, 0.19), _v(-0.135, 0.8, 0.4), 0.1, HAZ, Vector3.RIGHT); g.leaf(_v(-0.13, 0.72, 0.185), _v(-0.13, 0.66, 0.36), 0.08, ORG, Vector3.RIGHT)
	g.on(CHEST, CLOTH)
	g.box(_v(0.03, 0.2, 0.2), _v(0.2, 0.24, 0.11), RUST)
	for k in 3:
		g.cyl(_v(0.0 + k * 0.05, 0.1, 0.27), _v(0.06 + k * 0.05, 0.46, 0.25), 0.026, 0.026, Color("8d8f8a"), 7)

func fer_foreman() -> void:
	rig.merge({"sh": _v(0.25, 0.32, 0), "neck": _v(0, 0.4, 0)}, true)
	_fer_limbs(1.03, Color("4d5560"), HAZ); _fer_torso(1.04, Color("4d5560"), HAZ.darkened(0.08))
	g.on(CHEST, CLOTH, 0.4)
	for s: int in [-1, 1]:
		g.box(_v(0.1 * s, 0.24, -0.146), _v(0.04, 0.27, 0.025), Color("f2f0dc"), _v(-0.09, 0, 0))
	# broad hard hat, twin headlamps, drum respirator
	g.on(HEAD, CLOTH); g.blob(_v(0, 0.08, 0), _v(0.115, 0.13, 0.12), SUIT.darkened(0.2), 9, 6)
	g.on(HEAD, PAINT); g.blob(_v(0, 0.15, 0), _v(0.15, 0.13, 0.16), HAZ, 10, 5, false, Vector3.ZERO, 0, 0.5); g.cyl(_v(0, 0.14, -0.01), _v(0, 0.16, -0.01), 0.225, 0.2, HAZ.darkened(0.1), 12); g.box(_v(0, 0.265, 0), _v(0.05, 0.045, 0.27), HAZ.lightened(0.1), Vector3.ZERO, Vector2(1, 0.6))
	g.on(HEAD, METAL)
	for s: int in [-1, 1]:
		g.cyl(_v(0.055 * s, 0.215, -0.11), _v(0.055 * s, 0.215, -0.18), 0.036, 0.042, SOOT, 8)
	g.on(HEAD, GLOSS, 2.2)
	for s: int in [-1, 1]:
		g.cyl(_v(0.055 * s, 0.215, -0.178), _v(0.055 * s, 0.215, -0.188), 0.035, 0.033, LAMP, 8)
	g.on(HEAD, GLOSS, 0.6); g.box(_v(0, 0.095, -0.108), _v(0.15, 0.05, 0.03), Color("6fb7c9"))
	g.on(HEAD, METAL)
	g.cyl(_v(0, 0.02, -0.09), _v(0, 0.0, -0.17), 0.055, 0.062, STL, 9)
	g.on(HEAD, CLOTH)
	for s: int in [-1, 1]:
		g.tube([_v(0.04 * s, 0.0, -0.14), _v(0.12 * s, -0.06, -0.12), _v(0.13 * s, -0.1, 0.06)], 0.02, 0.02, SOOT, 6)
	# crew loudhailer and crossed tools
	g.on(CHEST, METAL); g.box(_v(0, 0.18, 0.22), _v(0.32, 0.3, 0.16), SUIT.lightened(0.08)); _rivets(CHEST, [_v(-0.13, 0.3, 0.3), _v(0.13, 0.3, 0.3), _v(-0.13, 0.06, 0.3), _v(0.13, 0.06, 0.3)], 0.016)
	g.on(CHEST, METAL); g.cyl(_v(0.17, 0.32, 0.24), _v(0.19, 0.56, 0.18), 0.03, 0.03, STL, 6); g.cyl(_v(0.19, 0.56, 0.2), _v(0.2, 0.6, 0.02), 0.035, 0.1, ORG, 10)
	g.box(_v(-0.09, 0.32, 0.33), _v(0.06, 0.66, 0.035), STL, _v(0, 0, 0.55)); g.on(CHEST, METAL); g.ring(_v(-0.29, 0.64, 0.33), Vector3.BACK, 0.065, 0.024, STL, 8, 4, true); g.on(CHEST, PAINT); g.box(_v(0.08, 0.26, 0.33), _v(0.05, 0.5, 0.03), RUST, _v(0, 0, -0.5))
	for s: int in [-1, 1]:
		g.on(_ua(s), PAINT, 0.0, 1.0)
		g.cyl(_v(0, -0.1, 0), _v(0, -0.17, 0), 0.09, 0.088, ORG, 9)
		g.on(_ua(s), PAINT)
		g.blob(_v(0.02 * s, 0.01, 0), _v(0.115, 0.1, 0.12), HAZ.darkened(0.12), 8, 4, false, Vector3.ZERO, 0, 0.6)
	g.on(HIPS, CLOTH)
	for s: int in [-1, 1]:
		g.box(_v(0.2 * s, -0.04, 0.0), _v(0.06, 0.16, 0.16), RUST)
	g.on(HIPS, METAL)
	for s: int in [-1, 1]:
		g.cyl(_v(0.215 * s, 0.0, -0.03), _v(0.22 * s, 0.1, -0.04), 0.014, 0.014, STL, 5)

func fer_driller() -> void:
	# a walking bulkhead: slab torso with a hatch wheel, door-plate shoulders, a long lamp bar for a face
	rig.merge({"hip": 0.86, "thigh": 0.4, "shin": 0.38, "hipw": 0.15, "chest": _v(0, 0.12, 0), "sh": _v(0.4, 0.42, 0), "neck": _v(0, 0.56, -0.06), "ua": 0.31, "fa": 0.3}, true)
	_fer_limbs(1.45, Color("3c3d44"), ORG)
	g.on(HIPS, METAL); g.box(_v(0, 0.0, 0), _v(0.46, 0.26, 0.34), SOOT.lightened(0.06), Vector3.ZERO, Vector2(1.1, 1.1))
	g.on(CHEST, PAINT); g.box(_v(0, 0.3, 0.02), _v(0.66, 0.56, 0.44), ORG.darkened(0.06), Vector3.ZERO, Vector2(0.92, 0.85)); g.box(_v(0, 0.3, -0.215), _v(0.44, 0.44, 0.05), ORG.darkened(0.3), _v(-0.06, 0, 0), Vector2(0.94, 1))
	_rivets(CHEST, [_v(-0.27, 0.08, -0.205), _v(0.27, 0.08, -0.205), _v(-0.265, 0.3, -0.19), _v(0.265, 0.3, -0.19), _v(-0.255, 0.52, -0.175), _v(0.255, 0.52, -0.175)], 0.02)
	g.on(CHEST, METAL)
	g.ring(_v(0, 0.33, -0.27), _v(0, 0.06, -1), 0.115, 0.018, STL.lightened(0.1), 12, 5)
	for k in 2:
		g.box(_v(0, 0.33, -0.27), _v(0.22, 0.025, 0.02), STL, _v(-0.06, 0, PI / 4 + k * PI / 2))
	g.cyl(_v(0, 0.33, -0.23), _v(0, 0.33, -0.29), 0.035, 0.03, BRASS, 8)
	_hazard(CHEST, _v(0, 0.045, -0.235), 0.56, 0.07, 0.04, 8)
	# shovel-brow head
	g.on(HEAD, METAL); g.box(_v(0, 0.06, 0.0), _v(0.3, 0.16, 0.24), SOOT.lightened(0.12), Vector3.ZERO, Vector2(0.8, 0.75)); g.on(HEAD, PAINT); g.box(_v(0, 0.13, -0.09), _v(0.38, 0.035, 0.2), ORG, _v(-0.28, 0, 0), Vector2(0.9, 1))
	g.on(HEAD, GLOSS, 2.0); g.box(_v(0, 0.065, -0.122), _v(0.25, 0.034, 0.025), LAMP)
	for s: int in [-1, 1]:
		g.on(_ua(s), PAINT, 0.0, 0.85); g.box(_v(0.07 * s, 0.03, 0), _v(0.1, 0.42, 0.42), ORG, _v(0, 0, -0.16 * s), Vector2(1, 0.8)); g.on(_ua(s), METAL); g.box(_v(0.125 * s, 0.03, 0), _v(0.03, 0.05, 0.36), STL, _v(0, 0, -0.16 * s)); g.box(_v(0.02 * s, 0.02, 0), _v(0.16, 0.18, 0.2), SOOT)
		_rivets(_ua(s), [_v(0.125 * s, 0.17, -0.12), _v(0.125 * s, 0.17, 0.12), _v(0.15 * s, -0.12, -0.15), _v(0.15 * s, -0.12, 0.15)], 0.02)
	g.on(CHEST, METAL); g.cyl(_v(-0.2, 0.22, 0.34), _v(0.2, 0.22, 0.34), 0.18, 0.18, SUIT, 10); g.on(CHEST, PAINT); g.cyl(_v(-0.05, 0.22, 0.34), _v(0.05, 0.22, 0.34), 0.186, 0.186, HAZ, 10)
	g.on(CHEST, METAL)
	for s: int in [-1, 1]:
		g.cyl(_v(0.22 * s, 0.5, 0.18), _v(0.25 * s, 0.82, 0.24), 0.045, 0.036, STL.darkened(0.25), 7)

func hero_kessa() -> void:
	rig.merge({"hip": 0.98, "thigh": 0.46, "shin": 0.44, "sh": _v(0.2, 0.33, 0)}, true)
	_fer_limbs(0.78, Color("2d2c34"), STL)
	var jk := Color("4a4440")
	g.on(HIPS, CLOTH); g.cyl(_v(0, -0.12, 0), _v(0, 0.17, 0), 0.145, 0.115, Color("2d2c34"), 9, false, 0.8); g.on(HIPS, METAL); g.ring(_v(0, 0.07, 0), _v(0.12, 1, 0), 0.135, 0.022, BRASS, 12, 4); g.box(_v(0.0, 0.065, -0.115), _v(0.08, 0.06, 0.03), STL)
	g.on(CHEST, CLOTH); g.cyl(_v(0, 0, 0), _v(0, 0.36, 0), 0.115, 0.165, jk, 9, false, 0.72); g.box(_v(0, 0.2, -0.1), _v(0.09, 0.34, 0.045), Color("8b8a84"), _v(-0.12, 0, 0)); g.on(CHEST, CLOTH, 0, 0.7); g.cyl(_v(0, 0.33, 0.01), _v(0, 0.47, 0.03), 0.11, 0.15, jk, 9, true, 0.9, false)
	# scarred engineer: shaved sides, tall ember crest, dark lenses, welding mask tipped up
	var sk := Color("8a5a3c")
	g.on(HEAD, CLOTH); g.cyl(_v(0, -0.05, 0), _v(0, 0.07, 0), 0.053, 0.055, sk, 7); g.blob(_v(0, 0.125, 0), _v(0.087, 0.112, 0.097), sk, 10, 7); g.cyl(_v(0, 0.115, -0.09), _v(0, 0.09, -0.12), 0.013, 0.015, sk.lightened(0.05), 5); g.box(_v(0, 0.05, -0.085), _v(0.04, 0.01, 0.012), sk.darkened(0.35))
	g.on(HEAD, CLOTH, 0.25)
	for i in 6:
		var a := -0.5 + i * 0.42
		g.box(_v(0, 0.15 + cos(a) * 0.115, sin(a) * 0.115), _v(0.045, 0.12, 0.07), Color("a4623c"), _v(a, 0, 0), Vector2(0.4, 0.7))
	g.on(HEAD, GLOSS, 0.5); g.box(_v(0, 0.14, -0.092), _v(0.15, 0.042, 0.03), Color("ffb347")); g.on(HEAD, METAL); g.ring(_v(0, 0.14, 0), Vector3.UP, 0.095, 0.012, SOOT, 10, 4)
	g.on(HEAD, METAL); g.box(_v(-0.1, 0.17, 0.02), _v(0.035, 0.05, 0.05), STL); g.box(_v(-0.13, 0.225, -0.03), _v(0.025, 0.17, 0.16), SOOT.lightened(0.15), _v(0.5, 0, 0.25)); g.on(HEAD, GLOSS, 0.7); g.box(_v(-0.146, 0.23, -0.035), _v(0.012, 0.05, 0.1), SLAG, _v(0.5, 0, 0.25))
	# coil pack and split coat tails
	g.on(CHEST, METAL)
	g.box(_v(0, 0.2, 0.17), _v(0.22, 0.26, 0.09), SOOT.lightened(0.1))
	for s: int in [-1, 1]:
		for k in 4:
			g.on(CHEST, METAL)
			g.ring(_v(0.07 * s, 0.1 + k * 0.065, 0.24), Vector3.UP, 0.042, 0.015, COP, 9, 4)
	g.on(CHEST, GLOSS, 2.0)
	for s: int in [-1, 1]:
		g.cyl(_v(0.07 * s, 0.06, 0.24), _v(0.07 * s, 0.4, 0.24), 0.02, 0.02, Color("fff1a8"), 6)
	rig.aux[A2] = {"parent": HIPS, "at": _v(0, 0.1, 0.09), "anim": "cape"}
	g.on(A2, CLOTH, 0, 0.25); g.drape([[0, 0.13, 0], [-0.25, 0.19, 0.05], [-0.55, 0.21, 0.09]], jk, SOOT)
	for s: int in [-1, 1]:
		g.on(_ua(s), CLOTH); g.cyl(_v(0, 0.05, 0), _v(0, -0.22, 0), 0.085, 0.066, jk, 8); g.on(_ua(s), PAINT); g.box(_v(0.03 * s, 0.03, 0), _v(0.14, 0.07, 0.17), STL.darkened(0.2), _v(0, 0, -0.35 * s), Vector2(0.7, 0.8)); g.on(_ua(s), CLOTH); g.tube([_v(0.03 * s, 0.05, 0.09), _v(0.07 * s, -0.12, 0.09), _v(0.02 * s, -0.26, 0.05)], 0.018, 0.018, SOOT, 5)

func hero_oldnine() -> void:
	# An ore hoist that kept walking: ribbed hopper body, one empty swivel stool under a dented tin awning, pile-hammer arms.
	rig.merge({"hip": 0.88, "thigh": 0.4, "shin": 0.4, "ankle": 0.12, "hipw": 0.26, "chest": _v(0, 0.14, 0), "sh": _v(0.62, 0.56, 0), "neck": _v(0, 0.66, -0.36), "ua": 0.46, "fa": 0.5, "k": 1.55, "style": "fists"}, true)
	var ox := Color("565154"); var oxl := ox.lightened(0.14)
	g.on(HIPS, METAL); g.cyl(_v(-0.26, 0, 0), _v(0.26, 0, 0), 0.15, 0.15, SOOT.lightened(0.08), 10); g.cyl(_v(0, 0.02, 0), _v(0, 0.2, 0), 0.17, 0.24, STL.darkened(0.25), 8)
	# hopper: narrow foot flaring to an open rim
	g.on(CHEST, PAINT); g.cyl(_v(0, 0.0, 0), _v(0, 0.64, 0), 0.27, 0.54, ox, 8, true, 0.8, false); g.cyl(_v(0, 0.64, 0), _v(0, 0.3, 0), 0.5, 0.34, SOOT, 8, true, 0.8, false); g.on(CHEST, CLOTH); g.cyl(_v(0, 0.28, 0), _v(0, 0.36, 0), 0.38, 0.4, Color("1d1a1c"), 8, true, 0.8)
	g.on(CHEST, METAL)
	for i in 8:
		var a := TAU * i / 8.0
		g.cyl(_v(cos(a) * 0.28, 0.0, sin(a) * 0.225), _v(cos(a) * 0.56, 0.66, sin(a) * 0.45), 0.024, 0.03, STL.darkened(0.3), 5)
	for i in 8:
		var a := TAU * i / 8.0
		var c := TAU * (i + 1) / 8.0
		g.cyl(_v(cos(a) * 0.56, 0.66, sin(a) * 0.45), _v(cos(c) * 0.56, 0.66, sin(c) * 0.45), 0.036, 0.036, STL, 6)
	# nine tally strokes scratched on the front
	g.on(CHEST, PAINT)
	for i in 9:
		g.box(_v(-0.15 + i * 0.037, 0.36 + 0.008 * (i % 3), -0.352), _v(0.013, 0.13, 0.012), Color("e9dcc0"), _v(0.3, 0, 0.05 * ((i % 3) - 1)))
	# the empty stool, a mug still on its arm, and the awning
	g.on(CHEST, METAL); g.cyl(_v(0, 0.36, 0.04), _v(0, 0.6, 0.04), 0.03, 0.03, STL, 7); g.on(CHEST, CLOTH); g.cyl(_v(0, 0.6, 0.04), _v(0, 0.67, 0.04), 0.15, 0.16, Color("3c3430"), 9); g.box(_v(0, 0.82, 0.19), _v(0.26, 0.2, 0.05), Color("3c3430"), _v(0.12, 0, 0)); g.on(CHEST, PAINT); g.cyl(_v(0.18, 0.7, -0.02), _v(0.18, 0.78, -0.02), 0.035, 0.035, Color("dfe6e0"), 7)
	g.on(CHEST, METAL); g.tube([_v(0.0, 0.6, 0.36), _v(0.0, 1.02, 0.34), _v(0, 1.2, 0.08)], 0.034, 0.028, STL, 7)
	for k in 6:
		g.on(CHEST, PAINT, 0, 0.8 if k % 2 else 0.0)
		g.box(_v((k - 2.5) * 0.15, 1.2 - absf(k - 2.5) * 0.028, 0.03), _v(0.156, 0.022, 0.66), ORG if k % 2 else Color("8f918d"), _v(0.1, 0, -(k - 2.5) * 0.07))
	# a single swan-neck work lamp does the looking
	g.on(HEAD, METAL); g.tube([_v(0, -0.06, 0.06), _v(0, 0.12, 0.0), _v(0, 0.18, -0.08)], 0.028, 0.024, STL, 6); g.cyl(_v(0, 0.17, -0.06), _v(0, 0.11, -0.22), 0.045, 0.13, SOOT.lightened(0.1), 9, false, 1, false); g.on(HEAD, GLOSS, 2.4); g.cyl(_v(0, 0.118, -0.2), _v(0, 0.112, -0.216), 0.105, 0.118, LAMP, 9)
	for s: int in [-1, 1]:
		g.on(_ua(s), METAL); g.cyl(_v(-0.1, 0, 0), _v(0.1, 0, 0), 0.17, 0.17, STL.darkened(0.15), 10); g.on(_ua(s), PAINT, 0, 0.7); g.cyl(_v(0.1 * s, 0, 0), _v(0.13 * s, 0, 0), 0.13, 0.11, ORG, 8); g.on(_ua(s), METAL)
		for k: int in [-1, 1]:
			g.box(_v(0.07 * k, -0.24, 0), _v(0.04, 0.44, 0.12), oxl)
		g.cyl(_v(0, -0.08, 0.09), _v(0, -0.42, 0.06), 0.036, 0.026, STL, 7)
		g.on(_ua(s), METAL)
		g.on(_fa(s), METAL)
		g.cyl(_v(-0.12, 0, 0), _v(0.12, 0, 0), 0.085, 0.085, STL, 9)
		g.cyl(_v(0, 0.02, 0), _v(0, -0.36, 0), 0.075, 0.075, STL.lightened(0.15), 9)
		for k in 3:
			g.ring(_v(0, -0.1 - k * 0.09, 0), Vector3.UP, 0.09, 0.02, SOOT.lightened(0.1), 10, 4)
		g.on(_fa(s), PAINT); g.cyl(_v(0, -0.36, 0), _v(0, -0.64, 0), 0.17, 0.2, ox, 8, true); g.on(_fa(s), METAL); g.cyl(_v(0, -0.62, 0), _v(0, -0.7, 0), 0.215, 0.19, STL.darkened(0.1), 8, true); g.ring(_v(0, -0.4, 0), Vector3.UP, 0.175, 0.022, STL, 10, 4)
		g.on(_th(s), METAL); g.cyl(_v(-0.09, 0, 0), _v(0.09, 0, 0), 0.12, 0.12, STL, 9); g.on(_th(s), PAINT); g.box(_v(0, -0.2, 0), _v(0.17, 0.34, 0.2), ox.darkened(0.15), Vector3.ZERO, Vector2(1.1, 1.1))
		g.on(_sh(s), METAL); g.cyl(_v(-0.11, 0, 0), _v(0.11, 0, 0), 0.095, 0.095, STL.darkened(0.2), 9); g.cyl(_v(0, 0, 0), _v(0, -0.4, 0), 0.08, 0.12, SOOT.lightened(0.14), 8)
		g.on(_ft(s), METAL)
		g.cyl(_v(0, 0.02, -0.02), _v(0, -0.12, -0.02), 0.13, 0.25, SOOT.lightened(0.08), 7, true)
		g.on(_ft(s), PAINT)
		for k in 3:
			var a := -PI / 2 + (k - 1) * 0.8
			g.box(_v(cos(a) * 0.23, -0.08, sin(a) * 0.23 - 0.02), _v(0.1, 0.07, 0.12), HAZ, _v(0, -(k - 1) * 0.8, 0), Vector2(0.8, 0.8))

# ================================================================== CHOIR: floating faceted crystal, no faces, no legs

func _cho(hip := 1.0) -> void:
	rig.merge({"type": "float", "hip": hip, "thigh": 0.3, "shin": 0.3, "ankle": 0.0, "hipw": 0.1, "chest": _v(0, 0.1, 0), "sh": _v(0.3, 0.32, 0), "neck": _v(0, 0.46, 0), "ua": 0.25, "fa": 0.22}, true)

func _tail(cols: Array, r := 0.07, l := 0.42) -> void:
	for s: int in [-1, 1]:
		g.on(_th(s), CRYSTAL, 0.1); g.shard(_v(0, -l, 0.03), _v(0, 0.1, 0), r, cols[0], 4, 0.7)
		g.on(_sh(s), CRYSTAL, 0.15); g.shard(_v(0, -l * 0.8, 0.05), _v(0, 0.06, 0), r * 0.72, cols[1], 4, 0.65)

func _hands(col: Color, tipc: Color, r := 0.05) -> void:
	for s: int in [-1, 1]:
		g.on(_ua(s), CRYSTAL, 0.1, 0.35); g.shard(_v(0.0, -0.2, 0), _v(0.05 * s, 0.13, 0), r * 1.5, col, 4, 0.6)
		g.on(_fa(s), CRYSTAL, 0.3); g.shard(_v(0, 0.02, 0), _v(0, -0.23, 0), r, tipc, 4, 0.35)

func _core(bone: int, c: Vector3, r: float, col := PNK, em := 2.2) -> void:
	g.on(bone, GLOSS, em); g.shard(c - _v(0, r * 1.5, 0), c + _v(0, r * 1.5, 0), r, col, 6, 0.5)

func cho_cantor() -> void:
	_cho(); _tail([VIO, LIL]); _hands(VIO, LIL)
	# kite torso split around a core, tuning-V head, five note shards in a halo
	for s: int in [-1, 1]:
		g.on(CHEST, CRYSTAL, 0.08)
		g.shard(_v(0.03 * s, -0.24, 0), _v(0.17 * s, 0.46, 0.02), 0.13, VIO if s < 0 else VIO.lightened(0.08), 5, 0.62, 0.75)
	_core(CHEST, _v(0, 0.24, -0.06), 0.055)
	g.on(HIPS, CRYSTAL, 0.1); g.shard(_v(0, -0.42, 0.02), _v(0, 0.14, 0), 0.115, IND.lightened(0.15), 6, 0.7)
	for s: int in [-1, 1]:
		g.on(HEAD, CRYSTAL, 0.2)
		g.shard(_v(0.015 * s, -0.04, 0), _v(0.13 * s, 0.4, 0.03), 0.06, LIL, 4, 0.4)
	_core(HEAD, _v(0, 0.12, -0.01), 0.03)
	rig.aux[A2] = {"parent": CHEST, "at": _v(0, 0.36, 0.14), "anim": "spinz"}
	for i in 5:
		var a := TAU * i / 5.0
		var d := _v(sin(a), cos(a), 0)
		g.on(A2, CRYSTAL, 0.45, 0.4)
		g.shard(d * 0.26, d * 0.4, 0.035, PNK, 4, 0.4)

func cho_shatterer() -> void:
	_cho(0.98); rig.sh = _v(0.36, 0.34, 0); _tail([IND.lightened(0.2), VIO], 0.095, 0.38); _hands(IND.lightened(0.2), VIO, 0.072)
	# geode: heavy cracked shell open at the front onto bright teeth of crystal
	g.on(CHEST, BARK); g.blob(_v(0, 0.2, 0.05), _v(0.3, 0.32, 0.25), Color("4a4260"), 8, 6, true); 
	for i in 11:
		var a := i * 2.4; var r := 0.04 + 0.016 * i; g.on(CHEST, CRYSTAL, 0.9); g.shard(_v(cos(a) * r, 0.21 + sin(a) * r * 1.1, -0.12), _v(cos(a) * r * 1.45, 0.21 + sin(a) * r * 1.6, -0.3 + r * 0.5), 0.045, PNK if i % 3 else LIL, 4, 0.3)
	g.on(CHEST, CRYSTAL, 0.1)
	for s: int in [-1, 1]:
		g.shard(_v(0.2 * s, 0.3, 0.06), _v(0.42 * s, 0.62, 0.1), 0.11, IND.lightened(0.25), 5, 0.3)
		g.shard(_v(0.1 * s, 0.4, 0.14), _v(0.2 * s, 0.72, 0.2), 0.08, VIO, 5, 0.3)
	# flat hexagonal plate for a head
	g.on(HEAD, CRYSTAL, 0.12); g.cyl(_v(0, 0.12, -0.05), _v(0, 0.12, 0.03), 0.15, 0.13, VIO, 6, true); g.on(HEAD, CRYSTAL, 1.3); g.cyl(_v(0, 0.12, -0.062), _v(0, 0.12, -0.05), 0.055, 0.09, PNK, 6, true)
	g.on(HIPS, CRYSTAL, 0.08); g.shard(_v(0, -0.36, 0), _v(0, 0.14, 0), 0.19, IND.lightened(0.12), 6, 0.75)

func cho_prism() -> void:
	_cho(1.05); rig.sh = _v(0.24, 0.36, 0); _hands(Color("3f4157"), Color("6c7088"), 0.036)
	# a tall splinter split down its length: two dark halves held apart by a thin cold light
	var dk := Color("2b2d3d"); var md := Color("454860"); var lt := Color("6b6f88")
	g.on(CHEST, CRYSTAL, 0.02)
	g.shard(_v(-0.075, -0.3, 0.02), _v(-0.05, 0.74, 0.03), 0.105, dk, 5, 0.62); g.shard(_v(0.08, -0.22, 0.0), _v(0.045, 0.55, 0.01), 0.092, md, 5, 0.55)
	g.on(CHEST, GLOSS, 1.5); g.shard(_v(0.008, -0.16, -0.012), _v(-0.002, 0.46, 0.0), 0.017, ICE, 4, 0.5)
	# broken plates still clinging to the split
	g.on(CHEST, CRYSTAL, 0.03)
	for i in 7:
		var s := -1 if i % 2 else 1; var y := -0.1 + i * 0.075
		g.shard(_v(0.07 * s, y - 0.09, -0.075), _v((0.135 + 0.01 * (i % 3)) * s, y + 0.12, -0.05), 0.034 + 0.006 * (i % 3), [md, dk, lt][i % 3], 4, 0.6)
	# head: one narrow blade leaning forward over a slit of light
	g.on(HEAD, CRYSTAL, 0.03); g.shard(_v(0.0, 0.0, 0.03), _v(0.03, 0.46, -0.05), 0.075, dk, 5, 0.3); g.shard(_v(0.07, 0.02, 0.05), _v(0.12, 0.3, 0.06), 0.036, md, 4, 0.35)
	_core(HEAD, _v(0.0, 0.13, -0.075), 0.022, ICE, 1.8)
	# trailing splinters below, uneven like a snapped icicle
	g.on(HIPS, CRYSTAL, 0.03)
	for q in [[0.0, -0.68, 0.075, dk], [-0.1, -0.44, 0.045, md], [0.095, -0.36, 0.04, lt], [0.03, -0.5, 0.035, md]]: g.shard(_v(q[0] * 1.2, q[1], 0.06), _v(q[0], 0.04, 0.0), q[2], q[3], 5, 0.75)
	_tail([md, dk], 0.034, 0.34)
	rig.aux[A2] = {"parent": CHEST, "at": _v(0, 0.2, 0), "anim": "orbit"}
	for i in 3:
		var a := TAU * i / 3.0
		g.on(A2, CRYSTAL, 0.05, 0.6); g.shard(_v(sin(a) * 0.3, -0.12, cos(a) * 0.3), _v(sin(a) * 0.3, 0.16, cos(a) * 0.3), 0.022, lt, 4, 0.5)

func cho_tuner() -> void:
	_cho(); _tail([VIO.lightened(0.1), ICE], 0.055, 0.36); _hands(VIO.lightened(0.15), ICE, 0.045)
	# faceted ring body with a floating core, twin tines for a head
	g.on(CHEST, CRYSTAL, 0.12); g.ring(_v(0, 0.2, 0), Vector3.BACK, 0.215, 0.075, VIO.lightened(0.05), 9, 4, true)
	_core(CHEST, _v(0, 0.2, 0), 0.075, ICE, 2.0)
	g.on(CHEST, CRYSTAL, 0.5, 0.5)
	for i in 4:
		var a := TAU * (i + 0.5) / 4.0
		g.shard(_v(sin(a) * 0.09, 0.2 + cos(a) * 0.09, 0), _v(sin(a) * 0.17, 0.2 + cos(a) * 0.17, 0), 0.016, ICE, 4)
	for s: int in [-1, 1]:
		g.on(HEAD, CRYSTAL, 0.18)
		g.box(_v(0.075 * s, 0.27, 0), _v(0.045, 0.36, 0.06), LIL, Vector3.ZERO, Vector2(0.75, 0.75))
		g.on(HEAD, CRYSTAL, 0.7)
		g.box(_v(0.075 * s, 0.47, 0), _v(0.05, 0.04, 0.065), ICE)
	g.on(HEAD, CRYSTAL, 0.12); g.box(_v(0, 0.075, 0), _v(0.2, 0.05, 0.065), LIL, Vector3.ZERO, Vector2(0.95, 0.9)); g.shard(_v(0, -0.06, 0), _v(0, 0.08, 0), 0.04, VIO, 4, 0.5)
	g.on(HIPS, CRYSTAL, 0.1); g.shard(_v(0, -0.3, 0), _v(0, 0.08, 0), 0.1, IND.lightened(0.2), 5, 0.7)
	g.on(CHEST, CRYSTAL, 0.2)
	for k in 5:
		g.shard(_v((k - 2) * 0.095, 0.3 - absf(k - 2) * 0.05, 0.13), _v((k - 2) * 0.13, 0.74 - absf(k - 2) * 0.13, 0.17), 0.03, [VIO, LIL, ICE, LIL, VIO][k], 4, 0.25)

func cho_echo() -> void:
	_cho(1.0); rig.merge({"sh": _v(0.24, 0.32, 0), "lean": 0.18}, true); _hands(PNK.darkened(0.1), PNK, 0.04)
	# three repeats of one crescent body, each fainter and further back
	for k in 3:
		var z := k * 0.15; var c := [PNK.darkened(0.12), VIO.lightened(0.05), IND.lightened(0.25)][k] as Color; var q := 1.0 - k * 0.12
		g.on(CHEST, CRYSTAL, 0.3 - k * 0.1)
		g.shard(_v(0, 0.08, z), _v(0.19 * q, 0.56 * q, z + 0.05), 0.085 * q, c, 4, 0.3, 0.45); g.shard(_v(0, 0.08, z), _v(-0.19 * q, 0.56 * q, z + 0.05), 0.085 * q, c, 4, 0.3, 0.45); g.shard(_v(0, 0.24, z), _v(0, -0.34 * q, z + 0.07), 0.1 * q, c, 4, 0.3, 0.45)
		g.on(HEAD, CRYSTAL, 0.4 - k * 0.12, 0.3); g.shard(_v(0, 0.0, z - 0.03), _v(0, 0.22 * q, z + 0.12), 0.065 * q, c.lightened(0.15), 4, 0.4)
	_core(CHEST, _v(0, 0.2, -0.05), 0.045)
	for s: int in [-1, 1]:
	# sickle runners
		g.on(_th(s), CRYSTAL, 0.2); g.shard(_v(0, 0.06, 0), _v(0.02 * s, -0.3, -0.08), 0.045, PNK.darkened(0.15), 4, 0.35, 0.5); g.on(_sh(s), CRYSTAL, 0.3); g.shard(_v(0, 0.06, -0.06), _v(0, -0.36, 0.14), 0.04, LIL, 4, 0.3, 0.4)

func hero_vesper() -> void:
	_cho(1.12); rig.merge({"sh": _v(0.27, 0.4, 0), "neck": _v(0, 0.54, 0), "height": 2.0}, true); _hands(IND.lightened(0.1), PNK, 0.045)
	var ink := Color("22184a")
	# a gown of hanging dark shards around a thin rose core, open fan collar
	g.on(CHEST, CRYSTAL, 0.05); g.shard(_v(0, -0.2, 0), _v(0, 0.5, 0), 0.12, ink.lightened(0.1), 6, 0.7); _core(CHEST, _v(0, 0.3, -0.09), 0.04, PNK, 2.6)
	for k in 9:
		var a := (k - 4) * 0.3
		var l := 0.62 - absf(k - 4) * 0.045
		g.on(CHEST, CRYSTAL, 0.12 if k % 2 else 0.35, 0.2)
		g.shard(_v(sin(a) * 0.12, 0.34 + cos(a) * 0.08, 0.1), _v(sin(a) * l, 0.34 + cos(a) * l, 0.2), 0.042, ink.lightened(0.2) if k % 2 else VIO, 4, 0.55, 0.5)
	rig.aux[A2] = {"parent": HIPS, "at": _v(0, 0.06, 0), "anim": "sway"}
	for r in 2:
		var n := 10 - r * 3
		for i in n:
			var a := TAU * (i + r * 0.5) / n; var d := _v(sin(a), 0, cos(a)); var R := 0.15 - r * 0.05
			g.on(A2, CRYSTAL, 0.06 + 0.25 * r); g.shard(d * (R + 0.16 - r * 0.06) + _v(0, -0.8 + 0.06 * (i % 3) - r * 0.12, 0), d * R + _v(0, 0.06, 0), 0.062, ink.lightened(0.08 + 0.1 * (i % 3)) if r == 0 else PNK.darkened(0.25), 4, 0.45, 0.6)
	# unlit oval: a soloist without a face
	g.on(HEAD, CRYSTAL, 0.03); g.shard(_v(0, -0.06, 0), _v(0, 0.36, 0.02), 0.085, ink, 6, 0.5); g.on(HEAD, CRYSTAL, 1.5, 0.0); g.shard(_v(0, 0.04, -0.075), _v(0, 0.26, -0.065), 0.014, PNK, 4, 0.5)

func hero_monolith() -> void:
	# a wall of banded crystal masonry with a glowing pointed window, dragging buttress arms
	rig.merge({"type": "float", "hip": 0.95, "thigh": 0.3, "shin": 0.3, "hipw": 0.26, "chest": _v(0, 0.0, 0), "sh": _v(0.66, 0.72, 0), "neck": _v(0, 1.2, 0), "ua": 0.5, "fa": 0.5, "k": 1.6, "style": "slabs"}, true)
	var st := Color("5a4a8c")
	for r in 5:
		var w := 0.98 - 0.035 * r; var y := -0.36 + r * 0.3
		g.on(CHEST, CRYSTAL, 0.04)
		if r in [1, 2, 3]: for s: int in [-1, 1]: g.box(_v(s * (w * 0.5 - 0.14), y, 0.0), _v(0.28, 0.285, 0.42), st.lightened(0.05 * (r % 2)), Vector3.ZERO, Vector2(0.97, 0.95))
		else: g.box(_v(0, y, 0), _v(w, 0.285, 0.42), st.darkened(0.08 * (r % 3)), Vector3.ZERO, Vector2(0.96, 0.94))
	g.on(CHEST, CRYSTAL, 0.03); g.box(_v(0, 0.24, 0.05), _v(0.5, 0.95, 0.2), IND)
	g.on(CHEST, CRYSTAL, 1.5)
	for c in 3:
		for k in 4:
			g.shard(_v((c - 1) * 0.115, -0.16 + k * 0.2, -0.13), _v((c - 1) * 0.115, 0.06 + k * 0.2 - absf(c - 1) * 0.03, -0.13), 0.056, [PNK, VIO.lightened(0.2), ICE, HAZ.lerp(PNK, 0.4)][(c + k) % 4], 4, 0.5, 0.5)
	g.on(CHEST, CRYSTAL, 0.12, 0.5)
	for s: int in [-1, 1]:
		g.box(_v(0.13 * s, 0.7, -0.21), _v(0.05, 0.36, 0.05), LIL, _v(0, 0, 0.75 * s))
	g.on(HEAD, CRYSTAL, 0.12)
	for k in 5:
		g.shard(_v((k - 2) * 0.19, -0.2, 0), _v((k - 2) * 0.2, 0.24 - absf(k - 2) * 0.09, 0), 0.08, st.lightened(0.18) if k % 2 else VIO, 4, 0.55)
	g.on(HIPS, CRYSTAL, 0.05)
	for k in 4:
		g.shard(_v((k - 1.5) * 0.24, -0.72 + 0.12 * (k % 2), 0), _v((k - 1.5) * 0.24, -0.36, 0), 0.13, st.darkened(0.2), 5, 0.8)
	for s: int in [-1, 1]:
		g.on(_ua(s), CRYSTAL, 0.05, 0.3); g.box(_v(0, -0.05, 0), _v(0.26, 0.42, 0.32), st, _v(0, 0, 0.12 * s), Vector2(0.7, 0.8)); g.on(_ua(s), CRYSTAL, 0.8); g.shard(_v(0, -0.36, 0), _v(0, -0.24, 0), 0.04, PNK, 4, 0.5)
		g.on(_fa(s), CRYSTAL, 0.05); g.box(_v(0, -0.42, 0), _v(0.4, 0.5, 0.38), st.lightened(0.1), _v(PI, 0, 0), Vector2(0.7, 0.7)); g.on(_fa(s), CRYSTAL, 0.9); g.box(_v(0, -0.36, 0), _v(0.36, 0.03, 0.35), PNK)
		g.on(_th(s), CRYSTAL, 0.2); g.shard(_v(0, -0.32, 0.12), _v(0, -0.05, 0.12), 0.05, VIO, 4)

# ================================================================== TIDEBOUND: copper diving rigs, portholes, coral, teal

func _tid_limbs(b := 1.0, canv := CANV, met := COP) -> void:
	var ua: float = rig.ua; var fa: float = rig.fa; var th: float = rig.thigh; var sh: float = rig.shin
	for s: int in [-1, 1]:
		g.on(_ua(s), CLOTH); g.cyl(_v(0, 0.04, 0), _v(0, -ua * 0.5, 0), 0.072 * b, 0.086 * b, canv, 8); g.cyl(_v(0, -ua * 0.5, 0), _v(0, -ua, 0), 0.086 * b, 0.06 * b, canv, 8)
		g.on(_fa(s), CLOTH); g.cyl(_v(0, 0.03, 0), _v(0, -fa * 0.45, 0), 0.068 * b, 0.078 * b, canv.darkened(0.08), 8)
		g.on(_fa(s), METAL); g.cyl(_v(0, -fa * 0.4, 0), _v(0, -fa + 0.05, 0), 0.07 * b, 0.058 * b, met, 9); g.ring(_v(0, -fa * 0.42, 0), Vector3.UP, 0.07 * b, 0.014, BRASS, 10, 4)
		g.on(_fa(s), CLOTH); g.blob(_v(0, -fa, 0), _v(0.05, 0.062, 0.056) * b, CANVD, 7, 4)
		g.on(_th(s), CLOTH); g.cyl(_v(0, 0.06, 0), _v(0, -th * 0.5, 0), 0.1 * b, 0.11 * b, canv, 8); g.cyl(_v(0, -th * 0.5, 0), _v(0, -th, 0), 0.11 * b, 0.075 * b, canv, 8)
		g.on(_sh(s), METAL); g.blob(_v(0, 0, -0.03 * b), _v(0.078, 0.08, 0.07) * b, met, 9, 5)
		g.on(_sh(s), CLOTH); g.cyl(_v(0, 0.0, 0), _v(0, -sh * 0.55, 0), 0.075 * b, 0.088 * b, canv.darkened(0.08), 8)
		g.on(_sh(s), METAL); g.cyl(_v(0, -sh * 0.5, 0), _v(0, -sh, 0), 0.085 * b, 0.075 * b, met.darkened(0.12), 9)
		g.on(_ft(s), METAL); g.blob(_v(0, -0.05, -0.06), _v(0.082 * b, 0.085, 0.165 * b), met, 9, 5, false, Vector3.ZERO, 0, 0.62); g.box(_v(0, -0.08, -0.055), _v(0.165 * b, 0.04, 0.33 * b), Color("6a6e70"))

func _tid_torso(b := 1.0, canv := CANV, met := COP) -> void:
	g.on(HIPS, CLOTH); g.cyl(_v(0, -0.12, 0), _v(0, 0.17, 0), 0.165 * b, 0.155 * b, canv.darkened(0.1), 9, false, 0.82)
	g.on(HIPS, CLOTH)
	g.ring(_v(0, 0.08, 0), Vector3.UP, 0.158 * b, 0.026, CANVD, 12, 4)
	g.on(HIPS, METAL)
	for i in 5:
		var a := PI + (i - 2) * 0.55
		g.box(_v(sin(a) * 0.178 * b, 0.06, cos(a) * 0.15 * b), _v(0.06, 0.085, 0.04), Color("6a6e70"), _v(0, a, 0))
	g.on(CHEST, CLOTH); g.cyl(_v(0, -0.02, 0), _v(0, 0.24, 0), 0.155 * b, 0.19 * b, canv, 10, false, 0.8)
	# corselet with bolted collar
	g.on(CHEST, METAL); g.blob(_v(0, 0.24, 0), _v(0.225 * b, 0.17, 0.18 * b), met, 11, 5, false, Vector3.ZERO, 0, 0.55); g.ring(_v(0, 0.235, 0), Vector3.UP, 0.2 * b, 0.02, BRASS, 14, 4)
	g.ring(_v(0, 0.39, 0), Vector3.UP, 0.12 * b, 0.026, BRASS, 12, 5)

func _port(bone: int, c: Vector3, dir: Vector3, r: float, em := 1.1, col := GLOW_T) -> void:
	var d := dir.normalized(); g.on(bone, METAL); g.ring(c, d, r, r * 0.24, BRASS, 12, 5)
	g.on(bone, GLOSS, em); g.cyl(c - d * r * 0.2, c + d * r * 0.12, r * 0.95, r * 0.8, col, 12)

func _coral(bone: int, base: Vector3, up: Vector3, h: float, col := CORAL, seed_ := 0) -> void:
	g.on(bone, BARK, 0.12)
	for k in 6:
		var a := k * 2.1 + seed_; var d := (up + _v(cos(a), 0.0, sin(a)) * (0.35 + 0.16 * (k % 4))).normalized(); var m := base + d * h * 0.55
		g.cyl(base, m, h * 0.13, h * 0.09, col, 5); var t := m + (d + _v(sin(a) * 0.6, 0.5, cos(a) * 0.6)).normalized() * h * 0.45
		g.cyl(m, t, h * 0.09, h * 0.06, col.lightened(0.12), 5); g.blob(t, Vector3.ONE * h * 0.085, col.lightened(0.3), 5, 3)

func tid_harpooner() -> void:
	_tid_limbs(); _tid_torso()
	g.on(HEAD, METAL); g.blob(_v(0, 0.125, 0), Vector3.ONE * 0.158, COP, 12, 8); g.ring(_v(0, 0.125, 0), Vector3.RIGHT, 0.158, 0.012, BRASS, 16, 4)
	_port(HEAD, _v(0, 0.125, -0.145), Vector3.FORWARD, 0.082)
	for s: int in [-1, 1]:
		_port(HEAD, _v(0.146 * s, 0.14, -0.02), _v(s, 0.1, 0), 0.046, 0.7)
	g.on(HEAD, METAL); g.cyl(_v(0, 0.27, 0), _v(0, 0.32, 0), 0.036, 0.028, BRASS, 8)
	_coral(UAL, _v(-0.05, 0.07, 0.02), _v(-0.9, 0.7, 0.2), 0.27); g.on(UAL, METAL, 0, 0.0); g.blob(_v(-0.01, 0.01, 0), _v(0.105, 0.1, 0.11), COP, 9, 4, false, Vector3.ZERO, 0, 0.6)
	g.on(UAR, METAL, 0, 0.85); g.blob(_v(0.01, 0.01, 0), _v(0.115, 0.105, 0.12), TEAL, 9, 4, false, Vector3.ZERO, 0, 0.6)
	g.on(CHEST, METAL); g.cyl(_v(0, 0.02, 0.2), _v(0, 0.3, 0.2), 0.085, 0.085, COPD, 9); g.blob(_v(0, 0.3, 0.2), _v(0.085, 0.06, 0.085), COPD, 9, 4); g.on(CHEST, CLOTH); g.tube([_v(0, 0.35, 0.2), _v(0.1, 0.44, 0.19), _v(0.11, 0.5, 0.12)], 0.024, 0.024, CANVD, 6)
	g.on(CHEST, CLOTH)
	for k in 3:
		g.ring(_v(-0.02, 0.1 + 0.02 * k, 0.0), _v(0.5, 1, 0.1), 0.21, 0.013, ROPE, 14, 3)
	g.on(HIPS, METAL)
	for k in 3:
		g.cyl(_v(-0.17, 0.08 - k * 0.005, -0.05 + k * 0.05), _v(-0.21, -0.3, -0.03 + k * 0.05), 0.01, 0.01, STL, 4)
		g.cyl(_v(-0.21, -0.3, -0.03 + k * 0.05), _v(-0.217, -0.38, -0.03 + k * 0.05), 0.025, 0.0, STL.lightened(0.2), 4, true)

func tid_depthcharger() -> void:
	rig.merge({"sh": _v(0.29, 0.33, 0), "neck": _v(0, 0.38, -0.02)}, true)
	_tid_limbs(1.2, Color("5c6a5e"), COPD.lightened(0.1)); _tid_torso(1.24, Color("5c6a5e"), COPD.lightened(0.1))
	# wide drum helmet lying on its side, two round lights
	g.on(HEAD, METAL)
	g.cyl(_v(-0.2, 0.12, 0), _v(0.2, 0.12, 0), 0.14, 0.14, COP, 12)
	for x: float in [-0.2, -0.07, 0.07, 0.2]:
		g.ring(_v(x, 0.12, 0), Vector3.RIGHT, 0.14, 0.015, BRASS, 12, 4)
	for s: int in [-1, 1]:
		_port(HEAD, _v(0.1 * s, 0.13, -0.135), Vector3.FORWARD, 0.054, 1.3)
		g.on(HEAD, METAL)
		g.blob(_v(0.2 * s, 0.12, 0), _v(0.05, 0.12, 0.12), COP, 9, 4)
	# rack of charges
	g.on(CHEST, METAL); g.box(_v(0, 0.16, 0.23), _v(0.5, 0.05, 0.22), CANVD); g.box(_v(0, 0.36, 0.2), _v(0.5, 0.04, 0.1), CANVD)
	for k in 3:
		var x := (k - 1) * 0.19; g.on(CHEST, PAINT, 0, 0.75 if k == 1 else 0.0); g.cyl(_v(x, 0.1, 0.29), _v(x, 0.5, 0.29), 0.088, 0.088, TEAL.darkened(0.25) if k != 1 else TEAL, 9)
		g.on(CHEST, METAL); g.ring(_v(x, 0.2, 0.29), Vector3.UP, 0.09, 0.012, BRASS, 10, 3); g.ring(_v(x, 0.41, 0.29), Vector3.UP, 0.09, 0.012, BRASS, 10, 3); g.on(CHEST, GLOSS, 1.8); g.cyl(_v(x, 0.5, 0.29), _v(x, 0.53, 0.29), 0.028, 0.022, CORAL, 7)
	for s: int in [-1, 1]:
		g.on(_ua(s), METAL)
		g.blob(_v(0.02 * s, 0.01, 0), _v(0.14, 0.13, 0.15), COPD.lightened(0.05), 9, 4, false, Vector3.ZERO, 0, 0.6)
		g.ring(_v(0.02 * s, -0.02, 0), Vector3.UP, 0.138, 0.016, BRASS, 12, 4)
	for k in 5:
		g.on(HIPS, BARK)
		g.blob(_v(-0.12 + 0.06 * k, -0.08 - 0.02 * (k % 2), -0.17), Vector3.ONE * 0.025, Color("d8d2c0"), 5, 3, true)

func tid_angler() -> void:
	rig.merge({"hip": 0.96, "thigh": 0.45, "shin": 0.43, "sh": _v(0.19, 0.32, 0), "lean": 0.08}, true)
	_tid_limbs(0.82, Color("37504c"), Color("5a665c")); _tid_torso(0.84, Color("37504c"), Color("5a665c"))
	# tall narrow bell with a slot of small ports and a lure lamp on a bent rod
	g.on(HEAD, METAL); g.cyl(_v(0, -0.03, 0), _v(0, 0.2, 0), 0.115, 0.105, Color("5a665c"), 10); g.blob(_v(0, 0.2, 0), _v(0.105, 0.11, 0.105), Color("5a665c"), 10, 5, false, Vector3.ZERO, 0, 0.5)
	for k in 3:
		_port(HEAD, _v(0, 0.04 + k * 0.078, -0.108), Vector3.FORWARD, 0.03 - 0.003 * k, 1.0)
	g.on(HEAD, METAL); g.tube([_v(0, 0.29, 0.02), _v(0, 0.46, -0.02), _v(0, 0.52, -0.16), _v(0, 0.47, -0.31), _v(0, 0.4, -0.36)], 0.014, 0.007, BRASS, 5)
	g.on(HEAD, GLOSS, 2.8); g.blob(_v(0, 0.365, -0.365), Vector3.ONE * 0.042, Color("ffd9a0"), 8, 6); g.on(HEAD, METAL); g.ring(_v(0, 0.4, -0.363), Vector3.UP, 0.026, 0.009, BRASS, 8, 3)
	# kelp mantle
	rig.aux[A2] = {"parent": CHEST, "at": _v(0, 0.38, 0.09), "anim": "cape"}
	g.on(A2, LEAF)
	for k in 9:
		var x := (k - 4) * 0.055
		g.leaf(_v(x, 0.03, 0.01 + 0.01 * (k % 2)), _v(x * 1.7, -0.72 - 0.13 * ((k * 3) % 4) * 0.5, 0.12 + 0.02 * (k % 3)), 0.1, [KELP, KELP.darkened(0.25), Color("4e5a50")][k % 3], Vector3.BACK, 0.45, 0.1)
	for s: int in [-1, 1]:
		g.on(_ua(s), LEAF, 0, 0.7)
		for k in 3:
			g.leaf(_v(0.0, 0.07, (k - 1) * 0.05), _v(0.1 * s, -0.26 - 0.03 * k, (k - 1) * 0.08), 0.085, KELP if k % 2 else TEAL.darkened(0.2), _v(s, 0.2, 0))
	g.on(CHEST, METAL); g.ring(_v(0.1, 0.12, -0.16), Vector3.BACK, 0.05, 0.018, BRASS, 10, 4)

func tid_bosun() -> void:
	rig.merge({"sh": _v(0.25, 0.33, 0)}, true)
	_tid_limbs(1.08, Color("5b6466"), COP); _tid_torso(1.08, Color("5b6466"), COP)
	_port(CHEST, _v(0, 0.2, -0.17), _v(0, 0.12, -1), 0.095, 0.9)
	# low dome with a wraparound band window and a pressure chimney
	g.on(HEAD, METAL); g.blob(_v(0, 0.08, 0), _v(0.165, 0.175, 0.165), COP.lightened(0.06), 12, 6, false, Vector3.ZERO, 0, 0.62); g.on(HEAD, GLOSS, 1.0); g.cyl(_v(0, 0.065, -0.012), _v(0, 0.125, -0.012), 0.166, 0.163, GLOW_T, 12, false, 1.0, false)
	g.on(HEAD, METAL)
	g.ring(_v(0, 0.06, -0.006), Vector3.UP, 0.165, 0.016, BRASS, 14, 4)
	g.ring(_v(0, 0.13, -0.006), Vector3.UP, 0.16, 0.014, BRASS, 14, 4)
	for i in 5:
		var a := PI + (i - 2) * 0.6
		g.box(_v(sin(a) * 0.172, 0.095, cos(a) * 0.172 - 0.01), _v(0.018, 0.07, 0.018), BRASS, _v(0, a, 0))
	g.cyl(_v(0.07, 0.2, 0.05), _v(0.07, 0.34, 0.06), 0.03, 0.03, COPD, 7); g.cyl(_v(0.07, 0.34, 0.06), _v(0.07, 0.37, 0.06), 0.045, 0.02, BRASS, 7)
	# valve wheel and bellows pack
	g.on(CHEST, METAL); g.cyl(_v(-0.11, 0.0, 0.22), _v(-0.11, 0.38, 0.22), 0.095, 0.095, COPD, 9); g.blob(_v(-0.11, 0.38, 0.22), _v(0.095, 0.06, 0.095), COPD, 9, 4)
	g.on(CHEST, CLOTH)
	for k in 5:
		g.cyl(_v(0.11, 0.0 + k * 0.075, 0.22), _v(0.11, 0.06 + k * 0.075, 0.22), 0.1, 0.075, CANVD if k % 2 else CANVD.lightened(0.15), 9)
	g.on(CHEST, METAL, 0, 0.9)
	g.ring(_v(0, 0.28, 0.35), Vector3.BACK, 0.13, 0.02, CORAL, 14, 5)
	g.on(CHEST, METAL)
	for k in 3:
		g.box(_v(0, 0.28, 0.35), _v(0.25, 0.022, 0.018), BRASS, _v(0, 0, k * PI / 3))
	g.cyl(_v(0, 0.28, 0.24), _v(0, 0.28, 0.37), 0.03, 0.03, BRASS, 7)
	g.on(CHEST, CLOTH)
	for s: int in [-1, 1]:
		g.tube([_v(0.11 * s, 0.4, 0.22), _v(0.22 * s, 0.5, 0.12), _v(0.21 * s, 0.4, -0.08), _v(0.12 * s, 0.26, -0.17)], 0.022, 0.022, RUB, 6)
	g.on(HIPS, CLOTH); g.box(_v(-0.2, -0.04, 0), _v(0.08, 0.17, 0.16), CANVD); g.on(HIPS, METAL); g.box(_v(0.2, -0.06, 0.02), _v(0.03, 0.3, 0.05), STL, _v(0.2, 0, 0)); g.ring(_v(0.2, 0.1, -0.02), Vector3.RIGHT, 0.035, 0.014, STL, 7, 3, true)
	for s: int in [-1, 1]:
		g.on(_ua(s), METAL)
		g.blob(_v(0.01 * s, 0.01, 0), _v(0.11, 0.1, 0.115), COP, 9, 4, false, Vector3.ZERO, 0, 0.6)
	g.on(UAR, CLOTH, 0, 1.0); g.ring(_v(0, -0.14, 0), Vector3.UP, 0.088, 0.02, TEAL, 10, 4)

func tid_eel() -> void:
	rig.merge({"hip": 0.96, "thigh": 0.45, "shin": 0.43, "sh": _v(0.19, 0.33, 0), "lean": 0.12}, true)
	var rb := Color("1f4650"); var bl := Color("7dfcff"); var ua: float = rig.ua; var fa: float = rig.fa
	for s: int in [-1, 1]:
	# ringed rubber skin-suit
		for j: Array in [[_ua(s), ua, 0.062, 0.05], [_fa(s), fa, 0.052, 0.045], [_th(s), 0.45, 0.092, 0.062], [_sh(s), 0.43, 0.064, 0.05]]:
			g.on(j[0], GLOSS)
			g.cyl(_v(0, 0.03, 0), _v(0, -j[1], 0), j[2], j[3], rb, 8)
			for k in 3:
				g.ring(_v(0, -j[1] * (0.2 + 0.28 * k), 0), Vector3.UP, lerpf(j[2], j[3], 0.2 + 0.28 * k), 0.013, RUB, 9, 3)
		g.on(_fa(s), METAL); g.blob(_v(0, -fa, 0), _v(0.045, 0.06, 0.05), COPD, 7, 4); g.on(_sh(s), METAL); g.blob(_v(0, 0, -0.035), _v(0.058, 0.07, 0.05), COP, 8, 4)
		g.on(_ft(s), GLOSS); g.box(_v(0, -0.055, -0.07), _v(0.11, 0.08, 0.3), RUB, Vector3.ZERO, Vector2(0.7, 0.6)); g.on(_ft(s), LEAF); g.leaf(_v(0, -0.06, 0.05), _v(0, 0.02, 0.24), 0.1, TEAL, Vector3.RIGHT)
		g.on(_ua(s), METAL); g.blob(_v(0.01 * s, 0.01, 0), _v(0.088, 0.08, 0.092), COP, 9, 4, false, Vector3.ZERO, 0, 0.6); g.on(_fa(s), LEAF, 0.2); g.leaf(_v(0, 0.02, 0.05), _v(0, -0.2, 0.17), 0.1, TEAL, Vector3.RIGHT)
	g.on(HIPS, GLOSS); g.cyl(_v(0, -0.1, 0), _v(0, 0.17, 0), 0.13, 0.108, rb, 9, false, 0.82); g.on(CHEST, GLOSS); g.cyl(_v(0, 0, 0), _v(0, 0.38, 0), 0.11, 0.16, rb, 10, false, 0.75); g.box(_v(0, 0.2, -0.1), _v(0.12, 0.3, 0.03), Color("6f7672"), _v(-0.1, 0, 0), Vector2(1.4, 1))
	g.on(CHEST, METAL); g.ring(_v(0, 0.39, 0), Vector3.UP, 0.1, 0.022, COP, 12, 4)
	g.on(CHEST, GLOSS, 2.0)
	for k in 3:
		for s: int in [-1, 1]:
			g.box(_v(0.115 * s, 0.1 + k * 0.08, -0.075), _v(0.012, 0.04, 0.03), bl, _v(0, 0.5 * -s, 0))
	# sleek long helmet with side ports and a tall fin that runs down the back
	g.on(HEAD, METAL)
	g.blob(_v(0, 0.13, -0.02), _v(0.105, 0.115, 0.17), COP, 10, 7, false, _v(-0.12, 0, 0))
	for s: int in [-1, 1]:
		_port(HEAD, _v(0.088 * s, 0.145, -0.09), _v(s, 0.12, -0.62), 0.042, 1.6, bl)
	g.on(HEAD, METAL)
	for k in 3:
		g.box(_v(0, 0.055 - 0.008 * k, -0.14 + 0.035 * k), _v(0.1, 0.012, 0.03), COPD)
	g.on(HEAD, LEAF, 0.3, 0.25)
	for k in 5:
		g.leaf(_v(0, 0.2 + 0.02 * minf(k, 2), -0.09 + k * 0.055), _v(0, 0.42 - 0.035 * absf(k - 1.5), 0.0 + k * 0.085), 0.09, TEAL.lightened(0.1), Vector3.RIGHT, 0.5, 0.05)
	g.on(CHEST, LEAF, 0.25, 0.25)
	for k in 4:
		g.leaf(_v(0, 0.36 - k * 0.09, 0.1), _v(0, 0.34 - k * 0.1, 0.27 - 0.025 * k), 0.1, TEAL, Vector3.RIGHT)
	rig.aux[A2] = {"parent": HIPS, "at": _v(0, 0.02, 0.1), "anim": "tail"}
	g.on(A2, GLOSS); g.tube([_v(0, 0, 0), _v(0, -0.12, 0.14), _v(0, -0.32, 0.26), _v(0, -0.5, 0.44), _v(0, -0.54, 0.66)], 0.062, 0.012, rb, 7); g.on(A2, LEAF, 0.25); g.leaf(_v(0, -0.36, 0.3), _v(0, -0.46, 0.84), 0.2, TEAL, Vector3.RIGHT, 0.6, 0.05)

func hero_brine() -> void:
	rig.merge({"hip": 1.0, "thigh": 0.47, "shin": 0.44, "sh": _v(0.29, 0.38, 0), "neck": _v(0, 0.46, 0), "ua": 0.31, "fa": 0.3, "k": 1.12, "style": "chain"}, true)
	var navy := Color("24485a")
	_tid_limbs(1.12, Color("4b5a55"), COPD.lightened(0.08)); _tid_torso(1.2, Color("4b5a55"), COP)
	g.on(CHEST, CLOTH)
	for s: int in [-1, 1]:
		g.box(_v(0.13 * s, 0.16, -0.155), _v(0.17, 0.34, 0.05), navy, _v(-0.08, 0.3 * s, 0))
		g.box(_v(0.075 * s, 0.22, -0.2), _v(0.05, 0.3, 0.03), CORAL.darkened(0.15), _v(-0.08, 0.2 * s, 0.12 * s))
		g.on(CHEST, METAL)
		for k in 3:
			g.blob(_v(0.17 * s, 0.08 + k * 0.09, -0.195), Vector3.ONE * 0.018, BRASS, 6, 3)
			g.on(CHEST, CLOTH)
	g.box(_v(0, 0.2, 0.14), _v(0.42, 0.4, 0.09), navy, Vector3.ZERO, Vector2(1.05, 1)); g.cyl(_v(0, 0.34, 0.02), _v(0, 0.5, 0.05), 0.17, 0.23, navy, 9, true, 0.9, false)
	# weathered captain's face behind a half-helm, white braided beard, tall coral crown
	var sk := Color("5f4030")
	g.on(HEAD, CLOTH); g.blob(_v(0, 0.12, 0), _v(0.098, 0.12, 0.105), sk, 10, 7); g.cyl(_v(0, 0.12, -0.1), _v(0, 0.09, -0.13), 0.017, 0.017, sk.lightened(0.05), 5)
	g.blob(_v(0, 0.03, -0.075), _v(0.085, 0.07, 0.065), Color("dcd8cc"), 9, 5)
	for k in 3:
		var x := (k - 1) * 0.045
		g.on(HEAD, CLOTH); g.cyl(_v(x, 0.02, -0.11), _v(x * 0.9, -0.16 + absf(k - 1) * 0.05, -0.17), 0.034, 0.014, Color("cfcabc"), 6)
		g.on(HEAD, METAL); g.ring(_v(x * 0.95, -0.08 + absf(k - 1) * 0.03, -0.143), _v(0, 1, 0.3), 0.024, 0.008, BRASS, 7, 3)
	g.on(HEAD, METAL); g.blob(_v(0, 0.15, 0.015), _v(0.135, 0.14, 0.135), COP, 11, 5, false, _v(0.25, 0, 0), 0, 0.52); g.ring(_v(0, 0.155, 0.01), _v(0, 1, 0.25), 0.134, 0.016, BRASS, 14, 4)
	_port(HEAD, _v(0.043, 0.13, -0.105), Vector3.FORWARD, 0.032, 1.4); g.on(HEAD, GLOSS, 0.2); g.blob(_v(-0.04, 0.13, -0.098), _v(0.014, 0.011, 0.01), Color("f5f2e6"), 6, 3)
	for k in 5:
		_coral(HEAD, _v((k - 2) * 0.052, 0.27 - absf(k - 2) * 0.03, 0.02), _v((k - 2) * 0.35, 1, 0.1), 0.17 - absf(k - 2) * 0.025, CORAL, k)
	rig.aux[A2] = {"parent": HIPS, "at": _v(0, 0.12, 0.12), "anim": "cape"}
	g.on(A2, CLOTH); g.drape([[0, 0.19, 0], [-0.3, 0.26, 0.06], [-0.62, 0.3, 0.11], [-0.78, 0.28, 0.13]], navy, Color("162a34")); g.on(HIPS, CLOTH, 0, 1.0); g.ring(_v(0, 0.12, 0), _v(0.1, 1, 0), 0.2, 0.034, TEAL, 12, 4)
	for s: int in [-1, 1]:
		g.on(_ua(s), CLOTH)
		g.cyl(_v(0, 0.06, 0), _v(0, -0.26, 0), 0.105, 0.09, navy, 8)
		g.on(_ua(s), METAL)
		g.bone = CHEST; g.box(_v(0.27 * s, 0.445, 0), _v(0.22, 0.045, 0.21), BRASS, _v(0, 0, -0.22 * s), Vector2(0.85, 0.85))
		g.on(_ua(s), CLOTH)
		for k in 5:
			g.cyl(_v(0.12 * s, 0.05, (k - 2) * 0.04), _v(0.135 * s, -0.05, (k - 2) * 0.045), 0.012, 0.01, ROPE, 4)
	_coral(UAL, _v(-0.03, 0.09, 0.05), _v(-0.3, 1, 0.3), 0.16)
	rig.aux[A0] = {"parent": W0, "at": Vector3.ZERO, "anim": "anchor"}; rig.aux[A1] = {"parent": W0, "at": Vector3.ZERO, "anim": "chain"}
	# anchor hangs along -Z from its ring; chain is one metre long and stretched to fit
	g.on(A0, METAL); g.ring(_v(0, 0, 0.03), Vector3.UP, 0.055, 0.018, STL, 9, 4); g.cyl(_v(0, 0, 0), _v(0, 0, -0.62), 0.04, 0.05, Color("4c5a5c"), 6, true); g.cyl(_v(-0.2, 0, -0.1), _v(0.2, 0, -0.1), 0.026, 0.026, Color("4d4a45"), 6)
	g.on(A0, METAL)
	for s: int in [-1, 1]:
		g.tube([_v(0, 0, -0.62), _v(0.2 * s, 0, -0.55), _v(0.33 * s, 0, -0.36)], 0.055, 0.035, Color("4c5a5c"), 6, true)
		g.leaf(_v(0.3 * s, 0, -0.46), _v(0.35 * s, 0, -0.22), 0.17, STL, Vector3.RIGHT)
	_coral(A0, _v(0.06, 0.03, -0.5), _v(0.3, 1, 0), 0.12, CORAL, 2)
	g.on(A1, METAL)
	for k in 14:
		g.ring(_v(0, 0, -(k + 0.5) / 14.0), Vector3.UP if k % 2 else Vector3.RIGHT, 0.034, 0.011, STL.darkened(0.15), 6, 3)

func hero_lampwright() -> void:
	rig.merge({"hip": 1.0, "thigh": 0.46, "shin": 0.45, "sh": _v(0.24, 0.36, 0), "neck": _v(0, 0.44, 0), "k": 1.05, "height": 2.0}, true)
	_tid_limbs(0.95, Color("3b4a52"), BRASS.darkened(0.25)); _tid_torso(0.98, Color("3b4a52"), BRASS.darkened(0.25))
	# lantern-room head: glazed cylinder, gallery rail, tiled cone and a turning beam inside
	g.on(HEAD, METAL)
	g.cyl(_v(0, -0.03, 0), _v(0, 0.03, 0), 0.1, 0.165, BRASS, 10)
	g.ring(_v(0, 0.085, 0), Vector3.UP, 0.175, 0.009, BRASS, 14, 3)
	for i in 7:
		var a := TAU * i / 7.0
		g.cyl(_v(sin(a) * 0.17, 0.02, cos(a) * 0.17), _v(sin(a) * 0.175, 0.085, cos(a) * 0.175), 0.007, 0.007, BRASS, 4)
	for i in 6:
		var a := TAU * (i + 0.5) / 6.0
		g.cyl(_v(sin(a) * 0.118, 0.03, cos(a) * 0.118), _v(sin(a) * 0.118, 0.24, cos(a) * 0.118), 0.012, 0.012, COPD, 5)
	g.on(HEAD, METAL, 0, 0.6); g.cyl(_v(0, 0.235, 0), _v(0, 0.4, 0), 0.165, 0.03, TEAL.darkened(0.3), 9, true); g.on(HEAD, METAL); g.blob(_v(0, 0.42, 0), Vector3.ONE * 0.034, BRASS, 7, 4); g.cyl(_v(0, 0.44, 0), _v(0, 0.55, 0), 0.007, 0.002, BRASS, 4)
	rig.aux[A0] = {"parent": HEAD, "at": _v(0, 0.135, 0), "anim": "spiny"}
	g.on(A0, GLOSS, 3.0); g.cyl(_v(0, -0.09, 0), _v(0, 0.09, 0), 0.062, 0.062, Color("ffe28a"), 8); g.on(A0, GLOSS, 3.6); g.cyl(_v(0, 0, 0.03), _v(0, 0, -0.1), 0.045, 0.07, Color("fff4cf"), 8); g.cyl(_v(0, 0, -0.03), _v(0, 0, 0.1), 0.045, 0.07, Color("fff4cf"), 8)
	# netted keeper's robe with floats and a ring of spare bulbs
	rig.aux[A2] = {"parent": HIPS, "at": _v(0, 0.12, 0.1), "anim": "cape"}
	g.on(A2, CLOTH); g.drape([[0, 0.17, 0], [-0.3, 0.25, 0.06], [-0.6, 0.29, 0.1], [-0.86, 0.32, 0.12]], Color("2f5560"), Color("152a33")); g.on(HIPS, CLOTH); g.drape([[0.12, 0.13, -0.15], [-0.25, 0.14, -0.2], [-0.62, 0.12, -0.21]], Color("2f5560"), Color("152a33"), -0.15)
	g.on(CHEST, CLOTH)
	g.cyl(_v(0, 0.12, 0), _v(0, 0.4, 0), 0.285, 0.13, Color("2f5560"), 9, true, 0.85, false)
	g.on(CHEST, CLOTH)
	for k in 9:
		var a := TAU * k / 9.0
		g.cyl(_v(sin(a) * 0.13, 0.4, cos(a) * 0.11), _v(sin(a + 0.35) * 0.29, 0.12, cos(a + 0.35) * 0.25), 0.007, 0.007, ROPE, 3)
		g.cyl(_v(sin(a) * 0.13, 0.4, cos(a) * 0.11), _v(sin(a - 0.35) * 0.29, 0.12, cos(a - 0.35) * 0.25), 0.007, 0.007, ROPE, 3)
	for k in 5:
		var a := PI + (k - 2) * 0.42
		g.on(CHEST, GLOSS, 1.6)
		g.blob(_v(sin(a) * 0.28, 0.1, cos(a) * 0.24), Vector3.ONE * 0.03, Color("ffe28a"), 7, 5)
	g.on(CHEST, METAL); g.cyl(_v(0, 0.0, 0.2), _v(0, 0.36, 0.22), 0.1, 0.1, COPD, 9); _coral(CHEST, _v(-0.17, 0.36, 0.06), _v(-0.4, 1, 0), 0.17, CORAL, 1)

# ================================================================== WEAPONS. Origin = right-hand grip, barrel along -Z.

func _weapon(id: String, fac: String, b: int) -> Dictionary:
	var w := {"id": id, "style": "rifle", "lg": _v(0, 0.03, -0.32), "muzzle": _v(0, 0.08, -0.62), "bow": false}
	match id:
		"amber_repeater":
			# laminated stock, blackened receiver, resin cell that shows what is left
			w.muzzle = _v(0, 0.08, -0.62)
			g.on(b, BARK); g.box(_v(0, 0.03, 0.22), _v(0.046, 0.12, 0.24), CHARL, _v(0.14, 0, 0), Vector2(0.85, 1)); g.box(_v(0, 0.065, -0.28), _v(0.058, 0.06, 0.24), CHARL)
			g.on(b, METAL); g.box(_v(0, 0.075, -0.02), _v(0.062, 0.1, 0.28), SOOT.lightened(0.12)); g.cyl(_v(0, 0.085, -0.38), _v(0, 0.085, -0.58), 0.019, 0.019, SOOT.lightened(0.2), 8); g.cyl(_v(0, 0.085, -0.54), _v(0, 0.085, -0.63), 0.03, 0.026, SOOT, 8)
			g.box(_v(0, 0.145, -0.03), _v(0.022, 0.03, 0.2), SOOT); g.cyl(_v(0, 0.04, 0.05), _v(0, -0.07, 0.08), 0.022, 0.02, SOOT, 6)
			g.box(_v(0, -0.02, -0.1), _v(0.044, 0.15, 0.075), SOOT, _v(-0.18, 0, 0)); g.on(b, GLOSS, 1.1); g.box(_v(0, -0.01, -0.1), _v(0.048, 0.07, 0.022), AMB, _v(-0.18, 0, 0))
		"thorn_mortar":
			w.merge({"style": "launcher", "lg": _v(-0.02, 0.05, -0.3), "muzzle": _v(0, 0.16, -0.66)}, true)
			g.on(b, METAL); g.cyl(_v(0, 0.155, 0.42), _v(0, 0.16, -0.5), 0.08, 0.08, SOOT.lightened(0.14), 10); g.cyl(_v(0, 0.16, -0.48), _v(0, 0.16, -0.58), 0.082, 0.1, SOOT, 10); g.cyl(_v(0, 0.155, 0.4), _v(0, 0.155, 0.5), 0.082, 0.11, SOOT, 10, false, 1.0, false)
			g.on(b, BARK)
			for z: float in [-0.3, -0.02, 0.22]: g.cyl(_v(0, 0.157, z), _v(0, 0.157, z - 0.12), 0.094, 0.094, CHARL, 8, true)
			g.on(b, METAL); g.cyl(_v(0, 0.16, -0.5), _v(0, 0.16, -0.8), 0.055, 0.0, STL.darkened(0.2), 6, true); g.box(_v(-0.1, 0.24, -0.1), _v(0.03, 0.09, 0.14), SOOT)
			g.cyl(_v(0, 0.1, 0), _v(0, -0.06, 0.03), 0.026, 0.024, SOOT, 6); g.cyl(_v(-0.01, 0.1, -0.3), _v(-0.01, -0.02, -0.3), 0.024, 0.024, SOOT, 6)
			g.on(b, GLOSS, 1.2); g.cyl(_v(-0.1, 0.25, -0.172), _v(-0.1, 0.25, -0.18), 0.018, 0.018, AMB, 8)
		"longbough":
			w.merge({"lg": _v(0, 0.035, -0.4), "muzzle": _v(0, 0.1, -1.2)}, true)
			g.on(b, BARK); g.box(_v(0, 0.02, 0.25), _v(0.044, 0.13, 0.28), CHARL, _v(0.12, 0, 0), Vector2(0.8, 1)); g.box(_v(0, 0.06, -0.28), _v(0.05, 0.055, 0.5), CHARL)
			g.on(b, METAL); g.box(_v(0, 0.08, 0.0), _v(0.052, 0.07, 0.26), SOOT.lightened(0.1)); g.cyl(_v(0, 0.095, -0.1), _v(0, 0.095, -1.1), 0.017, 0.013, SOOT.lightened(0.18), 8); g.cyl(_v(0, 0.095, -1.06), _v(0, 0.095, -1.2), 0.024, 0.024, SOOT, 8)
			g.cyl(_v(0, 0.165, 0.09), _v(0, 0.165, -0.2), 0.024, 0.03, SOOT, 9); g.box(_v(0, 0.13, -0.05), _v(0.02, 0.04, 0.12), SOOT); g.cyl(_v(0, 0.04, 0.05), _v(0, -0.06, 0.09), 0.02, 0.018, SOOT, 6); g.cyl(_v(0.03, 0.09, 0.05), _v(0.09, 0.07, 0.07), 0.008, 0.012, STL, 5)
			g.on(b, GLOSS, 1.0); g.cyl(_v(0, 0.165, -0.195), _v(0, 0.165, -0.205), 0.026, 0.026, AMB, 9)
			g.on(b, CLOTH)
			for z: float in [-0.42, -0.3, -0.62]: g.ring(_v(0, 0.085, z), Vector3.BACK, 0.03, 0.012, WRAP, 8, 4)
			g.leaf(_v(0, 0.07, -0.62), _v(0.03, -0.09, -0.6), 0.05, OIL, Vector3.RIGHT); g.leaf(_v(0, 0.07, -0.42), _v(-0.03, -0.07, -0.4), 0.05, WRAP, Vector3.RIGHT)
		"sporecaster":
			w.merge({"muzzle": _v(0, 0.08, -0.6), "lg": _v(0, 0.02, -0.28)}, true)
			g.on(b, BARK); g.box(_v(0, 0.03, 0.2), _v(0.05, 0.12, 0.22), CHARL, _v(0.16, 0, 0), Vector2(0.85, 1)); g.cyl(_v(0, 0.055, -0.2), _v(0, 0.055, -0.36), 0.045, 0.045, CHARL, 8, true)
			g.on(b, METAL); g.box(_v(0, 0.075, 0.0), _v(0.075, 0.11, 0.26), SOOT.lightened(0.12)); g.cyl(_v(0, 0.09, -0.1), _v(0, 0.09, -0.5), 0.036, 0.036, SOOT.lightened(0.18), 9); g.cyl(_v(0, 0.09, -0.48), _v(0, 0.09, -0.6), 0.04, 0.075, SOOT, 9, false, 1, false)
			g.cyl(_v(0, 0.04, 0.05), _v(0, -0.07, 0.08), 0.022, 0.02, SOOT, 6); g.cyl(_v(-0.06, 0.03, -0.02), _v(0.06, 0.03, -0.02), 0.062, 0.062, STL.darkened(0.35), 10)
			g.on(b, GLOSS, 0.8); g.cyl(_v(0.061, 0.03, -0.02), _v(0.066, 0.03, -0.02), 0.03, 0.03, Color("b9c77a"), 9)
		"hornet_vine":
			w.merge({"muzzle": _v(0, 0.07, -0.52), "lg": _v(0, 0.0, -0.24)}, true)
			g.on(b, METAL); g.box(_v(0, 0.07, -0.04), _v(0.07, 0.1, 0.34), SOOT.lightened(0.12), Vector3.ZERO, Vector2(0.8, 0.95)); g.cyl(_v(0, 0.075, -0.2), _v(0, 0.075, -0.5), 0.032, 0.03, SOOT.lightened(0.2), 9)
			for k in 4: g.ring(_v(0, 0.075, -0.26 - k * 0.06), Vector3.BACK, 0.033, 0.008, SOOT, 9, 3)
			g.cyl(_v(0, 0.045, 0.04), _v(0, -0.07, 0.07), 0.021, 0.019, SOOT, 6); g.cyl(_v(0, 0.03, -0.24), _v(0, -0.05, -0.25), 0.018, 0.02, SOOT, 6)
			g.tube([_v(0.02, 0.06, 0.13), _v(0.02, 0.03, 0.27)], 0.01, 0.01, STL, 5); g.box(_v(0, 0.02, 0.28), _v(0.05, 0.1, 0.02), SOOT)
			g.on(b, BARK); g.cyl(_v(-0.05, -0.01, -0.08), _v(0.05, -0.01, -0.08), 0.075, 0.075, CHARL, 10, true); g.on(b, GLOSS, 1.1); g.box(_v(0, -0.01, -0.156), _v(0.05, 0.05, 0.008), Color("d6e07a"))
		"rivet_gun":
			w.merge({"muzzle": _v(0, 0.08, -0.6)}, true)
			g.on(b, METAL)
			g.box(_v(0, 0.075, -0.03), _v(0.095, 0.14, 0.34), SUIT.lightened(0.1))
			g.cyl(_v(0, 0.09, -0.2), _v(0, 0.09, -0.5), 0.038, 0.034, STL, 8)
			g.cyl(_v(0, 0.09, -0.5), _v(0, 0.09, -0.6), 0.05, 0.026, STL.darkened(0.25), 8)
			for k in 4:
				g.ring(_v(0, 0.09, -0.26 - k * 0.05), Vector3.BACK, 0.044, 0.01, RUST, 9, 3)
			g.cyl(_v(0, 0.02, 0.05), _v(0, -0.08, 0.08), 0.026, 0.024, SOOT, 6)
			g.box(_v(0, 0.05, 0.22), _v(0.05, 0.1, 0.17), SOOT, _v(0.15, 0, 0))
			g.cyl(_v(0, 0.06, -0.32), _v(0, -0.02, -0.32), 0.02, 0.022, SOOT, 6)
			g.on(b, PAINT); g.box(_v(0, 0.155, -0.03), _v(0.07, 0.03, 0.26), ORG); g.cyl(_v(-0.055, 0.02, -0.07), _v(0.055, 0.02, -0.07), 0.07, 0.07, HAZ, 10)
		"slag_thrower":
			w.merge({"style": "launcher", "lg": _v(-0.02, 0.05, -0.28), "muzzle": _v(0, 0.17, -0.62)}, true)
			g.on(b, METAL)
			g.cyl(_v(0, 0.15, 0.38), _v(0, 0.16, -0.42), 0.09, 0.09, SOOT.lightened(0.14), 9)
			g.cyl(_v(0, 0.16, -0.42), _v(0, 0.16, -0.6), 0.075, 0.13, STL.darkened(0.2), 9, false, 1.0, false)
			for z: float in [0.3, 0.05, -0.2, -0.4]:
				g.ring(_v(0, 0.155, z), Vector3.BACK, 0.092, 0.016, STL, 10, 4)
			g.cyl(_v(0, 0.1, 0), _v(0, -0.07, 0.03), 0.028, 0.026, SOOT, 6)
			g.cyl(_v(0, 0.1, -0.28), _v(0, 0.0, -0.28), 0.026, 0.026, SOOT, 6)
			g.on(b, PAINT); g.box(_v(0, 0.27, 0.12), _v(0.13, 0.1, 0.22), ORG, Vector3.ZERO, Vector2(0.8, 0.85)); g.on(b, GLOSS, 1.3); g.box(_v(0.088, 0.16, 0.0), _v(0.014, 0.014, 0.3), SLAG); g.box(_v(-0.088, 0.16, 0.0), _v(0.014, 0.014, 0.3), SLAG); g.on(b, METAL); g.cyl(_v(0, 0.16, -0.5), _v(0, 0.16, -0.51), 0.08, 0.08, SOOT, 9); g.on(b, GLOSS, 1.2); g.cyl(_v(0, 0.16, -0.51), _v(0, 0.16, -0.52), 0.045, 0.04, SLAG, 8)
		"survey_rifle":
			w.merge({"lg": _v(0, 0.04, -0.4), "muzzle": _v(0, 0.09, -1.16)}, true)
			g.on(b, METAL); g.box(_v(0, 0.07, 0.0), _v(0.06, 0.09, 0.36), SOOT.lightened(0.1)); g.box(_v(0, 0.03, 0.25), _v(0.045, 0.11, 0.16), RUST, _v(0.1, 0, 0)); g.cyl(_v(0, 0.02, 0.04), _v(0, -0.08, 0.07), 0.022, 0.02, SOOT, 6); g.cyl(_v(0, 0.09, -0.15), _v(0, 0.09, -1.02), 0.024, 0.024, STL, 7); g.on(b, METAL); g.cyl(_v(0, 0.09, -1.02), _v(0, 0.09, -1.15), 0.034, 0.022, BRASS, 6, true)
			g.on(b, PAINT)
			for k in 4:
				g.cyl(_v(0, 0.09, -0.3 - k * 0.18), _v(0, 0.09, -0.39 - k * 0.18), 0.03, 0.03, HAZ if k % 2 else ORG, 7)
			g.on(b, METAL)
			g.box(_v(0, 0.17, -0.06), _v(0.055, 0.065, 0.2), SUIT)
			g.on(b, GLOSS, 1.3)
			g.cyl(_v(0, 0.17, -0.155), _v(0, 0.17, -0.17), 0.026, 0.026, Color("a8f0d0"), 8)
			g.on(b, METAL)
			for s: int in [-1, 1]:
				g.cyl(_v(0.02 * s, 0.06, -0.62), _v(0.045 * s, 0.03, -0.3), 0.008, 0.008, STL, 4)
		"scrap_blunderbuss":
			w.merge({"lg": _v(0, 0.03, -0.27), "muzzle": _v(0, 0.08, -0.56)}, true)
			g.on(b, METAL); g.cyl(_v(0, 0.08, 0.08), _v(0, 0.08, -0.3), 0.05, 0.05, RUST, 7, true); g.cyl(_v(0, 0.08, -0.3), _v(0, 0.08, -0.54), 0.052, 0.14, STL.darkened(0.15), 8, true, 1, false); g.cyl(_v(0, 0.08, -0.51), _v(0, 0.08, -0.5), 0.12, 0.05, SOOT, 8); g.ring(_v(0, 0.08, -0.54), Vector3.BACK, 0.138, 0.014, BRASS, 9, 4); g.box(_v(0.04, 0.11, -0.14), _v(0.05, 0.07, 0.16), HAZ.darkened(0.2), _v(0, 0, 0.3)); g.box(_v(-0.045, 0.08, -0.05), _v(0.03, 0.08, 0.13), SUIT, _v(0, 0, -0.1)); g.cyl(_v(0, 0.04, 0.04), _v(0, -0.07, 0.07), 0.025, 0.022, SOOT, 6)
			g.on(b, CLOTH); g.box(_v(0, 0.045, 0.2), _v(0.05, 0.12, 0.24), Color("423a35"), _v(0.15, 0, 0), Vector2(0.8, 1)); g.on(b, METAL); g.cyl(_v(-0.06, 0.17, 0.0), _v(0.06, 0.17, 0.0), 0.035, 0.035, BRASS, 8)
		"rotary_drill":
			w.merge({"style": "hip", "lg": _v(-0.04, 0.19, -0.2), "muzzle": _v(0, 0.06, -0.86)}, true)
			g.on(b, METAL); g.box(_v(0, 0.05, 0.02), _v(0.2, 0.2, 0.4), SUIT); g.on(b, PAINT); g.box(_v(0, 0.06, 0.02), _v(0.214, 0.06, 0.41), ORG); g.on(b, METAL); g.tube([_v(-0.02, 0.14, 0.02), _v(-0.04, 0.22, -0.06), _v(-0.04, 0.22, -0.24), _v(-0.02, 0.13, -0.3)], 0.02, 0.02, SOOT, 6); g.cyl(_v(0, 0.06, -0.18), _v(0, 0.06, -0.32), 0.12, 0.1, STL.darkened(0.2), 9); g.on(b, CLOTH); g.tube([_v(0.1, 0.04, 0.1), _v(0.22, 0.0, 0.24), _v(0.2, 0.16, 0.5)], 0.045, 0.045, HAZ.darkened(0.25), 5, true)
			rig.aux[A0] = {"parent": W0, "at": _v(0, 0.06, -0.3), "anim": "barrel"}
			g.on(A0, METAL)
			for k in 5:
				var a := TAU * k / 5.0
				g.cyl(_v(cos(a) * 0.055, sin(a) * 0.055, 0), _v(cos(a) * 0.055, sin(a) * 0.055, -0.52), 0.022, 0.02, STL, 6)
			g.on(A0, METAL); g.cyl(_v(0, 0, -0.18), _v(0, 0, -0.22), 0.088, 0.088, SOOT, 8); g.cyl(_v(0, 0, -0.42), _v(0, 0, -0.47), 0.09, 0.09, HAZ.darkened(0.1), 8)
		"cantor_lance":
			w.merge({"style": "float", "lg": _v(0, 0, -0.34), "muzzle": _v(0, 0.03, -0.78)}, true)
			g.on(b, CRYSTAL, 0.25)
			g.shard(_v(0, 0.03, 0.26), _v(0, 0.03, -0.76), 0.05, LIL, 4, 0.3)
			g.on(b, CRYSTAL, 0.8)
			for s: int in [-1, 1]:
				g.shard(_v(0.06 * s, 0.03, 0.02), _v(0.045 * s, 0.03, -0.42), 0.02, PNK, 4, 0.4)
		"shatter_bell":
			w.merge({"style": "float", "lg": _v(-0.05, 0.02, -0.2), "muzzle": _v(0, 0.04, -0.52)}, true)
			g.on(b, CRYSTAL, 0.15)
			var pr := [[0.24, 0.02], [0.2, 0.075], [0.05, 0.1], [-0.18, 0.125], [-0.34, 0.17], [-0.42, 0.22]]
			for k in 5:
				g.cyl(_v(0, 0.04, pr[k][0]), _v(0, 0.04, pr[k + 1][0]), pr[k][1], pr[k + 1][1], VIO.lightened(0.07 * (k % 2)), 7, true, 1, false)
			g.on(b, CRYSTAL, 0.5); g.cyl(_v(0, 0.04, -0.4), _v(0, 0.04, -0.3), 0.205, 0.1, IND.lightened(0.3), 7, true); g.on(b, GLOSS, 2.4); g.shard(_v(0, 0.04, -0.2), _v(0, 0.04, -0.52), 0.055, PNK, 5, 0.6); g.on(b, CRYSTAL, 0.2); g.ring(_v(0, 0.04, 0.27), Vector3.RIGHT, 0.05, 0.015, LIL, 6, 4, true)
		"prism_needle":
			w.merge({"style": "float", "lg": _v(0, 0.0, -0.42), "muzzle": _v(0, 0.04, -1.2)}, true)
			g.on(b, CRYSTAL, 0.3)
			g.cyl(_v(0, 0.04, 0.2), _v(0, 0.04, -1.18), 0.04, 0.004, Color("e6dcff"), 3, true)
			g.on(b, CRYSTAL, 0.9)
			g.shard(_v(0, 0.12, 0.04), _v(0, 0.12, -0.16), 0.034, ICE, 3, 0.5)
			for k in 3:
				g.ring(_v(0, 0.04, -0.4 - k * 0.2), Vector3.BACK, 0.055 - k * 0.012, 0.008, PNK, 3, 3, true)
		"tuning_fork":
			w.merge({"style": "float", "lg": _v(0, 0, -0.2), "muzzle": _v(0, 0.04, -0.68)}, true)
			g.on(b, CRYSTAL, 0.2)
			g.shard(_v(0, 0.04, 0.3), _v(0, 0.04, -0.2), 0.035, LIL, 4, 0.7)
			g.box(_v(0, 0.04, -0.2), _v(0.17, 0.045, 0.05), LIL)
			for s: int in [-1, 1]:
				g.box(_v(0.07 * s, 0.04, -0.42), _v(0.034, 0.045, 0.44), LIL.lightened(0.1))
			g.on(b, GLOSS, 2.2)
			for k in 3:
				g.shard(_v(-0.045, 0.04, -0.32 - k * 0.12), _v(0.045, 0.04, -0.32 - k * 0.12), 0.016, ICE, 4, 0.5)
		"echo_shards":
			w.merge({"style": "float", "lg": _v(-0.05, 0, -0.16), "muzzle": _v(0, 0.04, -0.52)}, true)
			for k in 3:
				g.on(b, CRYSTAL, 0.7 - 0.2 * k)
				g.shard(_v((k - 1) * 0.05, 0.03 + 0.03 * absf(k - 1), 0.14), _v((k - 1) * 0.12, 0.04 + 0.05 * absf(k - 1), -0.5 + 0.1 * absf(k - 1)), 0.036, PNK if k == 1 else VIO.lightened(0.2), 4, 0.35, 0.5)
		"harpoon_carbine":
			w.merge({"muzzle": _v(0, 0.09, -0.74)}, true)
			g.on(b, METAL); g.cyl(_v(0, 0.08, 0.12), _v(0, 0.09, -0.5), 0.042, 0.034, COP, 9); g.ring(_v(0, 0.09, -0.5), Vector3.BACK, 0.036, 0.014, BRASS, 9, 4); g.ring(_v(0, 0.085, -0.18), Vector3.BACK, 0.04, 0.012, BRASS, 9, 4); g.cyl(_v(0, 0.09, -0.48), _v(0, 0.09, -0.66), 0.011, 0.011, STL, 5); g.cyl(_v(0, 0.09, -0.64), _v(0, 0.09, -0.77), 0.03, 0.0, STL.lightened(0.2), 4, true); g.cyl(_v(0, 0.05, 0.03), _v(0, -0.07, 0.06), 0.022, 0.02, CANVD, 6)
			g.on(b, CLOTH); g.box(_v(0, 0.04, 0.23), _v(0.045, 0.1, 0.24), Color("423a35"), _v(0.16, 0, 0)); g.cyl(_v(0.03, 0.02, -0.1), _v(0.085, 0.02, -0.1), 0.055, 0.055, ROPE, 9); g.on(b, METAL); g.cyl(_v(0.082, 0.02, -0.1), _v(0.092, 0.02, -0.1), 0.066, 0.066, BRASS, 9); g.on(b, PAINT); g.cyl(_v(0, 0.07, -0.32), _v(0, -0.0, -0.33), 0.018, 0.02, CANVD, 6)
		"depth_launcher":
			w.merge({"style": "launcher", "lg": _v(-0.02, 0.04, -0.26), "muzzle": _v(0, 0.17, -0.55)}, true)
			g.on(b, METAL)
			for s: int in [-1, 1]:
				g.cyl(_v(0.075 * s, 0.17, 0.3), _v(0.075 * s, 0.17, -0.5), 0.076, 0.082, COP, 10)
				g.ring(_v(0.075 * s, 0.17, -0.5), Vector3.BACK, 0.08, 0.016, BRASS, 11, 4)
				g.on(b, PAINT)
				g.cyl(_v(0.075 * s, 0.17, -0.44), _v(0.075 * s, 0.17, -0.53), 0.06, 0.05, TEAL, 9)
				g.on(b, GLOSS, 1.6)
				g.cyl(_v(0.075 * s, 0.17, -0.53), _v(0.075 * s, 0.17, -0.55), 0.02, 0.015, CORAL, 7)
				g.on(b, METAL)
			g.box(_v(0, 0.17, -0.1), _v(0.33, 0.05, 0.1), BRASS); g.box(_v(0, 0.17, 0.2), _v(0.33, 0.05, 0.07), BRASS); g.cyl(_v(0, 0.12, 0), _v(0, -0.06, 0.03), 0.026, 0.024, CANVD, 6); g.cyl(_v(-0.02, 0.12, -0.26), _v(-0.02, -0.02, -0.26), 0.024, 0.024, CANVD, 6)
		"angler_rifle":
			w.merge({"lg": _v(0, 0.035, -0.4), "muzzle": _v(0, 0.09, -1.2)}, true)
			g.on(b, METAL)
			g.tube([_v(0, 0.08, 0.05), _v(0, 0.085, -0.5), _v(0, 0.095, -1.18)], 0.032, 0.012, Color("5a665c"), 7)
			for k in 4:
				g.ring(_v(0, 0.13, -0.4 - k * 0.24), Vector3.BACK, 0.022 - k * 0.003, 0.005, BRASS, 7, 3)
			g.cyl(_v(-0.05, 0.03, 0.0), _v(0.05, 0.03, 0.0), 0.06, 0.06, BRASS, 10)
			g.cyl(_v(0, 0.04, 0.06), _v(0, -0.07, 0.09), 0.021, 0.019, CANVD, 6)
			g.cyl(_v(0, 0.16, 0.05), _v(0, 0.16, -0.16), 0.027, 0.03, COPD, 8)
			g.on(b, CLOTH); g.box(_v(0, 0.03, 0.24), _v(0.042, 0.1, 0.24), Color("3c3633"), _v(0.16, 0, 0)); g.on(b, GLOSS, 1.4); g.cyl(_v(0, 0.16, -0.155), _v(0, 0.16, -0.168), 0.027, 0.027, CORAL, 8); g.on(b, METAL); g.cyl(_v(0, 0.09, -1.0), _v(0, 0.02, -1.04), 0.004, 0.004, BRASS, 3); g.on(b, GLOSS, 2.2); g.blob(_v(0, 0.0, -1.04), Vector3.ONE * 0.022, Color("ffd9a0"), 6, 4)
		"brine_sprayer":
			w.merge({"lg": _v(0, 0.03, -0.3), "muzzle": _v(0, 0.08, -0.66)}, true)
			g.on(b, METAL); g.cyl(_v(0, 0.08, 0.1), _v(0, 0.08, -0.44), 0.036, 0.03, BRASS, 8); g.cyl(_v(0, 0.08, -0.44), _v(0, 0.08, -0.52), 0.03, 0.062, COP, 9); g.cyl(_v(0, 0.08, -0.52), _v(0, 0.08, -0.64), 0.062, 0.035, COP, 9); g.cyl(_v(0, 0.05, 0.03), _v(0, -0.07, 0.06), 0.022, 0.02, CANVD, 6); g.cyl(_v(0, 0.12, -0.2), _v(0, 0.19, -0.2), 0.012, 0.012, BRASS, 5); g.cyl(_v(0, 0.2, -0.18), _v(0, 0.2, -0.22), 0.04, 0.04, BRASS, 9); g.cyl(_v(0, 0.06, -0.3), _v(0, -0.02, -0.3), 0.018, 0.02, CANVD, 6)
			g.on(b, GLOSS, 0.5); g.cyl(_v(0, 0.2, -0.178), _v(0, 0.2, -0.172), 0.032, 0.032, Color("f0f4e8"), 9); g.on(b, GLOSS, 0.9); g.blob(_v(0, 0.0, -0.12), _v(0.07, 0.07, 0.085), GLOW_T, 9, 6); g.on(b, METAL); g.ring(_v(0, 0.0, -0.12), Vector3.BACK, 0.072, 0.012, BRASS, 10, 4); g.on(b, CLOTH); g.tube([_v(0, 0.08, 0.1), _v(0.03, 0.02, 0.24), _v(0.1, -0.12, 0.34)], 0.025, 0.025, RUB, 6)
		"eel_coil":
			w.merge({"lg": _v(0, 0.0, -0.26), "muzzle": _v(0, 0.08, -0.6)}, true)
			g.on(b, GLOSS)
			g.cyl(_v(0, 0.08, 0.12), _v(0, 0.08, -0.4), 0.03, 0.022, RUB, 7)
			g.cyl(_v(0, 0.05, 0.03), _v(0, -0.07, 0.06), 0.022, 0.02, RUB, 6)
			g.on(b, METAL)
			for k in 6:
				g.ring(_v(0, 0.08, -0.06 - k * 0.055), Vector3.BACK, 0.055, 0.014, COP, 10, 4)
			g.blob(_v(0, 0.075, 0.13), _v(0.06, 0.07, 0.07), COPD, 8, 5)
			for s: int in [-1, 1]:
				g.tube([_v(0, 0.08, -0.38), _v(0.055 * s, 0.08, -0.46), _v(0.03 * s, 0.08, -0.58)], 0.014, 0.006, STL, 5)
			g.on(b, GLOSS, 2.6); g.blob(_v(0, 0.08, -0.5), Vector3.ONE * 0.026, Color("7dfcff"), 7, 5); g.cyl(_v(0, 0.08, -0.02), _v(0, 0.08, -0.38), 0.034, 0.03, Color("2fa9c0"), 7)
		"sidearm": _sidearm(b, fac, w)
		"root_maul":
			w.merge({"style": "maul", "lg": _v(0, 0, 0.42), "muzzle": _v(0, 0, -1.2)}, true)
			g.on(b, BARK); g.tube([_v(0, 0, 0.7), _v(0.02, 0, 0.2), _v(-0.02, 0.01, -0.4), _v(0, 0, -0.95)], 0.045, 0.07, BKL.darkened(0.1), 7, true); g.blob(_v(0, 0, -1.12), _v(0.25, 0.28, 0.25), BKD, 8, 6, true)
			for k in 10:
				var y := 1.0 - (k + 0.5) / 5.0
				var r := sqrt(maxf(0.0, 1.0 - y * y))
				var a := k * 2.4
				var d := _v(cos(a) * r, y, sin(a) * r)
				g.tube([_v(0, 0, -1.12) + d * 0.2, _v(0, 0, -1.12) + d * 0.33, _v(0, 0, -1.12) + d * 0.4 + _v(0, 0, -0.07)], 0.06, 0.014, BK, 5, true)
			g.on(b, METAL); g.ring(_v(0, 0, -0.86), Vector3.BACK, 0.085, 0.026, STL.darkened(0.3), 10, 4); g.on(b, GLOSS, 1.0); g.ring(_v(0, 0, -0.92), Vector3.BACK, 0.085, 0.012, AMB, 10, 4)
		"seedstorm":
			w.merge({"style": "bow", "lg": Vector3.ZERO, "muzzle": _v(0, 0.02, -0.25)}, true)
			g.on(b, BARK)
			for s: int in [-1, 1]:
				g.tube([_v(0, 0, 0), _v(0, 0.2 * s, -0.1), _v(0, 0.45 * s, -0.04), _v(0, 0.66 * s, 0.14), _v(0, 0.74 * s, 0.1)], 0.026, 0.009, BKL, 6, true)
			g.on(b, GLOSS, 1.6)
			g.blob(_v(0, 0.09, -0.06), Vector3.ONE * 0.028, AMB, 7, 4)
			g.on(b, GLOSS, 1.4)
			for s: int in [-1, 1]:
				g.cyl(_v(0, 0.7 * s, 0.12), _v(0, 0, 0.16), 0.005, 0.005, AMB, 3)
			g.on(b, GLOSS, 1.8)
			for k in 3:
				g.cyl(_v((k - 1) * 0.02, 0.02, 0.15), _v((k - 1) * 0.045, 0.02, -0.22), 0.006, 0.006, AMB, 4)
				g.shard(_v((k - 1) * 0.044, 0.02, -0.2), _v((k - 1) * 0.052, 0.02, -0.29), 0.014, AMB, 4)
		"arc_welder":
			w.merge({"style": "twin", "lg": Vector3.ZERO, "muzzle": _v(0, 0.05, -0.5)}, true); rig.aux[A0] = {"parent": W0, "at": Vector3.ZERO, "anim": "twin"}
			for q: int in [b, A0]:
				g.on(q, METAL)
				g.cyl(_v(0, 0.03, 0.03), _v(0, -0.08, 0.05), 0.022, 0.02, SOOT, 6)
				g.box(_v(0, 0.06, -0.04), _v(0.06, 0.075, 0.24), STL.darkened(0.25))
				g.cyl(_v(0, 0.06, -0.14), _v(0, 0.06, -0.36), 0.022, 0.018, COP, 7)
				for k in 4:
					g.ring(_v(0, 0.06, -0.17 - k * 0.045), Vector3.BACK, 0.034, 0.01, COP, 8, 3)
				g.on(q, PAINT)
				g.box(_v(0, 0.105, -0.04), _v(0.045, 0.02, 0.2), ORG)
				g.on(q, METAL)
				for s: int in [-1, 1]:
					g.cyl(_v(0.02 * s, 0.06, -0.34), _v(0.035 * s, 0.06, -0.48), 0.008, 0.005, STL, 4)
				g.on(q, GLOSS, 3.2); g.shard(_v(0, 0.06, -0.38), _v(0, 0.06, -0.54), 0.022, Color("fff1a8"), 4, 0.4)
		"requiem":
			w.merge({"style": "float", "lg": _v(-0.06, 0, -0.1), "muzzle": _v(0, 0.05, -0.55)}, true)
			for k in 5:
				var a := (k - 2) * 0.42
				g.on(b, CRYSTAL, 0.9 if k % 2 == 0 else 0.35)
				g.shard(_v(sin(a) * 0.16, 0.05 + cos(a) * 0.13, 0.12), _v(sin(a) * 0.26, 0.05 + cos(a) * 0.2, -0.5 + absf(k - 2) * 0.07), 0.026, PNK if k % 2 == 0 else IND.lightened(0.25), 4, 0.4)
			g.on(b, GLOSS, 1.8)
			for k in 4:
				var a := (k - 1.5) * 0.42
				g.cyl(_v(sin(a) * 0.18, 0.05 + cos(a) * 0.15, 0.0), _v(0, -0.02, 0.05), 0.004, 0.004, PNK, 3)
		"piledriver": w.merge({"style": "fists", "muzzle": _v(0, 0, -0.4)}, true)
		"facet_slam": w.merge({"style": "slabs", "muzzle": _v(0, 0, -0.4)}, true)
		"anchor_chain":
			w.merge({"style": "chain", "lg": _v(0, 0, 0), "muzzle": _v(0, 0, -0.5)}, true)
			g.on(b, CLOTH); g.cyl(_v(0, 0, 0.1), _v(0, 0, -0.1), 0.026, 0.026, CANVD, 6); g.on(b, METAL); g.ring(_v(0, 0, -0.12), Vector3.UP, 0.036, 0.014, STL, 8, 4)
		"lamp_cannon":
			w.merge({"style": "hip", "lg": _v(-0.03, 0.2, -0.22), "muzzle": _v(0, 0.06, -0.62)}, true)
			g.on(b, METAL)
			g.cyl(_v(0, 0.06, 0.24), _v(0, 0.06, -0.32), 0.09, 0.105, COP, 10)
			g.cyl(_v(0, 0.06, -0.32), _v(0, 0.06, -0.54), 0.105, 0.17, BRASS, 12, false, 1, false)
			g.ring(_v(0, 0.06, -0.54), Vector3.BACK, 0.17, 0.02, BRASS, 14, 5)
			g.tube([_v(0, 0.15, 0.06), _v(-0.03, 0.24, -0.02), _v(-0.03, 0.24, -0.26), _v(0, 0.16, -0.32)], 0.018, 0.018, CANVD, 6)
			for k in 3:
				g.ring(_v(0, 0.06, 0.16 - k * 0.17), Vector3.BACK, 0.097 + k * 0.004, 0.012, COPD, 12, 4)
			g.on(b, GLOSS, 2.6); g.blob(_v(0, 0.06, -0.5), _v(0.15, 0.15, 0.07), Color("ffe28a"), 12, 6); g.on(b, METAL); g.ring(_v(0, 0.06, -0.565), Vector3.BACK, 0.085, 0.008, BRASS, 12, 3); g.box(_v(0, 0.06, -0.57), _v(0.3, 0.012, 0.012), BRASS); g.box(_v(0, 0.06, -0.57), _v(0.012, 0.3, 0.012), BRASS)
	return w

func _sidearm(b: int, fac: String, w: Dictionary) -> void:
	w.merge({"style": "pistol", "lg": _v(-0.02, -0.02, 0.01), "muzzle": _v(0, 0.06, -0.26)}, true)
	match fac:
		"concord":
			g.on(b, METAL); g.box(_v(0, 0.06, -0.07), _v(0.04, 0.06, 0.2), SOOT.lightened(0.12)); g.cyl(_v(0, 0.068, -0.16), _v(0, 0.068, -0.26), 0.016, 0.016, SOOT.lightened(0.2), 7); g.on(b, BARK); g.box(_v(0, -0.02, 0.035), _v(0.036, 0.12, 0.055), CHARL, _v(0.25, 0, 0)); g.on(b, GLOSS, 1.0); g.box(_v(0, 0.092, -0.05), _v(0.014, 0.008, 0.05), AMB)
		"syndicate":
			g.on(b, METAL); g.box(_v(0, 0.06, -0.08), _v(0.05, 0.065, 0.24), SUIT.lightened(0.1)); g.cyl(_v(0, 0.03, 0.02), _v(0, -0.08, 0.05), 0.024, 0.022, SOOT, 6); g.cyl(_v(0, 0.06, -0.2), _v(0, 0.06, -0.26), 0.026, 0.026, STL, 7); g.on(b, PAINT); g.box(_v(0, 0.098, -0.08), _v(0.035, 0.015, 0.18), ORG)
		"choir":
			w.merge({"style": "float"}, true)
			g.on(b, CRYSTAL, 0.5); g.shard(_v(0, 0.05, 0.1), _v(0, 0.05, -0.27), 0.035, PNK, 4, 0.35); g.shard(_v(0, 0.03, 0.03), _v(0, -0.09, 0.06), 0.02, VIO, 4)
		_:
			g.on(b, METAL); g.cyl(_v(0, 0.06, 0.03), _v(0, 0.06, -0.24), 0.026, 0.02, COP, 8); g.ring(_v(0, 0.06, -0.24), Vector3.BACK, 0.024, 0.01, BRASS, 8, 4); g.cyl(_v(0, 0.04, 0.02), _v(0, -0.08, 0.05), 0.021, 0.02, CANVD, 6); g.on(b, GLOSS, 1.2); g.blob(_v(0, 0.095, -0.05), Vector3.ONE * 0.022, GLOW_T, 7, 4)
