extends SceneTree
## Draw calls / canvas items at 100% and full zoom-out, day and night.
var main: Node
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 30: await process_frame
	await main.world.generate_world(626262, 1, false)
	main.started = true
	var world: Node = main.world
	world.set_gameplay_enabled(true)
	world.visible = true
	preload("res://scripts/game_options.gd").values["zoom"] = true
	var env: Node = null
	for n in main.find_children("*", "", true, false):
		if n.has_method("time_fraction") and n.has_method("is_night_time"): env = n; break
	var day: float = env._world_day_seconds()
	for phase in ["day", "night"]:
		world.world_elapsed_seconds = day * (0.3 if phase == "day" else 0.97)
		for zoom in ["100%", "min"]:
			if zoom == "min":
				for i in 20: world.adjust_camera_zoom(-1)
			else:
				for i in 20: world.adjust_camera_zoom(1)
			for i in 120: await process_frame
			print("DRAW %s %s calls %d objects %d primitives %d" % [phase, zoom,
				Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
				Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
				Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	quit()
