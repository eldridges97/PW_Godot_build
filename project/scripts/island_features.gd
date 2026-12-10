extends RefCounted

## Creature Game: island-type features added to the generated land before the
## ocean is filled (see island_recipe.gd):
## - sea channels that split an archipelago into several islands (some joined
##   by a sand spit, some only by sea; mountains are never cut, so they stay
##   land bridges),
## - small islets offshore: sandbars, rock islets, small volcanoes, icebergs,
##   each with its own wild Pokemon (routes in source_route_data.gd).
## Uses its own random stream, never the generator's.

## kind: [route, level, min radius, max radius (cells)]
const ISLETS := {
	"sandbar": ["sandbar1", 18, 4, 8],
	"rock": ["islet_peak1", 30, 5, 9],
	"volcano": ["islet_volcano1", 34, 6, 10],
	"iceberg": ["iceberg1", 28, 4, 9],
	# Legendary places (rare_biome_legendaries.gd LEGEND_ROUTES): a hidden
	# jungle islet for Mew, a ring of old pillars for Dialga (day) and Palkia
	# (night), a dark graveyard islet for Giratina, a flower shrine for Arceus.
	"faraway": ["legend_faraway", 30, 8, 11],
	"spear": ["legend_spear", 45, 6, 8],
	"distortion": ["legend_distortion", 45, 6, 8],
	"origin": ["legend_origin", 60, 5, 7],
	"sky": ["legend_sky", 60, 7, 9],
	"abyss": ["legend_abyss", 60, 8, 10],
	"magma": ["legend_magma", 60, 8, 10],
	"frost": ["legend_frost", 50, 6, 9],
	"storm": ["legend_storm", 50, 6, 9],
	"ember": ["legend_ember", 50, 6, 9],
	"bell": ["legend_bell", 55, 6, 8],
	"whirl": ["legend_whirl", 55, 8, 10],
	"lunar": ["legend_lunar", 50, 6, 8],
	"nightmare": ["legend_nightmare", 50, 6, 8],
	"triangle": ["legend_triangle", 50, 5, 7],
}
## New legend islets reuse the look of an older kind (kind: look).
const LOOKS := {"magma": "volcano", "ember": "volcano", "frost": "iceberg", "bell": "origin",
	"lunar": "faraway", "nightmare": "distortion", "triangle": "spear"}
## Islets stay this far (pixels) inside the generated area, so they are not
## at the edge where a sea crossing starts.
const EDGE_MARGIN := Vector2i(480, 320)
const ISLET_GAP := 10
## Islet kinds that can roll big, and the chance (percent) that one does.
const BIG_ISLET_KINDS := ["sandbar", "rock", "volcano", "iceberg"]
const BIG_ISLET_PERCENT := 35

static func apply(gen, desert_tiles: Array, deep_forest_tiles: Array, forest_tiles: Array, min_pos: Vector2i, max_pos: Vector2i) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([int(gen.recipe.get("seed", 0)), "island_features", 1])
	var carved := {}
	var channels := int(gen.recipe.get("channels", 0))
	if channels > 0:
		carved = _carve_channels(gen, rng, channels, min_pos, max_pos)
	if not carved.is_empty():
		for list in [desert_tiles, deep_forest_tiles, forest_tiles]:
			for i in range(list.size() - 1, -1, -1):
				if carved.has((list[i] as SourceTile).position):
					list.remove_at(i)
		for i in range(gen.trapinch_spawns.size() - 1, -1, -1):
			if carved.has(gen.trapinch_spawns[i]): gen.trapinch_spawns.remove_at(i)
		for i in range(gen.keystone_spawns.size() - 1, -1, -1):
			if carved.has(gen.keystone_spawns[i]): gen.keystone_spawns.remove_at(i)
	var placed: Array = []
	for kind in gen.recipe.get("islets", []):
		_place_islet(gen, rng, String(kind), min_pos, max_pos, placed)
	print("Creature island: %s, %d channel cells carved, islets %s" % [gen.recipe.get("type", "?"), carved.size(), str(placed)])

static func _carve_channels(gen, rng: RandomNumberGenerator, count: int, min_pos: Vector2i, max_pos: Vector2i) -> Dictionary:
	var center := Vector2(min_pos + max_pos) / 2.0
	var half := Vector2(max_pos - min_pos) / 2.0
	var reach := minf(half.x, half.y)
	var lines: Array = []
	var first_angle := rng.randf() * TAU
	for i in count:
		# Spread the cuts around the island so they do not all run parallel.
		var angle := first_angle + TAU * float(i) / float(count) + rng.randf_range(-0.4, 0.4)
		lines.append({
			"normal": Vector2.from_angle(angle),
			"offset": rng.randf_range(0.28, 0.55) * reach,
			"width": rng.randf_range(12.0, 22.0) * 16.0,
			"amp": rng.randf_range(3.0, 10.0) * 16.0,
			"freq": rng.randf_range(0.003, 0.008),
			"phase": rng.randf() * TAU,
			"spit": rng.randf() < 0.5,
			"spit_at": rng.randf_range(-0.3, 0.3) * reach,
		})
	var carved := {}
	var spit_route := SourceRoute.new("beach2", 12)
	for raw_pos in gen.tiles_to_add.keys():
		var pos: Vector2i = raw_pos
		if gen.mountain_tiles.has(pos):
			continue
		var rel := Vector2(pos) - center
		for line in lines:
			var normal: Vector2 = line.normal
			var along := rel.dot(normal.orthogonal())
			var across := rel.dot(normal) - float(line.offset) - sin(along * float(line.freq) + float(line.phase)) * float(line.amp)
			if absf(across) >= float(line.width) * 0.5:
				continue
			if bool(line.spit) and absf(along - float(line.spit_at)) < 40.0:
				var spit := SourceTile.new("sand1", pos, "", true, spit_route)
				spit.biome = "beach"
				gen.tiles_to_add[pos] = spit
				gen.pokemon_to_add.erase(pos)
			else:
				gen.tiles_to_add.erase(pos)
				gen.pokemon_to_add.erase(pos)
				gen.bottom_mountain_layer.erase(pos)
				carved[pos] = true
			break
	return carved

static func _place_islet(gen, rng: RandomNumberGenerator, kind: String, min_pos: Vector2i, max_pos: Vector2i, placed: Array) -> void:
	if not ISLETS.has(kind): return
	var spec: Array = ISLETS[kind]
	var radius := rng.randi_range(int(spec[2]), int(spec[3]))
	var normal_radius := radius
	# Some ordinary islets (sandbar, rock, volcano, iceberg) are much bigger
	# islands. The size is rolled from a stream of its own, so islands where
	# no islet rolls big place their islets exactly as before. Legend islets
	# keep their size.
	if BIG_ISLET_KINDS.has(kind):
		var size_rng := RandomNumberGenerator.new()
		size_rng.seed = hash([int(gen.recipe.get("seed", 0)), "big_islet", kind, placed.size()])
		if size_rng.randi_range(0, 99) < BIG_ISLET_PERCENT:
			radius = int(round(float(radius) * size_rng.randf_range(1.8, 2.8)))
	var low := (min_pos - EDGE_MARGIN) / 16
	var high := (max_pos + EDGE_MARGIN) / 16
	for attempt in (120 if radius != normal_radius else 80):
		# A big islet that finds no room after a while falls back to its
		# normal size.
		if attempt == 80 and radius != normal_radius:
			radius = normal_radius
		var center := Vector2i(rng.randi_range(low.x, high.x), rng.randi_range(low.y, high.y))
		var clear := true
		for other in placed:
			if Vector2(center - Vector2i(other[1])).length() < radius + int(other[2]) + ISLET_GAP:
				clear = false
				break
		if not clear: continue
		var keep_off := radius + 5
		for dy in range(-keep_off, keep_off + 1):
			for dx in range(-keep_off, keep_off + 1):
				if dx * dx + dy * dy > keep_off * keep_off: continue
				if gen.tiles_to_add.has((center + Vector2i(dx, dy)) * 16):
					clear = false
					break
			if not clear: break
		if not clear: continue
		_stamp_islet(gen, rng, kind, center, radius)
		placed.append([kind, center, radius])
		return

static func _stamp_islet(gen, rng: RandomNumberGenerator, kind: String, center: Vector2i, radius: int) -> void:
	var spec: Array = ISLETS[kind]
	var route := SourceRoute.new(String(spec[0]), int(spec[1]))
	var phase := rng.randf() * TAU
	var lobes := rng.randi_range(2, 4)
	var walkable: Array[Vector2i] = []
	for dy in range(-radius - 2, radius + 3):
		for dx in range(-radius - 2, radius + 3):
			var offset := Vector2(dx, dy)
			var edge := float(radius) * (0.82 + 0.22 * sin(offset.angle() * lobes + phase))
			var d := offset.length() / maxf(edge, 1.0)
			if d > 1.0: continue
			var pos := (center + Vector2i(dx, dy)) * 16
			var tile := _islet_tile(kind, pos, d, rng, route)
			gen.tiles_to_add[pos] = tile
			if not tile.is_solid and not tile.is_water and not tile.is_lava and tile.name_upper.is_empty():
				walkable.append(pos)
	if walkable.is_empty(): return
	var names: Array = SourceRouteData.allowed_pokemon(route.name)
	for i in rng.randi_range(2, 4):
		var pos: Vector2i = walkable[rng.randi_range(0, walkable.size() - 1)]
		if gen.pokemon_to_add.has(pos): continue
		var species := String(names[rng.randi_range(0, names.size() - 1)])
		gen._spawn(pos, species, route.level + rng.randi_range(-3, 3), {"generation": "CRYSTAL"})

static func _islet_tile(kind: String, pos: Vector2i, d: float, rng: RandomNumberGenerator, route: SourceRoute) -> SourceTile:
	var tile: SourceTile
	var look := String(LOOKS.get(kind, kind))
	# Magma: a much bigger lava core than a small volcano.
	if kind == "magma" and d < 0.5:
		var lava := SourceTile.new("lava1", pos, "", true, route)
		lava.biome = "volcano"
		return lava
	match look:
		"sandbar":
			if d < 0.55 and rng.randf() < 0.07:
				tile = SourceTile.new("tree5", pos, "", true, route)
			elif rng.randf() < 0.03:
				tile = SourceTile.new("sand1", pos, "rock1", true, route)
			else:
				tile = SourceTile.new("sand1", pos, "", true, route)
			tile.biome = "beach"
		"rock":
			if d < 0.8:
				var upper := "rock1_color" if rng.randf() < 0.22 else ""
				tile = SourceTile.new("mountain3", pos, upper, true, route)
			else:
				tile = SourceTile.new("sand3", pos, "", true, route)
			tile.biome = "mountain"
		"volcano":
			if d < 0.3:
				tile = SourceTile.new("lava1", pos, "", true, route)
			elif d < 0.75:
				var roll := rng.randf()
				if roll < 0.3:
					tile = SourceTile.new("soot1", pos, "", true, route)
				else:
					tile = SourceTile.new("volcano1", pos, "rock_volcano1" if roll < 0.38 else "", true, route)
			else:
				tile = SourceTile.new("sand3", pos, "", true, route)
			tile.biome = "volcano"
		"faraway":
			if d > 0.85:
				tile = SourceTile.new("sand1", pos, "", true, route)
			elif d > 0.65 and rng.randf() < 0.55:
				tile = SourceTile.new("green1", pos, "tree2", true, route)
			elif rng.randf() < 0.45:
				tile = SourceTile.new("grass2", pos, "", true, route)
			else:
				tile = SourceTile.new("flower4" if rng.randf() < 0.1 else "green1", pos, "", true, route)
			tile.biome = "deep_forest"
		"spear":
			var cell := pos / 16
			var ring := d > 0.5 and d < 0.62 and (cell.x + cell.y) % 3 == 0
			if d > 0.85:
				tile = SourceTile.new("sand3", pos, "", true, route)
				tile.biome = "beach"
			elif ring:
				tile = SourceTile.new("ruins1_pillar1_broken" if rng.randf() < 0.35 else "ruins1_pillar1", pos, "", true, route)
				tile.biome = "ruins"
			else:
				tile = SourceTile.new("ruins2_path1", pos, "", true, route)
				tile.biome = "ruins"
		"distortion":
			if d > 0.85:
				tile = SourceTile.new("sand3", pos, "", true, route)
			elif rng.randf() < 0.1:
				tile = SourceTile.new("green12", pos, "gravestone2", true, route)
			else:
				tile = SourceTile.new("green12" if rng.randf() < 0.7 else "green11", pos, "", true, route)
			tile.biome = "graveyard"
		"origin":
			var cell := pos / 16
			if d > 0.85:
				tile = SourceTile.new("sand3", pos, "", true, route)
			elif d > 0.55 and d < 0.68 and (cell.x * 3 + cell.y) % 4 == 0:
				tile = SourceTile.new("ruins1_pillar1", pos, "", true, route)
			elif d < 0.3:
				tile = SourceTile.new("ruins2_path1", pos, "", true, route)
			else:
				tile = SourceTile.new(["flower2", "flower3", "flower4", "green1"][rng.randi_range(0, 3)], pos, "", true, route)
			tile.biome = "forest"
		"sky":
			# Rayquaza: a stone peak with a ring of pillars round a paved top.
			var cell := pos / 16
			if d > 0.85:
				tile = SourceTile.new("sand3", pos, "", true, route)
			elif d > 0.35 and d < 0.47 and (cell.x + cell.y * 2) % 3 == 0:
				tile = SourceTile.new("ruins1_pillar1", pos, "", true, route)
			elif d < 0.35:
				tile = SourceTile.new("ruins2_path1", pos, "", true, route)
			else:
				tile = SourceTile.new("mountain3", pos, "rock1_color" if rng.randf() < 0.12 else "", true, route)
			tile.biome = "mountain"
		"abyss", "whirl":
			# Kyogre: a rock ring round a deep pool. Lugia: a sand ring round a
			# whirlpool basin.
			if d < 0.45:
				tile = SourceTile.new("water2", pos, "", true, route)
			elif kind == "abyss" and d < 0.85:
				tile = SourceTile.new("mountain3", pos, "rock1_color" if rng.randf() < 0.15 else "", true, route)
			else:
				tile = SourceTile.new("sand3", pos, "rock1" if kind == "whirl" and rng.randf() < 0.08 else "", true, route)
			tile.biome = "beach"
		"storm":
			# Zapdos: a windswept rock with tall grass.
			if d > 0.85:
				tile = SourceTile.new("sand3", pos, "", true, route)
			elif rng.randf() < 0.4:
				tile = SourceTile.new("grass2", pos, "", true, route)
			else:
				tile = SourceTile.new("mountain3", pos, "rock1_color" if rng.randf() < 0.1 else "", true, route)
			tile.biome = "mountain"
		_:
			if d < 0.6:
				tile = SourceTile.new("snow2" if (pos.x / 16 + pos.y / 16) % 3 != 0 else "snow3", pos, "", true, route)
			else:
				var upper := "rock_ice2" if rng.randf() < 0.05 else ""
				tile = SourceTile.new("ice2", pos, upper, true, route)
			tile.biome = "tundra"
	return tile

## Regions painted over part of the finished island (recipe keys swamp,
## haunted, fairy, meadow, city, dunes). Only natural tiles of the listed
## routes change: structures, mountains, water and landmarks keep their
## tiles. Tile biomes stay what they were (except dunes, which turn savanna
## into desert), so biome rules, landmarks and the validator are unaffected.
## Each region has its own route: wild Pokemon, music and weather
## (route_type in source_route_data.gd).
const REGION_TREES := ["tree1", "tree2", "tree4", "tree6", "tree7", "tree8", "tree_small1"]
const FOREST_ROUTES := ["forest1", "deep_forest", "wooded_lake1"]
const OPEN_ROUTES := ["forest1", "savanna2", "wooded_lake1"]
## kind: [route, seed biomes, fallback seed biomes, routes it paints over]
const REGIONS := {
	"swamp": ["swamp1", ["wooded_lake"], ["forest"], FOREST_ROUTES],
	"haunted": ["graveyard_haunted1", ["deep_forest"], ["forest"], FOREST_ROUTES],
	"fairy": ["fairy_forest1", ["deep_forest"], ["forest", "wooded_lake"], FOREST_ROUTES],
	"city": ["ruined_city1", ["savanna"], ["forest"], OPEN_ROUTES],
	"meadow": ["meadow1", ["forest", "savanna"], ["wooded_lake"], OPEN_ROUTES],
}

static func apply_regions(gen) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([int(gen.recipe.get("seed", 0)), "island_regions", 1])
	if bool(gen.recipe.get("dunes", false)):
		_paint_dunes(gen, rng)
	var taken: Array[Vector2i] = []
	for kind in REGIONS:
		if bool(gen.recipe.get(kind, false)):
			var center := _paint_region(gen, rng, kind, taken)
			if center.x != -2147483648: taken.append(center)

static func _paint_region(gen, rng: RandomNumberGenerator, kind: String, taken: Array[Vector2i]) -> Vector2i:
	var spec: Array = REGIONS[kind]
	var route_name := String(spec[0])
	var routes_ok: Array = spec[3]
	var seeds: Array[Vector2i] = []
	for biomes in [spec[1], spec[2]]:
		for raw_tile in gen.tiles_to_add.values():
			var tile := raw_tile as SourceTile
			# Plain forest tiles often carry only the forest1 route, no biome.
			var biome := tile.biome
			if biome.is_empty() and tile.route_belongs_to != null and tile.route_belongs_to.name == "forest1": biome = "forest"
			if biome in biomes and not tile.is_water and _region_tile(gen, tile, routes_ok):
				# Keep regions apart: no seed within 70 cells of another region.
				var near := false
				for other in taken:
					if Vector2(tile.position - other).length() < 70.0 * 16.0:
						near = true
						break
				if not near: seeds.append(tile.position)
		if not seeds.is_empty():
			break
	if seeds.is_empty():
		return Vector2i(-2147483648, 0)
	seeds.sort()
	var center: Vector2i = seeds[rng.randi_range(0, seeds.size() - 1)]
	var radius := float(rng.randi_range(30, 44) * 16)
	var phase := rng.randf() * TAU
	var lobes := rng.randi_range(2, 4)
	var routes := {}
	var painted := 0
	var region := {}
	for raw_pos in gen.tiles_to_add.keys():
		var pos: Vector2i = raw_pos
		var offset := Vector2(pos - center)
		var edge := radius * (0.8 + 0.25 * sin(offset.angle() * lobes + phase))
		if offset.length() > edge:
			continue
		var tile := gen.tiles_to_add[pos] as SourceTile
		if not _region_tile(gen, tile, routes_ok):
			continue
		var level := tile.route_belongs_to.level if tile.route_belongs_to != null else 20
		if not routes.has(level):
			routes[level] = SourceRoute.new(route_name, level)
		region[pos] = tile.route_belongs_to.name if tile.route_belongs_to != null else ""
		tile.route_belongs_to = routes[level]
		if tile.is_water or tile.name == "tree_large1_noSprite":
			continue
		if tile.name == "tree_large1":
			painted += _paint_big_tree(gen, rng, kind, pos, routes[level])
			continue
		if _paint_tile(kind, tile, rng, center):
			painted += 1
	# Wild Pokemon already standing in the region become the region's own.
	var names: Array = SourceRouteData.allowed_pokemon(route_name)
	var replaced := 0
	for pos in region:
		var record = gen.pokemon_to_add.get(pos)
		if not (record is Dictionary):
			continue
		var old_names: Array = SourceRouteData.allowed_pokemon(String(region[pos]))
		if not String(record.get("name", "")) in old_names:
			continue
		var tile := gen.tiles_to_add[pos] as SourceTile
		if tile.is_solid:
			gen.pokemon_to_add.erase(pos)
			continue
		gen._spawn(pos, String(names[rng.randi_range(0, names.size() - 1)]), int(record.get("level", 20)), {"generation": "CRYSTAL"})
		replaced += 1
	print("Creature island: %s region at %s, %d cells, %d painted, %d Pokemon" % [kind, str(center / 16), region.size(), painted, replaced])
	return center

## A big 2x2 tree (anchor plus three hidden collision cells at +x, +y, +xy).
static func _paint_big_tree(gen, rng: RandomNumberGenerator, kind: String, pos: Vector2i, route: SourceRoute) -> int:
	if kind in ["meadow", "city"]:
		return 0
	var parts := [Vector2i.ZERO, Vector2i(16, 0), Vector2i(0, 16), Vector2i(16, 16)]
	var pieces: Array[SourceTile] = []
	for part in parts:
		var piece := gen.tiles_to_add.get(pos + part) as SourceTile
		if piece == null or not (piece.name == "tree_large1" if part == Vector2i.ZERO else piece.name == "tree_large1_noSprite"):
			if part == Vector2i.ZERO: return 0
			pieces.append(null)
		else:
			pieces.append(piece)
	if kind == "fairy" and not pieces.has(null) and rng.randf() < 0.45:
		# A giant mushroom on the same 2x2 footprint.
		for i in 4:
			pieces[i].set_names("tree_fairy2" if i == 0 else "tree_fairy2_noSprite", "")
			pieces[i].route_belongs_to = route
		return 4
	var painted := 0
	for piece in pieces:
		if piece == null: continue
		match kind:
			"swamp": piece.set_names("swamp_mud1", _swamp_tree(rng.randf() * 0.55, rng))
			"haunted": piece.set_names("haunted_ground1", "haunted_tree1")
			_: piece.set_names("tree_fairy1" if rng.randf() < 0.6 else "green1", "")
		piece.route_belongs_to = route
		painted += 1
	return painted

## Repaints one ordinary tile; returns true when it changed.
static func _paint_tile(kind: String, tile: SourceTile, rng: RandomNumberGenerator, center: Vector2i) -> bool:
	var upper := tile.name_upper
	var ground := tile.name.begins_with("green") or tile.name.begins_with("flower")
	var roll := rng.randf()
	if tile.is_grass:
		if kind == "haunted" and upper.is_empty() and tile.name.begins_with("grass"):
			tile.set_names("haunted_grass1", "")
			return true
		if kind == "swamp" and upper.is_empty() and tile.name.begins_with("grass"):
			tile.set_names("swamp_grass1", "")
			return true
		if kind == "city" and upper.begins_with("grass_savanna"):
			# Overgrown lots: the pack's tall grass, now and then a cracked road.
			tile.set_names("city_road2" if roll < 0.15 else "grass2", "")
			return true
		return false
	match kind:
		"swamp":
			if upper in REGION_TREES:
				tile.set_names("swamp_mud1", _swamp_tree(roll, rng))
				return true
			if ground:
				var mud := "swamp_mud2" if rng.randf() < 0.15 else "swamp_mud1"
				if upper.begins_with("bush"): upper = "swamp_tree11"
				if upper.is_empty() and roll < 0.05: upper = "swamp_cattail1"
				elif upper.is_empty() and roll < 0.065: upper = "grass_fairy1"
				elif upper.is_empty() and roll < 0.08: upper = "mushroom_redcap1"
				tile.set_names(mud, upper)
				return true
		"haunted":
			if upper in REGION_TREES:
				tile.set_names("haunted_ground1", "haunted_tree1" if roll < 0.8 else ("haunted_tree4" if roll < 0.9 else "tree8"))
				return true
			if ground:
				var floor_name := "haunted_ground1"
				if roll < 0.08: floor_name = "haunted_ground2"
				elif roll < 0.12: floor_name = "haunted_ground4"
				if upper.is_empty() and rng.randf() < 0.025: upper = "haunted_bones1"
				elif upper.begins_with("bush"): upper = "haunted_tree4"
				tile.set_names(floor_name, upper)
				return true
		"fairy":
			if upper in REGION_TREES:
				tile.set_names("tree_fairy1", "")
				return true
			if ground:
				# Plain grass dotted with mushroom and flower patches (the fairy
				# ground sheet tiles into a harsh checkerboard).
				if upper.is_empty() and roll < 0.3:
					upper = "grass_fairy1" if roll < 0.18 else "grass_fairy3"
				tile.set_names("green1", upper)
				return true
		"meadow":
			# Open ground turns to flowers; trees thin out to a few.
			if upper in REGION_TREES and roll < 0.6:
				tile.set_names(["flower2", "flower3", "flower4", "flower5"][rng.randi_range(0, 3)], "")
				return true
			if (ground or tile.name.begins_with("green_savanna")) and (upper.is_empty() or upper.begins_with("bush")):
				var flower := "flower4"
				if roll < 0.25: flower = "flower2"
				elif roll < 0.45: flower = "flower3"
				elif roll < 0.6: flower = "flower5"
				elif roll < 0.85: flower = "green1"
				tile.set_names(flower, "")
				return true
		"city":
			# A grid of broken streets with sidewalks; scrap, boxes, bins and
			# old pillars on the blocks between them.
			var cell := (tile.position - center) / 16
			var gx := posmod(cell.x, 11)
			var gy := posmod(cell.y, 11)
			if upper.begins_with("tree_savanna") or upper.begins_with("pokeball"):
				return false
			if gx < 2 or gy < 2:
				tile.set_names("city_road1" if rng.randf() < 0.85 else "city_road2", "city_scrap1" if roll < 0.02 else "")
				return true
			if gx == 2 or gy == 2 or gx == 10 or gy == 10:
				tile.set_names("city_sidewalk1", "city_trash1" if roll < 0.03 else "")
				return true
			if ground or tile.name.begins_with("green_savanna"):
				var thing := ""
				if roll < 0.03: thing = "city_box1"
				elif roll < 0.06: thing = "city_scrap1"
				elif roll < 0.08: thing = "ruins1_pillar1_broken"
				elif roll < 0.09: thing = "ruins1_pillar1"
				if thing.is_empty() and upper.begins_with("bush"): thing = upper
				tile.set_names("green1", thing)
				return true
	return false

## Desert islands: the savanna turns to desert sand with dry grass and cacti.
static func _paint_dunes(gen, rng: RandomNumberGenerator) -> void:
	var routes := {}
	var painted := 0
	for raw_tile in gen.tiles_to_add.values():
		var tile := raw_tile as SourceTile
		if tile.biome != "savanna" or tile.is_water or tile.route_belongs_to == null or tile.route_belongs_to.name != "savanna2":
			continue
		if tile.name_upper.begins_with("tree_savanna"):
			continue
		var level := tile.route_belongs_to.level if tile.route_belongs_to != null else 20
		if not routes.has(level): routes[level] = SourceRoute.new("desert1", level)
		tile.route_belongs_to = routes[level]
		var roll := rng.randf()
		if tile.name_upper.begins_with("grass_savanna") or roll < 0.12:
			tile.set_names("desert2", "")
		elif roll < 0.15:
			tile.set_names("cactus2" if roll < 0.135 else "cactus1", "")
		else:
			tile.set_names("desert4", "")
		tile.biome = "desert"
		painted += 1
	print("Creature island: dunes, %d savanna cells turned to desert" % painted)

static func _region_tile(gen, tile: SourceTile, routes_ok: Array) -> bool:
	if tile == null:
		return false
	if tile.route_belongs_to == null:
		# Many generated trees and bushes carry no route (and often no biome);
		# only ground, trees and bushes are ever repainted.
		if not (tile.biome.is_empty() or tile.biome in ["forest", "wooded_lake", "deep_forest", "savanna"]):
			return false
	elif not tile.route_belongs_to.name in routes_ok:
		return false
	if gen.mountain_tiles.has(tile.position):
		return false
	return true

## Biome pockets (world generation phase 4): small patches inside open
## country with their own wild Pokemon, a few per island, each something to
## find. Like the regions, only natural ground, grass, bushes and small trees
## change.
##   - mushroom forests: giant mushrooms (the fairy forest's art) and mushroom
##     patches, in forest or deep forest;
##   - bamboo groves: thick bamboo (bamboo1, drawn by make_bamboo.gd) with a
##     trail through it, on green ground;
##   - flower meadows: flowers on green ground (the meadow region's route);
##   - berry orchards: rows of berry trees, on any open ground;
##   - cherry blossom groves: pink blossom trees (spaced so they never close
##     a path) over fallen petals, on green ground;
##   - maple groves: red and orange maples over fallen leaves, laid out like
##     the blossom groves (Dec 6).
## The kinds take turns placing one pocket each, in this order.
const POCKETS := {"meadow": 3, "mushroom": 2, "bamboo": 2, "orchard": 2, "blossom": 2, "maple": 2}
## Per island type, where it differs.
const POCKETS_BY_TYPE := {"jungle": {"bamboo": 3, "mushroom": 3}, "lakeland": {"mushroom": 3}}
const POCKET_ROUTES := {"meadow": "meadow1", "orchard": "orchard1", "bamboo": "bamboo_grove1", "mushroom": "mushroom_forest1", "blossom": "blossom1", "maple": "maple1"}
## Pockets keep this far apart (cells), and need this much open ground.
const POCKET_SPACING := 30
const POCKET_REACH := 8
const ORCHARD_BERRIES := ["persim", "persim", "cheri", "cheri", "pecha", "chesto", "rawst", "aspear", "lum"]
## Open-ground flags: green (not yellow savanna grass), deep forest.
const POCKET_GREEN := 1
const POCKET_DEEP := 2

static func apply_pockets(gen) -> void:
	if String(gen.recipe.get("climate", "")) == "frozen":
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([int(gen.recipe.get("seed", 0)), "island_pockets", 1])
	var open := {}
	for raw_tile in gen.tiles_to_add.values():
		var flags := _pocket_tile(gen, raw_tile as SourceTile)
		if flags >= 0:
			open[(raw_tile as SourceTile).position / 16] = flags
	var counts := POCKETS.duplicate()
	counts.merge(POCKETS_BY_TYPE.get(String(gen.recipe.get("type", "")), {}), true)
	var candidates := {}
	for kind in POCKETS:
		candidates[kind] = []
	var reach := POCKET_REACH
	var diagonal := reach * 7 / 10
	var probes: Array[Vector2i] = [Vector2i.ZERO, Vector2i(reach, 0), Vector2i(-reach, 0), Vector2i(0, reach), Vector2i(0, -reach),
		Vector2i(diagonal, diagonal), Vector2i(-diagonal, diagonal), Vector2i(diagonal, -diagonal), Vector2i(-diagonal, -diagonal),
		Vector2i(reach / 2, 0), Vector2i(-reach / 2, 0), Vector2i(0, reach / 2), Vector2i(0, -reach / 2)]
	for cell in open:
		for kind in POCKETS:
			var fits := true
			for offset in probes:
				if not _pocket_fits(kind, open.get(cell + offset, -1)):
					fits = false
					break
			if fits:
				candidates[kind].append(cell)
	var made := {}
	var next := {}
	for kind in POCKETS:
		var list: Array = candidates[kind]
		list.sort()
		for i in range(list.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var swap = list[i]
			list[i] = list[j]
			list[j] = swap
		made[kind] = 0
		next[kind] = 0
	# The kinds take turns, so none takes every good site.
	var placed: Array[Vector2i] = []
	var progress := true
	while progress:
		progress = false
		for kind in POCKETS:
			if int(made[kind]) >= int(counts[kind]):
				continue
			var list: Array = candidates[kind]
			while int(next[kind]) < list.size():
				var center: Vector2i = list[next[kind]]
				next[kind] = int(next[kind]) + 1
				var crowded := false
				for other in placed:
					if Vector2(center - other).length() < POCKET_SPACING:
						crowded = true
						break
				if crowded or not open.has(center):
					continue
				_paint_pocket(gen, rng, kind, center, open)
				placed.append(center)
				made[kind] = int(made[kind]) + 1
				progress = true
				break

## Which ground each kind of pocket takes (-1: not open ground).
static func _pocket_fits(kind: String, flags: int) -> bool:
	if flags < 0:
		return false
	var green := flags & POCKET_GREEN != 0
	var deep := flags & POCKET_DEEP != 0
	match kind:
		"mushroom": return green
		"orchard": return not deep
	return green and not deep

## Open-ground flags for a tile, or -1 when a pocket must leave it alone.
static func _pocket_tile(gen, tile: SourceTile) -> int:
	if tile == null:
		return -1
	var deep := tile.biome == "deep_forest"
	# Plain forest ground often carries no route (see _region_tile).
	if tile.route_belongs_to == null:
		if not tile.biome in ["", "forest", "wooded_lake", "savanna", "deep_forest"]:
			return -1
	elif tile.route_belongs_to.name == "deep_forest":
		deep = true
	elif not tile.route_belongs_to.name in OPEN_ROUTES:
		return -1
	if gen.mountain_tiles.has(tile.position) or tile.is_water or not tile.has_item.is_empty():
		return -1
	if not (tile.name.begins_with("green") or tile.name.begins_with("flower") or tile.is_grass):
		return -1
	var upper := tile.name_upper
	if not (upper.is_empty() or upper in REGION_TREES or upper.begins_with("bush") or tile.is_grass):
		return -1
	var flags := 0
	if not tile.name.begins_with("green_savanna") and not upper.begins_with("grass_savanna"):
		flags |= POCKET_GREEN
	if deep:
		flags |= POCKET_DEEP
	return flags

static func _paint_pocket(gen, rng: RandomNumberGenerator, kind: String, center: Vector2i, open: Dictionary) -> void:
	var radius := rng.randf_range(5.5, 7.5)
	var phase := rng.randf() * TAU
	var lobes := rng.randi_range(2, 4)
	var route_name := String(POCKET_ROUTES[kind])
	var routes := {}
	var inside := {}
	var cells: Array[Vector2i] = []
	var span := ceili(radius * 1.3)
	for dy in range(-span, span + 1):
		for dx in range(-span, span + 1):
			var cell := center + Vector2i(dx, dy)
			if not _pocket_fits(kind, open.get(cell, -1)):
				continue
			var offset := Vector2(dx, dy)
			var edge := radius * (0.85 + 0.2 * sin(offset.angle() * lobes + phase))
			if offset.length() > edge:
				continue
			cells.append(cell)
			inside[cell] = true
			open.erase(cell)
	var trees := 0
	var painted := 0
	# Orchard rows run across the pocket, every third row and column.
	var row_x := rng.randi_range(0, 2)
	var row_y := rng.randi_range(0, 2)
	# A trail crosses bamboo groves and mushroom forests from side to side.
	var trail := Vector2.from_angle(rng.randf() * PI)
	for cell in cells:
		var tile := gen.tiles_to_add[cell * 16] as SourceTile
		var level := tile.route_belongs_to.level if tile.route_belongs_to != null else 20
		if not routes.has(level):
			routes[level] = SourceRoute.new(route_name, level)
		tile.route_belongs_to = routes[level]
		var offset := Vector2(cell - center)
		var edge_fade := offset.length() / radius
		var on_trail := absf(offset.x * trail.y - offset.y * trail.x) < 1.2
		var ground := "green1" if tile.name.begins_with("flower") or tile.is_grass else tile.name
		match kind:
			"meadow":
				# Flowers thin out toward the edge.
				if edge_fade < 0.75 or rng.randf() > (edge_fade - 0.75) * 2.0:
					if _paint_tile("meadow", tile, rng, center):
						painted += 1
			"orchard":
				if posmod(cell.x - center.x + row_x, 3) == 0 and posmod(cell.y - center.y + row_y, 3) == 0:
					var berry := String(ORCHARD_BERRIES[rng.randi_range(0, ORCHARD_BERRIES.size() - 1)])
					tile.set_names("green1" if tile.name.begins_with("flower") else tile.name, "berrytree_%s_full" % berry)
					gen.pokemon_to_add.erase(cell * 16)
					trees += 1
				elif not tile.is_grass and (tile.name_upper in REGION_TREES or tile.name_upper.begins_with("bush")):
					# Room to walk between the rows.
					tile.set_names("green1" if tile.name.begins_with("flower") else tile.name, "")
					painted += 1
			"bamboo":
				var thick := 0.8 if edge_fade < 0.8 else 0.4
				if on_trail:
					if not tile.is_grass and not tile.name_upper.is_empty():
						tile.set_names(ground, "")
						painted += 1
				elif rng.randf() < thick:
					tile.set_names(ground, "bamboo1")
					gen.pokemon_to_add.erase(cell * 16)
					trees += 1
			"mushroom":
				if on_trail or tile.name_upper.begins_with("mushroom_giant"):
					if not tile.is_grass and tile.name_upper in REGION_TREES:
						tile.set_names(ground, "")
					continue
				var roll := rng.randf()
				if posmod(cell.x - center.x, 3) == 0 and posmod(cell.y - center.y, 3) == 0 and roll < 0.9 \
						and _mushroom_room(gen, cell, inside, center, trail):
					trees += _giant_mushroom(gen, cell, routes[level])
				elif tile.name_upper in REGION_TREES or tile.name_upper.begins_with("bush"):
					tile.set_names("green1", "grass_mushroom1" if roll < 0.3 else "")
					painted += 1
				elif (tile.name_upper.is_empty() or tile.is_grass) and roll < 0.45:
					tile.set_names("green1", "grass_mushroom1")
					painted += 1
			"maple":
				var maple := "maple_tree1" if rng.randf() < 0.6 else "maple_tree2"
				if tile.name_upper in REGION_TREES:
					tile.set_names(ground, maple)
					trees += 1
					continue
				if on_trail or not (tile.name_upper.is_empty() or tile.name_upper.begins_with("bush") or tile.is_grass):
					continue
				var roll := rng.randf()
				if posmod(cell.x - center.x + row_x, 3) == 0 and posmod(cell.y - center.y + row_y, 3) == 0 and roll < 0.8 and edge_fade < 0.9:
					tile.set_names(ground, maple)
					gen.pokemon_to_add.erase(cell * 16)
					trees += 1
				elif roll < 0.55 or tile.name_upper.begins_with("bush") or tile.is_grass:
					tile.set_names(ground, ("leaves_flower%d" % (1 + posmod(hash([cell, 7]), 3))) if roll < 0.55 else "")
					painted += 1
			"blossom":
				if tile.name_upper in REGION_TREES:
					tile.set_names(ground, "blossom_tree%d" % (1 + posmod(hash(cell), 2)))
					trees += 1
					continue
				if on_trail or not (tile.name_upper.is_empty() or tile.name_upper.begins_with("bush") or tile.is_grass):
					continue
				var roll := rng.randf()
				# New trees on a 3-cell lattice, so they stand apart.
				if posmod(cell.x - center.x + row_x, 3) == 0 and posmod(cell.y - center.y + row_y, 3) == 0 and roll < 0.8 and edge_fade < 0.9:
					tile.set_names(ground, "blossom_tree%d" % (1 + posmod(hash(cell), 2)))
					gen.pokemon_to_add.erase(cell * 16)
					trees += 1
				elif roll < 0.5 or tile.name_upper.begins_with("bush") or tile.is_grass:
					tile.set_names(ground, ("petals_flower%d" % (1 + posmod(hash([cell, 7]), 3))) if roll < 0.5 else "")
					painted += 1
	# Wild Pokemon already standing here become the pocket's own.
	var names: Array = SourceRouteData.allowed_pokemon(route_name)
	var replaced := 0
	for cell in cells:
		var record = gen.pokemon_to_add.get(cell * 16)
		if not (record is Dictionary):
			continue
		if (gen.tiles_to_add[cell * 16] as SourceTile).is_solid:
			gen.pokemon_to_add.erase(cell * 16)
			continue
		gen._spawn(cell * 16, String(names[rng.randi_range(0, names.size() - 1)]), int(record.get("level", 20)), {"generation": "CRYSTAL"})
		replaced += 1
	print("Creature: %s pocket of %d cells at cell %s (%d trees, %d painted, %d Pokemon)" % [kind, cells.size(), str(center), trees, painted, replaced])

## A giant mushroom needs its whole 2x2 footprint inside the pocket, off the trail.
static func _mushroom_room(gen, cell: Vector2i, inside: Dictionary, center: Vector2i, trail: Vector2) -> bool:
	for part in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
		var spot: Vector2i = cell + part
		var offset := Vector2(spot - center)
		if not inside.has(spot) or absf(offset.x * trail.y - offset.y * trail.x) < 1.2:
			return false
		if (gen.tiles_to_add[spot * 16] as SourceTile).name_upper.begins_with("mushroom_giant"):
			return false
	return true

## The fairy forest's giant mushroom on a 2x2 footprint (anchor plus three
## hidden collision cells, like the big tree).
static func _giant_mushroom(gen, cell: Vector2i, route: SourceRoute) -> int:
	var parts := [Vector2i.ZERO, Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]
	for i in 4:
		var piece := gen.tiles_to_add[(cell + parts[i]) * 16] as SourceTile
		piece.set_names("green1", "mushroom_giant1" if i == 0 else "mushroom_giant1_noSprite")
		piece.route_belongs_to = route
		gen.pokemon_to_add.erase(piece.position)
	return 1

## Creature Game (Dec 9): the swamp's tree mix. The old swamp tree stays the
## commonest; willows, arched-root trees, a bleached dead tree now and then
## and rare glowing-pod trees break it up (make_swamp_flora.gd).
static func _swamp_tree(roll: float, rng: RandomNumberGenerator) -> String:
	if roll < 0.55:
		var kind := rng.randf()
		if kind < 0.45: return "swamp_tree10"
		if kind < 0.68: return "swamp_willowtree1"
		if kind < 0.89: return "swamp_roottree1"
		if kind < 0.95: return "swamp_deadtree1"
		return "swamp_glowtree1"
	return "swamp_tree11" if roll < 0.8 else "swamp_cattail1"
