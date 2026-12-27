extends RefCounted
## Tiny reference map: shows every MapKit feature. Used for tests.
func build(kit) -> void:
	kit.env({"sky_top": Color("3f7f8c"), "sky_horizon": Color("e8c9a0"), "fog_density": 0.004, "sun_dir": Vector3(-40, 30, 0)})
	var h := func(x: float, z: float) -> float:
		return maxf(0.0, Vector2(x, z).length() - 45.0) * 0.18 + sin(x * 0.08) * cos(z * 0.09) * 0.5
	var c := func(x: float, z: float, _y: float, slope: float) -> Color:
		var base := Color("8a7a4e").lerp(Color("5f6b3a"), 0.5 + 0.5 * sin(x * 0.2 + z * 0.13))
		return base.lerp(Color("6e5a48"), clampf(slope * 6.0, 0, 1))
	kit.terrain(140.0, 70, h, c)
	kit.box(kit.on_ground(0, 0, 1.0), Vector3(12, 3, 10), Color("a08c78"), {"top": Color("c8b48c")})
	kit.ramp(kit.on_ground(0, 8.9, -0.2), Vector3(4, 2.7, 8), Color("8c7a66"))
	kit.cyl(kit.on_ground(-16, -6, 4), 1.4, 9, Color("6a4c3a"), {"top_radius": 0.9})
	kit.blob(kit.on_ground(-16, -6, 10), Vector3(5, 3, 5), Color("c86a4a"), {"collide": false})
	kit.box(kit.on_ground(14, -8, 1.5), Vector3(0.6, 3, 0.6), Color("ffcf6a"), {"mat": "glow"})
	kit.light(kit.on_ground(14, -8, 4), Color("ffcf6a"))
	kit.post("a", "South Camp", kit.on_ground(0, 38), 0)
	kit.post("b", "North Camp", kit.on_ground(0, -38), 1)
	kit.post("c", "The Block", kit.on_ground(20, 0), -1)
	kit.vehicle_pad("scout", kit.on_ground(12, 36), 0.0, 0)
	kit.vehicle_pad("heavy", kit.on_ground(-12, -36), PI, 1)
	kit.vehicle_pad("flyer", kit.on_ground(-14, 34), 0.0, 0)
