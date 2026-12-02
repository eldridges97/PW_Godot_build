extends SceneTree
## Direct timing of the custom drawers' loops (draw calls error outside
## NOTIFICATION_DRAW, so this is the loop cost only) at 100% and full zoom-out.
var main: Node

func _initialize() -> void:
	_run.call_deferred()

func _bench(label: String, node: Object, method: String) -> void:
	var t := Time.get_ticks_usec()
	for i in 10: node.call(method)
	print("PERF %-14s %-34s %.2f ms" % [label, method + " " + str(node.get("name")), (Time.get_ticks_usec() - t) / 10000.0])

func _run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 30: await process_frame
	await main.world.generate_world(626262, 1, false)
	main.started = true
	main.world.set_gameplay_enabled(true)
	load("res://scripts/tile_sheet.gd").generation += 2
	var world: Node = main.world
	world.visible = true
	for c in main.get_node("UI").get_children():
		if c is CanvasItem and c.name != "HUD": (c as CanvasItem).visible = false
	for i in 300: await process_frame
	var weather: Node = main.find_child("RandomWorldWeather", true, false)
	weather.force(1)
	weather.strength = 1.0
	weather.target_strength = 1.0
	weather.kind = "storm"
	weather.target_kind = "storm"
	weather.wetness = 1.0
	for i in 60: await process_frame
	print("PERF weather visible ", weather.visible, " parts ", weather.parts.size())
	var canopy: Node = world.get_node("TreeCanopyOverlay")
	var refl: Node = world.get_node("ExactReflectionLayer")
	for zoom in ["100%", "min"]:
		if zoom == "min":
			for i in 20: world.adjust_camera_zoom(-1)
			for i in 30: await process_frame
		_bench(zoom, canopy, "_draw")
		_bench(zoom, weather, "_draw")
		_bench(zoom, weather, "_draw_puddles")
		_bench(zoom, refl, "_draw")
		var t := Time.get_ticks_usec()
		for i in 10: weather._step(1.0 / 60.0, 12.0)
		print("PERF %-14s weather _step %.2f ms" % [zoom, (Time.get_ticks_usec() - t) / 10000.0])
	quit()
