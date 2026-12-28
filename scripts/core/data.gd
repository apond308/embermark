extends Node
## All balance/content data. Read-only at runtime.

const Races := preload("res://scripts/core/races.gd")
var FACTIONS := {
	"concord": {"name": "Verdant Concord", "color": Color("6f7f78"), "accent": Color("c9b27a"), "dark": Color("1f2624"),
		"blurb": "Winter militia from a dying timber world. Charred ironwood plate, oilcloth and frost. They do not retreat, because nothing is left behind them.",
		"classes": ["con_warden", "con_thornlobber", "con_longbough", "con_grafter", "con_skyseed"], "heroes": ["hero_marrow", "hero_tansy"],
		"vehicles": {"scout": "con_skipper", "heavy": "con_tortoise", "flyer": "con_samara"}},
	"syndicate": {"name": "Ferrum Syndicate", "color": Color("5c6670"), "accent": Color("c2562e"), "dark": Color("1b1e23"),
		"blurb": "Asteroid miners turned siege army. Scarred steel pressure-suits, soot and molten slag.",
		"classes": ["fer_riveter", "fer_slagger", "fer_surveyor", "fer_foreman", "fer_driller"], "heroes": ["hero_kessa", "hero_oldnine"],
		"vehicles": {"scout": "fer_cart", "heavy": "fer_crucible", "flyer": "fer_hopper"}},
	"choir": {"name": "Choir of Glass", "color": Color("8c93b8"), "accent": Color("b48cff"), "dark": Color("191a2a"),
		"blurb": "Smoke-dark living crystal. It has no faces, and it does not negotiate.",
		"classes": ["cho_cantor", "cho_shatterer", "cho_prism", "cho_tuner", "cho_echo"], "heroes": ["hero_vesper", "hero_monolith"],
		"vehicles": {"scout": "cho_shard", "heavy": "cho_organ", "flyer": "cho_lark"}},
	"tidebound": {"name": "Caravan of Nine Suns", "color": Color("4a6f78"), "accent": Color("7fd6d0"), "dark": Color("20262a"),
		"blurb": "Tall, veiled star travellers whose nine suns burned out one by one. Their ark came down on the salt at Ossuar, and they stayed to mend it. Each wears a sun on the back, so that none is forgotten.",
		"classes": ["tid_harpooner", "tid_depthcharger", "tid_angler", "tid_bosun", "tid_eel"], "heroes": ["hero_brine", "hero_lampwright"],
		"vehicles": {"scout": "tid_ray", "heavy": "tid_leviathan", "flyer": "tid_mantle"}},
}

## role: assault|breacher|marksman|support|special
var CLASSES := {}
var HEROES := {}
var WEAPONS := {}
var VEHICLES := {}
var MAPS := []

func _init() -> void:
	_weapons(); _classes(); _heroes(); _vehicles(); _maps(); _races()

## Builds the eight later races out of races.gd. Each weapon keeps the mechanics of a base weapon under its own name, look and colour.
func _races() -> void:
	for f: String in Races.FIRST: FACTIONS[f].merge(Races.FIRST[f], true)
	const ROLES := ["assault", "breacher", "marksman", "support", "special"]
	const HP := [122, 122, 90, 118, 112]; const SPEED := [6.2, 5.6, 6.2, 6.0, 6.5]
	for f: String in Races.RACES:
		var r: Dictionary = Races.RACES[f]; var cs := []; var hs := []; var vs := {}
		for i in 5:
			var c: Array = r.classes[i]; var id := "%s_%s" % [f, ROLES[i]]; _variant("%s_gun%d" % [f, i], c[1], c[2], c[3], r.shot)
			var tough: float = 1.45 if c[4] == "shield_wall" else 1.0
			_c(id, f, c[0], ROLES[i], roundf(HP[i] * r.hp * tough), snappedf(SPEED[i] * r.speed * (0.84 if tough > 1.0 else 1.0), 0.05), "%s_gun%d" % [f, i], c[4], c[5], c[6]); cs.append(id)
		for i in 2:
			var h: Array = r.heroes[i]; var id := "hero_%s%d" % [f, i]; _variant("%s_relic%d" % [f, i], h[1], h[2], h[3], r.shot)
			_h(id, f, h[0], h[6], h[7], "%s_relic%d" % [f, i], h[4], h[5], h[8], h[9]); hs.append(id)
		for i in 3:
			var k: String = ["scout", "heavy", "flyer"][i]; var id := "%s_%s" % [f, k]; var d: Dictionary = VEHICLES[r.vehicles[i][0]].duplicate(true)
			d.id = id; d.faction = f; d.name = r.vehicles[i][1]; d.chassis = r.vehicles[i][0]; VEHICLES[id] = d; vs[k] = id
		FACTIONS[f] = {"name": r.name, "world": r.world, "color": r.color, "accent": r.accent, "dark": r.dark, "blurb": r.blurb, "trait": r.trait, "trait_text": r.trait_text, "mods": r.mods, "classes": cs, "heroes": hs, "vehicles": vs}
func _variant(id: String, base: String, look: String, nm: String, col: Color) -> void:
	var d: Dictionary = WEAPONS[base].duplicate(true); d.id = id; d.name = nm; d.color = col; d.base = base; d.model = look; WEAPONS[id] = d
## The weapon whose special rules a variant follows.
func base_id(id: String) -> String: return String(WEAPONS.get(id, {}).get("base", id))
## The race born on a world.
func native_of(map: String) -> String:
	for f: String in FACTIONS: if FACTIONS[f].get("world", "") == map: return f
	return ""

func unit_def(id: String) -> Dictionary:
	return CLASSES[id] if CLASSES.has(id) else HEROES[id]
func map_def(id: String) -> Dictionary:
	for m in MAPS:
		if m.id == id: return m
	return {}

## kind: hitscan | projectile | beam | melee | thrown
## damage per pellet; rpm; spread in degrees; vs_vehicle multiplier; zoom = FOV divisor when aiming
func _w(id: String, nm: String, kind: String, damage: float, rpm: float, o := {}) -> void:
	var d := {"id": id, "name": nm, "kind": kind, "damage": damage, "rpm": rpm, "spread": 1.0, "range": 120.0, "speed": 90.0,
		"gravity": 0.0, "splash": 0.0, "splash_damage": 0.0, "mag": 30, "reserve": 150, "reload": 1.8, "zoom": 1.3, "pellets": 1,
		"vs_vehicle": 0.25, "headshot": 1.6, "heal": 0.0, "fuse": 0.0, "auto": true, "color": Color.WHITE, "sound": "rifle"}
	d.merge(o, true)
	WEAPONS[id] = d

func _weapons() -> void:
	var am := Color("ffb13d"); var sl := Color("ff5a26"); var gl := Color("d58bff"); var ti := Color("4ff0dc")
	# Concord
	_w("amber_repeater", "Amber Repeater", "projectile", 18.5, 480, {"speed": 130.0, "color": am, "sound": "seed"})
	_w("thorn_mortar", "Thorn Mortar", "projectile", 90, 45, {"speed": 48.0, "gravity": 9.0, "splash": 5.0, "splash_damage": 110.0, "mag": 1, "reserve": 8, "reload": 2.6, "vs_vehicle": 3.0, "auto": false, "color": am, "sound": "launcher"})
	_w("longbough", "Longbough Rifle", "hitscan", 78, 48, {"spread": 0.05, "range": 320.0, "mag": 5, "reserve": 30, "reload": 2.6, "zoom": 5.0, "headshot": 2.5, "auto": false, "color": am, "sound": "sniper"})
	_w("sporecaster", "Sporecaster", "hitscan", 14, 80, {"pellets": 9, "spread": 4.6, "range": 38.0, "mag": 6, "reserve": 36, "color": Color("c8e06a"), "auto": false, "sound": "shotgun"})
	_w("hornet_vine", "Hornet Vine", "projectile", 18, 700, {"speed": 115.0, "spread": 2.4, "mag": 45, "reserve": 180, "color": Color("d8ff5a"), "sound": "seed"})
	# Syndicate
	_w("rivet_gun", "Rivet Gun", "projectile", 22, 400, {"speed": 130.0, "color": sl, "sound": "rivet"})
	_w("slag_thrower", "Slag Lobber", "projectile", 85, 40, {"speed": 60.0, "gravity": 5.0, "splash": 5.5, "splash_damage": 115.0, "mag": 1, "reserve": 8, "reload": 2.8, "vs_vehicle": 3.0, "auto": false, "color": sl, "sound": "launcher"})
	_w("survey_rifle", "Core-Sample Rifle", "hitscan", 82, 44, {"spread": 0.05, "range": 340.0, "mag": 4, "reserve": 28, "reload": 2.8, "zoom": 5.5, "headshot": 2.4, "auto": false, "color": Color("f4d35e"), "sound": "sniper"})
	_w("scrap_blunderbuss", "Scrap Blunderbuss", "hitscan", 17, 72, {"pellets": 8, "spread": 5.0, "range": 36.0, "mag": 4, "reserve": 32, "auto": false, "color": sl, "sound": "shotgun"})
	_w("rotary_drill", "Rotary Spitter", "projectile", 13, 850, {"speed": 115.0, "spread": 2.7, "mag": 90, "reserve": 270, "reload": 3.4, "color": Color("f4d35e"), "sound": "rivet"})
	# Choir
	_w("cantor_lance", "Cantor Lance", "hitscan", 16, 520, {"spread": 1.2, "range": 110.0, "color": gl, "sound": "chime"})
	_w("shatter_bell", "Shatter Bell", "projectile", 95, 42, {"speed": 70.0, "splash": 4.5, "splash_damage": 105.0, "mag": 1, "reserve": 8, "reload": 2.6, "vs_vehicle": 3.1, "auto": false, "color": gl, "sound": "bell"})
	_w("prism_needle", "Prism Needle", "hitscan", 75, 52, {"spread": 0.03, "range": 340.0, "mag": 6, "reserve": 30, "reload": 2.5, "zoom": 5.0, "headshot": 2.6, "auto": false, "color": Color("ff8ad8"), "sound": "sniper"})
	_w("tuning_fork", "Tuning Fork", "beam", 9, 600, {"range": 28.0, "spread": 0.5, "mag": 60, "reserve": 240, "color": Color("9fe8ff"), "sound": "beam"})
	_w("echo_shards", "Echo Shards", "projectile", 24, 300, {"speed": 105.0, "pellets": 3, "spread": 2.2, "mag": 18, "reserve": 108, "color": gl, "sound": "chime"})
	# Tidebound
	_w("harpoon_carbine", "Tether Carbine", "projectile", 21, 330, {"model": "rivet_gun", "speed": 135.0, "spread": 1.0, "mag": 24, "reserve": 144, "color": ti, "sound": "harpoon"})
	_w("depth_launcher", "Gravity Launcher", "projectile", 80, 50, {"speed": 45.0, "gravity": 10.0, "splash": 6.0, "splash_damage": 105.0, "mag": 2, "reserve": 10, "reload": 3.0, "vs_vehicle": 2.8, "auto": false, "color": ti, "sound": "launcher"})
	_w("angler_rifle", "Longlight Rifle", "projectile", 85, 42, {"model": "survey_rifle", "speed": 330.0, "spread": 0.05, "range": 330.0, "mag": 4, "reserve": 28, "reload": 2.7, "zoom": 5.0, "headshot": 2.4, "auto": false, "color": Color("ff7f6b"), "sound": "sniper"})
	_w("brine_sprayer", "Coolant Sprayer", "beam", 9, 600, {"range": 22.0, "spread": 1.5, "mag": 70, "reserve": 280, "color": ti, "sound": "beam"})
	_w("eel_coil", "Arc Coil", "hitscan", 21, 360, {"range": 60.0, "spread": 2.0, "mag": 28, "reserve": 168, "color": Color("7dfcff"), "sound": "zap"})
	# Shared sidearm and throwables
	_w("sidearm", "Sidearm", "projectile", 19, 260, {"speed": 110.0, "mag": 12, "reserve": 96, "reload": 1.2, "auto": false, "sound": "pistol"})
	_w("frag", "Burst Charge", "thrown", 0, 60, {"speed": 20.0, "gravity": 14.0, "splash": 6.0, "splash_damage": 120.0, "fuse": 2.2, "mag": 1, "reserve": 3, "vs_vehicle": 1.0, "auto": false, "color": Color("ffd08a"), "sound": "throw"})
	# Heroes
	_w("root_maul", "Root Maul", "melee", 120, 75, {"range": 3.6, "color": am, "sound": "slam", "mag": 0})
	_w("seedstorm", "Seedstorm Bow", "projectile", 40, 260, {"speed": 150.0, "pellets": 3, "spread": 1.6, "mag": 0, "color": am, "sound": "harpoon"})
	_w("arc_welder", "Twin Arc Welders", "beam", 20, 600, {"range": 26.0, "mag": 0, "color": Color("fff1a8"), "sound": "zap", "vs_vehicle": 0.8})
	_w("piledriver", "Piledriver Fist", "melee", 150, 60, {"range": 3.4, "splash": 3.0, "splash_damage": 50.0, "color": sl, "sound": "slam", "mag": 0})
	_w("requiem", "Requiem Chord", "hitscan", 32, 420, {"range": 130.0, "mag": 0, "color": gl, "sound": "chime"})
	_w("facet_slam", "Facet Slam", "melee", 140, 55, {"range": 4.2, "splash": 4.0, "splash_damage": 60.0, "color": Color("ff8ad8"), "sound": "slam", "mag": 0})
	_w("anchor_chain", "Meteor Chain", "melee", 115, 80, {"range": 5.5, "color": ti, "sound": "slam", "mag": 0})
	_w("lamp_cannon", "Lamp Cannon", "projectile", 60, 130, {"speed": 80.0, "splash": 3.5, "splash_damage": 50.0, "mag": 0, "color": Color("ffe28a"), "sound": "launcher"})
	# Vehicle guns
	_w("v_light", "Light Repeater", "projectile", 24, 420, {"speed": 160.0, "range": 200.0, "mag": 0, "vs_vehicle": 0.6, "sound": "rivet"})
	_w("v_cannon", "Main Cannon", "projectile", 130, 34, {"speed": 95.0, "gravity": 3.0, "range": 260.0, "splash": 6.0, "splash_damage": 140.0, "mag": 0, "vs_vehicle": 1.6, "auto": false, "sound": "cannon"})
	_w("v_air", "Air Repeater", "projectile", 26, 500, {"speed": 230.0, "range": 320.0, "mag": 0, "vs_vehicle": 0.8, "sound": "rifle"})
	_w("v_bomb", "Payload", "projectile", 100, 40, {"speed": 90.0, "gravity": 6.0, "range": 260.0, "splash": 7.0, "splash_damage": 150.0, "mag": 0, "vs_vehicle": 2.0, "auto": false, "sound": "launcher"})
	_w("turret_gun", "Sentry", "projectile", 9, 300, {"speed": 130.0, "range": 40.0, "mag": 0, "sound": "pistol"})

## abilities: medkit ammo_crate repair_turret shield_wall cloak dash hover shockwave mine scan heal_pulse drag_hook
func _c(id: String, fac: String, nm: String, role: String, hp: float, speed: float, primary: String, ability: String, cd: float, blurb: String) -> void:
	CLASSES[id] = {"id": id, "faction": fac, "name": nm, "role": role, "hp": hp, "speed": speed, "weapons": [primary, "sidearm"],
		"grenades": 3 if role == "assault" else 2, "ability": ability, "cooldown": cd, "blurb": blurb, "hero": false, "height": 1.8, "radius": 0.4}

func _classes() -> void:
	_c("con_warden", "concord", "Warden", "assault", 125, 6.2, "amber_repeater", "medkit", 18, "Line infantry of the last timber towns.")
	_c("con_thornlobber", "concord", "Thornlobber", "breacher", 120, 5.6, "thorn_mortar", "mine", 14, "Cracks hulls with hardened thorns.")
	_c("con_longbough", "concord", "Longbough", "marksman", 90, 6.2, "longbough", "scan", 20, "Patient canopy hunter.")
	_c("con_grafter", "concord", "Grafter", "support", 130, 6.0, "sporecaster", "repair_turret", 25, "Grows sentries and mends hulls.")
	_c("con_skyseed", "concord", "Skyseed", "special", 120, 6.6, "hornet_vine", "hover", 8, "Rides samara wings over the line.")
	_c("fer_riveter", "syndicate", "Riveter", "assault", 130, 6.2, "rivet_gun", "ammo_crate", 18, "Shift-worker with a grudge.")
	_c("fer_slagger", "syndicate", "Slagger", "breacher", 130, 5.7, "slag_thrower", "mine", 14, "Pours molten slag on armour.")
	_c("fer_surveyor", "syndicate", "Surveyor", "marksman", 90, 6.1, "survey_rifle", "scan", 20, "Reads the ground, then the wind.")
	_c("fer_foreman", "syndicate", "Foreman", "support", 120, 6.1, "scrap_blunderbuss", "repair_turret", 25, "Keeps machines and crews running.")
	_c("fer_driller", "syndicate", "Driller", "special", 190, 5.2, "rotary_drill", "shield_wall", 16, "Walking bulkhead with a rotary spitter.")
	_c("cho_cantor", "choir", "Cantor", "assault", 118, 6.2, "cantor_lance", "heal_pulse", 20, "Carries the melody forward.")
	_c("cho_shatterer", "choir", "Shatterer", "breacher", 120, 5.6, "shatter_bell", "shockwave", 14, "Finds the note that breaks steel.")
	_c("cho_prism", "choir", "Prism", "marksman", 87, 6.2, "prism_needle", "cloak", 18, "Bends light around itself, then through you.")
	_c("cho_tuner", "choir", "Tuner", "support", 105, 6.0, "tuning_fork", "repair_turret", 25, "Retunes the broken.")
	_c("cho_echo", "choir", "Echo", "special", 95, 7.0, "echo_shards", "dash", 5, "Already behind you.")
	_c("tid_harpooner", "tidebound", "Wayguard", "assault", 120, 6.0, "harpoon_carbine", "medkit", 18, "First off the ship on every new world.")
	_c("tid_depthcharger", "tidebound", "Hullbreaker", "breacher", 120, 5.5, "depth_launcher", "mine", 14, "Folds gravity until armour gives way.")
	_c("tid_angler", "tidebound", "Longlight", "marksman", 90, 6.1, "angler_rifle", "scan", 20, "Hunts by the light of dead stars.")
	_c("tid_bosun", "tidebound", "Mender", "support", 110, 5.9, "brine_sprayer", "repair_turret", 25, "Keeps suits and engines alive under fire.")
	_c("tid_eel", "tidebound", "Lasher", "special", 100, 6.8, "eel_coil", "drag_hook", 9, "Pulls stragglers in on a live cable.")

func _h(id: String, fac: String, nm: String, hp: float, speed: float, weapon: String, ability: String, cd: float, height: float, blurb: String) -> void:
	HEROES[id] = {"id": id, "faction": fac, "name": nm, "role": "hero", "hp": hp, "speed": speed, "weapons": [weapon], "grenades": 0,
		"ability": ability, "cooldown": cd, "blurb": blurb, "hero": true, "height": height, "radius": 0.5}

func _heroes() -> void:
	_h("hero_marrow", "concord", "Grandmother Marrow", 1000, 6.6, "root_maul", "shockwave", 8, 2.2, "The oldest orchard-keeper, walking inside a living tree-frame.")
	_h("hero_tansy", "concord", "Tansy Vole", 650, 7.8, "seedstorm", "hover", 5, 1.8, "Smuggler-archer who never lands twice in one place.")
	_h("hero_kessa", "syndicate", "Kessa Brandt", 700, 7.2, "arc_welder", "dash", 4, 1.85, "Strike leader with a welding arc in each hand.")
	_h("hero_oldnine", "syndicate", "Old Nine", 1000, 6.0, "piledriver", "shield_wall", 10, 2.3, "A loader rig whose pilot left. It kept working.")
	_h("hero_vesper", "choir", "Vesper-in-Minor", 700, 7.0, "requiem", "cloak", 9, 2.0, "A soloist exiled for composing silence.")
	_h("hero_monolith", "choir", "The Ninth Monolith", 1050, 5.8, "facet_slam", "shockwave", 7, 2.4, "A cathedral wall that chose to march.")
	_h("hero_brine", "tidebound", "Oda Kesh", 850, 6.8, "anchor_chain", "drag_hook", 6, 1.95, "Swings a captured meteor on a chain forged from a lost homeworld.")
	_h("hero_lampwright", "tidebound", "The Lampwright", 700, 6.4, "lamp_cannon", "heal_pulse", 10, 2.0, "Carries the last light of a sun that went out.")

## move: hover | tracked | walker | flyer ; seats[0] always drives and uses `guns`; seats[1] uses `gunner`
func _v(id: String, fac: String, nm: String, cls: String, move: String, hp: float, speed: float, turn: float, seats: int, guns: Array, gunner: String, size: Vector3) -> void:
	VEHICLES[id] = {"id": id, "faction": fac, "name": nm, "class": cls, "move": move, "hp": hp, "speed": speed, "turn": turn, "seats": seats, "guns": guns, "gunner": gunner, "size": size}

func _vehicles() -> void:
	_v("con_skipper", "concord", "Pod Skipper", "scout", "hover", 350, 24, 2.4, 1, ["v_light"], "", Vector3(1.6, 1.4, 3.2))
	_v("con_tortoise", "concord", "Bark Tortoise", "heavy", "walker", 1400, 7, 0.9, 2, ["v_cannon"], "v_light", Vector3(4.2, 3.6, 6.0))
	_v("con_samara", "concord", "Samara", "flyer", "flyer", 500, 42, 1.6, 1, ["v_air", "v_bomb"], "", Vector3(7.0, 1.6, 5.0))
	_v("fer_cart", "syndicate", "Ore Cart", "scout", "tracked", 450, 19, 2.0, 2, ["v_light"], "v_light", Vector3(2.2, 1.8, 3.6))
	_v("fer_crucible", "syndicate", "Crucible", "heavy", "tracked", 1500, 8, 1.0, 2, ["v_cannon"], "v_light", Vector3(4.0, 3.2, 6.4))
	_v("fer_hopper", "syndicate", "Rock Hopper", "flyer", "flyer", 600, 38, 1.5, 1, ["v_air", "v_bomb"], "", Vector3(5.6, 2.2, 5.4))
	_v("cho_shard", "choir", "Shard Glider", "scout", "hover", 320, 25, 2.6, 1, ["v_light"], "", Vector3(1.4, 1.5, 3.4))
	_v("cho_organ", "choir", "Siege Organ", "heavy", "hover", 1300, 7, 0.9, 2, ["v_cannon"], "v_light", Vector3(4.2, 4.2, 5.4))
	_v("cho_lark", "choir", "Glass Lark", "flyer", "flyer", 460, 45, 1.8, 1, ["v_air", "v_bomb"], "", Vector3(6.4, 1.4, 5.6))
	_v("tid_ray", "tidebound", "Dune Skimmer", "scout", "hover", 380, 22, 2.3, 2, ["v_light"], "v_light", Vector3(3.0, 1.3, 3.2))
	_v("tid_leviathan", "tidebound", "Caravan Crawler", "heavy", "tracked", 1550, 7, 0.9, 2, ["v_cannon"], "v_light", Vector3(4.0, 3.4, 7.0))
	_v("tid_mantle", "tidebound", "Duskwing", "flyer", "flyer", 540, 40, 1.6, 1, ["v_air", "v_bomb"], "", Vector3(7.4, 1.5, 5.2))

func _m(id: String, nm: String, planet: String, vehicles: bool, flyers: bool, blurb: String) -> void:
	MAPS.append({"id": id, "name": nm, "planet": planet, "vehicles": vehicles, "flyers": flyers, "blurb": blurb})

func _maps() -> void:
	_m("sunken_orchard", "Drowned Timberline", "Pell", true, false, "Dead black trees standing in freezing floodwater, joined by shelled causeways.")
	_m("slag_terraces", "Slag Terraces", "Corrod", true, true, "Stepped open-pit mine with rivers of cooling slag and a dead excavator.")
	_m("choral_canyon", "Choral Canyon", "Ninefold", true, true, "Howling spires above a rose and violet salt canyon.")
	_m("tidal_foundry", "Tidal Foundry", "Hesk", true, false, "Golden seabed foundry on an ocean world, with walls of turquoise water held back on every side.")
	_m("kiteharbour", "Kitehold", "Aumery", false, false, "Sunlit cliff city of terracotta and teal. Bright cargo kites, tight streets, many roofs.")
	_m("mirror_flats", "Mirror Flats", "Ossuar", true, true, "Reflecting salt pan under a pink and blue sunset, littered with the ribs of a crashed ark.")
	_m("lantern_deep", "Lantern Deep", "Nharrow", false, false, "Cavern city glowing teal and violet around a bottomless well.")
	_m("windmill_steppe", "Windmill Steppe", "Tarrow", true, true, "Golden and red grassland in late sun, with giant turbines and sunken farmsteads.")
	_m("archive_ring", "Archive Ring", "Orbital", false, false, "A circular library station with a garden atrium at its hub.")
	_m("frostworks", "The Frostworks", "Thule Minor", true, true, "Quarry of brilliant blue ice under a clear sky, with cranes and steam tunnels.")
	_m("fungal_reach", "Fungal Reach", "Mould", true, false, "Deep green forest of moss, ferns and giant fungal towers, with caps to climb.")
	_m("emberfall", "Emberfall", "Cinder", true, true, "Caldera fortress under a dark red sky and falling embers; the war's last wall.")
