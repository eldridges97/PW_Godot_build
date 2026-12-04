extends Node

# Creature Game: the far coast across a big landmass strait (phase 6).
#
# A landmass piece's map ends in the middle of the strait, so past the edge
# there was only open water where the next piece's coast should be. When the
# next piece is already loaded for the crossing (creature_archipelago.gd
# preload, near the edge and heading for it), this draws a strip of its real
# tiles beyond the map edge, shifted into this map's coordinates exactly
# where the crossing arrives (pieces line up cell for cell along the seam).
# It is only a picture: no collision, nothing to walk on, and it goes away
# when the player turns back, crosses or leaves the overworld.

const DEPTH := 26          # cells of the far piece drawn past the edge
const HALF_WIDTH := 70     # cells along the edge each side of the player
const REBUILD_AT := 40     # rebuild once the player moved this far along it
const SHOW_WITHIN := 60    # cells from the edge
const SIDES := {Vector2i.LEFT: "L", Vector2i.RIGHT: "R", Vector2i.UP: "U", Vector2i.DOWN: "D"}
const LAYER_SCRIPT = preload("res://scripts/source_resident_tile_layer.gd")

var archipelago: Node
var timer := 0.0
var layers: Array[Node] = []
var built_key := ""          # "grid:direction:seed"
var built_along := 0
var built_world: Node = null

func _ready() -> void:
	name = "CreatureFarCoast"
	archipelago = get_parent()

func _process(delta: float) -> void:
	timer += delta
	if timer < 0.5:
		return
	timer = 0.0
	var main: Node = archipelago.main
	var world = main.get("world")
	if world == null or not is_instance_valid(world) or not bool(main.get("started")) \
			or bool(main.get("generating")) or bool(main.get("edge_travel_busy")) \
			or not bool(world.get("generated")) or String(world.active_area_id) != "OVERWORLD" \
			or world.exact_world == null:
		clear()
		return
	var prepared: Dictionary = archipelago.prepared
	if prepared.is_empty():
		clear()
		return
	var direction: Vector2i = Vector2i(prepared.grid) - Vector2i(main.current_world_grid)
	var landmass: Dictionary = world.exact_world.recipe.get("landmass", {})
	if not SIDES.has(direction) or String(SIDES[direction]) not in landmass.get("join", []) \
			or archipelago._edge_distance(direction) > SHOW_WITHIN:
		clear()
		return
	var cell: Vector2i = world._player_cell()
	var along := cell.y if direction.x != 0 else cell.x
	var key := "%s:%s:%d" % [main.current_world_grid, direction, int(prepared.seed)]
	if key == built_key and built_world == world and absi(along - built_along) < REBUILD_AT:
		return
	clear()
	_build(world, prepared.exact_world, direction, along)
	built_key = key
	built_along = along
	built_world = world

func clear() -> void:
	for layer in layers:
		if is_instance_valid(layer):
			layer.queue_free()
	layers.clear()
	built_key = ""
	built_world = null

func _build(world: Node, far_world, direction: Vector2i, along: int) -> void:
	var here: Rect2i = world.get_map_bounds()
	var there: Rect2i = far_world.bounds()
	# Cells of the far piece to copy, and the shift into this map.
	var copy: Rect2i
	var shift: Vector2i
	match direction:
		Vector2i.RIGHT:
			copy = Rect2i(there.position.x, along - HALF_WIDTH, DEPTH, HALF_WIDTH * 2)
			shift = Vector2i(here.end.x - there.position.x, 0)
		Vector2i.LEFT:
			copy = Rect2i(there.end.x - DEPTH, along - HALF_WIDTH, DEPTH, HALF_WIDTH * 2)
			shift = Vector2i(here.position.x - there.end.x, 0)
		Vector2i.DOWN:
			copy = Rect2i(along - HALF_WIDTH, there.position.y, HALF_WIDTH * 2, DEPTH)
			shift = Vector2i(0, here.end.y - there.position.y)
		_:
			copy = Rect2i(along - HALF_WIDTH, there.end.y - DEPTH, HALF_WIDTH * 2, DEPTH)
			shift = Vector2i(0, here.position.y - there.end.y)
	copy = copy.intersection(there)
	var tiles := {}
	# Copies are not world tiles: keep them out of the changed-cell table the
	# real terrain layers refresh from.
	var quiet_before := SourceTile.quiet_thread_id
	SourceTile.quiet_thread_id = OS.get_thread_caller_id()
	for y in range(copy.position.y, copy.end.y):
		for x in range(copy.position.x, copy.end.x):
			var tile: SourceTile = far_world.tile_at(Vector2i(x, y))
			if tile == null:
				continue
			var at := (Vector2i(x, y) + shift) * 16
			tiles[at] = tile.copy_at(at)
	SourceTile.quiet_thread_id = quiet_before
	if tiles.is_empty():
		return
	for upper in [false, true]:
		var layer = LAYER_SCRIPT.new()
		layer.name = "FarCoastUpper" if upper else "FarCoastBase"
		layer.z_index = 2 if upper else -20
		world.get_node("DecorLayer" if upper else "GroundLayer").add_child(layer)
		layer.configure(tiles, world.player, upper, 16, true, true)
		layer.build_resident_async()
		layers.append(layer)
	print("Creature far coast: %d tiles of the next piece drawn past the %s edge" % [tiles.size(), SIDES[direction]])
