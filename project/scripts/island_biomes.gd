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
##     their own deep-sea Pokemon;
##   - conifer taiga (Dec 6): lowland forest within reach of a snow cap
##     turns to dark pines on dark ground (not the mountain itself, which is
##     the alpine meadow's; not on frozen islands, which are all snow);
##   - kelp forests (Dec 6): patches of sea a few cells off the coast full of
##     swaying seaweed, standing on every other cell of every other row so
##     Surf always has a way through;
##   - tidal mudflats (Dec 6): wide beaches turned to wet mud, greyer at the
##     water's edge, with shore Pokemon.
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
const TAIGA_REACH := 22
const KELP_COUNT := 3
const KELP_RADIUS := 8
const KELP_SPACING := 40
const KELP_FROM_LAND := Vector2i(2, 7)
const MUDFLAT_COUNT := 2
const MUDFLAT_RADIUS := 9
const MUDFLAT_SPACING := 45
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
	# Dec 6 biomes use their own random stream, so the islands above keep
	# exactly the layout they had.
	var rng2 := RandomNumberGenerator.new()
	rng2.seed = hash([int(gen.recipe.get("seed", 0)), "island_biomes", 2])
	if String(gen.recipe.get("climate", "")) != "frozen":
		_taiga(gen, rng2)
		_mudflats(gen, rng2)
	_kelp(gen, rng2)
	var rng3 := RandomNumberGenerator.new()
	rng3.seed = hash([int(gen.recipe.get("seed", 0)), "island_biomes", 3])
	_water_plants(gen, rng3)
	# Last, so every biome above still sees the plain forest tree.
	_tree_species(gen)
	_palm_variety(gen)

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

# ---------- conifer taiga ----------

const TAIGA_TREES := ["tree1", "tree2", "tree6", "tree7", "tree8", "tree_small1"]

static func _taiga(gen, rng: RandomNumberGenerator) -> void:
	var starts: Array = []
	for raw in gen.tiles_to_add.values():
		var tile := raw as SourceTile
		if (tile.route_belongs_to != null and tile.route_belongs_to.name == "snow1") or tile.name.begins_with("snow"):
			starts.append(tile.position / TILE)
	if starts.is_empty():
		return
	var distance := _spread(gen, starts, TAIGA_REACH)
	var routes := {}
	var painted := {}
	var pines := 0
	for cell in distance:
		var steps := int(distance[cell])
		var tile := _tile(gen, cell)
		if steps == 0 or gen.mountain_tiles.has(tile.position) or not tile.has_item.is_empty():
			continue
		# Plain forest and open ground only (no regions, pockets or towns).
		# (Plain forest ground often carries no route; deep forest keeps its gloom.)
		if tile.route_belongs_to == null:
			if not tile.biome in ["", "forest", "wooded_lake"]:
				continue
		elif not tile.route_belongs_to.name in ["", "forest1", "wooded_lake1"]:
			continue
		if not _green_ground(tile):
			continue
		var upper := tile.name_upper
		var is_tree := upper in TAIGA_TREES
		if not (is_tree or upper.is_empty() or tile.is_grass):
			continue
		# The edge frays: the far third keeps half its old forest.
		if steps > TAIGA_REACH * 2 / 3 and rng.randf() < 0.5:
			continue
		painted[tile.position] = tile.route_belongs_to.name if tile.route_belongs_to != null else ""
		if is_tree:
			pines += 1
	# Too few trees near the snow for a forest: leave it.
	if pines < 20:
		return
	for pos in painted:
		var tile := gen.tiles_to_add[pos] as SourceTile
		if tile.name_upper in TAIGA_TREES:
			tile.set_names("taiga_green1", "taiga_tree1")
		elif tile.name_upper.is_empty():
			tile.set_names("taiga_green1", "")
		tile.route_belongs_to = _route(routes, "taiga1", tile)
	var swapped := _swap_pokemon(gen, rng, painted, "taiga1")
	print("Creature island: taiga, %d cells, %d pines, %d Pokemon" % [painted.size(), pines, swapped])

# ---------- kelp forests ----------

## Sea cells and how far each is from land (up to `reach`).
static func _sea_distance(gen, reach: int) -> Dictionary:
	var distance := {}
	var queue: Array[Vector2i] = []
	for raw in gen.tiles_to_add.values():
		var tile := raw as SourceTile
		if tile.is_water:
			continue
		var cell := tile.position / TILE
		for d in NEIGHBOURS:
			var next := _tile(gen, cell + d)
			if next != null and next.is_water and not distance.has(cell + d):
				distance[cell + d] = 1
				queue.append(cell + d)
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
			if tile == null or not tile.is_water:
				continue
			distance[next] = steps + 1
			queue.append(next)
	return distance

static func _kelp(gen, rng: RandomNumberGenerator) -> void:
	var distance := _sea_distance(gen, KELP_FROM_LAND.y + KELP_RADIUS)
	var centres: Array[Vector2i] = []
	for cell in distance:
		if int(distance[cell]) == 5 and posmod(cell.x, 3) == 0 and posmod(cell.y, 3) == 0 and _sea(_tile(gen, cell)):
			centres.append(cell)
	if centres.is_empty():
		return
	centres.sort()
	var placed: Array[Vector2i] = []
	var routes := {}
	var painted := {}
	var weed := 0
	for attempt in range(60):
		if placed.size() >= KELP_COUNT:
			break
		var centre: Vector2i = centres[rng.randi_range(0, centres.size() - 1)]
		var crowded := false
		for other in placed:
			if Vector2(centre - other).length() < KELP_SPACING:
				crowded = true
		if crowded:
			continue
		placed.append(centre)
		var phase := rng.randf() * TAU
		for y in range(-KELP_RADIUS - 2, KELP_RADIUS + 3):
			for x in range(-KELP_RADIUS - 2, KELP_RADIUS + 3):
				var offset := Vector2(x, y)
				if offset.length() > KELP_RADIUS * (0.85 + 0.2 * sin(offset.angle() * 3.0 + phase)):
					continue
				var cell := centre + Vector2i(x, y)
				var tile := _tile(gen, cell)
				var from_land := int(distance.get(cell, 99))
				if not _sea(tile) or from_land < KELP_FROM_LAND.x or from_land > KELP_FROM_LAND.y:
					continue
				painted[tile.position] = tile.route_belongs_to.name if tile.route_belongs_to != null else ""
				tile.route_belongs_to = _route(routes, "kelp1", tile)
				# Seaweed blocks Surf: only on even cells of even rows, so every
				# odd row and column stays open water.
				if posmod(cell.x, 2) == 0 and posmod(cell.y, 2) == 0 and rng.randf() < 0.85:
					tile.set_names(tile.name, SourceWorldData.reef_weed(cell, true) if rng.randf() < 0.75 else ("seaweed1" if rng.randf() < 0.7 else "seaweed2"))
					gen.pokemon_to_add.erase(tile.position)
					weed += 1
	if painted.is_empty():
		return
	var swapped := _swap_pokemon(gen, rng, painted, "kelp1")
	print("Creature island: %d kelp forest(s), %d seaweed, %d sea cells, %d Pokemon" % [placed.size(), weed, painted.size(), swapped])

# ---------- lily pads and reeds ----------
## Lakes and ponds (the wooded_lake_water1 route) get lily pads floating near
## the shore and reeds standing along it, but only some of them: every lake
## that touches a swamp, half the ponds and a third of the larger lakes.
## Both are passable uppers ("flower" in the name), so Surf goes over them.
const LAKE_ROUTE := "wooded_lake_water1"
const POND_MAX := 160
const POND_ODDS := 0.5
const LAKE_ODDS := 0.35
const LILY_REACH := 3

static func _lake_water(tile: SourceTile) -> bool:
	return tile != null and tile.is_water and not tile.is_tidal and tile.name.begins_with("water2") 		and tile.route_belongs_to != null and tile.route_belongs_to.name == LAKE_ROUTE

static func _water_plants(gen, rng: RandomNumberGenerator) -> void:
	var seen := {}
	var bodies := 0; var lilies := 0; var reeds := 0
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.frequency = 0.22
	var cells: Array = []
	for position in gen.tiles_to_add:
		var tile := gen.tiles_to_add[position] as SourceTile
		if _lake_water(tile): cells.append(Vector2i(position) / TILE)
	cells.sort()
	for start: Vector2i in cells:
		if seen.has(start): continue
		# One body of still water.
		var body: Array[Vector2i] = [start]
		seen[start] = true
		var head := 0
		var swamp := false
		while head < body.size():
			var cell := body[head]
			head += 1
			for d in NEIGHBOURS:
				var next := cell + d
				var t := _tile(gen, next)
				if t == null: continue
				if not t.is_water and t.route_belongs_to != null and t.route_belongs_to.name == "swamp1":
					swamp = true
				if not seen.has(next) and _lake_water(t):
					seen[next] = true
					body.append(next)
		var odds := 1.0 if swamp else (POND_ODDS if body.size() <= POND_MAX else LAKE_ODDS)
		if rng.randf() >= odds: continue
		bodies += 1
		# Steps from the shore, through the body.
		var shore := {}
		var queue: Array[Vector2i] = []
		for cell in body:
			for d in NEIGHBOURS:
				var t := _tile(gen, cell + d)
				if t != null and not t.is_water:
					shore[cell] = 1
					queue.append(cell)
					break
		head = 0
		while head < queue.size():
			var cell := queue[head]
			head += 1
			var steps := int(shore[cell])
			if steps >= LILY_REACH: continue
			for d in NEIGHBOURS:
				var next := cell + d
				if shore.has(next) or not seen.has(next): continue
				if not _lake_water(_tile(gen, next)): continue
				shore[next] = steps + 1
				queue.append(next)
		var lily_cut := 0.15 if swamp else 0.3
		for cell: Vector2i in shore:
			var tile := _tile(gen, cell)
			if tile == null or not tile.name_upper.is_empty() or not tile.has_item.is_empty(): continue
			var patch := noise.get_noise_2d(cell.x, cell.y)
			var roll := rng.randf()
			if int(shore[cell]) == 1 and patch < -0.1 and roll < (0.5 if swamp else 0.3):
				tile.set_names(tile.name, "reed_flower%d" % (1 + posmod(hash(cell), 2)))
				reeds += 1
			elif patch > lily_cut and roll < 0.7:
				var lily := "lily_flower%d" % (1 if posmod(hash([cell, 3]), 6) != 0 else 2)
				# Creature Game: now and then a lotus in bloom, more in swamps (Dec 9).
				if posmod(hash([cell, 5]), 100) < (14 if swamp else 5):
					lily = "lotus_flower1"
				tile.set_names(tile.name, lily)
				lilies += 1
	print("Creature island: water plants in %d lake(s), %d lily pads, %d reeds" % [bodies, lilies, reeds])

# ---------- tidal mudflats ----------

static func _mudflats(gen, rng: RandomNumberGenerator) -> void:
	# Centres: beach cells on wide beaches (most of the 5x5 around is beach)
	# with the sea close by.
	var centres: Array[Vector2i] = []
	for raw in gen.tiles_to_add.values():
		var tile := raw as SourceTile
		if not _beach(tile):
			continue
		var cell := tile.position / TILE
		if posmod(cell.x, 2) != 0 or posmod(cell.y, 2) != 0:
			continue
		var beach := 0
		var sea := false
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				var near := _tile(gen, cell + Vector2i(dx, dy))
				if _beach(near):
					beach += 1
				elif _sea(near):
					sea = true
		# A real coast: green land a few cells inland (not a sandbar islet).
		var coast := false
		for d in NEIGHBOURS:
			for reach in [5, 7]:
				var inland := _tile(gen, cell + d * reach)
				if inland != null and (_green_ground(inland) or inland.name.begins_with("grass")):
					coast = true
		if sea and coast and beach >= 15:
			centres.append(cell)
	if centres.is_empty():
		return
	centres.sort()
	var placed: Array[Vector2i] = []
	var routes := {}
	var painted := {}
	for attempt in range(60):
		if placed.size() >= MUDFLAT_COUNT:
			break
		var centre: Vector2i = centres[rng.randi_range(0, centres.size() - 1)]
		var crowded := false
		for other in placed:
			if Vector2(centre - other).length() < MUDFLAT_SPACING:
				crowded = true
		if crowded:
			continue
		placed.append(centre)
		for y in range(-MUDFLAT_RADIUS, MUDFLAT_RADIUS + 1):
			for x in range(-MUDFLAT_RADIUS, MUDFLAT_RADIUS + 1):
				if Vector2(x, y).length() > MUDFLAT_RADIUS:
					continue
				var cell := centre + Vector2i(x, y)
				var tile := _tile(gen, cell)
				var wet := false
				for d in NEIGHBOURS:
					if _sea(_tile(gen, cell + d)):
						wet = true
				# Beach grass and sand under signs and the like have sand
				# drawn under them: give them the mud instead (Dec 7).
				# The beach palm tree5 draws grass under it: mud with the palm.
				if tile != null and tile.name == "tree5":
					tile.set_names("mudflat2" if wet else "mudflat1", "tree6")
					continue
				if tile != null and tile.name in ["grass_sand1", "grass_sand2"]:
					tile.set_names("grass_mud2" if wet else "grass_mud1", tile.name_upper)
					continue
				if tile != null and tile.name == "sand1" and not tile.name_upper.is_empty() 						and not _beach(tile) and tile.name_upper != "tree6" and not tile.name_upper.begins_with("palm_tree"):
					tile.set_names("mudflat2" if wet else "mudflat1", tile.name_upper)
					continue
				if not _beach(tile):
					continue
				painted[tile.position] = tile.route_belongs_to.name if tile.route_belongs_to != null else ""
				# Beach rocks have sand baked in: the mud takes their place.
				tile.set_names("mudflat2" if wet else "mudflat1", "")
				tile.route_belongs_to = _route(routes, "mudflat1", tile)
	if painted.is_empty():
		return
	var swapped := _swap_pokemon(gen, rng, painted, "mudflat1")
	print("Creature island: %d mudflat(s), %d mud cells, %d Pokemon" % [placed.size(), painted.size(), swapped])

# ---------- tree species (Dec 7) ----------

## Island types whose forests keep the tropical frond tree (tree2/tree1).
const TROPICAL_TYPES := ["jungle", "desert"]
const FROND_TREES := ["tree1", "tree2"]
const CONIFERS := ["tree_spruce1", "tree_spruce2", "tree_pine1"]
const BROADLEAF := ["tree_oak1", "tree_oak2", "tree_birch1", "tree_birch2"]
## Odds of a tree of another broadleaf kind inside a stand.
const STAND_MIX := 0.12
## One-tile trees -> the kind of big tree a 2x2 block of them becomes.
const KIND_OF := {
	"tree_oak1": "oak", "tree_oak2": "oak", "tree_willow1": "oak",
	"maple_tree1": "maple", "maple_tree2": "maple",
	"tree_birch1": "birch", "tree_birch2": "birch", "tree_poplar1": "birch",
	"tree_spruce1": "spruce", "tree_spruce2": "spruce", "tree_pine1": "spruce", "taiga_tree1": "spruce",
}
const BIG_VARIANTS := {"oak": 2, "maple": 3, "birch": 3, "spruce": 3}
## In oak stands, the Gen 4 tree itself; the rest are our two Gen 4 style oaks.
const GEN4_OAK := 0.55
## Of 2x2 forest blocks: a fallen tree, the big stump; of 3x2 blocks: uprooted.
const LOG_ODDS := 0.045
const BIG_STUMP_ODDS := 0.015
const UPROOTED_ODDS := 0.012
## Of trees left standing alone: a stump.
const STUMP_ODDS := 0.08
## Of the forest generator's own Gen 4 trees: another kind of big tree.
## Pictures with a copy on the taiga's ground ("<name>_taiga").
const TAIGA_VARIANTS := ["tree_large1_spruce1", "tree_large1_spruce2", "tree_large1_spruce3", "prop_log4", "prop_stump1"]
const GEN4_MIX := 0.35

## The plain forest tree is a frond tree in the Gen 3 pack. Jungle and desert
## islands keep it (and the beach palm, tree6, everywhere); elsewhere it
## becomes stands of oak, birch, maple and conifers, with conifers on mountains
## and frozen islands. The taiga gets a mix of spruces and pines. Then every
## 2x2 block of those trees grows into one big Gen 4 style tree (now and then
## a fallen tree or a big stump instead), lone trees stay young trees or are
## stumps, and some of the forest's own Gen 4 trees become other kinds. Its
## own random stream: nothing else moves.
## Beach palms (tree6) come in six shapes; neighbours rarely match. The two
## carrying fruit bundles (a coconut bunch, dates) are half as common.
static func _palm_variety(gen) -> void:
	var seed_value := int(gen.recipe.get("seed", 0))
	var shapes := ["tree6", "tree6", "palm_tree2", "palm_tree2", "palm_tree3", "palm_tree3", "palm_tree4", "palm_tree4", "palm_tree5", "palm_tree6", "palm_tree7", "palm_tree8"]
	for pos in gen.tiles_to_add:
		var tile := gen.tiles_to_add[pos] as SourceTile
		if tile.name_upper == "tree6":
			var pick := shapes[posmod(hash([seed_value, pos, "palm"]), shapes.size())] as String
			if pick != "tree6":
				tile.set_names(tile.name, pick)

static func _tree_species(gen) -> void:
	var seed_value := int(gen.recipe.get("seed", 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, "island_trees", 1])
	var stands := FastNoiseLite.new()
	stands.seed = seed_value
	stands.frequency = 0.06
	var tropical := String(gen.recipe.get("type", "")) in TROPICAL_TYPES
	var frozen := String(gen.recipe.get("climate", "")) == "frozen"
	var counts := {}
	for pos in gen.tiles_to_add:
		var tile := gen.tiles_to_add[pos] as SourceTile
		var upper := tile.name_upper
		var pick := ""
		if upper == "taiga_tree1":
			var roll := rng.randf()
			pick = upper if roll < 0.4 else ("tree_spruce1" if roll < 0.65 else ("tree_spruce2" if roll < 0.8 else "tree_pine1"))
		elif upper in FROND_TREES and not tropical:
			pick = _temperate_tree(gen, tile, rng, stands, frozen)
		elif upper in FROND_TREES and String(gen.recipe.get("type", "")) == "jungle":
			# Creature Game: liana-hung jungle trees among the fronds (Dec 9).
			var cell: Vector2i = tile.position / TILE
			if stands.get_noise_2d(cell.x, cell.y) > 0.2 and rng.randf() < 0.3:
				pick = "jungle_vinetree1"
			else:
				continue
		else:
			continue
		if pick != upper:
			tile.set_names(tile.name, pick)
		counts[pick] = int(counts.get(pick, 0)) + 1
	if not counts.is_empty():
		print("Creature island: tree species %s" % str(counts))
	if not tropical:
		_grow_big_trees(gen, rng, stands, frozen)

static func _temperate_tree(gen, tile: SourceTile, rng: RandomNumberGenerator, stands: FastNoiseLite, frozen: bool) -> String:
	var cell: Vector2i = tile.position / TILE
	var route := tile.route_belongs_to.name if tile.route_belongs_to != null else ""
	var conifer: String = CONIFERS[rng.randi() % CONIFERS.size()]
	if frozen or route in ["mountain1", "alpine1", "snow1"] or gen.mountain_tiles.has(tile.position):
		return conifer if rng.randf() < 0.85 else "tree_birch1"
	if rng.randf() < STAND_MIX:
		return BROADLEAF[rng.randi() % BROADLEAF.size()]
	var n := stands.get_noise_2d(cell.x, cell.y)
	var pair := rng.randf() < 0.5
	if n < -0.3:
		return conifer
	if n < 0.05:
		return "tree_oak1" if pair else "tree_oak2"
	if n < 0.3:
		return "tree_birch1" if pair else "tree_birch2"
	return "maple_tree1" if pair else "maple_tree2"

static func _grow_big_trees(gen, rng: RandomNumberGenerator, stands: FastNoiseLite, frozen: bool) -> void:
	var cells := {}
	for pos in gen.tiles_to_add:
		var tile := gen.tiles_to_add[pos] as SourceTile
		if KIND_OF.has(tile.name_upper) and tile.has_item.is_empty() and not gen.mountain_tiles.has(pos):
			cells[pos / TILE] = String(KIND_OF[tile.name_upper])
	var order: Array = cells.keys()
	order.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	var used := {}
	var counts := {}
	# Blocks of young trees grow into big ones.
	for c: Vector2i in order:
		if used.has(c):
			continue
		var kind := String(cells[c])
		var name := ""
		if rng.randf() < UPROOTED_ODDS and _block_of(gen, cells, used, c, 3) and _ground_of(gen, c) == "green":
			_place(gen, used, c, "prop_uprooted1", 3)
			counts["prop_uprooted1"] = int(counts.get("prop_uprooted1", 0)) + 1
			continue
		if not _block_of(gen, cells, used, c, 2):
			continue
		var roll := rng.randf()
		if roll < LOG_ODDS:
			name = _log_for(kind, rng)
		elif roll < LOG_ODDS + BIG_STUMP_ODDS:
			name = "prop_stump1"
		else:
			name = _big_tree(kind, rng)
		if _ground_of(gen, c) == "taiga":
			if not TAIGA_VARIANTS.has(name):
				continue
			name += "_taiga"
		_place(gen, used, c, name, 2)
		counts[name] = int(counts.get(name, 0)) + 1
	# Maple groves stand on a lattice: lone maples spread onto open ground.
	for c: Vector2i in order:
		if used.has(c) or cells[c] != "maple":
			continue
		var tile := gen.tiles_to_add[c * TILE] as SourceTile
		if tile.route_belongs_to == null or tile.route_belongs_to.name != "maple1":
			continue
		var open := true
		for part in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
			if not _open_ground(gen, used, c + part) or _ground_of(gen, c + part) != "green":
				open = false
				break
		if open:
			var name := _big_tree("maple", rng)
			_place(gen, used, c, name, 2)
			counts[name] = int(counts.get(name, 0)) + 1
	# Trees left standing alone: young trees, some cut down to stumps.
	for c: Vector2i in order:
		if used.has(c) or rng.randf() >= STUMP_ODDS:
			continue
		var tile := gen.tiles_to_add[c * TILE] as SourceTile
		var stump := _stump_for(String(cells[c]), rng)
		tile.set_names(tile.name, stump)
		counts[stump] = int(counts.get(stump, 0)) + 1
	# The forest generator's own Gen 4 trees: some become other kinds.
	for pos in gen.tiles_to_add.keys():
		var tile := gen.tiles_to_add[pos] as SourceTile
		if tile.name != "tree_large1":
			continue
		var c: Vector2i = pos / TILE
		var whole := true
		for part in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
			var other := gen.tiles_to_add.get((c + part) * TILE) as SourceTile
			if other == null or other.name != "tree_large1_noSprite":
				whole = false
				break
		if not whole:
			continue
		var route := tile.route_belongs_to.name if tile.route_belongs_to != null else ""
		var name := ""
		var roll := rng.randf()
		if frozen or route == "taiga1":
			name = _big_tree("spruce", rng) if roll < 0.9 else ""
		elif roll < LOG_ODDS:
			name = _log_for("oak", rng)
		elif roll < LOG_ODDS + BIG_STUMP_ODDS:
			name = "prop_stump1"
		elif rng.randf() < GEN4_MIX:
			var n := stands.get_noise_2d(c.x, c.y)
			name = _big_tree("spruce" if n < -0.3 else "oak" if n < 0.05 else "birch" if n < 0.3 else "maple", rng)
		if name.is_empty() or name == "tree_large1":
			continue
		# Standing in the taiga: the tree comes with the taiga's darker ground.
		if TAIGA_VARIANTS.has(name):
			for side in [Vector2i(-1, 0), Vector2i(2, 0), Vector2i(0, 2), Vector2i(0, -1)]:
				if _ground_of(gen, c + side) == "taiga":
					name += "_taiga"
					break
		_place(gen, used, c, name, 2)
		counts[name] = int(counts.get(name, 0)) + 1
	if not counts.is_empty():
		print("Creature island: big trees %s" % str(counts))

## All w x 2 cells from c (its top-left) are young trees not yet taken, all
## on one kind of ground (the big pictures bring their ground with them).
static func _block_of(gen, cells: Dictionary, used: Dictionary, c: Vector2i, w: int) -> bool:
	var ground := _ground_of(gen, c)
	if ground.is_empty():
		return false
	for dy in 2:
		for dx in w:
			var cell := c + Vector2i(dx, dy)
			if not cells.has(cell) or used.has(cell) or _ground_of(gen, cell) != ground:
				return false
	return true

## "green" for grass the big trees are baked on, "taiga" for the taiga's
## ground (conifers have copies on it), else "".
static func _ground_of(gen, cell: Vector2i) -> String:
	var tile := gen.tiles_to_add.get(cell * TILE) as SourceTile
	if tile == null:
		return ""
	if tile.name == "taiga_green1":
		return "taiga"
	return "green" if _green_ground(tile) else ""

static func _open_ground(gen, used: Dictionary, cell: Vector2i) -> bool:
	var tile := gen.tiles_to_add.get(cell * TILE) as SourceTile
	return (tile != null and not used.has(cell) and not tile.is_water and not tile.is_solid
		and tile.has_item.is_empty() and (tile.name_upper.is_empty() or tile.name_upper.begins_with("leaves_flower"))
		and (_green_ground(tile) or tile.name == "taiga_green1"))

## A visible anchor at c and blockers over the rest of its w x 2 footprint.
static func _place(gen, used: Dictionary, c: Vector2i, name: String, w: int) -> void:
	var blocker := "prop_noSprite" if name.begins_with("prop_") else "tree_large1_noSprite"
	for dy in 2:
		for dx in w:
			var cell := c + Vector2i(dx, dy)
			var tile := gen.tiles_to_add.get(cell * TILE) as SourceTile
			if tile == null:
				continue
			tile.set_names(name if dx == 0 and dy == 0 else blocker, "")
			# The Gen 4 tree draws its coloured sheet, as GenForest2 makes it.
			tile.color = name == "tree_large1"
			gen.pokemon_to_add.erase(cell * TILE)
			used[cell] = true

static func _big_tree(kind: String, rng: RandomNumberGenerator) -> String:
	if kind == "oak" and rng.randf() < GEN4_OAK:
		return "tree_large1"
	return "tree_large1_%s%d" % [kind, rng.randi_range(1, int(BIG_VARIANTS[kind]))]

static func _log_for(kind: String, rng: RandomNumberGenerator) -> String:
	if kind == "birch": return "prop_log3"
	if kind == "spruce": return "prop_log4"
	return ["prop_log1", "prop_log2", "prop_log5"][rng.randi() % 3]

static func _stump_for(kind: String, rng: RandomNumberGenerator) -> String:
	if kind == "spruce": return "stump_spruce1" if rng.randf() < 0.75 else "stump_snapped1"
	if kind == "birch": return "stump_birch1"
	return ["stump_oak1", "stump_mossy1", "stump_snapped1"][rng.randi() % 3]
