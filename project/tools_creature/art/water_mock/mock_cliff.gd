extends SceneTree
## Cliff + waterfall mock (Dec 9): the game's stepped cell cliff vs the
## same cells painted as one smooth, curving cliff with a taller face and a
## fall that rolls over the edge. Args: OUT_DIR
const W := 320
const H := 208
const TOPROW := [3, 3, 4, 4, 4, 5, 5, 6, 6, 6, 6, 6, 6, 5, 5, 4, 4, 4, 3, 3]
const GRASS := ["3e7a3a", "4e8e42", "5ea04c", "74b45a", "8cc86a"]
const ROCK := ["40362f", "61534a", "837364", "a69580", "c9b9a0"]
const RIVER := ["9ad8d6", "74c4d0", "58a8c8", "468cbc", "3a74aa", "2e5e96"]
const FX := 152.0
const FHW := 16.0
var nb := FastNoiseLite.new()
var img: Image
var smooth := true
var face := 36
var top := PackedByteArray()
var ph := 0.0

func h(x: int, y: int, s := 0) -> float:
	var v := sin(float(x) * 127.1 + float(y) * 311.7 + float(s) * 74.7) * 43758.5453
	return v - floor(v)

func c(hex: String) -> Color: return Color(hex)

func vor(x: float, y: float, cw: float, ch: float, s: int) -> Vector2:
	var gx := int(floor(x / cw)); var gy := int(floor(y / ch))
	var b1 := 1e9; var b2 := 1e9; var id := 0.0
	for oy in range(-1, 2):
		for ox in range(-1, 2):
			var px := (gx + ox + 0.15 + h(gx + ox, gy + oy, s) * 0.7) * cw
			var py := (gy + oy + 0.15 + h(gx + ox, gy + oy, s + 1) * 0.7) * ch
			var d := Vector2(x - px, y - py).length()
			if d < b1: b2 = b1; b1 = d; id = h(gx + ox, gy + oy, s + 2)
			elif d < b2: b2 = d
	return Vector2(b2 - b1, id)

func cell_high(x: int, y: int) -> bool:
	var cx := clampi(x / 16, 0, 19)
	return y < TOPROW[cx] * 16

func build_top() -> void:
	top.resize(W * H)
	if not smooth:
		for y in H: for x in W: top[y * W + x] = 1 if cell_high(x, y) else 0
		return
	# Round the cell steps off: average over a 22 px box, plus a wobble.
	var R := 11
	for y in H:
		for x in W:
			var n := 0; var t := 0
			for oy in range(-R, R + 1, 2):
				for ox in range(-R, R + 1, 2):
					t += 1
					if cell_high(clampi(x + ox, 0, W - 1), clampi(y + oy, -50, H - 1)): n += 1
			var v := float(n) / float(t) + nb.get_noise_2d(x * 2.0, y * 2.0) * 0.12
			if absf(x - FX) < FHW + 6.0: v = float(n) / float(t)   # flat where the river goes over
			top[y * W + x] = 1 if v > 0.5 else 0

func is_top(x: int, y: int) -> bool:
	if y < 0: return true
	if x < 0 or x >= W or y >= H: return false
	return top[y * W + x] == 1

func grass(x: int, y: int) -> Color:
	var big := nb.get_noise_2d(x * 0.8, y * 0.8)
	var i := 2
	if big > 0.25: i = 3
	elif big < -0.3: i = 1
	var gx := int(floor(x / 7.0)); var gy := int(floor(y / 6.0))
	var tx := gx * 7 + 3 + int(h(gx, gy, 3) * 2); var ty := gy * 6 + 4
	if h(gx, gy, 4) < 0.5 and y == ty and absi(x - tx) <= 1: i = mini(i + 1, 4)
	if h(gx, gy, 4) < 0.5 and y == ty + 1 and absi(x - tx) <= 1: i = maxi(i - 1, 0)
	if (i == 2 or i == 3) and h(x, y, 7) < 0.06: i += 1 if h(x, y, 8) > 0.5 else -1
	return c(GRASS[i])

func ftone(t: float) -> Color:
	var ramp := ["2e5e96", "3a74aa", "468cbc", "58a8c8", "74c4d0", "9ad8d6", "e8fbff"]
	return c(ramp[clampi(int(round(t)), 0, 6)])

func put(x: int, y: int, col: Color) -> void:
	if x >= 0 and y >= 0 and x < W and y < H:
		img.set_pixel(x, y, img.get_pixel(x, y).blend(col) if col.a < 1.0 else col)

func render() -> Image:
	img = Image.create(W, H, false, Image.FORMAT_RGBA8)
	build_top()
	var edge_y := TOPROW[int(FX) / 16] * 16
	var foot := edge_y + face
	for y in H:
		for x in W:
			var u := float(x) - FX
			if is_top(x, y):
				# Plateau; the river on it speeds up and smooths toward the lip.
				var e := 0
				while e < 30 and is_top(x, y + e + 1): e += 1
				var hw := FHW + (nb.get_noise_2d(x * 3, y * 3) * 2.0 if y < edge_y - 20 else 0.0)
				if absf(u) < hw:
					var t := river_tone(u, float(y), hw)
					if not smooth and e < 1: t = 5.0
					img.set_pixel(x, y, ftone(t))
					var side := hw - absf(u)
					if side < 1.0: img.set_pixel(x, y, c(GRASS[0]).lerp(ftone(t), 0.5))
				else:
					var col := grass(x, y)
					if e == 0: col = col.lightened(0.18)
					img.set_pixel(x, y, col)
				continue
			var r := 0
			while r < face and not is_top(x, y - r - 1): r += 1
			r += 1
			if r <= face:
				img.set_pixel(x, y, rock(x, y, r))
			else:
				img.set_pixel(x, y, below(x, y, foot))
	fall(edge_y, foot)
	return img

## The river's own look (streaks sliding along); the fall carries it on
## unchanged over the edge.
func river_tone(u: float, y: float, hw: float) -> float:
	var lane := int(u + 40) / 2
	var run := fposmod(y - ph * 24.0 + h(lane, 1) * 24.0, 12.0)
	var t := 3.0 if hw - absf(u) > 4.0 else 2.0
	if h(lane, 2) < 0.3 and run < 4.0: t = 4.0
	return t

func rock(x: int, y: int, r: int) -> Color:
	var bandh := 8.0 if smooth else 6.0
	var row := int(floor((r - 1) / bandh))
	var v := vor(x + row * 5.0, r, 13.0, bandh, 5 + row)
	var up := vor(x + row * 5.0, r - 2.0, 13.0, bandh, 5 + row)
	var col := c(ROCK[2]) if v.y > 0.35 else c(ROCK[1])
	if v.x < 1.0 or fposmod(r - 1, bandh) < 1.0: col = c(ROCK[0])
	elif up.x < 1.0 or fposmod(r - 1, bandh) < 2.2: col = c(ROCK[3])
	if r <= 2: col = c(GRASS[1]) if h(x, y) > 0.35 else c(ROCK[4])
	col = col.darkened(clampf(float(r) / float(face) * 0.3, 0.0, 0.3))
	if smooth:
		# grass hanging over the lip, the odd vine
		if r < 6 and h(x, 3, 9) < 0.3 and r < 2 + int(h(x, 4, 9) * 4.0): col = c(GRASS[1])
		var vx := int(floor(x / 23.0))
		if h(vx, 0, 12) < 0.35 and absf(x - (vx * 23 + 6 + h(vx, 1, 12) * 10)) < 1.0 and r < 6 + int(h(vx, 2, 12) * 20) and absf(x - FX) > FHW + 4:
			col = c(GRASS[0]) if (r + x) % 3 else c(GRASS[2])
	return col

func below(x: int, y: int, foot: int) -> Color:
	var l := Vector2((x - FX) / 70.0, (y - foot - 16.0) / 26.0).length() + nb.get_noise_2d(x * 3, y * 3) * 0.12
	var col: Color
	if l < 1.0:
		var d := (1.0 - l) * 26.0
		var i := clampi(int(d / 5.0), 0, 5)
		col = c(RIVER[i])
		if l > 0.94: col = c("d8f6f2")
	else:
		col = grass(x, y)
	# shadow at the cliff foot
	var r := 0
	while r < 6 and not is_top(x, y - r - face - 1): r += 1
	if r < 6: col = col.darkened(0.25 - r * 0.04)
	return col

func fall(edge_y: int, foot: int) -> void:
	for y in range(edge_y - 8, foot + 1):
		var v := float(y - edge_y)
		var spread := maxf(v, 0.0) * (0.08 if smooth else 0.0)
		var wl := (sin(y * 0.33 + ph * TAU) * 0.9 + sin(y * 0.12) * 0.7) * clampf(v / 8.0, 0.0, 1.0) if smooth else 0.0
		var wr := (sin(y * 0.29 + ph * TAU + 2.1) * 0.9 + sin(y * 0.1 + 0.4) * 0.7) * clampf(v / 8.0, 0.0, 1.0) if smooth else 0.0
		var left := FX - FHW - spread - wl
		var right := FX + FHW + spread + wr
		for x in range(int(floor(left)), int(ceil(right))):
			if is_top(x, y): continue
			# Rows below this column's real edge (the smoothed edge wanders).
			var ey := y
			while ey > edge_y - 12 and not is_top(x, ey - 1): ey -= 1
			var fv := float(y - ey)
			var u := float(x) - FX
			var side := maxf(0.0, minf(x - left, right - x - 1.0))
			var t: float
			var a := 1.0
			if not smooth:
				var band := fposmod(fv - ph * 16.0, 8.0)
				t = 3.0 + (1.0 if band < 2.0 else 0.0)
				if fv < 2: t = 5.0
				put(x, y, Color(ftone(t), 1.0))
				continue
			# Same water as the river over the edge; it only changes once it
			# is falling: the bands start lower in the middle (the bulge).
			var q := clampf(u / FHW, -1.0, 1.0)
			var vr := fv - 3.0 * (1.0 - q * q)
			var base := river_tone(u, float(y) * 1.6, FHW)
			var k := clampf((vr - 1.0) / 8.0, 0.0, 1.0)
			var bv := vr - ph * 24.0
			var rowi := floori(bv / 6.0)
			var wave := 1.5 * sin(u * 0.3 + rowi * 1.9) + 0.7 * sin(u * 0.13 + rowi)
			var b := fposmod(bv + wave, 6.0)
			var bt := 3.0
			if b < 1.0: bt = 6.0
			elif b < 2.0: bt = 5.0
			elif b < 3.0: bt = 4.0
			elif b > 4.8: bt = 1.0
			elif b > 3.9: bt = 2.0
			t = base if k <= 0.0 else (bt if h(x, y, 13) < k else base)
			var lane := int(u + 40) / 2
			if k > 0.5 and h(lane, 4) < 0.2 and fposmod(fv - ph * 48.0 + h(lane, 3) * 24.0, 24.0) < 6.0: t = maxf(t, 5.0)
			var air := clampf((fv - face * 0.6) / (face * 0.4), 0.0, 1.0)
			var rn := fposmod(fv - ph * 48.0 + h(lane, 8) * 24.0, 8.0)
			if air > 0.0 and h(lane, 9) < 0.6 and rn < air * 5.0: t = 6.0
			# See-through at the sides once falling, more solid inward.
			if side < 6.0:
				a = lerpf(1.0, 0.3 + 0.7 * pow(side / 6.0, 0.8), clampf(fv / 6.0, 0.0, 1.0))
			put(x, y, Color(ftone(t), a))
	if not smooth:
		for x in range(int(FX - FHW) - 2, int(FX + FHW) + 2):
			for y in range(foot - 3, foot + 4):
				if h(x, y, 1) < 0.6: put(x, y, Color(1, 1, 1, 0.95))
		return
	# spray off the sides
	for i in 24:
		var s := -1 if i % 2 == 0 else 1
		var t := fposmod(h(i, 1, 5) + ph, 1.0)
		var sy := edge_y + 8.0 + h(i, 2, 5) * float(face - 12)
		var sx := (FX - FHW if s < 0 else FX + FHW) + s * (1.0 + t * 7.0)
		put(int(sx), int(sy + t * 10.0 - sin(t * PI) * 3.0), Color(0.92, 0.98, 1.0, 0.85 * (1.0 - t)))
	# ripples, front halves only on the pool
	for y in range(foot + 2, H):
		for x in W:
			var l := Vector2((x - FX) / 2.0, y - foot - 2.0).length()
			var pl := Vector2((x - FX) / 70.0, (y - foot - 16.0) / 26.0).length()
			if pl > 0.92: continue
			for k in 3:
				var rr := 12.0 + k * 9.0 + ph * 9.0
				if absf(l - rr) < 0.5 and h(x, y, 6) < 0.85:
					put(x, y, Color(0.85, 0.97, 0.96, 0.7 * clampf(1.0 - rr / 44.0, 0.0, 1.0)))
	# foam puffs churning at the foot
	var puffs := 6
	for i in range(puffs + 2):
		var pu := FX - FHW - 4.0 + (FHW * 2.0 + 8.0) * float(i) / float(puffs + 1)
		var bob := sin(ph * TAU * 2.0 + i * 2.3)
		var pc := Vector2(pu + bob, foot + 1.0 + bob * 0.8)
		var pr := 4.0 + 1.0 * sin(ph * TAU + i * 1.7) - (1.2 if i == 0 or i == puffs + 1 else 0.0)
		for by in range(int(pc.y - pr) - 1, int(pc.y + pr) + 2):
			for bx in range(int(pc.x - pr) - 1, int(pc.x + pr) + 2):
				var d := Vector2(bx + 0.5, by + 0.5).distance_to(pc)
				if d > pr: continue
				var col := Color(1, 1, 1)
				if d > pr - 1.0: col = Color(0.80, 0.94, 0.98)
				elif by > pc.y + pr * 0.3: col = Color(0.88, 0.97, 1.0)
				put(bx, by, col)
	for i in 14:
		var t := fposmod(h(i, 1, 9) + ph, 1.0)
		var a := (h(i, 2, 9) - 0.5) * PI * 0.9 + PI * 0.5
		var p := Vector2(FX, foot + 2.0) + Vector2(cos(a) * (FHW + 4.0 + t * 26.0), sin(a) * (5.0 + t * 14.0))
		var r := 1.3 * (1.0 - t) + 0.4
		for by in range(int(p.y - r) - 1, int(p.y + r) + 2):
			for bx in range(int(p.x - r) - 1, int(p.x + r) + 2):
				var d := Vector2(bx + 0.5, by + 0.5).distance_to(p)
				if d <= r: put(bx, by, Color(1, 1, 1, 0.9) if d < r - 0.8 else Color(0.78, 0.93, 0.97, 0.85))
	for i in 12:
		var t := fposmod(h(i, 1, 11) + ph * 2.0, 1.0)
		put(int(FX - FHW + h(i, 2, 11) * FHW * 2.0 + (t - 0.5) * 4.0), int(foot - 2.0 - sin(t * PI) * 7.0), Color(1, 1, 1, 0.9 * (1.0 - t * 0.6)))

func _init() -> void:
	var out := OS.get_cmdline_user_args()[0]
	nb.seed = 7; nb.frequency = 0.02
	smooth = false; face = 24; ph = 0.0
	var before := render().duplicate()
	smooth = true; face = 40
	var frames := []
	for f in 4:
		ph = f / 4.0
		frames.append(render().duplicate())
	var pair := Image.create(W * 2 + 8, H, false, Image.FORMAT_RGBA8)
	pair.fill(Color.BLACK)
	pair.blit_rect(before, Rect2i(0, 0, W, H), Vector2i.ZERO)
	pair.blit_rect(frames[0], Rect2i(0, 0, W, H), Vector2i(W + 8, 0))
	pair.resize(pair.get_width() * 2, H * 2, Image.INTERPOLATE_NEAREST)
	pair.save_png(out + "/cliff_pair.png")
	var cw := 120; var ch := 120
	var strip := Image.create(cw * 4 + 24, ch, false, Image.FORMAT_RGBA8)
	strip.fill(Color.BLACK)
	for f in 4:
		strip.blit_rect(frames[f], Rect2i(int(FX) - 60, 70, cw, ch), Vector2i(f * (cw + 8), 0))
	strip.resize(strip.get_width() * 3, ch * 3, Image.INTERPOLATE_NEAREST)
	strip.save_png(out + "/cliff_fall_frames.png")
	quit()
