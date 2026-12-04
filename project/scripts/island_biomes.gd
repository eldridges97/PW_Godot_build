extends RefCounted
## Creature Game: biomes that grow from what an island already has (world
## generation phase 4, second part). Each has its own route (wild Pokemon,
## music, weather) and its own art from tools_creature/art/make_biome_tiles.gd:
##   - ash fields: the green slopes around a volcano turn to grey ash, with
##     soot grass, dead grey trees and ash rocks;
##   - alpine meadows: mountain slopes just below a snow cap get a cooler
##     green with blue and white flowers (not on frozen islands, where all of
##     it is snow);
##   - salt flats: one or two white salt pans in open desert, cracked in
##     places, with a few salt rocks;
##   - mangroves: stretches of wooded coast where trees stand in the
##     shallows and the beach behind turns to mud;
##   - badlands: red, banded ground and rock spires around the red mesas
##     and canyon rims of desert islands;
##   - glaciers: on frozen islands, two tongues of blue ice flowing from the
##     mountain down to the sea (trees on them are cleared);
##   - ocean trenches: winding bands of deep, dark water out at sea, with
##     their own deep-sea Pokemon.
## Like the regions and pockets, only ground, grass, bushes and trees change,
## and nothing new blocks a path on land (mangroves stand in the water, ash
## rocks and dead trees replace bushes and trees one for one).

const TILE := 16
const ASH_REACH := 12
const ALPINE_REACH := 9
const SALT_COUNT := 2
const SALT_RADIUS := Vector2i(9, 13)
const SALT_SPACING := 40
const MANGROVE_COUNT := 3
const MANGROVE_RADIUS := 11
const MANGROVE_SPACING := 45
const MANGROVE_TYPES := ["jungle", "lakeland", "archipelago", "classic", "isles"]
const BADLANDS_REACH := 10
const GLACIER_COUNT := 2
const GLACIER_WIDTH := Vector2(1.5, 4.5)
const TRENCH_FROM_LAND := 12
const NEIGHBOURS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

static func apply(gen) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([int(gen.recipe.get("seed", 0)), "island_biomes", 1])
	_ash_fields(gen, rng)
	_badlands(gen, rng)
	if String(gen.recipe.get("climate", "")) == "frozen":
		_glaciers(gen, rng)
	_trenches(gen, rng)
	if String(gen.recipe.get("climate", "")) != "frozen":
		_alpine_meadows(gen, rng)
	_salt_flats(gen, rng)
	if String(gen.recipe.get("type", "")) in MANGROVE_TYPES:
		_mangroves(gen, rng)

# ---------- shared ----------

static func _tile(gen, cell: Vector2i) -> SourceTile:
	return gen.tiles_to_add.get(cell * TILE) as SourceTile

## Steps over land from the start cells, up to `reach`. cell -> steps.
static func _spread(gen, starts: Array, reach: int) -> Dictionary:
	var distance := {}
	var queue: Array[Vector2i] = []
	for cell in starts:
		distance[cell] = 0
		queue.append(cell)
	var head := 0
	while head < queue.size():
		var cell := queue[head]
		head += 1
		var steps := int(distance[cell])
		if steps >= reach:
			continue
		for d in NEIGHBOURS:
			var next := cell + d
			if distance.has(next):
				continue
			var tile := _tile(gen, next)
			if tile == null or tile.is_water:
				continue
			distance[next] = steps + 1
			queue.append(next)
	return distance

## One route per level, so painted cells keep their level.
static func _route(routes: Dictionary, name: String, tile: SourceTile) -> SourceRoute:
	var level := tile.route_belongs_to.level if tile.route_belongs_to != null else 20
	if not routes.has(level):
		routes[level] = SourceRoute.new(name, level)
	return routes[level]

## Wild Pokemon already standing on painted cells become the biome's own.
## `painted`: pixel position -> the route name it had.
static func _swap_pokemon(gen, rng: RandomNumberGenerator, painted: Dictionary, route_name: String) -> int:
	var names: Array = SourceRouteData.allowed_pokemon(route_name)
	if names.is_empty():
		return 0
	var swapped := 0
	for pos in painted:
		var record = gen.pokemon_to_add.get(pos)
		if not (record is Dictionary):
			continue
		var tile := gen.tiles_to_add[pos] as SourceTile
		if tile.is_solid:
			gen.pokemon_to_add.erase(pos)
			continue
		gen._spawn(pos, String(names[rng.randi_range(0, names.size() - 1)]), int(record.get("level", 20)), {"generation": "CRYSTAL"})
		swapped += 1
	return swapped

static func _green_ground(tile: SourceTile) -> bool:
	return tile.name.begins_with("green") or tile.name.begins_with("flower")

# ---------- ash fields ----------

static func _ash_fields(gen, rng: RandomNumberGenerator) -> void:
	var starts: Array = []
	for raw in gen.tiles_to_add.values():
		var tile := raw as SourceTile
		if tile.biome == "volcano" or tile.is_lava:
			starts.append(tile.position / TILE)
	if starts.is_empty():
		return
	var distance := _spread(gen, starts, ASH_REACH)
	var routes := {}
	var painted := {}
	for cell in distance:
		var steps := int(distance[cell])
		if steps == 0:
			continue
		var tile := _tile(gen, cell)
		if tile.biome == "volcano" or tile.is_lava or not tile.has_item.is_empty():
			continue
		# A ragged edge: the outer quarter only in patches.
		if steps > ASH_REACH * 3 / 4 and rng.randf() < 0.5:
			continue
		var upper := tile.name_upper
		var base := ""
		if tile.is_grass and upper.is_empty() and tile.name.begins_with("grass"):
			base = "soot1"
		elif _green_ground(tile):
			base = "ash_ground2" if rng.randf() < 0.15 else "ash_ground1"
		else:
			continue
		if upper in ["tree2", "tree1", "tree7", "tree_small1"]:
			upper = "ash_tree1"
		elif upper.begins_with("bush"):
			upper = "ash_rock1"
		elif not (upper.is_empty() or upper.begins_with("ledges")):
			continue
		painted[tile.position] = tile.route_belongs_to.name if tile.route_belongs_to != null else ""
		tile.set_names(base, upper)
		tile.route_belongs_to = _route(routes, "ash_field1", tile)
	if painted.is_empty():
		return
	var swapped := _swap_pokemon(gen, rng, painted, "ash_field1")
	print("Creature island: ash fields, %d cells around the volcano, %d Pokemon" % [painted.size(), swapped])

# ---------- alpine meadows ----------

static func _alpine_meadows(gen, rng: RandomNumberGenerator) -> void:
	var starts: Array = []
	for raw in gen.tiles_to_add.values():
		var tile := raw as SourceTile
		if not gen.mountain_tiles.has(tile.position):
			continue
		if (tile.route_belongs_to != null and tile.route_belongs_to.name == "snow1") or tile.name.begins_with("ice") or tile.name.begins_with("snow"):
			starts.append(tile.position / TILE)
	if starts.is_empty():
		return
	var distance := _spread(gen, starts, ALPINE_REACH)
	var routes := {}
	var painted := {}
	for cell in distance:
		var steps := int(distance[cell])
		var tile := _tile(gen, cell)
		if steps == 0 or not gen.mountain_tiles.has(tile.position) or not tile.has_item.is_empty():
			continue
		if tile.route_belongs_to == null or tile.route_belongs_to.name != "mountain1":
			continue
		if steps > ALPINE_REACH * 2 / 3 and rng.randf() < 0.5:
			continue
		var upper := tile.name_upper
		var base := ""
		if tile.is_grass and upper.is_empty() and tile.name.begins_with("grass"):
			base = "alpine_grass1"
		elif _green_ground(tile):
			base = "alpine_green1"
			if upper.is_empty():
				var roll := rng.randf()
				if roll < 0.10: base = "alpine_flower1"
				elif roll < 0.17: base = "alpine_flower2"
		else:
			continue
		if not (upper.is_empty() or upper.begins_with("ledges") or upper.begins_with("tree") or upper.begins_with("bush")):
			continue
		painted[tile.position] = tile.route_belongs_to.name
		tile.set_names(base, upper)
		tile.route_belongs_to = _route(routes, "alpine1", tile)
	if painted.is_empty():
		return
	var swapped := _swap_pokemon(gen, rng, painted, "alpine1")
	print("Creature island: alpine meadows, %d cells below the snow, %d Pokemon" % [painted.size(), swapped])

# ---------- salt flats ----------

static func _salt_ground(tile: SourceTile) -> bool:
	return tile != null and not tile.is_water and tile.biome == "desert" and tile.name in ["desert4", "desert2"] \
		and (tile.name_upper.is_empty() or tile.name_upper.begins_with("cactus")) and tile.has_item.is_empty()

static func _salt_flats(gen, rng: RandomNumberGenerator) -> void:
	# Centres: desert cells with open desert all round to the pan's reach.
	var centres: Array[Vector2i] = []
	var reach := SALT_RADIUS.x
	for raw in gen.tiles_to_add.values():
		var tile := raw as SourceTile
		if not _salt_ground(tile):
			continue
		var cell := tile.position / TILE
		if posmod(cell.x, 3) != 0 or posmod(cell.y, 3) != 0:
			continue
		var fits := true
		for d in [Vector2i(reach, 0), Vector2i(-reach, 0), Vector2i(0, reach), Vector2i(0, -reach),
				Vector2i(reach * 2 / 3, reach * 2 / 3), Vector2i(-reach * 2 / 3, reach * 2 / 3),
				Vector2i(reach * 2 / 3, -reach * 2 / 3), Vector2i(-reach * 2 / 3, -reach * 2 / 3)]:
			if not _salt_ground(_tile(gen, cell + d)):
				fits = false
				break
		if fits:
			centres.append(cell)
	if centres.is_empty():
		return
	centres.sort()
	var placed: Array[Vector2i] = []
	var routes := {}
	var painted := {}
	for attempt in range(40):
		if placed.size() >= SALT_COUNT:
			break
		var centre: Vector2i = centres[rng.randi_range(0, centres.size() - 1)]
		var crowded := false
		for other in placed:
			if Vector2(centre - other).length() < SALT_SPACING:
				crowded = true
		if crowded:
			continue
		placed.append(centre)
		var radius := float(rng.randi_range(SALT_RADIUS.x, SALT_RADIUS.y))
		var phase := rng.randf() * TAU
		var r := int(radius) + 2
		for y in range(-r, r + 1):
			for x in range(-r, r + 1):
				var offset := Vector2(x, y)
				var edge := radius * (0.8 + 0.2 * sin(offset.angle() * 3.0 + phase))
				if offset.length() > edge:
					continue
				var tile := _tile(gen, centre + Vector2i(x, y))
				if not _salt_ground(tile):
					continue
				painted[tile.position] = tile.route_belongs_to.name if tile.route_belongs_to != null else ""
				var upper := ""
				if tile.name_upper.begins_with("cactus") or rng.randf() < 0.015:
					upper = "salt_rock1"
				tile.set_names("salt_flat1" if rng.randf() < 0.3 else "salt_flat2", upper)
				tile.route_belongs_to = _route(routes, "salt_flat1", tile)
	if painted.is_empty():
		return
	var swapped := _swap_pokemon(gen, rng, painted, "salt_flat1")
	print("Creature island: %d salt flat(s), %d cells, %d Pokemon" % [placed.size(), painted.size(), swapped])

# ---------- mangroves ----------

## Sea water (open sea has no route in the generator).
static func _sea(tile: SourceTile) -> bool:
	return tile != null and tile.is_water and tile.name_upper.is_empty() \
		and (tile.route_belongs_to == null or tile.route_belongs_to.name in ["", "ocean1", "sea1", "beach1", "beach2"])

## Beach sand (bare, or under a beach rock) that can turn to mud.
static func _beach(tile: SourceTile) -> bool:
	return tile != null and not tile.is_water and tile.name.begins_with("sand") and not ("tidal" in tile.name) \
		and tile.name_upper in ["", "rock1"] and tile.has_item.is_empty()

static func _mangroves(gen, rng: RandomNumberGenerator) -> void:
	# Centres: sea cells beside a beach with green ground a few cells inland.
	var centres: Array[Vector2i] = []
	for raw in gen.tiles_to_add.values():
		var tile := raw as SourceTile
		if not _sea(tile):
			continue
		var cell := tile.position / TILE
		if posmod(cell.x, 2) != 0 or posmod(cell.y, 2) != 0:
			continue
		for d in NEIGHBOURS:
			if not _beach(_tile(gen, cell + d)):
				continue
			var inland := _tile(gen, cell + d * 4)
			if inland != null and (_green_ground(inland) or inland.name.begins_with("grass")):
				centres.append(cell)
				break
	if centres.is_empty():
		return
	centres.sort()
	var placed: Array[Vector2i] = []
	var routes := {}
	var painted := {}
	var trees := 0
	for attempt in range(60):
		if placed.size() >= MANGROVE_COUNT:
			break
		var centre: Vector2i = centres[rng.randi_range(0, centres.size() - 1)]
		var crowded := false
		for other in placed:
			if Vector2(centre - other).length() < MANGROVE_SPACING:
				crowded = true
		if crowded:
			continue
		placed.append(centre)
		for y in range(-MANGROVE_RADIUS, MANGROVE_RADIUS + 1):
			for x in range(-MANGROVE_RADIUS, MANGROVE_RADIUS + 1):
				if Vector2(x, y).length() > MANGROVE_RADIUS:
					continue
				var cell := centre + Vector2i(x, y)
				var tile := _tile(gen, cell)
				if _sea(tile):
					# Trees stand in the shallows: thick right at the shore,
					# thinner one cell out.
					var shore := 99
					for dy in range(-2, 3):
						for dx in range(-2, 3):
							if _beach(_tile(gen, cell + Vector2i(dx, dy))) or _tile(gen, cell + Vector2i(dx, dy)) != null and str(_tile(gen, cell + Vector2i(dx, dy)).name) == "swamp_mud1":
								shore = mini(shore, maxi(absi(dx), absi(dy)))
					var chance := 0.55 if shore == 1 else (0.2 if shore == 2 else 0.0)
					if rng.randf() < chance:
						tile.set_names(tile.name, "mangrove_tree1")
						trees += 1
				elif _beach(tile):
					painted[tile.position] = tile.route_belongs_to.name if tile.route_belongs_to != null else ""
					# Beach rocks carry their own sand; a mangrove blocks the
					# same cell without the square.
					tile.set_names("swamp_mud1", "mangrove_tree1" if tile.name_upper == "rock1" else "")
					tile.route_belongs_to = _route(routes, "mangrove1", tile)
	if painted.is_empty():
		return
	var swapped := _swap_pokemon(gen, rng, painted, "mangrove1")
	print("Creature island: %d mangrove stretch(es), %d trees, %d mud cells, %d Pokemon" % [placed.size(), trees, painted.size(), swapped])

# ---------- badlands ----------

static func _badlands_ground(tile: SourceTile) -> bool:
	return tile != null and not tile.is_water and tile.name.begins_with("desert") and not ("cracked" in tile.name) \
		and tile.has_item.is_empty()

static func _badlands(gen, rng: RandomNumberGenerator) -> void:
	var starts: Array = []
	for raw in gen.tiles_to_add.values():
		var tile := raw as SourceTile
		if "ledges3red" in tile.name_upper and _badlands_ground(tile):
			starts.append(tile.position / TILE)
	if starts.is_empty():
		return
	var distance := _spread(gen, starts, BADLANDS_REACH)
	var routes := {}
	var painted := {}
	for cell in distance:
		var steps := int(distance[cell])
		var tile := _tile(gen, cell)
		if not _badlands_ground(tile):
			continue
		if steps > BADLANDS_REACH * 2 / 3 and rng.randf() < 0.5:
			continue
		var upper := tile.name_upper
		if upper.begins_with("cactus"):
			upper = "badlands_rock1"
		elif not (upper.is_empty() or upper.begins_with("ledges")):
			continue
		# Bands: the ground darkens in stripes, like layered rock.
		var band := posmod(cell.y + int(round(sin(float(cell.x) * 0.15) * 2.0)), 5) == 0
		painted[tile.position] = tile.route_belongs_to.name if tile.route_belongs_to != null else ""
		tile.set_names("badlands_ground2" if band else "badlands_ground1", upper)
		tile.route_belongs_to = _route(routes, "badlands1", tile)
	if painted.is_empty():
		return
	var swapped := _swap_pokemon(gen, rng, painted, "badlands1")
	print("Creature island: badlands, %d cells around the red rock, %d Pokemon" % [painted.size(), swapped])

# ---------- glaciers ----------

static func _glacier_ground(tile: SourceTile) -> bool:
	if tile == null or tile.is_water or not tile.has_item.is_empty():
		return false
	var n := tile.name
	return n.begins_with("snow") or n == "ice2" or n.begins_with("green") or n.begins_with("sand") or n.begins_with("tundra")

static func _glaciers(gen, rng: RandomNumberGenerator) -> void:
	# Steps to the sea from every land cell.
	var to_sea := {}
	var queue: Array[Vector2i] = []
	for raw in gen.tiles_to_add.values():
		var tile := raw as SourceTile
		if tile.is_water:
			continue
		var cell := tile.position / TILE
		for d in NEIGHBOURS:
			var near := _tile(gen, cell + d)
			if near != null and near.is_water and _sea(near):
				to_sea[cell] = 0
				queue.append(cell)
				break
	var head := 0
	while head < queue.size():
		var cell := queue[head]
		head += 1
		for d in NEIGHBOURS:
			var next := cell + d
			if to_sea.has(next):
				continue
			var tile := _tile(gen, next)
			if tile == null or tile.is_water:
				continue
			to_sea[next] = int(to_sea[cell]) + 1
			queue.append(next)
	# Sources: mountain edge cells, far from the sea.
	var sources: Array[Vector2i] = []
	for pos in gen.mountain_tiles:
		var cell: Vector2i = pos / TILE
		if int(to_sea.get(cell, 0)) < 25:
			continue
		for d in NEIGHBOURS:
			if not gen.mountain_tiles.has((cell + d) * TILE):
				sources.append(cell)
				break
	if sources.is_empty():
		return
	sources.sort()
	var routes := {}
	var painted := {}
	var made := 0
	var used: Array[Vector2i] = []
	for attempt in range(20):
		if made >= GLACIER_COUNT:
			break
		var cell: Vector2i = sources[rng.randi_range(0, sources.size() - 1)]
		var crowded := false
		for other in used:
			if Vector2(cell - other).length() < 40:
				crowded = true
		if crowded:
			continue
		used.append(cell)
		# Downhill to the sea, a little wobbly; the tongue widens as it goes.
		var path: Array[Vector2i] = [cell]
		var start := int(to_sea[cell])
		while int(to_sea.get(cell, 0)) > 0 and path.size() < 400:
			var best := cell
			var best_score := INF
			for d in NEIGHBOURS:
				var next := cell + d
				if not to_sea.has(next):
					continue
				var score := float(to_sea[next]) + rng.randf() * 1.6
				if score < best_score:
					best_score = score
					best = next
			if best == cell:
				break
			cell = best
			path.append(cell)
		for i in path.size():
			var along := float(i) / float(maxi(1, path.size() - 1))
			var width := lerpf(GLACIER_WIDTH.x, GLACIER_WIDTH.y, along)
			var r := int(ceil(width))
			for dy in range(-r, r + 1):
				for dx in range(-r, r + 1):
					if Vector2(dx, dy).length() > width:
						continue
					var tile := _tile(gen, path[i] + Vector2i(dx, dy))
					if not _glacier_ground(tile) or painted.has(tile.position):
						continue
					var upper := tile.name_upper
					if upper.begins_with("ledges"):
						pass
					elif upper.is_empty() or upper.begins_with("tree") or upper.begins_with("bush") or upper == "rock_ice2":
						# Ice has no trees; old ice rocks stay as seracs.
						upper = "rock_ice2" if upper == "rock_ice2" else ""
					else:
						continue
					painted[tile.position] = tile.route_belongs_to.name if tile.route_belongs_to != null else ""
					tile.set_names("glacier_ice2" if rng.randf() < 0.12 else "glacier_ice1", upper)
					tile.route_belongs_to = _route(routes, "glacier1", tile)
		made += 1
		print("Creature island: glacier from %s, %d cells long (%d from the sea)" % [path[0], path.size(), start])
	if painted.is_empty():
		return
	var swapped := _swap_pokemon(gen, rng, painted, "glacier1")
	print("Creature island: %d glacier(s), %d cells, %d Pokemon" % [made, painted.size(), swapped])

# ---------- ocean trenches ----------

static func _trenches(gen, rng: RandomNumberGenerator) -> void:
	# Steps over the sea from the coast.
	var from_land := {}
	var queue: Array[Vector2i] = []
	for raw in gen.tiles_to_add.values():
		var tile := raw as SourceTile
		if not tile.is_water:
			from_land[tile.position / TILE] = 0
			queue.append(tile.position / TILE)
	var head := 0
	while head < queue.size():
		var cell := queue[head]
		head += 1
		var steps := int(from_land[cell])
		if steps >= TRENCH_FROM_LAND + 4:
			continue
		for d in NEIGHBOURS:
			var next := cell + d
			if from_land.has(next):
				continue
			if _tile(gen, next) == null:
				continue
			from_land[next] = steps + 1
			queue.append(next)
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.frequency = 0.011
	noise.fractal_octaves = 2
	var route := SourceRoute.new("trench1", 40)
	var deep := 0
	for raw in gen.tiles_to_add.values():
		var tile := raw as SourceTile
		if not _sea(tile) or tile.name != "water2":
			continue
		var cell := tile.position / TILE
		var steps := int(from_land.get(cell, 999))
		if steps < TRENCH_FROM_LAND:
			continue
		var n := absf(noise.get_noise_2d(float(cell.x), float(cell.y)))
		# Narrower where it comes closest to land.
		var core := 0.03 if steps >= TRENCH_FROM_LAND + 4 else 0.015
		if n < core:
			tile.set_names("water_deep1", "")
			tile.route_belongs_to = route
			deep += 1
		elif n < core + 0.02:
			tile.set_names("water_deep2", "")
	if deep > 0:
		print("Creature island: ocean trench, %d deep cells" % deep)
