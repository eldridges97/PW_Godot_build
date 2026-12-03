extends SceneTree
## Enlarged crop of a tile sheet with a tile grid and row/column numbers, for
## picking tiles from downloaded packs.
## Usage: godot --headless --script res://tools_creature/art/contact_sheet.gd --
##   IN.png OUT.png TILE [SCALE] [Y0] [HEIGHT] [X0] [WIDTH]
## TILE is the source tile size (16, or 32 for RPG Maker sheets). Every grid
## line is labelled every 4 tiles with its index.

const DIGITS := {
	"0": ["111", "101", "101", "101", "111"], "1": ["010", "110", "010", "010", "111"],
	"2": ["111", "001", "111", "100", "111"], "3": ["111", "001", "111", "001", "111"],
	"4": ["101", "101", "111", "001", "001"], "5": ["111", "100", "111", "001", "111"],
	"6": ["111", "100", "111", "101", "111"], "7": ["111", "001", "010", "010", "010"],
	"8": ["111", "101", "111", "101", "111"], "9": ["111", "101", "111", "001", "111"],
}

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var src := Image.load_from_file(a[0])
	if src == null or src.is_empty():
		printerr("cannot load ", a[0])
		quit(1)
		return
	src.convert(Image.FORMAT_RGBA8)
	var tile := int(a[2])
	var scale := int(a[3]) if a.size() > 3 else 2
	var y0 := int(a[4]) if a.size() > 4 else 0
	var h := int(a[5]) if a.size() > 5 else src.get_height() - y0
	var x0 := int(a[6]) if a.size() > 6 else 0
	var w := int(a[7]) if a.size() > 7 else src.get_width() - x0
	h = mini(h, src.get_height() - y0)
	w = mini(w, src.get_width() - x0)
	var margin := 14
	var out := Image.create(w * scale + margin, h * scale + margin, false, Image.FORMAT_RGBA8)
	out.fill(Color(0.2, 0.2, 0.25))
	for y in h:
		for x in w:
			var c := src.get_pixel(x0 + x, y0 + y)
			# Checkerboard under transparency so cut-outs are visible.
			var bg := Color(0.85, 0.85, 0.9) if ((x / 4 + y / 4) % 2 == 0) else Color(0.7, 0.7, 0.78)
			var px := bg.lerp(Color(c.r, c.g, c.b), c.a)
			out.fill_rect(Rect2i(margin + x * scale, margin + y * scale, scale, scale), px)
	var grid := Color(1, 0, 0.6, 0.9)
	for tx in range(0, w + 1, tile):
		out.fill_rect(Rect2i(margin + tx * scale, margin, 1, h * scale), grid)
		var col := (x0 + tx) / tile
		if col % 4 == 0 and tx < w:
			_text(out, str(col), margin + tx * scale + 2, 2)
	for ty in range(0, h + 1, tile):
		out.fill_rect(Rect2i(margin, margin + ty * scale, w * scale, 1), grid)
		var row := (y0 + ty) / tile
		if row % 2 == 0 and ty < h:
			_text(out, str(row), 0, margin + ty * scale + 2)
	out.save_png(a[1])
	quit()

func _text(img: Image, s: String, x: int, y: int) -> void:
	for ch in s:
		var g: Array = DIGITS[ch]
		for r in 5:
			for c in 3:
				if g[r][c] == "1":
					img.fill_rect(Rect2i(x + c * 2, y + r * 2, 2, 2), Color.WHITE)
		x += 8
