extends SceneTree
# Crossing as a player does it: F1 panel open, "To nearest map edge", then the
# game's own edge check starts the crossing.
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
	print("CROSS debug node ", dbg)
	dbg.panel.visible = true
	dbg._to_map_edge()
	print("CROSS status: ", dbg.status.text, " cell ", main.world._player_cell(), " move ", main.world.active_field_move)
	var b: Rect2i = main.world.get_map_bounds()
	var cell: Vector2i = main.world._player_cell()
	var t := Time.get_ticks_msec()
	# push the player just past the nearest edge, as flying on would
	var face: Vector2 = main.world.player.facing
	main.world.player.position += face * 16.0 * 8.0
	for i in 600:
		await process_frame
		if main.edge_travel_busy: break
	print("CROSS edge check started crossing: ", main.edge_travel_busy, " after ", Time.get_ticks_msec() - t, " ms")
	while main.edge_travel_busy:
		await process_frame
		if Time.get_ticks_msec() - t > 400000: print("CROSS TIMEOUT"); break
	print("CROSS done ms ", Time.get_ticks_msec() - t, " grid ", main.current_world_grid, " player ", main.world._player_cell(), " bounds ", main.world.get_map_bounds(), " move ", main.world.active_field_move)
	for i in 120: await process_frame
	print("CROSS still alive; info: ", dbg.info.text.replace("\n", " | "))
	quit()
