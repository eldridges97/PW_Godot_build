extends SceneTree
## Creature Game: temperate trees and the beach palm (16x32, Gen 3 pack style:
## dark outline in the leaf hue, 4-5 tones, light from the top left).
## Summer art goes to tiles/creature (or creature_trees for art that replaces
## a pack tile), other seasons to creature_seasons/<season>/.
##   Godot --headless --path . -s res://tools_creature/art/make_trees.gd
## then import (Godot --headless --path . --import) or they draw see-through.
const W := 16
const H := 32
const TILE_OUT := "res://assets/source_0_8_11/tiles/creature/"
const SEASON_OUT := "res://assets/creature_seasons/"
const OVERRIDE_OUT := "res://assets/creature_trees/"

# crown: outline, dark, mid, light, highlight
const PAL := {
	"maple_red": ["4a0f12", "8a1e1c", "c43a26", "ee6a32", "ffb05a"],
	"maple_orange": ["5a2210", "a04416", "d8701e", "f4a234", "ffd870"],
	"maple_gold": ["5a3a10", "9a6a14", "d0a020", "f0d040", "fff49a"],
	"maple_green": ["1e4a14", "2e6e1e", "4a9a2c", "7cc444", "bcec7a"],
	"oak": ["17380f", "24561a", "3c7c26", "62a83a", "9ad064"],
	"oak_autumn": ["3a1c0a", "6e3412", "a8561e", "d48a34", "f0c06a"],
	"birch": ["2c5214", "4a7e1c", "76ac2c", "a8d44c", "def48c"],
	"birch_gold": ["5a4a10", "9a8414", "d0b828", "f0dc4a", "fff6a4"],
	"spruce": ["0c2a22", "164034", "245e48", "3c8064", "6aa888"],
	"pine": ["10301a", "1c4a24", "2c6a32", "4a8c42", "7cb466"],
	"poplar": ["1a4214", "2a621c", "44862a", "6eae3e", "a6d86a"],
	"poplar_gold": ["4e3e0e", "8a7016", "c4a426", "e8cc44", "fcf09a"],
	"willow": ["224a1a", "3a6e24", "5e9a34", "8cc44c", "c4ea86"],
	"willow_autumn": ["4a4214", "7a6e1c", "aaa02c", "d4c84a", "f0ea96"],
	"palm": ["143a10", "24601a", "3c8a26", "68b83a", "a8e070"],
}
const BARK := {
	"brown": ["2e211c", "5a3e30", "86624a"],
	"dark": ["241a16", "463228", "6a4c3a"],
	"birch": ["3a3434", "d8d4cc", "fcfaf2"],
	"grey": ["2c2a2a", "5a5450", "8a827a"],
	"palm": ["3a2a14", "9a7846", "d0b07a"],
}
const SHADOW := "10200a60"

var img: Image
var ids := PackedInt32Array()   # clump index per pixel, -1 none
var tone := PackedInt32Array()  # 0..4 crown tone, -1 none
var clumps := []                # [cx, cy, rx, ry]
var shape_has_base := false

## [file, folder, shape, palette, bark, seed, options]. Folder "" = summer
## tile, "override" = replaces a pack tile's summer art, else a season.
## A tree keeps its seed in every season so the change is pixels, not shape.
const JOBS := [
	["tree_oak1", "", "broad", "oak", "dark", 3, {}],
	["tree_oak1", "autumn", "broad", "oak_autumn", "dark", 3, {"leaves": 3}],
	["tree_oak1", "winter", "bare", "oak", "dark", 3, {"snow": true}],
	["tree_oak2", "", "broad", "oak", "dark", 14, {}],
	["tree_oak2", "autumn", "broad", "oak_autumn", "dark", 14, {"leaves": 2}],
	["tree_oak2", "winter", "bare", "oak", "dark", 14, {"snow": true}],
	["tree_birch1", "", "slim", "birch", "birch", 4, {}],
	["tree_birch1", "autumn", "slim", "birch_gold", "birch", 4, {}],
	["tree_birch1", "winter", "bare_slim", "oak", "birch", 4, {"snow": true}],
	["tree_birch2", "", "slim", "birch", "birch", 21, {}],
	["tree_birch2", "autumn", "slim", "birch_gold", "birch", 21, {}],
	["tree_birch2", "winter", "bare_slim", "oak", "birch", 21, {"snow": true}],
	["maple_tree1", "", "round", "maple_green", "brown", 11, {}],
	["maple_tree1", "autumn", "round", "maple_red", "brown", 11, {"leaves": 3}],
	["maple_tree1", "winter", "bare", "oak", "brown", 11, {"snow": true}],
	["maple_tree2", "", "round", "maple_green", "brown", 27, {}],
	["maple_tree2", "autumn", "round", "maple_orange", "brown", 27, {"leaves": 2}],
	["maple_tree2", "winter", "bare", "oak", "brown", 27, {"snow": true}],
	["tree_poplar1", "", "column", "poplar", "grey", 9, {}],
	["tree_poplar1", "autumn", "column", "poplar_gold", "grey", 9, {}],
	["tree_poplar1", "winter", "bare_slim", "oak", "grey", 9, {"snow": true}],
	["tree_willow1", "", "willow", "willow", "grey", 12, {}],
	["tree_willow1", "autumn", "willow", "willow_autumn", "grey", 12, {}],
	["tree_willow1", "winter", "bare", "oak", "grey", 12, {"snow": true}],
	["tree_spruce1", "", "spruce", "spruce", "dark", 1, {}],
	["tree_spruce1", "winter", "spruce", "spruce", "dark", 1, {"snow": true}],
	["tree_spruce2", "", "spruce", "spruce", "dark", 2, {"tiers": 5}],
	["tree_spruce2", "winter", "spruce", "spruce", "dark", 2, {"tiers": 5, "snow": true}],
	["tree_pine1", "", "pine", "pine", "brown", 6, {}],
	["tree_pine1", "winter", "pine", "pine", "brown", 6, {"snow": true}],
	["taiga_tree1", "", "spruce", "spruce", "dark", 7, {"tiers": 5}],
	["taiga_tree1", "winter", "spruce", "spruce", "dark", 7, {"tiers": 5, "snow": true}],
	# Pack tiles redrawn: tree6 is the game's beach palm, tree4 the snow-field tree.
	["tree6", "override", "palm", "palm", "palm", 5, {}],
	["tree6", "winter", "palm", "palm", "palm", 5, {"snow": true}],
	["tree4", "override", "spruce", "spruce", "dark", 3, {"snow": true}],
]

func _init() -> void:
	for j in JOBS:
		_make(j[2], PAL[j[3]], BARK[j[4]], j[5], j[6])
		var folder: String = j[1]
		var dir: String = TILE_OUT
		if folder == "override": dir = OVERRIDE_OUT
		elif not folder.is_empty(): dir = SEASON_OUT + folder + "/" + ("" if j[0] in ["tree6", "tree4"] else "creature/")
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
		img.save_png(ProjectSettings.globalize_path(dir + j[0] + ".png"))
		print("tree art ", dir + j[0])
	quit()

func _c(h: String) -> Color: return Color.html(h)

func _reset() -> void:
	img = Image.create(W, H, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	ids.resize(W * H); ids.fill(-1)
	tone.resize(W * H); tone.fill(-1)
	clumps.clear()
	shape_has_base = false

func _in(x: int, y: int) -> bool: return x >= 0 and y >= 0 and x < W and y < H

func _shadow(cx: float, cy: float, rx: float, ry: float) -> void:
	for y in H:
		for x in W:
			var dx := (x + 0.5 - cx) / rx; var dy := (y + 0.5 - cy) / ry
			if dx * dx + dy * dy <= 1.0: img.set_pixel(x, y, _c(SHADOW))

func _trunk(top: int, base: int, width: int, bark: Array, flare := true) -> void:
	# width = inner bark pixels; one outline pixel each side.
	var left := 8 - width / 2 - 1
	for y in range(top, base + 1):
		var extra := 1 if flare and y >= base - 1 else 0
		for x in range(left - extra, left + width + 2 + extra):
			var edge := x <= left - extra or x >= left + width + 1 + extra
			var col: String = bark[0] if edge else (bark[2] if x == left + 1 and (y % 3 != 0) else bark[1])
			img.set_pixel(x, y, _c(col))

func _birch_marks(top: int, base: int) -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = top * 31 + base
	for y in range(top + 1, base, 2 + rng.randi() % 2):
		var x := 7 + rng.randi() % 2
		img.set_pixel(x, y, _c("3a3434"))
		if rng.randf() < 0.5: img.set_pixel(x + (1 if x == 7 else -1), y, _c("6a6460"))

func _clump_fill(cx: float, cy: float, rx: float, ry: float, rng: RandomNumberGenerator, rough := 0.18) -> void:
	var i := clumps.size()
	clumps.append([cx, cy, rx, ry])
	for y in H:
		for x in W:
			var dx := (x + 0.5 - cx) / rx; var dy := (y + 0.5 - cy) / ry
			var d := dx * dx + dy * dy
			var lim := 1.0 + rng.randf_range(-rough, rough * 0.5)
			if d <= lim: ids[y * W + x] = i

func _shade_clumps(pal: Array, rng: RandomNumberGenerator, top_y: float, bot_y: float) -> void:
	for y in H:
		for x in W:
			var i := ids[y * W + x]
			if i < 0: continue
			var c: Array = clumps[i]
			var nx: float = (x + 0.5 - float(c[0])) / float(c[2]); var ny: float = (y + 0.5 - float(c[1])) / float(c[3])
			var light: float = -(nx * 0.55 + ny * 0.85)
			# whole-crown light: top brighter, bottom darker
			light += lerpf(0.35, -0.45, clampf((y - top_y) / maxf(1.0, bot_y - top_y), 0.0, 1.0))
			var t := 2
			if light > 0.95: t = 4
			elif light > 0.35: t = 3
			elif light < -0.55: t = 1
			if t == 4 and (x + y) % 2 == 1: t = 3
			if t == 3 and light < 0.5 and (x + y) % 2 == 0 and rng.randf() < 0.5: t = 2
			if t == 1 and light > -0.75 and (x + y) % 2 == 0: t = 2
			if shape_has_base and i == 0:
				t = 1 if (x + y) % 3 else 2
			tone[y * W + x] = t
	# Depth: a clump's pixels next to a clump drawn after it (in front) go dark.
	var depth := tone.duplicate()
	for y in H:
		for x in W:
			var i := ids[y * W + x]
			if i < 0: continue
			for o in [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, 1)]:
				var q: Vector2i = Vector2i(x, y) + o
				if not _in(q.x, q.y): continue
				var j := ids[q.y * W + q.x]
				if j > i and o.y >= 0 and (i > 0 or shape_has_base == false): depth[y * W + x] = 1
	tone = depth
	_outline_and_paint(pal)

func _outline_and_paint(pal: Array) -> void:
	for y in H:
		for x in W:
			var t := tone[y * W + x]
			if t < 0: continue
			var edge := false
			for o in [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, 1)]:
				var q: Vector2i = Vector2i(x, y) + o
				if not _in(q.x, q.y) or tone[q.y * W + q.x] < 0: edge = true
			if edge: t = 0
			img.set_pixel(x, y, _c(pal[t]))

func _make(shape: String, pal: Array, bark: Array, seed_value: int, opt: Dictionary) -> void:
	_reset()
	var rng := RandomNumberGenerator.new(); rng.seed = seed_value
	match shape:
		"round", "broad":
			shape_has_base = true
			var broad := shape == "broad"
			_shadow(8, 27.5, 6.5 if broad else 5.5, 2.4)
			_trunk(17, 27, 3 if broad else 2, bark)
			if broad:
				_lobes_root(rng)
			var top := 2.0 if broad else 3.0
			var bot := 21.0 if broad else 20.0
			var half := 7.6 if broad else 6.8
			var cy0 := (top + bot) / 2.0
			_clump_fill(8.0, cy0 + 0.3, half - 1.3, (bot - top) / 2.0 - 1.6, rng, 0.05)
			# back row (upper), then middle, then front (lower) clumps
			var rows := [[top + 2.8, 2, 2.9], [top + 6.6, 3, 2.9], [cy0 + 2.4, 3, 3.0], [bot - 2.8, 2, 2.8]]
			if not broad: rows = [[top + 2.7, 2, 2.6], [top + 6.4, 3, 2.7], [cy0 + 2.2, 3, 2.7], [bot - 2.6, 2, 2.5]]
			for r in rows:
				var n: int = r[1]
				var span := half - float(r[2]) * 0.85 - (1.6 if r == rows[0] else 0.0)
				for k in n:
					var f := 0.0 if n == 1 else float(k) / (n - 1) * 2.0 - 1.0
					var cx := 8.0 + f * span + rng.randf_range(-0.7, 0.7)
					var cy: float = r[0] + rng.randf_range(-0.8, 0.8) + absf(f) * 0.8
					var rr: float = r[2] + rng.randf_range(-0.3, 0.4)
					_clump_fill(cx, cy, rr, rr * 0.92, rng, 0.07)
			_shade_clumps(pal, rng, top, bot)
			if opt.has("leaves"):
				for k in int(opt.leaves):
					var lx := rng.randi_range(2, 13); var ly := rng.randi_range(25, 29)
					if img.get_pixel(lx, ly).a > 0.5: continue
					img.set_pixel(lx, ly, _c(pal[3 if k % 2 == 0 else 2]))
		"slim":
			_shadow(8, 28, 4.5, 1.9)
			_trunk(9, 28, 2, bark, false)
			_birch_marks(16, 28)
			var top := 2.0; var bot := 18.0
			var spots := [[8, 4.8, 3.0], [5.6, 8.8, 2.6], [10.6, 8.2, 2.7], [7.6, 11.6, 2.9], [5.2, 14.6, 2.4], [10.6, 14.4, 2.5]]
			for s in spots:
				_clump_fill(s[0] + rng.randf_range(-0.5, 0.5), s[1] + rng.randf_range(-0.5, 0.5), s[2], s[2] * 1.05, rng, 0.25)
			_shade_clumps(pal, rng, top, bot)
			# let the trunk show through gaps between clumps low down
			_trunk_peek(bark, 15, 19)
		"column":
			_shadow(8, 28, 4.0, 1.8)
			_trunk(20, 28, 2, bark)
			var ys := [4.0, 7.5, 11.0, 14.5, 18.0, 21.0]
			for k in ys.size():
				var rx := 3.4 if k in [2, 3] else (3.0 if k in [1, 4] else 2.4)
				_clump_fill(8.0 + rng.randf_range(-0.6, 0.6), ys[k], rx, 2.6, rng, 0.12)
			_shade_clumps(pal, rng, 1.0, 23.0)
		"willow":
			_shadow(8, 28, 6.0, 2.2)
			_trunk(16, 28, 2, bark)
			for s in [[8, 5.5, 4.2, 3.2], [4.0, 8.0, 3.4, 3.0], [12.0, 8.0, 3.4, 3.0], [8, 9.5, 4.0, 3.0]]:
				_clump_fill(s[0], s[1], s[2], s[3], rng, 0.1)
			_shade_clumps(pal, rng, 2.0, 13.0)
			_strands(pal, rng)
		"bare", "bare_slim":
			var slim := shape == "bare_slim"
			_shadow(8, 28, 4.5 if slim else 5.5, 2.0)
			var twig: Array = ["4a3c3a", "6e5a54", "8a7068"] if slim else bark
			if slim:
				_trunk(12, 28, 2, bark, false)
				_birch_marks(13, 28)
			else:
				_trunk(15, 27, 2, bark)
			var base_y := 13.0 if slim else 16.0
			_branch(Vector2(8.0, base_y), -PI / 2, 5.5 if slim else 5.0, 4, rng, twig, slim)
			_branch(Vector2(7.5, base_y + 1.5), -PI / 2 - (0.55 if slim else 0.75), 4.5, 3, rng, twig, slim)
			_branch(Vector2(8.5, base_y + 1.0), -PI / 2 + (0.55 if slim else 0.75), 4.5, 3, rng, twig, slim)
		"spruce", "pine":
			_shadow(8, 28, 5.0, 2.0)
			_trunk(22 if shape == "spruce" else 18, 28, 2, bark)
			if shape == "spruce": _tiers(pal, rng, int(opt.get("tiers", 4)))
			else: _pine(pal, rng)
		"palm":
			_palm(pal, bark, rng)
	if opt.get("snow", false):
		_snow_on_top()
		if shape in ["spruce", "pine", "palm", "round", "broad", "slim", "column", "willow"]:
			_snow_on_ledges()

## Snow on every upward-facing ledge inside the crown (tier tops, clump tops).
func _snow_on_ledges() -> void:
	var snow := _c("f4f8ff"); var shade := _c("c8d4ec")
	var src: Image = img.duplicate()
	for y in range(2, 26):
		for x in W:
			var t := tone[y * W + x]
			var above := tone[(y - 1) * W + x]
			# A crown pixel whose neighbour above is outline or a different clump.
			if t < 0 or above < 0: continue
			if above == 0 and t > 0 and (x + y) % 4 != 0:
				img.set_pixel(x, y, snow if x < 10 else shade)
			elif ids[y * W + x] != ids[(y - 1) * W + x] and ids[(y - 1) * W + x] >= 0 and src.get_pixel(x, y).a > 0.5 and (x * 3 + y) % 5 < 2:
				img.set_pixel(x, y, shade)

## A coconut palm: a gently curved ringed trunk and a crown of drooping fronds.
func _palm(pal: Array, bark: Array, rng: RandomNumberGenerator) -> void:
	_shadow(8, 28.5, 5.0, 1.8)
	var crown := Vector2(9.0, 9.0)
	# Trunk: two pixels wide, leaning right as it rises.
	for y in range(9, 29):
		var f := float(28 - y) / 19.0
		var cx := 7.0 + f * f * 2.5
		var x0 := int(round(cx - 1.0))
		for x in range(x0 - 1, x0 + 3):
			var edge := x == x0 - 1 or x == x0 + 2
			var col: String = bark[0] if edge else (bark[0] if y % 3 == 0 and x == x0 + 1 else (bark[2] if x == x0 else bark[1]))
			if _in(x, y): img.set_pixel(x, y, _c(col))
	# Fronds: [angle (deg, 0 = right), length, droop, back]; back ones first.
	var fronds := [[-130, 6.0, 2.0, true], [-50, 6.0, 2.0, true],
		[185, 7.5, 5.5, false], [-5, 7.5, 5.5, false], [125, 6.0, 6.0, false], [55, 6.0, 6.0, false]]
	var k := 0
	for fr in fronds:
		var ang := deg_to_rad(float(fr[0]))
		var length: float = fr[1]
		var droop: float = fr[2]
		var back: bool = fr[3]
		var pts: Array[Vector2] = []
		for s in 13:
			var t := float(s) / 12.0
			pts.append(crown + Vector2(cos(ang), sin(ang)) * length * t + Vector2(0, droop * t * t))
		for y in H:
			for x in W:
				var q := Vector2(x + 0.5, y + 0.5)
				var best := 99.0; var at := 0.0
				for s in 12:
					var seg_a: Vector2 = pts[s]; var seg_b: Vector2 = pts[s + 1]
					var d := seg_b - seg_a
					var u := clampf((q - seg_a).dot(d) / maxf(d.length_squared(), 0.001), 0.0, 1.0)
					var dist := q.distance_to(seg_a + d * u)
					if dist < best: best = dist; at = (s + u) / 12.0
				# Leaf width tapers to the tip; leaflets make the lower edge ragged.
				var below := q.y > pts[int(at * 12)].y
				var width := 2.7 * (1.0 - at * 0.7) + (0.7 if below and (x + int(at * 12)) % 2 == 0 else 0.0)
				if best > width or at < 0.08: continue
				var tn := 3 if not below else 2
				if at > 0.7: tn -= 1
				if not below and best < 0.7 and at < 0.6: tn = 4 if (x + y) % 2 == 0 else 3
				if back: tn -= 1
				tone[y * W + x] = clampi(tn, 1, 4)
				ids[y * W + x] = k
		k += 1
	_outline_and_paint(pal)
	# Coconuts under the crown.
	for c in [Vector2i(7, 10), Vector2i(8, 11), Vector2i(9, 10), Vector2i(10, 11)]:
		img.set_pixel(c.x, c.y, _c("6a4420" if (c.x + c.y) % 2 == 1 else "3a2410"))

func _line(a: Vector2, b: Vector2, col: Color, thick: bool) -> void:
	var n := int(ceil(a.distance_to(b) * 2.0)) + 1
	for k in n + 1:
		var p := a.lerp(b, float(k) / n)
		var x := int(floor(p.x)); var y := int(floor(p.y))
		if _in(x, y): img.set_pixel(x, y, col)
		if thick and _in(x + 1, y): img.set_pixel(x + 1, y, col)

func _branch(at: Vector2, ang: float, length: float, depth: int, rng: RandomNumberGenerator, bark: Array, slim: bool) -> void:
	var end := at + Vector2(cos(ang), sin(ang)) * length
	end.x = clampf(end.x, 0.5, 15.5); end.y = maxf(end.y, 1.5)
	var col := _c(bark[1]) if depth >= 3 else _c(bark[0] if depth == 2 else bark[1])
	_line(at, end, col, depth >= 4 and not slim)
	if depth <= 1:
		# fine twig haze at the tips
		for k in 3:
			var q := end + Vector2(rng.randf_range(-1.6, 1.6), rng.randf_range(-1.8, 0.4))
			var x := int(q.x); var y := int(q.y)
			if _in(x, y) and img.get_pixel(x, y).a < 0.1:
				var c := _c(bark[2]); c.a = 0.55
				img.set_pixel(x, y, c)
		return
	var spread := 0.38 if slim else 0.55
	var kids := 2 if depth > 1 else 1
	for k in kids:
		var side := -1.0 if k == 0 else 1.0
		var a2 := ang + side * spread * rng.randf_range(0.7, 1.3)
		# keep branches growing upward-ish
		a2 = clampf(a2, -PI + 0.35, -0.35)
		_branch(end, a2, length * rng.randf_range(0.62, 0.78), depth - 1, rng, bark, slim)
	if rng.randf() < 0.5:
		_branch(at.lerp(end, 0.5), ang + rng.randf_range(-0.9, 0.9), length * 0.5, depth - 2, rng, bark, slim)

func _snow_on_top() -> void:
	var snow := _c("f4f8ff"); var shade := _c("c8d4ec")
	var src: Image = img.duplicate()
	for y in range(1, 26):
		for x in W:
			var c := src.get_pixel(x, y)
			if c.a < 0.6: continue
			var above := src.get_pixel(x, y - 1)
			if above.a < 0.3:
				img.set_pixel(x, y - 1, snow)
				if (x + y) % 3 == 0: img.set_pixel(x, y, shade)

func _reorder_top_back() -> void:
	# the cap was added last; move it to the back so front clumps overlap it
	var last := clumps.size() - 1
	for p in W * H:
		if ids[p] == last: ids[p] = -2
	for p in W * H:
		if ids[p] >= 0: ids[p] += 1
		elif ids[p] == -2: ids[p] = 0
	var cap = clumps.pop_back(); clumps.push_front(cap)

func _lobes_root(_rng: RandomNumberGenerator) -> void:
	pass

func _trunk_peek(bark: Array, y0: int, y1: int) -> void:
	for y in range(y0, y1):
		for x in [7, 8]:
			if tone[y * W + x] < 0:
				img.set_pixel(x, y, _c(bark[1] if (y % 3) else bark[0]))

func _strands(pal: Array, rng: RandomNumberGenerator) -> void:
	for x in range(1, 15):
		if x in [7, 8] : continue
		var start := -1
		for y in range(H - 1, -1, -1):
			if tone[y * W + x] >= 0: start = y; break
		if start < 0: continue
		var length := rng.randi_range(5, 11) - absi(x - 8) / 3
		if x % 2 == 0: length -= 3
		for y in range(start + 1, mini(start + 1 + length, 26)):
			var t := 2 if (y - start) % 3 else 3
			if y == start + length: t = 0
			img.set_pixel(x, y, _c(pal[t]))
			if x > 0 and img.get_pixel(x - 1, y).a == 0 and rng.randf() < 0.3: img.set_pixel(x - 1, y, _c(pal[0]))

func _tiers(pal: Array, rng: RandomNumberGenerator, n: int) -> void:
	# draw from the bottom tier up so upper tiers overlap lower ones
	var top := 1
	var bot := 24
	var step := float(bot - top) / (n + 0.6)
	for k in range(n - 1, -1, -1):
		var y0 := int(top + k * step)
		var y1 := int(top + (k + 1.6) * step)
		var halfw := 2.2 + (k + 1) * (5.6 / n)
		for y in range(y0, y1 + 1):
			var f := float(y - y0) / maxf(1.0, y1 - y0)
			var hw := halfw * f + 0.6
			# jagged: every other row steps in
			if (y - y0) % 2 == 1 and f > 0.2: hw -= 0.9
			for x in W:
				var dx := x + 0.5 - 8.0
				if absf(dx) <= hw:
					var side := dx / maxf(hw, 1.0)
					var t := 2
					if side < -0.35: t = 3
					if side < -0.7 and f < 0.7: t = 4 if (x + y) % 2 == 0 else 3
					if side > 0.45: t = 1
					if f > 0.85: t = 1
					tone[y * W + x] = t
					ids[y * W + x] = k
	_outline_and_paint(pal)

func _pine(pal: Array, rng: RandomNumberGenerator) -> void:
	# a scots-pine look: bare upper trunk, flat cloud-like clumps at the top
	for s in [[8.0, 6.0, 4.6, 2.6], [4.4, 9.5, 3.4, 2.3], [11.6, 10.0, 3.4, 2.3], [7.6, 13.0, 4.0, 2.4], [8.6, 3.6, 3.0, 2.0]]:
		_clump_fill(s[0] + rng.randf_range(-0.4, 0.4), s[1], s[2], s[3], rng, 0.2)
	_shade_clumps(pal, rng, 1.0, 16.0)
	_trunk_peek(["2e211c", "86624a", "a8805a"], 15, 18)
