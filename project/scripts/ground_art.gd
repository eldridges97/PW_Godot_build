class_name GroundArt
## Creature Game (Dec 9): Gen 4-5 style ground for the Gen 3 look, drawn in
## code (approved mock-up concept_ground). Meadow grass, sand and the
## mountain floor are each one 128 px square of art laid over the world, so
## every cell shows its own piece (soft colour drift, scattered tufts,
## pebbles) and there is no 16 px tiling. The encounter grass gets tufts of
## three blades that sway, same frame layout as before.
## The Gen 3 pack's own tiles are replaced too (with one piece of each), so
## anything that samples them (grass fringes, previews) matches.

static var enabled := true
static var _atlases := {}
static var _masks := {}
static var _old_grounds := {}
static var _tree_refs := {}
## The big trees' painted shadow (summer colours): dark core, lighter rim.
const SHADOW_DARK := ["437663", "2e6a41"]
const SHADOW_LIGHT := ["619c67", "85ac9a", "5c8193"]

## Every season's colours for the big trees' painted grass and shadow:
## html -> 0 grass (cut), 1 dark shadow, 2 light shadow. Read off the summer
## art and its seasonal copies, pixel by pixel.
static func _tree_ground_colours() -> Dictionary:
	if not _tree_refs.is_empty():
		return _tree_refs
	for c in OLD_MEADOW: _tree_refs[c] = 0
	for c in SHADOW_DARK: _tree_refs[c] = 1
	for c in SHADOW_LIGHT: _tree_refs[c] = 2
	var dir := TILE_DIR + "creature/"
	for file in DirAccess.get_files_at(dir):
		if not (file.begins_with("tree") and file.ends_with(".png")): continue
		var summer := _rgba(dir + file)
		if summer == null: continue
		for season in ["spring", "autumn", "winter"]:
			var other := _rgba("res://assets/creature_seasons/%s/creature/%s" % [season, file])
			if other == null or other.get_size() != summer.get_size(): continue
			for y in summer.get_height():
				for x in summer.get_width():
					var kind = _tree_refs.get(summer.get_pixel(x, y).to_html(false))
					if kind == null: continue
					var html := other.get_pixel(x, y).to_html(false)
					if not _tree_refs.has(html): _tree_refs[html] = kind
	return _tree_refs

## The old big tree (any season, `image` changed in place): its painted
## grass and teal shadow, found on the summer pack tree, become see-through
## and a soft real shadow.
static func fix_tree_image(image: Image, tile_name: String) -> bool:
	if not active():
		return false
	var mask: Image = _masks.get(tile_name + "_color", _masks.get(tile_name))
	if mask == null or mask.get_size() != image.get_size():
		return false
	if image.is_compressed(): image.decompress()
	image.convert(Image.FORMAT_RGBA8)
	var changed := false
	for y in range(maxi(0, image.get_height() - 20), image.get_height()):
		for x in image.get_width():
			var m := mask.get_pixel(x, y)
			if m.a < 0.5: continue
			var html := m.to_html(false)
			if html in OLD_MEADOW or html in ["b0f850", "60c808"]:
				image.set_pixel(x, y, Color(0, 0, 0, 0))
			elif m.b > m.r + 0.06 and m.g - m.b < 0.14 and m.b - m.g < 0.1 and m.r < 0.5:
				image.set_pixel(x, y, Color(0.04, 0.1, 0.08, 0.32))
			else:
				continue
			changed = true
	return changed

static func _rgba(path: String) -> Image:
	if not ResourceLoader.exists(path):
		return null
	var image: Image = (load(path) as Texture2D).get_image().duplicate()
	if image.is_compressed(): image.decompress()
	image.convert(Image.FORMAT_RGBA8)
	return image

## Every colour of the old grass art, any season: what trees, bushes and
## flowers have baked in around them.
static func _old_ground_colours() -> Dictionary:
	if _old_grounds.is_empty():
		for c in OLD_MEADOW:
			_old_grounds[c] = true
		var images: Array = [original_green1]
		for season in ["spring", "autumn", "winter"]:
			var path := "res://assets/creature_seasons/%s/green1.png" % season
			if ResourceLoader.exists(path):
				images.append((load(path) as Texture2D).get_image())
		for image in images:
			if image == null: continue
			var copy: Image = image.duplicate()
			if copy.is_compressed(): copy.decompress()
			copy.convert(Image.FORMAT_RGBA8)
			for y in copy.get_height():
				for x in copy.get_width():
					_old_grounds[copy.get_pixel(x, y).to_html(false)] = true
	return _old_grounds
## The pack's own meadow tile, kept so flower tiles can still be cut out of
## their old grass square.
static var original_green1: Image

const PERIOD := 128
const GRASS := ["2f6b35", "3f8640", "52a04a", "68b654", "86cc66", "aee084"]
const TALL := ["1f4f2c", "2c6a36", "3c8a40", "56a84c", "7cc462", "a6dc7e"]
const FLOOR := ["5e5446", "7a6e5c", "938672", "aa9e88", "c4b8a0"]
const FLOOR_DRY := ["6a5a44", "86745a", "a08c6e", "b8a484", "d0c09e"]
const SAND := ["b89860", "cdb070", "dec484", "ecd69c", "f6e6bc"]
const DIRT := ["6e5236", "8a6a44", "a88458", "c09c6c", "d6b886"]
const SAVANNA := ["6e7a34", "8a9440", "aaae5c", "b6b866", "c2c272", "e6e4a6"]

## Pack textures this replaces -> the art drawn for them.
const TILE_ART := {"green1": "meadow", "mountain1": "floor",
	"green5": "meadow", "green6": "meadow", "green7": "meadow", "green8": "meadow",
	"green9": "dirt", "green10": "dirt", "green11": "dirt", "green12": "dirt",
	"green_savanna1": "savanna", "green_savanna3": "savanna", "green_savanna4": "savanna", "green_savanna5": "savanna", "sand1": "sand", "sand3": "sand", "mountain3": "floor", "mountain6": "floor"}
const TILE_DIR := "res://assets/source_0_8_11/tiles/"

## Colours of the Gen 3 pack's meadow, baked into flower and plant tiles.
const OLD_MEADOW := ["87cc6e", "b8e0a4", "5cb849"]
static var _cutouts := {}

static func active() -> bool:
	return enabled and preload("res://scripts/gen3_overhaul.gd").enabled

static func meadow_spec(cell: Vector2i, art: String = "meadow") -> Dictionary:
	var cells := PERIOD / 16
	return {"texture": atlas(art), "region": Rect2(posmod(cell.x, cells) * 16, posmod(cell.y, cells) * 16, 16, 16)}

## The spec with the old meadow's pixels made see-through, or {} when its
## art has none of them.
static func cut_old_meadow(spec: Dictionary, tile_name: String = "") -> Dictionary:
	var texture := spec.get("texture") as Texture2D
	if texture == null:
		return {}
	var key := str(texture.get_instance_id()) + tile_name
	if not _cutouts.has(key):
		if _cutouts.size() > 512:
			_cutouts.clear()  # season blends make a new texture every step
		var cut: Texture2D = null
		var image := texture.get_image()
		if image != null and image.get_width() <= 256 and image.get_height() <= 64:
			image = image.duplicate()
			if image.is_compressed(): image.decompress()
			image.convert(Image.FORMAT_RGBA8)
			var cleared := 0
			var source: Image = image.duplicate()
			# Flowers: every season's art is cut by the summer pack tile's
			# grass, since seasonal grounds are dithered.
			var mask: Image = _masks.get(tile_name)
			if mask != null and mask.get_size() == image.get_size():
				source = mask
			# Each 16 px frame's own grass: the commonest colour on its
			# border (any season's green), plus lone speckles inside it.
			for fy in range(0, image.get_height(), 16):
				for fx in range(0, image.get_width(), 16):
					var counts := {}
					for k in 16:
						for p in [Vector2i(fx + k, fy), Vector2i(fx + k, fy + 15), Vector2i(fx, fy + k), Vector2i(fx + 15, fy + k)]:
							if p.x < image.get_width() and p.y < image.get_height():
								var c: Color = source.get_pixel(p.x, p.y)
								if c.a > 0.5 and c.g > c.r and c.g > c.b:
									counts[c.to_html(false)] = counts.get(c.to_html(false), 0) + 1
					var backdrop := ""
					for c in counts:
						if counts[c] >= 24 and (backdrop.is_empty() or counts[c] > counts[backdrop]):
							backdrop = c
					for y in range(fy, mini(fy + 16, image.get_height())):
						for x in range(fx, mini(fx + 16, image.get_width())):
							var html: String = source.get_pixel(x, y).to_html(false)
							var drop: bool = html in OLD_MEADOW or html == backdrop
							if not drop and not backdrop.is_empty():
								drop = true
								for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
									var q: Vector2i = Vector2i(x, y) + o
									if q.x < fx or q.y < fy or q.x >= fx + 16 or q.y >= fy + 16: continue
									if source.get_pixel(q.x, q.y).to_html(false) != backdrop:
										drop = false
							if drop and source.get_pixel(x, y).a > 0.5:
								image.set_pixel(x, y, Color(0, 0, 0, 0))
								cleared += 1
					# Seasonal grass baked around trees and bushes is dithered:
					# clear old-ground colours reached from the frame's edge.
					var grounds := _old_ground_colours()
					var stack: Array = []
					var seen := {}
					for k in 16:
						for p in [Vector2i(fx + k, fy), Vector2i(fx + k, fy + 15), Vector2i(fx, fy + k), Vector2i(fx + 15, fy + k)]:
							stack.append(p)
					while not stack.is_empty():
						var p: Vector2i = stack.pop_back()
						if seen.has(p) or p.x < fx or p.y < fy or p.x >= fx + 16 or p.y >= fy + 16: continue
						if p.x >= image.get_width() or p.y >= image.get_height(): continue
						seen[p] = true
						var was := source.get_pixel(p.x, p.y)
						var now := image.get_pixel(p.x, p.y)
						if now.a > 0.5 and not grounds.has(was.to_html(false)) and not grounds.has(now.to_html(false)): continue
						if now.a > 0.5:
							image.set_pixel(p.x, p.y, Color(0, 0, 0, 0))
							cleared += 1
						for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
							stack.append(p + o)
					# A second-shade grass rim (some flower tiles): green pixels
					# in the frame's outer 2 px that touch cleared ones.
					if backdrop.is_empty():
						continue
					for pass_index in 2:
						var rim: Array = []
						for y in range(fy, mini(fy + 16, image.get_height())):
							for x in range(fx, mini(fx + 16, image.get_width())):
								if mini(mini(x - fx, fx + 15 - x), mini(y - fy, fy + 15 - y)) > 1: continue
								var c := image.get_pixel(x, y)
								if c.a < 0.5 or not (c.g > c.r + 0.05 and c.g > c.b + 0.05): continue
								for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
									var q: Vector2i = Vector2i(x, y) + o
									var outside := q.x < fx or q.y < fy or q.x >= fx + 16 or q.y >= fy + 16 or q.x >= image.get_width() or q.y >= image.get_height()
									if outside or image.get_pixel(q.x, q.y).a < 0.5:
										rim.append(Vector2i(x, y))
										break
						for p in rim:
							image.set_pixel(p.x, p.y, Color(0, 0, 0, 0))
							cleared += 1
			# Big trees: old grass out, painted shadow made see-through, by
			# the summer art's pixels (seasons repaint both).
			if tile_name.begins_with("tree_large1") and fix_tree_image(image, tile_name):
				cleared += 1
			if "tree" in tile_name and image.get_height() >= 32:
				var colours := _tree_ground_colours()
				for y in range(maxi(0, image.get_height() - 16), image.get_height()):
					for x in image.get_width():
						var c := image.get_pixel(x, y)
						if c.a < 0.5: continue
						var kind = colours.get(c.to_html(false))
						if kind == null: continue
						match int(kind):
							0: image.set_pixel(x, y, Color(0, 0, 0, 0))
							1: image.set_pixel(x, y, Color(0.04, 0.1, 0.08, 0.38))
							_: image.set_pixel(x, y, Color(0.04, 0.1, 0.08, 0.2))
						cleared += 1
			if cleared > 0:
				cut = ImageTexture.create_from_image(image)
		_cutouts[key] = cut
	if _cutouts[key] == null:
		return {}
	var result := spec.duplicate()
	result["texture"] = _cutouts[key]
	return result

## Per-cell spec for a ground spec drawn from one of TILE_ART's textures,
## or {} to keep it.
static func spec_for(spec: Dictionary, cell: Vector2i, tile_name: String = "") -> Dictionary:
	if not enabled or not preload("res://scripts/gen3_overhaul.gd").enabled:
		return {}
	var texture = spec.get("texture")
	if texture == null or (spec.get("region", Rect2()) as Rect2).size != Vector2(16, 16):
		return {}
	# Seasonal art is a live texture with no file: fall back to the tile's name.
	var file := String(texture.resource_path).get_file().get_basename()
	var art: String = TILE_ART.get(file if not file.is_empty() else tile_name, "")
	if art.is_empty():
		return {}
	var cells := PERIOD / 16
	return {"texture": atlas(art), "region": Rect2(posmod(cell.x, cells) * 16, posmod(cell.y, cells) * 16, 16, 16)}

static func atlas(art: String) -> Texture2D:
	if not _atlases.has(art):
		_atlases[art] = ImageTexture.create_from_image(_draw_atlas(art))
	return _atlases[art]

## Swap the Gen 3 pack's textures for the new art (called once it loads).
static func patch_pack(replacements: Dictionary) -> void:
	if not enabled:
		return
	for name in ["flower2", "flower3", "flower4", "flower5", "tree_large1_color", "tree_large1"]:
		var flower_path: String = TILE_DIR + name + ".png"
		if replacements.has(flower_path):
			var mask: Image = (replacements[flower_path] as Texture2D).get_image().duplicate()
			if mask.is_compressed(): mask.decompress()
			mask.convert(Image.FORMAT_RGBA8)
			_masks[name] = mask
	for name in TILE_ART:
		var path: String = TILE_DIR + name + ".png"
		if name == "green1" and replacements.has(path):
			original_green1 = (replacements[path] as Texture2D).get_image()
		if replacements.has(path):
			var image := atlas(TILE_ART[name]).get_image().get_region(Rect2i(0, 0, 16, 16))
			replacements[path] = ImageTexture.create_from_image(image)
	# Tall grass keeps the original pack art for now.

## Season palettes (same order as GRASS / TALL). Winter covers the meadow in
## snow and frosts the encounter grass.
const SEASON_GRASS := {
	"spring": ["356f36", "46903f", "5aac4c", "74c25a", "98d870", "c0ec90"],
	"autumn": ["5a5a2a", "767436", "90883e", "aa9c4c", "c4b25e", "dccc80"],
	"winter": ["8a9cb0", "a8b8c8", "c4d0dc", "dce4ec", "eef2f6", "ffffff"]}
const SEASON_TALL := {
	"spring": ["24572f", "336f3a", "449044", "60b052", "88cc6a", "b2e488"],
	"autumn": ["40401e", "5a5a28", "767030", "908638", "ac9c48", "c8b464"],
	"winter": ["2c4a3c", "3c5e4c", "58786a", "8ca4a0", "c4d4d8", "f4f8fc"]}
## Pack tiles whose seasonal art comes from here.
const SEASONAL := ["green1", "green5", "green6", "green7", "green8", "green9", "green10",
	"green11", "green12"]
static var _summer := {}

## A season's art for one of SEASONAL's tiles.
static func season_art(tile_name: String, season: String) -> Texture2D:
	var key := tile_name + "|" + season
	if not _summer.has(key):
		var image: Image
		match tile_name:
			"grass2_under": image = _tall_under()
			"grass2_over": image = _tall_over()
			_: image = atlas(TILE_ART[tile_name]).get_image().get_region(Rect2i(0, 0, 16, 16))
		if season != "summer":
			_recolour(image, image, season, season, 1.0)
		_summer[key] = ImageTexture.create_from_image(image)
	return _summer[key]

## Repaints `target` from the summer picture `source`: every meadow or tall
## grass colour becomes the mix of its `from` and `to` season colours (snow
## comes and goes in scattered pixels rather than fading).
static func _recolour(source: Image, target: Image, from: String, to: String, t: float) -> void:
	var lookup := {}
	for i in GRASS.size():
		lookup[Color(GRASS[i]).to_html(false)] = ["g", i]
		lookup[Color(TALL[i]).to_html(false)] = ["t", i]
	var snowy := from == "winter" or to == "winter"
	for y in source.get_height():
		for x in source.get_width():
			var colour := source.get_pixel(x, y)
			var hit = lookup.get(colour.to_html(false))
			if hit == null or colour.a < 0.5:
				continue
			var table: Dictionary = SEASON_GRASS if hit[0] == "g" else SEASON_TALL
			var summer: Array = GRASS if hit[0] == "g" else TALL
			var a := Color((table.get(from, summer) as Array)[hit[1]])
			var b := Color((table.get(to, summer) as Array)[hit[1]])
			var mixed := a.lerp(b, t)
			if snowy:
				mixed = b if float(_hash(x, y + 77)) / 1000.0 < t else a
			target.set_pixel(x, y, mixed)

## Shows the meadow laid over the world in a season (or between two).
static func show_season(from: String, to: String, t: float) -> void:
	if not active():
		return
	var texture := atlas("meadow") as ImageTexture
	if not _summer.has("meadow_image"):
		_summer["meadow_image"] = texture.get_image()
	var source: Image = _summer["meadow_image"]
	var image: Image = source.duplicate()
	if not (from == "summer" and to == "summer"):
		_recolour(source, image, from, to, t)
	texture.update(image)
	load("res://scripts/tile_sheet.gd").refresh(texture)

static func _hash(x: int, y: int) -> int:
	return posmod((x * 73856093) ^ (y * 19349663), 1000)

## Smooth value noise 0..1 that repeats every PERIOD px.
static func _noise(x: float, y: float, scale: float, salt: int) -> float:
	var cells := int(float(PERIOD) / scale)
	var fx := x / scale
	var fy := y / scale
	var ix := int(floor(fx))
	var iy := int(floor(fy))
	var tx := fx - float(ix)
	var ty := fy - float(iy)
	tx = tx * tx * (3.0 - 2.0 * tx)
	ty = ty * ty * (3.0 - 2.0 * ty)
	var a := float(_hash(posmod(ix, cells) + salt, posmod(iy, cells))) / 1000.0
	var b := float(_hash(posmod(ix + 1, cells) + salt, posmod(iy, cells))) / 1000.0
	var d := float(_hash(posmod(ix, cells) + salt, posmod(iy + 1, cells))) / 1000.0
	var e := float(_hash(posmod(ix + 1, cells) + salt, posmod(iy + 1, cells))) / 1000.0
	return lerpf(lerpf(a, b, tx), lerpf(d, e, tx), ty)

const BAYER := [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]
static func _dith(x: int, y: int, f: float) -> bool:
	return f * 16.0 > float(BAYER[(y % 4) * 4 + (x % 4)]) + 0.5

static func _put(image: Image, x: int, y: int, colour: Color) -> void:
	image.set_pixel(posmod(x, PERIOD), posmod(y, PERIOD), colour)

static func _draw_atlas(art: String) -> Image:
	var image := Image.create(PERIOD, PERIOD, false, Image.FORMAT_RGBA8)
	for y in PERIOD:
		for x in PERIOD:
			var colour: Color
			match art:
				"meadow":
					var n := _noise(x, y, 32.0, 6) * 0.65 + _noise(x, y, 8.0, 7) * 0.35
					var level := n * 2.2 + 1.6
					var t := int(level)
					var frac := level - float(t)
					if frac >= 0.58 or (frac > 0.42 and _dith(x, y, 0.5)):
						t += 1
					colour = Color(GRASS[clampi(t, 2, 4)])
				"dirt":
					var n := _noise(x, y, 32.0, 12) * 0.65 + _noise(x, y, 8.0, 13) * 0.35
					var t := 3 if n > 0.5 else 2
					if absf(n - 0.5) < 0.04 and _dith(x, y, 0.5): t = 5 - t
					if n < 0.14 and _dith(x, y, 0.5): t = 1
					colour = Color(DIRT[t])
				"savanna":
					var n := _noise(x, y, 32.0, 14) * 0.65 + _noise(x, y, 8.0, 15) * 0.35
					var level := n * 2.2 + 1.6
					var t := int(level)
					var frac := level - float(t)
					if frac >= 0.58 or (frac > 0.42 and _dith(x, y, 0.5)):
						t += 1
					colour = Color(SAVANNA[clampi(t, 2, 4)])
				"sand":
					var n := _noise(x, y, 16.0, 3) * 0.7 + _noise(x, y, 4.0, 4) * 0.3
					var t := 4 if n > 0.5 else 3
					if absf(n - 0.5) < 0.03 and _dith(x, y, 0.5): t = 7 - t
					if n < 0.22: t = 2
					colour = Color(SAND[t])
				_:
					var ramp: Array = FLOOR_DRY if art == "floor_dry" else FLOOR
					var n := _noise(x, y, 32.0, 1) * 0.8 + _noise(x, y, 4.0, 2) * 0.2
					var t := 2
					if n > 0.6: t = 3
					elif n < 0.32: t = 1
					if absf(n - 0.6) < 0.02 and _dith(x, y, 0.5): t = 2
					colour = Color(ramp[t])
					var moss := _noise(x, y, 32.0, 9)
					if art == "floor" and moss > 0.74:
						colour = Color(GRASS[3 if moss > 0.8 else 2])
			image.set_pixel(x, y, colour)
	# Details on a jittered grid, wrapping at the edges.
	for gy in range(0, PERIOD, 6):
		for gx in range(0, PERIOD, 7):
			var x := gx + _hash(gx, gy) % 6
			var y := gy + _hash(gy, gx) % 5
			var roll := _hash(gx, gy + 3)
			match art:
				"meadow":
					if roll > 520: continue
					_put(image, x, y + 2, Color(GRASS[1]))
					_put(image, x - 1, y + 1, Color(GRASS[1]))
					_put(image, x + 1, y + 1, Color(GRASS[1]))
					_put(image, x - 1, y, Color(GRASS[4]))
					_put(image, x + 1, y - 1, Color(GRASS[5]))
					_put(image, x, y + 1, Color(GRASS[3]))
				"dirt":
					if roll < 300:
						_pebble(image, Vector2(x, y), 1.0 + float(_hash(y, x)) / 900.0, DIRT)
					elif roll < 380:
						# A grass sprig poking through.
						_put(image, x, y + 1, Color(GRASS[2]))
						_put(image, x - 1, y, Color(GRASS[3]))
						_put(image, x + 1, y - 1, Color(GRASS[4]))
				"savanna":
					if roll > 560: continue
					# Dry tufts: taller, thinner blades, pale tips.
					_put(image, x, y + 2, Color(SAVANNA[1]))
					_put(image, x, y + 1, Color(SAVANNA[2]))
					_put(image, x - 1, y + 1, Color(SAVANNA[1]))
					_put(image, x + 1, y, Color(SAVANNA[3]))
					_put(image, x - 1, y - 1, Color(SAVANNA[5]))
					_put(image, x + 1, y - 2, Color(SAVANNA[5]))
				"sand":
					if roll < 90:
						_put(image, x, y, Color(SAND[2]))
					elif roll < 150:
						_put(image, x, y, Color(SAND[4]))
						_put(image, x + 1, y, Color(SAND[4]))
					elif roll < 158:
						# A tiny shell.
						_put(image, x, y, Color("f4e8e0"))
						_put(image, x + 1, y, Color("e8c8c0"))
						_put(image, x, y + 1, Color(SAND[1]))
				_:
					var ramp: Array = FLOOR_DRY if art == "floor_dry" else FLOOR
					if roll < 400:
						_pebble(image, Vector2(x, y), 1.4 + float(_hash(y, x)) / 700.0, ramp)
					elif roll < 470:
						for k in 5:
							_put(image, x + k, y + int(1.5 * sin(float(k) * 1.3)), Color(ramp[0]))
	return image

static func _pebble(image: Image, at: Vector2, r: float, ramp: Array) -> void:
	for y in range(int(at.y - r) - 1, int(at.y + r) + 2):
		for x in range(int(at.x - r) - 1, int(at.x + r) + 2):
			var q := Vector2((float(x) + 0.5 - at.x) / r, (float(y) + 0.5 - at.y) / (r * 0.8))
			if q.length() > 1.0: continue
			var t := 3 if q.x + q.y < -0.4 else 2
			if q.length() > 0.75 and q.y > 0.0: t = 1
			_put(image, x, y, Color(ramp[t]))
	for x in range(int(at.x - r), int(at.x + r) + 1):
		var y := int(at.y + r * 0.8) + 1
		var under := image.get_pixel(posmod(x, PERIOD), posmod(y, PERIOD))
		_put(image, x, y, under.darkened(0.18))

## Encounter grass: a dark bed with faint diagonal blade lines.
static func _tall_under() -> Image:
	var image := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			image.set_pixel(x, y, Color(TALL[0] if (x + y) % 5 == 0 else TALL[1]))
	return image

## Encounter grass tufts, 4 sway frames side by side: three blades per tuft
## (dark root, light tips, the right blade in shade) on a staggered 4 px
## grid, top rows first so lower tufts overlap them.
static func _tall_over() -> Image:
	var image := Image.create(64, 16, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	var sway := [0, 1, 0, -1]
	for frame in 4:
		var row := 0
		for ty in range(5, 18, 4):
			row += 1
			for tx in range(1 + (2 if row % 2 == 0 else 0), 17, 4):
				var tall := 6 + _hash(tx, ty) % 2
				for blade in [-1, 1, 0]:
					var h: int = tall - (0 if blade == 0 else 2)
					for k in h:
						var lean := int(round(float(blade) * float(k) / 3.0))
						if k >= h - 2: lean += int(sway[frame])
						var t := 1 if k < 1 else (2 if k < h - 3 else (3 if k < h - 1 else 4))
						if blade == 0 and k == h - 1: t = 5
						if blade == 1 and t > 1: t -= 1
						var px := tx + lean
						var py := ty - k
						if px < 0 or px > 15 or py < 0 or py > 15: continue
						image.set_pixel(frame * 16 + px, py, Color(TALL[t]))
	return image
