extends SceneTree
# Builds a cached island inside the real main scene (headless) and prints the
# "Creature timing" phases of the build that a sea crossing waits for.
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	var seed_value := 626262
	if not SourceWorldCache.has_cache(seed_value, 1):
		var pid := OS.create_process(OS.get_executable_path(), PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://scripts/creature_island_job.gd", "--", str(seed_value), "1"]))
		while OS.is_process_running(pid): await process_frame
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 30: await process_frame
	var t := Time.get_ticks_msec()
	var frames := Engine.get_process_frames()
	var longest := 0
	var last := Time.get_ticks_usec()
	var watch := func():
		var now := Time.get_ticks_usec()
		longest = maxi(longest, now - last); last = now
	process_frame.connect(watch)
	main.world.set_meta("creature_arrival", {"direction": Vector2i.RIGHT, "fraction": Vector2(0.0, 0.5)})
	await main.world.generate_world(seed_value, 1, false)
	var arrived := Time.get_ticks_msec()
	for i in 1200:
		await process_frame
		if not main.world.get_node("GroundLayer/ExactBaseTileStream").progressive_pending: break
	print("FAR cells done after ", Time.get_ticks_msec() - arrived, " ms")
	print("BUILD total ms ", Time.get_ticks_msec() - t, " frames ", Engine.get_process_frames() - frames, " longest frame ms ", longest / 1000, " error '", main.world.generation_error, "'")
	quit()
