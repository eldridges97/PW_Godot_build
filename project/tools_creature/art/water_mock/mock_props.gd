extends SceneTree
## Mock-up (Dec 10): 3/4 view bridges, signpost and a cottage on painted
## ground, for approval before they go in the game.
##   Godot --headless --path . -s res://tools_creature/art/water_mock/mock_props.gd -- OUT.png
const W := 224
const H := 128
const GRASS := ["2f6b35", "3f8640", "52a04a", "68b654", "86cc66", "aee084"]
const DEEP := ["c4e8d2", "9adcca", "74cec6", "52b8c2", "3c98ba", "2f7aae", "265e9c"]
const WOOD := ["3a2214", "5a3620", "7a4c2c", "9a663a", "bc8650", "dcae74", "f0d29a"]
const ROOF := ["4a1c1c", "6e2a26", "94402e", "b85a3a", "d47c4e", "eca06a"]
const WALL := ["8a7a64", "b0a084", "cfc2a2", "e6dcc0", "f6f0dc"]
const STONE := ["4a4a52", "62626c", "7e7e88", "9c9ca4", "bcbcc2"]
var img: Image

func _init() -> void:
	var out := OS.get_cmdline_user_args()[0]
	img = Image.create(W, H, false, Image.FORMAT_RGBA8)
	_ground()
	_bridge_ns(40, 0, 128)
	_bridge_ew(92, 160, 60)
	_sign(26, 96)
	_cottage(150, 18)
	img.resize(W * 4, H * 4, Image.INTERPOLATE_NEAREST)
	img.save_png(out)
	quit()

func _h(x: int, y: int) -> float:
	return float(posmod((x * 73856093) ^ (y * 19349663), 1000)) / 1000.0

func _n(x: float, y: float, s: float) -> float:
	var xi := floori(x / s)
	var yi := floori(y / s)
	var tx := x / s - xi
	var ty := y / s - yi
	tx = tx * tx * (3 - 2 * tx); ty = ty * ty * (3 - 2 * ty)
	return lerpf(lerpf(_h(xi, yi), _h(xi + 1, yi), tx), lerpf(_h(xi, yi + 1), _h(xi + 1, yi + 1), tx), ty)

## A river down x 28..62 and a pond across the bottom right.
func _water_dist(x: int, y: int) -> float:
	var cx := 45.0 + 5.0 * sin(y * 0.07)
	var d := 17.0 - absf(x - cx)
	var p := 18.0 - Vector2(x - 160.0, (y - 92.0) * 1.4).length() * 0.5
	var lane := 10.0 - absf(y - 92.0 - 3.0 * sin(x * 0.08))
	if x > 60 and x < 140: p = maxf(p, lane)
	return maxf(d, p) + (_n(x, y, 7) - 0.5) * 3.0

func _ground() -> void:
	for y in H:
		for x in W:
			var d := _water_dist(x, y)
			var c: Color
			if d > 0.0:
				var k := clampi(int(1 + d / 3.5), 1, 6)
				c = Color(DEEP[k])
				if d < 1.2: c = Color(DEEP[0])
				elif posmod(int(y * 0.8 + 4 * sin(x * 0.15)), 9) == 0 and _h(x, y) > 0.4: c = c.lightened(0.12)
			elif d > -2.0:
				c = Color("d8c48a") if d > -1.0 else Color("b8a46c")
			else:
				var n := _n(x, y, 9)
				c = Color(GRASS[2 if n < 0.45 else 3])
				if _h(x, y) > 0.93: c = Color(GRASS[4])
				if _h(x + 7, y) > 0.96: c = Color(GRASS[1])
			img.set_pixel(x, y, c)

func _px(x: int, y: int, c: Color) -> void:
	if x < 0 or y < 0 or x >= W or y >= H: return
	if c.a < 1.0: c = img.get_pixel(x, y).blend(c)
	img.set_pixel(x, y, c)

func _rect(x: int, y: int, w: int, h: int, c: Color) -> void:
	for j in h:
		for i in w: _px(x + i, y + j, c)

## North-south bridge: cross planks, side beams, posts with a rail.
func _bridge_ns(x0: int, y0: int, len: int) -> void:
	var w := 18
	# Shadow on the water to the right.
	for y in range(y0 + 3, y0 + len):
		for x in range(x0 + w, x0 + w + 4):
			if _water_dist(x, y) > 0.0: _px(x, y, Color(0, 0.05, 0.15, 0.28 - (x - x0 - w) * 0.06))
	for y in range(y0, y0 + len):
		var plank := posmod(y, 4)
		var row := y / 4
		for i in w:
			var x := x0 + i
			var c := Color(WOOD[4] if posmod(row, 3) != 1 else WOOD[3])
			if plank == 3: c = Color(WOOD[1])
			elif plank == 0: c = c.lightened(0.1)
			if i == 0 or i == w - 1: c = Color(WOOD[2])   # side beams
			if i == 1 or i == w - 2: c = Color(WOOD[3]) if plank != 3 else Color(WOOD[1])
			if (i == 3 or i == w - 4) and plank == 1: c = Color(WOOD[1])   # nails
			if _h(x, row) > 0.9 and plank == 1: c = c.darkened(0.15)
			_px(x, y, c)
	# Posts and rails (3/4: they stand up, so they rise above their foot).
	for side in [x0, x0 + w - 2]:
		for py in range(y0 + 6, y0 + len, 16):
			_rect(side, py - 6, 2, 7, Color(WOOD[2]))
			_px(side, py - 6, Color(WOOD[5]))
			_px(side + 1, py, Color(WOOD[0]))
		for y in range(y0, y0 + len):
			_px(side, y - 4, Color(WOOD[5]) if posmod(y, 16) != 6 else Color(WOOD[2]))
			_px(side + 1, y - 4, Color(WOOD[3]))

## East-west bridge: long planks, a lit rail behind, a beam face in front
## and pilings into the water with ripples.
func _bridge_ew(y0: int, x0: int, len: int) -> void:
	var deck := 12
	# Pilings and their ripples first (under the deck face).
	for px in range(x0 + 4, x0 + len, 14):
		_rect(px, y0 + deck + 3, 3, 5, Color(WOOD[1]))
		_px(px, y0 + deck + 3, Color(WOOD[3]))
		for k in [-2, -1, 3, 4]: _px(px + k, y0 + deck + 8, Color(DEEP[0], 0.8))
	# Shadow below.
	for x in range(x0, x0 + len):
		for k in 3: _px(x, y0 + deck + 3 + k, Color(0, 0.05, 0.15, 0.3 - k * 0.09))
	for x in range(x0, x0 + len):
		var plank := posmod(x, 4)
		for j in deck:
			var c := Color(WOOD[4] if posmod(x / 4, 3) != 1 else WOOD[3])
			if plank == 3: c = Color(WOOD[1])
			elif j < 2: c = c.lightened(0.1)
			if (j == 2 or j == deck - 3) and plank == 1: c = Color(WOOD[1])
			_px(x, y0 + j, c)
		# Front beam face (3/4: we see its side).
		_px(x, y0 + deck, Color(WOOD[3]))
		_px(x, y0 + deck + 1, Color(WOOD[2]))
		_px(x, y0 + deck + 2, Color(WOOD[1]))
	# Back rail with posts, front rail low.
	for x in range(x0, x0 + len):
		_px(x, y0 - 4, Color(WOOD[5]))
		_px(x, y0 - 3, Color(WOOD[2]))
		_px(x, y0 + deck - 3, Color(WOOD[5]))
		_px(x, y0 + deck - 2, Color(WOOD[2]))
	for px in range(x0 + 1, x0 + len, 14):
		_rect(px, y0 - 5, 2, 6, Color(WOOD[2])); _px(px, y0 - 5, Color(WOOD[6]))
		_rect(px, y0 + deck - 4, 2, 5, Color(WOOD[2])); _px(px, y0 + deck - 4, Color(WOOD[6]))

func _sign(x: int, y: int) -> void:
	# Shadow, post, board with a lit top edge and carved lines.
	for i in range(-6, 7):
		for j in range(-1, 2):
			if i * i / 36.0 + j * j / 2.0 <= 1.0: _px(x + i + 2, y + 1 + j, Color(0, 0.08, 0, 0.3))
	_rect(x - 1, y - 6, 2, 7, Color(WOOD[2]))
	_px(x, y - 6, Color(WOOD[1]))
	_rect(x - 7, y - 14, 14, 9, Color(WOOD[1]))
	_rect(x - 6, y - 13, 12, 7, Color(WOOD[4]))
	_rect(x - 6, y - 13, 12, 1, Color(WOOD[5]))
	_rect(x - 7, y - 15, 14, 1, Color(WOOD[5]))
	for i in range(-4, 4):
		if _h(i, 3) > 0.2: _px(x + i, y - 11, Color(WOOD[1]))
		if i < 2 and _h(i, 5) > 0.25: _px(x + i, y - 9, Color(WOOD[1]))

func _cottage(x0: int, y0: int) -> void:
	var w := 40
	var roof_h := 20
	var wall_h := 16
	var by := y0 + roof_h + wall_h
	# Shadow to the lower right.
	for y in range(y0 + 8, by + 3):
		for x in range(x0 + w, x0 + w + 4): _px(x, y, Color(0, 0.08, 0, 0.3))
	for x in range(x0 + 2, x0 + w + 4): _px(x, by, Color(0, 0.08, 0, 0.3)); _px(x, by + 1, Color(0, 0.08, 0, 0.18))
	# Stone footing and plaster wall with timber frame.
	for y in range(y0 + roof_h, by):
		for x in range(x0, x0 + w):
			var c := Color(WALL[3])
			if y >= by - 3:
				c = Color(STONE[2 if posmod(x + (y % 2) * 2, 5) else 1])
				if y == by - 3: c = Color(STONE[3])
			elif x == x0 or x == x0 + w - 1 or x == x0 + 13 or x == x0 + 26 or y == y0 + roof_h + 6:
				c = Color(WOOD[2])
			elif _h(x, y) > 0.92: c = Color(WALL[2])
			_px(x, y, c)
	# Door with a step, two windows with sills.
	_rect(x0 + 16, by - 11, 8, 11, Color(WOOD[1]))
	_rect(x0 + 17, by - 10, 6, 10, Color(WOOD[3]))
	_px(x0 + 21, by - 5, Color(WOOD[6]))
	_rect(x0 + 15, by, 10, 1, Color(STONE[3]))
	for wx in [x0 + 4, x0 + 30]:
		_rect(wx, by - 12, 6, 6, Color(WOOD[1]))
		_rect(wx + 1, by - 11, 4, 4, Color("5a8ab0"))
		_px(wx + 1, by - 11, Color("bfe4f4")); _px(wx + 2, by - 11, Color("bfe4f4"))
		_rect(wx, by - 6, 6, 1, Color(WOOD[4]))
	# Roof: overhanging tiles in rows, lit ridge, dark eave edge in front.
	for y in range(y0, y0 + roof_h + 2):
		var over := 3
		for x in range(x0 - over, x0 + w + over):
			var row := (y - y0) / 3
			var c := Color(ROOF[3 if posmod(row, 2) == 0 else 2])
			if posmod(y - y0, 3) == 2: c = Color(ROOF[1])
			elif posmod(x + row * 3, 6) == 0: c = Color(ROOF[1])
			if y - y0 < 2: c = Color(ROOF[5] if y == y0 else ROOF[4])
			if y >= y0 + roof_h: c = Color(ROOF[0])
			if x == x0 - over or x == x0 + w + over - 1: c = Color(ROOF[0])
			_px(x, y, c)
	# Chimney.
	_rect(x0 + 28, y0 - 6, 6, 9, Color(STONE[2]))
	_rect(x0 + 28, y0 - 6, 6, 1, Color(STONE[4]))
	_rect(x0 + 33, y0 - 5, 1, 8, Color(STONE[1]))
