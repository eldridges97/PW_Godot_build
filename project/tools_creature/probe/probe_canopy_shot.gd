extends SceneTree
## Screenshot of the world near trees, in a storm, at 100% and min zoom; prints
## canopy rows and frame times.  -- OUT_DIR
var main: Node
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir: String = "user://canopy" if args.is_empty() else args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 30: await process_frame
	await main.world.generate_world(626262, 1, false)
	main.started = true
	main.world.set_gameplay_enabled(true)
	var world: Node = main.world
	preload("res://scripts/game_options.gd").values["zoom"] = true
	preload("res://scripts/game_options.gd").values["weather_events"] = true
	world.visible = true
	for c in main.get_node("UI").get_children():
		if c is CanvasItem: (c as CanvasItem).visible = false
	for layer in main.find_children("*", "CanvasLayer", true, false):
		if layer.name != "UI": (layer as CanvasLayer).visible = false
	# Find a walkable cell with several trees just south of it.
	var best := Vector2i.ZERO
	var best_n := -1
	var start: Vector2i = world._player_cell()
	for y in range(start.y - 60, start.y + 60, 3):
		for x in range(start.x - 60, start.x + 60, 3):
			var c := Vector2i(x, y)
			if world.blocked.has(c): continue
			var here: SourceTile = world.exact_world.tile_at(c)
			if here == null or here.is_water or not here.name_upper.is_empty(): continue
			var n := 0
			for dy in range(1, 6):
				for dx in range(-6, 7):
					var t: SourceTile = world.exact_world.tile_at(c + Vector2i(dx, dy))
					if t != null and "tree" in (t.name + t.name_upper).to_lower(): n += 1
			if n > best_n: best_n = n; best = c
	world.player.global_position = world._cell_center(best)
	print("SHOT cell ", best, " trees near ", best_n)
	var weather: Node = main.find_child("RandomWorldWeather", true, false)
	weather.force(1)
	for i in 30: await process_frame
	weather.kind = "storm"; weather.target_kind = "storm"; weather.strength = 1.0; weather.target_strength = 1.0; weather.wetness = 1.0
	for i in 400: await process_frame
	var canopy: Node = world.get_node("TreeCanopyOverlay")
	var pth: Array = []
	var nn: Node = weather
	while nn != null: pth.append("%s:%s" % [nn.name, nn.get_class()]); nn = nn.get_parent()
	print("SHOT weather path ", pth, " vis ", weather.is_visible_in_tree())
	print("SHOT canopy rows ", canopy.rows.size(), " items ", canopy.row_items.size(), " weather ", weather.kind, " ", weather.strength, " visible ", weather.visible)
	_hide_ui()
	for k in 10: await process_frame
	root.get_texture().get_image().save_png(out_dir + "/canopy_100.png")
	for i in 20: world.adjust_camera_zoom(-1)
	for i in 60: await process_frame
	_hide_ui()
	for k in 10: await process_frame
	root.get_texture().get_image().save_png(out_dir + "/canopy_min.png")
	print("SHOT saved")
	quit()
func _hide_ui() -> void:
	main.battle_active = false
	for c in main.get_node("UI").get_children():
		if c is CanvasItem: (c as CanvasItem).visible = false
	main.world.visible = true
	main.world.set_gameplay_enabled(true)
