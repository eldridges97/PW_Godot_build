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
	# World generation phase 4: new biomes (island_biomes.gd).
	# An optional sixth entry limits the recolour: "green" maps only the
	# green pixels (leaves, grass), "other" only the rest (petals, rock).
	"ash_ground1": ["green1", -1, "3a3634", "5e5955", "8c8680"],
	"ash_ground2": ["green11", -1, "34302e", "57524e", "827c76"],
	"ash_tree1": ["tree7", -1, "2a2522", "57504a", "9a938a"],
	"ash_rock1": ["rock1", -1, "2c2a2a", "5a5554", "958f8c"],
	"alpine_green1": ["green1", -1, "2c4a3c", "4f7d5e", "8ebf8f"],
	"alpine_grass1": ["grass2_over", 0, "254234", "467458", "7fb488"],
	"alpine_flower1": ["flower3", 0, "e8eef8", "a9c4ee", "4f78c8", "other"],
	"alpine_flower2": ["flower4", 0, "f4f4f0", "d8dce8", "8e9ab8", "other"],
	"blossom_tree1": ["tree2", -1, "a0406a", "e07aa4", "ffc4dc", "green"],
	"petals_flower1": ["flower4", 0, "c25488", "f09cc0", "ffe0ee", "other"],
	"salt_flat2": ["desert4", -1, "c8c3bb", "e4e0da", "faf8f4"],
	"salt_flat1": ["desert4_cracked", -1, "a8a29a", "d6d1ca", "f6f3ee"],
	"salt_rock1": ["rock1", -1, "8a7f8c", "cfc4d4", "fbf6ff"],
	"mangrove_tree1": ["tree6", -1, "23300f", "51702a", "a2c25a", "green"],
	# Glaciers, badlands, ocean trenches.
	"glacier_ice1": ["ice2", -1, "78aed8", "a6d2f0", "e0f4ff"],
	"glacier_ice2": ["snow1", -1, "86b8de", "b4dcf4", "eaf8ff"],
	"badlands_ground1": ["desert4", -1, "7a3a22", "b8653a", "e0a070"],
	"badlands_ground2": ["desert2", -1, "6a2e1c", "a4502e", "d08a5a"],
	"badlands_rock1": ["rock1", -1, "4e2014", "94462a", "d4895e"],
	# "tint": multiply instead of a gradient map (the sea's faint waves would
	# be stretched into strong ones); the third colour is the multiplier.
	"water_deep1": ["water2", -1, "000000", "000000", "4a5ca8", "tint"],
	"water_deep2": ["water2", -1, "000000", "000000", "7484c4", "tint"],
	# Maple groves, conifer taiga, tidal mudflats (Dec 6).
	"maple_tree1": ["tree6", -1, "7a2412", "d0562a", "f4a24a", "green"],
	"maple_tree2": ["tree6", -1, "5e1418", "aa3026", "e2683a", "green"],
	"leaves_flower1": ["flower4", 0, "9a3a18", "dc7a2c", "f6c05a", "other"],
	"taiga_tree1": ["tree2", -1, "0d221c", "1f4638", "4a7a62", "green"],
	"taiga_green1": ["green1", -1, "253f2e", "3b5e44", "62855c"],
	"mudflat1": ["sand1", -1, "4a4034", "6d6252", "938872"],
	"mudflat2": ["sand1", -1, "3a3e3c", "596060", "848c88"],
}

## Sources taken from the project, not the pack (the art the game shows).
const LOCAL_SOURCES := ["water2"]

## Flower tiles whose own green ground is cut away, so only the blooms are
## drawn onto the BACKING ground (no square where the two greens differ).
const CUT_GREEN := ["alpine_flower1", "alpine_flower2", "petals_flower1", "leaves_flower1"]

## Tiles the generator uses as ground get drawn onto this ground tile, so no
## see-through pixel shows the void under them.
const BACKING := {"swamp_grass1": "swamp_mud1", "haunted_grass1": "haunted_ground1",
	"alpine_grass1": "alpine_green1", "alpine_flower1": "alpine_green1", "alpine_flower2": "alpine_green1",
	"salt_flat1": "salt_flat2"}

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
		# The game draws the project's own water2 (the pack's is not used).
		if map.has(key) and spec[0] not in LOCAL_SOURCES:
			img.load_png_from_buffer(zip.read_file(String(map[key])))
		else:
			img = Image.load_from_file(ProjectSettings.globalize_path(key))
		img.convert(Image.FORMAT_RGBA8)
		if int(spec[1]) >= 0:
			img = img.get_region(Rect2i(int(spec[1]) * 16, 0, 16, img.get_height()))
		if spec.size() > 5 and spec[5] == "tint":
			var by := Color(String(spec[4]))
			for y in img.get_height():
				for x in img.get_width():
					var c := img.get_pixel(x, y)
					img.set_pixel(x, y, Color(c.r * by.r, c.g * by.g, c.b * by.b, c.a))
		else:
			_gradient_map(img, Color(String(spec[2])), Color(String(spec[3])), Color(String(spec[4])), String(spec[5]) if spec.size() > 5 else "")
		if name in CUT_GREEN:
			for y in img.get_height():
				for x in img.get_width():
					if _selected(img.get_pixel(x, y), "green"):
						img.set_pixel(x, y, Color(0, 0, 0, 0))
		if BACKING.has(name):
			var ground: Image
			if made.has(BACKING[name]):
				ground = (made[BACKING[name]] as Image).duplicate()
			else:
				# A plain pack tile (its first 16x16 frame).
				var ground_key := "res://assets/source_0_8_11/tiles/%s.png" % BACKING[name]
				ground = Image.new()
				ground.load_png_from_buffer(zip.read_file(String(map[ground_key])))
				ground.convert(Image.FORMAT_RGBA8)
				ground = ground.get_region(Rect2i(0, 0, 16, 16))
			ground.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i.ZERO)
			img = ground
		made[name] = img
		img.save_png(ProjectSettings.globalize_path(OUT.path_join(name + ".png")))
		print("BIOME TILE ", name, " ", img.get_size(), " from ", spec[0], " (pack)" if map.has(key) else " (original)")
	quit()

## Maps each pixel's brightness onto dark -> mid -> light, stretched to the
## tile's own brightness range so every tile uses the whole ramp.
static func _gradient_map(img: Image, dark: Color, mid: Color, light: Color, only: String = "") -> void:
	var low := 1.0
	var high := 0.0
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a < 0.05 or not _selected(c, only): continue
			var l := c.get_luminance()
			low = minf(low, l); high = maxf(high, l)
	var span := maxf(high - low, 0.001)
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a < 0.05 or not _selected(c, only): continue
			var t := (c.get_luminance() - low) / span
			var out := dark.lerp(mid, t * 2.0) if t < 0.5 else mid.lerp(light, (t - 0.5) * 2.0)
			out.a = c.a
			img.set_pixel(x, y, out)

## Which pixels a limited recolour touches: green ones (leaves, grass) or the
## rest (petals, trunks, rock).
static func _selected(c: Color, only: String) -> bool:
	if only.is_empty():
		return true
	var green := c.g > c.r * 1.05 and c.g > c.b * 1.05
	return green if only == "green" else not green
