extends SceneTree
## More reef life, drawn in the same small style as coral1/2 and seaweed1/2:
##  - coral3-coral12: branching (staghorn), sea fan, brain, tube and plate
##    coral in pink, purple, orange, yellow, blue, red and green;
##  - seaweed3-seaweed6: ribbon kelp with air bladders, giant brown kelp,
##    short seagrass and feathery red weed.
## Each is a 4-frame sway strip (64x16) like the originals (brain and plate
## coral barely move), already sunk under the surface the way
## make_water_plants.gd sinks the originals: blended toward the sea's blue
## and part see-through, the outline most.
##   Godot --headless --path . -s res://tools_creature/art/make_reef.gd
const OUT := "res://assets/source_0_8_11/tiles/%s.png"
const SEA := Color("3a62c4")

## outline, dark, mid, light, highlight
const RAMPS := {
	"pink": ["5a1e48", "a83c82", "e070b0", "f8a8d4", "fde0f0"],
	"purple": ["2e1a5a", "5a3496", "8a5ccc", "b48ee8", "dccaf8"],
	"orange": ["5a2410", "b04a1c", "e8782c", "f8a860", "fdd8a8"],
	"yellow": ["4e3c10", "a08020", "dcb830", "f4dc68", "fcf2b8"],
	"blue": ["10304e", "1e6494", "34a0c8", "6cd0e8", "c0f0f8"],
	"red": ["4a1014", "a02028", "d8443c", "f4806c", "fcc4b4"],
	"green": ["14381c", "2a6c34", "4ca048", "84c864", "c4ecaa"],
	"kelp": ["142a10", "2a5218", "467a24", "6c9c34", "a4c85c"],
	"brownkelp": ["2a1a08", "5a3a12", "86601e", "aa8432", "d0b064"],
	"seagrass": ["10301c", "1e5a2e", "348440", "5cac54", "9cd480"],
	"redweed": ["3a0c1c", "7a1c34", "b0304a", "d8607a", "f4a4b4"],
}
## name: [shape, colour, sway amplitude]
const CORALS := {
	"coral3": ["branch", "orange", 1], "coral4": ["branch", "purple", 1],
	"coral5": ["fan", "red", 1], "coral6": ["fan", "yellow", 1],
	"coral7": ["brain", "green", 0], "coral8": ["brain", "pink", 0],
	"coral9": ["tube", "blue", 1], "coral10": ["tube", "yellow", 1],
	"coral11": ["plate", "purple", 0], "coral12": ["branch", "blue", 1],
	"seaweed3": ["ribbon", "kelp", 2], "seaweed4": ["giant", "brownkelp", 2],
	"seaweed5": ["grass", "seagrass", 1], "seaweed6": ["feather", "redweed", 2],
	# Dec 9: anemones, a squat column under a crown of short tentacles.
	"coral13": ["anemone", "pink", 1], "coral14": ["anemone", "green", 1],
	"coral15": ["anemone", "orange", 1],
}

var img: Image
var rng := RandomNumberGenerator.new()
var ramp: Array

func _init() -> void:
	for name: String in CORALS:
		var spec: Array = CORALS[name]
		rng.seed = hash(["reef", name])
		ramp = RAMPS[spec[1]]
		img = Image.create(16, 16, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
		call("_" + String(spec[0]))
		_outline()
		_sink(String(spec[0]) in ["ribbon", "giant", "grass", "feather"])
		var strip := _sway(img, int(spec[2]))
		strip.save_png(ProjectSettings.globalize_path(OUT % name))
	print("reef done")
	quit()

func _px(x: int, y: int, t: int) -> void:
	if x >= 0 and x < 16 and y >= 0 and y < 16:
		img.set_pixel(x, y, Color(ramp[clampi(t, 0, 4)]))

func _filled(x: int, y: int) -> bool:
	return x >= 0 and x < 16 and y >= 0 and y < 16 and img.get_pixel(x, y).a > 0.5

## Dark edge on the outside, below and to the right (the light is top left).
func _outline() -> void:
	var src := img.duplicate()
	var dark := Color(ramp[0])
	for y in 16:
		for x in 16:
			if src.get_pixel(x, y).a > 0.5: continue
			var touch := false
			for o: Vector2i in [Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1)]:
				var q := Vector2i(x, y) - o
				if q.x >= 0 and q.y >= 0 and q.x < 16 and q.y < 16 and src.get_pixelv(q).a > 0.5 and (o.x > 0 or o.y > 0):
					touch = true
			if touch: img.set_pixel(x, y, dark)

## Staghorn: a short stem forking twice into upturned branches, light tips.
func _branch() -> void:
	var stack: Array = [[Vector2(8.0, 15.0), -PI / 2.0, 5.5, 0]]
	while not stack.is_empty():
		var b: Array = stack.pop_back()
		var p: Vector2 = b[0]; var a: float = b[1]; var l: float = b[2]; var depth: int = b[3]
		var steps := int(l * 2.0)
		for s in steps:
			p += Vector2(cos(a), sin(a)) * 0.5
			var t := 2 if s < steps - 2 else 3
			if depth == 2 and s >= steps - 1: t = 4
			_px(int(p.x), int(p.y), t)
			if depth == 0: _px(int(p.x) + 1, int(p.y), 1)
		if depth < 2:
			var spread := rng.randf_range(0.45, 0.7)
			stack.append([p, a - spread, l * rng.randf_range(0.7, 0.85), depth + 1])
			stack.append([p, a + spread, l * rng.randf_range(0.7, 0.85), depth + 1])
			if depth == 0 and rng.randf() < 0.6:
				stack.append([p, a + rng.randf_range(-0.15, 0.15), l * 0.8, depth + 1])

## Sea fan: a flat half-disc of criss-crossing veins on a short stalk.
func _fan() -> void:
	var c := Vector2(8.0, 13.5)
	for y in 16:
		for x in 16:
			var d := Vector2(x + 0.5 - c.x, (y + 0.5 - c.y) * 1.1)
			if d.y > 0.5 or d.length() > 7.0 or d.length() < 1.2: continue
			var ang := d.angle()
			# Ribs radiating from the stalk, crossed by rings: a lattice.
			var rib := absf(fmod(ang * 6.0 + 20.0, 1.0) - 0.5) < 0.18
			var ring := absf(fmod(d.length(), 2.0) - 1.0) < 0.35
			var rim := d.length() > 6.0
			if rib or ring or rim:
				var lit := (-(d.x) - d.y) / 7.0
				_px(x, y, 3 if lit > 0.4 else (2 if lit > -0.2 else 1))
	_px(8, 14, 1); _px(8, 15, 1); _px(7, 14, 1)

## Brain coral: a low dome with winding grooves.
func _brain() -> void:
	var c := Vector2(8.0, 10.5)
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi(); noise.frequency = 0.35
	for y in 16:
		for x in 16:
			var d := Vector2((x + 0.5 - c.x) / 6.0, (y + 0.5 - c.y) / 4.6)
			if d.length() > 1.0: continue
			var n := noise.get_noise_2d(x, y)
			var groove := absf(n) < 0.12
			var lit := -(d.x * 0.7 + d.y)
			var t := 2
			if lit > 0.3: t = 3
			if lit > 0.7: t = 4
			if lit < -0.4: t = 1
			if groove: t = maxi(t - 2, 1)
			_px(x, y, t)

## Tube coral: a cluster of upright tubes of different heights, open tops.
func _tube() -> void:
	var xs := [4, 7, 10, 12, 6, 9]
	for i in xs.size():
		var x: int = xs[i]
		var top := rng.randi_range(4, 10)
		var bottom := 15 if i < 4 else 14
		for y in range(top, bottom):
			_px(x, y, 2 if (y - top) % 3 else 3)
			_px(x + 1, y, 1)
		_px(x, top, 0); _px(x + 1, top, 1)
		_px(x, top - 1, 4); _px(x + 1, top - 1, 3)

## Plate coral: a wide flat top on a short stem, seen a little from above.
func _plate() -> void:
	var c := Vector2(8.0, 8.5)
	for y in 16:
		for x in 16:
			var d := Vector2((x + 0.5 - c.x) / 7.0, (y + 0.5 - c.y) / 3.0)
			if d.length() > 1.0: continue
			var t := 3 if d.y < -0.2 else 2
			if d.length() > 0.8 and d.y > 0.0: t = 1
			if absf(fmod(x * 0.5 + d.y * 3.0, 2.0)) < 0.35 and d.length() < 0.8: t = 4
			_px(x, y, t)
	for y in range(11, 15):
		_px(7, y, 1); _px(8, y, 2)
	# A smaller plate below at one side.
	for x in range(2, 7):
		_px(x, 12, 3); _px(x, 13, 1)

## Ribbon kelp: three long wavy fronds with small round air bladders.
func _ribbon() -> void:
	for k in 3:
		var x0 := 4.0 + k * 3.5 + rng.randf_range(-0.5, 0.5)
		var top := rng.randi_range(1, 4)
		var phase := rng.randf_range(0.0, TAU)
		for y in range(top, 16):
			var x := int(round(x0 + sin(y * 0.6 + phase) * 1.2))
			_px(x, y, 2 if y % 2 else 3)
			_px(x + 1, y, 1)
			if (y + k) % 4 == 0 and y < 14:
				_px(x - 1, y, 4)

## Giant kelp: one thick stalk with broad blades off both sides.
func _giant() -> void:
	for y in range(1, 16):
		var x := int(round(8.0 + sin(y * 0.4) * 0.8))
		_px(x, y, 1); _px(x + 1, y, 2)
		if y % 3 == 1 and y < 14:
			var side := -1 if (y / 3) % 2 == 0 else 1
			for s in range(1, 6):
				var bx := x + side * s + (1 if side > 0 else 0)
				var by := y + s / 2
				_px(bx, by, 3 if s < 4 else 2)
				_px(bx, by + 1, 2)
				if s > 1 and s < 5: _px(bx, by + 2, 1)
				if s == 2: _px(bx, by - 1, 4)

## Seagrass: a low tuft of thin blades.
func _grass() -> void:
	for k in 7:
		var x0 := 3.0 + k * 1.6
		var top := rng.randi_range(6, 10)
		var lean := rng.randf_range(-0.25, 0.25)
		for y in range(top, 16):
			_px(int(round(x0 + lean * (15 - y))), y, 3 if y < top + 2 else 2)

## Anemone: a squat column (darker), a dome of short tentacles splaying
## out and up, the tips lightest.
func _anemone() -> void:
	for y in range(11, 16):
		for x in range(6, 10 + (1 if y > 13 else 0)):
			_px(x, y, 1 if x > 8 else 2)
	for i in 11:
		var a := lerpf(-PI * 0.92, -PI * 0.08, float(i) / 10.0)
		var length := 4.0 + rng.randf() * 2.5
		for s in int(length) + 1:
			var p := Vector2(8.0, 11.0) + Vector2.from_angle(a) * float(s) * 1.05
			p.x += sin(float(s) * 0.9 + i) * 0.5 * float(s) / length
			_px(int(round(p.x)), int(round(p.y)), 4 if s >= int(length) - 1 else (3 if s > 1 else 2))

## Red weed: feathery fronds, a central rib with side twigs.
func _feather() -> void:
	for k in 2:
		var x0 := 5.5 + k * 5.0
		var top := rng.randi_range(2, 5)
		for y in range(top, 16):
			var x := int(round(x0 + sin(y * 0.5 + k) * 0.8))
			_px(x, y, 2)
			if y % 2 == 0 and y < 14:
				_px(x - 1, y - 1, 3); _px(x - 2, y - 2, 4)
				_px(x + 1, y - 1, 3); _px(x + 2, y - 2, 2)

## Kelp sinks like make_water_plants.gd; coral sits higher and keeps more
## of its colour (the warm colours turned grey at the kelp's depth).
func _sink(deep: bool) -> void:
	for y in 16:
		for x in 16:
			var c := img.get_pixel(x, y)
			if c.a < 0.5: continue
			var dark := c.get_luminance() < 0.15
			var m := c.lerp(SEA, 0.35 if deep else 0.18)
			var base := 0.62 if deep else 0.8
			m.a = (base + 0.18 * (1.0 - float(y) / 15.0)) * (0.6 if dark else 1.0)
			img.set_pixel(x, y, m)

## A 4-frame strip like import_world_tiles.gd: everything above the bottom
## two rows slides sideways, more toward the top.
func _sway(src: Image, amp: int) -> Image:
	var used := src.get_used_rect()
	var anchor := used.end.y - 2
	var height := maxi(1, anchor - used.position.y)
	var strip := Image.create(64, 16, false, Image.FORMAT_RGBA8)
	var phases := [0, 1, 0, -1]
	for frame in 4:
		for y in 16:
			var dx := 0
			if y < anchor and amp > 0:
				var lift := clampf(float(anchor - y) / float(height), 0.0, 1.0)
				dx = phases[frame] * (1 + roundi((amp - 1) * lift))
			for x in 16:
				var sx := x - dx
				if sx < 0 or sx >= 16: continue
				strip.set_pixel(frame * 16 + x, y, src.get_pixel(sx, y))
	return strip
