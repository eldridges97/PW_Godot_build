extends SceneTree
## Creature Game: swamp, haunted-forest and ruined-city tiles in the same
## Gen 4/5 style as the built-in Gen 3 overhaul pack. Each one is a pack tile
## (or a frame of one) gradient-mapped onto the biome's colours, so outlines
## and shading stay the pack's.
##   Godot --headless --script res://tools_creature/art/make_biome_tiles.gd
const PACK := "res://data/gen3_overhaul.pwmod"
const OUT := "res://assets/source_0_8_11/tiles/creature"

## name: [source tile, frame (16 px column, -1 = whole), dark, mid, light]
const TILES := {
	"haunted_ground1": ["green1", -1, "2a2540", "4a4570", "7b7aa8"],
	"haunted_ground2": ["green11", -1, "28233c", "45406a", "726f9e"],
	"haunted_ground4": ["green12", -1, "26223a", "433e66", "6e6b9a"],
	"haunted_tree1": ["tree7", -1, "15152a", "363a5e", "6a70a0"],
	"haunted_tree4": ["rock1", -1, "24243a", "4f4f6c", "8686a6"],
	"haunted_grass1": ["grass2_over", 0, "1f2840", "3f4f75", "6c84ae"],
	"swamp_mud1": ["green12", -1, "352a1a", "5a4729", "85703f"],
	"swamp_mud2": ["green11", -1, "33301b", "57562b", "7f7e44"],
	"swamp_tree10": ["tree6", -1, "1b2612", "3c5024", "6e8a3b"],
	"swamp_tree11": ["tree_fairy1", -1, "1d2812", "3f5427", "71903f"],
	"swamp_cattail1": ["grass2_over", 0, "433a1c", "77672e", "b0a052"],
	"city_road1": ["mountain3", -1, "2b2c30", "43454b", "5f6269"],
	"city_road2": ["mountain3", -1, "323338", "4a4c53", "6b6e76"],
	"swamp_grass1": ["grass2_over", 0, "26331a", "4a6230", "7d9a4c"],
	"city_sidewalk1": ["ruins2_path1", 0, "8a8d93", "b3b6bb", "dcdee1"],
	"city_scrap1": ["rubble1", -1, "353a43", "636d7b", "a2acba"],
}

## Tiles the generator uses as ground get drawn onto this ground tile, so no
## see-through pixel shows the void under them.
const BACKING := {"swamp_grass1": "swamp_mud1", "haunted_grass1": "haunted_ground1"}

func _init() -> void:
	var zip := ZIPReader.new()
	if zip.open(PACK) != OK:
		printerr("cannot open ", PACK); quit(1); return
	var map: Dictionary = JSON.parse_string(zip.read_file("mod.json").get_string_from_utf8()).resources
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var made := {}
	for name in TILES:
		var spec: Array = TILES[name]
		var key := "res://assets/source_0_8_11/tiles/%s.png" % spec[0]
		var img := Image.new()
		if map.has(key):
			img.load_png_from_buffer(zip.read_file(String(map[key])))
		else:
			img = Image.load_from_file(ProjectSettings.globalize_path(key))
		img.convert(Image.FORMAT_RGBA8)
		if int(spec[1]) >= 0:
			img = img.get_region(Rect2i(int(spec[1]) * 16, 0, 16, img.get_height()))
		_gradient_map(img, Color(String(spec[2])), Color(String(spec[3])), Color(String(spec[4])))
		if BACKING.has(name):
			var ground: Image = (made[BACKING[name]] as Image).duplicate()
			ground.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i.ZERO)
			img = ground
		made[name] = img
		img.save_png(ProjectSettings.globalize_path(OUT.path_join(name + ".png")))
		print("BIOME TILE ", name, " ", img.get_size(), " from ", spec[0], " (pack)" if map.has(key) else " (original)")
	quit()

## Maps each pixel's brightness onto dark -> mid -> light, stretched to the
## tile's own brightness range so every tile uses the whole ramp.
static func _gradient_map(img: Image, dark: Color, mid: Color, light: Color) -> void:
	var low := 1.0
	var high := 0.0
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a < 0.05: continue
			var l := c.get_luminance()
			low = minf(low, l); high = maxf(high, l)
	var span := maxf(high - low, 0.001)
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a < 0.05: continue
			var t := (c.get_luminance() - low) / span
			var out := dark.lerp(mid, t * 2.0) if t < 0.5 else mid.lerp(light, (t - 0.5) * 2.0)
			out.a = c.a
			img.set_pixel(x, y, out)
