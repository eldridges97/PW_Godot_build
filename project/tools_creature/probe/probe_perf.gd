extends SceneTree
## Frame cost at full zoom-out in a storm, then with each heavy system off.
##   Godot_console.exe --path . --resolution 1280x720 --position 4000,100 --script res://tools_creature/probe/probe_perf.gd
var main: Node

func _initialize() -> void:
	_run.call_deferred()

func _measure(label: String, frames := 180) -> void:
	for i in 20: await process_frame
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var proc := 0.0
	var cpu := 0.0
	var gpu := 0.0
	var draws := 0.0
	var worst := 0.0
	var last := Time.get_ticks_usec()
	for i in frames:
		await process_frame
		var now := Time.get_ticks_usec()
		worst = maxf(worst, (now - last) / 1000.0)
		last = now
		proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	print("PERF %-28s process %.2f ms  render cpu %.2f ms  gpu %.2f ms  draws %d  worst frame %.1f ms" % [label, proc / frames, cpu / frames, gpu / frames, int(draws / frames), worst])

func _run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 30: await process_frame
	await main.world.generate_world(626262, 1, false)
	main.started = true
	main.world.set_gameplay_enabled(true)
	load("res://scripts/tile_sheet.gd").generation += 2
	for i in 120: await process_frame
	var world: Node = main.world
	var weather: Node = main.find_child("RandomWorldWeather", true, false)
	await _measure("zoom 100% clear")
	for i in 20: world.adjust_camera_zoom(-1)
	await _measure("zoom min clear")
	weather.force(1)
	weather.strength = 1.0
	weather.target_strength = 1.0
	weather.wetness = 1.0
	await _measure("zoom min storm")
	var nodes := {}
	for n in ["TreeCanopyOverlay", "ExactReflectionLayer"]:
		nodes[n] = world.get_node_or_null(n)
	weather.set_process(false)
	await _measure("  storm process off")
	weather.set_process(true)
	weather.puddle_layer.visible = false
	await _measure("  puddles hidden")
	weather.puddle_layer.visible = true
	for n in nodes:
		var node: Node = nodes[n]
		if node == null: continue
		node.set_process(false)
		(node as CanvasItem).visible = false
		await _measure("  %s off" % n)
		node.set_process(true)
		(node as CanvasItem).visible = true
	await _per_script("min storm")
	weather.force(9)
	for i in 20: world.adjust_camera_zoom(1)
	for i in 10: world.adjust_camera_zoom(-1)
	await _measure("zoom 100% clear again")
	await _per_script("100%")
	quit()

## Each processing node's _process/_physics_process and _draw timed on its own.
func _per_script(label: String) -> void:
	var nodes: Array = []
	var drawers: Array = []
	for node in root.find_children("*", "", true, false):
		if node.get_script() == null: continue
		if node.is_processing() and node.has_method("_process"):
			node.set_process(false); nodes.append([node, "_process"])
		if node.is_physics_processing() and node.has_method("_physics_process"):
			node.set_physics_process(false); nodes.append([node, "_physics_process"])
		if node is CanvasItem and node.has_method("_draw") and (node as CanvasItem).is_visible_in_tree():
			drawers.append(node)
	var cost := {}
	var frames := 120
	for f in frames:
		await process_frame
		for entry in nodes:
			var node: Node = entry[0]
			if not is_instance_valid(node): continue
			var t := Time.get_ticks_usec()
			node.call(entry[1], 1.0 / 60.0)
			var key := "%s.%s %s" % [(node.get_script() as Script).resource_path.get_file(), entry[1], node.name]
			cost[key] = int(cost.get(key, 0)) + Time.get_ticks_usec() - t
	for entry in nodes:
		if is_instance_valid(entry[0]):
			if entry[1] == "_process": entry[0].set_process(true)
			else: entry[0].set_physics_process(true)
	# One redraw of each custom drawer (its cost if redrawn every frame).
	for node in drawers:
		if not is_instance_valid(node): continue
		var t := Time.get_ticks_usec()
		node.call("_draw")
		cost["DRAW %s %s" % [(node.get_script() as Script).resource_path.get_file(), node.name]] = (Time.get_ticks_usec() - t) * frames
	var keys := cost.keys()
	keys.sort_custom(func(a, b): return cost[a] > cost[b])
	for k in keys.slice(0, 16):
		print("PERF %s  %-64s %.3f ms" % [label, k, cost[k] / 1000.0 / frames])
