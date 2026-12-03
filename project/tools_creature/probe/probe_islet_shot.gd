extends SceneTree
## Screenshots of islets by route.  -- OUT_DIR SEED islet,islet... route,route...
var main: Node
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir: String = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	var recipe_script = load("res://scripts/island_recipe.gd")
	recipe_script.force_type = "classic"
	recipe_script.force_islets = Array(args[2].split(",")) if args[2] != "none" else []
	if args.size() > 4:
		recipe_script.force_type = args[4]
		recipe_script.force_regions = true
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 30: await process_frame
	await main.world.generate_world(int(args[1]), 1, false)
	main.started = true
	var world: Node = main.world
	world.set_gameplay_enabled(true)
	world.visible = true
	for route in args[3].split(","):
		var cells := []
		for raw in world.exact_world.tiles.values():
			var t := raw as SourceTile
			if t != null and t.route_belongs_to != null and t.route_belongs_to.name == route:
				cells.append(SourceWorldData.pixel_to_cell(t.position))
		if cells.is_empty(): print("ISLET ", route, " none"); continue
		var sum := Vector2.ZERO
		for c in cells: sum += Vector2(c)
		var center := Vector2i((sum / cells.size()).round())
		print("ISLET ", route, " at ", center, " cells ", cells.size())
		world.player.global_position = world._cell_center(center)
		for i in 120: await process_frame
		for c in main.get_node("UI").get_children():
			if c is CanvasItem: (c as CanvasItem).visible = false
		for layer in main.find_children("*", "CanvasLayer", true, false):
			if layer.name != "UI": (layer as CanvasLayer).visible = false
		for k in 5: await process_frame
		root.get_texture().get_image().save_png(out_dir + "/" + route + ".png")
	quit()
