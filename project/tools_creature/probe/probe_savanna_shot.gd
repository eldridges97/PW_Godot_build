extends SceneTree
## A wild Pokemon standing in a savanna tree's crown cells, player south of it:
## the crown should hide the Pokemon.  -- OUT_DIR SEED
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
	var start: Vector2i = world._player_cell()
	var anchor := Vector2i(-99999, 0)
	var best := INF
	for raw in world.exact_world.tiles.values():
		var t := raw as SourceTile
		if t != null and t.name_upper == "tree_savanna1":
			var c := SourceWorldData.pixel_to_cell(t.position)
			var d := Vector2(c - start).length_squared()
			if d < best: best = d; anchor = c
	print("SAVANNA anchor ", anchor)
	world.player.global_position = world._cell_center(anchor + Vector2i(0, 4))
	for i in 120: await process_frame
	for n in main.find_children("*", "", true, false):
		if n.name == "WildPokemonLayer": n.process_mode = Node.PROCESS_MODE_DISABLED
	var ids: Array = world.wild_pokemon.keys()
	var spots := [anchor + Vector2i(0, 1), anchor + Vector2i(-1, 0), anchor + Vector2i(1, 1)]
	for i in mini(spots.size(), ids.size()):
		var data: Dictionary = world.wild_pokemon[ids[i]]
		var sprite := data.get("sprite") as Sprite2D
		data["cell"] = spots[i]
		if sprite != null:
			sprite.global_position = world._cell_center(spots[i])
			sprite.z_as_relative = false
			sprite.z_index = world._depth_z(spots[i])
			print("SAVANNA placed ", data.get("species"), " z ", sprite.z_index)
	for i in 3: await process_frame
	main.battle_active = false
	for c in main.get_node("UI").get_children():
		if c is CanvasItem: (c as CanvasItem).visible = false
	for layer in main.find_children("*", "CanvasLayer", true, false):
		if layer.name != "UI": (layer as CanvasLayer).visible = false
	world.visible = true
	for k in 5: await process_frame
	root.get_texture().get_image().save_png(out_dir + "/savanna.png")
	quit()
