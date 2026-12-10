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
	# POKEWILDS_PROBE_JOIN="R,D[;offx,offy;span]": a big landmass piece joined on those sides.
	var join_env := OS.get_environment("POKEWILDS_PROBE_JOIN")
	if not join_env.is_empty():
		var parts := join_env.split(";")
		var hint := {"type": args[2], "join": Array(parts[0].split(",")), "edges": {}, "dry": 0.7, "offset": [0.0, 0.0], "span": 2}
		for side in hint.join: hint.edges[side] = 4242
		if parts.size() > 1: hint.offset = [float(parts[1].get_slice(",", 0)), float(parts[1].get_slice(",", 1))]
		if parts.size() > 2: hint.span = int(parts[2])
		recipe_script.landmass_hints[seed_value] = hint
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 30: await process_frame
	# POKEWILDS_PROBE_GEN3=1: the Gen 3 overhaul on, as players have it by default.
	if OS.get_environment("POKEWILDS_PROBE_GEN3") == "1":
		var gen3 = load("res://scripts/gen3_overhaul.gd")
		gen3.initialize({})
		print("GEN3 ", await gen3.apply(true, self), " ", gen3.error)
	await main.world.generate_world(seed_value, 1, false)
	main.started = true
	var world: Node = main.world
	world.set_gameplay_enabled(true)
	world.visible = true
	for needle in args.slice(3):
		world.encounter_grace_remaining = 9999.0
		# "enter" steps through the door/stairs the player stands on;
		# "deeper" takes the way down in the current interior. Both shoot.
		# "lowtide" / "hightide" set the clock to that tide for the next shots.
		if needle in ["lowtide", "hightide"]:
			for t in range(0, int(world.WORLD_DAY_SECONDS), 20):
				world.world_elapsed_seconds = float(t)
				if world._is_low_tide_time() == (needle == "lowtide"): break
			world._update_tide_state(true, 0.0)
			print("TIDE ", needle, " low=", world._is_low_tide_time())
			continue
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
		# "wait:N" waits N frames and shoots (wait_N.png).
		if needle.begins_with("wait:"):
			for i in int(needle.substr(5)): await process_frame
			root.get_texture().get_image().save_png(out_dir + "/wait_" + needle.substr(5) + ".png")
			if OS.get_environment("POKEWILDS_PROBE_HIDECANOPY") == "1":
				for n in root.get_tree().get_nodes_in_group("tree_canopy"): n.visible = false
				for i in 3: await process_frame
				root.get_texture().get_image().save_png(out_dir + "/nocanopy.png")
			var apl = AreaPaintLayer.instance
			if apl != null:
				var pc := Vector2i(world.player.global_position / 16.0)
				print("PAINT player cell ", pc, " season ", apl.season_key, " staged ", apl.staged.size(), " jobs ", apl.jobs.size())
				for ch in apl.chunks: print("PAINT chunk ", ch, " key ", apl.chunks[ch].key, " pos ", apl.chunks[ch].sprite.global_position)
				for dx in [-12, -8, 0, 8, 12]: print("PAINT covers ", dx, " ", AreaPaintLayer.covers(pc + Vector2i(dx, 0)))
				for dy in range(-6, 7):
					for dx in range(-10, 11):
						var tt = world.exact_world.tiles.get((pc + Vector2i(dx, dy)) * 16)
						if tt != null and str(tt.name) == "tree_large1":
							var sp: Dictionary = SourceWorldData.render_spec(tt, false, 0, 0)
							print("TREE ", pc + Vector2i(dx, dy), " covers ", AreaPaintLayer.covers(pc + Vector2i(dx, dy)), " region ", sp.get("region"), " tex ", sp.get("texture"))
				if OS.get_environment("POKEWILDS_PROBE_HIDEPAINT") == "1":
					apl.visible = false
					for i in 3: await process_frame
					root.get_texture().get_image().save_png(out_dir + "/nopaint.png")
					apl.visible = true
			continue
		# "move:DX,DY" moves the player that many cells (inside an area too) and shoots.
		if needle.begins_with("move:"):
			var d := needle.substr(5).split(",")
			world.player.global_position += Vector2(int(d[0]), int(d[1])) * 16
			for i in 60: await process_frame
			root.get_texture().get_image().save_png(out_dir + "/" + needle.replace(":", "_").replace(",", "_") + ".png")
			continue
		# "seek:NAME" stands the player just below the interior tile whose upper
		# contains NAME (in the current area), shoots, then presses A on it
		# ("seek_battle.png" a second later shows what that started).
		if needle.begins_with("seek:"):
			var want := needle.substr(5)
			var rect: Rect2i = world.source_area_rects.get(world.active_area_id, Rect2i())
			var spot := Vector2i(-99999, 0)
			for y in range(rect.position.y, rect.end.y):
				for x in range(rect.position.x, rect.end.x):
					var t: SourceTile = world._source_interior_tile_at_world_cell(Vector2i(x, y))
					if t != null and want in t.name_upper:
						spot = Vector2i(x, y)
			print("SEEK ", want, " at ", spot, " -> ", world.interior_interactables.get(spot, "nothing"))
			if spot.x == -99999: continue
			world.player.global_position = world._cell_center(spot + Vector2i(0, 1))
			for i in 60: await process_frame
			root.get_texture().get_image().save_png(out_dir + "/seek.png")
			world._use_interior_interactable(String(world.interior_interactables.get(spot, "")), spot)
			for i in 120: await process_frame
			root.get_texture().get_image().save_png(out_dir + "/seek_battle.png")
			continue
		# "season:N" forces a season (0 spring .. 3 winter) and waits for the
		# world to follow (spring floods the rivers).
		if needle.begins_with("season:"):
			load("res://scripts/creature_seasons.gd").forced = int(needle.substr(7))
			for i in 600: await process_frame
			continue
		# "NAME#k" takes the k-th match (sorted by cell) instead of the densest.
		var pick := -1
		if "#" in needle:
			pick = int(needle.get_slice("#", 1))
			needle = needle.get_slice("#", 0)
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
		if pick >= 0 and pick < cells.size():
			var keys: Array = cells.keys()
			keys.sort()
			found = keys[pick]
		print("FEATURE ", needle, " at ", found, " (", cells.size(), " cells)")
		if found.x == -99999: continue
		if OS.get_environment("POKEWILDS_PROBE_DUMP") == "1":
			for dy in range(-6, 7):
				for dx in range(-10, 11):
					var tile = world.exact_world.tiles.get((found + Vector2i(dx, dy)) * 16)
					if tile != null:
						print("DUMP ", dx, ",", dy, " ", tile.name, " / ", tile.name_upper)
		world.player.global_position = world._cell_center(found)
		for i in int(OS.get_environment("POKEWILDS_PROBE_FRAMES")) if OS.get_environment("POKEWILDS_PROBE_FRAMES") != "" else 150: await process_frame
		for c in main.get_node("UI").get_children():
			if c is CanvasItem: (c as CanvasItem).visible = false
		for layer in main.find_children("*", "CanvasLayer", true, false):
			if layer.name != "UI": (layer as CanvasLayer).visible = false
		for k in 5: await process_frame
		root.get_texture().get_image().save_png(out_dir + "/" + needle.replace(":", "_") + ".png")
		if OS.get_environment("POKEWILDS_PROBE_UNPAINTED") == "1":
			var miss := {}
			for dy in range(-12, 13):
				for dx in range(-21, 22):
					var c: Vector2i = found + Vector2i(dx, dy)
					var tile = world.exact_world.tiles.get(c * 16)
					if tile != null and not AreaPaintLayer.covers(c):
						var k := String(tile.name) + " / " + String(tile.name_upper)
						miss[k] = int(miss.get(k, 0)) + 1
			print("UNPAINTED ", needle, " ", miss)
			for dy in range(-12, 13):
				var line := ""
				for dx in range(-21, 22):
					var c: Vector2i = found + Vector2i(dx, dy)
					var tile = world.exact_world.tiles.get(c * 16)
					line += " " if tile == null else ("." if AreaPaintLayer.covers(c) else ("@" if dx == 0 and dy == 0 else "#"))
				print("UGRID ", line)
			for dy in range(-12, 13):
				for dx in range(-15, 22):
					var c: Vector2i = found + Vector2i(dx, dy)
					var tile = world.exact_world.tiles.get(c * 16)
					if tile != null and not AreaPaintLayer.covers(c): print("UCELL ", dx, ",", dy, " ", tile.name, " / ", tile.name_upper, " kind ", AreaPainter.kind_of(tile))
		# Three more shots half a flower frame apart, to see animations step.
		for k in 3:
			for i in 14: await process_frame
			root.get_texture().get_image().save_png(out_dir + "/" + needle.replace(":", "_") + "_%d.png" % (k + 1))
	quit()
