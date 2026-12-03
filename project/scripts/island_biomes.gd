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
##     shallows and the beach behind turns to mud.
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
const NEIGHBOURS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

static func apply(gen) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([int(gen.recipe.get("seed", 0)), "island_biomes", 1])
	_ash_fields(gen, rng)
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
