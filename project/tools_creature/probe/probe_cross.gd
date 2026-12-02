extends SceneTree
# Headless end-to-end sea crossing through main.gd (home island 626262:1, fly west).
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 30: await process_frame
	await main.world.generate_world(626262, 1, false)
	main.started = true
	main.world.set_gameplay_enabled(true)
	var flyer := {"species": "pidgeot", "nickname": "PIDGEOT", "level": 50, "hp": 150, "max_hp": 150, "moves": ["FLY"], "creature_debug_flyer": true}
	print("CROSS fly ok ", main.world.set_active_field_move(flyer, "FLY"))
	var b: Rect2i = main.world.get_map_bounds()
	main.world.player.position = main.world._cell_center(Vector2i(b.position.x - 1, b.position.y + b.size.y / 2))
	var t := Time.get_ticks_msec()
	print("CROSS start, neighbour ", main.archipelago.island_for(Vector2i(-1, 0)))
	main.edge_travel_busy = true
	await main._cross_to_adjacent_world(Vector2i.LEFT)
	print("CROSS done ms ", Time.get_ticks_msec() - t, " grid ", main.current_world_grid, " seed ", main.world.world_seed, " player cell ", main.world._player_cell(), " bounds ", main.world.get_map_bounds())
	for i in 120: await process_frame
	print("CROSS still alive")
	quit()
