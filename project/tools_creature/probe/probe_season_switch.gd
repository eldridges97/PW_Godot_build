extends SceneTree
## Frame times around a forced season change during play (vsync off): starts
## in FROM (spring by default, so the rivers are up), waits, forces TO and
## prints 1 s windows for 25 s.  -- [SEED] [SIZE] [FROM] [TO]
## BGT_REST=N makes the background island job rest like the phone does.
var main: Node
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var seed_value := int(args[0]) if args.size() > 0 else 626262
	var size_index := int(args[1]) if args.size() > 1 else 2
	var from := int(args[2]) if args.size() > 2 else 0
	var to := int(args[3]) if args.size() > 3 else 1
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	SourceWorldCache.online_namespace = "probe_season_switch"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SourceWorldCache.cache_path(seed_value, size_index)))
	# SW_THREAD=1: background islands on an in-game thread, as on phones.
	if not OS.get_environment("SW_THREAD").is_empty():
		load("res://scripts/creature_archipelago.gd").force_thread = true
	var seasons = load("res://scripts/creature_seasons.gd")
	seasons.forced = from
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 30: await process_frame
	# The game turns the Gen 3 pack on by default (GameOptions gen3_overhaul).
	await load("res://scripts/gen3_overhaul.gd").apply(true, self)
	await main.world.generate_world(seed_value, size_index, false)
	main.started = true
	main.world.set_gameplay_enabled(true)
	await _windows("before", 6)
	var sys = null
	for c in main.world.get_children():
		if c.get_script() == seasons: sys = c
	if sys == null:
		for c in main.world.find_children("*", "Node", true, false):
			if c.get_script() == seasons: sys = c; break
	print("SW flooded cells before switch: ", sys.flood_cells.size() if sys != null else -1)
	seasons.forced = to
	if OS.get_environment("SW_CROSS").is_empty():
		await _windows("after", 25, sys)
		quit()
		return
	# Season change, then straight to the map edge and across (the phone froze
	# and crashed doing this).
	await _windows("after", 2, sys)
	var dbg: Node = null
	for c in main.get_children():
		if c.has_method("_to_map_edge"): dbg = c
	dbg._set_flag("no_wild_encounters", true)
	dbg._to_map_edge()
	print("SW teleported to edge, archipelago prepared=", main.archipelago.prepared.keys())
	await _windows("edge", 3, sys)
	main.world.player.position += main.world.player.facing * 16.0 * 12.0
	var t := Time.get_ticks_msec()
	for i in 900:
		await process_frame
		if main.edge_travel_busy: break
	print("SW crossing started after ", Time.get_ticks_msec() - t, " ms busy=", main.edge_travel_busy)
	t = Time.get_ticks_msec()
	while main.edge_travel_busy and Time.get_ticks_msec() - t < 240000: await process_frame
	print("SW crossing busy for ", Time.get_ticks_msec() - t, " ms")
	sys = null
	for c in main.world.find_children("*", "Node", true, false):
		if c.get_script() == seasons: sys = c; break
	await _windows("arrived", 15, sys)
	quit()

func _windows(label: String, count: int, sys = null) -> void:
	var last := Time.get_ticks_usec()
	for second in count:
		var times: Array = []
		var w0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - w0 < 1000:
			await process_frame
			var now := Time.get_ticks_usec()
			times.append((now - last) / 1000.0)
			if (now - last) > 50000 and sys != null:
				print("SW   slow %.0f ms job_left=%d mode=%s idx=%d" % [(now - last) / 1000.0, sys.job_tiles.size(), sys.flood_mode, sys.flood_index])
			last = now
		times.sort()
		var total := 0.0
		for x in times: total += x
		var extra := ""
		if sys != null: extra = " mode=%s left=%d cell_us=%.0f" % [sys.flood_mode, sys.flood_list.size() - sys.flood_index, sys.flood_cell_usec]
		print("SW %s t=%2d frames %4d avg %6.2f p95 %6.2f max %7.2f%s" % [label, second, times.size(), total / times.size(), times[int(times.size() * 0.95)], times[-1], extra])
