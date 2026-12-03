extends RefCounted
## Creature Game: rivers rise in spring. The sand bank along a river goes
## under water and the grass behind it becomes the new bank; when spring ends
## the river drains back. Bridges grow over the flooded bank so they still
## reach dry land.
##
## plan() works on any dictionary of tiles keyed by pixel position (the
## generator's result or the loaded world), so the walk probe can check the
## spring layout with exactly the cells the game floods.

const RIVER_ROUTE := "wooded_lake_water1"
const TILE := 16
const SIDES: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const AROUND: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]

static func _tile(tiles: Dictionary, cell: Vector2i) -> SourceTile:
	return tiles.get(cell * TILE) as SourceTile

static func is_river(tile: SourceTile) -> bool:
	return tile != null and tile.name == "water2" and tile.route_belongs_to != null \
		and tile.route_belongs_to.name == RIVER_ROUTE

## A river's sand bank, free to go under water.
static func _bank(tile: SourceTile) -> bool:
	return tile != null and tile.name == "sand3" and tile.name_upper.is_empty() \
		and tile.biome != "mountain" and tile.has_item.is_empty()

## Plain grass that can become the new bank.
static func _grass(tile: SourceTile) -> bool:
	return tile != null and tile.name.begins_with("green") and tile.name_upper.is_empty() \
		and not tile.is_water and not tile.is_solid and not tile.is_ledge and tile.has_item.is_empty()

## Ground anyone can walk over on foot.
static func _open(tile: SourceTile) -> bool:
	return tile != null and not tile.is_solid and not tile.is_ledge and not tile.is_lava \
		and not tile.is_bottom_mtn_layer and not ("ledges" in tile.name_upper)

## cell -> new base name ("water2", "bridge1" or "sand3"). `skip` holds cells
## that must be left alone (built on, edited, a player standing there).
static func plan(tiles: Dictionary, skip: Dictionary = {}) -> Dictionary:
	var rivers: Array[Vector2i] = []
	var bridges: Array[Vector2i] = []
	for tile: SourceTile in tiles.values():
		scan(tile, rivers, bridges)
	return plan_from(tiles, rivers, bridges, skip)

## Sorts one tile into river water or bridge (the game scans in slices).
static func scan(tile: SourceTile, rivers: Array[Vector2i], bridges: Array[Vector2i]) -> void:
	if tile.name == "bridge1":
		bridges.append(tile.position / TILE)
	elif is_river(tile):
		rivers.append(tile.position / TILE)

static func plan_from(tiles: Dictionary, rivers: Array[Vector2i], bridges: Array[Vector2i], skip: Dictionary) -> Dictionary:
	var banks := {}
	for cell in rivers:
		for step in AROUND:
			var near := cell + step
			if not banks.has(near) and not skip.has(near) and _bank(_tile(tiles, near)):
				banks[near] = true
	# Only where the ground behind the bank is open: along bushes, trees,
	# cliffs or ledges the bank is the only way along the river, so it stays.
	# (Where the bank floods, its open ground becomes the new bank, and that
	# new bank joins the dry stretches on either side.)
	for cell in banks.keys():
		for step in AROUND:
			var near: Vector2i = cell + step
			if banks.has(near):
				continue
			var tile := _tile(tiles, near)
			if tile != null and tile.is_water:
				continue
			if not _open(tile):
				banks.erase(cell)
				break
	var out := {}
	# Bridges reach on across the flooded bank to the new dry ground.
	for bridge in bridges:
		for step in SIDES:
			var behind := _tile(tiles, bridge - step)
			if behind == null or not (behind.is_water or behind.name == "bridge1"):
				continue
			var cell := bridge + step
			while banks.has(cell) and not out.has(cell):
				out[cell] = "bridge1"
				cell += step
	for cell in banks:
		if not out.has(cell):
			out[cell] = "water2"
	# The grass behind the flooded bank becomes the new bank.
	var new_banks := {}
	for cell in out:
		if out[cell] != "water2":
			continue
		for step in AROUND:
			var near: Vector2i = cell + step
			if out.has(near) or new_banks.has(near) or skip.has(near):
				continue
			if _grass(_tile(tiles, near)):
				new_banks[near] = true
	for cell in new_banks:
		out[cell] = "sand3"
	return out

## Whether a tile is still what the plan expected (the game floods over
## several frames, and the player may have changed something meanwhile).
static func still_fits(tile: SourceTile, target: String) -> bool:
	return _grass(tile) if target == "sand3" else _bank(tile)

## Applies a plan to tiles; returns cell -> [base, upper, route] of what was there.
static func apply(tiles: Dictionary, flood: Dictionary, river_route: SourceRoute = null) -> Dictionary:
	var before := {}
	var route := river_route if river_route != null else SourceRoute.new(RIVER_ROUTE, 30)
	for cell in flood:
		var tile := _tile(tiles, cell)
		if tile == null:
			continue
		before[cell] = [tile.name, tile.name_upper, tile.route_belongs_to]
		tile.set_names(String(flood[cell]), "")
		if flood[cell] == "water2":
			tile.route_belongs_to = route
	return before
