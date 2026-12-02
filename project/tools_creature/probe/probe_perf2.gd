extends SceneTree
## Which custom drawer costs what at full zoom-out in a storm: hide each in turn.
var main: Node

func _initialize() -> void:
	_run.call_deferred()

func _avg(frames := 120) -> Array:
	for i in 10: await process_frame
	var proc := 0.0
	var phys := 0.0
	for i in frames:
		await process_frame
		proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	return [proc / frames, phys / frames]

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
	print("PERF world visible ", world.is_visible_in_tree())
	for i in 600: await process_frame
	var weather: Node = main.find_child("RandomWorldWeather", true, false)
	var a: Array = await _avg()
	print("PERF zoom 100%% clear: process %.2f physics %.2f" % a)
	for i in 20: world.adjust_camera_zoom(-1)
	weather.force(1)
	weather.strength = 1.0
	weather.target_strength = 1.0
	weather.wetness = 1.0
	a = await _avg()
	print("PERF zoom min storm: process %.2f physics %.2f" % a)
	var drawers: Array = []
	for node in root.find_children("*", "", true, false):
		if node is CanvasItem and (node as CanvasItem).is_visible_in_tree() and node.get_script() != null and node.has_method("_draw"):
			drawers.append(node)
	for round in 2:
		var base: Array = await _avg()
		print("PERF baseline process %.2f" % base[0])
		for node in drawers:
			(node as CanvasItem).visible = false
			var b: Array = await _avg()
			(node as CanvasItem).visible = true
			print("PERF  hide %-40s %s  process %.2f (%+.2f)" % [node.name, (node.get_script() as Script).resource_path.get_file(), b[0], b[0] - base[0]])
	quit()
