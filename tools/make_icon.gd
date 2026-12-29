extends SceneTree
## Draws the app icon: the branding-iron ring from the title page with its live coal. tools/run.sh 30 --headless --script res://tools/make_icon.gd
func _init() -> void:
	var n := 1024; var im := Image.create(n, n, false, Image.FORMAT_RGBA8); var c := Vector2(512, 512)
	for y in n:
		for x in n:
			var p := Vector2(x + 0.5, y + 0.5) - c; var q := p.abs() - Vector2(412 - 180, 412 - 180); var box := Vector2(maxf(q.x, 0), maxf(q.y, 0)).length() + minf(maxf(q.x, q.y), 0.0) - 180.0
			var a := clampf(0.5 - box, 0, 1); if a <= 0.0: continue
			var col := Color("232a30").lerp(Color("0b0e11"), clampf((p.y + 412) / 824.0, 0, 1))
			col = col.lerp(Color("46525b"), clampf(1.0 - absf(box + 5.0) / 5.0, 0, 1) * 0.8)
			var o := p + Vector2(0, 40); var ang := absf(angle_difference(o.angle(), PI / 2)); var r := o.length()
			if ang > 0.68: col = col.lerp(Color("9fb0bb").lerp(Color("6d7f8b"), clampf(p.y / 500.0 + 0.5, 0, 1)), clampf(32.0 - absf(r - 262.0), 0, 1))
			if ang > 1.3: col = col.lerp(Color("c2431f"), clampf(16.0 - absf(r - 178.0), 0, 1))
			var coal := p - Vector2(0, 205); var d := coal.length(); col = col.lerp(Color("e8692e"), exp(-d * d / 16000.0) * 0.75)
			var pent := 0.0
			for i in 5: pent = maxf(pent, coal.dot(Vector2.from_angle(-PI / 2 + 0.2 + PI / 5 + TAU * i / 5)))
			col = col.lerp(Color("ffc9a0").lerp(Color("ff8a3c"), clampf(d / 80.0, 0, 1)), clampf(66.0 - pent, 0, 1))
			col.a = a; im.set_pixel(x, y, col)
	im.save_png("res://icon.png"); print("ICON saved"); quit()
