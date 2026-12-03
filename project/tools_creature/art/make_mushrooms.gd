extends SceneTree
## Creature Game: cut-out copies of the fairy forest's giant mushroom and
## mushroom patch for mushroom forest pockets. The originals carry their own
## dark-green ground, which shows as squares on ordinary grass; here the
## ground and its loose stipple become transparent so they sit on any grass.
##   godot --headless --path project --script res://tools_creature/art/make_mushrooms.gd
const SRC := "res://assets/source_0_8_11/tiles/"
const OUT := "res://assets/source_0_8_11/tiles/creature/"
const GROUND := [Color8(80, 184, 104), Color8(48, 136, 64)]
const STIPPLE := Color8(48, 56, 40)

func _init() -> void:
	_cut("tree_fairy2", "mushroom_giant1")
	_cut("grass_fairy1", "grass_mushroom1")
	# The three hidden cells of the 2x2 giant mushroom draw nothing.
	var clear := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	clear.fill(Color(0, 0, 0, 0))
	clear.save_png(ProjectSettings.globalize_path(OUT + "clear1.png"))
	quit()

func _same(a: Color, b: Color) -> bool:
	return a.r8 == b.r8 and a.g8 == b.g8 and a.b8 == b.b8

func _ground(c: Color) -> bool:
	return c.a > 0.0 and (_same(c, GROUND[0]) or _same(c, GROUND[1]))

func _cut(source: String, target: String) -> void:
	var img := Image.load_from_file(ProjectSettings.globalize_path(SRC + source + ".png"))
	img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	var clear := Color(0, 0, 0, 0)
	# Stipple: a dark pixel whose four neighbours are all ground (or the edge).
	var stipple: Array[Vector2i] = []
	for y in h:
		for x in w:
			if not _same(img.get_pixel(x, y), STIPPLE):
				continue
			var lone := true
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var p: Vector2i = Vector2i(x, y) + d
				if p.x < 0 or p.y < 0 or p.x >= w or p.y >= h:
					continue
				if not _ground(img.get_pixelv(p)):
					lone = false
					break
			if lone:
				stipple.append(Vector2i(x, y))
	for y in h:
		for x in w:
			if _ground(img.get_pixel(x, y)):
				img.set_pixel(x, y, clear)
	for p in stipple:
		img.set_pixelv(p, clear)
	img.save_png(ProjectSettings.globalize_path(OUT + target + ".png"))
	print("wrote ", target, " (", stipple.size(), " stipple)")
