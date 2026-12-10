extends SceneTree
## Lava mock-up: basalt ground with glowing cracks, a winding river into a
## pool, dark rim stones, swirling melt, drifting crust plates, bubbles.
const W := 384
const H := 216
const GROUND := ["1e1a22", "2a242e", "363039", "443c46", "564c56"]
const MELT := ["7a1810", "a8241a", "d03a1a", "ec6018", "f88c20", "fcb838", "ffe07a", "fff6c8"]
const STONE := ["18141a", "2a2228", "3e343a", "54484e"]

var img: Image
var nb: FastNoiseLite
var nf: FastNoiseLite

func h(x: int, y: int, s := 0) -> float:
	var v := sin(float(x) * 127.1 + float(y) * 311.7 + float(s) * 74.7) * 43758.5453
	return v - floor(v)

func c(hex: String) -> Color:
	return Color(hex)

## [gap px, cell id] for jittered grid points.
func vor(x: float, y: float, cw: float, ch: float, sd: int) -> Vector2:
	var gx := int(floor(x / cw)); var gy := int(floor(y / ch))
	var b1 := 1e9; var b2 := 1e9; var id := 0.0
	for oy in range(-1, 2):
		for ox in range(-1, 2):
			var px := (gx + ox + 0.15 + h(gx + ox, gy + oy, sd) * 0.7) * cw
			var py := (gy + oy + 0.15 + h(gx + ox, gy + oy, sd + 1) * 0.7) * ch
			var d := Vector2(x - px, y - py).length()
			if d < b1: b2 = b1; b1 = d; id = h(gx + ox, gy + oy, sd + 2)
			elif d < b2: b2 = d
	return Vector2(b2 - b1, id)

## Inside distance (px) of the lava: river + pool, ragged edge.
func inside(x: float, y: float) -> float:
	var cy := 150.0 + sin(x * 0.022) * 26.0 + nb.get_noise_2d(x, 0) * 14.0
	var hw := 17.0 + nb.get_noise_2d(x * 2, 40) * 5.0
	var river := hw - absf(y - cy)
	river -= maxf(0.0, x - 255.0) * 0.9   # river ends in the pool
	var pool := 50.0 - Vector2((x - 296) * 0.85, (y - 92) * 1.15).length()
	var e := maxf(river, pool)
	return e + nf.get_noise_2d(x, y) * 1.6

func _init() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	img = Image.create(W, H, false, Image.FORMAT_RGBA8)
	nb = FastNoiseLite.new(); nb.seed = 5; nb.frequency = 0.012
	nf = FastNoiseLite.new(); nf.seed = 11; nf.frequency = 0.07
	var bubbles := [Vector3(292, 84, 3), Vector3(310, 104, 2), Vector3(276, 98, 2), Vector3(120, 152, 2), Vector3(60, 150, 2)]
	for y in H:
		for x in W:
			var e := inside(x, y)
			if e < -5.0:
				_ground(x, y, e)
			elif e < 3.0:
				_rim(x, y, e)
			else:
				_melt(x, y, e)
	for b in bubbles:
		if inside(b.x, b.y) > 6.0: _bubble(b)
	img.save_png(out.replace(".png", "_1x.png"))
	img.resize(W * 3, H * 3, Image.INTERPOLATE_NEAREST)
	img.save_png(out)
	quit()

func _ground(x: int, y: int, e: float) -> void:
	# Rough basalt: soft tonal noise, a few big slab seams with lit lips.
	var n := nb.get_noise_2d(x * 3, y * 4) * 0.7 + nf.get_noise_2d(x * 1.5, y * 1.5) * 0.3
	var i := clampi(int((n * 0.5 + 0.5) * 4.0 + 0.6), 1, 3)
	var col := c(GROUND[i])
	var g := h(x, y)
	if g < 0.05: col = c(GROUND[i - 1])
	elif g > 0.97: col = c(GROUND[i + 1])
	var v := vor(x + nf.get_noise_2d(x, y) * 4.0, y * 1.3, 44.0, 32.0, 3)
	var seam := v.x < 1.2 and nf.get_noise_2d(x * 0.4, y * 0.4) > -0.25
	if seam:
		col = c(GROUND[0])
	elif v.x < 2.4 and vor(x + nf.get_noise_2d(x, y) * 4.0, (y + 2) * 1.3, 44.0, 32.0, 3).x < 1.2:
		col = c(GROUND[4])   # lit lip above a seam
	# Heat: seams near the lava glow; a warm cast at the edge.
	var near := clampf(1.0 - (-e - 6.0) / 26.0, 0.0, 1.0)
	if seam and near > 0.0 and nb.get_noise_2d(x * 2, y * 2) > 0.3 - near:
		col = c(MELT[3] if near > 0.6 and v.x < 0.6 else MELT[1])
	if e > -12.0: col = col.lerp(c(MELT[1]), 0.35 * clampf(1.0 - (-e - 6.0) / 6.0, 0.0, 1.0))
	img.set_pixel(x, y, col)

func _rim(x: int, y: int, e: float) -> void:
	# A crusted lip: dark rounded stones, red-hot gaps, bright inner line.
	if e > 1.5:
		img.set_pixel(x, y, c(MELT[5]))
		return
	var v := vor(x, y, 11.0, 8.0, 17)
	if v.x < 1.0:
		img.set_pixel(x, y, c(MELT[2] if e > -2.0 else MELT[1]))
		return
	var up := vor(x, y - 1, 11.0, 8.0, 17).x
	var col := c(STONE[1])
	if up < 1.0 or v.x > 3.0: col = c(STONE[2])
	if up < 1.0 and v.x > 1.5: col = c(STONE[3])
	if v.x < 1.6 and e > -1.0: col = col.lerp(c(MELT[2]), 0.5)
	img.set_pixel(x, y, col)

func _melt(x: int, y: int, e: float) -> void:
	# Smooth melt that follows the flow; hotter deep inside, red at edges.
	var wx := x * 0.35 + nb.get_noise_2d(x, y) * 16.0
	var wy := y * 1.1 + nb.get_noise_2d(x + 100, y) * 16.0
	var n := nb.get_noise_2d(wx, wy)
	var heat := clampf((e - 1.5) / 18.0, 0.0, 1.0) * 0.6 + (n * 0.5 + 0.5) * 0.4
	var i := clampi(int(heat * 5.0) + 1, 2, 5)
	var col := c(MELT[i])
	# Flowing veins: two contour lines of the flow field.
	if absf(n - 0.2) < 0.022 or absf(n + 0.15) < 0.018: col = c(MELT[mini(i + 2, 6)])
	# Few big cooling plates with glowing seams and a red skin around them.
	var v := vor(x * 0.9, y, 26.0, 18.0, 31)
	var plate := v.y > 0.6 and e > 20.0
	if plate:
		var dd := vor(x * 0.9, y, 26.0, 18.0, 31)
		var edge := dd.x
		if edge < 1.2: col = c(MELT[5])
		elif edge < 3.0: col = c(MELT[1])
		else:
			var lit := vor(x * 0.9, y - 2, 26.0, 18.0, 31).x < 3.0
			col = c(STONE[3] if lit else STONE[2])
			if h(x, y, 4) < 0.06: col = c(STONE[1])
	img.set_pixel(x, y, col)

func _bubble(b: Vector3) -> void:
	var r := b.z
	for y in range(int(b.y - r - 1), int(b.y + r + 2)):
		for x in range(int(b.x - r - 1), int(b.x + r + 2)):
			var d := Vector2(x - b.x, y - b.y).length()
			if d <= r - 0.6: img.set_pixel(x, y, c(MELT[6]))
			elif d <= r + 0.5: img.set_pixel(x, y, c(MELT[3]))
	img.set_pixel(int(b.x - r * 0.4), int(b.y - r * 0.4), c(MELT[7]))
