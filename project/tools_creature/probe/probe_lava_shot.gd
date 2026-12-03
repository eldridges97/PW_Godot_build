extends SceneTree
## Night screenshot near lava (glow layer check).  -- OUT_DIR SEED
var main: Node
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir: String = args[0]
	var seed_value := int(args[1]) if args.size() > 1 else 626262
	DirAccess.make_dir_recursive_absolute(out_dir)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 30: await process_frame
	await main.world.generate_world(seed_value, 1, false)
	main.started = true
	var world: Node = main.world
	world.set_gameplay_enabled(true)
	world.visible = true
	preload("res://scripts/game_options.gd").values["zoom"] = true
	var lava := Vector2i(-99999, 0)
	var start: Vector2i = world._player_cell()
	var best := INF
	for raw in world.exact_world.tiles.values():
		var t := raw as SourceTile
		if t != null and t.is_lava:
			var c := SourceWorldData.pixel_to_cell(t.position)
			var d := Vector2(c - start).length_squared()
			if d < best: best = d; lava = c
	print("LAVA cell ", lava)
	var env: Node = main.find_child("*Environment*", true, false)
	for n in main.find_children("*", "", true, false):
		if n.has_method("time_fraction") and n.has_method("is_night_time"): env = n; break
	var day: float = env._world_day_seconds()
	world.world_elapsed_seconds = day * 0.97
	world.player.global_position = world._cell_center(lava + Vector2i(0, 3))
	for i in 240: await process_frame
	_hide_ui()
	for k in 10: await process_frame
	print("LAVA glows ", env.glow_spots.size(), " night ", env.is_night_time(), " mod ", env.canvas_modulate.color)
	root.get_texture().get_image().save_png(out_dir + "/lava_100.png")
	for i in 20: world.adjust_camera_zoom(-1)
	for i in 90: await process_frame
	_hide_ui()
	for k in 10: await process_frame
	print("LAVA glows zoomed ", env.glow_spots.size())
	root.get_texture().get_image().save_png(out_dir + "/lava_min.png")
	quit()
func _hide_ui() -> void:
	main.battle_active = false
	for c in main.get_node("UI").get_children():
		if c is CanvasItem: (c as CanvasItem).visible = false
	for layer in main.find_children("*", "CanvasLayer", true, false):
		if layer.name != "UI": (layer as CanvasLayer).visible = false
	main.world.visible = true
	main.world.set_gameplay_enabled(true)
