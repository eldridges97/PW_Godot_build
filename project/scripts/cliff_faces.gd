class_name CliffFaces
## Creature Game (Dec 9): 3/4 view cliffs. Overworld cliff edges (the
## ledges3 family) are drawn as rock faces instead of the old ledge strip:
##  - south-facing edges show a full-height face, lit at the top, darker at
##    the foot;
##  - east and west-facing edges show a slanted face (as if seen a little
##    from the south): the east side in shade, the west side lit;
##  - north-facing edges face away, so only the rim shows: a bright lip with
##    stones along it.
## Corners combine the faces they join. Rock is irregular boulders (nearest
## of scattered points) with dark cracks, laid out on a 64-pixel repeat in
## world space so faces run on unbroken from tile to tile. Walking, hopping
## and collision are unchanged; this only draws.
## A ledge's suffix names the side its high ground is on (ledges3_N: high
## ground north, you hop down southward, the face looks south; ledges3_W:
## high ground west, the face looks east), the same rule as
## SourceWorldData.ledge_direction.

static var enabled := true
static var _cache := {}

const PERIOD := 64
## rock ramps, dark to light
const RAMPS := {
	"ledges3": ["40362f", "61534a", "837364", "a69580", "c9b9a0"],
	"ledges3snow": ["2e3440", "4a5262", "6c7686", "96a0ae", "c4ccd6"],
	"ledges3volcano": ["1c1616", "2e2424", "443434", "5e4a46", "7a625c"],
	"ledges3olive": ["2e2e16", "4a4a24", "6a6a36", "8c8c4c", "b0b06c"],
	"ledges3red": ["3a1a12", "62301e", "8a4a2e", "b06a44", "d29a6a"],
	"ledges3pale": ["4a4438", "6e6656", "948a76", "b8ae98", "dcd4c0"],
}
const STONE := ["4a4a52", "6e6e78", "9696a0", "c4c4cc"]
## Face sizes inside a 16 px tile.
const LIP := 2        # rows / columns of rim before the rock starts
const SIDE := 8       # width of a side face's slanted band
const RIM := 6        # depth of a back (north-facing) edge's rock top

static func variant_of(identity: String) -> String:
	for name in ["ledges3snow", "ledges3volcano", "ledges3olive", "ledges3red", "ledges3pale"]:
		if identity.begins_with(name):
			return name
	return "ledges3" if identity.begins_with("ledges3_") else ""

## Screen sides the edge is exposed on ("s", "e", "se", ...).
static func exposure_of(identity: String) -> String:
	var tokens := identity.to_lower().split("_")
	for index in range(tokens.size() - 1, 0, -1):
		var token := String(tokens[index])
		if token in ["n", "s", "e", "w", "ne", "nw", "se", "sw", "nse", "nsw", "new", "sew", "nsew"]:
			return token.replace("n", "#").replace("s", "n").replace("#", "s") 				.replace("e", "#").replace("w", "e").replace("#", "w")
	return ""

## Spec for a ledge upper at `cell`, or {} to keep the old art.
static func spec_for(identity: String, cell: Vector2i) -> Dictionary:
	if not enabled:
		return {}
	var variant := variant_of(identity)
	if variant.is_empty() or "none" in identity:
		return {}
	var exposure := exposure_of(identity)
	if exposure.is_empty():
		return {}
	var inner := "inner" in identity
	var px := posmod(cell.x, PERIOD / 16)
	var py := posmod(cell.y, PERIOD / 16)
	var key := "%s|%s|%d|%d|%d" % [variant, exposure, int(inner), px, py]
	if not _cache.has(key):
		var image := _draw(variant, exposure, inner, px * 16, py * 16)
		_cache[key] = {"texture": ImageTexture.create_from_image(image), "region": Rect2(0, 0, 16, 16)}
	return _cache[key]

static func _hash(x: int, y: int) -> int:
	return posmod((x * 73856093) ^ (y * 19349663), 1000)

## Boulder tone at face coordinates (u along the face, v down it), f the
## depth down the face 0..1. Periodic in u over PERIOD.
static func _rock(u: float, v: float, f: float) -> int:
	var cells := 4
	var size := float(PERIOD) / float(cells)
	var best := 999.0
	var second := 999.0
	var centre := Vector2.ZERO
	var p := Vector2(fposmod(u, float(PERIOD)), v)
	var gx := int(floor(p.x / size))
	var gy := int(floor(v / 7.0))
	for oy in range(-1, 2):
		for ox in range(-1, 2):
			var cx := gx + ox
			var cy := gy + oy
			var wrapped := posmod(cx, cells)
			var q := Vector2((float(cx) + 0.2 + 0.6 * float(_hash(wrapped, cy)) / 1000.0) * size,
				(float(cy) + 0.2 + 0.6 * float(_hash(cy, wrapped + 7)) / 1000.0) * 7.0)
			var d := p.distance_to(q)
			if d < best:
				second = best
				best = d
				centre = q
			elif d < second:
				second = d
	var tone := 3 if f < 0.3 else (2 if f < 0.75 else 1)
	if second - best < 1.0:
		return maxi(tone - 2, 0)
	var rel := p - centre
	if rel.x + rel.y < -3.5:
		tone += 1
	elif rel.x + rel.y > 4.0:
		tone -= 1
	return clampi(tone, 0, 4)

static func _draw(variant: String, exposure: String, inner: bool, wx: int, wy: int) -> Image:
	var ramp: Array = RAMPS[variant]
	var snow := variant == "ledges3snow"
	var image := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	var south := "s" in exposure
	var north := "n" in exposure
	var east := "e" in exposure
	var west := "w" in exposure
	var band0 := LIP if east else 16 - LIP - SIDE      # first column of a side band
	for y in 16:
		for x in 16:
			var colour := Color(0, 0, 0, 0)
			var in_band := (east or west) and x >= band0 and x < band0 + SIDE
			# Which faces this pixel may show. Outer corners wrap the south
			# face round (no side band beside it); outer corners on the north
			# side end the band partway down; inner corners show the band
			# and the south face meeting.
			var band_here := in_band
			var face_here := south
			if not inner:
				if south and (east or west):
					band_here = false
				if north and (east or west):
					band_here = false
			else:
				if north:
					band_here = in_band and y < RIM
				if south:
					face_here = not in_band and (x >= band0 + SIDE if east else x < band0)
			if band_here:
				var depth := float(x - band0) / float(SIDE - 1) if east else float(band0 + SIDE - 1 - x) / float(SIDE - 1)
				var tone := _rock(float(wy + y) * 0.9 + depth * 6.0 + (0.0 if east else 31.0), depth * 10.0, 0.2 + depth * 0.6)
				if east: tone = clampi(tone - 1, 0, 4)
				if depth < 0.01: tone = 4 if west else 3
				colour = Color(ramp[tone])
				if depth > 0.99: colour = colour.darkened(0.25)
			elif face_here and y >= LIP + 1:
				var depth := float(y - LIP - 1) / float(15 - LIP - 1)
				var tone := _rock(float(wx + x), float(y - LIP - 1) * 1.1, depth)
				if y == LIP + 1: tone = 4
				# An outer corner turns away: shade the last columns.
				if not inner and east and x >= 13: tone = clampi(tone - (x - 12), 0, 4)
				if not inner and west and x <= 2: tone = mini(tone + 1, 4) if x == 0 else tone
				colour = Color(ramp[tone])
				if y == 15: colour = colour.darkened(0.3)
			elif face_here and y <= LIP:
				colour = Color(1, 1, 1, 0.9) if snow and y < LIP else (Color(1, 1, 1, 0.25) if y == 0 else Color(0, 0, 0, 0.15))
			elif north and y <= RIM and not (band_here):
				# A back edge: the rock's rounded top seen from above, then a
				# dark lip and a soft shadow on the ground beyond.
				if y == 0:
					colour = Color(1, 1, 1, 0.9) if snow else Color(ramp[4])
				elif y < RIM - 1:
					colour = Color(ramp[clampi(_rock(float(wx + x), float(y) * 1.4, 0.4) - 1, 1, 3)])
				elif y == RIM - 1:
					colour = Color(ramp[1])
				else:
					colour = Color(0, 0, 0, 0.18)
			elif in_band and not band_here and not face_here:
				pass
			# The plateau's edge column above a side band: a light rim.
			if colour.a == 0.0 and (east or west) and not (south and not inner):
				var rim_x := band0 - 1 if east else band0 + SIDE
				if x == rim_x and not (north and not inner) and (not (north and inner) or y < RIM):
					colour = Color(1, 1, 1, 0.9 if snow else 0.25)
				elif x == (band0 + SIDE if east else band0 - 1) and band_here:
					colour = Color(0, 0, 0, 0.2)     # soft shadow at the band's foot
			if colour.a > 0.0:
				image.set_pixel(x, y, colour)
	if north:
		# Round stones along the rim, a few per 64 px, placed in world x.
		for i in 3:
			var sx := float(_hash(i, 17) % PERIOD)
			if _hash(i, 19) < 600:
				continue
			var lx := sx - float(wx)
			if lx < -4.0 or lx > 20.0:
				continue
			var rx := 2.2 + float(_hash(i, 23)) / 500.0
			var ry := rx * 0.7
			for y in range(0, 4):
				for x in range(int(lx - rx) - 1, int(lx + rx) + 2):
					if x < 0 or x > 15:
						continue
					var q := Vector2((float(x) + 0.5 - lx) / rx, (float(y) + 0.5 - 1.5) / ry)
					if q.length() > 1.0:
						continue
					var t := 3 if q.x + q.y < -0.5 else 2
					if q.length() > 0.8: t = 1
					image.set_pixel(x, y, Color(STONE[t]))
	return image
