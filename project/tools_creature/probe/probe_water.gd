extends SceneTree
func _init() -> void:
	var res: Dictionary = SourceWorldCache.load_result(1794718396844435, 0)
	var ew = SourceExactWorldAdapter.from_generator_result(res, SourceJavaRandom.new(1))
	var names := {}
	for p in ew.tiles:
		var t = ew.tiles[p]
		if t.is_water: names[t.name] = int(names.get(t.name, 0)) + 1
	print("WATER ", names)
	quit()
