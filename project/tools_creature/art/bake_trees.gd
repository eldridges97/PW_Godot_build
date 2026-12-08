extends SceneTree
## Lays the renders from make_big_trees.gd and make_props.gd into game art.
##  - Big trees and props (tree_large1_*, prop_*) are base tiles like the Gen 4
##    tree: their footprint (2 rows, W/16 columns) gets that season's green1
##    ground with the shadow darkened into it, so they can stand alone.
##  - Young trees and stumps are one-tile uppers: no ground, the shadow is a
##    see-through dark pool.
## Summer art goes to TILE_OUT, the other seasons to SEASON_OUT/<season>/creature/.
##   -- TREES_DIR PROPS_DIR GREEN_SUMMER GREEN_SPRING GREEN_AUTUMN GREEN_WINTER
##      TAIGA_SUMMER TAIGA_WINTER
## Conifer pieces also get a "<name>_taiga" copy on the taiga's darker ground.
const TILE_OUT := "res://assets/source_0_8_11/tiles/creature/"
const SEASON_OUT := "res://assets/creature_seasons/"
## Pack tiles redrawn (summer art; tree6 also has winter art beside the seasons).
const ART_ROOT := "res://assets/creature_trees/"
const SAND_SHADOW := Color(0.16, 0.1, 0.02)
const SNOW_SHADOW := Color(0.12, 0.18, 0.36)
## Shadow on each season's ground: the ground colour times this (Gen 4 tree's
## summer shadow is its grass at about these ratios).
const SHADE := {
	"summer": Color(0.50, 0.58, 0.90), "spring": Color(0.50, 0.58, 0.90),
	"autumn": Color(0.62, 0.55, 0.50), "winter": Color(0.62, 0.68, 0.76),
}
## Young-tree renders replace the old one-tile temperate tree art.
const YOUNG_AS := {
	"young_oak1": ["tree_oak1", "tree_willow1"], "young_oak2": ["tree_oak2"],
	"young_maple1": ["maple_tree1"], "young_maple2": ["maple_tree2"],
	"young_birch1": ["tree_birch1", "tree_poplar1"], "young_birch2": ["tree_birch2"],
	"young_spruce1": ["tree_spruce1", "taiga_tree1"], "young_spruce2": ["tree_spruce2", "tree_pine1"],
	"palm2": ["palm_tree2"], "palm3": ["palm_tree3"], "palm4": ["palm_tree4"],
	"palm5": ["palm_tree5"], "palm6": ["palm_tree6"],
	"palm7": ["palm_tree7"], "palm8": ["palm_tree8"],
	"cherry1": ["blossom_tree1"], "cherry2": ["blossom_tree2"],
}

const TAIGA := ["tree_large1_spruce1", "tree_large1_spruce2", "tree_large1_spruce3", "prop_log4", "prop_stump1"]

var ground := {}
var taiga := {}

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var seasons := ["summer", "spring", "autumn", "winter"]
	for i in 4:
		var g := Image.load_from_file(a[2 + i])
		g.convert(Image.FORMAT_RGBA8)
		ground[seasons[i]] = g
	for i in 2:
		var g := Image.load_from_file(a[6 + i])
		g.convert(Image.FORMAT_RGBA8)
		taiga["winter" if i == 1 else "summer"] = g
	var made := 0
	for dir in [a[0], a[1]]:
		for file in DirAccess.get_files_at(dir + "/summer"):
			if not file.ends_with(".png") or file.ends_with("_shadow.png"):
				continue
			var name: String = file.get_basename()
			for season in seasons:
				# Spring leaves are summer's; autumn props are summer's too.
				var src: String = season
				if season == "spring" or not FileAccess.file_exists("%s/%s/%s" % [dir, season, file]):
					src = "summer"
				var sprite := Image.load_from_file("%s/%s/%s" % [dir, src, file])
				var shadow := Image.load_from_file("%s/%s/%s_shadow.png" % [dir, src, name])
				sprite.convert(Image.FORMAT_RGBA8); shadow.convert(Image.FORMAT_RGBA8)
				var big := name.begins_with("tree_large1_") or name.begins_with("prop_")
				var out_img := _bake_big(sprite, shadow, season, ground[season]) if big else _bake_upper(sprite, shadow, SAND_SHADOW if name.begins_with("palm") else Color(0.05, 0.16, 0.12))
				if name in TAIGA:
					# The taiga's ground has summer and winter art only.
					var t_img := _bake_big(sprite, shadow, season, taiga["winter" if season == "winter" else "summer"])
					var t_dest: String = (TILE_OUT if season == "summer" else SEASON_OUT + season + "/creature/") + name + "_taiga.png"
					t_img.save_png(ProjectSettings.globalize_path(t_dest))
					made += 1
				# The beach palm (tree6) and the snow-field spruce (tree4).
				if name == "palm1":
					if season == "summer" or season == "winter":
						var pd := ART_ROOT + "tree6.png" if season == "summer" else SEASON_OUT + "winter/tree6.png"
						out_img.save_png(ProjectSettings.globalize_path(pd))
						made += 1
					continue
				if name == "young_spruce1" and season == "winter":
					_bake_upper(sprite, shadow, SNOW_SHADOW).save_png(ProjectSettings.globalize_path(ART_ROOT + "tree4.png"))
					made += 1
				var targets: Array = YOUNG_AS.get(name, [name])
				for t in targets:
					if not big and season == "spring":
						# One-tile art: spring falls back to summer; drop stale spring art.
						var stale := ProjectSettings.globalize_path(SEASON_OUT + "spring/creature/" + t + ".png")
						if FileAccess.file_exists(stale): DirAccess.remove_absolute(stale)
						continue
					var dest: String = (TILE_OUT if season == "summer" else SEASON_OUT + season + "/creature/") + t + ".png"
					DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dest.get_base_dir()))
					out_img.save_png(ProjectSettings.globalize_path(dest))
					made += 1
	print("baked ", made, " images")
	quit()

## Ground under the footprint (bottom 32 rows), darkened by the shadow, then
## the sprite on top.  Short sprites are padded up to the footprint.
## Tree renders are 8-frame sway strips (frames as wide as the shadow): bake
## each frame on its own and lay them side by side again.
func _bake_big(sprite: Image, shadow: Image, season: String, g: Image) -> Image:
	return _per_frame(sprite, shadow, func(sp: Image) -> Image: return _bake_big1(sp, shadow, season, g))

func _bake_upper(sprite: Image, shadow: Image, tint := Color(0.05, 0.16, 0.12)) -> Image:
	return _per_frame(sprite, shadow, func(sp: Image) -> Image: return _bake_upper1(sp, shadow, tint))

func _per_frame(sprite: Image, shadow: Image, bake: Callable) -> Image:
	var fw := shadow.get_width()
	var n := sprite.get_width() / fw
	if n <= 1: return bake.call(sprite)
	var out: Image
	for f in n:
		var one: Image = bake.call(sprite.get_region(Rect2i(f * fw, 0, fw, sprite.get_height())))
		if out == null:
			out = Image.create(fw * n, one.get_height(), false, Image.FORMAT_RGBA8)
		out.blit_rect(one, Rect2i(Vector2i.ZERO, one.get_size()), Vector2i(f * fw, 0))
	return out

func _bake_big1(sprite: Image, shadow: Image, season: String, g: Image) -> Image:
	var w := sprite.get_width()
	var h := maxi(sprite.get_height(), 32)
	var pad := h - sprite.get_height()
	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	out.fill(Color(0, 0, 0, 0))
	var mul: Color = SHADE[season]
	for y in range(h - 32, h):
		for x in w:
			var c := g.get_pixel(x % 16, (y - (h - 32)) % 16)
			var sy := y - pad
			if sy >= 0:
				var s := shadow.get_pixel(x, sy).a
				if s > 0.0:
					var dark := Color(c.r * mul.r, c.g * mul.g, c.b * mul.b)
					c = c.lerp(dark, 1.0 if s > 0.75 else 0.55)
			out.set_pixel(x, y, Color(c.r, c.g, c.b, 1.0))
	for y in sprite.get_height():
		for x in w:
			var p := sprite.get_pixel(x, y)
			if p.a > 0.5:
				out.set_pixel(x, y + pad, p)
	return out

func _bake_upper1(sprite: Image, shadow: Image, tint := Color(0.05, 0.16, 0.12)) -> Image:
	var out := Image.create(sprite.get_width(), sprite.get_height(), false, Image.FORMAT_RGBA8)
	out.fill(Color(0, 0, 0, 0))
	for y in sprite.get_height():
		for x in sprite.get_width():
			var p := sprite.get_pixel(x, y)
			if p.a > 0.5:
				out.set_pixel(x, y, p)
			else:
				var s := shadow.get_pixel(x, y).a
				if s > 0.0:
					out.set_pixel(x, y, Color(tint.r, tint.g, tint.b, 0.42 if s > 0.75 else 0.24))
	return out
