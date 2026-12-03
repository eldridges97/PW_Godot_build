extends SceneTree
## Montage (3x) of Gen 3 pack tile art by tile name.  -- PACK_DIR OUT name...
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var pack: String = args[0]
	var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(pack + "/mod.json")).resources
	var images := []
	var w := 0
	var h := 0
	for n in args.slice(2):
		var key := "res://assets/source_0_8_11/tiles/%s.png" % n
		var img: Image
		if map.has(key): img = Image.load_from_file(pack + "/" + String(map[key]))
		else: img = Image.load_from_file(ProjectSettings.globalize_path(key))
		if img == null: continue
		img.convert(Image.FORMAT_RGBA8)
		print("PACKART ", n, " ", img.get_size(), " pack " if map.has(key) else " orig")
		img.resize(img.get_width() * 3, img.get_height() * 3, Image.INTERPOLATE_NEAREST)
		images.append(img); w += img.get_width() + 6; h = maxi(h, img.get_height())
	var canvas := Image.create(w, h, false, Image.FORMAT_RGBA8)
	canvas.fill(Color(0.3, 0.3, 0.3))
	var x := 0
	for img in images:
		canvas.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(x, 0)); x += img.get_width() + 6
	canvas.save_png(args[1])
	quit()
