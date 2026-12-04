extends SceneTree
## Finds the node whose _process makes frames slow right after a world is
## generated: switches processing off for half of the scripted nodes at a
## time and keeps the half whose removal makes frames fast.  -- SEED SIZE
var main: Node
func _initialize() -> void:
	_run.call_deferred()
func _frames(n: int) -> float:
	var total := 0.0
	var last := Time.get_ticks_usec()
	for i in n:
		await process_frame
		var now := Time.get_ticks_usec()
		total += (now - last) / 1000.0
		last = now
	return total / n
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	SourceWorldCache.online_namespace = "probe_fly_large"
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 30: await process_frame
	await main.world.generate_world(int(args[0]), int(args[1]), false)
	main.started = true
	main.world.set_gameplay_enabled(true)
	main.world.visible = true
	for c in main.get_children():
		if c.has_method("_toggle_fly"):
			c._set_flag("no_wild_encounters", true)
			c._toggle_fly()
	for i in 30: await process_frame
	var e := InputEventJoypadMotion.new()
	e.axis = JOY_AXIS_LEFT_X
	e.axis_value = 1.0
	Input.parse_input_event(e)
	var candidates: Array = []
	for n in main.find_children("*", "", true, false):
		var s = n.get_script()
		if s != null and (n.has_method("_process") or n.has_method("_physics_process")) and n.name != "Player":
			candidates.append(n)
	candidates.append(main)
	print("BISECT ", candidates.size(), " scripted nodes")
	# Wait for the slow spell.
	for i in 400:
		if await _frames(1) > 300.0: break
	var world: Node = main.world
	var pool: Array = []
	for c in world.get_children(): pool.append(c)
	while true:
		while pool.size() > 1:
			var half: Array = pool.slice(0, pool.size() / 2)
			var saved := []
			for n in half:
				saved.append(n.process_mode)
				n.process_mode = Node.PROCESS_MODE_DISABLED
			await _frames(1)
			var off := await _frames(2)
			for k in half.size(): half[k].process_mode = saved[k]
			print("BISECT off %d nodes (%s..) -> %.0f ms" % [half.size(), half[0].name, off])
			if off < 100.0: pool = half
			else: pool = pool.slice(pool.size() / 2)
		var found: Node = pool[0]
		print("BISECT culprit ", found.get_path(), " children ", found.get_child_count())
		if found.get_child_count() == 0: break
		# Is it the node itself or a child?
		pool = found.get_children()
		var off2 := 0.0
		var sv := []
		for n in pool:
			sv.append(n.process_mode)
			n.process_mode = Node.PROCESS_MODE_DISABLED
		await _frames(1)
		off2 = await _frames(2)
		for k in pool.size(): pool[k].process_mode = sv[k]
		print("BISECT its children off -> %.0f ms" % off2)
		if off2 >= 100.0: break
	quit()
	var off2 := 0.0
	var on2 := 0.0
	print("BISECT world own   off %.0f ms, on %.0f ms" % [off2, on2])
	quit()
