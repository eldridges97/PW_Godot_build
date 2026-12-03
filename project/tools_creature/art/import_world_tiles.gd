extends SceneTree
## Creature Game: new world-feature tiles from the downloaded packs
## (docs/TILE_SOURCES.md, incoming_art/) and recolours of our own pack art.
## Usage: godot --headless --script res://tools_creature/art/import_world_tiles.gd -- INCOMING_ART_DIR
## Writes assets/source_0_8_11/tiles/<name>.png and prints one line per tile.
##
## Eevee Expo sheets are 16 px art doubled to 32 px (checked: 90-100% clean
## 2x2 blocks), so they are halved by taking every other pixel.

const OUT := "res://assets/source_0_8_11/tiles/"

## Our cliff palette (gen3_overhaul mountain1_*) is Emerald's mauve rock;
## the other rock colours come from the Emerald Outdoors cliffs. Listed dark
## to light; #808088 (the outline grey) is shared by all and kept.
const ROCK_MAUVE := ["604050", "805858", "987070", "b89088", "d8b0a0", "e8d0c8"]
const ROCKS := {
	"olive": ["585838", "707048", "908870", "a8a888", "c8c8a0", "e0e0c8"],
	"pale": ["909078", "a8a898", "c8c8b8", "d8d8d0", "f0f0e8", "f8f8f0"],
	"red": ["601000", "803020", "986050", "b88070", "d09888", "e8b8a8"],
}
## Emerald water blues -> our sea (gen3_overhaul water2: 4878d8 base,
## 68a0e0 highlight, water5's 3060b0 for the darkest); foam stays near white.
const WATER := {"415abd": "3060b0", "526ad5": "4070c8", "6a83d5": "4878d8",
	"8ba4de": "68a0e0", "acc5e6": "98c0e8", "dee6ee": "e0ecf4"}
const CLIFF_PIECES := ["", "_bl1", "_bl_inner1", "_bottom1", "_br1", "_br_inner1",
	"_left1", "_right1", "_tl1", "_top1", "_tr1"]
const LEDGE_PIECES := ["", "_inner", "_none"]

var incoming := ""
var pack := {}
var zip := ZIPReader.new()

func _initialize() -> void:
	incoming = OS.get_cmdline_user_args()[0]
	zip.open("res://data/gen3_overhaul.pwmod")
	pack = (JSON.parse_string(zip.read_file("mod.json").get_string_from_utf8()) as Dictionary).resources
	_rock_colours()
	_waterfall()
	_sea_rock()
	_hot_spring()
	_cave_extras()
	_mushrooms()
	_coast()
	quit()

# --- rock colours ------------------------------------------------------------

## mountain_<rock>* and ledges3<rock>* from our mauve cliff set.
func _rock_colours() -> void:
	for rock in ROCKS:
		var map := {}
		for i in ROCK_MAUVE.size():
			map[ROCK_MAUVE[i]] = Color(ROCKS[rock][i])
		for piece in CLIFF_PIECES:
			_save("mountain_%s%s" % [rock, piece], _remap(_pack_tile("mountain1%s" % piece), map))
		for piece in LEDGE_PIECES:
			_save("ledges3%s%s" % [rock, piece], _remap(_pack_tile("ledges3%s" % piece), map))

# --- water ---------------------------------------------------------------------

## Emerald waterfall autotiles: 4 frames of 32 px -> 64x16 strips.
func _waterfall() -> void:
	var dir := incoming.path_join("eevee_emerald_outdoors/Emerald Outdoor/Emerald Outdoor/Graphics/Autotiles")
	for pair in [["Waterfall", "falls1"], ["Waterfall crest", "falls1_top"], ["Waterfall bottom", "falls1_bottom"]]:
		_save(pair[1], _remap(_halve(_load(dir.path_join(pair[0] + ".png"))), _water_map()))

## Emerald "Water rock" autotile: 8 frames of a 96x128 RPG Maker autotile; the
## single-tile preview (top-left 32 px) of frames 0, 2, 4, 6 -> 64x16 strip.
func _sea_rock() -> void:
	var src := _load(incoming.path_join("eevee_emerald_outdoors/Emerald Outdoor/Emerald Outdoor/Graphics/Autotiles/Water rock.png"))
	var strip := Image.create(64, 16, false, Image.FORMAT_RGBA8)
	for f in 4:
		strip.blit_rect(_halve(src.get_region(Rect2i(f * 2 * 96, 0, 32, 32))), Rect2i(0, 0, 16, 16), Vector2i(f * 16, 0))
	# Open water is cut out so the rock is drawn over our own animated sea;
	# the foam ring stays.
	var rock := _remap(strip, _water_map())
	for y in rock.get_height():
		for x in rock.get_width():
			if rock.get_pixel(x, y).to_html(false) in ["4878d8", "4070c8", "68a0e0"]:
				rock.set_pixel(x, y, Color(0, 0, 0, 0))
	_save("sea_rock1", rock)

## Emerald rock-ringed pond (Outside E cols 0-4, rows 224-227). It is 4.5
## tiles wide, not a tileable set, so it is one 80x64 pool object; its water
## is tinted a warm blue-green.
func _hot_spring() -> void:
	var src := _load(_emerald_dir().path_join("Tilesets/Outside E.png"))
	var warm := {"70b8e8": Color("70c8b8"), "88c8f0": Color("98e0cc")}
	var spring := _remap(_cut32(src, Vector2i(0, 224), Vector2i(5, 4)), warm)
	# One tile of the sheet's pond holds a darker block of water (another
	# piece's shading); fill it with the main water colour. The shade under
	# the top rim (y < 16) stays.
	for y in range(16, 40):
		for x in range(48, 64):
			if spring.get_pixel(x, y).to_html(false) == "70c8b8":
				spring.set_pixel(x, y, Color("98e0cc"))
	_save("hot_spring1", _steam_strip(spring))

## Built: 4 frames of the pool side by side with steam puffs rising from the
## water and fading (three wisps, each with three puffs a third of a cycle
## apart, swaying a pixel or two).
func _steam_strip(pool: Image) -> Image:
	var w := pool.get_width()
	var strip := Image.create(w * 4, pool.get_height(), false, Image.FORMAT_RGBA8)
	var steam := Color("f8fcff")
	var shade := Color("a8c8d0")
	# Puff: a 7x5 oval, white on top with a shaded underside so it reads on
	# the pale water.
	var puff := []
	for dy in range(-3, 3):
		for dx in range(-3, 4):
			if pow(dx / 3.4, 2) + pow((dy + 0.5) / 2.8, 2) <= 1.0:
				puff.append([Vector2i(dx, dy), shade if dy >= 1 or (dy == 0 and absi(dx) == 3) else steam])
	for f in 4:
		var frame := pool.duplicate() as Image
		for wisp in [[24, 0], [40, 11], [56, 5]]:
			for k in 2:
				var rise: int = (f * 8 + wisp[1] + k * 16) % 32
				var x: int = wisp[0] + int(round(sin(float(rise + wisp[1]) * 0.35) * 2.0))
				var y: int = 42 - rise
				var a := maxf(0.15, 0.9 * (1.0 - float(rise) / 32.0))
				for entry in puff:
					var q: Vector2i = Vector2i(x, y) + entry[0]
					if q.x < 0 or q.y < 0 or q.x >= w or q.y >= pool.get_height():
						continue
					var c := frame.get_pixel(q.x, q.y)
					var col: Color = entry[1]
					var mixed := c.lerp(col, a) if c.a > 0.0 else Color(col, a * 0.8)
					mixed.a = maxf(c.a, mixed.a)
					frame.set_pixel(q.x, q.y, mixed)
		strip.blit_rect(frame, Rect2i(0, 0, w, pool.get_height()), Vector2i(f * w, 0))
	return strip

# --- caves -----------------------------------------------------------------------

## Our cave rock (gen3_overhaul cave1_*), dark to light.
const CAVE := ["502830", "704838", "906858", "a88868", "c8a878"]

## Cerulean Cave (Emerald) ladder, steps and holes as they are; its boulders
## and the Gen 4 stalagmites / gem rocks recoloured to our cave rock.
func _cave_extras() -> void:
	var cer := _load(incoming.path_join("eevee_cerulean_cave/Emerald Cerulean Cave Maps/Graphics/Tilesets/Cerulean Cave.png"))
	_save("cave_ladder1", _cut32(cer, Vector2i(4, 19), Vector2i(1, 2)))
	_save("cave_steps1", _cut32(cer, Vector2i(3, 19)))
	_save("cave_hole_ladder1", _cut32(cer, Vector2i(5, 19)))
	_save("cave_hole1", _cut32(cer, Vector2i(5, 20)))
	var cer_rock := _map_from({"503040": CAVE[0], "704048": CAVE[1], "907068": CAVE[2],
		"b89088": CAVE[3], "c8b098": CAVE[4], "d8c0b8": CAVE[4]})
	for pair in [["cave_boulder1", Vector2i(5, 21)], ["cave_boulder2", Vector2i(7, 21)],
			["cave_rocks1", Vector2i(5, 22)], ["cave_spike1", Vector2i(6, 22)], ["cave_spike2", Vector2i(7, 22)]]:
		_save(pair[0], _remap(_cut32(cer, pair[1]), cer_rock))
	var g4 := _load(_gen4_dir().path_join("Cave Tileset.png"))
	var g4_rock := _map_from({"000000": "382028", "35251a": "402028", "5c402e": CAVE[0],
		"715640": CAVE[1], "81694f": CAVE[2], "997f65": CAVE[3], "b29a80": CAVE[4]})
	_save("cave_stalagmite1", _remap(_cut32(g4, Vector2i(7, 26), Vector2i(1, 2)), g4_rock))
	_save("cave_stalagmite2", _remap(_cut32(g4, Vector2i(7, 28), Vector2i(1, 2)), g4_rock))
	for pair in [["green", 37], ["purple", 38], ["red", 39], ["yellow", 40]]:
		_save("cave_crystal_" + pair[0], _remap(_cut32(g4, Vector2i(4, pair[1])), g4_rock))

# --- plants ----------------------------------------------------------------------

## Gen 4 forest mushroom clusters (transparent copies, col 7 rows 72, 74, 79).
func _mushrooms() -> void:
	var f := _load(_gen4_dir().path_join("Forest Tileset.png"))
	_save("mushroom_cluster1", _cut32(f, Vector2i(7, 72), Vector2i(1, 2)))
	_save("mushroom_cluster2", _cut32(f, Vector2i(7, 74), Vector2i(1, 2)))
	_save("mushroom_small1", _cut32(f, Vector2i(7, 79)))

# --- coast -------------------------------------------------------------------------

## AxulArt Beach and Caves (16 px, CC BY 4.0): coral and seaweed as they
## are. (Its sand patch and pool lost their shading when recoloured; sandbars
## and tide pools are built from our own shore tiles and shallow overlay.)
func _coast() -> void:
	var ax := _load(incoming.path_join("axulart_beach_caves/AxulArt_s_Beach-and-caves-tileset_by_AxulArt/AxulArt's Beach-and-caves-tileset_by_AxulArt/Beach-and-caves-tileset_ALL_by_AxulArt.png"))
	# Its coral tile holds two small corals on a diagonal, which tiled into a
	# lattice; one coral, centred (and mirrored for coral2), reads as a reef.
	var coral := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	coral.blit_rect(ax, Rect2i(8 * 16, 0, 8, 8), Vector2i(4, 5))
	_save("coral1", _sway(coral, 1))
	coral.flip_x()
	_save("coral2", _sway(coral, 1))
	_save("seaweed1", _sway(ax.get_region(Rect2i(7 * 16, 3 * 16, 16, 16)), 2))
	_save("seaweed2", _sway(ax.get_region(Rect2i(8 * 16, 3 * 16, 16, 16)), 2))

## A 4-frame strip (64x16) of `img` swaying like the bushes: everything above
## the plant's bottom two rows slides sideways, by 1 pixel low down up to `amp`
## pixels at the top.
func _sway(img: Image, amp: int) -> Image:
	var used := img.get_used_rect()
	var anchor := used.end.y - 2
	var height := maxi(1, anchor - used.position.y)
	var strip := Image.create(64, 16, false, Image.FORMAT_RGBA8)
	var phases := [0, 1, 0, -1]
	for frame in 4:
		for y in 16:
			var dx := 0
			if y < anchor:
				var lift := clampf(float(anchor - y) / float(height), 0.0, 1.0)
				dx = phases[frame] * (1 + roundi((amp - 1) * lift))
			for x in 16:
				var sx := x - dx
				if sx < 0 or sx >= 16: continue
				strip.set_pixel(frame * 16 + x, y, img.get_pixel(sx, y))
	return strip

## Colour map from `img`'s colours to `target`'s, both sorted dark to light
## and matched by rank (ignoring rare colours, < 2% of pixels).
func _rank_map(img: Image, target: Image) -> Dictionary:
	var from := _palette(img)
	var to := _palette(target)
	var map := {}
	for i in from.size():
		var j := roundi(float(i) / maxf(1, from.size() - 1) * (to.size() - 1)) if from.size() > 1 else to.size() / 2
		map[from[i]] = Color(to[j])
	return map

func _palette(img: Image) -> Array:
	var counts := {}
	var total := 0
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a < 0.5: continue
			counts[c.to_html(false)] = counts.get(c.to_html(false), 0) + 1
			total += 1
	var keys: Array = counts.keys().filter(func(k): return counts[k] >= total * 0.02)
	keys.sort_custom(func(a, b): return Color(a).get_luminance() < Color(b).get_luminance())
	return keys

func _emerald_dir() -> String:
	return incoming.path_join("eevee_emerald_outdoors/Emerald Outdoor/Emerald Outdoor/Graphics")

func _gen4_dir() -> String:
	return incoming.path_join("eevee_gen4_forest_cave/Pokemon Recruitment Resource Pack/Pokemon Recruitment Resource Pack/Graphics/Tilesets")

## Tile(s) at a 32 px grid position of a doubled sheet, halved to 16 px.
func _cut32(src: Image, cell: Vector2i, size := Vector2i.ONE) -> Image:
	return _halve(src.get_region(Rect2i(cell * 32, size * 32)))

func _map_from(pairs: Dictionary) -> Dictionary:
	var map := {}
	for k in pairs: map[k] = Color(pairs[k])
	return map

func _water_map() -> Dictionary:
	var map := {}
	for k in WATER: map[k] = Color(WATER[k])
	return map

# --- helpers -------------------------------------------------------------------

func _pack_tile(name: String) -> Image:
	var img := Image.new()
	img.load_png_from_buffer(zip.read_file(pack["res://assets/source_0_8_11/tiles/%s.png" % name]))
	img.convert(Image.FORMAT_RGBA8)
	return img

func _load(path: String) -> Image:
	var img := Image.load_from_file(path)
	assert(img != null and not img.is_empty(), "cannot load " + path)
	img.convert(Image.FORMAT_RGBA8)
	return img

func _halve(img: Image) -> Image:
	var out := Image.create(img.get_width() / 2, img.get_height() / 2, false, Image.FORMAT_RGBA8)
	for y in out.get_height():
		for x in out.get_width():
			out.set_pixel(x, y, img.get_pixel(x * 2, y * 2))
	return out

func _remap(img: Image, map: Dictionary) -> Image:
	var out := img.duplicate() as Image
	for y in out.get_height():
		for x in out.get_width():
			var c := out.get_pixel(x, y)
			var key := c.to_html(false)
			if c.a > 0.0 and map.has(key):
				var n: Color = map[key]
				out.set_pixel(x, y, Color(n.r, n.g, n.b, c.a))
	return out

func _save(name: String, img: Image) -> void:
	img.save_png(ProjectSettings.globalize_path(OUT + name + ".png"))
	print("TILE %s %dx%d" % [name, img.get_width(), img.get_height()])
