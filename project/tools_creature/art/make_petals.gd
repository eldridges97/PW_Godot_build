extends SceneTree
## Fallen cherry petals and fallen maple leaves: see-through overlays of a
## few tiny bits (one to three pixels each) scattered over the grass, so they
## read as petals and leaves and not as the game's flowers.  Three layouts of
## each, so neighbouring cells differ.
##  - petals_flower1-3: all year (the groves are the trees' own).
##  - leaves_flower1-3: autumn only; the summer (ART_ROOT) and winter art is
##    blank, and spring falls back to summer.
##   Godot --headless --path . -s res://tools_creature/art/make_petals.gd
const TILES := "res://assets/source_0_8_11/tiles/creature/"
const SEASONS := "res://assets/creature_seasons/"
const ART_ROOT := "res://assets/creature_trees/creature/"
## Light petal, its shaded half, and a deeper pink so a bit stands out on grass.
const PINK := ["fde8ee", "f2b8ca", "d4809e"]
## Maple autumn colours (make_big_trees maple_autumn): yellow, orange, red, deep red.
const MAPLE := ["f6a04c", "ea7a34", "c0401e", "7c1e10"]

func _init() -> void:
	for v in 3:
		_bits(TILES + "petals_flower%d.png" % (v + 1), hash(["petals", v]), false).save_png(ProjectSettings.globalize_path(TILES + "petals_flower%d.png" % (v + 1)))
		var leaves := _bits("", hash(["leaves", v]), true)
		var name := "leaves_flower%d.png" % (v + 1)
		leaves.save_png(ProjectSettings.globalize_path(TILES + name))
		leaves.save_png(ProjectSettings.globalize_path(SEASONS + "autumn/creature/" + name))
		var blank := Image.create(16, 16, false, Image.FORMAT_RGBA8)
		blank.fill(Color(0, 0, 0, 0))
		blank.save_png(ProjectSettings.globalize_path(ART_ROOT + name))
		blank.save_png(ProjectSettings.globalize_path(SEASONS + "winter/creature/" + name))
	print("petals and leaves done")
	quit()

func _bits(_path: String, seed_value: int, maple: bool) -> Image:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var placed: Array[Vector2i] = []
	var bits := rng.randi_range(4, 6)
	var tries := 0
	while placed.size() < bits and tries < 200:
		tries += 1
		# Keep a pixel off the edges so tiled cells never touch.
		var p := Vector2i(rng.randi_range(1, 13), rng.randi_range(1, 13))
		var near := false
		for q in placed:
			if absi(q.x - p.x) < 3 and absi(q.y - p.y) < 3: near = true
		if near: continue
		placed.append(p)
		if maple:
			_leaf(img, p, rng)
		else:
			_petal(img, p, rng)
	return img

func _petal(img: Image, p: Vector2i, rng: RandomNumberGenerator) -> void:
	match rng.randi_range(0, 3):
		0:
			# A single petal speck.
			img.set_pixelv(p, Color(PINK[rng.randi_range(0, 1)]))
		1:
			# Lying flat: light half and shaded half side by side.
			img.set_pixelv(p, Color(PINK[0])); img.set_pixelv(p + Vector2i(1, 0), Color(PINK[1]))
		2:
			# Tilted: the two halves on a diagonal.
			img.set_pixelv(p, Color(PINK[1])); img.set_pixelv(p + Vector2i(1, 1), Color(PINK[0]))
		3:
			# Curled up: a light top over its deeper underside.
			img.set_pixelv(p, Color(PINK[0])); img.set_pixelv(p + Vector2i(0, 1), Color(PINK[2]))

## A leaf a little bigger than a petal: one to three pixels in one colour of
## the turning maple, with a darker pixel for its shaded side or stem.
func _leaf(img: Image, p: Vector2i, rng: RandomNumberGenerator) -> void:
	var k := rng.randi_range(0, 2)
	var lit := Color(MAPLE[k]); var dark := Color(MAPLE[k + 1])
	match rng.randi_range(0, 3):
		0:
			img.set_pixelv(p, lit)
		1:
			img.set_pixelv(p, lit); img.set_pixelv(p + Vector2i(1, 0), dark)
		2:
			# A small three-pixel leaf, lit on top, its stem end shaded.
			img.set_pixelv(p, lit); img.set_pixelv(p + Vector2i(1, 0), lit); img.set_pixelv(p + Vector2i(1, 1), dark)
		3:
			img.set_pixelv(p + Vector2i(1, 0), lit); img.set_pixelv(p + Vector2i(0, 1), lit); img.set_pixelv(p + Vector2i(1, 1), dark)
