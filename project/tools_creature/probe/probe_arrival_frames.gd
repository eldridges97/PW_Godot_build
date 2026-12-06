extends SceneTree
## Frame times for 30 s after crossing into a new zone (vsync off): 1 s
## windows with avg / worst frame and what is still building. Frames over
## 50 ms are listed with the script time.  -- [SEED] [SIZE]
var main: Node
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var seed_value := int(args[0]) if args.size() > 0 else 626262
	var size_index := int(args[1]) if args.size() > 1 else 1
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	SourceWorldCache.online_namespace = "probe_arrival_frames"
	if not OS.get_environment("POKEWILDS_PROBE_SEASON").is_empty():
		load("res://scripts/creature_seasons.gd").forced = int(OS.get_environment("POKEWILDS_PROBE_SEASON"))
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 30: await process_frame
	await main.world.generate_world(seed_value, size_index, false)
	main.started = true
	main.world.set_gameplay_enabled(true)
	for i in 60: await process_frame
	var dbg: Node = null
	for c in main.get_children():
		if c.has_method("_to_map_edge"): dbg = c
	dbg._set_flag("no_wild_encounters", true)
	dbg._to_map_edge()
	main.world.player.position -= main.world.player.facing * 16.0 * 30.0
	var t := Time.get_ticks_msec()
	while main.archipelago.prepared.is_empty() and Time.get_ticks_msec() - t < 2000:
		await process_frame
	print("ARR prepared after ", Time.get_ticks_msec() - t, " ms")
	main.world.player.position += main.world.player.facing * 16.0 * 38.0
	for i in 600:
		await process_frame
		if main.edge_travel_busy: break
	var t_cross := Time.get_ticks_msec()
	while main.edge_travel_busy: await process_frame
	print("ARR crossing busy for ", Time.get_ticks_msec() - t_cross, " ms")
	var base: Node = main.world.get_node("GroundLayer/ExactBaseTileStream")
	var started := Time.get_ticks_msec()
	var last := Time.get_ticks_usec()
	for second in 30:
		var times: Array = []
		var w0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - w0 < 1000:
			await process_frame
			var now := Time.get_ticks_usec()
			var ms := (now - last) / 1000.0
			times.append(ms)
			if ms > 50.0:
				print("ARR   slow %.0f ms (script %.0f ms) at %.1f s %s" % [ms, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, (Time.get_ticks_msec() - started) / 1000.0, main.world.get("tmp_phase")])
			last = now
		times.sort()
		var total := 0.0
		for x in times: total += x
		print("ARR t=%2d frames %4d avg %6.2f max %7.2f finishing=%s far_pending=%s" % [second, times.size(), total / times.size(), times[-1], main.world.get("arrival_finishing"), base.progressive_pending])
	quit()
