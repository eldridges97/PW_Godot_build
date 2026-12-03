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
}
## Islets stay this far (pixels) inside the generated area, so they are not
## at the edge where a sea crossing starts.
const EDGE_MARGIN := Vector2i(480, 320)
const ISLET_GAP := 10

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
	var low := (min_pos - EDGE_MARGIN) / 16
	var high := (max_pos + EDGE_MARGIN) / 16
	for attempt in 80:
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
	match kind:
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
		_:
			if d < 0.6:
				tile = SourceTile.new("snow2" if (pos.x / 16 + pos.y / 16) % 3 != 0 else "snow3", pos, "", true, route)
			else:
				var upper := "rock_ice2" if rng.randf() < 0.05 else ""
				tile = SourceTile.new("ice2", pos, upper, true, route)
			tile.biome = "tundra"
	return tile

## Swamp and haunted-forest regions, painted over part of the finished island
## (recipe keys "swamp" and "haunted"). Only natural forest tiles change:
## structures, mountains, water and tall grass keep their tiles, and the tile
## biome stays what it was (wooded lake / deep forest), so biome rules,
## landmarks and the validator are unaffected. The new route gives the region
## its own wild Pokemon, music and weather (route_type in source_route_data).
const REGION_ROUTES := ["forest1", "deep_forest", "wooded_lake1"]
const REGION_TREES := ["tree1", "tree2", "tree4", "tree6", "tree7", "tree8", "tree_small1"]

static func apply_regions(gen) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([int(gen.recipe.get("seed", 0)), "island_regions", 1])
	if bool(gen.recipe.get("swamp", false)):
		_paint_region(gen, rng, "swamp", ["wooded_lake"], ["forest"])
	if bool(gen.recipe.get("haunted", false)):
		_paint_region(gen, rng, "haunted", ["deep_forest"], ["forest"])

static func _paint_region(gen, rng: RandomNumberGenerator, kind: String, seed_biomes: Array, fallback_biomes: Array) -> void:
	var seeds: Array[Vector2i] = []
	for biomes in [seed_biomes, fallback_biomes]:
		for raw_tile in gen.tiles_to_add.values():
			var tile := raw_tile as SourceTile
			if tile.biome in biomes and not tile.is_water and _region_tile(gen, tile):
				seeds.append(tile.position)
		if not seeds.is_empty():
			break
	if seeds.is_empty():
		return
	seeds.sort()
	var center: Vector2i = seeds[rng.randi_range(0, seeds.size() - 1)]
	var radius := float(rng.randi_range(30, 44) * 16)
	var phase := rng.randf() * TAU
	var lobes := rng.randi_range(2, 4)
	var route_name := "swamp1" if kind == "swamp" else "graveyard_haunted1"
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
		if not _region_tile(gen, tile):
			continue
		var level := tile.route_belongs_to.level if tile.route_belongs_to != null else 20
		if not routes.has(level):
			routes[level] = SourceRoute.new(route_name, level)
		region[pos] = tile.route_belongs_to.name if tile.route_belongs_to != null else ""
		tile.route_belongs_to = routes[level]
		if tile.is_water:
			continue
		if tile.is_grass:
			if kind == "haunted" and tile.name_upper.is_empty() and tile.name.begins_with("grass"):
				tile.set_names("haunted_grass1", "")
				painted += 1
			continue
		if tile.name == "tree_large1_noSprite":
			continue
		if tile.name == "tree_large1":
			# A big 2x2 tree (anchor plus three hidden collision cells) becomes
			# four small region trees, so no half tree is left behind.
			for part in [Vector2i.ZERO, Vector2i(16, 0), Vector2i(0, 16), Vector2i(16, 16)]:
				var piece := gen.tiles_to_add.get(pos + part) as SourceTile
				if piece == null or not (piece.name == "tree_large1" if part == Vector2i.ZERO else piece.name == "tree_large1_noSprite"):
					continue
				if kind == "swamp":
					piece.set_names("swamp_mud1", "swamp_tree10")
				else:
					piece.set_names("haunted_ground1", "haunted_tree1")
				piece.route_belongs_to = routes[level]
				painted += 1
			continue
		var upper := tile.name_upper
		var ground := tile.name.begins_with("green") or tile.name.begins_with("flower")
		if upper in REGION_TREES:
			if kind == "swamp":
				var roll := rng.randf()
				tile.set_names("swamp_mud1", "swamp_tree10" if roll < 0.55 else ("swamp_tree11" if roll < 0.8 else "swamp_cattail1"))
			else:
				var roll := rng.randf()
				tile.set_names("haunted_ground1", "haunted_tree1" if roll < 0.8 else ("haunted_tree4" if roll < 0.92 else "haunted_tree5"))
			painted += 1
		elif ground:
			var roll := rng.randf()
			if kind == "swamp":
				var mud := "swamp_mud2" if rng.randf() < 0.15 else "swamp_mud1"
				if upper.is_empty() and roll < 0.05:
					upper = "swamp_cattail1"
				elif upper.is_empty() and roll < 0.07:
					upper = "swamp_mushroom1"
				tile.set_names(mud, upper)
			else:
				var floor_name := "haunted_ground1"
				if roll < 0.08: floor_name = "haunted_ground2"
				elif roll < 0.12: floor_name = "haunted_ground4"
				if upper.is_empty() and rng.randf() < 0.025:
					upper = "haunted_bones1"
				elif upper.begins_with("bush"):
					upper = "haunted_tree4"
				tile.set_names(floor_name, upper)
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

static func _region_tile(gen, tile: SourceTile) -> bool:
	if tile == null:
		return false
	if tile.route_belongs_to == null:
		# Some generated forest trees carry no route; their biome says where they are.
		if not tile.biome in ["forest", "wooded_lake", "deep_forest"]:
			return false
	elif not tile.route_belongs_to.name in REGION_ROUTES:
		return false
	if gen.mountain_tiles.has(tile.position):
		return false
	return true
