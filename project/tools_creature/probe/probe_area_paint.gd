extends SceneTree
## Creature Game: tries AreaPainter in the real game. For each NEEDLE (a tile
## name, or "cell:X,Y") goes there and saves NAME_before.png (the game as it
## is) and NAME_after.png (the ground hidden and the painted picture under
## everything else).  -- OUT_DIR SEED TYPE NEEDLE [NEEDLE...]
var main: Node
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir: String = args[0]
	var seed_value := int(args[1])
	DirAccess.make_dir_recursive_absolute(out_dir)
	SourceWorldCache.online_namespace = "probe_area_paint"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SourceWorldCache.cache_path(seed_value, 1)))
	load("res://scripts/island_recipe.gd").force_type = args[2]
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 30: await process_frame
	var gen3 = load("res://scripts/gen3_overhaul.gd")
	gen3.initialize({})
	print("GEN3 ", await gen3.apply(true, self), " ", gen3.error)
	await main.world.generate_world(seed_value, 1, false)
	main.started = true
	var world: Node = main.world
	world.set_gameplay_enabled(true)
	world.visible = true
	for c in main.get_node("UI").get_children():
		if c is CanvasItem: (c as CanvasItem).visible = false
	for needle in args.slice(3):
		world.encounter_grace_remaining = 9999.0
		var found := Vector2i(-99999, 0)
		if needle.begins_with("cell:"):
			var xy := needle.substr(5).split(",")
			found = Vector2i(int(xy[0]), int(xy[1]))
		else:
			var cells := {}
			for raw in world.exact_world.tiles.values():
				var t := raw as SourceTile
				if t != null and (needle in t.name or needle in t.name_upper):
					cells[SourceWorldData.pixel_to_cell(t.position)] = true
			var best := -1
			for c in cells:
				var n := 0
				for dy in range(-4, 5):
					for dx in range(-4, 5):
						if cells.has(c + Vector2i(dx, dy)): n += 1
				if n > best: best = n; found = c
		print("SPOT ", needle, " at ", found)
		if found.x == -99999: continue
		world.player.global_position = world._cell_center(found)
		for i in 150: await process_frame
		for layer in main.find_children("*", "CanvasLayer", true, false):
			if layer.name != "UI": (layer as CanvasLayer).visible = false
		for k in 5: await process_frame
		var file := needle.replace(":", "_").replace(",", "_")
		root.get_texture().get_image().save_png(out_dir + "/" + file + "_before.png")
		var base: Node2D = world.find_child("ExactBaseTileStream", true, false)
		var hidden: Array = [base]
		for name in ["NormalEncounterGrassFront", "SavannaTreeFront", "SavannaEncounterGrassFront"]:
			var node = world.find_child(name, true, false)
			if node is CanvasItem: hidden.append(node)
		for node in hidden: (node as CanvasItem).visible = false
		var origin := found - Vector2i(16, 10)
		var started := Time.get_ticks_msec()
		var image: Image = load("res://scripts/area_painter.gd").paint(world.exact_world.tiles, origin, Vector2i(33, 21))
		print("PAINT ", needle, " ", Time.get_ticks_msec() - started, " ms")
		# The old tall grass (drawn as uppers) is replaced by the painted one.
		var painter = load("res://scripts/area_painter.gd")
		var upper: Node = world.find_child("ExactUpperTileStream", true, false)
		var erased := 0
		for j in 21:
			for i in 33:
				var cell := origin + Vector2i(i, j)
				var kind: int = painter.kind_of(world.exact_world.tiles.get(cell * 16))
				if kind != painter.K_TALL and kind != painter.K_TALL_SAVANNA: continue
				for layer in upper.find_children("*", "TileMapLayer", true, false):
					var tl := layer as TileMapLayer
					var at := tl.local_to_map(tl.to_local(Vector2(cell * 16) + Vector2(8, 8)))
					if tl.get_cell_source_id(at) != -1:
						tl.erase_cell(at)
						erased += 1
		print("ERASED ", erased)
		var sprite := Sprite2D.new()
		sprite.texture = ImageTexture.create_from_image(image)
		sprite.centered = false
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.position = Vector2(origin * 16)
		sprite.z_index = -1
		base.get_parent().add_child(sprite)
		base.get_parent().move_child(sprite, 0)
		for k in 5: await process_frame
		root.get_texture().get_image().save_png(out_dir + "/" + file + "_after.png")
		sprite.queue_free()
		for node in hidden: (node as CanvasItem).visible = true
	quit()
