extends SceneTree
## Frame times while flying east at full zoom-out (vsync off), then with each
## heavy system switched off in turn.  -- [night]
var main: Node
func _initialize() -> void:
	_run.call_deferred()
func _push(x: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = JOY_AXIS_LEFT_X
	e.axis_value = x
	Input.parse_input_event(e)
func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 30: await process_frame
	await main.world.generate_world(626262, 1, false)
	main.started = true
	var world: Node = main.world
	world.set_gameplay_enabled(true)
	world.visible = true
	preload("res://scripts/game_options.gd").values["zoom"] = true
	var dbg: Node = null
	for c in main.get_children():
		if c.has_method("_toggle_fly"): dbg = c
	dbg._set_flag("no_wild_encounters", true)
	dbg._toggle_fly()
	for i in 200: await process_frame
	for i in 20: world.adjust_camera_zoom(-1)
	for i in 60: await process_frame
	var groups := {
		"all on": [],
		"canopy off": ["TreeCanopyOverlay"],
		"weather off": ["RandomWorldWeather"],
		"reflections off": ["*Reflection*"],
		"wild layer off": ["WildPokemonLayer"],
	}
	for label in groups:
		var off: Array = []
		for pattern in groups[label]:
			for n in main.find_children(pattern, "", true, false):
				off.append([n, n.process_mode, (n as CanvasItem).visible if n is CanvasItem else true])
				n.process_mode = Node.PROCESS_MODE_DISABLED
				if n is CanvasItem: (n as CanvasItem).visible = false
		var dir := 1.0 if label != "canopy off" and label != "reflections off" else -1.0
		_push(dir)
		for i in 30: await process_frame
		var times: Array = []
		var last := Time.get_ticks_usec()
		var started := Time.get_ticks_msec()
		var start_cell: Vector2i = world._player_cell()
		while Time.get_ticks_msec() - started < 5000:
			await process_frame
			var now := Time.get_ticks_usec()
			times.append((now - last) / 1000.0)
			last = now
		_push(0.0)
		times.sort()
		var total := 0.0
		for t in times: total += t
		print("FLY %-16s frames %4d avg %5.2f ms p95 %5.2f ms max %6.2f ms moved %s" % [label, times.size(), total / times.size(), times[int(times.size() * 0.95)], times[-1], world._player_cell() - start_cell])
		for entry in off:
			entry[0].process_mode = entry[1]
			if entry[0] is CanvasItem: entry[0].visible = entry[2]
		for i in 30: await process_frame
	quit()
