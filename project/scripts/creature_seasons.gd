extends Node

# Creature Game: seasons. Each season lasts SEASON_DAYS in-game days; the last
# TRANSITION_DAYS of every season blend gradually into the next one (leaves
# turning at the end of summer, first snow patches at the end of autumn, snow
# melting at the end of winter, blossoms fading at the end of spring).
# The art is swapped through the art pack's texture switches; the weather reads
# current/next/blend (see random_world_weather.gd).

const TileSheet = preload("res://scripts/tile_sheet.gd")
const SEASONS := ["spring", "summer", "autumn", "winter"]
const SEASON_DAYS := 12
const TRANSITION_DAYS := 2
const DAY_SECONDS := 1440.0
## Blend steps across a transition (each step is a quarter of an in-game day).
const BLEND_STEPS := 8
const TILE_ROOT := "res://assets/source_0_8_11/tiles/"
const SEASON_ROOT := "res://assets/creature_seasons/"
const TILES := ["green1", "green5", "green6", "green7", "green8", "green9", "green10",
	"green11", "green12", "grass2_under", "grass2_over", "grass3_over", "grass4_over",
	"bush1_color", "bush2_color", "tree1", "tree2", "tree4", "tree6", "tree7", "tree8",
	"tree_large1", "tree_large1_color", "flower2", "flower3", "flower4", "flower5",
	"ledge_grass_down", "ledge_grass_left", "ledge_grass_right", "ledge1_down_color",
	"ledge_grass_ramp_color", "ledge_grass_ramp", "ledge1_left", "ledge1_right",
	"ledge1_corner_bl", "ledge1_corner_br", "ledge_grass_inside_tl", "ledge_grass_inside_tr",
	# Our own art (not in the Gen 3 pack): these get proxies of their own.
	"creature/tree_oak1", "creature/tree_oak2", "creature/tree_birch1", "creature/tree_birch2",
	"creature/tree_poplar1", "creature/tree_willow1", "creature/tree_spruce1", "creature/tree_spruce2",
	"creature/tree_pine1", "creature/maple_tree1", "creature/maple_tree2", "creature/taiga_tree1",
	"creature/taiga_green1", "creature/leaves_flower1", "creature/leaves_flower2", "creature/leaves_flower3",
	"creature/lily_flower1", "creature/lily_flower2", "creature/reed_flower1", "creature/reed_flower2",
	# Gen 4 style big trees, fallen trees and stumps.
	"creature/tree_large1_oak1", "creature/tree_large1_oak2", "creature/tree_large1_maple1",
	"creature/tree_large1_maple2", "creature/tree_large1_maple3", "creature/tree_large1_birch1",
	"creature/tree_large1_birch2", "creature/tree_large1_birch3", "creature/tree_large1_spruce1",
	"creature/tree_large1_spruce2", "creature/tree_large1_spruce3", "creature/prop_log1",
	"creature/prop_log2", "creature/prop_log3", "creature/prop_log4", "creature/prop_log5",
	"creature/prop_stump1", "creature/prop_uprooted1", "creature/stump_oak1",
	"creature/stump_mossy1", "creature/stump_birch1", "creature/stump_spruce1",
	"creature/stump_snapped1", "creature/tree_large1_spruce1_taiga", "creature/tree_large1_spruce2_taiga", "creature/tree_large1_spruce3_taiga", "creature/prop_log4_taiga", "creature/prop_stump1_taiga",
	"creature/palm_tree2", "creature/palm_tree3", "creature/palm_tree4",
	"creature/palm_tree5", "creature/palm_tree6",
	"creature/palm_tree7", "creature/palm_tree8",
	"creature/blossom_tree1", "creature/blossom_tree2"]
## Summer art that replaces a tile's own (the beach palm tree6, the snowy spruce
## tree4, no fallen leaves outside autumn): ART_ROOT + tile name + ".png".
const ART_ROOT := "res://assets/creature_trees/"
const TextureSwitch = preload("res://scripts/gen3_texture.gd")
## Proxies for seasonal tiles that are not in the Gen 3 pack, and their own art.
static var own_proxies := {}
static var own_base := {}
const FLOWERS := ["flower2", "flower3", "flower4", "flower5"]
## Each year in winter the buried flowers re-seed: some come back in the same
## spot, some a step or two away, some die off, and a few spread; colours can
## change between generations.
const FLOWER_STAY := 0.45
const FLOWER_MOVE := 0.40
const FLOWER_SPREAD := 0.14
const FLOWER_NEW_COLOR := 0.4
const FLOWER_RECORD := "creature_flowers"
const GROUND := ["green1", "green5", "green6", "green7", "green8", "green9", "green10",
	"green11", "green12", "grass2_under", "ledge_grass_down", "ledge_grass_left",
	"ledge_grass_right", "ledge1_down_color", "ledge_grass_ramp_color", "ledge_grass_ramp", "ledge1_left", "ledge1_right",
	"ledge1_corner_bl", "ledge1_corner_br", "ledge_grass_inside_tl", "ledge_grass_inside_tr",
	"creature/taiga_green1"]

## The season in force; other scripts read these.
static var current := "spring"
static var next := "summer"
## 0 = fully `current`, 1 = fully `next` (only during the last days of a season).
static var blend := 0.0
static var day_of_season := 1
## -1 follows the calendar; 0-3 forces a season (test overlay).
static var forced := -1
## Creature Game: the loaded island's climate (island_recipe.gd): "frozen" is
## always winter, "tropical" always summer, "" follows the calendar.
static var island_climate := ""

static func climate_season() -> int:
	if forced >= 0: return forced
	match island_climate:
		"frozen": return 3
		"tropical": return 1
	return -1

var world: Node
var shown_key := ""
var shown_season := ""
var image_cache := {}
var regrow_running := false
## One image per seasonal tile, updated in place at every blend step so nothing
## has to be rebuilt (the GPU texture stays the same, only its pixels change).
static var live := {}
## Blend work in progress: spread over frames so a step never stalls the game.
var job_tiles: Array = []
var job := {}
var job_rebuild := false
var job_tree_changed := false
var masks := {}
const FRAME_BUDGET_USEC := 3000

func configure(owner_world: Node) -> void:
	world = owner_world

## Creature Game: called before a world's tiles are first placed. Each seasonal
## tile gets its live image now (showing the season of `elapsed`), so the first
## season change after arriving only repaints pixels instead of placing every
## tile of the world again (that took about 10 seconds after loading).
static func install_live(elapsed: float) -> void:
	var overhaul = load("res://scripts/gen3_overhaul.gd")
	var info := calendar(elapsed)
	var fixed := climate_season()
	var season := String(info.season) if fixed < 0 else String(SEASONS[fixed])
	var fresh_proxies := own_proxies.size()
	for tile_name in TILES:
		var path: String = TILE_ROOT + tile_name + ".png"
		var proxy = _proxy(path, overhaul)
		if proxy == null:
			continue
		var source: Texture2D = null
		if GroundArt.active() and tile_name in GroundArt.SEASONAL:
			source = GroundArt.season_art(tile_name, season)
		elif season != "summer" and ResourceLoader.exists(SEASON_ROOT + season + "/" + tile_name + ".png"):
			source = load(SEASON_ROOT + season + "/" + tile_name + ".png")
		if source == null:
			source = _summer_texture(path, tile_name, overhaul)
		if source == null:
			continue
		var image := source.get_image()
		if image == null:
			continue
		image = image.duplicate()
		if image.is_compressed(): image.decompress()
		image.convert(Image.FORMAT_RGBA8)
		var texture: ImageTexture = live.get(tile_name)
		if texture != null and Vector2i(texture.get_size()) == image.get_size():
			texture.update(image)
		else:
			texture = ImageTexture.create_from_image(image)
			live[tile_name] = texture
		if proxy.get("current") != texture:
			proxy.use(texture)
	GroundArt.show_season(season, season, 0.0)
	# New proxies: drop any art cached before they took over their paths.
	if own_proxies.size() != fresh_proxies:
		load("res://scripts/source_world_data.gd")._texture_cache.clear()

## The proxy a seasonal tile draws through: the Gen 3 pack's, or one of our own
## (made the first time, so the season art can be swapped in the same way).
static func _proxy(path: String, overhaul) -> Variant:
	var proxy = overhaul.proxies.get(path)
	if proxy != null:
		return proxy
	if own_proxies.has(path):
		return own_proxies[path]
	if not ResourceLoader.exists(path):
		return null
	var original: Texture2D = load(path)
	proxy = TextureSwitch.new()
	proxy.use(original)
	proxy.take_over_path(path)
	own_proxies[path] = proxy
	own_base[path] = original
	return proxy

## A tile's summer art: our replacement if there is one, else the pack's (or
## the base game's with the pack off), else our own tile's.
static func _summer_texture(path: String, tile_name: String, overhaul) -> Texture2D:
	var replaced := ART_ROOT + tile_name + ".png"
	if ResourceLoader.exists(replaced):
		return load(replaced)
	if own_base.has(path):
		return own_base[path]
	return overhaul.replacements.get(path) if overhaul.enabled else overhaul.baseline.get(path)

static func calendar(elapsed: float) -> Dictionary:
	var days := elapsed / DAY_SECONDS
	var day := int(floor(days))
	var index := posmod(day / SEASON_DAYS, SEASONS.size())
	var into := days - float(day - posmod(day, SEASON_DAYS))
	var mix := clampf((into - float(SEASON_DAYS - TRANSITION_DAYS)) / float(TRANSITION_DAYS), 0.0, 1.0)
	return {
		"season": SEASONS[index],
		"next": SEASONS[(index + 1) % SEASONS.size()],
		"blend": mix,
		"day": posmod(day, SEASON_DAYS) + 1,
	}

## Seconds of world time at the start of the current season's transition.
static func transition_start(elapsed: float) -> float:
	var day := int(floor(elapsed / DAY_SECONDS))
	var season_start := day - posmod(day, SEASON_DAYS)
	return float(season_start + SEASON_DAYS - TRANSITION_DAYS) * DAY_SECONDS

func _process(_delta: float) -> void:
	if world == null or not is_instance_valid(world):
		return
	if not bool(world.get("generated")):
		if world.get("exact_world") == null:
			_drop_flood() # island freed (crossing): see _check_flood
		return
	var info: Dictionary
	var fixed := climate_season()
	if fixed >= 0:
		info = {"season": SEASONS[fixed], "next": SEASONS[(fixed + 1) % 4], "blend": 0.0, "day": 1}
	else:
		info = calendar(float(world.get("world_elapsed_seconds")))
	current = String(info.season)
	next = String(info.next)
	day_of_season = int(info.day)
	var step := int(round(float(info.blend) * BLEND_STEPS))
	blend = float(step) / BLEND_STEPS
	var key := "%s>%s@%d" % [current, next, step]
	_run_job()
	_run_fringes()
	_check_regrow()
	_check_flood()
	if key == shown_key:
		return
	var first := shown_key.is_empty()
	_start_job(current, next, blend, step)
	shown_key = key
	if not first and world.has_signal("world_message"):
		if current != shown_season and step == 0:
			world.emit_signal("world_message", "%s has arrived." % current.to_upper())
		elif step == 1:
			world.emit_signal("world_message", _turning_message(current, next))
	shown_season = current

func _check_regrow() -> void:
	if current != "winter" or regrow_running:
		return
	# Not while a save is being restored (the saved flowers and the record of
	# this year's re-seeding are put back then), and only once play is on.
	if bool(world.get("restoring_saved_tiles")) or not bool(world.get("gameplay_enabled")):
		return
	var year := int(floor(float(world.get("world_elapsed_seconds")) / DAY_SECONDS / float(SEASON_DAYS * SEASONS.size())))
	var record = world.get("source_interior_mutations").get(FLOWER_RECORD, {})
	if record is Dictionary and int(record.get("year", -999)) == year:
		return
	var progress = world.get("event_progress")
	if progress is Dictionary and int(progress.get(FLOWER_RECORD + "_year", -999)) == year:
		return
	_regrow_flowers(year)

func _turning_message(from: String, to: String) -> String:
	match to:
		"autumn": return "The leaves are starting to turn."
		"winter": return "There's a chill in the air. Snow is on the way."
		"spring": return "The snow is starting to melt."
		"summer": return "The blossoms are fading. Summer is near."
	return "The season is changing."

func _season_texture(season: String, tile_name: String, overhaul) -> Texture2D:
	var path: String = TILE_ROOT + tile_name + ".png"
	# Creature Game: the Gen 4-5 ground has its own season palettes (Dec 9).
	if GroundArt.active() and tile_name in GroundArt.SEASONAL:
		return GroundArt.season_art(tile_name, season)
	if season != "summer":
		var seasonal: String = SEASON_ROOT + season + "/" + tile_name + ".png"
		if ResourceLoader.exists(seasonal):
			return load(seasonal)
	return _summer_texture(path, tile_name, overhaul)

func _image(texture: Texture2D) -> Image:
	if texture == null:
		return null
	var key := texture.get_instance_id()
	if not image_cache.has(key):
		var image := texture.get_image()
		if image != null:
			image = image.duplicate()
			if image.is_compressed(): image.decompress()
			image.convert(Image.FORMAT_RGBA8)
		image_cache[key] = image
	return image_cache[key]

## Stable per-pixel threshold; frames of an animation strip share it (x % 16)
## so a swaying leaf does not flicker between seasons.
static func _noise(x: int, y: int) -> float:
	var px := x % 16
	return float(posmod((px * 73 + y * 151 + (px * y) * 31) ^ (y * 7), 97)) / 97.0

## Mask of the pixels already changed at this step (alpha 255), cached per size.
func _mask(size: Vector2i, step: int) -> Image:
	var key := "%dx%d@%d" % [size.x, size.y, step]
	if masks.has(key):
		return masks[key]
	var threshold := float(step) / BLEND_STEPS
	var mask := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	mask.fill(Color(0, 0, 0, 0))
	for y in range(size.y):
		for x in range(size.x):
			if _noise(x, y) < threshold:
				mask.set_pixel(x, y, Color(1, 1, 1, 1))
	masks[key] = mask
	return mask

## Mixes two seasons' art. Ground between two snow-free seasons fades evenly;
## everything else changes in scattered pixels (single leaves turning, snow
## settling or melting in patches). Flowers into or out of winter: the snow
## settles on the ground first and buries them last; in spring the ground thaws
## first and the new shoots come up after it.
func _blend(a: Texture2D, b: Texture2D, t: float, step: int, tile_name: String, involves_winter: bool, ground_a: Image, ground_b: Image) -> Image:
	var ia := _image(a)
	var ib := _image(b)
	if ia == null:
		return ib
	if ib == null or t <= 0.0:
		return ia
	if ia.get_size() != ib.get_size():
		return ia if t < 0.5 else ib
	if t >= 1.0:
		return ib
	var smooth := (tile_name in GROUND or tile_name in FLOWERS) and not involves_winter
	var plants := tile_name in FLOWERS and involves_winter and ground_a != null and ground_b != null
	if not smooth and not plants:
		var mixed := ia.duplicate() as Image
		mixed.blit_rect_mask(ib, _mask(ib.get_size(), step), Rect2i(Vector2i.ZERO, ib.get_size()), Vector2i.ZERO)
		return mixed
	var out := Image.create(ia.get_width(), ia.get_height(), false, Image.FORMAT_RGBA8)
	var plant_t := clampf((t - 0.4) / 0.6, 0.0, 1.0)
	for y in range(ia.get_height()):
		for x in range(ia.get_width()):
			var ca := ia.get_pixel(x, y)
			var cb := ib.get_pixel(x, y)
			if smooth:
				out.set_pixel(x, y, ca.lerp(cb, t))
				continue
			var fnoise := _noise(x, y)
			var gax := ground_a.get_pixel(x % 16, y)
			var gbx := ground_b.get_pixel(x % 16, y)
			var plant := not ca.is_equal_approx(gax) or not cb.is_equal_approx(gbx)
			if not plant:
				out.set_pixel(x, y, cb if fnoise < t else ca)
			elif fnoise < plant_t:
				out.set_pixel(x, y, cb)
			elif not ca.is_equal_approx(gax):
				out.set_pixel(x, y, ca)
			else:
				out.set_pixel(x, y, gbx if fnoise < t else ca)
	return out

func _start_job(from: String, to: String, t: float, step: int) -> void:
	var overhaul = load("res://scripts/gen3_overhaul.gd")
	job = {"from": from, "to": to, "t": t, "step": step,
		"winter": from == "winter" or to == "winter",
		"ground_a": _image(_season_texture(from, "green1", overhaul)),
		"ground_b": _image(_season_texture(to, "green1", overhaul))}
	job_tiles = TILES.duplicate()
	job["started"] = Time.get_ticks_msec()
	# A step that interrupts an unfinished one keeps its pending rebuild.
	job_rebuild = job_rebuild or live.is_empty()

func _run_job() -> void:
	if job_tiles.is_empty():
		return
	var overhaul = load("res://scripts/gen3_overhaul.gd")
	var started := Time.get_ticks_usec()
	while not job_tiles.is_empty() and Time.get_ticks_usec() - started < FRAME_BUDGET_USEC:
		var tile_name := String(job_tiles.pop_back())
		var path: String = TILE_ROOT + tile_name + ".png"
		var proxy = _proxy(path, overhaul)
		if proxy == null:
			continue
		var a := _season_texture(String(job.from), tile_name, overhaul)
		var b := _season_texture(String(job.to), tile_name, overhaul)
		var art := _blend(a, b, float(job.t), int(job.step), tile_name, bool(job.winter), job.ground_a, job.ground_b)
		if art == null:
			continue
		var texture: ImageTexture = live.get(tile_name)
		if texture != null and Vector2i(texture.get_size()) == art.get_size():
			texture.update(art)
			if not TileSheet.refresh(texture):
				job_rebuild = true
		else:
			texture = ImageTexture.create_from_image(art)
			live[tile_name] = texture
			job_rebuild = true
		if proxy.get("current") != texture:
			proxy.use(texture)
			job_rebuild = true
		if tile_name.begins_with("tree_large1"):
			job_tree_changed = true
	if job_tiles.is_empty():
		_finish_job()

## [stream, key] of shore fringe textures still to redo after a season step.
var fringe_queue: Array = []

func _run_fringes() -> void:
	if fringe_queue.is_empty():
		return
	var started := Time.get_ticks_usec()
	while not fringe_queue.is_empty() and Time.get_ticks_usec() - started < FRAME_BUDGET_USEC:
		var item: Array = fringe_queue.pop_back()
		if is_instance_valid(item[0]):
			item[0].refresh_fringe(item[1])

func _finish_job() -> void:
	GroundArt.show_season(String(job.from), String(job.to), float(job.t))
	var terrain = load("res://scripts/source_world_data.gd")
	var streams := []
	for stream_path in ["GroundLayer/ExactBaseTileStream", "DecorLayer/ExactUpperTileStream"]:
		var stream = world.get_node_or_null(stream_path)
		if stream != null:
			streams.append(stream)
	if job_rebuild:
		# First time (or an image changed size): derived art, shared tile sheets
		# and cached draw recipes are rebuilt from the new pictures.
		terrain._texture_cache.clear()
		for stream in streams:
			for cache in ["render_spec_cache", "cell_recipe_cache", "recipe_groups"]:
				var value = stream.get(cache)
				if value is Dictionary:
					value.clear()
		TileSheet.generation += 1
	else:
		# The big tree's art with its backdrop cleared is a copy: redo it in place.
		if job_tree_changed:
			var derived = terrain._texture_cache.get("tree_large1_color")
			var tree_proxy = load("res://scripts/gen3_overhaul.gd").proxies.get(TILE_ROOT + "tree_large1_color.png")
			if derived is ImageTexture and tree_proxy != null:
				var fresh = terrain._clear_connected_tree_backdrop(tree_proxy, "tree_large1_color")
				if fresh is Texture2D and Vector2i(fresh.get_size()) == Vector2i(derived.get_size()):
					var fresh_image: Image = fresh.get_image()
					GroundArt.fix_tree_image(fresh_image, "tree_large1_color")
					derived.update(fresh_image)
					TileSheet.refresh(derived)
					AreaPaintLayer.refresh_cuts()
		# Shore fringes are redone a few per frame (_run_fringes).
		fringe_queue = []
		for stream in streams:
			if stream.has_method("fringe_keys"):
				for key in stream.fringe_keys():
					fringe_queue.append([stream, key])
	print("Creature timing: season art %s>%s applied in %d ms (full rebuild: %s)" % [job.from, job.to, Time.get_ticks_msec() - int(job.get("started", 0)), str(job_rebuild)])
	job_rebuild = false
	job_tree_changed = false
	var canopy = world.get_node_or_null("TreeCanopyOverlay")
	if canopy != null:
		canopy.queue_redraw()

## Re-seeds every flower in the world (once per winter, under the snow, so
## nothing visibly jumps). Changes are stored like other tile edits so they
## survive saving and loading.
func _regrow_flowers(year: int) -> void:
	var exact = world.get("exact_world")
	if exact == null:
		return
	regrow_running = true
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("creature_flowers_%d_%s" % [year, str(exact.spawn_cell)])
	var mutations: Dictionary = world.get("source_interior_mutations")
	var farms = world.get("source_plant_farms")
	var flowers: Array = []
	var started := Time.get_ticks_usec()
	for tile in exact.tile_list():
		if Time.get_ticks_usec() - started >= 3000:
			await get_tree().process_frame
			if not is_instance_valid(world) or world.get("exact_world") != exact:
				regrow_running = false
				return
			started = Time.get_ticks_usec()
		if tile.name in FLOWERS and tile.name_upper.is_empty():
			flowers.append(tile)
	var claimed := {}
	var changed := 0
	for tile in flowers:
		if Time.get_ticks_usec() - started >= 3000:
			if not SourceTile.resident_changed_cells.is_empty():
				world.call("_refresh_exact_tile_streams")
			await get_tree().process_frame
			if not is_instance_valid(world) or world.get("exact_world") != exact:
				regrow_running = false
				return
			started = Time.get_ticks_usec()
		var cell: Vector2i = tile.position / 16
		if claimed.has(cell) or not (tile.name in FLOWERS):
			continue
		var ground := _flower_ground(exact, cell)
		var color: String = tile.name if rng.randf() >= FLOWER_NEW_COLOR else String(FLOWERS[rng.randi() % FLOWERS.size()])
		var roll := rng.randf()
		if roll < FLOWER_STAY:
			changed += _set_flower_tile(tile, color, mutations)
			claimed[cell] = true
		elif roll < FLOWER_STAY + FLOWER_MOVE:
			var target = _free_spot(exact, cell, ground, claimed, mutations, farms, rng)
			if target == null:
				changed += _set_flower_tile(tile, color, mutations)
				claimed[cell] = true
			else:
				changed += _set_flower_tile(tile, ground, mutations)
				changed += _set_flower_tile(target, color, mutations)
				claimed[target.position / 16] = true
		else:
			changed += _set_flower_tile(tile, ground, mutations)
		if rng.randf() < FLOWER_SPREAD:
			var sprout = _free_spot(exact, cell, ground, claimed, mutations, farms, rng)
			if sprout != null:
				changed += _set_flower_tile(sprout, String(FLOWERS[rng.randi() % FLOWERS.size()]), mutations)
				claimed[sprout.position / 16] = true
	mutations[FLOWER_RECORD] = {"kind": "CREATURE_FLOWERS", "year": year}
	var progress = world.get("event_progress")
	if progress is Dictionary:
		progress[FLOWER_RECORD + "_year"] = year
	if changed > 0:
		world.call("_refresh_exact_tile_streams")
	print("Creature flowers: year %d, %d flowers, %d tiles changed" % [year, flowers.size(), changed])
	regrow_running = false

## The grass a flower grows in (what is left when it moves away).
func _flower_ground(exact, cell: Vector2i) -> String:
	var counts := {}
	for direction in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		var near = exact.tile_at(cell + direction)
		if near != null and near.name_upper.is_empty() and String(near.name).begins_with("green"):
			counts[near.name] = int(counts.get(near.name, 0)) + 1
	var best := "green1"
	var most := 0
	for ground_name in counts:
		if int(counts[ground_name]) > most:
			most = int(counts[ground_name])
			best = String(ground_name)
	return best

func _free_spot(exact, cell: Vector2i, ground: String, claimed: Dictionary, mutations: Dictionary, farms, rng: RandomNumberGenerator):
	for attempt in range(8):
		var offset := Vector2i(rng.randi_range(-2, 2), rng.randi_range(-2, 2))
		if offset == Vector2i.ZERO:
			continue
		var spot := cell + offset
		if claimed.has(spot):
			continue
		var tile = exact.tile_at(spot)
		if tile == null or tile.name != ground or not tile.name_upper.is_empty() or tile.is_solid or tile.is_ledge or tile.is_water or not tile.has_item.is_empty():
			continue
		var key := "%d,%d" % [spot.x, spot.y]
		var existing = mutations.get(key)
		if existing is Dictionary and (String(existing.get("kind", "")) != "TILE_NAMES" or existing.has("dig_item")):
			continue
		if farms is Dictionary and farms.has(key):
			continue
		return tile
	return null

func _set_flower_tile(tile, tile_name: String, mutations: Dictionary) -> int:
	if tile.name == tile_name:
		return 0
	tile.set_names(tile_name, "")
	var cell: Vector2i = tile.position / 16
	mutations["%d,%d" % [cell.x, cell.y]] = {"kind": "TILE_NAMES", "base": tile_name, "upper": ""}
	return 1

# --- Spring floods ------------------------------------------------------------
# Rivers rise in spring (creature_floods.gd picks the cells). The flood is not
# saved: a game loaded in spring floods again, and the drained banks are simply
# the generated ones. Work is spread over frames like the flower re-seeding.

const Floods = preload("res://scripts/creature_floods.gd")
## Switched off Dec 8 (the user's call): the rise kept causing trouble (choppy
## arrivals, long planning frames, map rebuilds, and it held a whole old
## island in memory) for a small visual touch. Nothing is saved, so turning
## it back on needs no save changes.
const RIVER_FLOODS := false
## Cells changed per batch before the shores and streams are refreshed: at
## most this many, and fewer when redrawing them is slow. Redrawing a cell
## costs about 0.4 ms on PC (several times that on a phone), so a fixed batch
## of 160 held frames at 80-100 ms on PC while a new island's rivers rose in
## spring, right after arriving. The batch is sized from the measured cost so
## a frame spends about FLOOD_FRAME_USEC on it.
const FLOOD_BATCH := 160
const FLOOD_FRAME_USEC := 5000
const FLOOD_FRAME_USEC_MOBILE := 2000
var flood_cell_usec := 400.0

## Rising and draining during play go one 16x16 block per step with a rest
## after each: the engine redraws the whole block for any change in it, and
## that cost (not counted in flood_cell_usec) came on top every frame, so a
## season change held a phone at 30-60 ms frames for seconds. Now the rivers
## move over several seconds instead and each frame pays for one block at most.
const FLOOD_BLOCK_REST_MSEC := 40
const FLOOD_BLOCK_REST_MSEC_MOBILE := 140
var flood_rest_until_ms := 0

static func _block_of(cell: Vector2i) -> Vector2i:
	return Vector2i(cell.x >> 4, cell.y >> 4)

func _flood_rest() -> void:
	flood_rest_until_ms = Time.get_ticks_msec() + (FLOOD_BLOCK_REST_MSEC_MOBILE if OS.has_feature("mobile") else FLOOD_BLOCK_REST_MSEC)

func _flood_batch() -> int:
	var budget := FLOOD_FRAME_USEC_MOBILE if OS.has_feature("mobile") else FLOOD_FRAME_USEC
	return clampi(int(budget / maxf(flood_cell_usec, 1.0)), 2, FLOOD_BATCH)
## Cells this close to the player wait until the player has moved away.
const FLOOD_CLEAR := 2

var flood_world = null
## cell -> [old base, old upper, old route, new base] of every flooded cell.
var flood_cells := {}
## "" idle, "scan", "rise", "drain".
var flood_mode := ""
var flood_list: Array = []
var flood_index := 0
var flood_rivers: Array[Vector2i] = []
var flood_bridges: Array[Vector2i] = []
var flood_plan := {}
## Working out which cells flood took one 80-100 ms frame on PC (several
## hundred on a phone): it runs on a worker thread ("plan" mode).
var flood_plan_task := -1
var flood_plan_result := {}
var flood_waiting: Array = []
var flood_retry_ms := 0
var flood_route: SourceRoute = null
var flood_announce := false

func _drop_flood() -> void:
	if flood_world == null:
		return
	_flood_plan_wait()
	flood_world = null
	flood_cells = {}
	flood_list = []
	flood_waiting = []
	flood_rivers = []
	flood_bridges = []
	flood_plan = {}
	flood_plan_result = {}
	flood_route = null
	flood_mode = ""

func _check_flood() -> void:
	if not RIVER_FLOODS:
		_drop_flood()
		return
	var exact = world.get("exact_world")
	if exact == null:
		# The island was freed (a crossing builds the next one): let go of it.
		# Holding it here kept a whole island's tiles alive until the next
		# crossing (Dec 8: ~1.5 GB extra after a size-4 island).
		_drop_flood()
		return
	if exact != flood_world:
		# A newly loaded world starts dry (its tiles are the generated ones).
		flood_world = exact
		_flood_plan_wait()
		flood_cells = {}
		# Already under water from the start (see preflood).
		# (get_meta with a null default still errors when the key is missing)
		var pre = world.get_meta("creature_preflood") if world.has_meta("creature_preflood") else null
		if pre is Array and pre[0] == exact:
			flood_cells = pre[1]
			world.remove_meta("creature_preflood")
		flood_mode = ""
		flood_waiting = []
	if bool(world.get("restoring_saved_tiles")) or not bool(world.get("gameplay_enabled")):
		return
	# Right after a crossing the island is still being finished (Pokemon,
	# dig sites, far tiles): the rivers rise once that is done, not on top
	# of it (together they made the first seconds choppy on phones).
	if bool(world.get("arrival_finishing")):
		return
	var spring := current == "spring"
	if flood_mode == "":
		if spring and flood_cells.is_empty():
			flood_mode = "scan"
			flood_announce = not shown_season.is_empty() and shown_season != "spring"
			flood_list = exact.tile_list()
			flood_index = 0
			flood_rivers = []
			flood_bridges = []
		elif spring and not flood_waiting.is_empty() and Time.get_ticks_msec() >= flood_retry_ms:
			flood_mode = "rise"
			flood_list = flood_waiting
			flood_waiting = []
			flood_index = 0
		elif not spring and not flood_cells.is_empty():
			flood_mode = "drain"
			flood_list = _by_block(flood_cells.keys())
			flood_index = 0
			flood_waiting = []
			_flood_message("The rivers are falling back.")
		else:
			return
	# Spring ended while still rising (or came back while draining): turn round.
	if flood_mode in ["scan", "rise"] and not spring:
		flood_mode = ""
		return
	if flood_mode == "drain" and spring:
		flood_mode = ""
		return
	if flood_mode in ["rise", "drain"] and Time.get_ticks_msec() < flood_rest_until_ms:
		return
	var started := Time.get_ticks_usec()
	match flood_mode:
		"scan": _flood_scan(exact, started)
		"plan": _flood_plan_check()
		"rise": _flood_rise(exact, started)
		"drain": _flood_drain(exact, started)

func _flood_scan(exact, started: int) -> void:
	while flood_index < flood_list.size() and Time.get_ticks_usec() - started < FRAME_BUDGET_USEC:
		var tile = flood_list[flood_index]
		flood_index += 1
		Floods.scan(tile, flood_rivers, flood_bridges)
		if flood_route == null and Floods.is_river(tile):
			flood_route = tile.route_belongs_to
	if flood_index < flood_list.size():
		return
	var skip := {}
	for cell in world.get("built_structures"):
		skip[cell] = true
	for table in [world.get("source_interior_mutations"), world.get("source_plant_farms")]:
		if table is Dictionary:
			for key in table:
				var parts := String(key).split(",")
				if parts.size() == 2 and parts[0].is_valid_int() and parts[1].is_valid_int():
					skip[Vector2i(int(parts[0]), int(parts[1]))] = true
	var tiles: Dictionary = exact.tiles
	var rivers := flood_rivers
	var bridges := flood_bridges
	flood_plan_result = {}
	flood_plan_task = WorkerThreadPool.add_task(func():
		flood_plan_result = Floods.plan_from(tiles, rivers, bridges, skip))
	flood_mode = "plan"

## A new island (or a new game) in spring starts with its rivers already up:
## the flood is put into the tiles before they are drawn, so nothing has to
## be redrawn during play. Rising during play redraws every flooded cell,
## which on arrival on a phone meant seconds of choppy frames.
static func preflood(world) -> void:
	if not RIVER_FLOODS:
		return
	var exact = world.exact_world
	if exact == null:
		return
	var fixed := climate_season()
	var season: String = SEASONS[fixed] if fixed >= 0 else String(calendar(float(world.world_elapsed_seconds)).season)
	if season != "spring":
		return
	var started := Time.get_ticks_msec()
	var rivers: Array[Vector2i] = []
	var bridges: Array[Vector2i] = []
	var route: SourceRoute = null
	for tile in exact.tiles.values():
		Floods.scan(tile, rivers, bridges)
		if route == null and Floods.is_river(tile):
			route = tile.route_belongs_to
	if rivers.is_empty():
		return
	# Not under the player's feet.
	var skip := {}
	var player_cell: Vector2i = world._player_cell()
	for y in range(-FLOOD_CLEAR, FLOOD_CLEAR + 1):
		for x in range(-FLOOD_CLEAR, FLOOD_CLEAR + 1):
			skip[player_cell + Vector2i(x, y)] = true
	var plan := Floods.plan_from(exact.tiles, rivers, bridges, skip)
	var before := Floods.apply(exact.tiles, plan, route)
	var cells := {}
	var changed: Array[Vector2i] = []
	for cell in before:
		var was: Array = before[cell]
		cells[cell] = [was[0], was[1], was[2], String(plan[cell])]
		changed.append(cell)
	world._recoastify_exact_cells(changed)
	world.set_meta("creature_preflood", [exact, cells])
	print("Creature floods: %d cells flooded before drawing (%d ms)" % [cells.size(), Time.get_ticks_msec() - started])

## Cells sorted block by block (the tile layers redraw a whole 16x16 block for
## any change in it): a batch then touches one or two blocks, not dozens
## spread along every river, which cost far more than the cells themselves.
static func _by_block(cells: Array) -> Array:
	var sorted := cells.duplicate()
	sorted.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var ba := Vector2i(a.x >> 4, a.y >> 4)
		var bb := Vector2i(b.x >> 4, b.y >> 4)
		if ba != bb:
			return ba.y < bb.y or (ba.y == bb.y and ba.x < bb.x)
		return a.y < b.y or (a.y == b.y and a.x < b.x))
	return sorted

func _flood_plan_wait() -> void:
	if flood_plan_task >= 0:
		WorkerThreadPool.wait_for_task_completion(flood_plan_task)
		flood_plan_task = -1

func _flood_plan_check() -> void:
	if flood_plan_task >= 0 and not WorkerThreadPool.is_task_completed(flood_plan_task):
		return
	_flood_plan_wait()
	flood_plan = flood_plan_result
	flood_plan_result = {}
	flood_list = _by_block(flood_plan.keys())
	flood_index = 0
	flood_mode = "rise"
	if not flood_list.is_empty() and flood_announce:
		_flood_message("The spring melt has the rivers rising!")

## Cells with a Pokemon or an egg on them (they wait to go under water).
func _flood_occupied() -> Dictionary:
	var occupied := {}
	var wild = world.get("wild_pokemon")
	if wild is Dictionary:
		for id in wild:
			if wild[id] is Dictionary and wild[id].has("cell"):
				occupied[wild[id].cell] = true
	for table_name in ["deployed_pokemon", "wild_eggs"]:
		var table = world.get(table_name)
		if table is Dictionary:
			for cell in table:
				if cell is Vector2i:
					occupied[cell] = true
	return occupied

func _flood_rise(exact, started: int) -> void:
	var player_cell: Vector2i = world.call("_player_cell")
	var occupied := _flood_occupied()
	var changed: Array[Vector2i] = []
	var batch := _flood_batch()
	var block := Vector2i(-999999, -999999)
	while flood_index < flood_list.size() and changed.size() < batch \
			and Time.get_ticks_usec() - started < FRAME_BUDGET_USEC:
		var cell: Vector2i = flood_list[flood_index]
		if not changed.is_empty() and _block_of(cell) != block:
			break
		flood_index += 1
		var target := String(flood_plan.get(cell, ""))
		var tile = exact.tile_at(cell)
		if target.is_empty() or tile == null or flood_cells.has(cell) or not Floods.still_fits(tile, target):
			continue
		if occupied.has(cell) or (absi(cell.x - player_cell.x) <= FLOOD_CLEAR and absi(cell.y - player_cell.y) <= FLOOD_CLEAR):
			flood_waiting.append(cell)
			continue
		flood_cells[cell] = [tile.name, tile.name_upper, tile.route_belongs_to, target]
		tile.set_names(target, "")
		if target == "water2":
			tile.route_belongs_to = flood_route
		changed.append(cell)
		block = _block_of(cell)
	_flood_refresh(changed)
	if not changed.is_empty():
		_flood_rest()
	if flood_index >= flood_list.size():
		flood_mode = ""
		flood_retry_ms = Time.get_ticks_msec() + 1000
		if flood_list.size() == flood_plan.size():
			print("Creature floods: %d cells flooded, %d waiting for the player to move" % [flood_cells.size(), flood_waiting.size()])

func _flood_drain(exact, started: int) -> void:
	var changed: Array[Vector2i] = []
	var batch := _flood_batch()
	var block := Vector2i(-999999, -999999)
	while flood_index < flood_list.size() and changed.size() < batch \
			and Time.get_ticks_usec() - started < FRAME_BUDGET_USEC:
		var cell: Vector2i = flood_list[flood_index]
		if not changed.is_empty() and _block_of(cell) != block:
			break
		flood_index += 1
		var before: Array = flood_cells.get(cell, [])
		flood_cells.erase(cell)
		var tile = exact.tile_at(cell)
		# Left alone if something else changed it while it was flooded.
		if before.is_empty() or tile == null or tile.name != String(before[3]) or not tile.name_upper.is_empty():
			continue
		tile.set_names(String(before[0]), String(before[1]))
		tile.route_belongs_to = before[2]
		changed.append(cell)
		block = _block_of(cell)
	_flood_refresh(changed)
	if not changed.is_empty():
		_flood_rest()
	if flood_index >= flood_list.size():
		flood_mode = ""
		flood_cells = {}
		print("Creature floods: rivers drained")

func _flood_refresh(changed: Array[Vector2i]) -> void:
	if changed.is_empty():
		return
	var started := Time.get_ticks_usec()
	world.call("_recoastify_exact_cells", changed)
	world.call("_refresh_exact_tile_streams")
	# Running average of the cost per cell (layers redraw their neighbours too).
	var per_cell := float(Time.get_ticks_usec() - started) / changed.size()
	flood_cell_usec = lerpf(flood_cell_usec, per_cell, 0.3)

func _flood_message(text: String) -> void:
	if world.has_signal("world_message"):
		world.emit_signal("world_message", text)
