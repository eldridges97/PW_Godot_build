extends SceneTree
## Reference sheet of tiles as the art pack (data/gen3_overhaul.pwmod) draws
## them, falling back to the base tile, for matching downloaded art to our style.
## Usage: godot --headless --script res://tools_creature/art/pack_ref_sheet.gd --
##   OUT.png SCALE REGEX
## Tiles whose res:// path matches REGEX are laid out 8 per row in 32x32 cells
## (bigger tiles are cropped); the index -> name list is printed.

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var scale := int(a[1])
	var re := RegEx.create_from_string(a[2])
	var zip := ZIPReader.new()
	zip.open("res://data/gen3_overhaul.pwmod")
	var mod: Dictionary = JSON.parse_string(zip.read_file("mod.json").get_string_from_utf8())
	var resources: Dictionary = mod.resources
	var paths: Array = []
	for p in resources:
		if re.search(p): paths.append(p)
	# Base tiles not replaced by the pack.
	var dir_paths := _list("res://assets/source_0_8_11/tiles")
	for p in dir_paths:
		if re.search(p) and not resources.has(p): paths.append(p)
	paths.sort()
	var cell := 32
	var cols := 8
	var rows := ceili(paths.size() / float(cols))
	var out := Image.create(cols * (cell + 2) * scale, maxi(1, rows) * (cell + 2) * scale, false, Image.FORMAT_RGBA8)
	out.fill(Color(0.2, 0.2, 0.25))
	for i in paths.size():
		var p: String = paths[i]
		var img := Image.new()
		if resources.has(p):
			img.load_png_from_buffer(zip.read_file(resources[p]))
		else:
			img = Image.load_from_file(ProjectSettings.globalize_path(p))
		img.convert(Image.FORMAT_RGBA8)
		var ox := (i % cols) * (cell + 2) * scale
		var oy := (i / cols) * (cell + 2) * scale
		for y in mini(cell, img.get_height()):
			for x in mini(cell, img.get_width()):
				var c := img.get_pixel(x, y)
				var bg := Color(0.85, 0.85, 0.9) if ((x / 4 + y / 4) % 2 == 0) else Color(0.7, 0.7, 0.78)
				out.fill_rect(Rect2i(ox + x * scale, oy + y * scale, scale, scale), bg.lerp(Color(c.r, c.g, c.b), c.a))
		print("%d %s %dx%d %s" % [i, p.get_file(), img.get_width(), img.get_height(), "pack" if resources.has(p) else "base"])
	out.save_png(a[0])
	quit()

func _list(path: String) -> Array:
	var out: Array = []
	var d := DirAccess.open(path)
	if d == null: return out
	for f in d.get_files():
		if f.ends_with(".png"): out.append(path + "/" + f)
	for sub in d.get_directories():
		out.append_array(_list(path + "/" + sub))
	return out
