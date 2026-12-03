extends SceneTree
# Crossing with preload: home 626262:1, go to the north edge, wait for the
# archipelago to preload the cached neighbour, then cross; time each part.
var main: Node
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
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
	var base: Node = main.world.get_node("GroundLayer/ExactBaseTileStream")
	var upper: Node = main.world.get_node("DecorLayer/ExactUpperTileStream")
	var worst := 0.0
	var frames := 0
	var second_start := Time.get_ticks_msec()
	var second_frames := 0
	var fps_list: Array = []
	var last := Time.get_ticks_usec()
	var base_done := -1
	var upper_done := -1
	while Time.get_ticks_msec() - t2 < 40000:
		await process_frame
		var now := Time.get_ticks_usec()
		worst = maxf(worst, (now - last) / 1000.0)
		if (now - last) > 60000 and false: print("CROSS long frame %d ms at %d ms" % [(now - last) / 1000, Time.get_ticks_msec() - t2])
		last = now
		second_frames += 1
		if Time.get_ticks_msec() - second_start >= 1000:
			fps_list.append(second_frames); second_frames = 0; second_start = Time.get_ticks_msec()
		if base_done < 0 and not base.progressive_pending: base_done = Time.get_ticks_msec() - t2
		if upper_done < 0 and not upper.progressive_pending: upper_done = Time.get_ticks_msec() - t2
		if base_done >= 0 and upper_done >= 0 and not main.world.arrival_finishing and fps_list.size() >= 5: break
	print("CROSS after arrival: fps per second ", fps_list, " worst frame ", int(worst), " ms; far ground done ", base_done, " ms, far upper done ", upper_done, " ms, finishing ", main.world.arrival_finishing)
	quit()
