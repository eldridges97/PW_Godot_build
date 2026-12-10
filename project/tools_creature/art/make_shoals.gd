extends SceneTree
## Shallow sea over sand (Dec 8): wade1 (knee deep, walkable, next to the
## beach), then shoal1 / shoal2 / shoal3 (Surf), toward the open sea. Drawn as
## an upper over water2: turquoise over pale sand with a net of sunlight
## (caustics) that drifts over 4 frames. The net repeats every 4 tiles: it
## is drawn on a 64x64 torus and cut into 16 pieces; the world names a cell's
## piece (shoal2_5 is piece 5: column 5 % 4, row 5 / 4), so the net runs on
## unbroken across tiles. Each file is 4 frames of 64x64 side by side.
##   Godot --headless --path . -s res://tools_creature/art/make_shoals.gd
const OUT := "res://assets/source_0_8_11/tiles/%s.png"
## [floor shadow, floor, light net, net highlight]
const LOOKS := {
	# A ramp from the beach sand (ceffce) to the open sea (6868ff), in the
	# game's soft palette. wade1 is the walkable wading water (sand showing
	# through); shoal1-3 need Surf.
	"pool1": ["bcf4d8", "c4f8dc", "e8fff0", "ffffff"],
	"wade1": ["a2e0d6", "b2eadc", "dcfcf2", "ffffff"],
	"shoal1": ["8cd8ec", "9ce4f0", "ccfaff", "f4ffff"],
	"shoal2": ["7cbcf8", "88c8f8", "b4e6ff", "e8fcff"],
	"shoal3": ["6c8afc", "7898fc", "9cc0ff", "c8e0ff"],
	# Gen 3 overhaul set: from its yellow sand (e8e088) to its blue sea
	# (4878d8); source_world_data picks these while the overhaul is on.
	"pool1_g3": ["a8e0c8", "b4e8d0", "dcf8ec", "ffffff"],
	"wade1_g3": ["8cd4d4", "9ce0dc", "ccf4ec", "ffffff"],
	"shoal1_g3": ["68c0d8", "78cce0", "b0e8f0", "f0ffff"],
	"shoal2_g3": ["58a0e0", "64b0e8", "98d4f8", "e0f4ff"],
	"shoal3_g3": ["4880d8", "5490e0", "80b0f0", "c0dcf8"],
}
const POINTS := 40
const P := 64.0

func _init() -> void:
	for look in LOOKS:
		var img := Image.create(256, 64, false, Image.FORMAT_RGBA8)
		var colours: Array = LOOKS[look].map(func(c: String) -> Color: return Color(c))
		var seeds: Array[Vector2] = []
		var drift: Array[Vector2] = []
		var rng := RandomNumberGenerator.new()
		rng.seed = 4021  # one net for all three, so depths join up
		# Spaced points (on the torus), so no cells bunch into starbursts.
		var tries := 0
		while seeds.size() < POINTS and tries < 20000:
			tries += 1
			var candidate := Vector2(rng.randf() * P, rng.randf() * P)
			var spaced := true
			for other in seeds:
				var delta := (candidate - other).abs()
				delta = Vector2(minf(delta.x, P - delta.x), minf(delta.y, P - delta.y))
				if delta.length() < 8.0:
					spaced = false
					break
			if spaced:
				seeds.append(candidate)
				drift.append(Vector2.from_angle(rng.randf() * TAU) * (0.6 + rng.randf() * 0.5))
		for frame in 4:
			var phase := float(frame) / 4.0 * TAU
			var points: Array[Vector2] = []
			for index in seeds.size():
				points.append(seeds[index] + drift[index] * sin(phase + float(index)))
			for y in 64:
				for x in 64:
					var p := Vector2(x + 0.5, y + 0.5)
					var d1 := INF
					var d2 := INF
					var nearest := Vector2.ZERO
					for q in points:
						for oy in [-P, 0.0, P]:
							for ox in [-P, 0.0, P]:
								var c: Vector2 = Vector2(fposmod(q.x, P) + ox, fposmod(q.y, P) + oy)
								var d := p.distance_to(c)
								if d < d1:
									d2 = d1
									d1 = d
									nearest = c
								elif d < d2:
									d2 = d
					var edge := d2 - d1
					var colour: Color = colours[1]
					if edge < 1.0:
						colour = colours[2]
						if (x * 7 + y * 3 + frame * 5) % 11 == 0:
							colour = colours[3]
					elif edge < 2.2 and (p - nearest).dot(Vector2(-1, -1)) < 0.0:
						# A soft shadow under each line, on the lower right.
						colour = colours[0]
					img.set_pixel(frame * 64 + x, y, colour)
		img.save_png(ProjectSettings.globalize_path(OUT % look))
		print("wrote ", look)
	quit()
