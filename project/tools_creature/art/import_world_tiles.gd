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
	for pair in [["Waterfall", "waterfall1"], ["Waterfall crest", "waterfall1_top"], ["Waterfall bottom", "waterfall1_bottom"]]:
		_save(pair[1], _remap(_halve(_load(dir.path_join(pair[0] + ".png"))), _water_map()))

## Emerald "Water rock" autotile: 8 frames of a 96x128 RPG Maker autotile; the
## single-tile preview (top-left 32 px) of frames 0, 2, 4, 6 -> 64x16 strip.
func _sea_rock() -> void:
	var src := _load(incoming.path_join("eevee_emerald_outdoors/Emerald Outdoor/Emerald Outdoor/Graphics/Autotiles/Water rock.png"))
	var strip := Image.create(64, 16, false, Image.FORMAT_RGBA8)
	for f in 4:
		strip.blit_rect(_halve(src.get_region(Rect2i(f * 2 * 96, 0, 32, 32))), Rect2i(0, 0, 16, 16), Vector2i(f * 16, 0))
	_save("sea_rock1", _remap(strip, _water_map()))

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
