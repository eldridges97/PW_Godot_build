extends SceneTree
## Screenshot of the Regi cave entrance and its tile names.  -- OUT_DIR SEED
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
	var door := Vector2i(-1, -1)
	for raw in world.exact_world.tiles.values():
		var t := raw as SourceTile
		if t != null and t.name == "cave1_door1": door = SourceWorldData.pixel_to_cell(t.position); break
	print("REGI door cell ", door, " relocated ", world.exact_world.regi_relocated_cells.size())
	for dy in range(-12, 12):
		var line := ""
		for dx in range(-9, 10):
			var t: SourceTile = world.exact_world.tile_at(door + Vector2i(dx, dy))
			line += ("%-14s" % ("-" if t == null else (t.name + ("/" + t.name_upper if t.name_upper != "" else "")).substr(0, 13)))
		print("REGI ", dy, " ", line)
	world.player.global_position = world._cell_center(door + Vector2i(0, 2))
	for i in 120: await process_frame
	_hide_ui()
	for k in 10: await process_frame
	root.get_texture().get_image().save_png(out_dir + "/regi.png")
	print("REGI saved")
	quit()
func _hide_ui() -> void:
	main.battle_active = false
	for c in main.get_node("UI").get_children():
		if c is CanvasItem: (c as CanvasItem).visible = false
	for layer in main.find_children("*", "CanvasLayer", true, false):
		if layer.name != "UI": (layer as CanvasLayer).visible = false
	main.world.visible = true
	main.world.set_gameplay_enabled(true)
