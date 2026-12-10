extends SceneTree
## Mock-up (Dec 10): the Gemini water plants (cut by import_ai_sheet.gd)
## placed by habitat: reef, river/pond, swamp/mangrove.
##   Godot --headless --path . -s res://tools_creature/art/water_mock/mock_plants.gd -- PIECES_DIR OUT.png
const PW := 112
const H := 96
const DEEP := ["c4e8d2", "9adcca", "74cec6", "52b8c2", "3c98ba", "2f7aae", "265e9c"]
const RIVER := ["9ad8d6", "74c4d0", "58a8c8", "468cbc", "3a74aa", "2e5e96"]
const SWAMP := ["6a7a4a", "56683e", "465834", "38482c", "2c3a24"]
const GRASS := ["2f6b35", "3f8640", "52a04a", "68b654", "86cc66", "aee084"]
const MUD := ["4a3a26", "5e4a30", "74603e", "8a7650"]
var img: Image
var dir: String

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	dir = a[0]
	img = Image.create(PW * 3 + 4, H, false, Image.FORMAT_RGBA8)
	img.fill(Color("202020"))
	_panel(0, "reef")
	_panel(PW + 2, "pond")
	_panel(PW * 2 + 4, "swamp")
	var r := _rng()
	# Reef: corals poke out, kelp and seagrass sit under the surface.
	var reef := [["coral_pink", 0], ["coral_orange", 0], ["coral_purple", 0], ["brain1", 0], ["brain2", 0], ["fan_red", 0],
		["fan_purple", 0], ["fan_orange", 0], ["tube_yellow", 0], ["tube_purple", 0], ["barrel", 0], ["anem_pink", 0],
		["anem_green", 0], ["anem_purple", 0], ["anem_orange", 0], ["glow_blue", 0], ["glow_yellow", 0], ["rockcoral1", 0],
		["rockcoral2", 0], ["kelp1", 1], ["kelp2", 1], ["kelp3", 1], ["kelp4", 1], ["seagrass1", 1], ["seagrass2", 1], ["seagrass3", 1], ["seagrass4", 1]]
	var i := 0
	for y in range(10, H - 14, 17):
		for x in range(6, PW - 16, 19):
			var p: Array = reef[i % reef.size()]
			_put(x + (y / 17 % 2) * 8, y, p[0], p[1])
			i += 1
	# Pond / river: lilies and duckweed float, reeds and cattails at the banks.
	var o := PW + 2
	for p in [["lily1", 30, 30], ["lily_pink", 48, 22], ["lily2", 62, 40], ["lily_white", 40, 52], ["lily_yellow", 70, 60],
			["hyacinth", 56, 70], ["hyacinth2", 82, 46], ["duckweed", 26, 64], ["duckweed2", 80, 26]]:
		_put(o + p[1], p[2], p[0], 2)
	for p in [["cattail1", 4, 8], ["cattail2", 92, 14], ["reed1", 6, 40], ["reed2", 94, 58], ["cattail3", 10, 76], ["reed3", 88, 78],
			["seagrass4", 36, 82]]:
		_put(o + p[1], p[2], p[0], 0)
	# Swamp / mangrove: root clumps standing in murky water, logs, moss.
	o = PW * 2 + 4
	for p in [["mroot1", 6, 8], ["mroot2", 40, 14], ["mroot3", 76, 6], ["mroot4", 14, 44], ["mroot5", 58, 40],
			["mroot6", 84, 52], ["log1", 30, 70], ["log2", 76, 76], ["moss1", 10, 74], ["moss2", 56, 66],
			["duckweed2", 40, 32], ["cattail1", 96, 30], ["lily1", 4, 30], ["reed2", 50, 82]]:
		_put(o + p[1], p[2], p[0], 3 if str(p[0]).begins_with("mroot") or str(p[0]).begins_with("log") else 0)
	img.resize(img.get_width() * 3, H * 3, Image.INTERPOLATE_NEAREST)
	img.save_png(a[1])
	quit()

func _rng() -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new(); r.seed = 7; return r

func _h(x: int, y: int) -> float:
	return float(posmod((x * 73856093) ^ (y * 19349663), 1000)) / 1000.0

func _n(x: float, y: float, s: float) -> float:
	var xi := floori(x / s); var yi := floori(y / s)
	var tx := x / s - xi; var ty := y / s - yi
	tx = tx * tx * (3 - 2 * tx); ty = ty * ty * (3 - 2 * ty)
	return lerpf(lerpf(_h(xi, yi), _h(xi + 1, yi), tx), lerpf(_h(xi, yi + 1), _h(xi + 1, yi + 1), tx), ty)

func _panel(ox: int, kind: String) -> void:
	for y in H:
		for x in PW:
			var c: Color
			var n := _n(x + ox, y, 10)
			match kind:
				"reef":
					c = Color(DEEP[clampi(2 + int(n * 3.5 + y / 40.0), 2, 6)])
					if posmod(int(y * 0.8 + 4 * sin((x + ox) * 0.15)), 9) == 0 and _h(x, y) > 0.5: c = c.lightened(0.1)
				"pond":
					var bank := mini(x, PW - 1 - x) + (n - 0.5) * 6.0
					if bank < 8: c = Color(GRASS[2 if n < 0.5 else 3])
					elif bank < 10: c = Color("c8b47a")
					else: c = Color(RIVER[clampi(int((bank - 10) / 6.0) + 1, 1, 5)])
				"swamp":
					c = Color(SWAMP[clampi(int(n * 4.0), 0, 4)])
					if n > 0.72: c = Color(MUD[2 if _h(x, y) > 0.3 else 1])
					if _h(x + 3, y) > 0.97: c = c.lightened(0.15)
			img.set_pixel(ox + x, y, c)

## mode 0: stands out of the water; 1: under the surface; 2: floating
## (soft shadow under); 3: standing in water (waterline ring).
func _put(x: int, y: int, name: String, mode: int) -> void:
	var p := Image.load_from_file(dir.path_join(name + ".png"))
	if p == null: return
	p.convert(Image.FORMAT_RGBA8)
	var w := p.get_width(); var h := p.get_height()
	var top := h; var bottom := 0
	for j in h:
		for i in w:
			if p.get_pixel(i, j).a > 0.1: top = mini(top, j); bottom = maxi(bottom, j)
	var line := top + int((bottom - top + 1) * 0.65)
	if mode == 2:
		for j in h:
			for i in w:
				if p.get_pixel(i, j).a > 0.5: _blend(x + i + 1, y + j + 1, Color(0, 0.1, 0.15, 0.25))
	for j in h:
		for i in w:
			var c := p.get_pixel(i, j)
			if c.a < 0.1: continue
			var bg := img.get_pixel(x + i, y + j) if x + i < img.get_width() and y + j < H else Color.BLACK
			if mode == 1: c = c.lerp(bg, 0.35)
			elif mode == 0 and j >= line: c = c.lerp(Color("3a86b8"), 0.25 + 0.3 * float(j - line) / maxf(1, bottom - line))
			elif mode == 3 and j >= bottom - 2: c = c.lerp(bg, 0.5)
			_blend(x + i, y + j, c)
	if mode == 0:
		var at := line if mode == 0 else bottom - 2
		for i in w:
			var here := p.get_pixel(i, at).a > 0.1
			var nb := (i > 0 and p.get_pixel(i - 1, at).a > 0.1) or (i < w - 1 and p.get_pixel(i + 1, at).a > 0.1)
			if not here and nb: _blend(x + i, y + at, Color("dcf6ff", 0.7))

func _blend(x: int, y: int, c: Color) -> void:
	if x < 0 or y < 0 or x >= img.get_width() or y >= H: return
	img.set_pixel(x, y, img.get_pixel(x, y).blend(c) if c.a < 1.0 else c)
