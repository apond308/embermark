extends CharacterBody3D
## A stand-in soldier for menus: carries every field soldier_model.animate() may read, without match, physics or input.
var match: Node = null
var class_id := ""
var def := {}
var faction := ""
var team := 0
var is_player := false
var is_hero := false
var unit_name := ""
var hp := 100.0
var max_hp := 100.0
var alive := true
var yaw := 0.0
var pitch := 0.0
var crouching := false
var sprinting := false
var aiming := false
var grounded := true
var rolling := false
var energy := 100.0
var weapons: Array = []
var weapon_index := 0
var grenades := 0
var ability_ready_at := 0.0
var vehicle = null
var seat := -1
var cmd := {"move": Vector2.ZERO, "jump": false, "crouch": false, "sprint": false, "fire": false, "aim": false, "reload": false, "grenade": false, "ability": false, "use": false, "weapon": -1}
var brain = null
var model: Node3D
var spawned_at := 0.0
var last_attacker = null
var last_hit_time := -100.0
var cloaked := false
var buffs := {}
var squad := 0
func _init() -> void: collision_layer = 0; collision_mask = 0
func fill(d: Dictionary, weapon_defs: Dictionary) -> void:
	def = d; class_id = d.id; faction = d.faction; is_hero = d.hero; hp = d.hp; max_hp = d.hp
	for w in d.weapons: weapons.append({"id": w, "def": weapon_defs[w], "mag": weapon_defs[w].mag, "reserve": weapon_defs[w].reserve, "heat": 0.0, "next_time": 0.0, "reloading_until": 0.0})
func now() -> float: return 0.0
func current_weapon() -> Dictionary: return weapons[weapon_index] if weapons.size() > weapon_index else {}
func is_reloading() -> bool: return false
func reload_progress() -> float: return 1.0
func has_buff(_n: String) -> bool: return false
func height_now() -> float: return def.get("height", 1.8)
func aim_dir() -> Vector3: return Vector3.FORWARD
func eye_pos() -> Vector3: return global_position + Vector3.UP * 1.6
