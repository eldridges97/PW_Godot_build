extends Node

# Creature Game: wild eggs as in PokeWilds. Each egg takes its colours from the
# species inside (the shell in its main colour, the spots in a second one) and
# shivers every few seconds (the four-frame egg sheet: rest, hop, lean left,
# lean right).

const SHEET := preload("res://assets/pokemon_egg_sheet.png")
const SpeciesData = preload("res://scripts/pokemon_data.gd")
const SHELL := Color8(240, 208, 88)
const SPOTS := Color8(184, 128, 0)
## Frames of one shiver (sheet rows), ten per second.
const SHIVER := [2, 0, 3, 0, 2, 0, 3, 0, 1, 0]

var world: Node
var sheets := {}
var clock := 0.0

func configure(owner_world: Node) -> void:
	world = owner_world

func _process(delta: float) -> void:
	if world == null or not is_instance_valid(world):
		return
	clock += delta
	var eggs = world.get("wild_eggs")
	if not (eggs is Dictionary):
		return
	for cell in eggs:
		var record = eggs[cell]
		if not (record is Dictionary):
			continue
		var sprite = record.get("sprite")
		# Validity first: 'is' on a freed sprite is an error (the old island's
		# egg sprites are freed during a sea crossing before wild_eggs clears).
		if not is_instance_valid(sprite) or not (sprite is Sprite2D):
			continue
		if not sprite.has_meta("creature_egg"):
			_dress(sprite, String(record.get("egg_species", record.get("species", ""))))
		# Every egg keeps its own rhythm: a shiver about every 3-6 seconds.
		var key := hash(str(cell))
		var period := 3.0 + float(posmod(key, 300)) / 100.0
		var phase := fmod(clock + float(posmod(key, 997)) / 100.0, period)
		var step := int(phase * 10.0)
		sprite.frame = SHIVER[step] if step < SHIVER.size() else 0

func _dress(sprite: Sprite2D, species: String) -> void:
	sprite.set_meta("creature_egg", true)
	sprite.texture = _sheet_for(species)
	sprite.hframes = 1
	sprite.vframes = 4
	sprite.frame = 0

func _sheet_for(species: String) -> Texture2D:
	species = species.to_lower()
	if sheets.has(species):
		return sheets[species]
	var colors := _species_colors(species)
	var image := SHEET.get_image()
	if image == null:
		sheets[species] = SHEET
		return SHEET
	image = image.duplicate()
	if image.is_compressed(): image.decompress()
	image.convert(Image.FORMAT_RGBA8)
	if not colors.is_empty():
		for y in range(image.get_height()):
			for x in range(image.get_width()):
				var c := image.get_pixel(x, y)
				if c.a < 0.5:
					continue
				if c.is_equal_approx(SHELL):
					image.set_pixel(x, y, colors[0])
				elif c.is_equal_approx(SPOTS):
					image.set_pixel(x, y, colors[1])
	var texture := ImageTexture.create_from_image(image)
	sheets[species] = texture
	return texture

## The species' two most common colours (ignoring outline black, white and
## near-greys), the shell slightly lightened and the spots slightly darkened.
func _species_colors(species: String) -> Array:
	var texture: Texture2D = SpeciesData.texture(species, "front")
	if texture == null:
		return []
	var image := texture.get_image()
	if image == null:
		return []
	image = image.duplicate()
	if image.is_compressed(): image.decompress()
	image.convert(Image.FORMAT_RGBA8)
	var counts := {}
	var stride := maxi(1, int(image.get_width() / 48.0))
	for y in range(0, image.get_height(), stride):
		for x in range(0, image.get_width(), stride):
			var c := image.get_pixel(x, y)
			if c.a < 0.5 or c.v < 0.18 or c.v > 0.96 and c.s < 0.1 or c.s < 0.12:
				continue
			# Bucket similar colours together.
			var key := Color(snappedf(c.r, 0.125), snappedf(c.g, 0.125), snappedf(c.b, 0.125)).to_html(false)
			counts[key] = int(counts.get(key, 0)) + 1
	if counts.is_empty():
		return []
	var keys := counts.keys()
	keys.sort_custom(func(a, b): return int(counts[a]) > int(counts[b]))
	var main := Color.html(String(keys[0]))
	var second := main.darkened(0.35)
	for index in range(1, keys.size()):
		var candidate := Color.html(String(keys[index]))
		if absf(candidate.h - main.h) > 0.08 or absf(candidate.v - main.v) > 0.25:
			second = candidate
			break
	var shell := main.lightened(0.15)
	var spots := second.darkened(0.1)
	shell.a = 1.0
	spots.a = 1.0
	return [shell, spots]
