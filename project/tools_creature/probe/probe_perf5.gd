extends SceneTree
## Frame-by-frame process time series and what is in the tree.
var main: Node

func _initialize() -> void:
	_run.call_deferred()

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
	for i in 600: await process_frame
	var classes := {}
	var processing := {}
	for node in root.find_children("*", "", true, false):
		classes[node.get_class()] = int(classes.get(node.get_class(), 0)) + 1
		if node.is_processing() or node.is_physics_processing() or node.is_processing_internal() or node.is_physics_processing_internal():
			processing[node.get_class()] = int(processing.get(node.get_class(), 0)) + 1
	print("PERF nodes ", Performance.get_monitor(Performance.OBJECT_NODE_COUNT), " ", classes)
	print("PERF processing ", processing)
	for zoom in ["100%", "min"]:
		if zoom == "min":
			for i in 20: world.adjust_camera_zoom(-1)
		var series: Array = []
		for i in 240:
			await process_frame
			series.append(snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.1))
		print("PERF series ", zoom, " ", series)
	# Walk: player moves right for 4 seconds.
	Input.action_press("ui_right")
	var walk: Array = []
	for i in 240:
		await process_frame
		walk.append(snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.1))
	Input.action_release("ui_right")
	print("PERF walking min ", walk)
	quit()
