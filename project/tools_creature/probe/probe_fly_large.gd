extends SceneTree
## Frame times while flying around a freshly generated world (vsync off),
## in 5 s windows, with what else is running at the time (the arrival
## finishing the island, neighbour generation).  -- SEED SIZE [SECONDS]
var main: Node
func _initialize() -> void:
	_run.call_deferred()
func _push(x: float, y: float) -> void:
	for axis in [[JOY_AXIS_LEFT_X, x], [JOY_AXIS_LEFT_Y, y]]:
		var e := InputEventJoypadMotion.new()
		e.axis = axis[0]
		e.axis_value = axis[1]
		Input.parse_input_event(e)
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var seed_value := int(args[0])
	var size_index := int(args[1])
	var seconds := int(args[2]) if args.size() > 2 else 60
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	SourceWorldCache.online_namespace = "probe_fly_large"
	# POKEWILDS_PROBE_SEASON=N forces a season (0 spring .. 3 winter).
	if not OS.get_environment("POKEWILDS_PROBE_SEASON").is_empty():
		load("res://scripts/creature_seasons.gd").forced = int(OS.get_environment("POKEWILDS_PROBE_SEASON"))
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 30: await process_frame
	var t0 := Time.get_ticks_msec()
	await main.world.generate_world(seed_value, size_index, false)
	print("FLYL generated in ", Time.get_ticks_msec() - t0, " ms")
	main.started = true
	var world: Node = main.world
	world.set_gameplay_enabled(true)
	world.visible = true
	var dbg: Node = null
	for c in main.get_children():
		if c.has_method("_toggle_fly"): dbg = c
	dbg._set_flag("no_wild_encounters", true)
	dbg._toggle_fly()
	for i in 60: await process_frame
	# A slow square spiral so the flight keeps reaching new ground.
	var dirs := [Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1)]
	var leg := 0
	var started := Time.get_ticks_msec()
	while Time.get_ticks_msec() - started < seconds * 1000:
		var d: Vector2 = dirs[leg % 4]
		_push(d.x, d.y)
		leg += 1
		var times: Array = []
		var last := Time.get_ticks_usec()
		var w0 := Time.get_ticks_msec()
		var cell0: Vector2i = world._player_cell()
		while Time.get_ticks_msec() - w0 < 5000:
			await process_frame
			var now := Time.get_ticks_usec()
			times.append((now - last) / 1000.0)
			if (now - last) > 300000:
				print("FLYL slow frame %d ms: process %.0f ms physics %.0f ms nav %.0f; objects %d nodes %d draw calls %d" % [(now - last) / 1000,
					Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
					Performance.get_monitor(Performance.TIME_NAVIGATION_PROCESS) * 1000.0, Performance.get_monitor(Performance.OBJECT_COUNT),
					Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
			last = now
		times.sort()
		var total := 0.0
		for t in times: total += t
		print("FLYL t=%3ds frames %4d avg %6.2f ms p95 %6.2f max %7.2f moved %s finishing=%s neighbour=%s fps=%d" % [
			(Time.get_ticks_msec() - started) / 1000, times.size(), total / times.size(), times[int(times.size() * 0.95)], times[-1],
			world._player_cell() - cell0, world.get("arrival_finishing"), main.archipelago.thread_key, Engine.get_frames_per_second()])
	_push(0, 0)
	quit()
