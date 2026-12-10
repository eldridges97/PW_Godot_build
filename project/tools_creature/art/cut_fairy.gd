extends SceneTree
## Dec 10: tree_fairy1/2 had the old checkered grass square baked in. Cut
## it away (flood from the border through the border's colours) and put a
## soft round shadow under the object, for the painted overworld.
## Run from project/: reads the originals from ARGS[0] (backup folder).
func _init() -> void:
	var src: String = OS.get_cmdline_user_args()[0]
	for name in ["tree_fairy1", "tree_fairy2"]:
		var img := Image.load_from_file(src + "/" + name + "_old.png")
		img.convert(Image.FORMAT_RGBA8)
		var w := img.get_width()
		var h := img.get_height()
		var counts := {}
		for x in w:
			for y in [0, h - 1]:
				var k := img.get_pixel(x, y).to_html(false)
				counts[k] = counts.get(k, 0) + 1
		for y in h:
			for x in [0, w - 1]:
				var k := img.get_pixel(x, y).to_html(false)
				counts[k] = counts.get(k, 0) + 1
		var bg := {}
		for k in counts:
			if counts[k] >= 3 and Color(k).get_luminance() > 0.25: bg[k] = true
		var seen := {}
		var stack := []
		for x in w:
			stack.append(Vector2i(x, 0)); stack.append(Vector2i(x, h - 1))
		for y in h:
			stack.append(Vector2i(0, y)); stack.append(Vector2i(w - 1, y))
		while not stack.is_empty():
			var p: Vector2i = stack.pop_back()
			if p.x < 0 or p.y < 0 or p.x >= w or p.y >= h or seen.has(p): continue
			if not bg.has(img.get_pixelv(p).to_html(false)): continue
			seen[p] = true
			img.set_pixelv(p, Color(0, 0, 0, 0))
			for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				stack.append(p + o)
		# Lone background specks left inside the outline go too.
		for y in h:
			for x in w:
				var c := img.get_pixel(x, y)
				if c.a > 0.0 and bg.has(c.to_html(false)):
					var open := 0
					for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
						var q: Vector2i = Vector2i(x, y) + o
						if q.x < 0 or q.y < 0 or q.x >= w or q.y >= h or img.get_pixelv(q).a == 0.0: open += 1
					if open >= 2: img.set_pixel(x, y, Color(0, 0, 0, 0))
		# Stray specks (old checker dots) standing alone.
		for pass_i in 2:
			for y in h:
				for x in w:
					if img.get_pixel(x, y).a == 0.0: continue
					var empty := 0
					for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
						var q: Vector2i = Vector2i(x, y) + o
						if q.x < 0 or q.y < 0 or q.x >= w or q.y >= h or img.get_pixelv(q).a == 0.0: empty += 1
					if empty >= 3: img.set_pixel(x, y, Color(0, 0, 0, 0))
		# Soft shadow at the foot.
		var cx := w * 0.5
		var cy := h - 2.5
		for y in h:
			for x in w:
				if img.get_pixel(x, y).a > 0.0: continue
				var q := Vector2((x + 0.5 - cx) / (w * 0.42), (y + 0.5 - cy) / 2.6)
				if q.length() < 1.0: img.set_pixel(x, y, Color(0.05, 0.12, 0.05, 0.3))
		img.save_png(ProjectSettings.globalize_path("res://assets/source_0_8_11/tiles/" + name + ".png"))
		print("cut ", name, " bg colours ", bg.keys())
	quit()
