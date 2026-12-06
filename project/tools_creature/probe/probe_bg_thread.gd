extends SceneTree
## Frame times while a neighbour island is generated on the in-game thread
## (the phone path), flying in a slow square.  -- SEED SIZE [SECONDS]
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
	var seconds := int(args[2]) if args.size() > 2 else 90
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	SourceWorldCache.online_namespace = "probe_bg_thread"
	load("res://scripts/creature_archipelago.gd").force_thread = true
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 30: await process_frame
	await main.world.generate_world(int(args[0]), int(args[1]), false)
	main.started = true
	var world: Node = main.world
	world.set_gameplay_enabled(true)
	world.visible = true
	for c in main.get_children():
		if c.has_method("_toggle_fly"):
			c._set_flag("no_wild_encounters", true)
			c._toggle_fly()
	var dirs := [Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1)]
	var leg := 0
	var started := Time.get_ticks_msec()
	var job_seen := false
	# BGT_REST=N: phone throttle (ms of rest per 4 ms of generator work).
	var rest := int(OS.get_environment("BGT_REST")) if not OS.get_environment("BGT_REST").is_empty() else -1
	while Time.get_ticks_msec() - started < seconds * 1000:
		var d: Vector2 = dirs[leg % 4]
		_push(d.x * 0.4, d.y * 0.4)
		leg += 1
		var times: Array = []
		var last := Time.get_ticks_usec()
		var w0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - w0 < 5000:
			await process_frame
			if rest >= 0: SourceTile.throttle_rest_msec = rest
			var now := Time.get_ticks_usec()
			times.append((now - last) / 1000.0)
			last = now
		times.sort()
		var total := 0.0
		for t in times: total += t
		var key: String = main.archipelago.thread_key
		if key != "": job_seen = true
		print("BGT t=%3ds avg %6.2f ms p95 %6.2f max %7.2f job=%s" % [(Time.get_ticks_msec() - started) / 1000, total / times.size(), times[int(times.size() * 0.95)], times[-1], key])
		if job_seen and key == "":
			break
	_push(0, 0)
	quit()
