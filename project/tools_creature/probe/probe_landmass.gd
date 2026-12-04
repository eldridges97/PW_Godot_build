extends SceneTree
# Big landmass check: generates every piece of one landmass group as the game
# would (creature_archipelago.gd landmass_group) and stitches their coloured
# maps side by side, so the straits and the climate across the pieces can be
# seen at once.  -- OUT HOME_SEED GRID_X GRID_Y [TYPE]
#   (GRID is any grid cell of the group; TYPE forces the landmass type)
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	var home := int(args[1])
	var grid := Vector2i(int(args[2]), int(args[3]))
	var archipelago = load("res://scripts/creature_archipelago.gd")
	var group: Dictionary = archipelago.landmass_group(home, grid)
	if group.is_empty():
		print("LANDMASS none at ", grid); quit(); return
	var recipe_script = load("res://scripts/island_recipe.gd")
	var maps = load("res://tools_creature/probe/probe_maps.gd").new()
	var pieces := {}
	for member in group.members:
		var island: Dictionary = archipelago.derived_island(home, member)
		var hint: Dictionary = archipelago.landmass_hint(home, member, group)
		if args.size() > 4: hint.type = args[4]
		recipe_script.landmass_hints[int(island.seed)] = hint
		var t := Time.get_ticks_msec()
		var res: Dictionary = SourceWorldGenerator.generate_exact_source_world(int(island.seed), int(group.size))
		if res.has("generation_error"):
			print("LANDMASS piece ", member, " FAILED ", res.get("generation_failures")); continue
		# Pieces line up cell for cell: piece spacing = noise grid + 2 straits.
		var bl: Vector2i = Vector2i(res.bottom_left) / 16
		var tr: Vector2i = Vector2i(res.top_right) / 16
		var g := 0
		if "R" in hint.join: g = tr.x - 3
		elif "L" in hint.join: g = -bl.x - 3
		elif "D" in hint.join: g = tr.y - 3
		else: g = -bl.y - 3
		var spacing := 2 * g + 1 + 6
		var biomes := {}
		var cells := {}
		for p in res.tiles:
			var tile = res.tiles[p]
			cells[Vector2i(member) * spacing + Vector2i(p / 16)] = maps._color(tile)
			if not tile.biome.is_empty(): biomes[tile.biome] = int(biomes.get(tile.biome, 0)) + 1
		pieces[member] = cells
		print("LANDMASS piece ", member, " seed ", island.seed, " ", hint.join, " map ", tr - bl + Vector2i.ONE, " in ", Time.get_ticks_msec() - t, " ms, validation ", res.get("generation_validation", {}).get("attempt", "?"), " biomes ", biomes)
	var low := Vector2i(1 << 20, 1 << 20)
	var high := -low
	for member in pieces:
		for c in pieces[member]:
			low = Vector2i(mini(low.x, c.x), mini(low.y, c.y))
			high = Vector2i(maxi(high.x, c.x), maxi(high.y, c.y))
	var sheet := Image.create(high.x - low.x + 1, high.y - low.y + 1, false, Image.FORMAT_RGB8)
	sheet.fill(Color(0, 0, 0))
	for member in pieces:
		for c in pieces[member]:
			sheet.set_pixelv(c - low, pieces[member][c])
	sheet.save_png("%s/landmass_%d_%d_%d.png" % [out, home, grid.x, grid.y])
	print("LANDMASS saved ", group.members)
	quit()
