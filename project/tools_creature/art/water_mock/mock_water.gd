extends SceneTree
## Water mock-up: beach, foam, shallows with caustics, deep sea with crests.
const W := 384
const H := 216
const BAYER := [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]
const RAMP := ["c4e8d2", "9adcca", "74cec6", "52b8c2", "3c98ba", "2f7aae", "265e9c", "1e4a86", "183c70"]
const SAND := ["f2e0b0", "e8d29e", "dcc28a", "cdb078"]
const WET := ["d4bc8c", "c8ae7e"]
const ROCK := ["2e2a30", "4a4450", "6a6272", "8c8496", "aca4b4"]

var img: Image
var nb: FastNoiseLite
var nf: FastNoiseLite
var caust: FastNoiseLite
var lace: FastNoiseLite

func h(x: int, y: int, s := 0) -> float:
	var v := sin(float(x) * 127.1 + float(y) * 311.7 + float(s) * 74.7) * 43758.5453
	return v - floor(v)

## Gap (px) between nearest and 2nd nearest jittered grid point.
func gap(x: float, y: float, cw: float, ch: float, sd: int) -> float:
	var gx := int(floor(x / cw)); var gy := int(floor(y / ch))
	var b1 := 1e9; var b2 := 1e9
	for oy in range(-1, 2):
		for ox in range(-1, 2):
			var px := (gx + ox + 0.15 + h(gx + ox, gy + oy, sd) * 0.7) * cw
			var py := (gy + oy + 0.15 + h(gx + ox, gy + oy, sd + 1) * 0.7) * ch
			var d := Vector2(x - px, y - py).length()
			if d < b1: b2 = b1; b1 = d
			elif d < b2: b2 = d
	return b2 - b1

func c(hex: String) -> Color:
	return Color(hex)

func _init() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	img = Image.create(W, H, false, Image.FORMAT_RGBA8)
	nb = FastNoiseLite.new(); nb.seed = 3; nb.frequency = 0.012
	nf = FastNoiseLite.new(); nf.seed = 9; nf.frequency = 0.06
	caust = FastNoiseLite.new(); caust.seed = 4; caust.noise_type = FastNoiseLite.TYPE_CELLULAR
	caust.frequency = 0.07; caust.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB; caust.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN
	lace = FastNoiseLite.new(); lace.seed = 7; lace.noise_type = FastNoiseLite.TYPE_CELLULAR
	lace.frequency = 0.22; lace.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	var rocks := [Vector3(250, 150, 8), Vector3(262, 160, 5), Vector3(330, 40, 7)]
	var depth_idx := PackedInt32Array(); depth_idx.resize(W * H)
	for y in H:
		for x in W:
			# Shore runs diagonally; s = px out to sea.
			var shore := 70.0 + y * 0.45 + nb.get_noise_2d(0, y * 1.5) * 26.0
			var s := x - shore
			if s < 0.0:
				_sand(x, y, s)
				depth_idx[y * W + x] = -1
				continue
			var d := clampf(s / 250.0 + nb.get_noise_2d(x, y) * 0.16, 0.0, 1.0)
			var f := d * (RAMP.size() - 1) + 0.3
			var bay: float = BAYER[(y % 4) * 4 + x % 4] / 16.0
			var idx := clampi(int(floor(f + (bay - 0.5) * 0.25)), 0, RAMP.size() - 1)
			depth_idx[y * W + x] = idx
			var col := c(RAMP[idx])
			# Sand shows through the first shallows.
			if s < 30.0:
				var sandc := c(SAND[1]).lerp(c(RAMP[0]), 0.55)
				var t := clampf(s / 30.0 + nf.get_noise_2d(x, y) * 0.2, 0.0, 1.0)
				if t < 0.5: col = sandc if t < 0.25 or (bay > 0.5) else col
			# Caustic net, fading with depth.
			if d < 0.5:
				var wx := x + nf.get_noise_2d(x * 0.6, y * 0.6) * 4.0
				var wy := y * 1.2 + nf.get_noise_2d(x * 0.6 + 90, y * 0.6) * 4.0
				var e := gap(wx, wy, 15.0, 11.0, 21)
				var k := 1.0 - d / 0.5
				if e < 0.6 + 0.9 * k:
					col = col.lerp(c("f0fff8"), 0.25 + 0.45 * k)
			img.set_pixel(x, y, col)
			# Foam: solid line at the shore, lace behind it, a second thin line.
			var fs := s + nf.get_noise_2d(x * 0.5, y * 3) * 2.5
			if fs < 3.4:
				img.set_pixel(x, y, c("f8fffc"))
			elif fs < 4.6:
				img.set_pixel(x, y, c("bfeee6"))
			elif fs < 16.0:
				var le := lace.get_noise_2d(x, y * 1.4)
				var fade := 1.0 - (fs - 4.6) / 11.4
				if le < -1.0 + 0.22 * fade: img.set_pixel(x, y, c("f2fffb") if fade > 0.4 else c("dcf6f0"))
			var l2 := 17.0 + nb.get_noise_2d(x * 3, y * 3) * 4.0
			if absf(fs - l2) < 0.8 and nf.get_noise_2d(x * 0.7, y * 0.7) > -0.15:
				img.set_pixel(x, y, c("e0f8f2"))
	# Crests on deeper water: long low ripples, lit top row, dark row under.
	for gy in range(-1, H / 9 + 1):
		for gx in range(-1, W / 30 + 1):
			var ox := gx * 30 + (15 if gy % 2 else 0) + int(h(gx, gy, 1) * 16) - 8
			var oy := gy * 9 + int(h(gx, gy, 3) * 4) - 2
			if ox < 0 or oy < 0 or ox >= W or oy >= H: continue
			var di := depth_idx[oy * W + ox]
			if di < 4: continue
			if h(gx, gy, 5) > 0.2 + di * 0.08: continue
			var half := 4 + int(h(gx, gy, 6) * 6)
			var ph := h(gx, gy, 8) * 6.28
			for u in range(-half, half + 1):
				var yy := oy + int(round(sin(u * 0.45 + ph) * 1.1))
				var xx := ox + u
				if xx < 0 or xx >= W or yy < 1 or yy + 1 >= H: continue
				var here := depth_idx[yy * W + xx]
				if here < 0: continue
				var edge := absi(u) >= half - 1
				var lit := c(RAMP[maxi(here - (1 if edge else 2), 0)])
				img.set_pixel(xx, yy, lit)
				if not edge: img.set_pixel(xx, yy + 1, c(RAMP[mini(here + 1, RAMP.size() - 1)]))
	for r in rocks: _rock(r)
	img.save_png(out.replace(".png", "_1x.png"))
	img.resize(W * 3, H * 3, Image.INTERPOLATE_NEAREST)
	img.save_png(out)
	quit()

func _sand(x: int, y: int, s: float) -> void:
	var n := nb.get_noise_2d(x * 2, y * 5) + nf.get_noise_2d(x * 2, y * 2) * 0.25
	var i := 1
	if n > 0.35: i = 0
	elif n < -0.45: i = 2
	var col := c(SAND[i])
	var g := h(x, y)
	if g < 0.03: col = c(SAND[3])
	elif g > 0.985: col = c("fff4d8")
	if s > -6.0 + nf.get_noise_2d(x, y * 2) * 2.0: col = c(WET[0] if s < -2.0 else WET[1])
	img.set_pixel(x, y, col)

func _rock(r: Vector3) -> void:
	var cx := int(r.x); var cy := int(r.y); var rad := r.z
	for y in range(cy - int(rad) - 4, cy + int(rad) + 5):
		for x in range(cx - int(rad) - 4, cx + int(rad) + 5):
			if x < 0 or y < 0 or x >= W or y >= H: continue
			var dx := (x - cx) / rad
			var dy := (y - cy) / (rad * 0.8)
			var dd := sqrt(dx * dx + dy * dy) + nf.get_noise_2d(x * 3, y * 3) * 0.15
			if dd < 1.0:
				var light := -dx * 0.6 - dy * 0.8 + (1.0 - dd) * 0.5
				var i := clampi(int(2 + light * 2.2), 0, 4)
				if dd > 0.86: i = 0
				img.set_pixel(x, y, c(ROCK[i]))
			elif dd < 1.0 + 2.6 / rad and h(x, y, 9) < 0.75:
				img.set_pixel(x, y, c("f4fffc"))
