extends SceneTree
const DIR := "C:/Users/Spencer/AppData/Local/Temp/claude/79b0503c76eed0ee/d3ca54ab-c547-4a3a-82b4-a284d0781ddb/scratchpad/maps"
func _init() -> void:
	var files: Array = OS.get_cmdline_user_args()
	var cell := 400
	var cols := 2
	var rows := int(ceil(files.size() / float(cols)))
	var sheet := Image.create(cols * cell, rows * cell, false, Image.FORMAT_RGB8)
	sheet.fill(Color.BLACK)
	for i in files.size():
		var img := Image.load_from_file(DIR + "/" + files[i])
		var s := minf(cell / float(img.get_width()), cell / float(img.get_height()))
		img.resize(int(img.get_width() * s), int(img.get_height() * s), Image.INTERPOLATE_NEAREST)
		sheet.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i((i % cols) * cell, (i / cols) * cell))
	sheet.save_png(DIR + "/montage.png")
	quit()
