extends SceneTree
## Is each image a clean 2x nearest-neighbour upscale (every 2x2 block one
## colour)? Prints the share of clean blocks per file.
## Usage: godot --headless --script res://tools_creature/art/check_2x.gd -- A.png B.png ...

func _initialize() -> void:
	for path in OS.get_cmdline_user_args():
		var img := Image.load_from_file(path)
		if img == null or img.is_empty():
			print("2X cannot load ", path); continue
		img.convert(Image.FORMAT_RGBA8)
		var clean := 0
		var total := 0
		for y in range(0, img.get_height() - 1, 2):
			for x in range(0, img.get_width() - 1, 2):
				var c := img.get_pixel(x, y)
				if c.a < 0.01 and img.get_pixel(x + 1, y + 1).a < 0.01: continue
				total += 1
				if img.get_pixel(x + 1, y) == c and img.get_pixel(x, y + 1) == c and img.get_pixel(x + 1, y + 1) == c:
					clean += 1
		print("2X %.1f%% %s" % [100.0 * clean / maxf(1, total), path.get_file()])
	quit()
