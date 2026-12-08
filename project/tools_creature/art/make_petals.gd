extends SceneTree
## Fallen cherry petals: see-through overlays of a few tiny pink bits (one or
## two pixels each) scattered over the grass, so they read as petals and not
## as the game's flowers.  Three layouts, so neighbouring cells differ.
##   Godot --headless --path . -s res://tools_creature/art/make_petals.gd
const OUT := "res://assets/source_0_8_11/tiles/creature/petals_flower%d.png"
## Light petal, its shaded half, and a deeper pink so a bit stands out on grass.
const PINK := ["fde8ee", "f2b8ca", "d4809e"]

func _init() -> void:
	for v in 3:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(["petals", v])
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
		img.save_png(ProjectSettings.globalize_path(OUT % (v + 1)))
	print("petals done")
	quit()
