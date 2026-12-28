extends SceneTree
## Writes docs/CONTENT.md from scripts/core/data.gd. Run: tools/run.sh 30 --headless --script res://tools/make_content_doc.gd
func _init() -> void:
	var d = load("res://scripts/core/data.gd").new()
	var o := PackedStringArray(["# Content reference", "", "Generated from `scripts/core/data.gd` by `tools/make_content_doc.gd`. Do not edit by hand.", ""])
	o.append("## Worlds\n\n| World | Planet | Vehicles | Flyers | Description | Id |\n|---|---|---|---|---|---|")
	for m in d.MAPS: o.append("| %s | %s | %s | %s | %s | `%s` |" % [m.name, m.planet, "yes" if m.vehicles else "no", "yes" if m.flyers else "no", m.blurb, m.id])
	for f in d.FACTIONS:
		var fd: Dictionary = d.FACTIONS[f]
		o.append("\n## %s\n\n*Home world: %s. %s: %s* %s\n" % [fd.name, d.map_def(fd.world).name, fd.trait, fd.trait_text, fd.blurb])
		o.append("| Soldier | Role | Health | Speed (m/s) | Weapon | Ability | Notes |\n|---|---|---|---|---|---|---|")
		for id in fd.classes + fd.heroes:
			var c: Dictionary = d.unit_def(id)
			o.append("| %s | %s | %d | %.1f | %s | %s (%d s) | %s |" % [c.name, c.role, c.hp, c.speed, d.WEAPONS[c.weapons[0]].name, str(c.ability).replace("_", " "), c.cooldown, c.blurb])
		o.append("\n| Vehicle | Type | Movement | Health | Top speed (m/s) | Seats |\n|---|---|---|---|---|---|")
		for k in ["scout", "heavy", "flyer"]:
			var v: Dictionary = d.VEHICLES[fd.vehicles[k]]
			o.append("| %s | %s | %s | %d | %.0f | %d |" % [v.name, k, v.move, v.hp, v.speed, v.seats])
	o.append("\n## Weapons\n\nDamage is per pellet or hit. Magazine 0 means unlimited ammunition.\n\n| Weapon | Kind | Damage | Rounds/min | Splash damage | Magazine | Against vehicles |\n|---|---|---|---|---|---|---|")
	for w in d.WEAPONS.values(): o.append("| %s | %s | %s%s | %d | %s | %d | x%.2f |" % [w.name, w.kind, str(snappedf(w.damage, 0.1)), " x%d" % w.pellets if w.pellets > 1 else "", w.rpm, str(int(w.splash_damage)) if w.splash_damage > 0 else "none", w.mag, w.vs_vehicle])
	var file := FileAccess.open(ProjectSettings.globalize_path("res://docs/CONTENT.md"), FileAccess.WRITE)
	file.store_string("\n".join(o) + "\n"); file.close(); d.free(); print("CONTENT.md written"); quit()
