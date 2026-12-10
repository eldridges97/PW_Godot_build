extends SceneTree
## Creature Game (Dec 9): swamp, jungle and pond plants, drawn in code in the
## game's tree style (16x32 like swamp_tree10: dark outline in each part's
## own hue, 4-5 tones, light from the top left). The user's reference sheets
## (willows, twisted root trees, bleached dead trees, glowing-pod vine trees,
## red-capped mushrooms, lotus) are style guides only; nothing is copied.
##  - swamp_willowtree1: a weeping willow, strands hanging to the ground.
##  - swamp_roottree1: a round crown on a twisted trunk standing on arched roots.
##  - swamp_deadtree1: a bleached dead tree, bare curling branches.
##  - swamp_glowtree1: a dark vine-wrapped tree with glowing seed pods.
##  - jungle_vinetree1: a tall jungle tree hung with lianas.
##  - mushroom_redcap1 (16x16): a clump of red, white-spotted mushrooms.
##  - lotus_flower1 (16x16): lily pads with a pink lotus, on the surface.
##   Godot --headless --path . -s res://tools_creature/art/make_swamp_flora.gd
## then import (Godot --headless --path . --import).
const OUT := "res://assets/source_0_8_11/tiles/creature/%s.png"

## outline, dark, mid, light, highlight
const R := {
	"willow": ["1a2c10", "2c4618", "42642a", "5e8236", "88a858"],
	"crown": ["10301c", "1c4a28", "2e6a38", "4a8c48", "7cb868"],
	"bark": ["2a1a12", "4a2e1e", "6e4630", "94643e", "b8865a"],
	"pale": ["4a443c", "847a6c", "aea494", "ccc4b2", "e8e2d2"],
	"vine": ["0c2620", "163c30", "245a44", "3a7a58", "62a07a"],
	"darkbark": ["1a1612", "302820", "4a3c2e", "64523e", "806a50"],
	"glow": ["8a6a1c", "d8b040", "f4dc78", "fcf2b4", "ffffff"],
	"jungle": ["0e2e12", "184a1a", "28682a", "44903a", "78bc5a"],
	"liana": ["14280c", "24441a", "3a6428", "568a38", "84b45c"],
	"cap": ["4a0c10", "8c1a1e", "c8342e", "e8604a", "f8a08a"],
	"stem": ["5a4c3a", "b0a088", "dcd0b8", "f0e8d6", "ffffff"],
	"pad": ["14381a", "245a26", "3a7e34", "5ca444", "94cc6c"],
	"lotus": ["7a2a4a", "c85a8a", "ec90b4", "f8c4da", "fff0f6"],
}

var img: Image
var part := PackedInt32Array()   # ramp index per pixel (-1 none)
var tone := PackedInt32Array()   # 1..4
var ramps: Array = []
var rng := RandomNumberGenerator.new()
var w := 16
var h := 32

func _init() -> void:
	for job in [["swamp_willowtree1", 32], ["swamp_roottree1", 32], ["swamp_deadtree1", 32],
			["swamp_glowtree1", 32], ["jungle_vinetree1", 32], ["mushroom_redcap1", 16], ["lotus_flower1", 16]]:
		_begin(16, int(job[1]))
		rng.seed = hash(["flora", job[0]])
		call("_" + String(job[0]))
		_finish().save_png(ProjectSettings.globalize_path(OUT % job[0]))
		print("wrote ", job[0])
	quit()

func _begin(width: int, height: int) -> void:
	w = width
	h = height
	part = PackedInt32Array()
	part.resize(w * h)
	part.fill(-1)
	tone = PackedInt32Array()
	tone.resize(w * h)
	tone.fill(0)
	ramps = []

func _ramp(name: String) -> int:
	var index := ramps.find(name)
	if index < 0:
		ramps.append(name)
		index = ramps.size() - 1
	return index

## Paint a pixel of material `name` at tone t (1 dark .. 4 highlight).
func _p(x: int, y: int, name: String, t: int) -> void:
	if x < 0 or y < 0 or x >= w or y >= h:
		return
	part[y * w + x] = _ramp(name)
	tone[y * w + x] = clampi(t, 1, 4)

## A lit blob: tone from the light (top left) and the edge.
func _blob(cx: float, cy: float, rx: float, ry: float, name: String, rough := 0.15) -> void:
	for y in range(int(cy - ry) - 1, int(cy + ry) + 2):
		for x in range(int(cx - rx) - 1, int(cx + rx) + 2):
			var d := Vector2((x + 0.5 - cx) / rx, (y + 0.5 - cy) / ry)
			var wobble := rng.randf() * rough
			if d.length() > 1.0 + wobble - rough * 0.5:
				continue
			var light := -(d.x + d.y) * 0.5 + (1.0 - d.length()) * 0.6
			var t := 2
			if light > 0.45: t = 4
			elif light > 0.15: t = 3
			elif light < -0.35: t = 1
			_p(x, y, name, t)

func _line(a: Vector2, b: Vector2, name: String, t: int, thick := 1) -> void:
	var steps := int(ceil(a.distance_to(b) * 2.0)) + 1
	for i in steps + 1:
		var q := a.lerp(b, float(i) / float(steps))
		for o in thick:
			_p(int(floor(q.x)) + o, int(floor(q.y)), name, t)

## Outline: every empty pixel touching paint takes the darkest tone of that
## paint's ramp; then the image is built.
func _finish() -> Image:
	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	out.fill(Color(0, 0, 0, 0))
	var edge := PackedInt32Array()
	edge.resize(w * h)
	edge.fill(-1)
	for y in h:
		for x in w:
			if part[y * w + x] >= 0:
				continue
			for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q: Vector2i = Vector2i(x, y) + o
				if q.x >= 0 and q.y >= 0 and q.x < w and q.y < h and part[q.y * w + q.x] >= 0:
					edge[y * w + x] = part[q.y * w + q.x]
					break
	for y in h:
		for x in w:
			var index := part[y * w + x]
			if index >= 0:
				out.set_pixel(x, y, Color(R[ramps[index]][tone[y * w + x]]))
			elif edge[y * w + x] >= 0:
				out.set_pixel(x, y, Color(R[ramps[edge[y * w + x]]][0]))
	return out

func _trunk(x0: float, top: int, base: int, width: float, name: String, lean := 0.0) -> void:
	for y in range(top, base + 1):
		var t := float(y - top) / float(maxi(1, base - top))
		var half := width * (0.5 + 0.25 * t)
		var cx := x0 + lean * (1.0 - t)
		for x in range(int(floor(cx - half)), int(ceil(cx + half))):
			var side := (float(x) + 0.5 - cx) / half
			_p(x, y, name, 3 if side < -0.3 else (1 if side > 0.45 else 2))

# ---------------------------------------------------------------------------

func _swamp_willowtree1() -> void:
	_trunk(8.0, 17, 31, 3.0, "bark", 0.6)
	# Roots flaring into the mud.
	_line(Vector2(6, 30), Vector2(3, 31), "bark", 2)
	_line(Vector2(10, 30), Vector2(13, 31), "bark", 1)
	_blob(8.0, 9.0, 7.2, 6.0, "willow", 0.2)
	# Strands: from the crown's lower half down, longer toward the middle.
	for x in range(1, 15):
		if x % 2 == 0 and rng.randf() < 0.3:
			continue
		var start := 9 + int(abs(x - 7.5) * 0.3)
		var length := 10 + rng.randi_range(0, 8) - int(abs(x - 7.5) * 0.8)
		for y in range(start, mini(31, start + length)):
			var sway := 1 if (y - start) > 6 and x > 8 else 0
			# One tone per strand (lit on the left), the tip a shade darker.
			var t := 3 if x < 6 else 2
			if y - start > length - 3: t = 1 if x > 9 else 2
			elif (y - start) % 5 == 1 and x < 9: t = 4
			_p(x + sway, y, "willow", t)

func _swamp_roottree1() -> void:
	# Twisted trunk: two strands winding round each other.
	for y in range(12, 25):
		var t := float(y - 12)
		_p(int(round(7.5 + sin(t * 0.55) * 1.6)), y, "bark", 3)
		_p(int(round(7.5 + sin(t * 0.55) * 1.6)) + 1, y, "bark", 2)
		_p(int(round(7.5 - sin(t * 0.55) * 1.6)), y, "bark", 2)
		_p(int(round(7.5 - sin(t * 0.55) * 1.6)) + 1, y, "bark", 1)
	# Arched roots, the ground showing through under each arch.
	for side in [-1.0, 1.0]:
		for k in 2:
			var reach := 3.5 + k * 3.0
			for i in 13:
				var a := float(i) / 12.0 * PI
				var x: float = 8.0 + side * (reach * (1.0 - cos(a)) * 0.5)
				var y: float = 24.0 + sin(a) * 2.5 + float(k) * 1.5 + (1.0 - cos(a)) * 1.6
				_p(int(round(x)), int(round(y)), "bark", 3 if side < 0 else 2)
	_line(Vector2(7, 25), Vector2(7, 31), "bark", 2)
	_line(Vector2(9, 25), Vector2(9, 31), "bark", 1)
	_blob(8.0, 7.0, 6.8, 6.0, "crown", 0.25)
	_blob(5.0, 5.0, 3.0, 2.6, "crown", 0.2)

func _branch(at: Vector2, angle: float, length: float, depth: int, name: String) -> void:
	var end := at + Vector2.from_angle(angle) * length
	_line(at, end, name, 3 if angle < -PI * 0.5 else 2, 2 if depth >= 2 else 1)
	if depth <= 0:
		# A little curl at the tip.
		var curl := end + Vector2.from_angle(angle + (1.2 if angle > -PI * 0.5 else -1.2)) * 1.5
		_line(end, curl, name, 4)
		return
	_branch(end, angle - 0.5 - rng.randf() * 0.3, length * 0.72, depth - 1, name)
	_branch(end, angle + 0.45 + rng.randf() * 0.3, length * 0.68, depth - 1, name)

func _swamp_deadtree1() -> void:
	_trunk(8.0, 16, 31, 3.2, "pale", -0.5)
	_line(Vector2(6, 30), Vector2(2, 31), "pale", 2)
	_line(Vector2(10, 30), Vector2(14, 31), "pale", 1)
	_branch(Vector2(8, 17), -PI * 0.5 - 0.15, 5.0, 3, "pale")
	_branch(Vector2(7, 21), -PI * 0.5 - 0.9, 3.5, 2, "pale")
	_branch(Vector2(9, 20), -PI * 0.5 + 0.8, 3.5, 2, "pale")

func _swamp_glowtree1() -> void:
	_trunk(8.0, 12, 31, 3.0, "darkbark", 1.0)
	# Vines spiralling up the trunk and curling out at the top.
	for y in range(12, 31):
		var x := 8.0 + sin(float(y) * 0.7) * 1.8
		_p(int(round(x)), y, "vine", 3 if sin(float(y) * 0.7) < 0 else 2)
	for side in [-1.0, 1.0]:
		var base := Vector2(8, 12)
		for i in 18:
			var a := float(i) * 0.38
			var r := 6.0 - float(i) * 0.25
			var q := base + Vector2(side * (r * 0.9 - sin(a) * r * 0.5), -cos(a) * r * 0.8 - 1.0)
			_p(int(round(q.x)), int(round(q.y)), "vine", 2 + i % 2)
	_blob(4.5, 7.0, 3.0, 2.4, "vine", 0.25)
	_blob(11.5, 6.0, 3.2, 2.6, "vine", 0.25)
	_blob(8.0, 3.5, 2.8, 2.2, "vine", 0.25)
	# Glowing pods hanging under the leaves.
	for pod in [Vector2(3.5, 11.0), Vector2(12.5, 10.0), Vector2(8.0, 8.5), Vector2(10.5, 15.5)]:
		_p(int(pod.x), int(pod.y) - 1, "vine", 1)
		_blob(pod.x, pod.y + 1.0, 1.4, 1.8, "glow", 0.0)
		_p(int(pod.x), int(pod.y) + 1, "glow", 4)

func _jungle_vinetree1() -> void:
	_trunk(8.0, 10, 31, 3.0, "bark", 0.0)
	_line(Vector2(6, 30), Vector2(3, 31), "bark", 2)
	_line(Vector2(10, 30), Vector2(13, 31), "bark", 1)
	# A broad, flat-topped canopy.
	_blob(8.0, 6.0, 7.6, 4.6, "jungle", 0.2)
	_blob(4.0, 4.0, 3.4, 2.6, "jungle", 0.2)
	_blob(12.0, 4.5, 3.4, 2.6, "jungle", 0.2)
	# Lianas hanging from the canopy, with a leaf here and there.
	for x in [1, 3, 12, 14]:
		var length := rng.randi_range(9, 17)
		for y in range(9, 9 + length):
			var sx: int = x + (1 if (y / 4) % 2 == 1 and x < 8 else 0)
			_p(sx, y, "liana", 2)
			if y % 4 == 2:
				_p(sx + (1 if x < 8 else -1), y, "liana", 4)
	# A liana wound round the trunk.
	for y in range(12, 28):
		if (y / 2) % 3 == 0:
			_p(7 + (y % 2), y, "liana", 3)

func _mushroom_redcap1() -> void:
	for spec in [[5.0, 8.0, 3.4, 9], [10.5, 10.0, 2.6, 6], [2.5, 12.5, 1.8, 3], [13.0, 13.5, 1.6, 2]]:
		var cx: float = spec[0]
		var top: float = spec[1]
		var r: float = spec[2]
		var stem: int = spec[3]
		_trunk(cx, int(top), mini(15, int(top) + stem), r * 0.55, "stem", 0.0)
		_blob(cx, top, r, r * 0.62, "cap", 0.0)
		# White spots on the cap.
		_p(int(cx - r * 0.4), int(top - r * 0.2), "stem", 4)
		_p(int(cx + r * 0.3), int(top - r * 0.35), "stem", 4)
		if r > 2.5:
			_p(int(cx), int(top + r * 0.1), "stem", 3)

func _lotus_flower1() -> void:
	# Two lily pads (each with its notch) and a bloom on the bigger one.
	for pad in [[6.0, 10.0, 5.2, 3.4], [12.5, 4.5, 3.0, 2.0]]:
		var cx: float = pad[0]
		var cy: float = pad[1]
		var rx: float = pad[2]
		var ry: float = pad[3]
		_blob(cx, cy, rx, ry, "pad", 0.05)
		for i in int(rx):
			_p(int(cx) + i, int(cy), "pad", 1)
		part[int(cy) * w + int(cx + rx) - 1] = -1
	# Petals: pointed, opening upward, pale at the tips.
	for petal in [[-2.5, -1.5], [2.5, -1.5], [-1.2, -3.0], [1.2, -3.0], [0.0, -3.6]]:
		_blob(6.5 + float(petal[0]), 8.0 + float(petal[1]), 1.3, 2.0, "lotus", 0.0)
	_p(6, 7, "glow", 3)
	_p(7, 7, "glow", 2)
