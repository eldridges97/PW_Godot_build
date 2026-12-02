extends SceneTree
## Process time with groups of nodes switched off (process mode disabled).
var main: Node
func _initialize() -> void:
	_run.call_deferred()
func _avg(frames := 120) -> float:
	for i in 70: await process_frame
	var proc := 0.0
	var t := Time.get_ticks_usec()
	for i in frames:
		await process_frame
	# Wall-clock minus nothing: use the monitor, sampled at 1 Hz, averaged.
	for i in 3:
		await create_timer(1.0).timeout
		proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	return proc / 3.0
func _run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 30: await process_frame
	await main.world.generate_world(626262, 1, false)
	main.started = true
	main.world.set_gameplay_enabled(true)
	var world: Node = main.world
	preload("res://scripts/game_options.gd").values["zoom"] = true
	world.visible = true
	for c in main.get_node("UI").get_children():
		if c is CanvasItem and c.name != "HUD": (c as CanvasItem).visible = false
	for i in 300: await process_frame
	print("PERF process_frame connections ", process_frame.get_connections().size(), " physics_frame ", physics_frame.get_connections().size())
	for c in process_frame.get_connections(): print("PERF   conn ", c.callable)
	for zoom in ["100%", "min"]:
		if zoom == "min":
			for i in 20: world.adjust_camera_zoom(-1)
		print("PERF %s all on %.2f" % [zoom, await _avg()])
		for child in main.get_children():
			if not (child is Node) or child == world: continue
			child.process_mode = Node.PROCESS_MODE_DISABLED
		print("PERF %s main's other children off %.2f" % [zoom, await _avg()])
		for child in main.get_children():
			if child != world: child.process_mode = Node.PROCESS_MODE_INHERIT
		for child in world.get_children():
			var old: int = child.process_mode
			child.process_mode = Node.PROCESS_MODE_DISABLED
			var v: float = await _avg()
			child.process_mode = old
			if v < 3.5 or true: print("PERF %s  world/%s off %.2f" % [zoom, child.name, v])
	quit()
