extends SceneTree
# Contact sheet: each ledge tile in pack(summer)/autumn/winter/spring, 8x.
func _init() -> void:
	var names := ["ledge1_left", "ledge1_right", "ledge_grass_left", "ledge_grass_right", "ledge_grass_down", "ledge1_corner_bl"]
	var seasons := ["summer", "autumn", "winter", "spring"]
	var sheet := Image.create(16 * 8 * seasons.size() + 8 * seasons.size(), 16 * 8 * names.size() + 8 * names.size(), false, Image.FORMAT_RGBA8)
	sheet.fill(Color(1, 0, 1))
	var zr := ZIPReader.new()
	zr.open("res://data/gen3_overhaul.pwmod")
	var manifest: Dictionary = JSON.parse_string(zr.read_file("mod.json").get_string_from_utf8())
	for r in names.size():
		for s in seasons.size():
			var img: Image
			if seasons[s] == "summer":
				var res_path := "res://assets/source_0_8_11/tiles/%s.png" % names[r]
				var f: String = manifest.resources.get(res_path, "")
				if f.is_empty(): print("LEDGE no pack art for ", names[r]); continue
				img = Image.new(); img.load_png_from_buffer(zr.read_file(f))
			else:
				img = Image.load_from_file("res://assets/creature_seasons/%s/%s.png" % [seasons[s], names[r]])
			if img == null: continue
			img.convert(Image.FORMAT_RGBA8)
			print("LEDGE ", names[r], " ", seasons[s], " size ", img.get_size())
			var big := img.duplicate(); big.resize(img.get_width() * 8, img.get_height() * 8, Image.INTERPOLATE_NEAREST)
			sheet.blit_rect(big, Rect2i(Vector2i.ZERO, Vector2i(mini(big.get_width(), 128), mini(big.get_height(), 128))), Vector2i(s * 136, r * 136))
	sheet.save_png("C:/Users/Spencer/AppData/Local/Temp/claude/79b0503c76eed0ee/d3ca54ab-c547-4a3a-82b4-a284d0781ddb/scratchpad/ledges.png")
	quit()
