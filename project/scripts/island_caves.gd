extends RefCounted
## Creature Game: caves (world generation phase 5). A cave mouth (a heap of
## boulders with an opening, cave_mouth1) stands at the foot of a terrace rim
## on mountain or mesa ground; inside are two floors of winding cellular-automaton chambers: rock caves with boulders on
## the first floor, a crystal cavern below, joined by a ladder.
##
## Each floor is an interior layer like the mine's (source_interior_generator
## turns it into an INTERIOR_<layer> area). Layers share the island's pixel
## coordinates; the first floor's exit (cave1_entrance1) sits on the same
## cell as the surface mouth, which is how the game links the two. The ladder
## down ("stairs" in its name, no "up") leads to the layer below at the same
## cell, where the ladder up leads back.
##
## Coordinates here are the generator's (Java Y-up): +y is screen-up, so a
## cave grows "north" (up the screen) from its mouth.

const TILE := 16
## Cave k uses layers FIRST_LAYER + 2k (first floor) and one below (deep floor).
const FIRST_LAYER := 81
const MAX_CAVES := 3
## Mouths keep this far apart (cells).
const CAVE_SPACING := 70
## Each floor is generated inside a box this big (cells), mouth at bottom centre.
const BOX := Vector2i(40, 30)
const MIN_FLOOR_CELLS := 260
const FLOOR := "cave1_floor1"
const ROCK := "cave1_floor2"
const ROUTES := {0: "cave_rock1", 1: "cave_deep1"}
const ROCK_DECOR := ["cave_boulder1", "cave_boulder2", "cave_rocks1", "cave_spike1"]
const DEEP_DECOR := ["cave_crystal_purple", "cave_crystal_green", "cave_crystal_red", "cave_crystal_yellow", "cave_crystal_purple", "cave_boulder1"]
const ITEMS := [["hard stone", 1], ["escape rope", 1], ["moon stone", 1], ["star piece", 1], ["ultra ball", 2]]
const DEEP_ITEMS := [["star piece", 2], ["dusk stone", 1], ["shiny stone", 1], ["dawn stone", 1], ["rare candy", 1], ["hard stone", 1]]

static func apply(gen) -> void:
	if not bool(gen.recipe.get("caves", true)):
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([int(gen.recipe.get("seed", 0)), "island_caves", 1])
	var mouths := _find_mouths(gen)
	mouths.sort()
	for i in range(mouths.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap = mouths[i]
		mouths[i] = mouths[j]
		mouths[j] = swap
	var placed: Array[Vector2i] = []
	for mouth: Vector2i in mouths:
		if placed.size() >= MAX_CAVES:
			break
		var crowded := false
		for other in placed:
			if Vector2(mouth - other).length() < CAVE_SPACING:
				crowded = true
				break
		if crowded:
			continue
		if _build_cave(gen, rng, mouth, FIRST_LAYER + 2 * placed.size()):
			placed.append(mouth)

## Open ground at the foot of a terrace rim: the rim runs along the cell
## screen-above (overworld cells keep +y = screen-down), with open ground to
## walk up from below. The mouth (cave_mouth1, drawn like a tree) stands on
## the cell and rises over the rim. Mountain or mesa ground only.
static func _find_mouths(gen) -> Array:
	var found: Array = []
	for raw_tile in gen.tiles_to_add.values():
		var tile := raw_tile as SourceTile
		if not gen.mountain_tiles.has(tile.position) and not tile.name.begins_with("desert") \
				and not tile.name.begins_with("sand") and not tile.name.begins_with("snow"):
			continue
		if not _plain(tile):
			continue
		var cell := tile.position / TILE
		var fits := true
		for step in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1)]:
			if not _rim(_tile(gen, cell + step)):
				fits = false
				break
		if not fits:
			continue
		for step in [Vector2i(0, 1), Vector2i(0, 2), Vector2i(-1, 1), Vector2i(1, 1)]:
			if not _open(_tile(gen, cell + step)):
				fits = false
				break
		if fits:
			found.append(cell)
	return found

static func _tile(gen, cell: Vector2i) -> SourceTile:
	return gen.tiles_to_add.get(cell * TILE) as SourceTile

## A straight run of terrace rim.
static func _rim(tile: SourceTile) -> bool:
	return tile != null and tile.name_upper.begins_with("ledges3") and not ("inner" in tile.name_upper)

## Bare open ground the mouth can stand on.
static func _plain(tile: SourceTile) -> bool:
	return _open(tile) and tile.name_upper.is_empty() and not tile.is_grass

static func _open(tile: SourceTile) -> bool:
	return tile != null and not tile.is_solid and not tile.is_water and not tile.is_ledge \
		and not tile.is_lava and not ("ledges" in tile.name_upper) and tile.has_item.is_empty() \
		and not ("door" in tile.name + tile.name_upper) and not ("stairs" in tile.name + tile.name_upper)

static func _build_cave(gen, rng: RandomNumberGenerator, mouth: Vector2i, layer: int) -> bool:
	# Box cell (i, j): j = 0 is the bottom row; the exit is (BOX.x / 2, 1).
	var origin := mouth - Vector2i(BOX.x / 2, 1)
	var exit := Vector2i(BOX.x / 2, 1)
	var first := _carve(rng, [exit + Vector2i(0, 1)])
	if first.size() < MIN_FLOOR_CELLS:
		return false
	# The ladder down: the floor cell farthest (on foot) from the exit.
	var distance := _distances(first, exit + Vector2i(0, 1))
	var ladder := exit + Vector2i(0, 1)
	for cell in distance:
		if int(distance[cell]) > int(distance[ladder]):
			ladder = cell
	var deep := _carve(rng, [ladder])
	if deep.size() < MIN_FLOOR_CELLS:
		return false
	var level := 25
	var surface := _tile(gen, mouth + Vector2i(0, 1))
	if surface != null and surface.route_belongs_to != null:
		level = surface.route_belongs_to.level
	var rock_route := SourceRoute.new(String(ROUTES[0]), level)
	var deep_route := SourceRoute.new(String(ROUTES[1]), level + 6)
	var top_layer := _layer(gen, rng, origin, first, rock_route, ROCK_DECOR, ITEMS, 2, [exit + Vector2i(0, 1), ladder])
	var exit_pos := (origin + exit) * TILE
	top_layer[exit_pos] = SourceTile.new("cave1_entrance1", exit_pos, "", true, rock_route)
	var ladder_pos := (origin + ladder) * TILE
	top_layer[ladder_pos] = SourceTile.new(FLOOR, ladder_pos, "stairs_down_cave1", true, rock_route)
	var deep_layer := _layer(gen, rng, origin, deep, deep_route, DEEP_DECOR, DEEP_ITEMS, 3, [ladder])
	deep_layer[ladder_pos] = SourceTile.new(FLOOR, ladder_pos, "stairs_up_cave1", true, deep_route)
	gen._merge_interior_layer(layer, top_layer)
	gen._merge_interior_layer(layer - 1, deep_layer)
	# The mouth.
	var face := _tile(gen, mouth)
	face.set_names(face.name, "cave_door1")
	print("Creature: cave at cell %s (layers %d/%d, %d + %d floor cells)" % [str(mouth), layer, layer - 1, first.size(), deep.size()])
	return true

## Cellular-automaton chambers grown from the given seed cells; returns the
## floor cells (box coordinates) reachable from the first seed.
static func _carve(rng: RandomNumberGenerator, seeds: Array) -> Dictionary:
	var open := {}
	for j in range(BOX.y):
		for i in range(BOX.x):
			if i >= 2 and j >= 2 and i < BOX.x - 2 and j < BOX.y - 2 and rng.randf() < 0.56:
				open[Vector2i(i, j)] = true
	for seed_cell in seeds:
		for d in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			open[seed_cell + d] = true
	for _pass in range(5):
		var next := {}
		for j in range(2, BOX.y - 2):
			for i in range(2, BOX.x - 2):
				var cell := Vector2i(i, j)
				var walls := 0
				for dy in range(-1, 2):
					for dx in range(-1, 2):
						if (dx != 0 or dy != 0) and not open.has(cell + Vector2i(dx, dy)):
							walls += 1
				if walls < 4 or (walls == 4 and open.has(cell)):
					next[cell] = true
		open = next
		for seed_cell in seeds:
			for d in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				open[seed_cell + d] = true
	# Walls one cell thin (floor on both sides) give no clean edge art; open them.
	for _pass in range(3):
		for j in range(2, BOX.y - 2):
			for i in range(2, BOX.x - 2):
				var cell := Vector2i(i, j)
				if open.has(cell):
					continue
				if (open.has(cell + Vector2i(1, 0)) and open.has(cell + Vector2i(-1, 0))) \
						or (open.has(cell + Vector2i(0, 1)) and open.has(cell + Vector2i(0, -1))):
					open[cell] = true
	# Keep what connects to the first seed.
	var reached := _distances(open, seeds[0])
	var floor_cells := {}
	for cell in reached:
		floor_cells[cell] = true
	return floor_cells

static func _distances(cells: Dictionary, start: Vector2i) -> Dictionary:
	var distance := {start: 0}
	var queue: Array[Vector2i] = [start]
	var head := 0
	while head < queue.size():
		var cell := queue[head]
		head += 1
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var next: Vector2i = cell + d
			if cells.has(next) and not distance.has(next):
				distance[next] = int(distance[cell]) + 1
				queue.append(next)
	return distance

## Tiles for one floor: floor cells, wall edges facing them, rock fill around,
## decor in open spots, items. `keep_clear` cells (exit, ladders) get nothing.
static func _layer(gen, rng: RandomNumberGenerator, origin: Vector2i, floor_cells: Dictionary,
		route: SourceRoute, decor: Array, items: Array, item_count: int, keep_clear: Array) -> Dictionary:
	var layer := {}
	for j in range(BOX.y):
		for i in range(BOX.x):
			var cell := Vector2i(i, j)
			var pos := (origin + cell) * TILE
			if floor_cells.has(cell):
				layer[pos] = SourceTile.new(FLOOR, pos, "", true, route)
			else:
				layer[pos] = SourceTile.new(_wall_name(floor_cells, cell), pos, "", true, route)
	# Decor and items only where all eight neighbours are floor and nothing
	# else is close, so they never close a passage.
	var spots: Array[Vector2i] = []
	for cell in floor_cells:
		var clear := true
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				if not floor_cells.has(cell + Vector2i(dx, dy)):
					clear = false
		for kept in keep_clear:
			if (cell - Vector2i(kept)).length_squared() <= 8:
				clear = false
		if clear:
			spots.append(cell)
	spots.sort()
	for i in range(spots.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap = spots[i]
		spots[i] = spots[j]
		spots[j] = swap
	var used := {}
	var wanted := maxi(item_count, floor_cells.size() / 16)
	var placed := 0
	for cell in spots:
		if placed >= wanted + item_count:
			break
		var near := false
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				if used.has(cell + Vector2i(dx, dy)):
					near = true
		if near:
			continue
		used[cell] = true
		var tile := layer[(origin + cell) * TILE] as SourceTile
		if placed < item_count:
			var item: Array = items[rng.randi_range(0, items.size() - 1)]
			tile.set_names(FLOOR, "pokeball1")
			tile.has_item = String(item[0])
			tile.has_item_amount = int(item[1])
		else:
			tile.set_names(FLOOR, String(decor[rng.randi_range(0, decor.size() - 1)]))
		placed += 1
	return layer

## Wall art for a rock cell, by where the floor is (Java Y-up: +y is north).
## Rock with no floor next to it is plain fill.
static func _wall_name(floor_cells: Dictionary, cell: Vector2i) -> String:
	var n := floor_cells.has(cell + Vector2i(0, 1))
	var s := floor_cells.has(cell + Vector2i(0, -1))
	var e := floor_cells.has(cell + Vector2i(1, 0))
	var w := floor_cells.has(cell + Vector2i(-1, 0))
	if n and e: return "cave1_tr1"
	if n and w: return "cave1_tl1"
	if s and e: return "cave1_br1"
	if s and w: return "cave1_bl1"
	if n: return "cave1_up1"
	if s: return "cave1_down1"
	if e: return "cave1_right1"
	if w: return "cave1_left1"
	if floor_cells.has(cell + Vector2i(1, -1)): return "cave1_br_inner"
	if floor_cells.has(cell + Vector2i(-1, -1)): return "cave1_bl_inner"
	if floor_cells.has(cell + Vector2i(1, 1)) or floor_cells.has(cell + Vector2i(-1, 1)): return "cave1_up1"
	return ROCK
