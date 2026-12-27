extends SceneTree
## tools/run.sh 60 --headless -s res://tools/sheet.gd -- <out.png> <columns> <cell width> <image> ... : joins pictures into one sheet.
func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var cols := int(a[1]); var w := int(a[2]); var files := a.slice(3); var h := 0; var ims := []
	for f in files:
		var im := Image.load_from_file(f)
		if im == null: print("missing ", f); continue
		im.convert(Image.FORMAT_RGB8); im.resize(w, int(float(w) * im.get_height() / im.get_width()), Image.INTERPOLATE_LANCZOS)
		h = maxi(h, im.get_height()); ims.append(im)
	var out := Image.create(w * cols, h * ceili(float(ims.size()) / cols), false, Image.FORMAT_RGB8)
	for i in ims.size(): out.blit_rect(ims[i], Rect2i(Vector2i.ZERO, ims[i].get_size()), Vector2i((i % cols) * w, (i / cols) * h))
	out.save_png(a[0]); print("sheet ", a[0], " ", ims.size()); quit()
