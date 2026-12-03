extends SceneTree
## Creature Game: in-game screenshots of world features. For each NEEDLE, finds
## the cell where most tiles nearby have NEEDLE in name or name_upper and
## screenshots it.  -- OUT_DIR SEED TYPE NEEDLE [NEEDLE...]
var main: Node
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir: String = args[0]
	var seed_value := int(args[1])
	DirAccess.make_dir_recursive_absolute(out_dir)
	# A cache folder of its own: never reads or overwrites the player's saved worlds.
	SourceWorldCache.online_namespace = "probe_feature_shot"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SourceWorldCache.cache_path(seed_value, 1)))
	var recipe_script = load("res://scripts/island_recipe.gd")
	recipe_script.force_type = args[2]
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 30: await process_frame
	await main.world.generate_world(seed_value, 1, false)
	main.started = true
	var world: Node = main.world
	world.set_gameplay_enabled(true)
	world.visible = true
	for needle in args.slice(3):
		var cells := {}
		for raw in world.exact_world.tiles.values():
			var t := raw as SourceTile
			if t == null: continue
			if needle in t.name_upper or needle in t.name:
				cells[SourceWorldData.pixel_to_cell(t.position)] = true
		var found := Vector2i(-99999, 0)
		var best := -1
		for c in cells:
			var n := 0
			for dy in range(-4, 5):
				for dx in range(-4, 5):
					if cells.has(c + Vector2i(dx, dy)): n += 1
			if n > best: best = n; found = c
		print("FEATURE ", needle, " at ", found, " (", cells.size(), " cells)")
		if found.x == -99999: continue
		world.player.global_position = world._cell_center(found)
		for i in 150: await process_frame
		for c in main.get_node("UI").get_children():
			if c is CanvasItem: (c as CanvasItem).visible = false
		for layer in main.find_children("*", "CanvasLayer", true, false):
			if layer.name != "UI": (layer as CanvasLayer).visible = false
		for k in 5: await process_frame
		root.get_texture().get_image().save_png(out_dir + "/" + needle + ".png")
	quit()
