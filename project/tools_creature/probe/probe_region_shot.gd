extends SceneTree
## Screenshots of a swamp and a haunted-forest region on a forced lake island.
##  -- OUT_DIR SEED
var main: Node
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir: String = args[0]
	var seed_value := int(args[1]) if args.size() > 1 else 7770001
	DirAccess.make_dir_recursive_absolute(out_dir)
	var recipe_script = load("res://scripts/island_recipe.gd")
	recipe_script.force_type = "lakeland"
	recipe_script.force_regions = true
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 30: await process_frame
	await main.world.generate_world(seed_value, 1, false)
	main.started = true
	var world: Node = main.world
	world.set_gameplay_enabled(true)
	world.visible = true
	for upper in ["swamp_tree10", "haunted_tree1"]:
		var found := Vector2i(-99999, 0)
		var counts := {}
		for raw in world.exact_world.tiles.values():
			var t := raw as SourceTile
			if t == null: continue
			if t.name_upper == upper:
				# Prefer a cell in the middle of the region.
				var c := SourceWorldData.pixel_to_cell(t.position)
				counts[c] = true
		var best := -1
		for c in counts:
			var n := 0
			for dy in range(-4, 5):
				for dx in range(-4, 5):
					if counts.has(c + Vector2i(dx, dy)): n += 1
			if n > best: best = n; found = c
		print("REGION ", upper, " at ", found, " (", counts.size(), " cells)")
		if found.x == -99999: continue
		world.player.global_position = world._cell_center(found)
		for i in 150: await process_frame
		for c in main.get_node("UI").get_children():
			if c is CanvasItem: (c as CanvasItem).visible = false
		for layer in main.find_children("*", "CanvasLayer", true, false):
			if layer.name != "UI": (layer as CanvasLayer).visible = false
		for k in 5: await process_frame
		root.get_texture().get_image().save_png(out_dir + "/" + upper + ".png")
	quit()
