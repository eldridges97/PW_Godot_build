extends SceneTree
## Creature Game: draws the cave mouth (16x32, the door cell at the bottom,
## the rock rising one cell above it, like tree2): a heap of rounded boulders
## with a dark opening at its foot. Original art, Gen 3/4-style outline.
##   godot --headless --path project --script res://tools_creature/art/make_cave_mouth.gd
const OUT := "res://assets/source_0_8_11/tiles/creature/cave_mouth1.png"
const OUTLINE := Color8(48, 40, 32)
const SHADOW := Color8(96, 80, 64)
const ROCK := Color8(144, 128, 104)
const LIGHT := Color8(192, 176, 144)
const SHINE := Color8(224, 216, 192)
const HOLE := Color8(16, 16, 24)
const HOLE_RIM := Color8(56, 48, 48)
## Boulders: centre x, centre y, radius (back ones first).
const ROCKS := [[10.5, 10.0, 4.6], [5.0, 12.5, 4.6], [8.0, 6.0, 4.2], [8.0, 22.0, 8.6]]

func _init() -> void:
	var img := Image.create(16, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var owner := {}
	for y in range(32):
		for x in range(16):
			for i in ROCKS.size():
				var r: Array = ROCKS[i]
				if Vector2(x + 0.5 - r[0], y + 0.5 - r[1]).length() <= float(r[2]) and y < 31:
					owner[Vector2i(x, y)] = i
	for cell: Vector2i in owner:
		var r: Array = ROCKS[owner[cell]]
		var d := Vector2(cell.x + 0.5 - r[0], cell.y + 0.5 - r[1]) / float(r[2])
		# Outline where the heap ends or a front boulder overlaps a back one.
		var edge := false
		for step in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var other = owner.get(cell + step, -1)
			if other == -1 or (int(other) > int(owner[cell]) and step.y != 1):
				edge = true
		var light := -d.x * 0.6 - d.y * 0.8
		var shade := ROCK
		if light > 0.55: shade = SHINE
		elif light > 0.15: shade = LIGHT
		elif light < -0.45: shade = SHADOW
		img.set_pixelv(cell, OUTLINE if edge else shade)
	# The opening: an arch at the bottom centre of the big front boulder.
	for y in range(20, 31):
		for x in range(4, 12):
			var dx := float(x) - 7.5
			var top := 20.5 + dx * dx / 3.2
			if float(y) < top:
				continue
			var rim := float(y) < top + 1.0 or x == 4 or x == 11
			img.set_pixel(x, y, HOLE_RIM if rim else HOLE)
	img.save_png(ProjectSettings.globalize_path(OUT))
	print("wrote ", OUT)
	quit()
