extends SceneTree
# Generates an island with the current generator (as the game does) and saves
# the same coloured map as probe_maps.gd, suffixed _new.
var OUT := "C:/Users/Spencer/AppData/Local/Temp/claude/50994e83f7fa5d75/3359d679-80eb-43df-b336-f88678e8a955/scratchpad/maps"
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var seed_value := int(args[0]); var size_index := int(args[1])
	if args.size() > 2: OUT = args[2]
	if args.size() > 3: load("res://scripts/island_recipe.gd").force_type = args[3]
	if args.size() > 4 and args[4] == "regions": load("res://scripts/island_recipe.gd").force_regions = true
	if args.size() > 5: load("res://scripts/island_recipe.gd").force_islets = Array(args[5].split(","))
	DirAccess.make_dir_recursive_absolute(OUT)
	var t := Time.get_ticks_msec()
	var res: Dictionary = SourceWorldGenerator.generate_exact_source_world(seed_value, size_index)
	if res.has("generation_error"): print("GENMAP ", seed_value, " FAILED ", res.get("generation_failures")); quit(); return
	var maps = load("res://tools_creature/probe/probe_maps.gd").new()
	var bl: Vector2i = Vector2i(res.bottom_left) / 16; var tr: Vector2i = Vector2i(res.top_right) / 16
	var size := tr - bl + Vector2i.ONE
	var img := Image.create(size.x * 2, size.y * 2, false, Image.FORMAT_RGB8)
	img.fill(Color(0.05, 0.05, 0.15))
	var biomes := {}
	for p in res.tiles:
		var tile = res.tiles[p]
		var c := Vector2i(p / 16) - bl
		img.fill_rect(Rect2i(c.x * 2, (size.y - 1 - c.y) * 2, 2, 2), maps._color(tile))
		if not tile.biome.is_empty(): biomes[tile.biome] = int(biomes.get(tile.biome, 0)) + 1
	img.save_png("%s/%s_%d.png" % [OUT, String(res.get("recipe", {}).get("type", "x")), seed_value])
	print("GENMAP ", seed_value, ":", size_index, " ok in ", Time.get_ticks_msec() - t, " ms biomes ", biomes, " validation ", res.get("generation_validation", {}).get("attempt", "?"))
	quit()
