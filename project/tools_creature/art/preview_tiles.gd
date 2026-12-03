extends SceneTree
## Preview of tiles laid out by name, for checking new art against ours.
## Usage: godot --headless --script res://tools_creature/art/preview_tiles.gd -- LAYOUT.txt OUT.png [SCALE]
## LAYOUT: one line per 16 px row, tile names separated by spaces; "." is
## empty ground. A name may end in @N to take frame N of a 16 px-high strip.
## Tiles bigger than 16 px are drawn from their cell's top-left. Pack art
## (data/gen3_overhaul.pwmod) wins over the base tile, as in the game.
## A first line "ground NAME" sets the tile under every cell.

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var lines := FileAccess.get_file_as_string(a[0]).strip_edges().split("\n")
	var scale := int(a[2]) if a.size() > 2 else 3
	var zip := ZIPReader.new()
	zip.open("res://data/gen3_overhaul.pwmod")
	var pack: Dictionary = (JSON.parse_string(zip.read_file("mod.json").get_string_from_utf8()) as Dictionary).resources
	var ground := ""
	if lines[0].begins_with("ground "):
		ground = lines[0].substr(7).strip_edges()
		lines.remove_at(0)
	var rows: Array = []
	var w := 0
	for l in lines:
		var cells := l.strip_edges().split(" ", false)
		rows.append(cells)
		w = maxi(w, cells.size())
	var canvas := Image.create(w * 16, rows.size() * 16, false, Image.FORMAT_RGBA8)
	canvas.fill(Color(0.53, 0.8, 0.43))
	var cache := {}
	var load_tile := func(n: String) -> Image:
		if cache.has(n): return cache[n]
		var p := "res://assets/source_0_8_11/tiles/%s.png" % n
		var img := Image.new()
		if pack.has(p):
			img.load_png_from_buffer(zip.read_file(pack[p]))
		else:
			img = Image.load_from_file(ProjectSettings.globalize_path(p))
		if img == null or img.is_empty():
			printerr("missing tile ", n); img = Image.create(16, 16, false, Image.FORMAT_RGBA8); img.fill(Color.MAGENTA)
		img.convert(Image.FORMAT_RGBA8)
		cache[n] = img
		return img
	for y in rows.size():
		for x in w:
			if ground != "":
				var gimg: Image = load_tile.call(ground)
				canvas.blend_rect(gimg, Rect2i(0, 0, 16, 16), Vector2i(x * 16, y * 16))
	for y in rows.size():
		for x in (rows[y] as Array).size():
			var n: String = rows[y][x]
			if n == ".": continue
			var frame := 0
			if "@" in n:
				frame = int(n.get_slice("@", 1)); n = n.get_slice("@", 0)
			var img: Image = load_tile.call(n)
			var rect := Rect2i(0, 0, img.get_width(), img.get_height())
			if img.get_height() == 16 and img.get_width() > 16:
				rect = Rect2i(frame * 16, 0, 16, 16)
			canvas.blend_rect(img, rect, Vector2i(x * 16, y * 16))
	canvas.resize(canvas.get_width() * scale, canvas.get_height() * scale, Image.INTERPOLATE_NEAREST)
	canvas.save_png(a[1])
	quit()
