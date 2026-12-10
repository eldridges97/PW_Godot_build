extends SceneTree
## Counts base tile names the area painter leaves to the old art (kind NONE).
## -- SEED TYPE
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var seed_value := int(args[0])
	SourceWorldCache.online_namespace = "probe_tile_census"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SourceWorldCache.cache_path(seed_value, 1)))
	load("res://scripts/island_recipe.gd").force_type = args[1]
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 30: await process_frame
	await main.world.generate_world(seed_value, 1, false)
	var painter = load("res://scripts/area_painter.gd")
	var none := {}
	var all := {}
	for raw in main.world.exact_world.tiles.values():
		var t := raw as SourceTile
		if t == null: continue
		all[t.name] = all.get(t.name, 0) + 1
		if painter.kind_of(t) == painter.K_NONE:
			var key: String = t.name + ("  [water]" if t.is_water else "")
			none[key] = none.get(key, 0) + 1
	var keys := none.keys()
	keys.sort_custom(func(a, b): return none[a] > none[b])
	for k in keys:
		print("NONE ", args[1], " ", none[k], " ", k)
	quit()
