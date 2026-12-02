extends SceneTree
## Cost of redrawing each custom drawer every frame (process time with a forced
## redraw each frame minus without), at 100% and full zoom-out.
var main: Node
var forced: CanvasItem

func _initialize() -> void:
	_run.call_deferred()

func _process(_d: float) -> bool:
	if forced != null: forced.queue_redraw()
	return false

func _avg(frames := 90) -> float:
	for i in 5: await process_frame
	var proc := 0.0
	for i in frames:
		await process_frame
		proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	return proc / frames

func _run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 30: await process_frame
	await main.world.generate_world(626262, 1, false)
	main.started = true
	main.world.set_gameplay_enabled(true)
	load("res://scripts/tile_sheet.gd").generation += 2
	var world: Node = main.world
	preload("res://scripts/game_options.gd").values["zoom"] = true
	world.visible = true
	for c in main.get_node("UI").get_children():
		if c is CanvasItem and c.name != "HUD": (c as CanvasItem).visible = false
	for i in 600: await process_frame
	var weather: Node = main.find_child("RandomWorldWeather", true, false)
	weather.set_process(false)
	weather.visible = true
	weather.kind = "storm"
	weather.strength = 1.0
	weather.wetness = 1.0
	weather.size = Vector2(1280, 720) / 0.45
	for i in 260: weather.parts.append(Vector3(randf() * weather.size.x, randf() * weather.size.y, randf()))
	var targets := {"canopy": world.get_node("TreeCanopyOverlay"), "weather": weather, "puddles": weather.puddle_layer, "reflection": world.get_node("ExactReflectionLayer")}
	for zoom in ["100%", "min"]:
		if zoom == "min":
			for i in 20: world.adjust_camera_zoom(-1)
			for i in 60: await process_frame
		weather.view = Rect2(world.player.global_position - Vector2(355, 200) / (1.0 if zoom == "100%" else 0.45) , Vector2(710, 400) / (1.0 if zoom == "100%" else 0.45))
		for name in targets:
			var off := 0.0
			var on := 0.0
			for r in 3:
				forced = null
				off += await _avg()
				forced = targets[name]
				on += await _avg()
			forced = null
			print("PERF %-5s %-11s redraw every frame costs %+.2f ms (%.2f vs %.2f)" % [zoom, name, (on - off) / 3.0, on / 3.0, off / 3.0])
	quit()
