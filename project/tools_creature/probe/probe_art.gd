extends SceneTree
## Montage of tile art (4x) for a quick look.  -- OUT name...
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	var images := []
	var w := 0
	for n in args.slice(1):
		var img := Image.load_from_file(ProjectSettings.globalize_path("res://assets/source_0_8_11/tiles/%s.png" % n))
		if img == null: continue
		img.convert(Image.FORMAT_RGBA8)
		img.resize(img.get_width() * 4, img.get_height() * 4, Image.INTERPOLATE_NEAREST)
		images.append(img); w += img.get_width() + 8
	var canvas := Image.create(w, 200, false, Image.FORMAT_RGBA8)
	canvas.fill(Color(0.3, 0.3, 0.3))
	var x := 0
	for img in images:
		canvas.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(x, 0)); x += img.get_width() + 8
	canvas.save_png(out)
	quit()
