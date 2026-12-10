extends SceneTree
## Creature Game (Dec 9): turns an AI-drawn sprite sheet (fake pixel art on a
## soft background) into true game sprites.
##   godot --headless --path . -s tools_creature/art/import_ai_sheet.gd -- \
##       SHEET OUT_DIR name:x0,y0,x1,y1:W,H [...]
## For each piece: the background is removed by a flood fill from the crop's
## border that follows the soft gradient (stops at the art's dark outline);
## the art is shrunk to fit W x H (bottom centred) taking the commonest colour
## of each block, not a blur; colours are cut down to at most 24; stray
## single pixels at the edge are dropped. Writes OUT_DIR/name.png at true size
## and OUT_DIR/name_preview.png at 6x.

const MAX_COLOURS := 24
const STEP_TOLERANCE := 0.055   # colour step the background flood may take
const BORDER_TOLERANCE := 0.16  # how far from the border's average it may drift

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var sheet := Image.load_from_file(args[0])
	sheet.convert(Image.FORMAT_RGBA8)
	var out_dir: String = args[1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	for entry in args.slice(2):
		var parts := String(entry).split(":")
		var r := parts[1].split(",")
		var s := parts[2].split(",")
		var rect := Rect2i(int(r[0]), int(r[1]), int(r[2]) - int(r[0]), int(r[3]) - int(r[1]))
		var sprite := _clean_piece(sheet.get_region(rect), Vector2i(int(s[0]), int(s[1])))
		sprite.save_png(out_dir.path_join(parts[0] + ".png"))
		var preview := sprite.duplicate()
		preview.resize(sprite.get_width() * 6, sprite.get_height() * 6, Image.INTERPOLATE_NEAREST)
		preview.save_png(out_dir.path_join(parts[0] + "_preview.png"))
		print("piece ", parts[0], " ", sprite.get_size())
	quit()

func _diff(a: Color, b: Color) -> float:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)

func _clean_piece(crop: Image, size: Vector2i) -> Image:
	var w := crop.get_width()
	var h := crop.get_height()
	# 1. Background mask by gradient-following flood fill from the border.
	var border_sum := Color(0, 0, 0)
	var border_count := 0
	var bg := PackedByteArray()
	bg.resize(w * h)
	var queue := PackedInt32Array()
	for x in w:
		for y in [0, h - 1]:
			queue.append(y * w + x)
	for y in h:
		for x in [0, w - 1]:
			queue.append(y * w + x)
	for k in queue:
		border_sum += crop.get_pixel(k % w, k / w)
		border_count += 1
	var border := border_sum / float(border_count)
	for k in queue:
		bg[k] = 1
	# A flat magenta key (#FF00FF, as the brief asks): every magenta-ish
	# pixel is background, gaps inside the art included, and so are edge
	# pixels half mixed with it.
	for y in h:
		for x in w:
			var m := crop.get_pixel(x, y)
			if m.r - m.g > 0.45 and m.b - m.g > 0.45 and absf(m.r - m.b) < 0.25:
				bg[y * w + x] = 1
	var head := 0
	while head < queue.size():
		var k := queue[head]
		head += 1
		var c := crop.get_pixel(k % w, k / w)
		for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nx: int = k % w + o.x
			var ny: int = k / w + o.y
			if nx < 0 or ny < 0 or nx >= w or ny >= h: continue
			var nk := ny * w + nx
			if bg[nk] == 1: continue
			var nc := crop.get_pixel(nx, ny)
			if _diff(nc, c) < STEP_TOLERANCE and _diff(nc, border) < BORDER_TOLERANCE * 3.0:
				bg[nk] = 1
				queue.append(nk)
	# Edge pixels tinted by the magenta (purple specks): two passes peel any
	# art pixel touching the background whose red and blue both stand above
	# its green.
	for pass_index in 2:
		var peel: Array = []
		for y in range(1, h - 1):
			for x in range(1, w - 1):
				var k := y * w + x
				if bg[k] == 1: continue
				var c := crop.get_pixel(x, y)
				if c.r - c.g > 0.12 and c.b - c.g > 0.12 and (bg[k - 1] == 1 or bg[k + 1] == 1 or bg[k - w] == 1 or bg[k + w] == 1):
					peel.append(k)
		for k in peel:
			bg[k] = 1
	# 2. Bounding box of the art.
	var box := Rect2i()
	var first := true
	for y in h:
		for x in w:
			if bg[y * w + x] == 0:
				if first:
					box = Rect2i(x, y, 1, 1)
					first = false
				else:
					box = box.expand(Vector2i(x, y)).expand(Vector2i(x + 1, y + 1))
	# 3. Shrink: each target pixel takes the commonest (quantised) colour of
	# its block; it is see-through when most of the block is background.
	var scale := maxf(float(box.size.x) / float(size.x), float(box.size.y) / float(size.y))
	var tw := mini(size.x, int(round(box.size.x / scale)))
	var th := mini(size.y, int(round(box.size.y / scale)))
	var out := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	out.fill(Color(0, 0, 0, 0))
	var ox := (size.x - tw) / 2
	var oy := size.y - th
	for ty in th:
		for tx in tw:
			var x0 := box.position.x + int(tx * scale)
			var y0 := box.position.y + int(ty * scale)
			var x1 := box.position.x + int((tx + 1) * scale)
			var y1 := box.position.y + int((ty + 1) * scale)
			var counts := {}
			var sums := {}
			var art := 0
			var total := 0
			for y in range(mini(y0, h - 1), clampi(y1, y0 + 1, h)):
				for x in range(mini(x0, w - 1), clampi(x1, x0 + 1, w)):
					total += 1
					if bg[y * w + x] == 1: continue
					art += 1
					var c := crop.get_pixel(x, y)
					var key := Vector3i(int(c.r * 15.0), int(c.g * 15.0), int(c.b * 15.0))
					counts[key] = counts.get(key, 0) + 1
					sums[key] = (sums.get(key, Color(0, 0, 0, 0)) as Color) + c
			if art * 2 < total: continue
			var best: Vector3i
			var best_count := -1
			for key in counts:
				if counts[key] > best_count:
					best_count = counts[key]
					best = key
			var mean: Color = sums[best] / float(best_count)
			mean.a = 1.0
			out.set_pixel(ox + tx, oy + ty, mean)
	# 4. Fewer colours (k-means on the opaque pixels).
	_reduce(out)
	# 5. Drop lone edge pixels (no opaque 4-neighbour).
	var lone: Array = []
	for y in size.y:
		for x in size.x:
			if out.get_pixel(x, y).a == 0.0: continue
			var n := 0
			for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q: Vector2i = Vector2i(x, y) + o
				if q.x >= 0 and q.y >= 0 and q.x < size.x and q.y < size.y and out.get_pixel(q.x, q.y).a > 0.0:
					n += 1
			if n == 0: lone.append(Vector2i(x, y))
	for p in lone:
		out.set_pixel(p.x, p.y, Color(0, 0, 0, 0))
	return out

func _reduce(image: Image) -> void:
	var pixels: Array = []
	for y in image.get_height():
		for x in image.get_width():
			var c := image.get_pixel(x, y)
			if c.a > 0.0: pixels.append(c)
	if pixels.size() <= MAX_COLOURS: return
	var centres: Array = []
	for i in MAX_COLOURS:
		centres.append(pixels[int(float(i) / MAX_COLOURS * pixels.size())])
	for round_index in 12:
		var sums: Array = []
		var counts: Array = []
		for i in MAX_COLOURS:
			sums.append(Color(0, 0, 0, 0)); counts.append(0)
		for c in pixels:
			var i := _nearest(centres, c)
			sums[i] += c; counts[i] += 1
		for i in MAX_COLOURS:
			if counts[i] > 0: centres[i] = sums[i] / float(counts[i])
	for y in image.get_height():
		for x in image.get_width():
			var c := image.get_pixel(x, y)
			if c.a == 0.0: continue
			var m: Color = centres[_nearest(centres, c)]
			m.a = 1.0
			image.set_pixel(x, y, m)

func _nearest(centres: Array, c: Color) -> int:
	var best := 0
	var best_d := 99.0
	for i in centres.size():
		var d := _diff(centres[i], c)
		if d < best_d:
			best_d = d
			best = i
	return best
