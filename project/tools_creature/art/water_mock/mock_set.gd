extends SceneTree
## Water variety mock-ups: 12 small scenes (12x8 tiles each) on one sheet.
const W := 192
const H := 128
const BAYER := [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]

const GRASS := ["3e7a3a", "4e8e42", "5ea04c", "74b45a", "8cc86a"]
const SAND := ["f2e0b0", "e8d29e", "dcc28a", "cdb078"]
const MUD := ["4a3a28", "5a4832", "6a563c", "7c6848"]
const SNOW := ["b8c8dc", "cfdcea", "e2eaf4", "f4f8fc"]
const STONE := ["2a2830", "3a3640", "4c4652", "605866", "786e7e"]
const CAVE := ["16141e", "201e2a", "2c2838", "383448", "48425a"]
const BASALT := ["1e1a22", "2a242e", "363039", "443c46", "564c56"]
const BLACKSAND := ["2e2a30", "3a3540", "48424c", "585260"]
const SANDSTONE := ["8a6440", "a47a50", "bc9262", "d2aa78", "e6c690"]
const MELT := ["7a1810", "a8241a", "d03a1a", "ec6018", "f88c20", "fcb838", "ffe07a", "fff6c8"]

const SEA := ["c4e8d2", "9adcca", "74cec6", "52b8c2", "3c98ba", "2f7aae", "265e9c", "1e4a86"]
const RIVER := ["9ad8d6", "74c4d0", "58a8c8", "468cbc", "3a74aa", "2e5e96"]
const POND := ["7cc4b0", "5eaea4", "489698", "387c88", "2c6476", "224e62"]
const SWAMP := ["6a7a3a", "56682e", "465826", "3a4820", "2e3a1a", "232c14"]
const MARSH := ["8aa478", "729066", "5e7c58", "4c6a4c"]
const CAVEW := ["3a8aa0", "2a6e88", "1e5470", "163e58", "102c42", "0a1e30"]
const ICE := ["eef8fc", "d8eef8", "c2e2f2", "a8d2ea", "8cc0e0"]
const VOLC := ["6c9a94", "568480", "446c6c", "345658", "284448", "1e3438"]
const HOT := ["bfeee6", "a2e2dc", "86d4d2", "6cc2c8", "58aebc"]
const OASIS := ["9ae2d6", "6ed2cc", "4cbcc4", "3aa0bc", "2e84aa"]

var img: Image
var nb := FastNoiseLite.new()
var nf := FastNoiseLite.new()
var sd := 0

func h(x: int, y: int, s := 0) -> float:
	var v := sin(float(x) * 127.1 + float(y) * 311.7 + float(s + sd * 13) * 74.7) * 43758.5453
	return v - floor(v)

func c(hex: String) -> Color:
	return Color(hex)

func bay(x: int, y: int) -> float:
	return BAYER[(y % 4) * 4 + x % 4] / 16.0

## [gap px, cell id]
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

## Inside distance (px) of a wobbly ellipse.
func blob(x: float, y: float, cx: float, cy: float, rx: float, ry: float, wob := 4.0) -> float:
	var l := Vector2((x - cx) / rx, (y - cy) / ry).length()
	return (1.0 - l) * minf(rx, ry) + nb.get_noise_2d(x * 3, y * 3) * wob

# ---------------------------------------------------------------- grounds
func ground(kind: String, x: int, y: int) -> Color:
	var n := nb.get_noise_2d(x * 3, y * 4) * 0.7 + nf.get_noise_2d(x * 1.5, y * 1.5) * 0.3
	var g := h(x, y)
	match kind:
		"grass":
			# soft light/shade patches, then blade tufts on a loose grid
			var big := nb.get_noise_2d(x * 0.8, y * 0.8)
			var i := 2
			if big > 0.25: i = 3
			elif big < -0.3: i = 1
			if g < 0.05: i -= 1
			var gx := int(floor(x / 7.0)); var gy := int(floor(y / 6.0))
			if h(gx, gy, 11) < 0.55:
				var ax := gx * 7 + 1 + int(h(gx, gy, 12) * 5.0)
				var ay := gy * 6 + 2 + int(h(gx, gy, 13) * 3.0)
				if y == ay and x == ax: i -= 1
				elif y == ay - 1 and (x == ax - 1 or x == ax + 1): i += 1
				elif y == ay - 2 and x == ax and h(gx, gy, 14) < 0.5: i += 1
			return c(GRASS[clampi(i, 0, 4)])
		"sand", "dune":
			var i := 1
			if n > 0.35: i = 0
			elif n < -0.45: i = 2
			var col := c(SAND[i])
			if g < 0.03: col = c(SAND[3])
			elif g > 0.985: col = c("fff4d8")
			if kind == "dune" and absf(sin((x * 0.15 + y * 0.6) + nb.get_noise_2d(x, y) * 6.0)) > 0.93: col = c(SAND[2])
			return col
		"mud":
			var i := clampi(int((n * 0.5 + 0.5) * 3.0 + 0.5), 0, 3)
			if g < 0.05: i = maxi(i - 1, 0)
			return c(MUD[i])
		"snow":
			var i := clampi(int((n * 0.5 + 0.5) * 2.0 + 2.0), 1, 3)
			if g > 0.985: i = 3
			if g < 0.02: i = 0
			return c(SNOW[i])
		"stone", "cave", "basalt", "sandstone":
			var pal: Array = {"stone": STONE, "cave": CAVE, "basalt": BASALT, "sandstone": SANDSTONE}[kind]
			var v := vor(x + nf.get_noise_2d(x, y) * 3.0, y * 1.3, 30.0, 22.0, 3)
			var i := clampi(int((n * 0.5 + 0.5) * 2.0 + 2.0), 1, 3)
			if g < 0.05: i -= 1
			if v.x < 1.1 and nf.get_noise_2d(x * 0.5, y * 0.5) > -0.3: i = 0
			elif v.x < 2.3 and vor(x + nf.get_noise_2d(x, y) * 3.0, (y + 2) * 1.3, 30.0, 22.0, 3).x < 1.1: i = 4
			return c(pal[clampi(i, 0, 4)])
		"blacksand":
			var i := clampi(int((n * 0.5 + 0.5) * 2.0 + 1.0), 0, 3)
			if g > 0.97: i = 3
			return c(BLACKSAND[i])
	return Color.MAGENTA

## Ground pixel with a dark lip right at the water's edge.
func bank(kind: String, x: int, y: int, e: float) -> Color:
	var col := ground(kind, x, y)
	if kind == "snow":
		if e > -2.0: col = col.lerp(c("9ab4d4"), 0.45)
		return col
	if e > -2.0: col = col.darkened(0.28)
	elif e > -3.0: col = col.darkened(0.12)
	return col

# ------------------------------------------------------------------ water
## e: px inside the water. opts: maxd, caust, crest, flow, rim, lip.
func water(x: int, y: int, e: float, ramp: Array, opts := {}) -> Color:
	var maxd: float = opts.get("maxd", 40.0)
	var d := clampf(e / maxd + nb.get_noise_2d(x, y) * 0.12, 0.0, 1.0)
	var f := d * (ramp.size() - 1) + 0.3
	var idx := clampi(int(floor(f + (bay(x, y) - 0.5) * 0.3)), 0, ramp.size() - 1)
	var col := c(ramp[idx])
	var caust: float = opts.get("caust", 0.0)
	if caust > 0.0:
		var k := caust * clampf(1.0 - d * 1.6, 0.0, 1.0)
		var wx := x + nf.get_noise_2d(x * 0.6, y * 0.6) * 4.0
		var wy := y * 1.2 + nf.get_noise_2d(x * 0.6 + 90, y * 0.6) * 4.0
		if k > 0.05 and vor(wx, wy, 14.0, 10.0, 21).x < 0.5 + 0.8 * k:
			col = col.lerp(c("f2fffa"), 0.2 + 0.4 * k)
	var crest: float = opts.get("crest", 0.0)
	if crest > 0.0:
		var cw := 26.0; var ch := 8.0
		var gy := int(floor(y / ch)); var shift := 13.0 if gy % 2 else 0.0
		var gx := int(floor((x + shift) / cw))
		if h(gx, gy, 5) < crest * (0.4 + d):
			var ox := gx * cw - shift + 6.0 + h(gx, gy, 1) * 14.0
			var oy := gy * ch + 2.0 + h(gx, gy, 3) * 3.0
			var half := 3.0 + h(gx, gy, 6) * 5.0
			var u := x - ox
			if absf(u) <= half:
				var yy: float = oy + round(sin(u * 0.45 + h(gx, gy, 8) * 6.28) * 1.1)
				if y == int(yy): col = c(ramp[maxi(idx - 2, 0)])
				elif y == int(yy) + 1 and absf(u) < half - 1.0: col = c(ramp[mini(idx + 1, ramp.size() - 1)])
	if opts.get("flow", false):
		var cw := 22.0; var ch := 5.0
		var gy := int(floor(y / ch)); var shift := 11.0 if gy % 2 else 0.0
		var gx := int(floor((x + shift) / cw))
		var ox := gx * cw - shift + h(gx, gy, 1) * 14.0
		var oy := gy * ch + int(h(gx, gy, 3) * 4.0)
		var len := 3.0 + h(gx, gy, 6) * 6.0
		if y == oy and x >= ox and x < ox + len and h(gx, gy, 5) < 0.7:
			col = c(ramp[maxi(idx - 2, 0)]).lerp(c("f2fffa"), 0.2)
	if opts.has("rim") and e < 1.6:
		col = c(opts.rim)
	elif opts.get("lip", true) and e < 3.0:
		col = col.darkened(0.18)   # bank shadow on the water
	return col

# ------------------------------------------------------------------ decor
func put(x: int, y: int, col: Color) -> void:
	if x >= 0 and y >= 0 and x < W and y < H: img.set_pixel(x, y, col)

func lily(cx: int, cy: int, r: int, flower := false) -> void:
	var a := h(cx, cy, 4) * 6.28
	for y in range(cy - r, cy + r + 1):
		for x in range(cx - r, cx + r + 1):
			var v := Vector2(x - cx, (y - cy) * 1.25)
			if v.length() > r + 0.3: continue
			var ang := fposmod(atan2(v.y, v.x) - a, 6.28)
			if ang < 0.55 and v.length() > 0.8: continue   # the notch
			var col := c("5aa040") if v.length() < r - 0.8 else c("3c7a30")
			if v.x < -0.5 and v.y < -0.5 and v.length() < r - 1.0: col = c("7cc058")
			put(x, y, col)
	if flower:
		put(cx, cy - 1, c("f8b8d0")); put(cx - 1, cy, c("f090b8")); put(cx + 1, cy, c("f090b8")); put(cx, cy, c("fff0a0"))

func reeds(cx: int, cy: int, n: int, cattail := true) -> void:
	for i in n:
		var x := cx + int(h(cx + i, cy, 2) * 7.0) - 3
		var tall := 5 + int(h(cx, cy + i, 3) * 6.0)
		var base := cy + int(h(i, cx, 4) * 3.0)
		for k in tall:
			var lean := int(k * (h(i, cy, 9) - 0.5) * 0.4)
			put(x + lean, base - k, c("4e8a34") if k < tall - 2 else c("72a848"))
			if k == 0: put(x + 1, base, c("2e5220"))
		if cattail and h(x, cy, 6) < 0.45:
			var lean := int(tall * (h(i, cy, 9) - 0.5) * 0.4)
			put(x + lean, base - tall, c("6a4024")); put(x + lean, base - tall - 1, c("7a4c2a")); put(x + lean, base - tall - 2, c("8a5a32"))

func rock(cx: float, cy: float, rad: float, pal: Array, foam := false) -> void:
	for y in range(int(cy - rad - 4), int(cy + rad + 5)):
		for x in range(int(cx - rad - 4), int(cx + rad + 5)):
			var dx := (x - cx) / rad
			var dy := (y - cy) / (rad * 0.8)
			var dd := sqrt(dx * dx + dy * dy) + nf.get_noise_2d(x * 3, y * 3) * 0.15
			if dd < 1.0:
				var light := -dx * 0.6 - dy * 0.8 + (1.0 - dd) * 0.5
				var i := clampi(int(2 + light * 2.2), 0, pal.size() - 1)
				if dd > 0.86: i = 0
				put(x, y, c(pal[i]))
			elif foam and dd < 1.0 + 2.4 / rad and h(x, y, 9) < 0.75:
				put(x, y, c("f4fffc"))

func star(cx: int, cy: int, col: String) -> void:
	for p in [Vector2i(0, 0), Vector2i(0, -1), Vector2i(0, -2), Vector2i(-1, 0), Vector2i(-2, -1), Vector2i(1, 0), Vector2i(2, -1), Vector2i(-1, 1), Vector2i(-2, 2), Vector2i(1, 1), Vector2i(2, 2)]:
		put(cx + p.x, cy + p.y, c(col))
	put(cx, cy, c(col).lightened(0.3))

func ring(cx: int, cy: int, r: float, col: Color) -> void:
	for y in range(int(cy - r - 1), int(cy + r + 2)):
		for x in range(int(cx - r * 1.6 - 1), int(cx + r * 1.6 + 2)):
			var l := Vector2((x - cx) / 1.6, y - cy).length()
			if absf(l - r) < 0.5: put(x, y, col)

func crystal(cx: int, cy: int, col: String) -> void:
	var cc := c(col)
	for k in 3:
		var x0 := cx - 3 + k * 3
		var tall := 4 + int(h(cx, k, 3) * 4.0)
		for t in tall:
			var wdt := 1 if t > tall - 2 else 2
			for w in wdt:
				put(x0 + w, cy - t, cc.lightened(0.35) if w == 0 else cc)
	put(cx, cy - 6, Color.WHITE)

# ----------------------------------------------------------------- scenes
func _init() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	nb.frequency = 0.02; nf.frequency = 0.07
	var scenes := ["river", "pond", "tidepool", "waterfall", "marsh", "swamp", "cave", "frozen", "oasis", "volcanic", "cooled", "hotspring"]
	var only := OS.get_cmdline_user_args().slice(1)
	var shots: Array = []
	for i in scenes.size():
		sd = i + 1; nb.seed = 10 + i; nf.seed = 40 + i
		img = Image.create(W, H, false, Image.FORMAT_RGBA8)
		call("scene_" + scenes[i])
		img.save_png(out.get_base_dir() + "/set_" + scenes[i] + ".png")
		shots.append(img)
	var gap := 4
	var sheet := Image.create(3 * W + 4 * gap, 4 * H + 5 * gap, false, Image.FORMAT_RGBA8)
	sheet.fill(c("101014"))
	for i in shots.size():
		sheet.blit_rect(shots[i], Rect2i(0, 0, W, H), Vector2i(gap + (i % 3) * (W + gap), gap + (i / 3) * (H + gap)))
	sheet.resize(sheet.get_width() * 2, sheet.get_height() * 2, Image.INTERPOLATE_NEAREST)
	sheet.save_png(out)
	quit()

func scene_river() -> void:
	for y in H:
		for x in W:
			var cy := 64.0 + sin(x * 0.03) * 18.0 + nb.get_noise_2d(x, 0) * 8.0
			var e := 20.0 - absf(y - cy) + nf.get_noise_2d(x, y) * 1.5
			if e < -4.0: img.set_pixel(x, y, ground("grass", x, y))
			elif e < 0.0: img.set_pixel(x, y, bank("sand", x, y, e) if h(x, y, 3) > 0.15 else c(STONE[3]))
			else: img.set_pixel(x, y, water(x, y, e, RIVER, {"maxd": 20.0, "flow": true, "caust": 0.5}))
	rock(96, 60, 5, STONE, true); rock(150, 74, 3, STONE, true)
	reeds(30, 40, 5); reeds(170, 98, 4)

func scene_pond() -> void:
	for y in H:
		for x in W:
			var e := blob(x, y, 96, 66, 70, 44, 5.0)
			if e < 0.0: img.set_pixel(x, y, bank("grass", x, y, e))
			else: img.set_pixel(x, y, water(x, y, e, POND, {"maxd": 34.0, "caust": 0.12}))
	for p in [[66, 58, 5, true], [78, 72, 4, false], [122, 48, 5, false], [130, 82, 4, true], [58, 84, 4, false], [140, 62, 3, false]]: lily(p[0], p[1], p[2], p[3])
	ring(102, 64, 3, c(POND[0])); ring(102, 64, 6, c(POND[1]))
	reeds(34, 58, 7); reeds(40, 74, 5); reeds(150, 36, 6); reeds(162, 92, 7)

func scene_tidepool() -> void:
	var pools := [[50, 40, 26, 16], [120, 34, 20, 12], [90, 90, 34, 18], [160, 96, 18, 12]]
	for y in H:
		for x in W:
			var e := -99.0
			for p in pools: e = maxf(e, blob(x, y, p[0], p[1], p[2], p[3], 2.5))
			if e < 0.0:
				var col := ground("sandstone", x, y)
				if e > -2.0: col = c(SANDSTONE[4])   # worn lit rim
				elif e > -3.5: col = c(SANDSTONE[3])
				img.set_pixel(x, y, col)
			else: img.set_pixel(x, y, water(x, y, e, SEA, {"maxd": 22.0, "caust": 1.0}))
	star(44, 44, "f07a3a"); star(96, 94, "e0505a"); star(166, 98, "f0a030")
	for p in [[30, 20], [140, 60], [70, 66], [178, 70]]:
		put(p[0], p[1], c("f8e8e0")); put(p[0] + 1, p[1], c("e8c8c0")); put(p[0], p[1] + 1, c("d8b0a8"))
	for p in [[112, 30], [60, 36], [100, 86]]:
		for k in 4: put(p[0] + int(cos(k * 1.57) * 1.5), p[1] + int(sin(k * 1.57) * 1.5), c("d860a0"))
		put(p[0], p[1], c("f8a0d0"))

func blend(x: int, y: int, col: Color) -> void:
	if x >= 0 and y >= 0 and x < W and y < H: img.set_pixel(x, y, img.get_pixel(x, y).blend(col))

const CLIFF := ["3a2a22", "5a4232", "7a5c44", "9a7a5a", "bca07c"]
const FT := 48
const FB := 80
const FL := 80
const FR := 112

## Fall tones 0..5: deep blue to white.
func ftone(t: float) -> Color:
	var ramp := [c(RIVER[4]), c(RIVER[3]), c(RIVER[2]), c(RIVER[1]), c(RIVER[0]), c("f4ffff")]
	var i := clampi(int(t), 0, 4)
	return ramp[i].lerp(ramp[i + 1], clampf(t - i, 0.0, 1.0)) if t - i > 0.5 else ramp[i]

## Approved concept (Dec 9) in the new water style: tile-aligned 3/4
## cliff, the fall exactly the river's width, soft bands, white toward the
## foot, see-through sides, round foam that keeps the fall's width.
## Headland cliff (approved Dec 9): the fall sits exactly under the river,
## same width, flat lip; splash and ripples centred on it.
const FALL_X := 96.0
const FALL_HW := 12.0
func cliff_top(x: float) -> float:
	var k := (x - FALL_X) / 96.0
	return 44.0 - k * k * 26.0 + nb.get_noise_2d(x * 1.5, 0) * 5.0 * clampf(absf(x - FALL_X) / 24.0 - 0.5, 0.0, 1.0)
func cliff_foot(x: float) -> float:
	var k := (x - FALL_X) / 96.0
	return cliff_top(x) + 42.0 - k * k * 14.0 + nb.get_noise_2d(x * 1.5, 50) * 4.0 * clampf(absf(x - FALL_X) / 24.0 - 0.5, 0.0, 1.0)

## Only the half of a ripple ring in front of the cliff, on the pool.
func front_ring(cx: float, cy: float, r: float, col: Color) -> void:
	for y in range(int(cy), int(cy + r + 2)):
		for x in range(int(cx - r * 1.6 - 1), int(cx + r * 1.6 + 2)):
			if x < 0 or x >= W or y >= H or y < cliff_foot(x) + 1.0: continue
			if blob(x, y, FALL_X, cliff_foot(FALL_X) + 22.0, 94, 26, 3.0) < 2.0: continue
			var l := Vector2((x - cx) / 1.6, y - cy).length()
			if absf(l - r) < 0.5: put(x, y, col)

func scene_waterfall() -> void:
	var lip := cliff_top(FALL_X)
	var base := cliff_foot(FALL_X)
	for y in H:
		for x in W:
			var top := cliff_top(x)
			var foot := cliff_foot(x)
			var fx := absf(x - FALL_X) - FALL_HW
			if y < top or (fx < 0.0 and y < lip):
				var e := FALL_HW - absf(x - FALL_X)
				if e < 0.0: img.set_pixel(x, y, bank("grass", x, y, e))
				else:
					var col := water(x, y, e, RIVER, {"maxd": 12.0, "flow": true})
					if y > lip - 8.0 and e > 2.0: col = col.lerp(c(RIVER[0]), 0.25)
					img.set_pixel(x, y, col)
			elif y < foot and fx >= 0.0:
				var r := y - top
				var bandh := 9.0
				var row := int(floor(r / bandh))
				var v := vor(x + row * 5.0, r, 13.0, bandh, 5 + row)
				var up := vor(x + row * 5.0, r - 2.0, 13.0, bandh, 5 + row)
				var col := c(STONE[2]) if v.y > 0.35 else c(STONE[1])
				if v.x < 1.0 or fposmod(r, bandh) < 1.0: col = c(STONE[0])
				elif up.x < 1.0 or fposmod(r, bandh) < 2.2: col = c(STONE[3])
				if r < 2.0: col = c(GRASS[0]) if h(x, y) > 0.3 else c(STONE[4])
				elif r < 3.0: col = c(STONE[4])
				col = col.darkened(clampf(r / 140.0, 0.0, 0.25))
				if fx < 3.0 and r > 2.0: col = col.darkened(0.25)   # wet rock by the fall
				if r < 5.0 and h(x, 3, 9) < 0.3 and r < 2.0 + h(x, 4, 9) * 4.0: col = c(GRASS[1])
				img.set_pixel(x, y, col)
			elif y < base and fx < 0.0:
				var s := nb.get_noise_2d(x * 7.0, y * 0.3)
				var col := c(RIVER[2])
				if s > 0.3: col = c(RIVER[0])
				elif s > 0.05: col = c(RIVER[1])
				elif s < -0.35: col = c(RIVER[3])
				if fx > -1.5: col = c(RIVER[4])
				var l := y - lip
				if l < 3.0 and fx < -1.0: col = c("e8fbff") if l < 2.0 else c(RIVER[0])
				if h(x, y, 2) > 0.975: col = c("f4ffff")
				img.set_pixel(x, y, col)
			else:
				var e := blob(x, y, FALL_X, base + 22.0, 94, 26, 3.0)
				var col: Color
				if e < 0.0: col = bank("grass", x, y, e)
				else: col = water(x, y, e, RIVER, {"maxd": 26.0, "caust": 0.3})
				if y < foot + 4.0: col = col.darkened(maxf(0.0, 0.3 - (y - foot) * 0.07))   # cliff shadow
				img.set_pixel(x, y, col)
	# Ripples spread from where the water lands.
	front_ring(FALL_X, base + 4.0, 16.0, c(RIVER[0])); front_ring(FALL_X, base + 4.0, 23.0, c(RIVER[1]))
	# Splash at the foot, a little spray up the sides.
	for y in range(int(base) - 8, int(base) + 16):
		for x in range(int(FALL_X) - 34, int(FALL_X) + 35):
			var l := Vector2((x - FALL_X) / 28.0, (y - base - 3.0) / 9.0).length() + nb.get_noise_2d(x * 4, y * 4) * 0.3
			if l < 1.0:
				var v := vor(x, y * 1.3, 6.0, 5.0, 41)
				put(x, y, c("f6ffff") if v.x > 1.0 else c("c4eef4"))
			elif l < 1.3 and h(x, y, 6) < 0.3: put(x, y, c("e4f8fa"))
	for t in 26:
		put(int(FALL_X - FALL_HW) + 1 + int(h(t, 1, 4) * 4.0) - 2, int(base) - int(h(t, 2, 4) * 26.0), c("e8fbff"))
		put(int(FALL_X + FALL_HW) - 2 + int(h(t, 3, 4) * 4.0) - 2, int(base) - int(h(t, 4, 4) * 26.0), c("e8fbff"))
	reeds(28, 106, 6); reeds(168, 108, 5)

func _fall_foam(a: Vector2, b: Vector2, n: Vector2, depth: float) -> void:
	var length := a.distance_to(b)
	var along := (b - a) / maxf(length, 1.0)
	var clumps: Array = []
	var count := int(length / 7.0) + 1
	for i in count:
		var u := (float(i) + 0.5) / float(count)
		var wob := sin(float(i) * 1.7)
		var r := 4.6 + 0.9 * wob
		var p := a + along * clampf(length * u, r - 1.0, length - r + 1.0) + n * (1.5 + wob)
		clumps.append([p, r])
	for i in int(length * depth / 40.0):
		var u := 0.1 + 0.8 * h(i, 1, 4)
		var life := h(i, 2, 4)
		var p := a + (b - a) * u + n * (5.0 + life * depth) + along * sin(float(i)) * 2.0
		clumps.append([p, maxf(1.0, 2.8 * (1.0 - life * 0.8))])
	for clump in clumps:
		var p: Vector2 = clump[0]
		var r: float = clump[1]
		for y in range(int(p.y - r) - 1, int(p.y + r) + 2):
			for x in range(int(p.x - r) - 1, int(p.x + r) + 2):
				var d := Vector2(x + 0.5, y + 0.5).distance_to(p)
				if d > r: continue
				if d > r - 1.0: blend(x, y, Color(0.80, 0.93, 0.98, 0.85))
				else: blend(x, y, Color(1, 1, 1, 0.97))
		if r > 2.0: put(int(p.x - r * 0.35), int(p.y - r * 0.35), Color(1, 1, 1, 1))

func scene_marsh() -> void:
	for y in H:
		for x in W:
			var n := nb.get_noise_2d(x * 0.7, y * 0.9) + nf.get_noise_2d(x * 0.4, y * 0.4) * 0.25
			var e := (n + 0.08) * 40.0
			if e < 0.0:
				var muddy := nf.get_noise_2d(x * 0.5 + 70, y * 0.5) > 0.1 or e > -3.0
				img.set_pixel(x, y, bank("mud" if muddy else "grass", x, y, e))
			else: img.set_pixel(x, y, water(x, y, e, MARSH, {"maxd": 14.0}))
	for i in 22:
		reeds(int(h(i, 1, 2) * W), int(h(i, 2, 2) * H), 5 + int(h(i, 3) * 5))
	for i in 5: lily(int(h(i, 5, 3) * W), int(h(i, 6, 3) * H), 3)

func scene_swamp() -> void:
	for y in H:
		for x in W:
			var e := blob(x, y, 100, 70, 88, 48, 9.0)
			if e < 0.0:
				# mud shelf by the water, grass beyond, a wavy line between
				var shelf := -6.0 + nb.get_noise_2d(x * 0.7, y * 0.7) * 5.0
				var col := bank("mud" if e > shelf else "grass", x, y, e)
				if e <= shelf and e > shelf - 1.5: col = c(GRASS[1])
				img.set_pixel(x, y, col)
			else:
				var col := water(x, y, e, SWAMP, {"maxd": 40.0})
				var a := nf.get_noise_2d(x * 0.45, y * 0.45) + nb.get_noise_2d(x * 2, y * 2) * 0.1
				if a > 0.42: col = c("88a83e") if a > 0.52 else c("6e8c32")   # algae mats
				elif a > 0.36: col = c("587228")
				img.set_pixel(x, y, col)
	for p in [[60, 60], [140, 84], [110, 40], [80, 96], [150, 56]]: lily(p[0], p[1], 4, h(p[0], p[1]) > 0.5)
	# roots reaching in from the bank
	for k in 5:
		var a := 0.4 + k * 0.35
		for t in 16:
			var col := c("3e3024") if t % 3 else c("54422e")
			put(18 + int(cos(a) * t), 24 + int(sin(a) * t * 0.7), col)
			put(19 + int(cos(a) * t), 24 + int(sin(a) * t * 0.7), c("2a2018"))
	reeds(172, 32, 6, false); reeds(176, 110, 7); reeds(30, 104, 6)

func scene_cave() -> void:
	for y in H:
		for x in W:
			var e := blob(x, y, 100, 72, 72, 38, 6.0)
			if e < 0.0: img.set_pixel(x, y, bank("cave", x, y, e))
			else:
				var col := water(x, y, e, CAVEW, {"maxd": 30.0, "rim": "5ae0d0"})
				if e >= 1.6 and e < 3.0: col = c(CAVEW[0]).lerp(c("5ae0d0"), 0.4)
				img.set_pixel(x, y, col)
	for p in [[40, 50, "7ae8f8"], [160, 46, "c890f8"], [150, 110, "7ae8f8"]]:
		crystal(p[0], p[1], p[2])
		# reflection glow on the water below
		for y in range(p[1] + 4, p[1] + 14):
			for x in range(p[0] - 4, p[0] + 5):
				if x >= 0 and y >= 0 and x < W and y < H and blob(x, y, 100, 72, 72, 38, 6.0) > 3.0 and h(x, y, 8) < 0.35:
					img.set_pixel(x, y, img.get_pixel(x, y).lerp(c(p[2]), 0.35))
	# glow mushrooms
	for p in [[24, 96], [176, 80]]:
		put(p[0], p[1], c("f0f8ff")); put(p[0] - 1, p[1] - 1, c("f8a8e0")); put(p[0], p[1] - 1, c("f8c8f0")); put(p[0] + 1, p[1] - 1, c("f8a8e0"))

func scene_frozen() -> void:
	for y in H:
		for x in W:
			var e := blob(x, y, 96, 64, 78, 46, 6.0)
			if e < 0.0: img.set_pixel(x, y, bank("snow", x, y, e))
			else:
				var hole := blob(x, y, 130, 74, 16, 10, 3.0)
				var col: Color
				if hole > 0.0:
					col = water(x, y, hole + 6.0, SEA.slice(4), {"maxd": 14.0, "lip": false})
				elif hole > -2.0:
					col = c("f8fcff")   # broken ice rim
				else:
					var d := clampf(e / 40.0 + nb.get_noise_2d(x, y) * 0.2, 0.0, 1.0)
					col = c(ICE[clampi(int(d * 4.0 + (bay(x, y) - 0.5) * 0.4), 0, 4)])
					var v := vor(x + nf.get_noise_2d(x, y) * 4.0, y, 34.0, 24.0, 9)
					if v.x < 0.8 and v.y > 0.3: col = c("ffffff")
					elif v.x < 1.6 and v.y > 0.3: col = col.darkened(0.08)
					if h(x, y, 3) > 0.993: col = c("ffffff")
				img.set_pixel(x, y, col)

func scene_oasis() -> void:
	for y in H:
		for x in W:
			var e := blob(x, y, 100, 66, 56, 32, 4.0)
			if e < -12.0: img.set_pixel(x, y, ground("dune", x, y))
			elif e < -4.0 and nb.get_noise_2d(x * 3, y * 3) > -0.2: img.set_pixel(x, y, ground("grass", x, y))
			elif e < 0.0: img.set_pixel(x, y, bank("sand", x, y, e))
			else: img.set_pixel(x, y, water(x, y, e, OASIS, {"maxd": 28.0, "caust": 0.9}))
	reeds(54, 50, 5, false); reeds(150, 84, 5, false)

func scene_volcanic() -> void:
	for y in H:
		for x in W:
			var e := blob(x, y, 96, 70, 84, 46, 6.0)
			if e < 0.0:
				var col := bank("blacksand" if e > -14.0 else "basalt", x, y, e)
				if e < -2.0 and nf.get_noise_2d(x * 2, y * 2) > 0.55: col = c("c8b048") if h(x, y) > 0.4 else c("a89030")   # sulfur crust
				img.set_pixel(x, y, col)
			else: img.set_pixel(x, y, water(x, y, e, VOLC, {"maxd": 40.0, "crest": 0.3}))
	for p in [[80, 60, 3.0], [120, 84, 2.0], [60, 88, 2.0]]:
		ring(p[0], p[1], p[2], c(VOLC[0])); put(p[0], p[1], c("d8e8e0"))
	rock(150, 50, 6, BASALT)

func scene_cooled() -> void:
	for y in H:
		for x in W:
			# ropey pahoehoe: broad lobes with curved rope bands
			var wx := x * 0.8 + nb.get_noise_2d(x, y) * 12.0
			var wy := y + nb.get_noise_2d(x + 100, y) * 12.0
			var n := nb.get_noise_2d(wx, wy)
			var band := fposmod(n * 3.2, 1.0)
			var col := c(BASALT[2])
			if band < 0.1: col = c(BASALT[0])
			elif band < 0.22: col = c(BASALT[4])
			elif band < 0.4: col = c(BASALT[3])
			elif band > 0.8: col = c(BASALT[1])
			if h(x, y) < 0.03: col = c(BASALT[1])
			if nf.get_noise_2d(x * 0.4, y * 0.4) > 0.5: col = col.lerp(c("8a8288"), 0.45)   # ash
			var v := vor(x, y * 1.2, 44.0, 32.0, 7)
			var hot := nb.get_noise_2d(x * 2, y * 2) > 0.2
			if v.x < 1.0 and hot: col = c(MELT[1] if v.x > 0.5 else MELT[3])
			elif v.x < 2.2 and hot: col = col.lerp(c(MELT[0]), 0.45)
			elif v.x < 1.0: col = c(BASALT[0])
			img.set_pixel(x, y, col)
	for p in [[60, 40], [140, 90], [110, 30]]:
		put(p[0], p[1], c(MELT[5])); put(p[0] + 1, p[1], c(MELT[3])); put(p[0], p[1] + 1, c(MELT[2]))

func scene_hotspring() -> void:
	for y in H:
		for x in W:
			var e := blob(x, y, 96, 66, 60, 34, 3.0)
			if e < -9.0: img.set_pixel(x, y, ground("snow", x, y))
			elif e < 0.0:
				# ring of rounded stones
				var v := vor(x, y, 10.0, 8.0, 33)
				var col := c("8a8090") if v.x > 2.6 else (c("a89cac") if vor(x, y - 1, 10.0, 8.0, 33).x < v.x else c("6a6270"))
				if v.x < 1.0: col = c("3a3440")
				img.set_pixel(x, y, col)
			else: img.set_pixel(x, y, water(x, y, e, HOT, {"maxd": 26.0, "caust": 0.4}))
	for p in [[80, 60, 3.0], [110, 72, 4.0], [96, 54, 2.0]]: ring(p[0], p[1], p[2], c(HOT[0]))
	# steam wisps
	for p in [[84, 50], [112, 60]]:
		for t in 14:
			var x: int = p[0] + int(sin(t * 0.5) * 2.0)
			var y: int = p[1] - t
			img.set_pixel(x, y, img.get_pixel(x, y).lerp(Color.WHITE, 0.45 - t * 0.025))
