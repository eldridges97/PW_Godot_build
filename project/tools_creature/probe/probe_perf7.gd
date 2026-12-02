extends SceneTree
## Loop cost of the tree-canopy redraw and the puddle scan at 100% and min zoom.
var main: Node
func _initialize() -> void:
	_run.call_deferred()
func _canopy_loop(world: Node, reach: Vector2i) -> int:
	var cell: Vector2i = world._player_cell()
	var n := 0
	for y in range(cell.y - reach.y, cell.y + reach.y + 1):
		for x in range(cell.x - reach.x, cell.x + reach.x + 1):
			var tile: SourceTile = world.exact_world.tile_at(Vector2i(x, y))
			if tile == null: continue
			var key := (tile.name + tile.name_upper).to_lower()
			if "tree" not in key or "savanna" in key or "planted" in key or "nosprite" in key: continue
			for upper in [false, true]:
				var spec := SourceWorldData.render_spec(tile, upper, 0, 0)
				if spec.is_empty(): continue
				n += 1
	return n
func _run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 30: await process_frame
	await main.world.generate_world(626262, 1, false)
	main.started = true
	main.world.set_gameplay_enabled(true)
	var world: Node = main.world
	preload("res://scripts/game_options.gd").values["zoom"] = true
	for i in 120: await process_frame
	var weather: Node = main.find_child("RandomWorldWeather", true, false)
	weather.wetness = 1.0
	weather.zoom = 4.0
	var canopy: Node = world.get_node("TreeCanopyOverlay")
	for zoom in ["100%", "min"]:
		if zoom == "min":
			for i in 20: world.adjust_camera_zoom(-1)
			for i in 10: await process_frame
		print("PERF camera ", root.get_viewport().get_camera_2d(), " zoom ", root.get_viewport().get_camera_2d().zoom if root.get_viewport().get_camera_2d() else Vector2.ZERO, " player cam ", world.player.get_node_or_null("Camera2D"), " level ", world.camera_zoom_level)
		var reach: Vector2i = canopy._reach()
		var t := Time.get_ticks_usec()
		var n := 0
		for i in 10: n = _canopy_loop(world, reach)
		print("PERF %s canopy reach %s specs %d: %.2f ms per redraw" % [zoom, reach, n, (Time.get_ticks_usec() - t) / 10000.0])
		var span: Vector2 = Vector2(320, 180) / world.player.camera.zoom
		weather.cam_pos = world.player.global_position
		weather.view = Rect2(weather.cam_pos - span * 0.5, span)
		weather.size = span * 4.0
		# Puddle scan without the draw calls: same loop as _draw_puddles.
		t = Time.get_ticks_usec()
		var count := 0
		for k in 10:
			for ty in range(floori(weather.view.position.y / 16.0), floori(weather.view.end.y / 16.0) + 1):
				for tx in range(floori(weather.view.position.x / 16.0), floori(weather.view.end.x / 16.0) + 1):
					var h: int = weather._hash(tx * 9 + 4, ty * 13 + 6)
					if h >= 14: continue
					var tile: SourceTile = world.exact_world.tile_at(Vector2i(tx, ty))
					if tile == null or tile.is_water or not tile.name_upper.is_empty(): continue
					count += 1
		print("PERF %s puddle scan view %s: %.2f ms per frame (%d)" % [zoom, weather.view.size, (Time.get_ticks_usec() - t) / 10000.0, count / 10])
	quit()
