extends SceneTree
## After a crossing (vsync off): frame and script time while the far cells
## build and afterwards; wild Pokemon count.
var main: Node
func _initialize() -> void:
	_run.call_deferred()
func _sample(label: String, seconds: float) -> void:
	var frames := 0
	var proc := 0.0
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < seconds * 1000.0:
		await process_frame
		frames += 1
		proc += Performance.get_monitor(Performance.TIME_PROCESS)
	print("STEADY %s frame %.2f ms script %.2f ms objects %d wild %d" % [label, seconds * 1000.0 / frames, proc * 1000.0 / frames, Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), main.world.wild_pokemon.size()])
func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 30: await process_frame
	await main.world.generate_world(626262, 1, false)
	main.started = true
	main.world.set_gameplay_enabled(true)
	for i in 60: await process_frame
	await _sample("home island", 3.0)
	var dbg: Node = null
	for c in main.get_children():
		if c.has_method("_to_map_edge"): dbg = c
	dbg._to_map_edge()
	main.world.player.position -= main.world.player.facing * 16.0 * 30.0
	var t := Time.get_ticks_msec()
	while main.archipelago.prepared.is_empty() and Time.get_ticks_msec() - t < 60000:
		await process_frame
	main.world.player.position += main.world.player.facing * 16.0 * 38.0
	for i in 600:
		await process_frame
		if main.edge_travel_busy: break
	while main.edge_travel_busy: await process_frame
	await _sample("arrival 0-3 s", 3.0)
	await _sample("arrival 3-6 s", 3.0)
	var base: Node = main.world.get_node("GroundLayer/ExactBaseTileStream")
	while base.progressive_pending: await process_frame
	await _sample("after far build", 3.0)
	for n in main.world.find_children("*", "", true, false):
		if n.name == "WildPokemonLayer": n.process_mode = Node.PROCESS_MODE_DISABLED
	var saved: Dictionary = main.world.wild_pokemon
	pass
	pass
	main.world.wild_pokemon = saved
	quit()
