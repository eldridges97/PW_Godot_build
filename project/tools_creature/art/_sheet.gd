extends SceneTree
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	var names: Array = args.slice(1)
	var cols := 8
	var cell := 80
	var sheet := Image.create(cols * cell, ceili(names.size() / float(cols)) * cell * 2, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(1, 0, 1))
	for i in names.size():
		var img := Image.load_from_file(ProjectSettings.globalize_path("res://assets/source_0_8_11/tiles/" + names[i] + ".png"))
		if img == null: continue
		img.convert(Image.FORMAT_RGBA8)
		img.resize(img.get_width() * 4, img.get_height() * 4, Image.INTERPOLATE_NEAREST)
		sheet.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i((i % cols) * cell, (i / cols) * cell * 2))
	sheet.save_png(out)
	print(names)
	quit()
