extends SceneTree
## Water plants, as see-through uppers over the water tile:
##  - seaweed1/2 (kelp) and coral1/2 sink under the surface: every pixel is blended toward
##    the sea's blue and made part see-through, the dark outline most, so the
##    water shows through.  Only fully opaque pixels change, so running this
##    again leaves the kelp as it is.
##  - lily_flower1/2: two or three floating lily pads (2 also has a bloom).
##  - reed_flower1/2: a clump of reeds standing in the shallows, some with
##    cattail heads.
## Lily pads and reeds have autumn and winter art; spring uses summer's.
## ("flower" in the name keeps them passable, so Surf goes over them.)
##   Godot --headless --path . -s res://tools_creature/art/make_water_plants.gd
const TILES := "res://assets/source_0_8_11/tiles/"
const SEASONS := "res://assets/creature_seasons/"
const SEA := Color("3a62c4")

## Pad ramps: outline, shade, mid, light, highlight.
const PAD := {
	"summer": ["1c4618", "2e6a24", "468e30", "6aae40", "9ccc5c"],
	"autumn": ["4a3814", "6e5420", "927028", "b89234", "d4b454"],
	"winter": ["2c2a1c", "403c26", "54502e", "686238", "7c7444"],
}
## Reed ramps: outline, stalk, stalk light, cattail dark, cattail light.
const REED := {
	"summer": ["1e3c18", "3c7428", "68a040", "4e2e18", "7a4a26"],
	"autumn": ["3c3018", "8a7030", "b89a48", "4a2a14", "6e4220"],
	"winter": ["4a4234", "9a8c6c", "c4b896", "5a4632", "7a6448"],
}
const BLOOM := ["fde8ee", "f2b8ca", "f8e060"]
## The water's ripple light, around stems and pad rims.
const RIPPLE := Color(0.82, 0.92, 1.0, 0.55)

func _init() -> void:
	for k in ["seaweed1", "seaweed2", "coral1", "coral2"]:
		_sink(TILES + k + ".png", k.begins_with("seaweed"))
	for season in ["summer", "autumn", "winter"]:
		var dir: String = TILES + "creature/" if season == "summer" else SEASONS + season + "/creature/"
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
		for v in 2:
			_lilies(v, season).save_png(ProjectSettings.globalize_path(dir + "lily_flower%d.png" % (v + 1)))
			_reeds(v, season).save_png(ProjectSettings.globalize_path(dir + "reed_flower%d.png" % (v + 1)))
	print("water plants done")
	quit()

## Kelp sinks deeper than coral, which keeps more of its colour.
func _sink(path: String, deep: bool) -> void:
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	img.convert(Image.FORMAT_RGBA8)
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a < 0.999: continue
			var dark := c.get_luminance() < 0.15
			var m := c.lerp(SEA, 0.35 if deep else 0.18)
			# The tips nearest the surface (top rows) show a little more.
			var a := (0.62 if deep else 0.8) + 0.18 * (1.0 - float(y % 16) / 15.0)
			m.a = a * (0.6 if dark else 1.0)
			img.set_pixel(x, y, m)
	img.save_png(ProjectSettings.globalize_path(path))

func _blank() -> Image:
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	return img

## Lily pads: flattened discs (seen from the raised camera) with a notch cut
## to the middle, lit from the top left, a dark rim and a ripple under the
## front edge.
func _lilies(v: int, season: String) -> Image:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(["lily", v])
	var img := _blank()
	var ramp: Array = PAD[season]
	var pads := [[Vector2(6.0, 6.5), 4.6], [Vector2(11.5, 10.5), 3.4], [Vector2(4.0, 12.0), 3.0]] if v == 0 \
		else [[Vector2(9.5, 6.0), 4.4], [Vector2(4.5, 10.5), 3.2]]
	if season == "winter":
		# Most pads have died back.
		pads = pads.slice(0, 1)
		pads[0] = [pads[0][0], float(pads[0][1]) * 0.75]
	var owner := PackedInt32Array(); owner.resize(256); owner.fill(-1)
	for i in pads.size():
		var c: Vector2 = pads[i][0]; var r: float = pads[i][1]
		var notch := rng.randf_range(0.0, TAU)
		for y in 16:
			for x in 16:
				var d := Vector2(x + 0.5 - c.x, (y + 0.5 - c.y) / 0.62)
				if d.length() > r: continue
				var ang := absf(wrapf(d.angle() - notch, -PI, PI))
				if r > 3.2 and ang < 0.32 and d.length() > 0.8: continue
				owner[y * 16 + x] = i
	for y in 16:
		for x in 16:
			var i := owner[y * 16 + x]
			if i < 0: continue
			var c: Vector2 = pads[i][0]; var r: float = pads[i][1]
			var d := Vector2(x + 0.5 - c.x, (y + 0.5 - c.y) / 0.62)
			var edge := false
			for o: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q: Vector2i = Vector2i(x, y) + o
				if q.x < 0 or q.y < 0 or q.x > 15 or q.y > 15 or owner[q.y * 16 + q.x] != i: edge = true
			var t := 2
			var lit := -(d.x + d.y) / r
			if lit > 0.35: t = 3
			if lit > 0.75 and d.length() < r - 1.0: t = 4
			if lit < -0.45: t = 1
			if edge: t = 0 if (d.y > 0.0 or d.x > 0.0) else 1
			img.set_pixel(x, y, Color(ramp[t]))
			# Ripple light on the water just below the pad's front rim.
			if edge and d.y > 0.0 and y + 1 < 16 and owner[(y + 1) * 16 + x] < 0 and img.get_pixel(x, y + 1).a == 0.0 and _h(x, y, v) < 0.55:
				img.set_pixel(x, y + 1, RIPPLE)
	if v == 1 and season == "summer":
		# A water lily in bloom on the big pad.
		var b := Vector2i(10, 5)
		img.set_pixelv(b, Color(BLOOM[2]))
		for o in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1)]:
			img.set_pixelv(b + o, Color(BLOOM[0]))
		img.set_pixelv(b + Vector2i(-1, -1), Color(BLOOM[1])); img.set_pixelv(b + Vector2i(1, -1), Color(BLOOM[1]))
		img.set_pixelv(b + Vector2i(0, 1), Color(BLOOM[1]))
	return img

## Reeds: thin stalks rising from the water at the bottom of the cell, a few
## long leaves bending away, cattail heads on some stalks, ripples at the foot.
func _reeds(v: int, season: String) -> Image:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(["reeds", v])
	var img := _blank()
	var ramp: Array = REED[season]
	var count := 6 if v == 0 else 5
	var xs := []
	for k in count:
		xs.append(3.0 + k * (10.0 / (count - 1)) + rng.randf_range(-0.7, 0.7))
	for k in count:
		var x0: float = xs[k]
		var top := rng.randi_range(1, 6)
		if season == "winter" and rng.randf() < 0.4: top += rng.randi_range(3, 5)
		var lean := rng.randf_range(-0.12, 0.12)
		var foot := 14 - (k % 2)
		for y in range(top, foot + 1):
			var x: int = int(round(x0 + lean * (foot - y)))
			if x < 0 or x > 15: continue
			img.set_pixel(x, y, Color(ramp[2 if (k + y) % 3 == 0 else 1]))
			# Dark edge on the shaded right side keeps stalks apart.
			if x + 1 < 16 and img.get_pixel(x + 1, y).a == 0.0 and y > top + 1:
				img.set_pixel(x + 1, y, Color(ramp[0], 0.6))
		var tip: int = int(round(x0 + lean * (foot - top)))
		# Cattail head on some stalks (not on winter's broken ones).
		if k % 2 == v and top <= 6 and tip >= 0 and tip <= 15:
			for y in range(top + 1, mini(top + 4, foot)):
				img.set_pixel(tip, y, Color(ramp[3 if y > top + 1 else 4]))
				if tip + 1 < 16: img.set_pixel(tip + 1, y, Color(ramp[3]))
		# Ripple at the foot.
		var fx: int = int(round(x0))
		for dx in [-1, 1]:
			if fx + dx >= 0 and fx + dx < 16 and img.get_pixel(fx + dx, foot).a == 0.0:
				img.set_pixel(fx + dx, foot, RIPPLE)
	# Two long leaves arching out to the sides.
	for side in [-1, 1]:
		var x: float = 8.0 + side * 1.5; var y: float = 13.0
		var dx: float = side * 0.45
		for s in 9:
			x += dx; y -= 0.9 - s * 0.09
			dx += side * 0.04
			var p := Vector2i(int(round(x)), int(round(y)))
			if p.x >= 0 and p.x < 16 and p.y >= 0 and p.y < 16:
				img.set_pixelv(p, Color(ramp[2 if s < 4 else 1]))
	return img

func _h(x: int, y: int, s: int) -> float: return float(hash([x, y, s]) % 1000) / 1000.0
