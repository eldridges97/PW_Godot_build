extends SceneTree
## Creature Game: in-game screenshots of world features. For each NEEDLE, finds
## the cell where most tiles nearby have NEEDLE in name or name_upper and
## screenshots it ("route:NAME" matches a route instead; "narrow:NAME" picks a
## half-full 9x9 of that route, i.e. a river channel rather than a lake;
## "cell:X,Y" goes to that cell).  -- OUT_DIR SEED TYPE NEEDLE [NEEDLE...]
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
		# "enter" steps through the door/stairs the player stands on;
		# "deeper" takes the way down in the current interior. Both shoot.
		if needle in ["enter", "deeper"]:
			var cell: Vector2i = world._player_cell()
			if needle == "deeper":
				var area := String(world.active_area_id)
				var layer := int(area.get_slice("_", 1)) if area.begins_with("INTERIOR_") else -99
				for c in world.interior_interactables:
					if String(world.interior_interactables[c]).begins_with("GOTO_SOURCE_LAYER:%d:" % (layer - 1)):
						cell = c
			print("STEP ", needle, " at ", cell, " -> ", world.interior_interactables.get(cell, "nothing"))
			world._try_step_transition(cell)
			for i in 90: await process_frame
			print("AREA ", world.active_area_id, " at ", world._player_cell())
			for c in main.get_node("UI").get_children():
				if c is CanvasItem: (c as CanvasItem).visible = false
			root.get_texture().get_image().save_png(out_dir + "/" + needle + ".png")
			continue
		# "season:N" forces a season (0 spring .. 3 winter) and waits for the
		# world to follow (spring floods the rivers).
		if needle.begins_with("season:"):
			load("res://scripts/creature_seasons.gd").forced = int(needle.substr(7))
			for i in 600: await process_frame
			continue
		var cells := {}
		var sea := {}
		for raw in world.exact_world.tiles.values():
			var t := raw as SourceTile
			if t == null: continue
			var route_name := t.route_belongs_to.name if t.route_belongs_to != null else ""
			var narrow: bool = needle.begins_with("narrow:")
			if ((needle.begins_with("route:") or narrow) and route_name == needle.substr(needle.find(":") + 1)) or needle in t.name_upper or needle in t.name:
				cells[SourceWorldData.pixel_to_cell(t.position)] = true
			elif narrow and t.is_water:
				sea[SourceWorldData.pixel_to_cell(t.position)] = true
		var found := Vector2i(-99999, 0)
		if needle.begins_with("cell:"):
			var xy := needle.substr(5).split(",")
			found = Vector2i(int(xy[0]), int(xy[1]))
			cells.clear()
		var best := -1000000
		for c in cells:
			var n := 0
			for dy in range(-4, 5):
				for dx in range(-4, 5):
					if cells.has(c + Vector2i(dx, dy)): n += 1
					if sea.has(c + Vector2i(dx * 3, dy * 3)): n -= 100
			var score := -absi(n - 40) if needle.begins_with("narrow:") else n
			if score > best: best = score; found = c
		print("FEATURE ", needle, " at ", found, " (", cells.size(), " cells)")
		if found.x == -99999: continue
		world.player.global_position = world._cell_center(found)
		for i in 150: await process_frame
		for c in main.get_node("UI").get_children():
			if c is CanvasItem: (c as CanvasItem).visible = false
		for layer in main.find_children("*", "CanvasLayer", true, false):
			if layer.name != "UI": (layer as CanvasLayer).visible = false
		for k in 5: await process_frame
		root.get_texture().get_image().save_png(out_dir + "/" + needle.replace(":", "_") + ".png")
		# Three more shots half a flower frame apart, to see animations step.
		for k in 3:
			for i in 14: await process_frame
			root.get_texture().get_image().save_png(out_dir + "/" + needle.replace(":", "_") + "_%d.png" % (k + 1))
	quit()
