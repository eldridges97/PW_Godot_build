extends SceneTree
# Big landmass crossing in the real game (not headless): loads one landmass
# piece, puts the player surfing in the strait on a joined side, shoots, then
# crosses through main.gd and shoots the arrival on the next piece.
#   -- OUT HOME_SEED GRID_X GRID_Y SIDE(L/R/U/D) [ALONG_FRACTION]
var main: Node
func _initialize() -> void:
	_run.call_deferred()
func _shot(out: String, name: String) -> void:
	for c in main.get_node("UI").get_children():
		if c is CanvasItem: (c as CanvasItem).visible = false
	for layer in main.find_children("*", "CanvasLayer", true, false):
		if layer.name != "UI": (layer as CanvasLayer).visible = false
	for i in 5: await process_frame
	root.get_texture().get_image().save_png(out + "/" + name + ".png")
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	var home := int(args[1])
	var grid := Vector2i(int(args[2]), int(args[3]))
	var side: String = args[4]
	var along := float(args[5]) if args.size() > 5 else 0.5
	var direction: Vector2i = {"L": Vector2i.LEFT, "R": Vector2i.RIGHT, "U": Vector2i.UP, "D": Vector2i.DOWN}[side]
	SourceWorldCache.online_namespace = "probe_cross_landmass"
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 30: await process_frame
	main.adjacent_worlds["0,0"] = {"seed": home, "size": 1}
	main.current_world_grid = grid
	var island: Dictionary = main.archipelago.island_for(grid)
	print("PIECE ", grid, " ", island, " hint ", load("res://scripts/island_recipe.gd").landmass_hints.get(int(island.seed), {}))
	await main.world.generate_world(int(island.seed), int(island.size), false)
	main.started = true
	var world: Node = main.world
	world.set_gameplay_enabled(true)
	world.visible = true
	world.encounter_grace_remaining = 9999.0
	print("RECIPE ", world.exact_world.recipe.get("label"), " ", world.exact_world.recipe.get("landmass", {}).get("join"))
	var b: Rect2i = world.get_map_bounds()
	# A water cell in the strait, two cells in from the map edge.
	var cell := b.position + Vector2i(Vector2(b.size) * along)
	match direction:
		Vector2i.LEFT: cell.x = b.position.x + 1
		Vector2i.RIGHT: cell.x = b.end.x - 2
		Vector2i.UP: cell.y = b.position.y + 1
		_: cell.y = b.end.y - 2
	var surfer := {"species": "lapras", "nickname": "LAPRAS", "level": 50, "hp": 150, "max_hp": 150, "moves": ["SURF"]}
	world.player.position = world._cell_center(cell)
	print("SURF ok ", world.set_active_field_move(surfer, "SURF", true))
	world.player.facing = Vector2(direction)
	for i in 120: await process_frame
	world.encounter_grace_remaining = 9999.0
	await _shot(out, "strait_before")
	var before: Vector2i = world._player_cell()
	main.edge_travel_busy = true
	var t := Time.get_ticks_msec()
	await main._cross_to_adjacent_world(direction)
	print("CROSS ", Time.get_ticks_msec() - t, " ms grid ", main.current_world_grid, " from cell ", before, " to ", world._player_cell(), " bounds ", world.get_map_bounds(), " label ", world.exact_world.recipe.get("label"))
	world.encounter_grace_remaining = 9999.0
	for i in 240: await process_frame
	await _shot(out, "strait_after")
	# Back toward the piece just left (now cached): the far coast across the
	# strait should appear once the archipelago has preloaded it.
	b = world.get_map_bounds()
	var back := -direction
	cell = world._player_cell()
	match back:
		Vector2i.LEFT: cell.x = b.position.x
		Vector2i.RIGHT: cell.x = b.end.x - 1
		Vector2i.UP: cell.y = b.position.y
		_: cell.y = b.end.y - 1
	world.player.position = world._cell_center(cell)
	world.player.facing = Vector2(back)
	main._show_flying_edge_sky()
	var waited := Time.get_ticks_msec()
	while main.archipelago.prepared.is_empty() and Time.get_ticks_msec() - waited < 90000:
		world.encounter_grace_remaining = 9999.0
		await process_frame
	print("PRELOAD ", not main.archipelago.prepared.is_empty(), " after ", Time.get_ticks_msec() - waited, " ms")
	for i in 180: await process_frame
	await _shot(out, "far_coast")
	quit()
