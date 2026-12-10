extends SceneTree
# args: OUTDIR SHEET... ; downscale 3x on detected phase, key magenta, split sprites
const P := 3
func is_bg(c: Color) -> bool:
	return Vector3(c.r - 1.0, c.g, c.b - 1.0).length() < 0.3
# magenta-tinted fringe: hue near magenta, green well below red and blue
func is_fringe(c: Color) -> bool:
	if Vector3(c.r - 1.0, c.g, c.b - 1.0).length() < 0.55: return true
	return c.h > 0.80 and c.h < 0.93 and c.s > 0.12 and c.g < min(c.r, c.b) - 0.06
func phase(im: Image, horiz: bool) -> int:
	var bins := [0.0, 0.0, 0.0]
	var w := im.get_width(); var h := im.get_height()
	for y in range(1, h, 2):
		for x in range(1, w):
			var c := im.get_pixel(x, y) if horiz else im.get_pixel(y % w, x % h)
			var p := im.get_pixel(x - 1, y) if horiz else im.get_pixel(y % w, (x - 1) % h)
			if is_bg(c) or is_bg(p): continue
			bins[x % P] += abs(c.get_luminance() - p.get_luminance())
	var bi := 0
	for i in 3: if bins[i] > bins[bi]: bi = i
	return bi  # edge falls at x%3==bi, so block starts at bi
func _init():
	var a := OS.get_cmdline_user_args()
	var out: String = a[0]
	DirAccess.make_dir_recursive_absolute(out)
	for f in a.slice(1):
		var im := Image.load_from_file(f)
		var px := phase(im, true)
		var py := phase(im, false)
		var nw := (im.get_width() - px) / P; var nh := (im.get_height() - py) / P
		var sm := Image.create(nw, nh, false, Image.FORMAT_RGBA8)
		for y in nh:
			for x in nw:
				var c := im.get_pixel(px + x * P + 1, py + y * P + 1)
				if is_bg(c):
					# corner-of-block fallback: majority of the 3x3
					var keep := 0; var acc := Color(0, 0, 0, 0)
					for dy in 3:
						for dx in 3:
							var q := im.get_pixel(px + x * P + dx, py + y * P + dy)
							if not is_bg(q): keep += 1; acc = q
					if keep >= 6: sm.set_pixel(x, y, acc)
					continue
				sm.set_pixel(x, y, c)
		# strip fringe only where it touches background, 2 passes
		for _pass in 3:
			var kill := []
			for y in nh:
				for x in nw:
					var c := sm.get_pixel(x, y)
					if c.a == 0 or not is_fringe(c): continue
					for d in [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]:
						var q: Vector2i = Vector2i(x, y) + d
						if q.x < 0 or q.y < 0 or q.x >= nw or q.y >= nh or sm.get_pixelv(q).a == 0:
							kill.append(Vector2i(x, y)); break
			for k in kill: sm.set_pixelv(k, Color(0, 0, 0, 0))
		# components, 8-conn
		var lab := PackedInt32Array(); lab.resize(nw * nh); lab.fill(-1)
		var boxes := []
		for y in nh:
			for x in nw:
				if lab[y * nw + x] != -1 or sm.get_pixel(x, y).a == 0: continue
				var id := boxes.size(); var st := [Vector2i(x, y)]; lab[y * nw + x] = id
				var r := Rect2i(x, y, 1, 1); var n := 0
				while st.size():
					var p: Vector2i = st.pop_back(); n += 1
					r = r.expand(p); r = r.expand(p + Vector2i.ONE)
					for dy in [-1, 0, 1]:
						for dx in [-1, 0, 1]:
							var q := p + Vector2i(dx, dy)
							if q.x < 0 or q.y < 0 or q.x >= nw or q.y >= nh: continue
							if lab[q.y * nw + q.x] != -1 or sm.get_pixel(q.x, q.y).a == 0: continue
							lab[q.y * nw + q.x] = id; st.append(q)
				boxes.append([r, n])
		# merge boxes closer than 4 px (scatter rocks, flower clusters)
		var rects := []
		for b in boxes:
			if b[1] >= 4: rects.append(b[0])
		var merged := true
		while merged:
			merged = false
			for i in rects.size():
				for j in range(i + 1, rects.size()):
					if rects[i].grow(2).intersects(rects[j]):
						rects[i] = rects[i].merge(rects[j]); rects.remove_at(j); merged = true; break
				if merged: break
		rects.sort_custom(func(p, q): return p.position.y + p.size.y / 2 < q.position.y - 10 or (abs(p.position.y + p.size.y / 2 - q.position.y - q.size.y / 2) < 30 and p.position.x < q.position.x))
		var base := f.get_file().get_basename()
		var i := 0
		for r in rects:
			if r.size.x * r.size.y < 120: continue
			sm.get_region(r).save_png("%s/%s_%02d.png" % [out, base, i])
			print(base, "_%02d " % i, r.size)
			i += 1
	quit()
