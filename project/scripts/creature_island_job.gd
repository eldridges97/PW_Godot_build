extends SceneTree

# Creature Game: generates one island into the world cache in its own headless
# Godot process (started by creature_archipelago.gd). A thread inside the game
# slowed the game itself by 50-75%: both share Godot's object and memory locks,
# and the generator makes hundreds of thousands of tiles. A separate process
# shares nothing but the cache folder.
#
#   Godot --headless --path <project> --script res://scripts/creature_island_job.gd -- <seed> <size>

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("creature_island_job: need <seed> <size>")
		quit(2)
		return
	var seed_value := int(args[0])
	var size_index := int(args[1])
	# Landmark rotation from creature_archipelago.gd (comma list, may be empty).
	if args.size() > 2 and not args[2].is_empty():
		preload("res://scripts/island_recipe.gd").landmark_hints[seed_value] = Array(args[2].split(","))
	# Big landmass piece (creature_archipelago.gd landmass_hint), as base64 (no quoting trouble on the command line).
	if args.size() > 3 and args[3].length() > 4:
		var hint: Variant = Marshalls.base64_to_variant(args[3])
		if hint is Dictionary:
			preload("res://scripts/island_recipe.gd").landmass_hints[seed_value] = hint
	var started := Time.get_ticks_msec()
	var ok := false
	if SourceWorldCache.has_cache(seed_value, size_index):
		ok = true
	else:
		var result: Dictionary = SourceWorldGenerator.generate_exact_source_world(seed_value, size_index)
		if not result.is_empty() and not result.has("generation_error"):
			ok = SourceWorldCache.save_result(seed_value, size_index, result)
	print("creature_island_job: island %d:%d %s in %d ms" % [
		seed_value, size_index, "ready" if ok else "FAILED", Time.get_ticks_msec() - started])
	quit(0 if ok else 1)
