extends SceneTree
# Crossing with preload: home 626262:1, go to the north edge, wait for the
# archipelago to preload the cached neighbour, then cross; time each part.
var main: Node
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 30: await process_frame
	await main.world.generate_world(626262, 1, false)
	main.started = true
	main.world.set_gameplay_enabled(true)
	var dbg: Node = null
	for c in main.get_children():
		if c.has_method("_to_map_edge"): dbg = c
	# As in a real game: the Gen 3 pack / seasons have bumped the art generation.
	load("res://scripts/tile_sheet.gd").generation += 2
	for i in 60: await process_frame
	dbg._to_map_edge()
	# back off 30 cells from the edge, facing it, inside the preload range
	main.world.player.position -= main.world.player.facing * 16.0 * 30.0
	print("CROSS at edge; neighbour ", main.archipelago.island_for(Vector2i(0, -1)))
	var t := Time.get_ticks_msec()
	while main.archipelago.prepared.is_empty() and Time.get_ticks_msec() - t < 60000:
		await process_frame
	print("CROSS preloaded: ", not main.archipelago.prepared.is_empty(), " after ", Time.get_ticks_msec() - t, " ms")
	main.world.player.position += main.world.player.facing * 16.0 * 38.0
	t = Time.get_ticks_msec()
	for i in 600:
		await process_frame
		if main.edge_travel_busy: break
	while main.edge_travel_busy: await process_frame
	print("CROSS control back after ", Time.get_ticks_msec() - t, " ms; grid ", main.current_world_grid, " finishing ", main.world.arrival_finishing)
	var t2 := Time.get_ticks_msec()
	while main.world.arrival_finishing and Time.get_ticks_msec() - t2 < 120000: await process_frame
	print("CROSS island finished ", Time.get_ticks_msec() - t2, " ms after control; wild ", main.world.wild_pokemon.size(), " interiors ", main.world.source_area_layers.size())
	quit()
