extends SceneTree
var main: Node
func _initialize() -> void:
	_run.call_deferred()
func _avg() -> float:
	for i in 70: await process_frame
	var proc := 0.0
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
	for i in 20: world.adjust_camera_zoom(-1)
	var ground: Node = world.get_node("GroundLayer")
	var stream: Node = ground.get_node("ExactBaseTileStream")
	print("PERF ground children ", ground.get_children().map(func(c): return "%s:%s" % [c.name, c.get_class()]))
	print("PERF stream children ", stream.get_child_count(), " animations ", stream.get("resident_animations").size() if stream.get("resident_animations") != null else -1)
	for r in 2:
		print("PERF all on %.2f" % await _avg())
		stream.set_process(false)
		print("PERF stream _process off %.2f" % await _avg())
		stream.set_process(true)
		for c in stream.get_children():
			if c is CanvasItem:
				c.visible = false
		print("PERF stream children hidden %.2f" % await _avg())
		for c in stream.get_children():
			if c is CanvasItem:
				c.visible = true
	quit()
